// Keeps the dash's power on. HOLD goes high as early in startup as possible, before
// setup() and before the external RAM is tested, because the wake circuit lets go
// within seconds (PWR-3).
#pragma once
#include <stdint.h>

void setHold(bool on);
uint32_t holdRaisedMs();  // time from power-up until HOLD went high
