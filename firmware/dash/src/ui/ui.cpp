#include "ui.h"

#include <lvgl.h>
#include <math.h>
#include <stdarg.h>
#include <stdio.h>
#include <string.h>

#include <initializer_list>

LV_FONT_DECLARE(font_speed);  // 96 px digits, in font_speed.c

#define DEGREE "\xC2\xB0"  // the degree sign

// ---- palette -------------------------------------------------------------
static const lv_color_t C_BG     = lv_color_hex(0x000000);
static const lv_color_t C_FACE   = lv_color_hex(0x0A0F13);
static const lv_color_t C_TRACK  = lv_color_hex(0x1C262D);
static const lv_color_t C_TEXT   = lv_color_hex(0xFFFFFF);
static const lv_color_t C_MUTED  = lv_color_hex(0x93A3AD);
static const lv_color_t C_TACH   = lv_color_hex(0x27C6F2);
static const lv_color_t C_GOOD   = lv_color_hex(0x35D46A);
static const lv_color_t C_AMBER  = lv_color_hex(0xFFB020);
static const lv_color_t C_RED    = lv_color_hex(0xFF3B30);
static const lv_color_t C_REDDIM = lv_color_hex(0x6B1A16);

constexpr int SIZE = 480;
constexpr int TACH_MAX = 8000;  // end of the scale; the ring stays full above it
// LVGL measures angles clockwise from 3 o'clock, so the ring starts at the lower
// left (135) and runs 270 degrees over the top to the lower right, like a car tach.
constexpr int ARC_START = 135, ARC_SWEEP = 270;

static int tachAngle(float rpm) { return (int)(ARC_START + ARC_SWEEP * LV_CLAMP(0, rpm, TACH_MAX) / TACH_MAX) % 360; }

// ---- helpers ---------------------------------------------------------------
// LVGL redraws a widget whenever something is set on it, even to the same value.
// These skip the ones that haven't changed, which keeps the display quick.
static void setText(lv_obj_t *label, const char *format, ...) __attribute__((format(printf, 2, 3)));
static void setText(lv_obj_t *label, const char *format, ...) {
  char buf[96];
  va_list args;
  va_start(args, format);
  vsnprintf(buf, sizeof buf, format, args);
  va_end(args);
  if (strcmp(lv_label_get_text(label), buf) != 0) lv_label_set_text(label, buf);
}
static void setColor(lv_obj_t *label, lv_color_t c) {
  if (!lv_color_eq(lv_obj_get_style_text_color(label, LV_PART_MAIN), c)) lv_obj_set_style_text_color(label, c, 0);
}
static void setArcColor(lv_obj_t *arc, lv_color_t c) {
  if (!lv_color_eq(lv_obj_get_style_arc_color(arc, LV_PART_INDICATOR), c)) lv_obj_set_style_arc_color(arc, c, LV_PART_INDICATOR);
}
static void setBackground(lv_obj_t *obj, lv_color_t c) {
  if (!lv_color_eq(lv_obj_get_style_bg_color(obj, LV_PART_MAIN), c)) lv_obj_set_style_bg_color(obj, c, 0);
}
static void setArc(lv_obj_t *arc, int value) {
  if (lv_arc_get_value(arc) != value) lv_arc_set_value(arc, value);
}
static void show(lv_obj_t *obj, bool visible) {
  if (lv_obj_has_flag(obj, LV_OBJ_FLAG_HIDDEN) == visible) {
    if (visible) lv_obj_remove_flag(obj, LV_OBJ_FLAG_HIDDEN);
    else lv_obj_add_flag(obj, LV_OBJ_FLAG_HIDDEN);
  }
}

