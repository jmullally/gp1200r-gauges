/*
  GP1200R dash mockup
  -------------------
  A preview of the round dash layout, drawn as a 240 px circle on the CYD's
  320x240 screen. All values are simulated; nothing here reads the ski.

  Board: ESP32 Dev Module, Arduino-ESP32 core 3.x
  Libraries: lvgl 9, LovyanGFX. firmware/lv_conf.h goes in Documents/Arduino/libraries.

  How it works:
    1. stepDemo() works out what the ski is "doing" right now from a scripted
       timeline and stores it in the `demo` struct.
    2. updateUi() copies those values onto the screen widgets, which buildUi()
       created once at startup.
    3. lv_timer_handler() lets LVGL redraw whatever changed. LVGL only renders
       pixels into a memory buffer; flushCb() is what sends them to the screen.

  LovyanGFX talks to the display chip and LVGL handles the gauges and text. In
  the real firmware, only stepDemo() should need replacing: sensor readings
  would fill the same kind of struct and the screen code would stay about the same.

  Serial commands (921600 baud):
    f <seconds>  freeze the demo at that point in the timeline
    r            resume
    s            send a screen capture (see tools/cyd_capture.py)
    i            print display readback, redraw count and free memory
*/

#define LGFX_USE_V1
#include <LovyanGFX.hpp>
#include <lvgl.h>

// The ELEGOO CYD is listed with an ILI9341. A white screen means the wrong controller.
#define PANEL_IS_ST7789 0
// Flip these if colors come out wrong.
#define PANEL_INVERT false
#define PANEL_BGR    false

// Size after setRotation() in setup(), which makes the screen landscape.
constexpr int SCREEN_W = 320, SCREEN_H = 240;
constexpr int PIN_BACKLIGHT = 21;
constexpr int PINS_RGB_LED[] = {22, 16, 17};  // active low
constexpr int PIN_AUDIO_ENABLE = 4;           // active low

// Tells LovyanGFX how the display is wired on this board. The Qualia would need
// its own version of this class, because its round display isn't on SPI.
class Display : public lgfx::LGFX_Device {
#if PANEL_IS_ST7789
  lgfx::Panel_ST7789 panel;
#else
  lgfx::Panel_ILI9341 panel;
#endif
  lgfx::Bus_SPI bus;

public:
  Display() {
    // The SPI connection to the display chip.
    auto b = bus.config();
    b.spi_host = HSPI_HOST;
    b.spi_mode = 0;
    b.freq_write = 40000000;
    b.freq_read = 16000000;
    b.dma_channel = SPI_DMA_CH_AUTO;
    b.pin_sclk = 14;
    b.pin_mosi = 13;
    b.pin_miso = 12;
    b.pin_dc = 2;  // tells the display whether a byte is a command or pixel data
    bus.config(b);
    panel.setBus(&bus);

    // The display itself.
    auto p = panel.config();
    p.pin_cs = 15;
    p.pin_rst = -1;  // no reset pin of its own; it shares the ESP32's EN reset line
    p.pin_busy = -1;
    p.panel_width = 240;
    p.panel_height = 320;
    p.readable = true;
    p.invert = PANEL_INVERT;
    p.rgb_order = PANEL_BGR;
    p.bus_shared = false;
    panel.config(p);
    setPanel(&panel);
  }
};

