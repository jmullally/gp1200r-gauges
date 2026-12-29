// The operating modes in section 2 of docs/system-spec.md. "off" has no code, and
// "waking" is setup(), which raises HOLD before anything else.
#pragma once
#include <stdint.h>

#include "settings.h"

enum class Mode : uint8_t { buttonWake, running, afterRide, shuttingDown };

struct ModeInputs {
  bool tachPresent = false;
  float rpm = 0;
  uint32_t tachDurationMs = 0;
  uint32_t sinceTachMs = 0;
  bool startPressed = false;
  bool buttonPressed = false;   // either button, true only at the moment of the press
  bool battValid = false;
  float battV = 0;
  bool stayAwake = false;       // Wi-Fi download running, or the bench "stay" command
};

class PowerModes {
 public:
  void begin(uint32_t now);
  void update(const ModeInputs &in, uint32_t now, const Settings &s);

  Mode mode = Mode::buttonWake;
  bool changed = false;         // the last update() changed the mode
  bool lowBattery = false;      // why it's shutting down
  uint32_t offInMs = 0;         // time left before switch-off, for the display

 private:
  void enter(Mode m, uint32_t now);
  bool batteryLow(const ModeInputs &in, uint32_t now, const Settings &s);
  uint32_t idleSince = 0, battLowSince = 0;
  bool battWasLow = false, startWas = false;
};