// A full-size page. One is visible at a time.
static lv_obj_t *makePage(lv_obj_t *parent, lv_color_t color, bool filled) {
  lv_obj_t *page = lv_obj_create(parent);
  lv_obj_set_size(page, SIZE, SIZE);
  lv_obj_center(page);
  lv_obj_set_style_radius(page, LV_RADIUS_CIRCLE, 0);
  lv_obj_set_style_bg_color(page, color, 0);
  lv_obj_set_style_bg_opa(page, filled ? LV_OPA_COVER : LV_OPA_TRANSP, 0);
  lv_obj_set_style_border_width(page, 0, 0);
  lv_obj_set_style_pad_all(page, 0, 0);
  lv_obj_remove_flag(page, LV_OBJ_FLAG_SCROLLABLE);
  return page;
}

// A display-only arc centered on the parent: a track in one color, with the value
// drawn over it. The knob and touch input are turned off.
static lv_obj_t *makeArc(lv_obj_t *parent, int size, int width, int startDeg, int endDeg, lv_color_t track) {
  lv_obj_t *arc = lv_arc_create(parent);
  lv_obj_set_size(arc, size, size);
  lv_obj_center(arc);
  lv_arc_set_rotation(arc, 0);
  lv_arc_set_bg_angles(arc, startDeg, endDeg);
  lv_obj_remove_flag(arc, LV_OBJ_FLAG_CLICKABLE);
  lv_obj_set_style_opa(arc, LV_OPA_TRANSP, LV_PART_KNOB);
  lv_obj_set_style_pad_all(arc, 0, LV_PART_MAIN);
  for (int part : {(int)LV_PART_MAIN, (int)LV_PART_INDICATOR}) {
    lv_obj_set_style_arc_width(arc, width, part);
    lv_obj_set_style_arc_rounded(arc, false, part);
  }
  lv_obj_set_style_arc_color(arc, track, LV_PART_MAIN);
  return arc;
}

// A text label. x and y are offsets from the center of the display.
static lv_obj_t *makeLabel(lv_obj_t *parent, const lv_font_t *font, lv_color_t color, int x, int y, const char *text = "") {
  lv_obj_t *l = lv_label_create(parent);
  lv_obj_set_style_text_font(l, font, 0);
  lv_obj_set_style_text_color(l, color, 0);
  lv_obj_set_style_text_align(l, LV_TEXT_ALIGN_CENTER, 0);
  lv_label_set_text(l, text);
  lv_obj_align(l, LV_ALIGN_CENTER, x, y);
  return l;
}

constexpr int ROW = 165;  // half the width of a row, which fits the circle up to 150 px from center
// A line with a name on the left and a value on the right. Returns the value.
static lv_obj_t *makeRow(lv_obj_t *parent, const char *name, int y, int halfWidth, const lv_font_t *font) {
  lv_obj_t *l = makeLabel(parent, font, C_MUTED, 0, 0, name);
  lv_obj_align(l, LV_ALIGN_LEFT_MID, SIZE / 2 - halfWidth, y);
  lv_obj_t *value = makeLabel(parent, font, C_TEXT, 0, 0);
  lv_obj_align(value, LV_ALIGN_RIGHT_MID, halfWidth - SIZE / 2, y);
  return value;
}

// ---- widgets ---------------------------------------------------------------
static lv_obj_t *face, *pages[6], *overheatPage, *overheatSpeed, *banner, *demoTag;
// Gauges
static lv_obj_t *tachArc, *redZone, *fuelArc, *tempArc;
static lv_obj_t *speedLabel, *unitLabel, *rpmLabel, *gpsLabel, *fuelLabel, *tempLabel, *statusLabel, *hoursLabel, *cycleLabel;
// Motion
static lv_obj_t *leanArc, *leanLabel, *leanSide, *gLabel, *motionSpeed, *motionRpm;
// Details
static lv_obj_t *dTrip, *dTop, *dOdo, *dHours, *dWater, *dBatt, *dPaddle, *dGps;
// Summary
static lv_obj_t *sTime, *sMiles, *sTop, *sRpm, *sLean, *sHours, *sOff;
// Status
static lv_obj_t *wFuel, *wHours, *wBatt, *wTime, *wMiles, *wTop, *wOff;
// Download
static lv_obj_t *lText, *lNetwork, *lPassword, *lAddress, *lHint;

