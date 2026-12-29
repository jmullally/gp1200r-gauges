#include "alarms.h"

void Alarms::silence() {
  overheat1 = overheat2 = exhaust = lowOil = lowFuel = buzzer = false;
  alert = Alert::none;
  oh1.reset(false);
  oh2.reset(false);
  exh.reset(false);
  oil.reset(false);
}

void Alarms::update(const AlarmInputs &in, uint32_t now, const Settings &s) {
  // With the engine stopped the CDI has no power and its lines may sit low, so they
  // count only while tach pulses are present (ALM-6).
  bool live = in.tachPresent && in.linesValid;
  if (!in.tachPresent) { oh1.reset(false); oh2.reset(false); exh.reset(false); }
  overheat1 = oh1.update(live && in.oh1, now);
  overheat2 = oh2.update(live && in.oh2, now);
  exhaust = exh.update(live && in.exh, now);
  lowOil = oil.update(in.oilValid && in.oilLow, now);
  lowFuel = in.fuelLow;

  Alert next = overheat2 ? Alert::overheat
             : overheat1 || exhaust || lowOil || lowFuel ? Alert::warning : Alert::none;
  if (next != alert) patternStart = now;
  alert = next;

  uint32_t on = (uint32_t)s.beepOnMs, period = on + (uint32_t)s.beepOffMs;
  buzzer = alert == Alert::overheat || (alert == Alert::warning && (now - patternStart) % period < on);
}
