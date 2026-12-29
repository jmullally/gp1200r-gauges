/*
  GP1200R dash firmware
  ---------------------
  Reads the ski through the interface board and shows it on the 2.1" round display.

  Board: Adafruit Qualia ESP32-S3 RGB666, Arduino-ESP32 core 3.x
  Library: lvgl 9. firmware/lv_conf.h goes in Documents/Arduino/libraries.
  See README.md in this folder for how to build, set up and test it.

  How it fits together:
    src/core/  the dash's logic: readings, warnings, power, totals. No hardware code,
               so test/ can run it on a PC.
    src/hw/    the hardware: display, pulse inputs, I2C parts, storage and Wi-Fi
    src/ui/    the screens
    src/app.cpp connects them. Every 20 ms it reads the hardware, passes the readings
               to core/, and sets the outputs. Every 50 ms it updates the screen.
*/
#include "src/app.h"

SET_LOOP_TASK_STACK_SIZE(16 * 1024);  // LVGL needs more than the default 8 KB

void setup() { appSetup(); }
void loop() { appLoop(); }