static void buildGauges(lv_obj_t *p, const Settings &s) {
  // Tach ring: track, fixed red zone, then the moving value on top. The first two hide
  // their values, and the moving arc hides its track so that they show through.
  lv_obj_t *track = makeArc(p, 468, 28, ARC_START, ARC_START + ARC_SWEEP, C_TRACK);
  lv_obj_set_style_arc_opa(track, LV_OPA_TRANSP, LV_PART_INDICATOR);
  redZone = makeArc(p, 468, 28, tachAngle(s.tachRed), tachAngle(TACH_MAX), C_REDDIM);
  lv_obj_set_style_arc_opa(redZone, LV_OPA_TRANSP, LV_PART_INDICATOR);
  tachArc = makeArc(p, 468, 28, ARC_START, ARC_START + ARC_SWEEP, C_TRACK);
  lv_obj_set_style_arc_opa(tachArc, LV_OPA_TRANSP, LV_PART_MAIN);
  lv_obj_set_style_arc_color(tachArc, C_TACH, LV_PART_INDICATOR);
  lv_arc_set_range(tachArc, 0, TACH_MAX);

  // Tick marks and the 0 to 8 numbers (x1000 rpm): a number each 1000, a tick each 250.
  lv_obj_t *scale = lv_scale_create(p);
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
  // clockwise, which is downward on the right side, so that one is reversed.
  fuelArc = makeArc(p, 304, 12, 140, 220, C_TRACK);
  lv_arc_set_range(fuelArc, 0, 100);
  tempArc = makeArc(p, 304, 12, 320, 40, C_TRACK);
  lv_arc_set_range(tempArc, 100, 220);
  lv_arc_set_mode(tempArc, LV_ARC_MODE_REVERSE);

  gpsLabel    = makeLabel(p, &lv_font_montserrat_24, C_AMBER, 0, -120);
  speedLabel  = makeLabel(p, &font_speed, C_TEXT, 0, -36);
  unitLabel   = makeLabel(p, &lv_font_montserrat_24, C_MUTED, 0, 24, "MPH");
  rpmLabel    = makeLabel(p, &lv_font_montserrat_32, C_TACH, 0, 64);
  fuelLabel   = makeLabel(p, &lv_font_montserrat_24, C_TEXT, -100, -12);
  tempLabel   = makeLabel(p, &lv_font_montserrat_24, C_TEXT, 100, -12);
  statusLabel = makeLabel(p, &lv_font_montserrat_24, C_MUTED, 0, 108);
  hoursLabel  = makeLabel(p, &lv_font_montserrat_28, C_TEXT, 0, 148);
  cycleLabel  = makeLabel(p, &lv_font_montserrat_24, C_MUTED, 0, 188);
}

static void buildMotion(lv_obj_t *p) {
  // The arc grows from the top toward the side the ski leans to.
  leanArc = makeArc(p, 460, 24, 180, 0, C_TRACK);
  lv_arc_set_range(leanArc, -60, 60);
  lv_arc_set_mode(leanArc, LV_ARC_MODE_SYMMETRICAL);
  lv_obj_set_style_arc_color(leanArc, C_TACH, LV_PART_INDICATOR);
  makeLabel(p, &lv_font_montserrat_24, C_MUTED, 0, -160, "LEAN");
  leanLabel = makeLabel(p, &font_speed, C_TEXT, 0, -88);
  leanSide  = makeLabel(p, &lv_font_montserrat_24, C_MUTED, 0, -28);
  gLabel    = makeLabel(p, &lv_font_montserrat_48, C_TEXT, 0, 30);
  motionSpeed = makeLabel(p, &lv_font_montserrat_32, C_TEXT, 0, 90);
  motionRpm   = makeLabel(p, &lv_font_montserrat_28, C_TACH, 0, 132);
}

