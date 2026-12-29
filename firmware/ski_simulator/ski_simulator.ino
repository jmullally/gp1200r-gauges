/*
  GP1200R ski simulator
  ---------------------
  Stands in for the ski's harness so the dash interface board can be tested
  on the bench. A ULN2003A's open-collector outputs imitate the CDI's tach and
  warning lines, the paddle-wheel sensor, and (through a relay) the start
  button. Wiring is on the "Ski simulator" sheet of the GP1200R Dash Interface
  page.

  Board: any ESP32 dev board (ESP32-WROOM-32 / DevKitC), Arduino-ESP32 core 3.x.

  Control:
    Wi-Fi  join "GP1200R-SIM" (password jetski123), open http://192.168.4.1
    Serial 115200 baud, type "help"
*/

#include <WiFi.h>
#include <WebServer.h>

// ---- pins: ESP32 GPIO -> ULN2003A input ---------------------------------
constexpr int PIN_TACH  = 25;  // ULN 1B -> 1C -> J1-4  G (tach)
constexpr int PIN_SPD   = 26;  // ULN 2B -> 2C -> J1-9  Y (paddle wheel)
constexpr int PIN_OH1   = 27;  // ULN 3B -> 3C -> J1-5  Gy/B overheat 1
constexpr int PIN_OH2   = 32;  // ULN 4B -> 4C -> J1-6  Gy/R overheat 2
constexpr int PIN_EXH   = 33;  // ULN 5B -> 5C -> J1-7  Gy/Y exhaust temp
constexpr int PIN_START = 13;  // ULN 6B -> 6C -> relay K1 -> J1-3 Ch

// Tach and paddle need separate LEDC timers so their frequencies can change
// independently. The core puts pins attached at the same frequency and
// resolution on one shared timer, whatever their channels, so the two start
// frequencies must differ.
constexpr uint8_t CH_TACH  = 0;
constexpr uint8_t CH_SPD   = 2;
constexpr uint8_t RES_BITS = 10;
constexpr uint32_t DUTY_50 = 1u << (RES_BITS - 1);
constexpr uint32_t DUTY_ON = (1u << RES_BITS) - 1;  // the core treats this as fully on
constexpr uint32_t ATTACH_HZ_TACH = 100;
constexpr uint32_t ATTACH_HZ_SPD  = 120;
static_assert(ATTACH_HZ_TACH != ATTACH_HZ_SPD, "same frequency would share one timer");

constexpr uint32_t MAX_START_MS  = 5000;   // never hold the start relay longer
constexpr uint32_t LOOP_GAP_MS   = 90000;  // pause between looped scenarios so the dash can power down
constexpr uint32_t OUTPUT_PERIOD = 20;     // ms between output updates

const char *AP_SSID = "GP1200R-SIM";
const char *AP_PASS = "jetski123";

// ---- simulated ski state -------------------------------------------------
struct SimState {
  float rpm = 0;
  float mph = 0;
  float ppr = 3.0f;        // tach pulses per crank turn; unknown until measured on the ski
  float hzPerMph = 2.0f;   // paddle pulses per second per mph; placeholder until calibrated
  bool oh1 = false, oh2 = false, exh = false;
  bool jitter = true;      // +-0.8% rpm wobble while running, like a real engine
  bool tachRestHigh = false;  // tach line level with the engine stopped; the real CDI's is unknown
};
SimState sim;

uint32_t startReleaseAt = 0;  // millis() when the start relay drops out; 0 = released
float tachHzOut = 0, spdHzOut = 0;
float jitterFactor = 1.0f;

// ---- scenarios -----------------------------------------------------------
// rpm and mph ramp linearly from one key to the next. Flags and start presses
// take effect when a key is reached.
enum : uint8_t { F_OH1 = 1, F_OH2 = 2, F_EXH = 4 };
struct Key { uint32_t t; float rpm; float mph; uint8_t flags; uint16_t startMs; };

