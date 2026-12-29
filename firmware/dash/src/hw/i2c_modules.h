// The parts on the I2C bus: ADC, I/O expander, GPS and IMU (spec 6.3). Any of them may
// be missing. The rest keep working, and a missing one is tried again every second.
#pragma once
#include "../core/dash_core.h"

void modulesBegin();
// Fills in everything except the pulses. Call it about every 20 ms.
void readModules(RawInputs &in, uint32_t now);