static void buildDetails(lv_obj_t *p) {
  const lv_font_t *f = &lv_font_montserrat_24;
  dTrip   = makeRow(p, "TRIP", -150, ROW, f);
  dTop    = makeRow(p, "TRIP TOP SPEED", -108, ROW, f);
  dOdo    = makeRow(p, "ODOMETER", -66, ROW, f);
  dHours  = makeRow(p, "ENGINE HOURS", -24, ROW, f);
  dWater  = makeRow(p, "WATER", 18, ROW, f);
  dBatt   = makeRow(p, "BATTERY", 60, ROW, f);
  dPaddle = makeRow(p, "PADDLE SPEED", 102, ROW, f);
  dGps    = makeRow(p, "GPS", 144, ROW, f);
}

static void buildSummary(lv_obj_t *p) {
  const lv_font_t *f = &lv_font_montserrat_28;
  makeLabel(p, f, C_TACH, 0, -172, "RIDE SUMMARY");
  sTime  = makeRow(p, "TIME", -116, ROW, f);
  sMiles = makeRow(p, "DISTANCE", -70, ROW, f);
  sTop   = makeRow(p, "TOP SPEED", -24, ROW, f);
  sRpm   = makeRow(p, "MAX RPM", 22, ROW, f);
  sLean  = makeRow(p, "MAX LEAN", 68, ROW, f);
  sHours = makeRow(p, "HOURS", 114, ROW, f);
  sOff   = makeLabel(p, &lv_font_montserrat_24, C_MUTED, 0, 206);
}

static void buildStatus(lv_obj_t *p) {
  const lv_font_t *f = &lv_font_montserrat_28;
  makeLabel(p, &lv_font_montserrat_24, C_MUTED, 0, -190, "FUEL");
  wFuel  = makeLabel(p, &lv_font_montserrat_48, C_TEXT, 0, -146);
  wHours = makeRow(p, "HOURS", -88, ROW, f);
  wBatt  = makeRow(p, "BATTERY", -46, ROW, f);
  makeLabel(p, &lv_font_montserrat_24, C_TACH, 0, 4, "LAST RIDE");
  wTime  = makeRow(p, "TIME", 46, ROW, f);
  wMiles = makeRow(p, "DISTANCE", 88, ROW, f);
  wTop   = makeRow(p, "TOP SPEED", 130, ROW, f);
  wOff   = makeLabel(p, &lv_font_montserrat_24, C_MUTED, 0, 206);
}

static void buildDownload(lv_obj_t *p) {
  makeLabel(p, &lv_font_montserrat_28, C_TACH, 0, -150, "RIDE DOWNLOAD");
  lText     = makeLabel(p, &lv_font_montserrat_24, C_MUTED, 0, -94);
  lNetwork  = makeLabel(p, &lv_font_montserrat_32, C_TEXT, 0, -48);
  lPassword = makeLabel(p, &lv_font_montserrat_32, C_TEXT, 0, 4);
  lAddress  = makeLabel(p, &lv_font_montserrat_28, C_TEXT, 0, 60);
  lHint     = makeLabel(p, &lv_font_montserrat_24, C_MUTED, 0, 124);
}