const Key RIDE[] = {
  {0,     0,    0,  0, 1500},  // press start
  {300,   300,  0,  0, 0},     // cranking
  {1200,  300,  0,  0, 0},
  {1600,  1350, 0,  0, 0},     // idle (manual spec 1,350 rpm)
  {12000, 1350, 0,  0, 0},
  {20000, 6800, 45, 0, 0},     // accelerate
  {50000, 7000, 52, 0, 0},     // cruise
  {58000, 3000, 15, 0, 0},     // back off
  {62000, 1350, 0,  0, 0},
  {75000, 1350, 0,  0, 0},
  {75100, 0,    0,  0, 0},     // lanyard pulled
  {76000, 0,    0,  0, 0},
};

const Key ALARMS[] = {
  {0,     0,    0,  0, 1500},
  {300,   300,  0,  0, 0},
  {1200,  300,  0,  0, 0},
  {1600,  1350, 0,  0, 0},
  {8000,  1350, 0,  F_OH1, 0},          // overheat 1
  {18000, 1350, 0,  F_OH1 | F_OH2, 0},  // overheat 2
  {26000, 1350, 0,  0, 0},
  {32000, 1350, 0,  F_EXH, 0},          // exhaust temperature
  {40000, 1350, 0,  0, 0},
  {46000, 1350, 0,  0, 0},
  {46100, 0,    0,  0, 0},
  {47000, 0,    0,  0, 0},
};

const Key SWEEP[] = {
  {0,     0,    0,  0, 1500},
  {1500,  1350, 0,  0, 0},
  {5000,  1350, 0,  0, 0},
  {35000, 9000, 70, 0, 0},     // full tach and paddle range
  {38000, 9000, 70, 0, 0},
  {68000, 1350, 0,  0, 0},
  {72000, 1350, 0,  0, 0},
  {72100, 0,    0,  0, 0},
  {73000, 0,    0,  0, 0},
};

const Key STALL[] = {
  {0,     0,    0,  0, 1500},
  {1500,  1350, 0,  0, 0},
  {6000,  1350, 0,  0, 0},
  {10000, 4000, 20, 0, 0},
  {20000, 4000, 20, 0, 0},
  {20100, 0,    20, 0, 0},     // engine dies, ski still coasting
  {26000, 0,    0,  0, 0},     // paddle wheel winds down
  {27000, 0,    0,  0, 0},
};

struct Scenario { const char *name; const Key *keys; size_t n; const char *about; };
const Scenario SCENARIOS[] = {
  {"ride",   RIDE,   sizeof(RIDE) / sizeof(Key),   "start, idle, ride at 52 mph, idle, lanyard off (76 s)"},
  {"alarms", ALARMS, sizeof(ALARMS) / sizeof(Key), "idle with overheat 1, overheat 2, then exhaust warnings (47 s)"},
  {"sweep",  SWEEP,  sizeof(SWEEP) / sizeof(Key),  "ramp to 9000 rpm and 70 mph and back (73 s)"},
  {"stall",  STALL,  sizeof(STALL) / sizeof(Key),  "engine dies at 20 mph while the paddle coasts down (27 s)"},
};

const Scenario *active = nullptr;
size_t keyIdx = 0;
uint32_t scenStart = 0;
bool loopScenarios = false;
const Scenario *loopNext = nullptr;
uint32_t loopRestartAt = 0;

WebServer server(80);

// ---- outputs -------------------------------------------------------------
void pressStart(uint32_t ms) {
  ms = min(ms, MAX_START_MS);
  digitalWrite(PIN_START, HIGH);
  startReleaseAt = millis() + ms;
  if (startReleaseAt == 0) startReleaseAt = 1;
}

