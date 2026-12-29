// The 2.1" round display (#5806) on the Qualia, and LVGL's connection to it.
#pragma once
#include <stdint.h>

// Starts the display with its backlight off, then LVGL. Wire must be running.
// Returns nullptr if it worked, or a message saying what failed.
const char *panelBegin();

void panelBacklight(bool on);

// Redraws the screen and sends the picture over USB, for tools/cyd_capture.py.
void sendCapture();

uint32_t panelFrames();  // frames drawn since startup
