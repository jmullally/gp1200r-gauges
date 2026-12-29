// Records tach and paddle pulses as they arrive, using pin interrupts.
#pragma once
#include "../core/dash_core.h"

bool pulsesBegin();
void readPulses(const Settings &s, PulseReading &tach, PulseReading &paddle);
