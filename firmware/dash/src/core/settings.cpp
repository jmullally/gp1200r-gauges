#include "settings.h"

#include <math.h>
#include <string.h>

const SettingInfo SETTINGS[] = {
  {"ppr", &Settings::ppr, 0.5f, 12},
  {"tachGapUs", &Settings::tachGapUs, 0, 1000},
  {"stopMs", &Settings::stopMs, 500, 10000},
  {"startRpm", &Settings::startRpm, 100, 3000},
  {"startMs", &Settings::startMs, 1000, 60000},
  {"tachAmber", &Settings::tachAmber, 1000, 12000},
  {"tachRed", &Settings::tachRed, 1000, 12000},
  {"rideOffMs", &Settings::rideOffMs, 10000, 600000},
  {"buttonOffMs", &Settings::buttonOffMs, 10000, 600000},
  {"lowBattV", &Settings::lowBattV, 0, 13},
  {"lowBattMs", &Settings::lowBattMs, 1000, 60000},
  {"paddleHz", &Settings::paddleHz, 0.05f, 50},
  {"paddleN", &Settings::paddleN, 0, 1000},
  {"paddleBackup", &Settings::paddleBackup, 0, 1},
  {"fuelFull", &Settings::fuelFull, 0, 2000},
  {"fuelEmpty", &Settings::fuelEmpty, 0, 2000},
  {"fuelTau", &Settings::fuelTau, 0, 300},
  {"lowFuel", &Settings::lowFuel, 0, 100},
  {"oilMidV", &Settings::oilMidV, 0, 3.3f},
  {"oilLowV", &Settings::oilLowV, 0, 3.3f},
  {"battGain", &Settings::battGain, 4, 8},
  {"battOffset", &Settings::battOffset, -2, 2},
  {"tempAmber", &Settings::tempAmber, 60, 250},
  {"beepOnMs", &Settings::beepOnMs, 50, 5000},
  {"beepOffMs", &Settings::beepOffMs, 50, 5000},
  {"upX", &Settings::upX, -1, 1},
  {"upY", &Settings::upY, -1, 1},
  {"upZ", &Settings::upZ, -1, 1},
  {"wifiMs", &Settings::wifiMs, 30000, 1800000},
};
const size_t SETTING_COUNT = sizeof(SETTINGS) / sizeof(SETTINGS[0]);

const SettingInfo *findSetting(const char *name) {
  for (const SettingInfo &info : SETTINGS)
    if (strcmp(info.name, name) == 0) return &info;
  return nullptr;
}

bool changeSetting(Settings &s, const SettingInfo &info, float value) {
  if (!isfinite(value) || value < info.low || value > info.high) return false;
  s.*info.field = value;
  return true;
}
