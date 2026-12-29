# GP1200R Gauges

A replacement dash for a 2001 Yamaha GP1200R whose stock multifunction meter has died. It uses an ESP32 and a 2.1" round display to show GPS speed, RPM, fuel, oil, temperature warnings and engine hours. It's designed to wire into the ski using the old meter's connections, turn on with the ski, and draw no power when off.

![Dash mockup showing speed, RPM, GPS lock, fuel, temperature and hours](firmware/dash_mockup/preview/2-riding.png)

*The mockup's layout, captured from the firmware. All values are simulated.*

## Status

This is an early prototype, and nothing has been connected to a ski yet.

| Part | Status |
|---|---|
| Interface schematic and parts lists | Drafted, not built |
| Dash mockup | Runs on an ELEGOO 2.8" CYD with simulated data |
| Dash mockup for the final display | Compiles, not yet run on hardware |
| Ski simulator firmware | Compiles, not yet run on hardware |
| [Real dash firmware](firmware/dash/) | Logic tested on a PC, compiles, not yet run on hardware |
| Final display (Qualia + 2.1" round) | Chosen, not tested yet |

Some numbers are still placeholders, including the tach's amber and red marks. The number of tach pulses per engine revolution is also unknown and needs measuring on the ski.

## What's here

| Path | What it is |
|---|---|
| [`docs/interface-schematic.html`](docs/interface-schematic.html) | Wiring, schematics, parts lists and bench test plan. Download it and open it in a browser. |
| [`firmware/dash/`](firmware/dash/) | The real dash firmware, with its own README and tests |
| [`firmware/dash_mockup/`](firmware/dash_mockup/) | The dash mockup for the CYD, plus preview images |
| [`firmware/dash_mockup_qualia/`](firmware/dash_mockup_qualia/) | The same mockup for the Qualia and 2.1" round display |
| [`firmware/ski_simulator/`](firmware/ski_simulator/) | Imitates the ski's tach, paddle wheel, alarm and start signals for bench testing |
| [`firmware/tools/cyd_capture.py`](firmware/tools/cyd_capture.py) | Saves screen captures from either mockup over USB |
| [`firmware/tools/make_digit_font.py`](firmware/tools/make_digit_font.py) | Makes the large font for the speed readout |
| [`firmware/lv_conf.h`](firmware/lv_conf.h) | LVGL settings for the dash and both mockups |

The Yamaha service manual (LIT-18616-02-15) isn't included because it's copyrighted. The schematic page cites its wiring pages, 7-32 to 7-40.

## Hardware

**Final dash**
- Adafruit Qualia ESP32-S3 (#5800) and 2.1" round 480x480 display without touch (#5806)
- A perfboard interface board with power switching, signal conditioning, ADC, GPS and IMU; see the schematic page for parts

**Prototype**
- ELEGOO 2.8" CYD (ESP32-32E, 240x320, ILI9341, USB-C)

**Ski simulator**
- Any ESP32 dev board plus a ULN2003A and a relay; wiring is on the schematic page's "Ski simulator" sheet

## Run the mockup on a CYD

You'll need:
- Arduino IDE or `arduino-cli`
- The Arduino-ESP32 core 3.x (built with 3.3.8)
- The LVGL 9 and LovyanGFX libraries (built with 9.6.0 and 1.2.36)

1. Copy `firmware/lv_conf.h` to `Documents/Arduino/libraries/lv_conf.h`, next to the `lvgl` folder.
2. Open `firmware/dash_mockup/dash_mockup.ino`.
3. Select the **ESP32 Dev Module** board and your serial port, then upload.

The screen runs a 74-second simulated ride on a loop. The settings to try first if your display looks wrong are at the top of the sketch and in `setup()`:
- **White screen:** `PANEL_IS_ST7789`
- **Wrong colors:** `PANEL_INVERT` or `PANEL_BGR`
- **Upside down:** `lcd.setRotation()`

### Screen captures

With the mockup running, this freezes the demo at 5, 40, 50 and 66 seconds and saves each frame as a PNG. It needs `pyserial`, and `COM3` should be replaced with your board's port.

```bash
python firmware/tools/cyd_capture.py COM3 captures 5 40 50 66
```

## Run the mockup on the Qualia

**This version hasn't been run on hardware yet.** It needs the same Arduino core and LVGL, but not LovyanGFX.

1. Leave the Qualia's +25, +50 and +100 backlight jumpers open. This display's limit is the default 25 mA.
2. With the power off, plug in the display's ribbon, metal contacts facing the board and pin 1 furthest from the JST connector.
3. Check the hardware first with Adafruit's [rainbow demo](https://learn.adafruit.com/adafruit-qualia-esp32-s3-for-rgb666-displays/arduino-rainbow-demo) for the 2.1" round display.
4. Copy `firmware/lv_conf.h` as above. If you copied it before this version was added, copy it again, because it now includes more font sizes.
5. Open `firmware/dash_mockup_qualia/dash_mockup_qualia.ino`, select **Adafruit Qualia ESP32-S3 RGB666** and its port, and upload with the default board options. If the upload can't connect, hold BOOT, tap RESET, release BOOT, and try again.

If the screen stays dark, open the serial monitor. Startup problems are printed every 2 seconds.

## Run the ski simulator

Upload `firmware/ski_simulator/ski_simulator.ino` to the ESP32 dev board, using the same Arduino-ESP32 core. To control it, use either of these:
- **Wi-Fi:** join `GP1200R-SIM` (password `jetski123`) and open http://192.168.4.1
- **Serial:** connect at 115200 baud and type `help`
