#include "dash_core.h"

#include <math.h>

constexpr uint32_t SAVE_EVERY_MS = 30000;  // half of the 60 s that DAT-1 allows
constexpr uint32_t HOLD_TO_RESET_MS = 1000;
constexpr uint32_t GPS_STALE_MS = 1500;

// Which screens BTN1 steps through in each mode. The first is shown on entering it.
struct ScreenList { const Screen *screens; int count; };
static ScreenList screensFor(Mode m) {
  static const Screen RIDING[] = {Screen::gauges, Screen::motion, Screen::details};
  static const Screen STOPPED[] = {Screen::summary, Screen::gauges, Screen::details, Screen::download};
  static const Screen WOKEN[] = {Screen::status, Screen::gauges, Screen::details, Screen::download};
  return m == Mode::running ? ScreenList{RIDING, 3} : m == Mode::afterRide ? ScreenList{STOPPED, 4} : ScreenList{WOKEN, 4};
}

static float smooth(float from, float to, float dt, float tau) {
  float k = dt / tau;
  return from + (to - from) * (k > 1 ? 1 : k);
}

void DashCore::begin(Totals saved, bool resumed, uint32_t now) {
  state = DashState();
  if (saved.version == Totals::VERSION) state.totals = saved;
  // After a normal power-up, a ride marked active was cut short; it becomes the last ride.
  bool resuming = resumed && state.totals.rideActive;
  rideSeconds = state.totals.ride.seconds;
  if (!resuming) state.totals.rideActive = 0;
  lastUpdate = lastSave = now;
  modes.begin(now);
  startSession();
}

void DashCore::startSession() {
  hold = backlight = true;
  shutdownAt = 0;
  screenIndex = 0;
  wifiWanted = false;
}

void DashCore::saved(uint32_t now) {
  saveWanted = dirty = false;
  lastSave = now;
  if (modes.mode == Mode::shuttingDown) hold = false;  // T13: everything is stored
}

void DashCore::resetTrip(uint32_t now) {
  state.totals.tripMiles = 0;
  state.totals.tripTopMph = 0;
  tripResetAt = now;
  state.tripJustReset = true;
  saveWanted = true;
}

bool DashCore::calibrateBattery(float actualVolts) {
  if (!state.battValid || actualVolts < 6 || actualVolts > 17) return false;
  return changeSetting(settings, *findSetting("battOffset"), actualVolts - batterySense * settings.battGain);
}

bool DashCore::calibrateFuel(bool full) {
  if (!fuel.valid || fuel.ohms > 2000) return false;
  (full ? settings.fuelFull : settings.fuelEmpty) = fuel.ohms;
  return true;
}

void DashCore::handleButtons(const RawInputs &in, uint32_t now) {
  bool was1 = button1.get(), was2 = button2.get();
  bool now1 = button1.update(in.switchesOk && in.btn1, now), now2 = button2.update(in.switchesOk && in.btn2, now);
  // The press that woke the dash is still held at startup. Ignore it until released.
  if (in.switchesOk && !in.btn1) ready1 = true;
  if (in.switchesOk && !in.btn2) ready2 = true;
  press1 = now1 && !was1 && ready1;
  press2 = now2 && !was2 && ready2;
  if (press2) { press2At = now; held2 = false; }

  if (modes.mode == Mode::shuttingDown) return;
  if (press1) {
    screenIndex = (screenIndex + 1) % screensFor(modes.mode).count;
    wifiWanted = false;
  }
  // BTN2 acts when held for a second, so a bump can't wipe the trip.
  if (now2 && ready2 && !held2 && !press2 && now - press2At >= HOLD_TO_RESET_MS) {
    held2 = true;
    if (state.screen == Screen::download) { wifiWanted = !wifiWanted; wifiAt = now; }
    else resetTrip(now);
  }
}

