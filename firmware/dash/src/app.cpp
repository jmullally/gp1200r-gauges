// Connects the logic in core/ to the hardware in hw/ and the screens in ui/.
#include "app.h"

#include <Arduino.h>
#include <Wire.h>
#include <esp_system.h>
#include <esp_task_wdt.h>
#include <esp_timer.h>
#include <lvgl.h>

#include "core/dash_core.h"
#include "core/demo.h"
#include "hw/download.h"
#include "hw/hold.h"
#include "hw/i2c_modules.h"
#include "hw/panel.h"
#include "hw/pins.h"
#include "hw/pulses.h"
#include "hw/storage.h"
#include "ui/ui.h"

// If the main loop stops, HOLD must drop within 30 s (PWR-15). checkAlive() does that
// first. The chip's own watchdog backs it up, in case everything has stopped.
constexpr uint32_t HANG_MS = 7000, WATCHDOG_MS = 10000;
static volatile uint32_t aliveAt = 0;

static DashCore dash, demoDash;
static Demo demo;
static bool demoOn = false;
static bool displayOk = false;
static RawInputs raw;
// Bench faults for VB-22. They wait a set time, so that USB can be unplugged first.
enum class Fault : uint8_t { none, hold, hang };
static Fault fault = Fault::none;
static uint32_t faultAt = 0;
static uint32_t lastSaveMs = 0;
static const char *displayError = nullptr;

static DashCore &active() { return demoOn ? demoDash : dash; }

// ---- saving --------------------------------------------------------------------
// Everything is written at the same moment, because writing flash pauses the display.
static void save() {
  uint32_t started = millis();
  if (!demoOn) {
    bool ok = trackSave();
    ok &= saveTotals(dash.state.totals);
    if (!ok) Serial0.println("Saving failed");
  }
  active().saved(millis());
  lastSaveMs = millis() - started;
}

static void recordTrack() {
  static uint32_t lastTime = 0;
  if (demoOn || dash.state.mode != Mode::running || !raw.gpsNew) return;
  TrackPoint p;
  if (makeTrackPoint(raw.gps, p) && p.time != lastTime) { trackAdd(p); lastTime = p.time; }
}

// ---- demo ------------------------------------------------------------------------
static void setDemo(bool on) {
  if (on == demoOn) return;
  uint32_t now = millis();
  if (on) {
    save();
    demoDash = DashCore();
    demoDash.settings.tachAmber = dash.settings.tachAmber;
    demoDash.settings.tachRed = dash.settings.tachRed;
    demoDash.settings.tempAmber = dash.settings.tempAmber;
    demoDash.begin(dash.state.totals, false, now);
    demo.start(now);
    demoOn = true;
  } else {
    demoOn = false;
    dash.begin(dash.state.totals, false, now);
  }
}

// ---- console -----------------------------------------------------------------------
// Commands arrive over USB, from the RX pin, or from the download page.
static const char HELP[] =
    "list               show every setting\n"
    "set <name> <value> change a setting and store it\n"
    "defaults           put every setting back\n"
    "status             readings and totals\n"
    "calbatt <volts>    correct the battery reading to match a multimeter\n"
    "calfuel full|empty store the fuel sender's reading now as that end\n"
    "level              store this position as upright (ski level and still)\n"
    "hours <h>          set the engine hours\n"
    "odo <miles>        set the odometer\n"
    "trip               reset the trip\n"
    "demo 0|1           simulated ride, nothing saved\n"
    "stay 0|1           stay on instead of timing out (until restart)\n"
    "fault hold|hang <s>  bench tests: after s seconds, drop HOLD or stop the program\n"
    "f <s>, r, s, i     demo: hold at a time, resume; screen capture; memory\n";

