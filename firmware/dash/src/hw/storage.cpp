#include "storage.h"

#include <LittleFS.h>
#include <Preferences.h>
#include <esp_random.h>

const char *const TRACK_FOLDER = "/rides";

// ---- settings and totals -----------------------------------------------------
// These live in the chip's key-value store (NVS). It writes a new copy before dropping
// the old one, so cutting the power during a save leaves the last good copy.
static Preferences prefs;

bool storageBegin() { return prefs.begin("dash", false); }

void loadSettings(Settings &s) {
  for (size_t i = 0; i < SETTING_COUNT; i++)
    if (prefs.isKey(SETTINGS[i].name)) changeSetting(s, SETTINGS[i], prefs.getFloat(SETTINGS[i].name));
}

bool saveSettings(const Settings &s) {
  const Settings defaults;
  bool ok = true;
  for (size_t i = 0; i < SETTING_COUNT; i++) {
    const char *name = SETTINGS[i].name;
    float value = s.*SETTINGS[i].field;
    bool stored = prefs.isKey(name);
    if (value == defaults.*SETTINGS[i].field) {
      if (stored) ok &= prefs.remove(name);
    } else if (!stored || prefs.getFloat(name) != value) {
      ok &= prefs.putFloat(name, value) == sizeof value;
    }
  }
  return ok;
}

bool loadTotals(Totals &t) {
  Totals saved;
  if (prefs.getBytesLength("totals") != sizeof saved) return false;
  if (prefs.getBytes("totals", &saved, sizeof saved) != sizeof saved || saved.version != Totals::VERSION) return false;
  t = saved;
  return true;
}

bool saveTotals(const Totals &t) { return prefs.putBytes("totals", &t, sizeof t) == sizeof t; }

String wifiPassword() {
  String password = prefs.getString("wifiPass", "");
  if (password.length() < 8) {
    char digits[12];
    snprintf(digits, sizeof digits, "%08lu", (unsigned long)(esp_random() % 100000000));
    password = digits;
    prefs.putString("wifiPass", password);
  }
  return password;
}

// ---- recorded rides ------------------------------------------------------------
constexpr size_t KEEP_FREE = 512 * 1024;  // bytes; the oldest rides go to keep this free
static bool mounted = false;
static TrackPoint waiting[120];
static size_t waitingCount = 0;
static uint32_t currentId = 0;  // 0 until this ride's first save

String trackPath(uint32_t id) {
  char path[32];
  snprintf(path, sizeof path, "%s/%05lu.trk", TRACK_FOLDER, (unsigned long)id);
  return path;
}

bool trackIsFile(const String &name, uint32_t &id) {
  if (!name.endsWith(".trk")) return false;
  id = name.substring(name.lastIndexOf('/') + 1).toInt();
  return id > 0;
}

// Finds the lowest and highest ride numbers. Both are 0 if there are none.
static void findRange(uint32_t &lowest, uint32_t &highest) {
  lowest = highest = 0;
  File dir = LittleFS.open(TRACK_FOLDER);
  if (!dir) return;
  for (File f = dir.openNextFile(); f; f = dir.openNextFile()) {
    uint32_t id;
    if (!trackIsFile(f.name(), id)) continue;
    if (!lowest || id < lowest) lowest = id;
    if (id > highest) highest = id;
  }
}

bool tracksBegin() {
  mounted = LittleFS.begin(true, "/littlefs", 5, "spiffs");
  if (mounted && !LittleFS.exists(TRACK_FOLDER)) LittleFS.mkdir(TRACK_FOLDER);
  return mounted;
}

void trackAdd(const TrackPoint &p) {
  if (waitingCount < sizeof waiting / sizeof waiting[0]) waiting[waitingCount++] = p;
}

bool trackSave() {
  if (!waitingCount) return true;
  if (!mounted) { waitingCount = 0; return false; }
  if (!currentId) {
    uint32_t lowest, highest;
    findRange(lowest, highest);
    for (; lowest && lowest < highest && LittleFS.totalBytes() - LittleFS.usedBytes() < KEEP_FREE; lowest++)
      LittleFS.remove(trackPath(lowest));
    currentId = highest + 1;
  }
  File f = LittleFS.open(trackPath(currentId), FILE_APPEND);
  size_t bytes = waitingCount * sizeof(TrackPoint);
  bool ok = f && f.write((const uint8_t *)waiting, bytes) == bytes;
  f.close();
  waitingCount = 0;
  return ok;
}

void trackEnd() { currentId = 0; waitingCount = 0; }