// Learns how many paddle pulses per second make 1 mph, from GPS on straight, steady runs.
void DashCore::learnPaddle(const RawInputs &in, uint32_t now) {
  if (!in.gpsNew) return;
  float turned = fabsf(in.gps.headingDeg - run.heading);
  if (turned > 180) turned = 360 - turned;
  bool good = state.gpsLock && in.paddle.present && in.gps.mph > 12 && in.gps.speedAccMph < 1.5f;
  if (!good || !run.active || fabsf(in.gps.mph - run.mph) > 1.5f || turned > 10) {
    run = {good, now, in.gps.mph, in.gps.headingDeg, 0, 0, 0};
    return;
  }
  run.hzSum += in.paddle.hz;
  run.mphSum += in.gps.mph;
  run.n++;
  if (now - run.since < 5000 || run.n < 15) return;

  float sample = run.hzSum / run.mphSum;
  run.active = false;
  // Once several runs agree, ignore one that's far off, such as when the wheel is fouled.
  bool settled = settings.paddleN >= 10;
  if (settled && fabsf(sample / settings.paddleHz - 1) > 0.25f) return;
  float weight = 1 / (settings.paddleN + 1);
  if (weight < 0.02f) weight = 0.02f;
  if (changeSetting(settings, *findSetting("paddleHz"), settings.paddleHz + (sample - settings.paddleHz) * weight)) {
    if (settings.paddleN < 1000) settings.paddleN++;
    settingsChanged = true;
  }
}

void DashCore::addDistance(const RawInputs &in, float dt) {
  Totals &t = state.totals;
  bool engineOn = modes.mode == Mode::running && in.tach.present;
  if (engineOn) {
    t.engineSeconds += dt;
    rideSeconds += dt;
    t.ride.seconds = (uint32_t)rideSeconds;
    if (state.rpm > t.ride.maxRpm) t.ride.maxRpm = state.rpm;
    if (state.imuValid) {
      if (fabsf(state.leanDeg) > t.ride.maxLean) t.ride.maxLean = fabsf(state.leanDeg);
      if (state.g > t.ride.maxG) t.ride.maxG = state.g;
    }
    dirty = true;
  }
  // Coasting after the engine stops still counts as distance.
  if ((modes.mode == Mode::running || modes.mode == Mode::afterRide) && state.speedValid && state.mph > 0) {
    double miles = state.mph * (double)dt / 3600;
    t.odometerMiles += miles;
    t.tripMiles += miles;
    t.ride.miles += (float)miles;
    if (state.mph > t.ride.topMph) t.ride.topMph = state.mph;
    if (state.mph > t.tripTopMph) t.tripTopMph = state.mph;
    dirty = true;
  }
}

