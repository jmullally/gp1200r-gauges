/*
  GP1200R dash mockup for the final display
  -----------------------------------------
  The same dash and simulated ride as ../dash_mockup, for the Adafruit Qualia
  ESP32-S3 (#5800) and its 2.1" round 480x480 display (#5806). All values are
  simulated; nothing here reads the ski.

  Board: Adafruit Qualia ESP32-S3 RGB666, Arduino-ESP32 core 3.x, default options
  Library: lvgl 9. firmware/lv_conf.h goes in Documents/Arduino/libraries.
  Leave the board's +25, +50 and +100 backlight jumpers open. This display's
  limit is the default 25 mA.

  How it works:
    1. stepDemo() works out what the ski is "doing" right now from a scripted
       timeline and stores it in the `demo` struct.
    2. updateUi() copies those values onto the screen widgets, which buildUi()
       created once at startup.
    3. lv_timer_handler() lets LVGL redraw whatever changed, into a hidden frame.
       flushCb() then swaps the hidden frame with the one on screen.

  Those three steps match the CYD version, with sizes and positions doubled.
  Only the display code differs. This display has no memory of its own, so the
  ESP32 sends it the whole picture about 48 times a second from external RAM.

  Serial commands (over USB):
    f <seconds>  freeze the demo at that point in the timeline
    r            resume
    s            send a screen capture (see tools/cyd_capture.py)
    i            print redraw count and free memory
*/

#include <Wire.h>
#include <esp_lcd_panel_ops.h>
#include <esp_lcd_panel_rgb.h>
#include <lvgl.h>

LV_FONT_DECLARE(font_speed);  // 96 px digits, in font_speed.c

constexpr int SCREEN_W = 480, SCREEN_H = 480;
constexpr size_t FRAME_BYTES = SCREEN_W * SCREEN_H * 2;  // 2 bytes per pixel

// ---- palette -------------------------------------------------------------
const lv_color_t C_BG     = lv_color_hex(0x000000);
const lv_color_t C_FACE   = lv_color_hex(0x0A0F13);
const lv_color_t C_TRACK  = lv_color_hex(0x1C262D);
const lv_color_t C_TEXT   = lv_color_hex(0xFFFFFF);
const lv_color_t C_MUTED  = lv_color_hex(0x93A3AD);
const lv_color_t C_TACH   = lv_color_hex(0x27C6F2);
const lv_color_t C_GOOD   = lv_color_hex(0x35D46A);
const lv_color_t C_AMBER  = lv_color_hex(0xFFB020);
const lv_color_t C_RED    = lv_color_hex(0xFF3B30);
const lv_color_t C_REDDIM = lv_color_hex(0x6B1A16);

// ---- tach scale (placeholders until checked against the ski) ---------------
constexpr int TACH_MAX = 8000, TACH_AMBER = 6000, TACH_RED = 7000;
// LVGL measures angles clockwise from 3 o'clock, so the ring starts at the lower
// left (135) and runs 270 degrees over the top to the lower right, like a car tach.
constexpr int ARC_START = 135, ARC_SWEEP = 270;

// Converts an RPM to its position on the ring.
int tachAngle(int rpm) { return (ARC_START + ARC_SWEEP * rpm / TACH_MAX) % 360; }

// ---- simulated ride --------------------------------------------------------
// The ride is a list of keyframes: at time t seconds, the ski should be at this
// RPM, speed and temperature. stepDemo() blends smoothly between neighboring rows.
// Edit this table to change what the demo does.
struct Key { float t, rpm, mph, temp; };
const Key KEYS[] = {
  {0.0,  0,    0,  118},  // gauge sweep at power-up
  {0.7,  8000, 0,  118},
  {1.4,  0,    0,  118},
  {2.4,  1350, 0,  118},  // idle
  {10,   1350, 0,  124},
  {18,   6700, 47, 142},  // accelerate
  {32,   6900, 53, 164},  // cruise
  {38,   4000, 25, 166},  // turn
  {44,   6600, 48, 167},
  {50,   7200, 58, 170},  // into the red zone
  {55,   1350, 4,  172},
  {62,   1350, 0,  190},  // idling hot
  {68,   1350, 0,  206},  // overheat warning
  {74,   1350, 0,  176},
};
constexpr size_t KEY_COUNT = sizeof(KEYS) / sizeof(KEYS[0]);
constexpr float DEMO_LEN = 74, GPS_LOCK_AT = 8, OVERHEAT_FROM = 62, OVERHEAT_TO = 71;

