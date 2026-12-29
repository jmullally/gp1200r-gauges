#include "power_modes.h"

void PowerModes::begin(uint32_t now) {
  enter(Mode::buttonWake, now);
  startWas = true;  // a start press that is already held isn't a new one
}

void PowerModes::enter(Mode m, uint32_t now) {
  mode = m;
  changed = true;
  idleSince = now;
  battWasLow = false;
  if (m != Mode::shuttingDown) lowBattery = false;
}

// True once the battery has stayed low for long enough. Never while the start button
// is held or the engine is turning, because cranking pulls the voltage down.
bool PowerModes::batteryLow(const ModeInputs &in, uint32_t now, const Settings &s) {
  bool low = s.lowBattV > 0 && in.battValid && in.battV < s.lowBattV && !in.startPressed && !in.tachPresent;
  if (low && !battWasLow) battLowSince = now;
  battWasLow = low;
  return low && now - battLowSince >= (uint32_t)s.lowBattMs;
}

void PowerModes::update(const ModeInputs &in, uint32_t now, const Settings &s) {
  changed = false;
  bool newStart = in.startPressed && !startWas;
  startWas = in.startPressed;
  bool engineStarted = in.tachPresent && (in.rpm > s.startRpm || in.tachDurationMs > s.startMs);

  switch (mode) {
    case Mode::buttonWake:
      if (engineStarted) { enter(Mode::running, now); break; }  // T7
      // Pressing a button or cranking restarts the countdown.
      if (in.buttonPressed || in.startPressed || in.tachPresent || in.stayAwake) idleSince = now;
      if (batteryLow(in, now, s)) { lowBattery = true; enter(Mode::shuttingDown, now); }  // T12
      else if (now - idleSince >= (uint32_t)s.buttonOffMs) enter(Mode::shuttingDown, now);  // T8
      break;

    case Mode::running:
      if (!in.tachPresent) {  // T9
        enter(Mode::afterRide, now);
        // The countdown runs from the last pulse, not from when its absence was noticed.
        uint32_t late = in.sinceTachMs < (uint32_t)s.stopMs + 1000 ? in.sinceTachMs : (uint32_t)s.stopMs;
        idleSince = now - late;
      }
      break;

    case Mode::afterRide:
      if (in.tachPresent) { enter(Mode::running, now); break; }  // T10
      if (in.buttonPressed || in.startPressed || in.stayAwake) idleSince = now;
      if (batteryLow(in, now, s)) { lowBattery = true; enter(Mode::shuttingDown, now); }  // T12
      else if (now - idleSince >= (uint32_t)s.rideOffMs) enter(Mode::shuttingDown, now);  // T11
      break;

    case Mode::shuttingDown:
      // Power should go within moments. If it doesn't, because a wake input returned or
      // USB is plugged in, wake again when asked (T14).
      if (in.buttonPressed || newStart || in.tachPresent) enter(Mode::buttonWake, now);
      break;
  }

  uint32_t limit = mode == Mode::afterRide ? (uint32_t)s.rideOffMs : (uint32_t)s.buttonOffMs;
  uint32_t idle = now - idleSince;
  offInMs = mode == Mode::running || mode == Mode::shuttingDown || idle >= limit ? 0 : limit - idle;
}