void buildUi(const Settings &s) {
  lv_obj_t *scr = lv_screen_active();
  lv_obj_set_style_bg_color(scr, C_BG, 0);
  lv_obj_remove_flag(scr, LV_OBJ_FLAG_SCROLLABLE);
  face = makePage(scr, C_FACE, true);
  for (lv_obj_t *&page : pages) page = makePage(face, C_FACE, false);
  buildGauges(pages[(int)Screen::gauges], s);
  buildMotion(pages[(int)Screen::motion]);
  buildDetails(pages[(int)Screen::details]);
  buildSummary(pages[(int)Screen::summary]);
  buildStatus(pages[(int)Screen::status]);
  buildDownload(pages[(int)Screen::download]);

  // One line for warnings and messages, on top of whichever page is showing.
  banner = makeLabel(face, &lv_font_montserrat_28, C_BG, 0, 64);
  lv_obj_set_style_bg_opa(banner, LV_OPA_COVER, 0);
  lv_obj_set_style_radius(banner, 8, 0);
  lv_obj_set_style_pad_hor(banner, 14, 0);
  lv_obj_set_style_pad_ver(banner, 5, 0);

  // Overheat 2 takes over the whole display (ALM-1).
  overheatPage = makePage(face, C_RED, true);
  makeLabel(overheatPage, &lv_font_montserrat_48, C_TEXT, 0, -120, LV_SYMBOL_WARNING);
  makeLabel(overheatPage, &lv_font_montserrat_48, C_TEXT, 0, -50, "OVERHEAT");
  makeLabel(overheatPage, &lv_font_montserrat_32, C_TEXT, 0, 10, "STOP WHEN SAFE");
  overheatSpeed = makeLabel(overheatPage, &lv_font_montserrat_48, C_TEXT, 0, 90);

  // A reminder that the numbers are made up.
  demoTag = makeLabel(face, &lv_font_montserrat_14, C_MUTED, 0, 226, "DEMO");
}

// ---- updates ---------------------------------------------------------------
static void setSpeed(lv_obj_t *label, const DashState &d, const char *unit) {
  // Without a trustworthy speed, show "--" instead of a wrong number (DSP-3).
  if (d.speedValid) setText(label, "%d%s", (int)(d.mph + 0.5f), unit);
  else setText(label, "--%s", unit);
}
static void setTime(lv_obj_t *label, uint32_t seconds) {
  unsigned s = seconds;
  setText(label, "%u:%02u:%02u", s / 3600, s / 60 % 60, s % 60);
}
static void setHours(lv_obj_t *label, const DashState &d, const char *unit) {
  // Cut off, not rounded, the way hour meters work.
  unsigned tenths = (unsigned)(d.totals.engineSeconds / 360);
  setText(label, "%u.%u%s", tenths / 10, tenths % 10, unit);
}
static void setBattery(lv_obj_t *label, const DashState &d) {
  if (d.battValid) setText(label, "%.1f V", d.battV);
  else setText(label, "--");
}
static void setOffTime(lv_obj_t *label, const DashState &d) {
  if (d.offInMs) setText(label, "OFF IN %u", (unsigned)((d.offInMs + 999) / 1000));
  else setText(label, " ");
}
static lv_color_t rpmColor(const DashState &d, const Settings &s) {
  return d.rpm >= s.tachRed ? C_RED : d.rpm >= s.tachAmber ? C_AMBER : C_TACH;
}
static int roundTo(float v, int step) { return (int)(v / step + 0.5f) * step; }
// The sender changes in steps, so finer than 5 % would be false precision (OI-14).
static int shownFuel(const DashState &d) { return roundTo(d.fuelPercent, 5); }

// Picks one of the active messages, changing every 2 seconds. Returns nullptr if none.
static const char *currentMessage(const DashState &d, uint32_t now, bool &isWarning) {
  const char *list[8];
  int n = 0;
  if (d.overheat1) list[n++] = LV_SYMBOL_WARNING " ENGINE HOT";
  if (d.exhaust) list[n++] = LV_SYMBOL_WARNING " EXHAUST HOT";
  if (d.lowOil) list[n++] = LV_SYMBOL_WARNING " LOW OIL";
  if (d.lowFuel) list[n++] = LV_SYMBOL_WARNING " LOW FUEL";
  isWarning = n > 0;
  if (n) return list[now / 2000 % n];
  return d.tripJustReset ? "TRIP RESET" : nullptr;
}