// Everything the screen shows. The real firmware would fill this from sensors.
struct Demo {
  float rpm = 0, mph = 0, temp = 118, fuel = 82, trip = 18.4f, top = 0, batt = 12.6f, hours = 142.6f;
  bool gpsLock = false, overheat = false, oilOk = true;
  int sats = 0;
} demo;

float timelineT = 0;   // seconds into the ride
bool frozen = false;   // set by the serial "f" command, so captures hold still

// Advances the ride by dt seconds and updates `demo`.
void stepDemo(float dt) {
  if (!frozen) {
    timelineT += dt;
    if (timelineT >= DEMO_LEN) { timelineT = 0; demo.top = 0; }  // loop back to the start
  }
  float t = timelineT;

  // Find the two keyframes either side of now, then blend between them.
  // f runs from 0 (at keyframe a) to 1 (at keyframe b).
  size_t i = 1;
  while (i < KEY_COUNT - 1 && KEYS[i].t < t) i++;
  const Key &a = KEYS[i - 1], &b = KEYS[i];
  float f = constrain((t - a.t) / (b.t - a.t), 0.0f, 1.0f);
  demo.rpm = a.rpm + (b.rpm - a.rpm) * f;
  demo.mph = a.mph + (b.mph - a.mph) * f;
  demo.temp = a.temp + (b.temp - a.temp) * f;
  // A little jitter so the RPM doesn't look too perfect. Skipped during the
  // power-up sweep and while frozen.
  if (t > 2.4f && !frozen) demo.rpm += random(-30, 31);

  // The rest come straight from the time, not the keyframes.
  demo.gpsLock = t >= GPS_LOCK_AT;
  demo.sats = demo.gpsLock ? 7 + ((int)(t / 9) % 4) : 0;
  demo.overheat = t >= OVERHEAT_FROM && t < OVERHEAT_TO;
  demo.batt = t < 2.4f ? 12.6f : 13.8f;
  demo.top = max(demo.top, demo.mph);
  // Running totals, which build up over time instead of following the timeline.
  // The fuel rate is made up, just enough to see the gauge move.
  if (!frozen) {
    demo.trip += demo.mph * dt / 3600.0f;  // miles = mph x hours
    demo.fuel -= (demo.rpm / TACH_MAX) * dt * 0.05f;
    if (demo.fuel < 15) demo.fuel = 82;  // "refill" so the demo can run forever
  }
}

// ---- widgets ---------------------------------------------------------------
// LVGL widgets are objects that remember their own state. Once one is created,
// changing a value is enough; LVGL redraws that part of the screen by itself.
// These are kept global so updateUi() can reach them.
lv_obj_t *face, *tachValue, *fuelArc, *tempArc;
lv_obj_t *mphLabel, *mphUnit, *rpmLabel, *gpsLabel, *fuelLabel, *tempLabel, *statusLabel, *hoursLabel, *cycleLabel;

// Creates a display-only arc centered on the parent. An LVGL arc has two parts:
// the background (LV_PART_MAIN, drawn here in `track` color) and the indicator
// that shows the value (LV_PART_INDICATOR). The knob and touch input are turned off.
lv_obj_t *makeArc(lv_obj_t *parent, int size, int width, int startDeg, int endDeg, lv_color_t track) {
  lv_obj_t *arc = lv_arc_create(parent);
  lv_obj_set_size(arc, size, size);
  lv_obj_center(arc);
  lv_arc_set_rotation(arc, 0);
  lv_arc_set_bg_angles(arc, startDeg, endDeg);
  lv_obj_remove_flag(arc, LV_OBJ_FLAG_CLICKABLE);
  lv_obj_set_style_opa(arc, LV_OPA_TRANSP, LV_PART_KNOB);
  lv_obj_set_style_pad_all(arc, 0, LV_PART_MAIN);
  lv_obj_set_style_arc_width(arc, width, LV_PART_MAIN);
  lv_obj_set_style_arc_width(arc, width, LV_PART_INDICATOR);
  lv_obj_set_style_arc_rounded(arc, false, LV_PART_MAIN);
  lv_obj_set_style_arc_rounded(arc, false, LV_PART_INDICATOR);
  lv_obj_set_style_arc_color(arc, track, LV_PART_MAIN);
  return arc;
}

