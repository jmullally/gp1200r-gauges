// Converts raw electrical readings into the values the dash shows.
#pragma once
#include <stdint.h>

#include "settings.h"

enum class OilLevel : uint8_t { full, mid, low };

// Resistance to ground of a sensor with a pull-up to 3.3 V, from its voltage.
// An open circuit gives a very large number.
float pullupResistance(float volts, float pullupOhms);

OilLevel decodeOil(float volts, const Settings &s);
float fuelPercent(float ohms, const Settings &s);
float batteryVolts(float senseVolts, const Settings &s);

// Water temperature in degrees F. Returns false if the probe is unplugged or shorted.
bool waterTempF(float volts, float &degF);

// Reports a change only after it has lasted for a set time.
class Debounce {
 public:
  explicit Debounce(uint32_t onMs, uint32_t offMs) : onMs(onMs), offMs(offMs) {}
  bool update(bool raw, uint32_t now) {
    if (raw == state) { pending = false; return state; }
    if (!pending) { pending = true; since = now; }
    if (now - since >= (raw ? onMs : offMs)) { state = raw; pending = false; }
    return state;
  }
  bool get() const { return state; }
  void reset(bool to) { state = to; pending = false; }

 private:
  uint32_t onMs, offMs, since = 0;
  bool state = false, pending = false;
};

// Smooths the fuel level so waves don't move the gauge.
class FuelGauge {
 public:
  void update(bool valid, float volts, float dt, uint32_t now, const Settings &s);
  bool valid = false;
  float percent = 0;
  float ohms = 0;     // lightly smoothed, for calibration
  bool low = false;   // below the warning threshold

 private:
  bool started = false, isOpen = false;
  Debounce open{3000, 500}, lowLevel{5000, 5000};
};

struct Vec3 { float x = 0, y = 0, z = 0; };

// Lean angle and g-force. Axes: x forward, y left, z up.
class Motion {
 public:
  // accel in g, gyro in degrees per second, speed in mph (0 if unknown).
  void update(Vec3 accel, Vec3 gyro, float mph, float dt, const Settings &s);
  // Takes the current position as upright. Returns false if the ski is moving.
  bool level(Settings &s) const;
  void reset() { started = false; }

  float leanDeg = 0;  // positive leans right
  float g = 1;

 private:
  bool started = false;
  Vec3 slow;  // smoothed raw accelerometer reading
};