Display lcd;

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

  lv_obj_t *demoTag = lv_label_create(scr);
  lv_label_set_text(demoTag, "DEMO\nDATA");
  lv_obj_set_style_text_font(demoTag, &lv_font_montserrat_12, 0);
  lv_obj_set_style_text_color(demoTag, C_MUTED, 0);
  lv_obj_set_pos(demoTag, 2, 2);

  // The dial: a 240 px circle standing in for the round display. Everything
  // below is a child of it, so it all positions relative to the dial.
  face = lv_obj_create(scr);
  lv_obj_set_size(face, 240, 240);
  lv_obj_center(face);
  lv_obj_set_style_radius(face, LV_RADIUS_CIRCLE, 0);
  lv_obj_set_style_bg_color(face, C_FACE, 0);
  lv_obj_set_style_border_width(face, 0, 0);
  lv_obj_set_style_pad_all(face, 0, 0);
  lv_obj_remove_flag(face, LV_OBJ_FLAG_SCROLLABLE);

  // Tach ring: track, fixed red zone, then the moving value on top. All three are
  // the same size and stacked. The track and red zone hide their indicators, and
  // the moving arc hides its background so the two layers below show through.
  lv_obj_t *track = makeArc(face, 234, 14, ARC_START, ARC_START + ARC_SWEEP, C_TRACK);
  lv_obj_set_style_arc_opa(track, LV_OPA_TRANSP, LV_PART_INDICATOR);
  lv_obj_t *redZone = makeArc(face, 234, 14, tachAngle(TACH_RED), tachAngle(TACH_MAX), C_REDDIM);
  lv_obj_set_style_arc_opa(redZone, LV_OPA_TRANSP, LV_PART_INDICATOR);

  tachValue = makeArc(face, 234, 14, ARC_START, ARC_START + ARC_SWEEP, C_TRACK);
  lv_obj_set_style_arc_opa(tachValue, LV_OPA_TRANSP, LV_PART_MAIN);
  lv_obj_set_style_arc_color(tachValue, C_TACH, LV_PART_INDICATOR);
  lv_arc_set_range(tachValue, 0, TACH_MAX);

  // Tick marks and the 0-8 numbers (x1000 RPM), just inside the ring. 33 ticks
  // with every 4th one major gives a number each 1000 RPM and a minor tick each 250.
  // On a scale, LV_PART_ITEMS styles the minor ticks and LV_PART_INDICATOR the major.
  lv_obj_t *scale = lv_scale_create(face);
  lv_obj_set_size(scale, 204, 204);
  lv_obj_center(scale);
  lv_scale_set_mode(scale, LV_SCALE_MODE_ROUND_INNER);
  lv_scale_set_range(scale, 0, 8);
  lv_scale_set_total_tick_count(scale, 33);
  lv_scale_set_major_tick_every(scale, 4);
  lv_scale_set_label_show(scale, true);
  lv_scale_set_angle_range(scale, ARC_SWEEP);
  lv_scale_set_rotation(scale, ARC_START);
  lv_obj_set_style_arc_opa(scale, LV_OPA_TRANSP, LV_PART_MAIN);
  lv_obj_set_style_length(scale, 3, LV_PART_ITEMS);
  lv_obj_set_style_length(scale, 7, LV_PART_INDICATOR);
  lv_obj_set_style_line_color(scale, C_MUTED, LV_PART_ITEMS);
  lv_obj_set_style_line_color(scale, C_TEXT, LV_PART_INDICATOR);
  lv_obj_set_style_line_width(scale, 1, LV_PART_ITEMS);
  lv_obj_set_style_line_width(scale, 2, LV_PART_INDICATOR);
  lv_obj_set_style_text_color(scale, C_TEXT, LV_PART_INDICATOR);
  lv_obj_set_style_text_font(scale, &lv_font_montserrat_12, LV_PART_INDICATOR);
  lv_obj_set_style_pad_radial(scale, -3, LV_PART_INDICATOR);

  // Fuel on the left, water temperature on the right; both fill upward. Arcs fill
  // clockwise by default, which is upward on the left side but downward on the
  // right, so the temperature arc is set to fill in reverse.
  fuelArc = makeArc(face, 146, 6, 140, 220, C_TRACK);
  lv_arc_set_range(fuelArc, 0, 100);  // percent
  tempArc = makeArc(face, 146, 6, 320, 40, C_TRACK);
  lv_arc_set_range(tempArc, 100, 220);  // degrees F
  lv_arc_set_mode(tempArc, LV_ARC_MODE_REVERSE);

  // Text, listed top to bottom. The numbers are offsets from the dial's center.
  gpsLabel   = makeLabel(&lv_font_montserrat_12, C_AMBER, 0, -60);
  mphLabel    = makeLabel(&lv_font_montserrat_48, C_TEXT, 0, -18);
  mphUnit     = makeLabel(&lv_font_montserrat_12, C_MUTED, 0, 12);
  rpmLabel    = makeLabel(&lv_font_montserrat_16, C_TACH, 0, 32);
  fuelLabel   = makeLabel(&lv_font_montserrat_12, C_TEXT, -50, -6);
  tempLabel   = makeLabel(&lv_font_montserrat_12, C_TEXT, 50, -6);
  statusLabel = makeLabel(&lv_font_montserrat_12, C_MUTED, 0, 54);
  hoursLabel  = makeLabel(&lv_font_montserrat_14, C_TEXT, 0, 74);
  cycleLabel  = makeLabel(&lv_font_montserrat_12, C_MUTED, 0, 94);
  lv_label_set_text(mphUnit, "MPH");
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
    lv_obj_set_style_text_font(rpmLabel, &lv_font_montserrat_14, 0);
    lv_obj_set_style_text_color(rpmLabel, blink ? C_RED : C_TEXT, 0);
    lv_label_set_text(rpmLabel, LV_SYMBOL_WARNING " OVERHEAT");
  } else {
    lv_obj_set_style_text_font(rpmLabel, &lv_font_montserrat_16, 0);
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

// ---- display glue ----------------------------------------------------------
// LVGL renders into this buffer, then hands it to flushCb. It holds 40 lines at
// 2 bytes per pixel, so a bigger change goes out in several chunks. That saves a
// lot of RAM compared with a full 320x240 frame.
constexpr size_t DRAW_BUF_BYTES = SCREEN_W * 40 * 2;
alignas(4) uint8_t drawBuf[DRAW_BUF_BYTES];  // LVGL 9 rejects an unaligned buffer
uint32_t flushCount = 0;
bool capturing = false;

// The link between LVGL and the screen: LVGL calls this with a rectangle of finished
// pixels, and LovyanGFX sends them out over SPI. During a capture, the same pixels
// also go out over USB, so a capture is exactly what LVGL drew. It can't show
// display problems like wrong colors or a white screen.
void flushCb(lv_display_t *disp, const lv_area_t *a, uint8_t *px) {
  int w = a->x2 - a->x1 + 1, h = a->y2 - a->y1 + 1;
  flushCount++;
  lcd.startWrite();
  lcd.setAddrWindow(a->x1, a->y1, w, h);
  lcd.writePixels((lgfx::rgb565_t *)px, w * h);
  lcd.endWrite();
  if (capturing) {
    Serial.printf("RECT %d %d %d %d\n", a->x1, a->y1, w, h);
    Serial.write(px, w * h * 2);
  }
  lv_display_flush_ready(disp);
}

// Marks the whole screen as changed and redraws it right away, so every pixel
// passes through flushCb. tools/cyd_capture.py rebuilds the image from the RECTs.
void sendCapture() {
  capturing = true;
  Serial.printf("\nCAPTURE %d %d\n", SCREEN_W, SCREEN_H);
  lv_obj_invalidate(lv_screen_active());
  lv_refr_now(NULL);
  Serial.println("DONE");
  capturing = false;
}

// Prints the display's ID and writes a test pixel in a corner, then reads it back.
// On this board the reads all come back zero even though drawing works, so zeros
// here don't mean the display is faulty.
void printPanelInfo() {
  lcd.drawPixel(0, 0, (uint16_t)0xF81F);
  uint16_t readback = lcd.readPixel(0, 0);
  lcd.drawPixel(0, 0, (uint16_t)0x0000);
  Serial.printf("id04 0x%08lX, idD3 0x%08lX, pixel wrote F81F read %04X, flushes %lu, free heap %lu\n",
                (unsigned long)lcd.getPanel()->readCommand(0x04, 0, 4),
                (unsigned long)lcd.getPanel()->readCommand(0xD3, 0, 4),
                readback, (unsigned long)flushCount, (unsigned long)ESP.getFreeHeap());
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
    else if (line == "i") printPanelInfo();
    else if (line.startsWith("f ")) { timelineT = line.substring(2).toFloat(); frozen = true; }
    line = "";
  }
}