// Creates a text label on the dial. x and y are offsets from the dial's center.
lv_obj_t *makeLabel(const lv_font_t *font, lv_color_t color, int x, int y) {
  lv_obj_t *l = lv_label_create(face);
  lv_obj_set_style_text_font(l, font, 0);
  lv_obj_set_style_text_color(l, color, 0);
  lv_obj_set_style_text_align(l, LV_TEXT_ALIGN_CENTER, 0);
  lv_label_set_text(l, "");
  lv_obj_align(l, LV_ALIGN_CENTER, x, y);
  return l;
}

// Creates every widget once at startup. Widgets draw in the order they're created,
// so later ones sit on top of earlier ones.
void buildUi() {
  lv_obj_t *scr = lv_screen_active();
  lv_obj_set_style_bg_color(scr, C_BG, 0);
  lv_obj_remove_flag(scr, LV_OBJ_FLAG_SCROLLABLE);

  // The dial fills the round display. Everything below is a child of it, so it
  // all positions relative to the dial.
  face = lv_obj_create(scr);
  lv_obj_set_size(face, SCREEN_W, SCREEN_H);
  lv_obj_center(face);
  lv_obj_set_style_radius(face, LV_RADIUS_CIRCLE, 0);
  lv_obj_set_style_bg_color(face, C_FACE, 0);
  lv_obj_set_style_border_width(face, 0, 0);
  lv_obj_set_style_pad_all(face, 0, 0);
  lv_obj_remove_flag(face, LV_OBJ_FLAG_SCROLLABLE);

  // Tach ring: track, fixed red zone, then the moving value on top. All three are
  // the same size and stacked. The track and red zone hide their indicators, and
  // the moving arc hides its background so the two layers below show through.
  lv_obj_t *track = makeArc(face, 468, 28, ARC_START, ARC_START + ARC_SWEEP, C_TRACK);
  lv_obj_set_style_arc_opa(track, LV_OPA_TRANSP, LV_PART_INDICATOR);
  lv_obj_t *redZone = makeArc(face, 468, 28, tachAngle(TACH_RED), tachAngle(TACH_MAX), C_REDDIM);
  lv_obj_set_style_arc_opa(redZone, LV_OPA_TRANSP, LV_PART_INDICATOR);

  tachValue = makeArc(face, 468, 28, ARC_START, ARC_START + ARC_SWEEP, C_TRACK);
  lv_obj_set_style_arc_opa(tachValue, LV_OPA_TRANSP, LV_PART_MAIN);
  lv_obj_set_style_arc_color(tachValue, C_TACH, LV_PART_INDICATOR);
  lv_arc_set_range(tachValue, 0, TACH_MAX);

  // Tick marks and the 0-8 numbers (x1000 RPM), just inside the ring. 33 ticks
  // with every 4th one major gives a number each 1000 RPM and a minor tick each 250.
  // On a scale, LV_PART_ITEMS styles the minor ticks and LV_PART_INDICATOR the major.
  lv_obj_t *scale = lv_scale_create(face);
  lv_obj_set_size(scale, 408, 408);
  lv_obj_center(scale);
  lv_scale_set_mode(scale, LV_SCALE_MODE_ROUND_INNER);
  lv_scale_set_range(scale, 0, 8);
  lv_scale_set_total_tick_count(scale, 33);
  lv_scale_set_major_tick_every(scale, 4);
  lv_scale_set_label_show(scale, true);
  lv_scale_set_angle_range(scale, ARC_SWEEP);
  lv_scale_set_rotation(scale, ARC_START);
  lv_obj_set_style_arc_opa(scale, LV_OPA_TRANSP, LV_PART_MAIN);
  lv_obj_set_style_length(scale, 6, LV_PART_ITEMS);
  lv_obj_set_style_length(scale, 14, LV_PART_INDICATOR);
  lv_obj_set_style_line_color(scale, C_MUTED, LV_PART_ITEMS);
  lv_obj_set_style_line_color(scale, C_TEXT, LV_PART_INDICATOR);
  lv_obj_set_style_line_width(scale, 2, LV_PART_ITEMS);
  lv_obj_set_style_line_width(scale, 4, LV_PART_INDICATOR);
  lv_obj_set_style_text_color(scale, C_TEXT, LV_PART_INDICATOR);
  lv_obj_set_style_text_font(scale, &lv_font_montserrat_24, LV_PART_INDICATOR);
  lv_obj_set_style_pad_radial(scale, -6, LV_PART_INDICATOR);

  // Fuel on the left, water temperature on the right; both fill upward. Arcs fill
  // clockwise by default, which is upward on the left side but downward on the
  // right, so the temperature arc is set to fill in reverse.
  fuelArc = makeArc(face, 304, 12, 140, 220, C_TRACK);
  lv_arc_set_range(fuelArc, 0, 100);  // percent
  tempArc = makeArc(face, 304, 12, 320, 40, C_TRACK);
  lv_arc_set_range(tempArc, 100, 220);  // degrees F
  lv_arc_set_mode(tempArc, LV_ARC_MODE_REVERSE);

  // Text, listed top to bottom. The numbers are offsets from the dial's center.
  gpsLabel   = makeLabel(&lv_font_montserrat_24, C_AMBER, 0, -120);
  mphLabel    = makeLabel(&font_speed, C_TEXT, 0, -36);
  mphUnit     = makeLabel(&lv_font_montserrat_24, C_MUTED, 0, 24);
  rpmLabel    = makeLabel(&lv_font_montserrat_32, C_TACH, 0, 64);
  fuelLabel   = makeLabel(&lv_font_montserrat_24, C_TEXT, -100, -12);
  tempLabel   = makeLabel(&lv_font_montserrat_24, C_TEXT, 100, -12);
  statusLabel = makeLabel(&lv_font_montserrat_24, C_MUTED, 0, 108);
  hoursLabel  = makeLabel(&lv_font_montserrat_28, C_TEXT, 0, 148);
  cycleLabel  = makeLabel(&lv_font_montserrat_24, C_MUTED, 0, 188);
  lv_label_set_text(mphUnit, "MPH");

  // A reminder that the numbers are made up, in the gap below the ring.
  lv_obj_t *demoTag = makeLabel(&lv_font_montserrat_14, C_MUTED, 0, 218);
  lv_label_set_text(demoTag, "DEMO");
}