// hz below 0.5 stops the pulses and rests the line high or low. The ULN inverts:
// duty 0 turns its output off, so the pull-up takes the line high; fully on
// pulls the line low. Setting lastHz to -1 forces the level to be written again.
void setPulse(int pin, float hz, float &lastHz, bool restHigh) {
  if (hz < 0.5f) {
    if (lastHz != 0) ledcWrite(pin, restHigh ? 0 : DUTY_ON);
    lastHz = 0;
    return;
  }
  float step = max(0.5f, lastHz * 0.002f);
  if (lastHz <= 0 || fabsf(hz - lastHz) >= step) {
    ledcChangeFrequency(pin, (uint32_t)lroundf(hz), RES_BITS);
    ledcWrite(pin, DUTY_50);
    lastHz = hz;
  }
}

void updateOutputs() {
  float rpm = sim.rpm;
  if (sim.jitter && rpm > 500) rpm *= jitterFactor;
  setPulse(PIN_TACH, rpm * sim.ppr / 60.0f, tachHzOut, sim.tachRestHigh);
  setPulse(PIN_SPD, sim.mph * sim.hzPerMph, spdHzOut, true);
  digitalWrite(PIN_OH1, sim.oh1);  // HIGH -> ULN sinks -> line pulled low, as the CDI does
  digitalWrite(PIN_OH2, sim.oh2);
  digitalWrite(PIN_EXH, sim.exh);
}

// ---- scenario runner -----------------------------------------------------
const Scenario *findScenario(const String &name) {
  for (const Scenario &s : SCENARIOS)
    if (name.equalsIgnoreCase(s.name)) return &s;
  return nullptr;
}

bool runScenario(const String &name) {
  const Scenario *s = findScenario(name);
  if (!s) return false;
  active = s;
  keyIdx = 0;
  scenStart = millis();
  loopNext = nullptr;
  Serial.printf("running %s: %s\n", s->name, s->about);
  return true;
}

void stopScenario() {
  active = nullptr;
  loopNext = nullptr;
}

void setTachRest(bool high) {
  sim.tachRestHigh = high;
  if (tachHzOut == 0) tachHzOut = -1;  // stopped: apply the new level at the next update
}

void engineOff() {
  stopScenario();
  sim.rpm = 0;
  sim.mph = 0;
  sim.oh1 = sim.oh2 = sim.exh = false;
}

void updateScenario() {
  if (!active) {
    if (loopNext && (int32_t)(millis() - loopRestartAt) >= 0) runScenario(loopNext->name);
    return;
  }
  uint32_t t = millis() - scenStart;
  while (keyIdx < active->n && active->keys[keyIdx].t <= t) {
    const Key &k = active->keys[keyIdx];
    if (k.startMs) pressStart(k.startMs);
    sim.oh1 = k.flags & F_OH1;
    sim.oh2 = k.flags & F_OH2;
    sim.exh = k.flags & F_EXH;
    keyIdx++;
  }
  if (keyIdx >= active->n) {
    const Key &last = active->keys[active->n - 1];
    sim.rpm = last.rpm;
    sim.mph = last.mph;
    Serial.printf("%s done\n", active->name);
    const Scenario *finished = active;
    active = nullptr;
    if (loopScenarios) {
      loopNext = finished;
      loopRestartAt = millis() + LOOP_GAP_MS;
      Serial.printf("looping: %s again in %lu s\n", finished->name, (unsigned long)(LOOP_GAP_MS / 1000));
    }
    return;
  }
  const Key &a = active->keys[keyIdx - 1];
  const Key &b = active->keys[keyIdx];
  float f = (float)(t - a.t) / (float)(b.t - a.t);
  sim.rpm = a.rpm + (b.rpm - a.rpm) * f;
  sim.mph = a.mph + (b.mph - a.mph) * f;
}

// ---- status --------------------------------------------------------------
String stateJson() {
  char buf[416];
  snprintf(buf, sizeof buf,
           "{\"rpm\":%.0f,\"mph\":%.1f,\"ppr\":%.2f,\"hzPerMph\":%.2f,\"tachHz\":%.1f,\"spdHz\":%.1f,"
           "\"oh1\":%d,\"oh2\":%d,\"exh\":%d,\"start\":%d,\"jitter\":%d,\"tachRest\":%d,\"loop\":%d,\"scenario\":\"%s\"}",
           sim.rpm, sim.mph, sim.ppr, sim.hzPerMph, max(tachHzOut, 0.0f), spdHzOut,
           sim.oh1, sim.oh2, sim.exh, startReleaseAt != 0, sim.jitter, sim.tachRestHigh, loopScenarios,
           active ? active->name : (loopNext ? "waiting to loop" : ""));
  return buf;
}

