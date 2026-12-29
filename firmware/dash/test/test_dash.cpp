// Runs the dash logic on a PC against made-up sensor readings, including the ski
// simulator's scenarios. See README.md in the folder above for how to run it.
#include <math.h>
#include <stdio.h>
#include <string.h>

#include <string>

#include "../src/core/dash_core.h"
#include "../src/core/demo.h"
#include "../src/core/gpx.h"

static int failures = 0, checks = 0;
#define CHECK(cond) \
  do { checks++; if (!(cond)) { failures++; printf("FAIL line %d: %s\n", __LINE__, #cond); } } while (0)
#define NEAR(actual, expected, tolerance) \
  do { checks++; double a_ = (actual), e_ = (expected); \
    if (!(fabs(a_ - e_) <= (tolerance))) { failures++; \
      printf("FAIL line %d: %s is %g, expected %g within %g\n", __LINE__, #actual, a_, e_, (double)(tolerance)); } } while (0)

static float pullup(float ohms, float r = 1000) { return 3.3f * ohms / (ohms + r); }

// A pretend ski wired to the dash. It makes real pulse trains, not just numbers.
struct Bench {
  DashCore core;
  RawInputs in;
  PulseMeter tach, paddle;
  uint32_t now = 1000;
  double tachNext = 0, paddleNext = 0;
  float rpm = 0, paddleMph = 0, ppr = 3, hzPerMph = 2;
  bool tachUneven = false;
  int pulse = 0, saves = 0;
  uint32_t buzzerOnMs = 0;
  bool autoSave = true;
  Totals flash;                 // what a power cut would leave behind

  explicit Bench(const Totals &saved = Totals(), bool resumed = false) : flash(saved) {
    in.adcOk = in.switchesOk = in.imuOk = in.gpsOk = true;
    in.adc[0] = pullup(200);
    in.adc[1] = 0;
    in.adc[2] = (12.6f - 0.4f) / 5.7f;
    in.adc[3] = 1.65f;
    in.accel = {0, 0, 1};
    core.begin(saved, resumed, now);
  }

  void train(PulseMeter &m, double &next, float hz, bool uneven) {
    double end = now * 1000.0;
    if (hz <= 0) { next = 0; return; }
    if (next == 0) next = end;
    while (next <= end) {
      m.onEdge((int64_t)next);
      double period = 1e6 / hz;
      if (uneven) period *= (pulse++ % 3 == 0) ? 1.6 : 0.7;  // three uneven gaps per turn
      next += period;
    }
  }

  void run(uint32_t ms) {
    for (uint32_t end = now + ms; now != end;) {
      now += 20;
      train(tach, tachNext, rpm * ppr / 60, tachUneven);
      train(paddle, paddleNext, paddleMph * hzPerMph, false);
      tach.stopUs = (int32_t)(core.settings.stopMs * 1000);
      in.tach = tach.read(now * 1000LL, (int)lroundf(core.settings.ppr));
      in.paddle = paddle.read(now * 1000LL, 2);
      in.gpsNew = in.gpsOk && now % 200 == 0;
      core.update(in, now);
      if (core.buzzer) buzzerOnMs += 20;
      if (core.saveDue() && autoSave) { flash = core.state.totals; saves++; core.saved(now); }
    }
  }
  void lock(float mph) { in.gps.lock = true; in.gps.mph = mph; in.gps.speedAccMph = 0.5f; in.gps.sats = 9; }
  void press1() { in.btn1 = true; run(100); in.btn1 = false; run(100); }
  void hold2() { in.btn2 = true; run(1300); in.btn2 = false; run(100); }
  void startEngine() { in.start = true; rpm = 300; run(1200); in.start = false; rpm = 1350; run(1500); }
  const DashState &st() { return core.state; }
};

static void testTach() {
  for (float ppr : {1.0f, 2.0f, 3.0f, 6.0f})
    for (float rpm : {1350.0f, 3000.0f, 6000.0f, 9000.0f})
      for (bool uneven : {false, true}) {
        if (uneven && ppr != 3) continue;
        Bench b;
        b.core.settings.ppr = b.ppr = ppr;
        b.rpm = rpm;
        b.tachUneven = uneven;
        b.run(3000);
        for (int i = 0; i < 50; i++) { b.run(20); NEAR(b.st().rpm, rpm, rpm * 0.01); }  // SNS-1
      }
  // SNS-3: the reading follows the setting.
  Bench b;
  b.rpm = 3000;
  b.core.settings.ppr = 6;
  b.run(2000);
  NEAR(b.st().rpm, 1500, 15);
}

static void testTachNoise() {
  Bench b;
  b.rpm = 6000;
  b.run(2000);
  // Extra edges 100 us after real ones are dropped.
  PulseMeter m;
  for (int i = 0; i < 100; i++) { m.onEdge(i * 3333); m.onEdge(i * 3333 + 100); }
  NEAR(m.read(99 * 3333 + 200, 3).hz, 300, 1);
  // One or two stray edges with the engine off aren't an engine.
  Bench quiet;
  quiet.tach.onEdge(quiet.now * 1000LL + 5000);
  quiet.tach.onEdge(quiet.now * 1000LL + 9000);
  quiet.run(200);
  CHECK(!quiet.st().tachPresent);
}

static void testPaddle() {
  for (float mph : {5.0f, 20.0f, 50.0f, 70.0f}) {
    Bench b;
    b.paddleMph = mph;
    b.run(3000);
    NEAR(b.st().paddleMph, mph, 1);  // SNS-4
  }
}

static void testAnalog() {
  Settings s;
  NEAR(fuelPercent(pullupResistance(pullup(0), 1000), s), 100, 0.1);
  NEAR(fuelPercent(pullupResistance(pullup(780), 1000), s), 0, 0.5);
  NEAR(fuelPercent(pullupResistance(pullup(400), 1000), s), 48.7, 1);
  CHECK(decodeOil(pullup(3), s) == OilLevel::full);
  CHECK(decodeOil(pullup(97), s) == OilLevel::mid && decodeOil(pullup(103), s) == OilLevel::mid);
  CHECK(decodeOil(pullup(292), s) == OilLevel::low);
  CHECK(decodeOil(3.3f, s) == OilLevel::low);  // SNS-11
  float f;
  CHECK(waterTempF(pullup(33600, 10000), f)); NEAR(f, 32, 1);
  CHECK(waterTempF(pullup(707, 10000), f)); NEAR(f, 211, 1);
  CHECK(!waterTempF(3.3f, f) && !waterTempF(0, f));

  // SNS-12: one calibration point corrects 1 % resistors well enough at the others.
  Bench b;
  const float ratio = 5.7f * 1.015f, drop = 0.35f;
  b.in.adc[2] = (12.6f - drop) / ratio;
  b.run(5000);
  CHECK(b.core.calibrateBattery(12.6f));
  for (float v : {11.5f, 12.6f, 14.4f}) {
    b.in.adc[2] = (v - drop) / ratio;
    b.run(5000);
    NEAR(b.st().battV, v, 0.1);
  }
}

static void testFuel() {
  Bench b;
  b.in.adc[0] = pullup(390);
  b.run(1000);
  NEAR(b.st().fuelPercent, 50, 1);
  // SNS-9: waves.
  for (int i = 0; i < 40; i++) {
    b.in.adc[0] = pullup(i % 2 ? 200 : 580);
    b.run(500);
    NEAR(b.st().fuelPercent, 50, 3);
  }
  // A short break between the sender's steps changes nothing; a lasting one is empty.
  b.in.adc[0] = 3.3f; b.run(1000);
  NEAR(b.st().fuelPercent, 50, 3);
  CHECK(!b.st().lowFuel);
  b.core.stayAwake = true;
  b.run(10000);
  NEAR(b.st().fuelPercent, 0, 0.1);
  CHECK(b.st().lowFuel);
  b.in.adc[0] = pullup(700);  // 10 %
  b.run(10000);
  CHECK(b.st().lowFuel);
  b.in.adc[0] = pullup(100);
  b.run(60000);
  CHECK(!b.st().lowFuel);
  CHECK(b.core.calibrateFuel(true));
  NEAR(b.core.settings.fuelFull, 100, 1);
}

// The simulator's "ride" scenario.
static void testRide() {
  Bench b;
  CHECK(b.core.hold);
  b.run(500);
  CHECK(b.st().mode == Mode::buttonWake && b.st().screen == Screen::status);
  b.in.start = true; b.rpm = 300;
  b.run(1200);
  CHECK(b.st().mode == Mode::buttonWake);  // cranking isn't a ride
  b.in.start = false; b.rpm = 1350;
  b.run(1000);
  CHECK(b.st().mode == Mode::running && b.st().screen == Screen::gauges);
  CHECK(!b.st().speedValid);  // DSP-3
  b.lock(52); b.rpm = 6900;
  b.run(60000);
  NEAR(b.st().totals.ride.miles, 52 / 60.0, 0.01);
  NEAR(b.st().totals.ride.topMph, 52, 0.1);
  b.lock(0); b.rpm = 0;
  uint32_t stopped = b.now;
  b.run(2200);
  CHECK(b.st().mode == Mode::afterRide && b.st().screen == Screen::summary);
  CHECK(b.flash.ride.seconds >= 60);
  while (b.core.hold && b.now - stopped < 100000) b.run(20);
  NEAR((b.now - stopped) / 1000.0, 60, 1);  // PWR-6
  CHECK(!b.core.buzzer && !b.core.backlight && !b.flash.rideActive);
  b.run(5000);
  CHECK(!b.core.hold);

  // DAT-6: the next wake shows that ride, and pressing nothing switches off in 60 s.
  Bench later(b.flash);
  later.in.btn1 = true;
  later.run(500);
  CHECK(later.st().screen == Screen::status);  // the wake press doesn't change the screen
  later.in.btn1 = false;
  later.run(100);
  CHECK(later.st().totals.ride.seconds >= 60);
  uint32_t woke = later.now;
  while (later.core.hold && later.now - woke < 100000) later.run(20);
  NEAR((later.now - woke) / 1000.0, 60, 1);  // PWR-16
  CHECK(later.flash.ride.seconds >= 60);
}

static void testSlowIdleCountsAsStarted() {
  Bench b;
  b.ppr = 1;  // the setting says 3, so 1350 rpm reads as 450
  b.rpm = 1350;
  b.run(9000);
  CHECK(b.st().mode == Mode::buttonWake);
  b.run(3000);
  CHECK(b.st().mode == Mode::running);
}

static void testStallAndRestart() {
  Bench b;
  b.startEngine();
  b.lock(20); b.rpm = 4000;
  b.run(10000);
  float before = b.st().totals.ride.miles;
  b.rpm = 0;
  b.run(4000);
  CHECK(b.st().mode == Mode::afterRide);
  CHECK(b.st().totals.ride.miles > before);  // still coasting
  b.lock(0);
  b.run(20000);
  b.startEngine();
  CHECK(b.st().mode == Mode::running);
  CHECK(b.st().totals.ride.seconds >= 12);  // the same ride carries on
}

static void testWarnings() {
  Bench b;
  b.in.oh1 = b.in.oh2 = b.in.exh = true;  // lines low with the engine off
  b.run(3000);
  CHECK(b.st().alert == Alert::none && b.buzzerOnMs == 0);  // ALM-6
  b.in.oh1 = b.in.oh2 = b.in.exh = false;
  b.startEngine();

  b.in.oh1 = true; b.run(1000);
  CHECK(b.st().alert == Alert::warning && b.st().overheat1);  // ALM-2
  b.buzzerOnMs = 0; b.run(8000);
  NEAR(b.buzzerOnMs, 4000, 100);
  b.in.oh2 = true; b.run(1000);
  CHECK(b.st().alert == Alert::overheat);  // ALM-1
  b.buzzerOnMs = 0; b.run(2000);
  CHECK(b.buzzerOnMs == 2000);
  b.in.oh1 = b.in.oh2 = false; b.run(1000);
  CHECK(b.st().alert == Alert::none);
  b.in.exh = true; b.run(1000);
  CHECK(b.st().alert == Alert::warning && b.st().exhaust);  // ALM-3
  b.in.exh = false; b.run(1000);
  b.in.exh = true; b.run(60); b.in.exh = false; b.run(400);  // a noise spike
  CHECK(b.st().alert == Alert::none);
  b.in.adc[1] = 3.3f; b.run(4000);
  CHECK(b.st().lowOil && b.st().alert == Alert::warning);  // ALM-4
  b.in.oh2 = true; b.run(500);
  b.rpm = 0; b.run(3000);
  CHECK(b.st().alert == Alert::warning);  // overheat ignored once stopped, oil isn't
}

static void testLowBattery() {
  Bench b;
  b.run(1000);
  b.in.adc[2] = (9.5f - 0.4f) / 5.7f;
  b.in.start = true; b.run(15000);
  CHECK(b.st().mode == Mode::buttonWake);  // not while start is held
  b.in.start = false; b.run(9000);
  CHECK(b.st().mode == Mode::buttonWake);
  b.in.adc[2] = (11.0f - 0.4f) / 5.7f; b.run(2000);  // a recovery restarts the 10 s
  b.in.adc[2] = (9.5f - 0.4f) / 5.7f; b.run(9500);
  CHECK(b.st().mode == Mode::buttonWake);
  b.run(2500);
  CHECK(b.st().mode == Mode::shuttingDown && b.st().lowBattery && !b.core.hold);

  Bench engine;
  engine.startEngine();
  engine.in.adc[2] = (9.5f - 0.4f) / 5.7f;
  engine.run(30000);
  CHECK(engine.st().mode == Mode::running);
}

static void testShutdownEdges() {
  // A save that never finishes must not hold the power on.
  Bench b;
  b.autoSave = false;
  b.run(61000);
  CHECK(b.st().mode == Mode::shuttingDown && b.core.hold);
  b.run(3500);
  CHECK(!b.core.hold);
  // T14: a wake input during shutdown brings it back.
  b.autoSave = true;
  b.press1();
  CHECK(b.core.hold && b.core.backlight && b.st().mode == Mode::buttonWake);
  // The bench command keeps it on.
  b.core.stayAwake = true;
  b.run(200000);
  CHECK(b.core.hold);
}

static void testPowerCut() {
  Bench b;
  b.startEngine();
  b.lock(60); b.rpm = 6000;
  b.run(600000);
  for (int i = 0; i < 40; i++) {
    b.run(1700);
    const Totals &live = b.st().totals;
    CHECK(live.engineSeconds - b.flash.engineSeconds <= 31);  // DAT-1
    CHECK(live.odometerMiles - b.flash.odometerMiles <= 31 / 60.0);
  }
  CHECK(b.flash.rideActive);
  NEAR(b.st().totals.engineSeconds, 670, 5);

  // The chip restarts by itself mid-ride: the ride carries on.
  uint32_t seconds = b.flash.ride.seconds;
  Bench restarted(b.flash, true);
  restarted.rpm = 6000;
  restarted.run(2000);
  CHECK(restarted.st().mode == Mode::running && restarted.st().totals.ride.seconds >= seconds);
  // Power came back later: the cut-off ride is the last ride, and a new one starts at 0.
  Bench fresh(b.flash);
  fresh.run(1000);
  CHECK(fresh.st().totals.ride.seconds == seconds && !fresh.st().totals.rideActive);
  fresh.startEngine();
  CHECK(fresh.st().totals.ride.seconds < 5);
  // Starting again from its own totals, as leaving the demo does, keeps them.
  double hours = fresh.st().totals.engineSeconds;
  fresh.core.begin(fresh.core.state.totals, false, fresh.now);
  CHECK(hours > 0 && fresh.st().totals.engineSeconds == hours);
  // Data from a different version is not trusted.
  Totals odd = b.flash;
  odd.version = 99;
  CHECK(Bench(odd).st().totals.engineSeconds == 0);
}

static void testButtons() {
  Bench b;
  b.startEngine();
  b.lock(30); b.run(30000);
  b.press1(); CHECK(b.st().screen == Screen::motion);
  b.press1(); CHECK(b.st().screen == Screen::details);
  b.press1(); CHECK(b.st().screen == Screen::gauges);
  double odo = b.st().totals.odometerMiles;
  CHECK(b.st().totals.tripMiles > 0.2);
  b.in.btn2 = true; b.run(300); b.in.btn2 = false; b.run(100);
  CHECK(b.st().totals.tripMiles > 0.2);  // too short
  b.lock(0);
  b.hold2();
  CHECK(b.st().totals.tripMiles == 0 && b.flash.tripMiles == 0);  // DAT-2
  CHECK(b.st().totals.odometerMiles >= odo);
}

static void testWifi() {
  Bench b;
  b.run(200);
  for (int i = 0; i < 3; i++) b.press1();
  CHECK(b.st().screen == Screen::download);
  double trip = b.st().totals.tripMiles;
  b.in.wifiActivityMs = 1000000000;
  b.hold2();
  CHECK(b.core.wifiWanted && b.st().totals.tripMiles == trip);
  b.run(280000);
  CHECK(b.core.wifiWanted && b.core.hold);
  b.in.wifiActivityMs = 0; b.run(20); b.in.wifiActivityMs = 1000000000;
  b.run(280000);
  CHECK(b.core.wifiWanted);
  b.run(30000);
  CHECK(!b.core.wifiWanted);
  b.run(61000);
  CHECK(!b.core.hold);

  Bench e;
  e.run(200);
  for (int i = 0; i < 3; i++) e.press1();
  e.hold2();
  CHECK(e.core.wifiWanted);
  e.startEngine();
  CHECK(!e.core.wifiWanted && e.st().screen == Screen::gauges);
}

static void testGpsLoss() {
  Bench b;
  b.startEngine();
  b.lock(40); b.paddleMph = 38; b.run(5000);
  CHECK(b.st().speedValid);
  b.in.gpsOk = false;  // unplugged: the last fix goes stale
  b.run(2000);
  CHECK(!b.st().speedValid);
  b.run(5000);
  CHECK(!b.st().gpsOk);
  b.core.settings.paddleBackup = 1;
  b.run(100);
  CHECK(b.st().speedValid && b.st().speedFromPaddle);
  NEAR(b.st().mph, 38, 1);
}

static void testPaddleLearning() {
  Bench b;
  b.startEngine();
  b.hzPerMph = 3.1f;
  b.rpm = 6000;
  for (int i = 0; i < 15; i++) {
    b.paddleMph = 35 + i; b.lock(35 + i);
    b.run(6000);
  }
  CHECK(b.core.settingsChanged);
  NEAR(b.core.settings.paddleHz, 3.1, 0.05);  // SNS-6
  // Turning or changing speed teaches it nothing.
  Bench t;
  t.startEngine();
  t.paddleMph = 40; t.hzPerMph = 3;
  for (int i = 0; i < 100; i++) { t.lock(40); t.in.gps.headingDeg = (i * 15) % 360; t.run(200); }
  for (int i = 0; i < 100; i++) { t.lock(20 + i % 40); t.run(200); }
  CHECK(t.core.settings.paddleN == 0);
}

static void testModuleFaults() {
  Bench b;
  b.startEngine();
  b.in.adcOk = b.in.switchesOk = b.in.imuOk = false;
  b.in.oh2 = true;  // stale data from a dead module
  b.run(3000);
  CHECK(!b.st().adcOk && !b.st().switchesOk && !b.st().fuelValid && !b.st().imuValid);
  CHECK(b.st().alert == Alert::none);
  CHECK(b.st().mode == Mode::running && b.core.hold);
}

static void testLean() {
  const float R = 57.29578f, G = 9.80665f;
  // Mounted leaning back 40 degrees; the ski is level.
  Motion m;
  Settings s;
  float p = 40 / R;
  auto mount = [p](Vec3 v) { return Vec3{v.x * cosf(p) - v.z * sinf(p), v.y, v.x * sinf(p) + v.z * cosf(p)}; };
  for (int i = 0; i < 200; i++) m.update(mount({0, 0, 1}), {}, 0, 0.02f, s);
  CHECK(m.level(s));
  // Lean right 30 degrees standing still.
  float l = 30 / R;
  m.reset();
  for (int i = 0; i < 500; i++) m.update(mount({0, sinf(l), cosf(l)}), {}, 0, 0.02f, s);
  NEAR(m.leanDeg, 30, 1);
  // A balanced 30 degree right turn at 30 mph, where the accelerometer alone reads 0.
  float v = 30 * 0.44704f, w = -G * tanf(l) / v * R;
  m.reset();
  m.update(mount({0, 0, 1}), {}, 30, 0.02f, s);
  for (int i = 0; i < 25; i++) m.update(mount({0, 0, 1}), mount({60, 0, 0}), 30, 0.02f, s);  // roll in
  for (int i = 0; i < 500; i++)
    m.update(mount({0, 0, 1 / cosf(l)}), mount({0, w * sinf(l), w * cosf(l)}), 30, 0.02f, s);
  NEAR(m.leanDeg, 30, 3);
  NEAR(m.g, 1 / cosf(l), 0.02);
}

static void testUbx() {
  uint8_t msg[100] = {0xB5, 0x62, 0x01, 0x07, 92, 0};
  uint8_t *p = msg + 6;
  auto put = [p](int at, int32_t v) { for (int i = 0; i < 4; i++) p[at + i] = (uint32_t)v >> (8 * i); };
  p[4] = 2027 & 0xFF; p[5] = 2027 >> 8; p[6] = 5; p[7] = 1; p[8] = 14; p[9] = 3; p[10] = 22;
  p[11] = 7; p[20] = 3; p[21] = 1; p[23] = 12;
  put(24, -1223456789); put(28, 474567890); put(36, 12000); put(60, 22352); put(64, 9000000); put(68, 200);
  uint8_t a = 0, b = 0;
  for (int i = 2; i < 98; i++) { a += msg[i]; b += a; }
  msg[98] = a; msg[99] = b;
  UbxParser u;
  int got = 0;
  for (uint8_t junk : {0x24, 0xB5, 0xFF, 0xB5}) u.feed(junk);
  for (uint8_t c : msg) got += u.feed(c);
  for (int i = 0; i < 100; i++) got += u.feed(i == 40 ? msg[i] ^ 1 : msg[i]);  // damaged copy
  for (uint8_t c : msg) got += u.feed(c);
  CHECK(got == 2);
  CHECK(u.fix.lock && u.fix.sats == 12 && u.fix.lat == 474567890);
  NEAR(u.fix.mph, 50, 0.01);
  NEAR(u.fix.headingDeg, 90, 0.01);
  CHECK(u.fix.unixTime == 1809180202u);  // date -u -d "2027-05-01 14:03:22" +%s

  uint8_t cfg[80];
  size_t n = buildGpsConfig(cfg, sizeof cfg);
  CHECK(n == 6 + 4 + 3 * 5 + 2 * 6 + 2 && cfg[4] == n - 8);
  CHECK(buildGpsConfig(cfg, 20) == 0);

  TrackPoint tp, later;
  CHECK(makeTrackPoint(u.fix, tp));
  char text[512];
  CHECK(gpxPoint(text, sizeof text, tp, nullptr) > 0);
  CHECK(strstr(text, "lat=\"47.4567890\" lon=\"-122.3456789\"") && strstr(text, "2027-05-01T14:03:22Z"));
  CHECK(strstr(text, "<dash:speed>22.35<"));
  later = tp; later.time += 61;
  gpxPoint(text, sizeof text, later, &tp);
  CHECK(strncmp(text, "</trkseg>", 9) == 0);
}

static void testDemo() {
  Demo demo;
  DashCore core;
  RawInputs in;
  uint32_t now = 0;
  bool seenRun = false, seenSummary = false, seenOverheat = false, seenOil = false;
  float lean = 0;
  core.begin(Totals(), false, now);
  demo.start(now);
  for (; now < 300000; now += 20) {
    demo.step(now, in);
    core.update(in, now);
    if (core.saveDue()) core.saved(now);
    CHECK(core.hold);
    seenRun |= core.state.mode == Mode::running;
    seenSummary |= core.state.screen == Screen::summary;
    seenOverheat |= core.state.alert == Alert::overheat;
    seenOil |= core.state.lowOil;
    if (core.state.leanDeg > lean) lean = core.state.leanDeg;
  }
  CHECK(seenRun && seenSummary && seenOverheat && seenOil);
  NEAR(lean, 28, 6);
}

static void testSettings() {
  Settings s;
  CHECK(findSetting("ppr") && !findSetting("nope"));
  CHECK(!changeSetting(s, *findSetting("ppr"), 0) && s.ppr == 3);
  CHECK(!changeSetting(s, *findSetting("ppr"), NAN));
  CHECK(changeSetting(s, *findSetting("ppr"), 2) && s.ppr == 2);
  for (size_t i = 0; i < SETTING_COUNT; i++) {
    Settings d;
    CHECK(strlen(SETTINGS[i].name) <= 15);
    CHECK(changeSetting(d, SETTINGS[i], d.*SETTINGS[i].field));  // defaults are in range
  }
}

int main() {
  testTach(); testTachNoise(); testPaddle(); testAnalog(); testFuel(); testRide();
  testSlowIdleCountsAsStarted(); testStallAndRestart(); testWarnings(); testLowBattery();
  testShutdownEdges(); testPowerCut(); testButtons(); testWifi(); testGpsLoss();
  testPaddleLearning(); testModuleFaults(); testLean(); testUbx(); testDemo(); testSettings();
  printf("%d checks, %d failed\n", checks, failures);
  return failures != 0;
}