// Copies the current values from `demo` onto the widgets. Runs 20 times a second.
void updateUi() {
  char buf[48];
  int rpm = max(0, (int)demo.rpm);
  bool blink = (millis() / 400) % 2;  // flips every 400 ms; shared by all the alerts

  // Tach: the ring and the RPM text change color together at the amber and red marks.
  lv_arc_set_value(tachValue, min(rpm, TACH_MAX));
  lv_color_t tachColor = rpm >= TACH_RED ? C_RED : rpm >= TACH_AMBER ? C_AMBER : C_TACH;
  lv_obj_set_style_arc_color(tachValue, tachColor, LV_PART_INDICATOR);

  // Speed comes from GPS, so without a lock it shows "--" instead of a wrong number.
  if (demo.gpsLock) {
    snprintf(buf, sizeof buf, LV_SYMBOL_GPS " LOCK %d", demo.sats);
    lv_obj_set_style_text_color(gpsLabel, C_GOOD, 0);
    lv_label_set_text(gpsLabel, buf);
    lv_label_set_text_fmt(mphLabel, "%d", (int)(demo.mph + 0.5f));
  } else {
    lv_obj_set_style_text_color(gpsLabel, blink ? C_AMBER : C_MUTED, 0);
    lv_label_set_text(gpsLabel, LV_SYMBOL_GPS " NO LOCK");
    lv_label_set_text(mphLabel, "--");
  }

  // An overheat takes over the RPM line, because that's where the eye already goes.
  // The tach ring still shows RPM. The smaller font keeps the longer text off the arcs.
  if (demo.overheat) {
    lv_obj_set_style_text_font(rpmLabel, &lv_font_montserrat_28, 0);
    lv_obj_set_style_text_color(rpmLabel, blink ? C_RED : C_TEXT, 0);
    lv_label_set_text(rpmLabel, LV_SYMBOL_WARNING " OVERHEAT");
  } else {
    lv_obj_set_style_text_font(rpmLabel, &lv_font_montserrat_32, 0);
    lv_obj_set_style_text_color(rpmLabel, tachColor, 0);
    lv_label_set_text_fmt(rpmLabel, "%d RPM", rpm);
  }

  int fuel = (int)demo.fuel;
  lv_arc_set_value(fuelArc, fuel);
  lv_obj_set_style_arc_color(fuelArc, fuel <= 20 ? C_RED : C_GOOD, LV_PART_INDICATOR);
  lv_label_set_text_fmt(fuelLabel, "FUEL\n%d%%", fuel);

  int temp = (int)demo.temp;
  lv_arc_set_value(tempArc, constrain(temp, 100, 220));
  lv_color_t tempColor = demo.overheat ? C_RED : temp >= 180 ? C_AMBER : C_TACH;
  lv_obj_set_style_arc_color(tempArc, tempColor, LV_PART_INDICATOR);
  // \xC2\xB0 is the degree sign. The string is split so the F isn't read as more hex.
  lv_label_set_text_fmt(tempLabel, "TEMP\n%d\xC2\xB0""F", temp);

  // Decimals are built from whole-number tenths (13.8 V is 138), because LVGL's
  // text formatting doesn't handle floats with these settings.
  int battTenths = (int)(demo.batt * 10 + 0.5f);
  snprintf(buf, sizeof buf, "OIL %s  %d.%d V", demo.oilOk ? "OK" : "LOW", battTenths / 10, battTenths % 10);
  lv_label_set_text(statusLabel, buf);

  int hoursTenths = (int)(demo.hours * 10 + 0.5f);
  lv_label_set_text_fmt(hoursLabel, "%d.%d HRS", hoursTenths / 10, hoursTenths % 10);

  // The bottom line alternates between trip distance and top speed every 4 seconds.
  if ((millis() / 4000) % 2) {
    int tripTenths = (int)(demo.trip * 10);
    lv_label_set_text_fmt(cycleLabel, "TRIP %d.%d MI", tripTenths / 10, tripTenths % 10);
  } else {
    lv_label_set_text_fmt(cycleLabel, "TOP %d MPH", (int)(demo.top + 0.5f));
  }

  // During an overheat the whole dial pulses red, so it's hard to miss.
  lv_obj_set_style_bg_color(face, demo.overheat && blink ? C_REDDIM : C_FACE, 0);
}