void printStatus() {
  Serial.printf("rpm %.0f (tach %.1f Hz at %.2f ppr)  mph %.1f (paddle %.1f Hz at %.2f Hz/mph)\n",
                sim.rpm, max(tachHzOut, 0.0f), sim.ppr, sim.mph, spdHzOut, sim.hzPerMph);
  Serial.printf("oh1 %d  oh2 %d  exh %d  start %s  jitter %d  tach rests %s  loop %d  scenario %s\n",
                sim.oh1, sim.oh2, sim.exh, startReleaseAt ? "held" : "released", sim.jitter,
                sim.tachRestHigh ? "high" : "low",
                loopScenarios, active ? active->name : (loopNext ? "waiting to loop" : "none"));
}

void printHelp() {
  Serial.println(F(
    "\nGP1200R ski simulator commands:\n"
    "  rpm <n>         engine speed (stops any scenario)\n"
    "  mph <n>         water speed for the paddle wheel (stops any scenario)\n"
    "  ppr <n>         tach pulses per crank turn (default 3)\n"
    "  hzpermph <n>    paddle pulses per second per mph (default 2)\n"
    "  oh1|oh2|exh <0|1>  warning lines (1 = CDI pulls the line low)\n"
    "  start [ms]      press the start button (default 1500 ms, max 5000)\n"
    "  run <name>      ride | alarms | sweep | stall\n"
    "  loop <0|1>      repeat the scenario every 90 s after it ends (soak test)\n"
    "  jitter <0|1>    +-0.8% rpm wobble while running\n"
    "  tachrest <0|1>  tach line level with the engine stopped: 0 low (default), 1 high\n"
    "  off             engine off: rpm 0, mph 0, warnings cleared\n"
    "  status          show the current outputs\n"
    "Web control: join Wi-Fi GP1200R-SIM (jetski123), open http://192.168.4.1\n"));
}

// ---- serial commands -----------------------------------------------------
void handleCommand(String line) {
  line.trim();
  if (!line.length()) return;
  int sp = line.indexOf(' ');
  String cmd = sp < 0 ? line : line.substring(0, sp);
  String arg = sp < 0 ? "" : line.substring(sp + 1);
  cmd.toLowerCase();
  arg.trim();
  float v = arg.toFloat();

  if (cmd == "rpm")           { stopScenario(); sim.rpm = constrain(v, 0, 12000); }
  else if (cmd == "mph")      { stopScenario(); sim.mph = constrain(v, 0, 90); }
  else if (cmd == "ppr")      { if (v > 0) sim.ppr = v; }
  else if (cmd == "hzpermph") { if (v > 0) sim.hzPerMph = v; }
  else if (cmd == "oh1")      sim.oh1 = v != 0;
  else if (cmd == "oh2")      sim.oh2 = v != 0;
  else if (cmd == "exh")      sim.exh = v != 0;
  else if (cmd == "start")    pressStart(arg.length() ? (uint32_t)v : 1500);
  else if (cmd == "run")      { if (!runScenario(arg)) Serial.println("unknown scenario: " + arg); return; }
  else if (cmd == "loop")     loopScenarios = v != 0;
  else if (cmd == "jitter")   sim.jitter = v != 0;
  else if (cmd == "tachrest") setTachRest(v != 0);
  else if (cmd == "off" || cmd == "stop") engineOff();
  else if (cmd == "status")   { printStatus(); return; }
  else if (cmd == "help")     { printHelp(); return; }
  else { Serial.println("unknown command, type help"); return; }
  printStatus();
}

