#include "sensors.h"

#include <math.h>

constexpr float SUPPLY = 3.3f, RAD = 57.29578f;

static float clampf(float v, float lo, float hi) { return v < lo ? lo : v > hi ? hi : v; }

float pullupResistance(float volts, float pullupOhms) {
  if (volts <= 0) return 0;
  if (volts >= SUPPLY - 0.01f) return 1e6f;
  return pullupOhms * volts / (SUPPLY - volts);
}

OilLevel decodeOil(float volts, const Settings &s) {
  // An unplugged sensor reads 3.3 V, so it counts as low (SNS-11).
  return volts < s.oilMidV ? OilLevel::full : volts < s.oilLowV ? OilLevel::mid : OilLevel::low;
}

float fuelPercent(float ohms, const Settings &s) {
  float range = s.fuelFull - s.fuelEmpty;
  if (fabsf(range) < 1) return 0;
  return clampf((ohms - s.fuelEmpty) / range * 100, 0, 100);
}

float batteryVolts(float senseVolts, const Settings &s) { return senseVolts * s.battGain + s.battOffset; }

bool waterTempF(float volts, float &degF) {
  if (volts < 0.05f || volts > 3.2f) return false;
  float ohms = pullupResistance(volts, 10000);
  float kelvin = 1 / (1 / 298.15f + logf(ohms / 10000) / 3950);
  degF = (kelvin - 273.15f) * 1.8f + 32;
  return true;
}

void FuelGauge::update(bool ok, float volts, float dt, uint32_t now, const Settings &s) {
  valid = ok;
  if (!ok) { started = false; return; }
  float r = pullupResistance(volts, 1000);
  // The sender may open for a moment between steps. Only a lasting open counts, and
  // it reads as empty, as on the stock meter.
  bool openNow = r > 2000;
  isOpen = open.update(openNow, now);
  if (isOpen) {
    percent = 0;
    started = false;
  } else if (!openNow) {
    if (!started) { ohms = r; percent = fuelPercent(r, s); started = true; }
    ohms += (r - ohms) * clampf(dt / 0.5f, 0, 1);
    percent += (fuelPercent(r, s) - percent) * clampf(dt / (s.fuelTau + 0.001f), 0, 1);
  }
  // Once low, it must rise a little above the threshold to clear.
  low = lowLevel.update(percent < s.lowFuel + (low ? 3 : 0), now);
}

static float dot(Vec3 a, Vec3 b) { return a.x * b.x + a.y * b.y + a.z * b.z; }
static Vec3 cross(Vec3 a, Vec3 b) {
  return {a.y * b.z - a.z * b.y, a.z * b.x - a.x * b.z, a.x * b.y - a.y * b.x};
}

// Turns a reading from the module's axes to the ski's, by the smallest rotation that
// brings the stored "up" direction to z.
static Vec3 untilt(Vec3 v, const Settings &s) {
  Vec3 up = {s.upX, s.upY, s.upZ};
  float len = sqrtf(dot(up, up));
  if (len < 0.5f) return v;
  up = {up.x / len, up.y / len, up.z / len};
  if (up.z < -0.99f) return {v.x, -v.y, -v.z};  // mounted upside down
  Vec3 axis = cross(up, {0, 0, 1});
  Vec3 turned = cross(axis, v);
  float along = dot(axis, v) / (1 + up.z);
  return {v.x * up.z + turned.x + axis.x * along, v.y * up.z + turned.y + axis.y * along,
          v.z * up.z + turned.z + axis.z * along};
}

void Motion::update(Vec3 accel, Vec3 gyro, float mph, float dt, const Settings &s) {
  if (!started) slow = accel;
  float k = clampf(dt / 0.5f, 0, 1);
  slow = {slow.x + (accel.x - slow.x) * k, slow.y + (accel.y - slow.y) * k, slow.z + (accel.z - slow.z) * k};

  Vec3 a = untilt(accel, s), w = untilt(gyro, s);
  float total = sqrtf(dot(a, a));
  g = started ? g + (total - g) * clampf(dt / 0.15f, 0, 1) : total;

  // In a turn, the sideways force hides the lean from the accelerometer. Speed times
  // turn rate gives that force, so take it back out first.
  float lean = leanDeg / RAD, sn = sinf(lean), cs = cosf(lean);
  float yawRate = (w.y * sn + w.z * cs) / RAD;
  float sideways = mph * 0.44704f * yawRate / 9.80665f;
  float fromAccel = atan2f(a.y - sideways * cs, a.z + sideways * sn) * RAD;
  if (!started) { leanDeg = fromAccel; started = true; return; }

  // The gyro follows quick movement but drifts. The accelerometer is steady but noisy.
  // Follow the gyro and pull gently toward the accelerometer, less so when bouncing.
  leanDeg += w.x * dt;
  if (total > 0.7f && total < 1.5f) {
    float error = fromAccel - leanDeg;
    if (error > 180) error -= 360;
    if (error < -180) error += 360;
    leanDeg += error * clampf(dt / 1.5f, 0, 1);
  }
  if (leanDeg > 180) leanDeg -= 360;
  if (leanDeg < -180) leanDeg += 360;
}

bool Motion::level(Settings &s) const {
  float len = sqrtf(dot(slow, slow));
  if (!started || len < 0.9f || len > 1.1f) return false;
  s.upX = slow.x / len;
  s.upY = slow.y / len;
  s.upZ = slow.z / len;
  return true;
}
