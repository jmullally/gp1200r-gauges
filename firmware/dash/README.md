# Dash firmware

The firmware for the finished dash: an Adafruit Qualia ESP32-S3 with the 2.1" round display, connected to the ski through the interface board.

**It hasn't run on real hardware yet.** Its logic passes its tests on a PC, and it starts, saves and shuts down in an ESP32-S3 emulator. The display, the I2C parts, the pulse inputs and Wi-Fi are untested.

| Woken by the button | Riding | Overheat 2 |
|---|---|---|
| ![Fuel, hours and last ride](preview/1-status.png) | ![Speed, rpm, fuel and temperature](preview/2-riding.png) | ![Full-screen overheat alert](preview/3-overheat.png) |
| **Lean and g-force** | **After a ride** | **Ride download** |
| ![Lean angle](preview/4-motion.png) | ![Ride summary](preview/5-summary.png) | ![Wi-Fi details](preview/6-download-on.png) |

*Drawn on a PC by the firmware's own screen code, with made-up values.*

## Upload it

You need the Arduino-ESP32 core 3.x (built with 3.3.8) and LVGL 9 (built with 9.6.0).

1. Set up the display and copy `firmware/lv_conf.h` as described in the [main README](../../README.md#run-the-mockup-on-the-qualia).
2. Open `firmware/dash/dash.ino` and select **Adafruit Qualia ESP32-S3 RGB666**.
3. Set **Tools > Partition Scheme** to **Default (6.25MB APP/3.43MB SPIFFS)**. With the board's usual setting, the build stops with "Sketch too big".
4. Upload.

It runs without the interface board. Open the serial monitor and send `demo 1` for a simulated ride, or `stay 1` to stop it from switching off after a minute.

## Using it

| Control | Does |
|---|---|
| BTN1, engine off | Wakes the dash |
| BTN1, dash on | Next screen |
| BTN2, hold for 1 second | Resets the trip |
| BTN2, hold for 1 second on the download screen | Turns the dash's Wi-Fi on or off |

- **Riding screens:** gauges, lean and g-force, details.
- **Engine off:** fuel and last ride (or the ride summary), gauges, details, ride download.
- **Switching off:** 60 seconds after the engine stops or after the last button press. Turning Wi-Fi on keeps the dash on until 5 minutes pass with no phone using it.
- **Low battery:** with the engine stopped, it switches off early after 10 seconds below 10 V. Time with the start button pressed doesn't count.

### Downloading rides

Wi-Fi works only with the engine stopped. Go to the download screen, hold BTN2, join the network shown and open the address. Each ride downloads as a GPX file. The password is made up on first use, so it isn't in this repository.

The dash stores one point a second while it has GPS lock, which gives about 50 hours of riding. The oldest rides are deleted to make room.

## Settings and commands

Send commands from the serial monitor, or from the box at the bottom of the download page. On the finished dash the USB port supplies power, so the page is the easy way. `help` lists every command, and `list` shows every setting.

| When | Command |
|---|---|
| Tach reads wrong | `set ppr <pulses per turn>`. If idle reads 2700 instead of 1350, double `ppr` |
| Tach color marks chosen | `set tachAmber <rpm>` and `set tachRed <rpm>` |
| Battery reads wrong | `calbatt <volts>`, using a multimeter's reading |
| Tank full, then empty | `calfuel full`, `calfuel empty` |
| IMU installed, ski level and still | `level` |
| Starting from the old meter's hours | `hours <h>`, `odo <miles>` |

These defaults are guesses until they can be measured or decided: `ppr` 3, `tachAmber` 6000, `tachRed` 7000, `startRpm` 800, `lowFuel` 20 %, `fuelTau` 20 seconds, `stopMs` 2000 (no tach pulses means engine stopped), and beeps of 0.4 seconds on and off (`beepOnMs`, `beepOffMs`). The paddle factor corrects itself from GPS on straight, steady runs above 12 mph.

## How it behaves when something is wrong

- **A part stops answering:** its readings show "--", the gauges screen names it, and the dash tries it again every second. This doesn't sound the buzzer. Without the I/O expander, the dash can't see the ski's warning lines.
- **GPS has no lock:** speed shows "--". `set paddleBackup 1` shows paddle speed instead, marked PADDLE.
- **Display fails:** the buzzer, totals and power control keep working.
- **The program hangs:** after about 8 seconds it drops HOLD and restarts. With the engine off, that should cut the power.
- **Power is cut:** totals and the track are saved every 30 seconds and when the engine stops. A cut loses at most about that much.

## Check these when the Qualia arrives

1. **Colors and picture.** The display code is the same as in the mockup.
2. **Flicker every 30 seconds.** Saving to flash briefly stops the chip from reading the picture out of its external RAM. If a flicker shows, that's the likely cause.
3. **Time until HOLD goes high.** `status` shows it. The limit is 1 second.
4. **The TX pin** should send one line of readings a second at 115200 baud. This uses GPIO43. The Arduino core's own `TX` and `RX` names are the paddle and tach pins on this board.

## Test it on a PC

From this folder, with any C++17 compiler:

```bash
g++ -std=c++17 test/test_dash.cpp src/core/*.cpp -o test_dash && ./test_dash
```

The tests cover the ski simulator's ride and stall sequences, each warning, power cuts, low battery, hangs in saving, and the accuracy limits in the [spec](../../docs/system-spec.md).

`test/render_screens.cpp` draws every screen to picture files. It has to be linked with LVGL, with `LV_CONF_PATH` pointing at `firmware/lv_conf.h`.