static void updateGauges(const DashState &d, const Settings &s, uint32_t now, bool blink, bool bannerShown) {
  lv_color_t color = rpmColor(d, s);
  setArc(tachArc, LV_CLAMP(0, roundTo(d.rpm, 20), TACH_MAX));
  setArcColor(tachArc, color);
  static float redShown = -1;
  if (redShown != s.tachRed) {
    lv_arc_set_bg_angles(redZone, tachAngle(s.tachRed), tachAngle(TACH_MAX));
    show(redZone, s.tachRed < TACH_MAX);
    redShown = s.tachRed;
  }
  show(rpmLabel, !bannerShown);  // the banner takes this line; the ring still shows rpm
  setText(rpmLabel, "%d RPM", roundTo(d.rpm, 10));
  setColor(rpmLabel, color);

  setSpeed(speedLabel, d, "");
  if (d.gpsLock) {
    setText(gpsLabel, LV_SYMBOL_GPS " LOCK %d", d.sats);
    setColor(gpsLabel, C_GOOD);
  } else {
    setText(gpsLabel, d.speedFromPaddle ? "PADDLE" : LV_SYMBOL_GPS " NO LOCK");
    setColor(gpsLabel, blink ? C_AMBER : C_MUTED);
  }

  if (d.fuelValid) {
    setText(fuelLabel, "FUEL\n%d%%", shownFuel(d));
    setArc(fuelArc, shownFuel(d));
  } else {
    setText(fuelLabel, "FUEL\n--");
    setArc(fuelArc, 0);
  }
  setArcColor(fuelArc, d.lowFuel ? C_RED : C_GOOD);

  if (d.tempValid) {
    int temp = (int)lroundf(d.tempF);
    setText(tempLabel, "TEMP\n%d" DEGREE "F", temp);
    setArc(tempArc, LV_CLAMP(100, temp, 220));
  } else {
    setText(tempLabel, "TEMP\n--");
    setArc(tempArc, 100);
  }
  setArcColor(tempArc, d.overheat1 ? C_RED : d.tempF >= s.tempAmber ? C_AMBER : C_TACH);

  const char *oil = !d.oilValid ? "--" : d.oil == OilLevel::full ? "FULL" : d.oil == OilLevel::mid ? "MID" : "LOW";
  if (d.battValid) setText(statusLabel, "OIL %s  %.1f V", oil, d.battV);
  else setText(statusLabel, "OIL %s  -- V", oil);
  setHours(hoursLabel, d, " HRS");

  // The bottom line takes turns, and reports any part that has stopped answering.
  const char *fault = !d.switchesOk ? "NO ALARM INPUT" : !d.adcOk ? "NO FUEL/OIL" : !d.gpsOk ? "NO GPS UNIT" : nullptr;
  int turn = now / 3000 % (fault ? 3 : 2);
  setColor(cycleLabel, turn == 2 ? C_AMBER : C_MUTED);
  if (turn == 2) setText(cycleLabel, "%s", fault);
  else if (turn) setText(cycleLabel, "TRIP %.1f MI", d.totals.tripMiles);
  else setText(cycleLabel, "TOP %d MPH", (int)(d.totals.tripTopMph + 0.5f));
}

static void updateMotion(const DashState &d, const Settings &s) {
  int lean = d.imuValid ? (int)lroundf(d.leanDeg) : 0;
  setArc(leanArc, LV_CLAMP(-60, lean, 60));
  if (d.imuValid) {
    setText(leanLabel, "%d", abs(lean));
    setText(leanSide, "%s", lean > 1 ? "RIGHT" : lean < -1 ? "LEFT" : "LEVEL");
    setText(gLabel, "%.1f G", d.g);
  } else {
    setText(leanLabel, "--");
    setText(leanSide, "NO SENSOR");
    setText(gLabel, "-- G");
  }
  setSpeed(motionSpeed, d, " MPH");
  setText(motionRpm, "%d RPM", roundTo(d.rpm, 10));
  setColor(motionRpm, rpmColor(d, s));
}

