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
| Ski simulator firmware | Compiles, not yet run on hardware |
| Real dash firmware | Not started |
| Final display (Qualia + 2.1" round) | Chosen, not tested yet |

Some numbers are still placeholders, including the tach's amber and red marks. The number of tach pulses per engine revolution is also unknown and needs measuring on the ski.

## What's here

| Path | What it is |
|---|---|
| [`docs/interface-schematic.html`](docs/interface-schematic.html) | Wiring, schematics, parts lists and bench test plan. Download it and open it in a browser. |
| [`firmware/dash_mockup/`](firmware/dash_mockup/) | The dash mockup for the CYD, plus preview images |
| [`firmware/ski_simulator/`](firmware/ski_simulator/) | Imitates the ski's tach, paddle wheel, alarm and start signals for bench testing |
| [`firmware/tools/cyd_capture.py`](firmware/tools/cyd_capture.py) | Saves screen captures from the mockup over USB |
| [`firmware/lv_conf.h`](firmware/lv_conf.h) | LVGL settings for the mockup |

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

## Run the ski simulator

Upload `firmware/ski_simulator/ski_simulator.ino` to the ESP32 dev board, using the same Arduino-ESP32 core. To control it, use either of these:
- **Wi-Fi:** join `GP1200R-SIM` (password `jetski123`) and open http://192.168.4.1
- **Serial:** connect at 115200 baud and type `help`