static void printStatus(Print &out) {
  const DashState &d = active().state;
  static const char *const MODES[] = {"button wake", "running", "after ride", "shutting down"};
  static const char *const OIL[] = {"full", "mid", "low"};
  out.printf("mode %s, off in %lu s%s\n", MODES[(int)d.mode], (unsigned long)(d.offInMs / 1000), demoOn ? ", DEMO" : "");
  out.printf("tach %.0f rpm (%.2f Hz), paddle %.1f mph (%.2f Hz)\n", d.rpm, raw.tach.hz, d.paddleMph, raw.paddle.hz);
  out.printf("GPS %s, lock %d, %d sats, %.1f mph\n", raw.gpsOk ? "ok" : "missing", d.gpsLock, d.sats, d.mph);
  out.printf("ADC %s: fuel %.3f V = %.0f%%, oil %.3f V = %s, battery %.3f V = %.2f V, water %.3f V = %.0f F%s\n",
             raw.adcOk ? "ok" : "missing", raw.adc[0], d.fuelPercent, raw.adc[1], OIL[(int)d.oil], raw.adc[2], d.battV,
             raw.adc[3], d.tempF, d.tempValid ? "" : " (no probe)");
  out.printf("switches %s: oh1 %d oh2 %d exh %d start %d btn1 %d btn2 %d\n", raw.switchesOk ? "ok" : "missing",
             raw.oh1, raw.oh2, raw.exh, raw.start, raw.btn1, raw.btn2);
  out.printf("IMU %s: lean %.1f, %.2f g\n", raw.imuOk ? "ok" : "missing", d.leanDeg, d.g);
  out.printf("engine %.0f s, odometer %.3f mi, trip %.3f mi\n", d.totals.engineSeconds, d.totals.odometerMiles, d.totals.tripMiles);
  out.printf("HOLD raised %lu ms after power-up, last save took %lu ms\n", (unsigned long)holdRaisedMs(), (unsigned long)lastSaveMs);
  if (displayError) out.println(displayError);
}

static void printMemory(Print &out) {
  uint32_t lvFree = 0;
  if (displayOk) {
    lv_mem_monitor_t mem;
    lv_mem_monitor(&mem);
    lvFree = mem.free_size;
  }
  out.printf("frames drawn %lu in %lu s, free: internal %lu, external %lu, LVGL %lu\n", (unsigned long)panelFrames(),
             (unsigned long)(millis() / 1000), (unsigned long)ESP.getFreeHeap(), (unsigned long)ESP.getFreePsram(),
             (unsigned long)lvFree);
}

static void storeSettings(Print &out) { out.println(saveSettings(dash.settings) ? "Stored" : "Storing failed"); }

// Reads a whole argument as a number. Returns false for anything else.
static bool number(const String &text, float &value) {
  char *end;
  value = strtof(text.c_str(), &end);
  return text.length() && *end == 0 && isfinite(value);
}

