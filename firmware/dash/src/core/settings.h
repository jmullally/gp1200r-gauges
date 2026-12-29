// Every number that may need changing without rebuilding the firmware.
// The console command "set <name> <value>" changes one and stores it in flash.
#pragma once
#include <stddef.h>

struct Settings {
  // Tach
  float ppr = 3;              // tach pulses per crank turn (TBD-1: measure on the ski)
  float tachGapUs = 400;      // ignore a tach pulse this soon after the last one (noise)
  float stopMs = 2000;        // no tach pulses for this long means engine stopped (TBD-4)
  float startRpm = 800;       // above this the engine has started, not just cranked (TBD-17)
  float startMs = 10000;      // so does this much unbroken pulsing
  float tachAmber = 6000;     // tach color marks (TBD-2)
  float tachRed = 7000;
  // Power
  float rideOffMs = 60000;    // engine stop to switch-off (PWR-6)
  float buttonOffMs = 60000;  // switch-off after a button wake (TBD-3)
  float lowBattV = 10;        // early switch-off with the engine stopped; 0 = never (TBD-5)
  float lowBattMs = 10000;    // how long the battery must stay below lowBattV
  // Paddle wheel
  float paddleHz = 2;         // pulses per second at 1 mph (TBD-12); learned from GPS
  float paddleN = 0;          // steady runs learned so far; set to 0 to start again
  float paddleBackup = 0;     // 1 = show paddle speed when GPS has no lock (TBD-13)
  // Fuel and oil
  float fuelFull = 0;         // sender ohms at full and empty
  float fuelEmpty = 780;
  float fuelTau = 20;         // smoothing time in seconds (TBD-7)
  float lowFuel = 20;         // low-fuel warning, percent (TBD-8)
  float oilMidV = 0.15f;      // above this the oil is no longer full
  float oilLowV = 0.53f;      // above this it's low
  // Battery and water temperature
  float battGain = 5.7f;      // divider ratio
  float battOffset = 0.4f;    // adds back the drop across D1
  float tempAmber = 180;      // degrees F (TBD-14)
  // Alarms
  float beepOnMs = 400;       // intermittent pattern (TBD-6)
  float beepOffMs = 400;
  // IMU: which way is up, measured by the "level" command
  float upX = 0, upY = 0, upZ = 1;
  // GPX download over Wi-Fi
  float wifiMs = 300000;      // switch Wi-Fi off after this long without use
};

struct SettingInfo {
  const char *name;  // also the flash key, so 15 characters at most
  float Settings::*field;
  float low, high;   // accepted range
};

extern const SettingInfo SETTINGS[];
extern const size_t SETTING_COUNT;

// Finds a setting by name, or returns nullptr.
const SettingInfo *findSetting(const char *name);

// Stores a value if it's in range. Returns false, changing nothing, if not.
bool changeSetting(Settings &s, const SettingInfo &info, float value);