void setup() {
  Serial.begin(921600);
  // Both are active low, so HIGH turns off the RGB LED and the speaker amp.
  for (int pin : PINS_RGB_LED) { pinMode(pin, OUTPUT); digitalWrite(pin, HIGH); }
  pinMode(PIN_AUDIO_ENABLE, OUTPUT);
  digitalWrite(PIN_AUDIO_ENABLE, HIGH);

  lcd.init();
  lcd.setRotation(3);  // landscape; use 1 if the image is upside down
  lcd.fillScreen(0);
  // Backlight goes on after the screen is cleared, so startup garbage never shows.
  pinMode(PIN_BACKLIGHT, OUTPUT);
  digitalWrite(PIN_BACKLIGHT, HIGH);

  // Set up LVGL: give it a clock, then tell it the screen size, how to send
  // pixels (flushCb) and where to render them (drawBuf). PARTIAL mode means it
  // redraws only the areas that changed.
  lv_init();
  lv_tick_set_cb([]() -> uint32_t { return millis(); });
  lv_display_t *disp = lv_display_create(SCREEN_W, SCREEN_H);
  lv_display_set_flush_cb(disp, flushCb);
  lv_display_set_buffers(disp, drawBuf, NULL, DRAW_BUF_BYTES, LV_DISPLAY_RENDER_MODE_PARTIAL);

  buildUi();
  Serial.println("dash mockup up");
  printPanelInfo();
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
