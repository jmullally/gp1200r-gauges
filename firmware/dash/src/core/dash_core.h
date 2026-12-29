// The dash's logic. It takes raw readings in and gives the display state and outputs
// back, and it never touches the hardware, so test/ can run it on a PC.
#pragma once
#include <stdint.h>

#include "alarms.h"
#include "power_modes.h"
#include "pulse_meter.h"
#include "sensors.h"
#include "settings.h"
#include "ubx.h"

// One set of readings from the hardware (or from demo.cpp).
struct RawInputs {
  PulseReading tach, paddle;
  bool adcOk = false;
  float adc[4] = {};               // volts: fuel, oil, battery, water probe
  bool switchesOk = false;
  bool oh1 = false, oh2 = false, exh = false, start = false, btn1 = false, btn2 = false;
  bool gpsOk = false;              // the receiver is answering
  bool gpsNew = false;             // `gps` was updated since the last call
  GpsFix gps;
  bool imuOk = false;
  Vec3 accel, gyro;
  uint32_t wifiActivityMs = 0;     // time since a phone last used the download page
};

struct Ride {
  uint32_t seconds = 0;
  float miles = 0, topMph = 0, maxRpm = 0, maxLean = 0, maxG = 0;
};

// What is kept in flash. Change VERSION if this changes, or old data will be misread.
struct Totals {
  static constexpr uint32_t VERSION = 1;
  uint32_t version = VERSION;
  uint32_t rideActive = 0;         // `ride` was still going when this was saved
  double engineSeconds = 0, odometerMiles = 0, tripMiles = 0;
  float tripTopMph = 0;
  Ride ride;                       // this ride, or the last one
};

enum class Screen : uint8_t { gauges, motion, details, summary, status, download };

struct DashState {
  Mode mode = Mode::buttonWake;
  Screen screen = Screen::status;
  bool demo = false;

  float rpm = 0;
  bool tachPresent = false;
  bool speedValid = false, gpsLock = false, speedFromPaddle = false;
  float mph = 0, paddleMph = 0;
  int sats = 0;

  bool fuelValid = false, oilValid = false, battValid = false, tempValid = false, imuValid = false;
  float fuelPercent = 0, battV = 0, tempF = 0, leanDeg = 0, g = 1;
  OilLevel oil = OilLevel::full;
  bool switchesOk = true, adcOk = true, gpsOk = true;  // false once a module stops answering

  Alert alert = Alert::none;
  bool overheat1 = false, exhaust = false, lowOil = false, lowFuel = false;

  Totals totals;
  uint32_t offInMs = 0;
  bool tripJustReset = false, lowBattery = false;
  bool wifiOn = false;
};

class DashCore {
 public:
  // `resumed` means the chip restarted by itself mid-ride, so carry on with that ride.
  void begin(Totals saved, bool resumed, uint32_t now);
  void update(const RawInputs &in, uint32_t now);

  // True when `state.totals` should be written to flash. Call saved() afterwards.
  bool saveDue() const { return saveWanted; }
  void saved(uint32_t now);

  void resetTrip(uint32_t now);
  bool calibrateBattery(float actualVolts);
  bool calibrateFuel(bool full);
  bool level() { return motion.level(settings); }

  Settings settings;
  bool settingsChanged = false;    // the paddle factor was updated; store the settings
  bool stayAwake = false;          // bench command
  DashState state;

  // Outputs
  bool hold = true;
  bool buzzer = false;
  bool backlight = true;
  bool wifiWanted = false;

 private:
  void handleButtons(const RawInputs &in, uint32_t now);
  void addDistance(const RawInputs &in, float dt);
  void learnPaddle(const RawInputs &in, uint32_t now);
  void startSession();

  PowerModes modes;
  Alarms alarms;
  FuelGauge fuel;
  Motion motion;
  Debounce button1{30, 30}, button2{30, 30};
  Debounce switchesDead{1000, 0}, adcDead{1000, 0}, gpsDead{5000, 0}, imuDead{1000, 0};
  bool ready1 = false, ready2 = false, press1 = false, press2 = false, held2 = false;
  uint32_t press2At = 0;

  uint32_t lastUpdate = 0, lastSave = 0, gpsAt = 0, shutdownAt = 0, tripResetAt = 0, wifiAt = 0;
  bool saveWanted = false, dirty = false, gpsSeen = false;
  double rideSeconds = 0;
  float battery = 0, batterySense = 0, tempF = 0;
  bool batteryStarted = false, tempStarted = false;
  int screenIndex = 0;

  struct { bool active; uint32_t since; float mph, heading, hzSum; int n; float mphSum; } run = {};
};
