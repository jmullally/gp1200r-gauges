// A made-up ride, for trying the display before the interface board exists. It feeds
// the same readings the hardware would, so all of the dash's logic runs too.
#pragma once
#include "dash_core.h"

class Demo {
 public:
  void start(uint32_t now) { t = 0; last = now; frozen = false; }
  void step(uint32_t now, RawInputs &out);
  float t = 0;          // seconds into the ride
  bool frozen = false;  // holds the ride still for screen captures

  static constexpr float LENGTH = 100;

 private:
  uint32_t last = 0;
};