static void runCommand(String line, Print &out) {
  line.trim();
  int space = line.indexOf(' ');
  String cmd = space < 0 ? line : line.substring(0, space), arg = space < 0 ? "" : line.substring(space + 1);
  arg.trim();
  float v = 0;
  bool isNumber = number(arg, v);
  Settings &s = dash.settings;

  if (cmd == "") return;
  else if (cmd == "help") out.print(HELP);
  else if (cmd == "status") printStatus(out);
  else if (cmd == "list") {
    const Settings defaults;
    for (size_t i = 0; i < SETTING_COUNT; i++) {
      const SettingInfo &info = SETTINGS[i];
      out.printf("%-13s %g", info.name, s.*info.field);
      if (s.*info.field != defaults.*info.field) out.printf("  (default %g)", defaults.*info.field);
      out.println();
    }
  } else if (cmd == "set") {
    int gap = arg.indexOf(' ');
    String value = gap < 0 ? "" : arg.substring(gap + 1);
    value.trim();
    const SettingInfo *info = findSetting(arg.substring(0, gap < 0 ? arg.length() : gap).c_str());
    if (!info) out.println("No such setting. Type list");
    else if (!number(value, v) || !changeSetting(s, *info, v)) out.printf("%s must be from %g to %g\n", info->name, info->low, info->high);
    else storeSettings(out);
  } else if (cmd == "defaults") { s = Settings(); storeSettings(out); }
  else if (cmd == "calbatt") {
    if (isNumber && dash.calibrateBattery(v)) storeSettings(out);
    else out.println("Needs the ADC and a voltage from 6 to 17, within 2 V of the reading");
  } else if (cmd == "calfuel") {
    if ((arg == "full" || arg == "empty") && dash.calibrateFuel(arg == "full")) storeSettings(out);
    else out.println("Use calfuel full or calfuel empty, with the sender connected");
  } else if (cmd == "level") {
    if (dash.level()) storeSettings(out);
    else out.println("Needs the IMU, held still");
  } else if ((cmd == "hours" || cmd == "odo") && isNumber && v >= 0 && !demoOn) {
    (cmd == "hours" ? dash.state.totals.engineSeconds : dash.state.totals.odometerMiles) = cmd == "hours" ? v * 3600.0 : v;
    save();
    out.println("Stored");
  } else if (cmd == "trip") { active().resetTrip(millis()); out.println("Trip reset"); }
  else if (cmd == "demo" && isNumber) { setDemo(v != 0); out.println(demoOn ? "Demo on" : "Demo off"); }
  else if (cmd == "stay" && isNumber) { dash.stayAwake = v != 0; out.println(dash.stayAwake ? "Staying on" : "Normal timing"); }
  else if (cmd == "fault" && (arg.startsWith("hold") || arg.startsWith("hang"))) {
    String wait = arg.substring(4);
    wait.trim();
    if (!number(wait, v) || v < 0 || v > 600) v = 0;
    fault = arg.startsWith("hold") ? Fault::hold : Fault::hang;
    faultAt = millis() + (uint32_t)(v * 1000);
    out.printf("In %.0f s: %s\n", v, fault == Fault::hold ? "HOLD goes low until restart" : "the program stops");
  }
  else if (cmd == "f" && isNumber && v >= 0 && v < Demo::LENGTH) { setDemo(true); demo.t = v; demo.frozen = true; }
  else if (cmd == "r") demo.frozen = false;
  else if (cmd == "s") { if (displayOk) sendCapture(); }
  else if (cmd == "i") printMemory(out);
  else out.println("Not understood. Type help");
}

static String runCommandToString(const String &line) {
  struct Collector : Print {
    String text;
    size_t write(uint8_t c) override { text += (char)c; return 1; }
  } out;
  runCommand(line, out);
  return out.text;
}

static void pollConsole(Stream &port, String &line) {
  while (port.available()) {
    char c = port.read();
    if (c != '\n' && c != '\r') { if (line.length() < 80) line += c; continue; }
    runCommand(line, port);
    line = "";
  }
}

// One line a second on the board's TX pin, for tests where USB would keep the dash
// powered (VB-14). Totals are in seconds and thousandths of a mile.
static void logLine() {
  const DashState &d = active().state;
  Serial0.printf("t=%lu mode=%d rpm=%.0f mph=%.1f paddle=%.1f fuel=%.0f oil=%d batt=%.2f water=%.0f alert=%d "
                 "engine_s=%.0f odo=%.3f trip=%.3f%s\n",
                 (unsigned long)(millis() / 1000), (int)d.mode, d.rpm, d.mph, d.paddleMph, d.fuelPercent, (int)d.oil,
                 d.battV, d.tempF, (int)d.alert, d.totals.engineSeconds, d.totals.odometerMiles, d.totals.tripMiles,
                 demoOn ? " DEMO" : "");
}

// Runs once a second on a timer, separately from the main loop. With the engine off,
// dropping HOLD cuts the power here. With it running, the tach keeps the power on, and
// the restart brings the dash back.
static void checkAlive(void *) {
  if (millis() - aliveAt < HANG_MS) return;
  setHold(false);
  delay(300);
  esp_restart();
}