// ---- display startup -------------------------------------------------------
// The display has two connections. Pixels arrive over 16 data lines plus timing
// signals. Its settings arrive once at startup over a slow serial link (SPI), and
// that link runs through the Qualia's PCA9554A, an I2C chip that adds extra pins.
constexpr uint8_t EXPANDER_ADDR = 0x3F;
constexpr uint8_t EXPANDER_OUTPUT_REG = 1, EXPANDER_CONFIG_REG = 3;
constexpr uint8_t BIT_SCK = 1 << PCA_TFT_SCK, BIT_CS = 1 << PCA_TFT_CS,
                  BIT_RESET = 1 << PCA_TFT_RESET, BIT_MOSI = 1 << PCA_TFT_MOSI,
                  BIT_BACKLIGHT = 1 << PCA_TFT_BACKLIGHT;

uint8_t expanderPins = 0;  // the last state sent to the expander's outputs

bool writeExpander(uint8_t reg, uint8_t value) {
  Wire.beginTransmission(EXPANDER_ADDR);
  Wire.write(reg);
  Wire.write(value);
  return Wire.endTransmission() == 0;
}

bool setExpanderPins(uint8_t pins) {
  expanderPins = pins;
  return writeExpander(EXPANDER_OUTPUT_REG, pins);
}

