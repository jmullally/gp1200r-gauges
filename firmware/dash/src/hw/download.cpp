#include "download.h"

#include <LittleFS.h>
#include <WebServer.h>
#include <WiFi.h>

#include <algorithm>
#include <vector>

#include "storage.h"

static const char *NETWORK = "GP1200R-DASH", *ADDRESS = "http://192.168.4.1";

// The server runs in its own task, so a long download can't hold up the dash.
static WebServer server(80);
static String password;
static volatile bool wantRunning = false, taskAlive = false, networkUp = false;
static volatile uint32_t lastUse = 0;

// One command at a time passes from the server's task to the main loop.
static String commandLine, commandReply;
static volatile bool commandWaiting = false;
static SemaphoreHandle_t commandDone = nullptr;

static const char PAGE_TOP[] = R"HTML(<!doctype html><html><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1"><title>GP1200R rides</title><style>
body{font-family:system-ui,sans-serif;margin:0 auto;padding:16px;background:#0a0f13;color:#fff;max-width:560px}
h1{font-size:22px}h2{font-size:18px;margin-top:32px}a{color:#27c6f2}
li{margin:14px 0}ul{padding:0;list-style:none}span{color:#93a3ad}
input,button{font-size:16px;padding:10px;border-radius:6px;border:1px solid #93a3ad;background:#1c262d;color:#fff}
pre{white-space:pre-wrap;background:#1c262d;padding:12px;border-radius:6px}
</style></head><body><h1>GP1200R rides</h1><ul>)HTML";
static const char PAGE_END[] = R"HTML(</ul><h2>Settings</h2>
<form id="f"><input id="c" value="help" autocapitalize="off" autocomplete="off"> <button>Run</button></form><pre id="o"></pre>
<script>f.onsubmit=async e=>{e.preventDefault();o.textContent='...';
try{o.textContent=await(await fetch('/command',{method:'POST',body:new URLSearchParams({line:c.value})})).text()}
catch(x){o.textContent='No answer'}}</script></body></html>)HTML";

static void sendList() {
  lastUse = millis();
  std::vector<uint32_t> ids;
  File dir = LittleFS.open(TRACK_FOLDER);
  if (dir)
    for (File f = dir.openNextFile(); f; f = dir.openNextFile()) {
      uint32_t id;
      if (trackIsFile(f.name(), id)) ids.push_back(id);
    }
  std::sort(ids.rbegin(), ids.rend());  // newest first

  server.setContentLength(CONTENT_LENGTH_UNKNOWN);
  server.send(200, "text/html", "");
  server.sendContent(PAGE_TOP, strlen(PAGE_TOP));
  if (ids.empty()) server.sendContent("<li>No rides recorded yet.</li>");
  for (uint32_t id : ids) {
    File f = LittleFS.open(trackPath(id));
    TrackPoint first;
    if (!f || f.read((uint8_t *)&first, sizeof first) != sizeof first) continue;
    char when[40], line[200];
    formatTime(when, sizeof when, first.time);
    when[10] = ' ';
    snprintf(line, sizeof line, "<li><a href=\"/ride.gpx?id=%lu\">%.16s UTC</a> <span>%lu min of track</span></li>",
             (unsigned long)id, when, (unsigned long)(f.size() / sizeof first / 60));
    server.sendContent(line);
  }
  server.sendContent(PAGE_END, strlen(PAGE_END));
  server.sendContent("");
}

static void sendGpx() {
  uint32_t id = server.arg("id").toInt();
  File f = id ? LittleFS.open(trackPath(id)) : File();
  TrackPoint points[32], previous;
  if (!f || f.read((uint8_t *)points, sizeof previous) != sizeof previous) {
    server.send(404, "text/plain", "No such ride");
    return;
  }
  f.seek(0);
  char text[2048], name[80];
  formatTime(name, sizeof name, points[0].time);
  server.sendHeader("Content-Disposition", String("attachment; filename=\"gp1200r-") + String(name).substring(0, 10) + "-" + id + ".gpx\"");
  server.setContentLength(CONTENT_LENGTH_UNKNOWN);
  server.send(200, "application/gpx+xml", "");
  size_t used = gpxHeader(text, sizeof text, points[0].time);
  bool any = false;
  while (wantRunning && server.client().connected()) {
    size_t n = f.read((uint8_t *)points, sizeof points) / sizeof points[0];
    if (!n) break;
    for (size_t i = 0; i < n; i++) {
      if (sizeof text - used < 320) { server.sendContent(text, used); used = 0; lastUse = millis(); }
      used += gpxPoint(text + used, sizeof text - used, points[i], any ? &previous : nullptr);
      previous = points[i];
      any = true;
    }
  }
  if (sizeof text - used < 64) { server.sendContent(text, used); used = 0; }
  used += gpxFooter(text + used, sizeof text - used);
  server.sendContent(text, used);
  server.sendContent("");
}

static void sendCommandReply() {
  lastUse = millis();
  xSemaphoreTake(commandDone, 0);
  commandLine = server.arg("line");
  commandWaiting = true;
  if (xSemaphoreTake(commandDone, pdMS_TO_TICKS(5000))) server.send(200, "text/plain", commandReply);
  else server.send(503, "text/plain", "The dash is busy");
}

static void serverTask(void *) {
  WiFi.persistent(false);
  WiFi.mode(WIFI_AP);
  networkUp = WiFi.softAP(NETWORK, password.c_str());
  static bool routesAdded = false;
  if (!routesAdded) {
    server.on("/", sendList);
    server.on("/ride.gpx", sendGpx);
    server.on("/command", HTTP_POST, sendCommandReply);
    routesAdded = true;
  }
  server.begin();
  while (wantRunning) {
    server.handleClient();
    delay(2);
  }
  networkUp = false;
  server.stop();
  WiFi.softAPdisconnect(true);
  WiFi.mode(WIFI_OFF);
  taskAlive = false;
  vTaskDelete(nullptr);
}

void downloadRun(bool wanted) {
  wantRunning = wanted;
  if (!wanted || taskAlive) return;
  if (!commandDone) commandDone = xSemaphoreCreateBinary();
  if (!password.length()) password = wifiPassword();
  lastUse = millis();
  taskAlive = true;
  if (xTaskCreatePinnedToCore(serverTask, "download", 10240, nullptr, 1, nullptr, 0) != pdPASS) taskAlive = false;
}

DownloadInfo downloadInfo() {
  DownloadInfo info;
  if (networkUp) info = {NETWORK, password.c_str(), ADDRESS};
  return info;
}

uint32_t downloadIdleMs() { return millis() - lastUse; }

void pollDownloadCommand(CommandRunner run) {
  if (!commandWaiting) return;
  commandReply = run(commandLine);
  commandWaiting = false;
  xSemaphoreGive(commandDone);
}
