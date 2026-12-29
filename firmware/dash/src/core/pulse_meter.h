// Turns pulse arrival times into a frequency. Used for the tach and paddle wheel.
//
// Timing the gaps between pulses gives a steady reading within a fraction of a
// second. Counting pulses would need over a second at idle to get within 1 %.
#pragma once
#include <stdint.h>

struct PulseReading {
  float hz = 0;
  bool present = false;       // several pulses, the last of them recent
  uint32_t sinceLastMs = 0;   // time since the last pulse
  uint32_t durationMs = 0;    // how long pulses have been arriving without a gap
};

class PulseMeter {
 public:
  static constexpr int KEEP = 64;  // pulse times remembered; a power of two

  // Called from the pin interrupt. Forced inline so that it runs from RAM with the
  // rest of the interrupt, and keeps working while flash is being written.
  inline __attribute__((always_inline)) void onEdge(int64_t nowUs) {
    if (burst) {
      int64_t gap = nowUs - times[newest];
      if (gap < minGapUs) return;       // too soon to be real: ignition noise
      if (gap > stopUs) burst = 0;      // a fresh start after a pause
    }
    if (!burst) burstStart = nowUs;
    newest = (newest + 1) & (KEEP - 1);
    times[newest] = nowUs;
    burst++;
  }

  // Works out the frequency from the most recent pulses. `group` is how many pulses
  // make one full turn. Averaging whole turns hides uneven spacing within a turn.
  // Call it on a copy, taken while the interrupt is held off.
  PulseReading read(int64_t nowUs, int group) const;

  int32_t minGapUs = 400;
  int32_t stopUs = 2000000;

 private:
  int64_t times[KEEP] = {};
  int64_t burstStart = 0;
  uint32_t burst = 0;   // pulses since the last pause
  int newest = 0;
};