// Settings for this display (TL021WVC02, ST7701S chip), from Adafruit's Qualia
// guide. Each row is: command, number of data bytes, data. If the count has 0x80
// added, one more byte follows the data: how many milliseconds to wait.
const uint8_t PANEL_INIT[] = {
  0xff, 0x05, 0x77, 0x01, 0x00, 0x00, 0x10,
  0xc0, 0x02, 0x3b, 0x00,
  0xc1, 0x02, 0x0b, 0x02,
  0xc2, 0x02, 0x00, 0x02,
  0xcc, 0x01, 0x10,
  0xcd, 0x01, 0x08,
  0xb0, 0x10, 0x02, 0x13, 0x1b, 0x0d, 0x10, 0x05, 0x08, 0x07, 0x07, 0x24, 0x04, 0x11, 0x0e, 0x2c, 0x33, 0x1d,
  0xb1, 0x10, 0x05, 0x13, 0x1b, 0x0d, 0x11, 0x05, 0x08, 0x07, 0x07, 0x24, 0x04, 0x11, 0x0e, 0x2c, 0x33, 0x1d,
  0xff, 0x05, 0x77, 0x01, 0x00, 0x00, 0x11,
  0xb0, 0x01, 0x5d,
  0xb1, 0x01, 0x43,
  0xb2, 0x01, 0x81,
  0xb3, 0x01, 0x80,
  0xb5, 0x01, 0x43,
  0xb7, 0x01, 0x85,
  0xb8, 0x01, 0x20,
  0xc1, 0x01, 0x78,
  0xc2, 0x01, 0x78,
  0xd0, 0x01, 0x88,
  0xe0, 0x03, 0x00, 0x00, 0x02,
  0xe1, 0x0b, 0x03, 0xa0, 0x00, 0x00, 0x04, 0xa0, 0x00, 0x00, 0x00, 0x20, 0x20,
  0xe2, 0x0d, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00,
  0xe3, 0x04, 0x00, 0x00, 0x11, 0x00,
  0xe4, 0x02, 0x22, 0x00,
  0xe5, 0x10, 0x05, 0xec, 0xa0, 0xa0, 0x07, 0xee, 0xa0, 0xa0, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00,
  0xe6, 0x04, 0x00, 0x00, 0x11, 0x00,
  0xe7, 0x02, 0x22, 0x00,
  0xe8, 0x10, 0x06, 0xed, 0xa0, 0xa0, 0x08, 0xef, 0xa0, 0xa0, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00,
  0xeb, 0x07, 0x00, 0x00, 0x40, 0x40, 0x00, 0x00, 0x00,
  0xed, 0x10, 0xff, 0xff, 0xff, 0xba, 0x0a, 0xbf, 0x45, 0xff, 0xff, 0x54, 0xfb, 0xa0, 0xab, 0xff, 0xff, 0xff,
  0xef, 0x06, 0x10, 0x0d, 0x04, 0x08, 0x3f, 0x1f,
  0xff, 0x05, 0x77, 0x01, 0x00, 0x00, 0x13,
  0xef, 0x01, 0x08,
  0xff, 0x05, 0x77, 0x01, 0x00, 0x00, 0x00,
  0x36, 0x01, 0x00,
  0x3a, 0x01, 0x60,
  0x11, 0x80, 0x64,
  0x29, 0x80, 0x32,
};

// Sends one byte to the display, first a bit that says whether it's a command (0)
// or data (1), then 8 bits, highest first. The display reads each bit as the clock
// goes high. The expander accepts a string of pin states in one I2C message, so the
// whole byte goes at once.
bool sendPanelByte(bool isData, uint8_t value) {
  uint16_t bits = (isData ? 0x100 : 0) | value;
  Wire.beginTransmission(EXPANDER_ADDR);
  Wire.write(EXPANDER_OUTPUT_REG);
  for (int i = 8; i >= 0; i--) {
    uint8_t pins = expanderPins & ~(BIT_SCK | BIT_MOSI);
    if (bits >> i & 1) pins |= BIT_MOSI;
    Wire.write(pins);            // clock low, bit ready
    Wire.write(pins | BIT_SCK);  // clock high, display reads it
  }
  return Wire.endTransmission() == 0;
}

// Resets the display and sends its settings. Returns false if the expander
// stops answering.
bool configurePanel() {
  Wire.begin(SDA, SCL, 400000);
  // Set the pin states before making them outputs. The backlight stays off, so
  // startup garbage never shows. The other three pins stay inputs.
  bool ok = setExpanderPins(BIT_CS | BIT_RESET);
  ok &= writeExpander(EXPANDER_CONFIG_REG,
                      (uint8_t)~(BIT_SCK | BIT_CS | BIT_RESET | BIT_MOSI | BIT_BACKLIGHT));
  if (!ok) return false;

  setExpanderPins(BIT_CS);  // reset is active low
  delay(10);
  setExpanderPins(BIT_CS | BIT_RESET);
  delay(120);

  for (size_t i = 0; i < sizeof PANEL_INIT;) {
    uint8_t command = PANEL_INIT[i++], count = PANEL_INIT[i++];
    setExpanderPins(BIT_RESET);  // chip select is active low
    ok &= sendPanelByte(false, command);
    for (int n = count & 0x7F; n > 0; n--) ok &= sendPanelByte(true, PANEL_INIT[i++]);
    setExpanderPins(BIT_CS | BIT_RESET);
    if (count & 0x80) delay(PANEL_INIT[i++]);
  }
  return ok;
}