static void updateDetails(const DashState &d) {
  setText(dTrip, "%.1f MI", d.totals.tripMiles);
  setText(dTop, "%d MPH", (int)(d.totals.tripTopMph + 0.5f));
  setText(dOdo, "%.1f MI", d.totals.odometerMiles);
  setHours(dHours, d, "");
  if (d.tempValid) setText(dWater, "%d" DEGREE "F", (int)lroundf(d.tempF));
  else setText(dWater, "--");
  setBattery(dBatt, d);
  setText(dPaddle, "%d MPH", (int)(d.paddleMph + 0.5f));
  if (!d.gpsOk) setText(dGps, "NOT FOUND");
  else if (d.gpsLock) setText(dGps, "%d SATS", d.sats);
  else setText(dGps, "NO LOCK");
}

static void updateSummary(const DashState &d) {
  const Ride &r = d.totals.ride;
  setTime(sTime, r.seconds);
  setText(sMiles, "%.1f MI", r.miles);
  setText(sTop, "%d MPH", (int)(r.topMph + 0.5f));
  setText(sRpm, "%d", roundTo(r.maxRpm, 10));
  setText(sLean, "%d" DEGREE, (int)(r.maxLean + 0.5f));
  setHours(sHours, d, "");
  setOffTime(sOff, d);
}

static void updateStatus(const DashState &d) {
  if (d.fuelValid) setText(wFuel, "%d%%", shownFuel(d));
  else setText(wFuel, "--");
  setColor(wFuel, d.lowFuel ? C_RED : C_TEXT);
  setHours(wHours, d, "");
  setBattery(wBatt, d);
  const Ride &r = d.totals.ride;
  setTime(wTime, r.seconds);
  setText(wMiles, "%.1f MI", r.miles);
  setText(wTop, "%d MPH", (int)(r.topMph + 0.5f));
  setOffTime(wOff, d);
}

static void updateDownload(const DashState &d, const DownloadInfo &info) {
  if (d.wifiOn && info.password[0]) {
    setText(lText, "Join this Wi-Fi network");
    setText(lNetwork, "%s", info.network);
    setText(lPassword, "%s", info.password);
    setText(lAddress, "%s", info.address);
    setText(lHint, "Hold the trip button\nto turn off");
  } else {
    setText(lText, "Get rides on your phone");
    setText(lNetwork, " ");
    setText(lPassword, "%s", d.wifiOn ? "Starting..." : "Wi-Fi is off");
    setText(lAddress, " ");
    setText(lHint, "Hold the trip button\nto turn on");
  }
}

void updateUi(const DashState &d, const Settings &s, const DownloadInfo &info, uint32_t now) {
  bool blink = now / 400 % 2;  // shared by all the alerts
  bool overheat = d.alert == Alert::overheat;
  show(demoTag, d.demo);
  show(overheatPage, overheat);
  for (int i = 0; i < 6; i++) show(pages[i], !overheat && i == (int)d.screen);
  if (overheat) {
    show(banner, false);
    setBackground(overheatPage, blink ? C_RED : C_REDDIM);
    setSpeed(overheatSpeed, d, " MPH");
    return;
  }

  bool warning;
  const char *message = currentMessage(d, now, warning);
  show(banner, message != nullptr);
  if (message) {
    setText(banner, "%s", message);
    setBackground(banner, !warning ? C_TACH : blink ? C_AMBER : C_TEXT);
    static int bannerY = 0;
    int y = d.screen == Screen::gauges ? 64 : 172;
    if (y != bannerY) { lv_obj_align(banner, LV_ALIGN_CENTER, 0, y); bannerY = y; }
  }

  switch (d.screen) {
    case Screen::gauges: updateGauges(d, s, now, blink, message != nullptr); break;
    case Screen::motion: updateMotion(d, s); break;
    case Screen::details: updateDetails(d); break;
    case Screen::summary: updateSummary(d); break;
    case Screen::status: updateStatus(d); break;
    case Screen::download: updateDownload(d, info); break;
  }
}