// ---- web page ------------------------------------------------------------
const char PAGE[] PROGMEM = R"HTML(<!doctype html>
<html><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<title>GP1200R Simulator</title>
<style>
body{font-family:system-ui,sans-serif;margin:0;padding:16px;background:#111816;color:#e2e7e4;max-width:560px}
h1{font-size:22px;margin:0 0 12px}
fieldset{border:1px solid #2d3634;border-radius:6px;margin:0 0 14px;padding:10px 12px}
legend{color:#98a39e;font-size:13px;padding:0 4px}
label{display:flex;align-items:center;gap:10px;margin:6px 0}
input[type=range]{flex:1}
input[type=number]{width:80px;background:#1a2120;color:inherit;border:1px solid #2d3634;padding:4px}
button{background:#1f5a82;color:#fff;border:0;border-radius:5px;padding:10px 14px;margin:4px 4px 4px 0;font-size:15px}
button.off{background:#9b3b1d}
.out{font-family:ui-monospace,Consolas,monospace;font-size:14px;color:#72b2de;white-space:pre-wrap}
b.v{min-width:56px;text-align:right;font-variant-numeric:tabular-nums}
</style></head><body>
<h1>GP1200R ski simulator</h1>
<fieldset><legend>Engine and water speed</legend>
<label>rpm <input id="rpm" type="range" min="0" max="9000" step="50" value="0"><b class="v" id="rpmv">0</b></label>
<label>mph <input id="mph" type="range" min="0" max="70" step="1" value="0"><b class="v" id="mphv">0</b></label>
<button onclick="go('/start?ms=1500')">Press start</button><button class="off" onclick="go('/off')">Engine off</button>
</fieldset>
<fieldset><legend>CDI warning lines</legend>
<label><input type="checkbox" id="oh1"> Overheat 1 (Gy/B)</label>
<label><input type="checkbox" id="oh2"> Overheat 2 (Gy/R)</label>
<label><input type="checkbox" id="exh"> Exhaust temp (Gy/Y)</label>
</fieldset>
<fieldset><legend>Scenarios</legend>
<button onclick="go('/run?name=ride')">Ride</button><button onclick="go('/run?name=alarms')">Alarms</button>
<button onclick="go('/run?name=sweep')">Sweep</button><button onclick="go('/run?name=stall')">Stall</button>
<label><input type="checkbox" id="loop"> Loop every 90 s (soak test)</label>
</fieldset>
<fieldset><legend>Calibration</legend>
<label>tach pulses per turn <input id="ppr" type="number" step="0.5" min="0.5"></label>
<label>paddle Hz per mph <input id="hzPerMph" type="number" step="0.1" min="0.1"></label>
<label><input type="checkbox" id="jitter"> rpm jitter</label>
<label><input type="checkbox" id="tachRest"> tach line rests high when stopped</label>
</fieldset>
<div class="out" id="out">connecting...</div>
<script>
const $=id=>document.getElementById(id);
let dragging=false;
function go(u){fetch(u).then(r=>r.json()).then(show).catch(()=>{});}
function show(s){
  $('out').textContent=`rpm ${s.rpm}  (tach ${s.tachHz} Hz)\nmph ${s.mph}  (paddle ${s.spdHz} Hz)\nstart ${s.start?'HELD':'released'}\nscenario ${s.scenario||'none'}`;
  if(!dragging){$('rpm').value=s.rpm;$('rpmv').textContent=s.rpm;$('mph').value=s.mph;$('mphv').textContent=Math.round(s.mph);}
  for(const k of ['oh1','oh2','exh','jitter','tachRest','loop'])$(k).checked=!!s[k];
  if(document.activeElement!==$('ppr'))$('ppr').value=s.ppr;
  if(document.activeElement!==$('hzPerMph'))$('hzPerMph').value=s.hzPerMph;
}
for(const k of ['rpm','mph']){
  $(k).addEventListener('input',e=>{dragging=true;$(k+'v').textContent=e.target.value;go(`/set?${k}=${e.target.value}`);});
  $(k).addEventListener('change',()=>{dragging=false;});
}
for(const k of ['oh1','oh2','exh','jitter','tachRest','loop'])$(k).addEventListener('change',e=>go(`/set?${k}=${e.target.checked?1:0}`));
for(const k of ['ppr','hzPerMph'])$(k).addEventListener('change',e=>go(`/set?${k}=${e.target.value}`));
setInterval(()=>go('/state'),500);go('/state');
</script></body></html>)HTML";

void sendState() { server.send(200, "application/json", stateJson()); }

void setupWeb() {
  server.on("/", [] { server.send_P(200, "text/html", PAGE); });
  server.on("/state", sendState);
  server.on("/set", [] {
    if (server.hasArg("rpm")) { stopScenario(); sim.rpm = constrain(server.arg("rpm").toFloat(), 0, 12000); }
    if (server.hasArg("mph")) { stopScenario(); sim.mph = constrain(server.arg("mph").toFloat(), 0, 90); }
    if (server.hasArg("ppr") && server.arg("ppr").toFloat() > 0) sim.ppr = server.arg("ppr").toFloat();
    if (server.hasArg("hzPerMph") && server.arg("hzPerMph").toFloat() > 0) sim.hzPerMph = server.arg("hzPerMph").toFloat();
    if (server.hasArg("oh1")) sim.oh1 = server.arg("oh1").toInt();
    if (server.hasArg("oh2")) sim.oh2 = server.arg("oh2").toInt();
    if (server.hasArg("exh")) sim.exh = server.arg("exh").toInt();
    if (server.hasArg("jitter")) sim.jitter = server.arg("jitter").toInt();
    if (server.hasArg("tachRest")) setTachRest(server.arg("tachRest").toInt());
    if (server.hasArg("loop")) loopScenarios = server.arg("loop").toInt();
    sendState();
  });
  server.on("/start", [] {
    pressStart(server.hasArg("ms") ? server.arg("ms").toInt() : 1500);
    sendState();
  });
  server.on("/run", [] {
    if (!runScenario(server.arg("name"))) { server.send(404, "text/plain", "unknown scenario"); return; }
    sendState();
  });
  server.on("/off", [] { engineOff(); sendState(); });
  server.begin();
}

// ---- main ----------------------------------------------------------------
void setup() {
  Serial.begin(115200);
  for (int p : {PIN_OH1, PIN_OH2, PIN_EXH, PIN_START}) {
    pinMode(p, OUTPUT);
    digitalWrite(p, LOW);
  }
  ledcAttachChannel(PIN_TACH, ATTACH_HZ_TACH, RES_BITS, CH_TACH);
  ledcAttachChannel(PIN_SPD, ATTACH_HZ_SPD, RES_BITS, CH_SPD);
  ledcWrite(PIN_TACH, sim.tachRestHigh ? 0 : DUTY_ON);
  ledcWrite(PIN_SPD, 0);

  WiFi.softAP(AP_SSID, AP_PASS);
  setupWeb();
  printHelp();
  Serial.printf("Wi-Fi up: %s at %s\n", AP_SSID, WiFi.softAPIP().toString().c_str());
}

void loop() {
  static String line;
  while (Serial.available()) {
    char c = Serial.read();
    if (c == '\n' || c == '\r') { handleCommand(line); line = ""; }
    else if (line.length() < 80) line += c;
  }

  server.handleClient();
  updateScenario();

  if (startReleaseAt && (int32_t)(millis() - startReleaseAt) >= 0) {
    digitalWrite(PIN_START, LOW);
    startReleaseAt = 0;
  }

  static uint32_t lastJitter = 0, lastOut = 0;
  uint32_t now = millis();
  if (now - lastJitter >= 100) {
    lastJitter = now;
    jitterFactor = 1.0f + random(-80, 81) / 10000.0f;
  }
  if (now - lastOut >= OUTPUT_PERIOD) {
    lastOut = now;
    updateOutputs();
  }
}