esp_lcd_panel_handle_t panel = nullptr;
SemaphoreHandle_t frameSent;  // signaled each time a whole frame has gone out

bool IRAM_ATTR onFrameSent(esp_lcd_panel_handle_t, const esp_lcd_rgb_panel_event_data_t *, void *) {
  BaseType_t woken = pdFALSE;
  xSemaphoreGiveFromISR(frameSent, &woken);
  return woken == pdTRUE;
}

// Starts the ESP32-S3's display hardware, which then sends frames continuously
// without any help from the main program.
esp_err_t startPanel() {
  esp_lcd_rgb_panel_config_t c = {};
  c.clk_src = LCD_CLK_SRC_DEFAULT;
  // Timings from Adafruit's Qualia guide: 16 MHz works out to about 48 frames a second.
  c.timings.pclk_hz = 16000000;
  c.timings.h_res = SCREEN_W;
  c.timings.v_res = SCREEN_H;
  c.timings.hsync_pulse_width = 20;
  c.timings.hsync_front_porch = 40;
  c.timings.hsync_back_porch = 40;
  c.timings.vsync_pulse_width = 10;
  c.timings.vsync_front_porch = 40;
  c.timings.vsync_back_porch = 40;
  c.data_width = 16;
  c.bits_per_pixel = 16;
  c.num_fbs = 2;  // one on screen, one being drawn
  // Frames live in external RAM. Copying them out through a small internal buffer
  // keeps the picture steady when something else is using that RAM.
  c.flags.fb_in_psram = true;
  c.bounce_buffer_size_px = SCREEN_W * 10;
  c.hsync_gpio_num = TFT_HSYNC;
  c.vsync_gpio_num = TFT_VSYNC;
  c.de_gpio_num = TFT_DE;
  c.pclk_gpio_num = TFT_PCLK;
  c.disp_gpio_num = -1;
  // Lowest bit first: 5 bits of blue, 6 of green, 5 of red. If red and blue are
  // swapped on screen, look here.
  const int dataPins[16] = {TFT_B1, TFT_B2, TFT_B3, TFT_B4, TFT_B5,
                            TFT_G0, TFT_G1, TFT_G2, TFT_G3, TFT_G4, TFT_G5,
                            TFT_R1, TFT_R2, TFT_R3, TFT_R4, TFT_R5};
  for (int i = 0; i < 16; i++) c.data_gpio_nums[i] = dataPins[i];

  esp_err_t err = esp_lcd_new_rgb_panel(&c, &panel);
  if (err != ESP_OK) return err;

  frameSent = xSemaphoreCreateBinary();
  esp_lcd_rgb_panel_event_callbacks_t callbacks = {};
  callbacks.on_frame_buf_complete = onFrameSent;
  err = esp_lcd_rgb_panel_register_event_callbacks(panel, &callbacks, nullptr);
  if (err == ESP_OK) err = esp_lcd_panel_reset(panel);
  if (err == ESP_OK) err = esp_lcd_panel_init(panel);
  return err;
}

// ---- display glue ----------------------------------------------------------
uint32_t frameCount = 0;
bool capturing = false;

// Sends a frame over USB in small pieces, because one big write would time out.
// Gives up if the computer stops reading.
void sendFrame(const uint8_t *px) {
  Serial.printf("RECT 0 0 %d %d\n", SCREEN_W, SCREEN_H);
  size_t sent = 0;
  uint32_t lastProgress = millis();
  while (sent < FRAME_BYTES && millis() - lastProgress < 1000) {
    size_t n = Serial.write(px + sent, min((size_t)2048, FRAME_BYTES - sent));
    sent += n;
    if (n) lastProgress = millis();
    else delay(1);
  }
}

