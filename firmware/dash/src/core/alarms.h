// Decides which warnings are active and what the buzzer does (spec 2.3 and ALM-1 to 6).
#pragma once
#include <stdint.h>

#include "sensors.h"

enum class Alert : uint8_t { none, warning, overheat };

struct AlarmInputs {
  bool tachPresent = false;
  bool linesValid = false;                    // the I/O expander is answering
  bool oh1 = false, oh2 = false, exh = false; // warning lines, true when pulled low
  bool oilValid = false, oilLow = false, fuelLow = false;
};

class Alarms {
 public:
  void update(const AlarmInputs &in, uint32_t now, const Settings &s);
  void silence();

  bool overheat1 = false, overheat2 = false, exhaust = false, lowOil = false, lowFuel = false;
  Alert alert = Alert::none;
  bool buzzer = false;

 private:
  // A warning line must hold for 0.2 s, so ignition noise can't set off an alarm.
  Debounce oh1{200, 200}, oh2{200, 200}, exh{200, 200};
  Debounce oil{3000, 3000};  // slower, because oil sloshes
  uint32_t patternStart = 0;
};
