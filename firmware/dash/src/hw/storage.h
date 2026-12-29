// What the dash keeps in flash: settings, totals and recorded rides.
#pragma once
#include <Arduino.h>

#include "../core/dash_core.h"
#include "../core/gpx.h"

bool storageBegin();                       // settings and totals
void loadSettings(Settings &s);
bool saveSettings(const Settings &s);      // keeps only values that differ from the defaults
bool loadTotals(Totals &t);                // false if there are none yet
bool saveTotals(const Totals &t);
String wifiPassword();                     // made up once, then kept

bool tracksBegin();                        // recorded rides; formats the space on first use
void trackAdd(const TrackPoint &p);        // held in RAM until trackSave()
bool trackSave();
void trackEnd();                           // the next point starts a new ride
String trackPath(uint32_t id);
bool trackIsFile(const String &name, uint32_t &id);
extern const char *const TRACK_FOLDER;
