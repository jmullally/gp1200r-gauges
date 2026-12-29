#include "demo.h"

#include <math.h>
#include <string.h>

// At time t seconds the ski is at this engine speed, water speed, temperature and lean.
// Values in between are blended.
struct Key { float t, rpm, mph, tempF, lean; };
static const Key KEYS[] = {
  {0, 0, 0, 118, 0},      {3, 0, 0, 118, 0},     // woken, engine off
  {4, 1350, 0, 118, 0},   {10, 1350, 0, 124, 0},  // idle
  {18, 6700, 47, 142, 0}, {30, 6900, 53, 164, 0}, // accelerate, cruise
  {34, 4500, 30, 166, 28}, {38, 4500, 28, 166, 28}, // turn
  {44, 6600, 48, 167, 0}, {50, 7200, 58, 170, 0},
  {55, 1350, 4, 172, 0},  {62, 1350, 0, 190, 0},  // idling hot
  {80, 1350, 0, 185, 0},  {80.1f, 0, 0, 185, 0},  // lanyard pulled
  {Demo::LENGTH, 0, 0, 176, 0},
};

static float thermistorVolts(float degF) {
  float kelvin = (degF - 32) / 1.8f + 273.15f;
  float ohms = 10000 * expf(3950 * (1 / kelvin - 1 / 298.15f));
  return 3.3f * ohms / (ohms + 10000);
}
static float pullupVolts(float ohms) { return 3.3f * ohms / (ohms + 1000); }

void Demo::step(uint32_t now, RawInputs &in) {
  float dt = (now - last) / 1000.0f;
  last = now;
  if (!frozen) t += dt;
  if (t >= LENGTH) t = 0;

  const int count = sizeof KEYS / sizeof KEYS[0];
  int i = 1;
  while (i < count - 1 && KEYS[i].t < t) i++;
  const Key &a = KEYS[i - 1], &b = KEYS[i];
  float f = (t - a.t) / (b.t - a.t);
  f = f < 0 ? 0 : f > 1 ? 1 : f;
  auto mix = [f](float x, float y) { return x + (y - x) * f; };
  float rpm = mix(a.rpm, b.rpm), mph = mix(a.mph, b.mph), lean = mix(a.lean, b.lean) / 57.29578f;

  in = RawInputs();
  bool engine = rpm > 200;
  in.tach.present = engine;
  in.tach.hz = engine ? rpm * 3 / 60 : 0;  // 3 pulses per turn, the default setting
  in.tach.sinceLastMs = engine ? 0 : 2000;
  in.tach.durationMs = engine ? (uint32_t)((t - 3) * 1000) : 0;
  in.paddle.present = mph > 1;
  in.paddle.hz = mph * 2;

  in.adcOk = in.switchesOk = in.gpsOk = in.gpsNew = in.imuOk = true;
  float fuel = 82 - t * 0.05f;
  in.adc[0] = pullupVolts(780 * (1 - fuel / 100));
  in.adc[1] = t > 68 && t < 74 ? pullupVolts(300) : pullupVolts(1);    // low oil
  in.adc[2] = ((engine ? 13.8f : 12.6f) - 0.4f) / 5.7f;
  in.adc[3] = thermistorVolts(mix(a.tempF, b.tempF));
  in.oh1 = t > 56 && t < 61;
  in.oh2 = t > 62 && t < 67;
  in.exh = t > 72 && t < 77;

  in.gps.lock = t > 8;
  in.gps.sats = 9;
  in.gps.mph = mph;
  in.gps.speedAccMph = 0.5f;
  // What the sensor would feel in a turn that balances this lean.
  float g = 1 / cosf(lean), turn = mph > 5 ? -9.80665f * tanf(lean) / (mph * 0.44704f) * 57.29578f : 0;
  in.accel = {0, 0, g};
  in.gyro = {0, turn * sinf(lean), turn * cosf(lean)};
}