void DashCore::update(const RawInputs &in, uint32_t now) {
  // If something held the loop up, still count the time it took, within reason.
  float dt = (now - lastUpdate) / 1000.0f;
  if (dt > 2) dt = 2;
  lastUpdate = now;

  // ---- readings ----
  state.tachPresent = in.tach.present;
  state.rpm = in.tach.hz * 60 / settings.ppr;
  if (in.gpsNew) { gpsAt = now; gpsSeen = true; }
  state.gpsLock = gpsSeen && in.gps.lock && now - gpsAt < GPS_STALE_MS;
  state.sats = state.gpsLock ? in.gps.sats : 0;
  state.paddleMph = in.paddle.hz / settings.paddleHz;
  state.speedFromPaddle = !state.gpsLock && settings.paddleBackup > 0.5f && in.paddle.present;
  state.speedValid = state.gpsLock || state.speedFromPaddle;
  state.mph = state.gpsLock ? in.gps.mph : state.speedFromPaddle ? state.paddleMph : 0;

  fuel.update(in.adcOk, in.adc[0], dt, now, settings);
  state.fuelValid = fuel.valid;
  state.fuelPercent = fuel.percent;
  state.oilValid = in.adcOk;
  state.oil = decodeOil(in.adc[1], settings);
  state.battValid = in.adcOk;
  if (in.adcOk) {
    batterySense = batteryStarted ? smooth(batterySense, in.adc[2], dt, 0.5f) : in.adc[2];
    batteryStarted = true;
    state.battV = batteryVolts(batterySense, settings);
  }
  float t;
  state.tempValid = in.adcOk && waterTempF(in.adc[3], t);
  if (state.tempValid) tempF = state.tempF = tempStarted ? smooth(tempF, t, dt, 1) : t;
  tempStarted = state.tempValid;

  if (in.imuOk) motion.update(in.accel, in.gyro, state.gpsLock ? in.gps.mph : 0, dt, settings);
  else motion.reset();
  state.imuValid = in.imuOk;
  state.leanDeg = motion.leanDeg;
  state.g = motion.g;

  state.switchesOk = !switchesDead.update(!in.switchesOk, now);
  state.adcOk = !adcDead.update(!in.adcOk, now);
  state.gpsOk = !gpsDead.update(!in.gpsOk, now);

  // ---- buttons and modes ----
  handleButtons(in, now);
  if (in.wifiActivityMs < now - wifiAt) wifiAt = now - in.wifiActivityMs;
  if (wifiWanted && now - wifiAt >= (uint32_t)settings.wifiMs) wifiWanted = false;

  ModeInputs m;
  m.tachPresent = in.tach.present;
  m.rpm = state.rpm;
  m.tachDurationMs = in.tach.durationMs;
  m.sinceTachMs = in.tach.sinceLastMs;
  m.startPressed = in.switchesOk && in.start;
  m.buttonPressed = press1 || press2;
  m.battValid = state.battValid;
  m.battV = state.battV;
  m.stayAwake = stayAwake || wifiWanted;
  Mode before = modes.mode;
  modes.update(m, now, settings);

  if (modes.changed) {
    startSession();
    Totals &tot = state.totals;
    if (modes.mode == Mode::running && !tot.rideActive) {  // a new ride
      tot.ride = Ride();
      rideSeconds = 0;
      tot.rideActive = 1;
      dirty = true;
    }
    if (before == Mode::running) saveWanted = true;
    if (modes.mode == Mode::shuttingDown) {
      tot.rideActive = 0;
      shutdownAt = now;
      backlight = false;
      saveWanted = true;
    }
  }
  addDistance(in, dt);
  learnPaddle(in, now);

  // ---- saving and shutdown ----
  if (dirty && now - lastSave >= SAVE_EVERY_MS) saveWanted = true;
  // A failed save must not keep the dash on and drain the battery.
  if (modes.mode == Mode::shuttingDown && now - shutdownAt >= 3000) hold = false;

  // ---- alarms ----
  if (modes.mode == Mode::shuttingDown) {
    alarms.silence();
  } else {
    AlarmInputs a;
    a.tachPresent = in.tach.present;
    a.linesValid = in.switchesOk;
    a.oh1 = in.oh1;
    a.oh2 = in.oh2;
    a.exh = in.exh;
    a.oilValid = in.adcOk;
    a.oilLow = state.oil == OilLevel::low;
    a.fuelLow = fuel.valid && fuel.low;
    alarms.update(a, now, settings);
  }
  buzzer = alarms.buzzer;

  // ---- display ----
  state.mode = modes.mode;
  state.screen = screensFor(modes.mode).screens[screenIndex];
  state.alert = alarms.alert;
  state.overheat1 = alarms.overheat1;
  state.exhaust = alarms.exhaust;
  state.lowOil = alarms.lowOil;
  state.lowFuel = alarms.lowFuel;
  state.offInMs = modes.offInMs;
  state.lowBattery = modes.lowBattery;
  state.wifiOn = wifiWanted;
  if (state.tripJustReset && now - tripResetAt > 2000) state.tripJustReset = false;
}