// ---- startup --------------------------------------------------------------------------
void appSetup() {
  // hw/hold.cpp has already raised HOLD.
  pinMode(PIN_BUZZER, OUTPUT);
  digitalWrite(PIN_BUZZER, LOW);

  // The watchdog guards the rest of the startup too.
  esp_task_wdt_config_t watchdog = {};
  watchdog.timeout_ms = WATCHDOG_MS;
  watchdog.idle_core_mask = 1 << 0;
  watchdog.trigger_panic = true;
  aliveAt = millis();
  esp_timer_handle_t timer;
  esp_timer_create_args_t check = {};
  check.callback = checkAlive;
  bool guarded = esp_timer_create(&check, &timer) == ESP_OK && esp_timer_start_periodic(timer, 1000000) == ESP_OK;
  guarded &= esp_task_wdt_reconfigure(&watchdog) == ESP_OK;
  enableLoopWDT();
  guarded &= esp_task_wdt_status(nullptr) == ESP_OK;  // this task is being watched

  Serial.begin(921600);         // the speed is ignored, because this is the chip's own USB
  Serial.setTxTimeoutMs(20);    // don't wait for a computer that isn't reading
  Serial0.begin(115200, SERIAL_8N1, PIN_LOG_RX, PIN_LOG_TX);

  // A restart that wasn't a power-up, such as a crash or a voltage dip, may have come in
  // the middle of a ride. If so, carry on with it.
  esp_reset_reason_t reason = esp_reset_reason();
  bool resumed = reason != ESP_RST_POWERON;
  Serial0.printf("\nstart: reset reason %d, HOLD raised at %lu ms, setup at %lu ms\n", (int)reason, (unsigned long)holdRaisedMs(),
                 (unsigned long)millis());

  if (!guarded) Serial0.println("Watchdog failed to start");

  Totals totals;
  if (storageBegin()) {
    loadSettings(dash.settings);
    loadTotals(totals);
  } else Serial0.println("Settings storage failed");
  dash.begin(totals, resumed, millis());
  if (!pulsesBegin()) Serial0.println("Pulse inputs failed");

  Wire.begin(SDA, SCL, 400000);
  modulesBegin();
  // Without a display, the warnings, totals and power control still work.
  displayError = panelBegin();
  displayOk = !displayError;
  if (displayOk) {
    buildUi(dash.settings);
    updateUi(dash.state, dash.settings, downloadInfo(), millis());
    lv_refr_now(NULL);
    panelBacklight(true);
  } else Serial0.println(displayError);
  aliveAt = millis();
  if (!tracksBegin()) Serial0.println("Ride storage failed");
}

// ---- main loop -----------------------------------------------------------------------------
void appLoop() {
  static uint32_t lastRead = 0, lastDraw = 0, lastLog = 0;
  uint32_t now = millis();
  aliveAt = now;
  bool faultNow = fault != Fault::none && (int32_t)(now - faultAt) >= 0;
  if (faultNow && fault == Fault::hang) while (true) {}  // the watchdog should end this

  if (now - lastRead >= 20) {
    lastRead = now;
    readPulses(dash.settings, raw.tach, raw.paddle);
    readModules(raw, now);
    raw.wifiActivityMs = downloadIdleMs();
    if (demoOn && raw.tach.present) setDemo(false);  // a real engine always wins

    DashCore &d = active();
    if (demoOn) {
      static RawInputs pretend;
      demo.step(now, pretend);
      // The real buttons still work, so the screens can be tried out.
      if (raw.switchesOk) { pretend.btn1 = raw.btn1; pretend.btn2 = raw.btn2; }
      pretend.wifiActivityMs = raw.wifiActivityMs;
      d.update(pretend, now);
      d.state.demo = true;
    } else {
      d.update(raw, now);
      recordTrack();
    }

    digitalWrite(PIN_BUZZER, d.buzzer);
    if (displayOk) panelBacklight(d.backlight);
    if (d.saveDue()) save();
    if (!demoOn && dash.settingsChanged) { saveSettings(dash.settings); dash.settingsChanged = false; }
    if (d.state.mode == Mode::shuttingDown) trackEnd();
    setHold(d.hold && !(faultNow && fault == Fault::hold));
    downloadRun(d.wifiWanted);
  }

  if (displayOk && now - lastDraw >= 50) {
    lastDraw = now;
    updateUi(active().state, active().settings, downloadInfo(), now);
  }
  if (displayOk) lv_timer_handler();

  if (now - lastLog >= 1000) { lastLog = now; logLine(); }
  static String usbLine, pinLine;
  pollConsole(Serial, usbLine);
  pollConsole(Serial0, pinLine);
  pollDownloadCommand(runCommandToString);
  delay(1);
}
