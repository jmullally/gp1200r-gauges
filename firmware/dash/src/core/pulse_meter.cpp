#include "pulse_meter.h"

constexpr int64_t WINDOW_US = 300000;  // average over about this long
constexpr uint32_t MIN_PULSES = 4;     // fewer than this could be stray noise

PulseReading PulseMeter::read(int64_t nowUs, int group) const {
  PulseReading r;
  if (!burst) return r;
  int64_t last = times[newest], age = nowUs - last;
  if (age < 0) age = 0;
  r.sinceLastMs = age / 1000 > UINT32_MAX ? UINT32_MAX : (uint32_t)(age / 1000);
  if (burst < MIN_PULSES || age >= stopUs) return r;
  r.present = true;
  r.durationMs = (uint32_t)((last - burstStart) / 1000);

  int available = burst - 1 < KEEP - 1 ? (int)burst - 1 : KEEP - 1;
  int gaps = 0;
  while (gaps < available && (gaps < 2 || last - times[(newest - gaps - 1) & (KEEP - 1)] <= WINDOW_US)) gaps++;
  if (group > 1 && gaps >= group) gaps -= gaps % group;

  int64_t span = last - times[(newest - gaps) & (KEEP - 1)];
  if (span <= 0) return r;
  r.hz = gaps * 1e6f / span;
  // When pulses stop, let the reading fall instead of freezing at its last value.
  // The factor of 3 leaves room for normal uneven gaps.
  if (age > 0 && r.hz > 3e6f / age) r.hz = 3e6f / age;
  return r;
}