// LVGL calls this for each area it has redrawn. Once the last one is done, the
// hidden frame is complete, so swap it onto the screen. Then wait until the old
// frame has finished going out, because LVGL draws into that one next. Swapping
// whole frames means a half-drawn one never shows.
void flushCb(lv_display_t *disp, const lv_area_t *, uint8_t *px) {
  if (lv_display_flush_is_last(disp)) {
    frameCount++;
    if (capturing) sendFrame(px);
    esp_lcd_panel_draw_bitmap(panel, 0, 0, SCREEN_W, SCREEN_H, px);
    xSemaphoreTake(frameSent, 0);  // ignore a signal from before the swap
    xSemaphoreTake(frameSent, pdMS_TO_TICKS(100));
  }
  lv_display_flush_ready(disp);
}

// Redraws the whole screen and sends that frame over USB. It shows what LVGL drew,
// so it can't show display problems like wrong colors.
void sendCapture() {
  capturing = true;
  Serial.printf("\nCAPTURE %d %d\n", SCREEN_W, SCREEN_H);
  lv_obj_invalidate(lv_screen_active());
  lv_refr_now(NULL);
  Serial.println("DONE");
  capturing = false;
}

// LVGL has its own fixed block of memory (LV_MEM_SIZE in lv_conf.h), so its free
// space is listed separately.
void printInfo() {
  lv_mem_monitor_t mem;
  lv_mem_monitor(&mem);
  Serial.printf("frames drawn %lu in %lu s, free: internal %lu, external %lu, LVGL %lu\n",
                (unsigned long)frameCount, (unsigned long)(millis() / 1000),
                (unsigned long)ESP.getFreeHeap(), (unsigned long)ESP.getFreePsram(),
                (unsigned long)mem.free_size);
}

// Collects characters until the end of a line, then runs that line as a command.
void handleSerial() {
  static String line;
  while (Serial.available()) {
    char c = Serial.read();
    if (c != '\n' && c != '\r') { if (line.length() < 32) line += c; continue; }
    line.trim();
    if (line == "s") sendCapture();
    else if (line == "r") frozen = false;
    else if (line == "i") printInfo();
    else if (line.startsWith("f ")) { timelineT = line.substring(2).toFloat(); frozen = true; }
    line = "";
  }
}

// Reports a startup problem every 2 seconds, so it shows whenever the serial
// monitor is opened.
void stopWithError(const char *message) {
  while (true) {
    Serial.println(message);
    delay(2000);
  }
}

void setup() {
  Serial.begin(921600);  // the speed is ignored, because this is the chip's own USB
  if (!configurePanel()) stopWithError("Display setup failed: no answer from the I/O chip at 0x3F");
  esp_err_t err = startPanel();
  if (err != ESP_OK) {
    static char message[80];
    snprintf(message, sizeof message, "Display failed to start: %s. Is PSRAM set to OPI?", esp_err_to_name(err));
    stopWithError(message);
  }

  // Set up LVGL: give it a clock, then tell it the screen size, how to show a
  // finished frame (flushCb) and where to draw. DIRECT mode draws straight into
  // the display's two frames, and LVGL copies recent changes across so both match.
  lv_init();
  lv_tick_set_cb([]() -> uint32_t { return millis(); });
  void *frameA, *frameB;
  esp_lcd_rgb_panel_get_frame_buffer(panel, 2, &frameA, &frameB);
  lv_display_t *disp = lv_display_create(SCREEN_W, SCREEN_H);
  lv_display_set_flush_cb(disp, flushCb);
  // The panel starts out showing frame A, so LVGL draws into B first.
  lv_display_set_buffers(disp, frameB, frameA, FRAME_BYTES, LV_DISPLAY_RENDER_MODE_DIRECT);

  buildUi();
  updateUi();
  lv_refr_now(NULL);
  setExpanderPins(expanderPins | BIT_BACKLIGHT);  // the first frame is ready to see
  Serial.println("dash mockup up");
  printInfo();
}

void loop() {
  static uint32_t lastStep = 0;
  uint32_t now = millis();
  // Update the values 20 times a second, using the actual time since the last
  // update so the ride keeps correct time even if a redraw runs long.
  if (now - lastStep >= 50) {
    stepDemo((now - lastStep) / 1000.0f);
    updateUi();
    lastStep = now;
  }
  lv_timer_handler();  // LVGL redraws anything changed, at most about 30 times a second
  handleSerial();
  delay(2);
}
