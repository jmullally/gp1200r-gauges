// Draws the dash's screens on a PC with the same code that runs on the Qualia, and
// saves them as PPM pictures. See README.md in the folder above for how to run it.
#include <lvgl.h>
#include <stdio.h>

#include <string>
#include <vector>

#include "../src/core/demo.h"
#include "../src/ui/ui.h"

constexpr int SIZE = 480;
static uint32_t now = 0;
static uint16_t frame[SIZE * SIZE], buffer[SIZE * SIZE];
static std::string folder;

static void flush(lv_display_t *disp, const lv_area_t *a, uint8_t *px) {
  const uint16_t *p = (const uint16_t *)px;
  for (int y = a->y1; y <= a->y2; y++)
    for (int x = a->x1; x <= a->x2; x++) frame[y * SIZE + x] = *p++;
  lv_display_flush_ready(disp);
}

static void shot(const DashState &d, const Settings &s, const char *name, uint32_t at = 400) {
  DownloadInfo info;
  if (d.wifiOn) info = {"GP1200R-DASH", "40718265", "http://192.168.4.1"};
  updateUi(d, s, info, at);
  now += 100;
  lv_refr_now(NULL);
  std::string path = folder + "/" + name + ".ppm";
  FILE *f = fopen(path.c_str(), "wb");
  if (!f) { perror(path.c_str()); return; }
  fprintf(f, "P6\n%d %d\n255\n", SIZE, SIZE);
  for (int i = 0; i < SIZE * SIZE; i++) {
    int x = i % SIZE - SIZE / 2, y = i / SIZE - SIZE / 2;
    uint16_t v = x * x + y * y <= SIZE * SIZE / 4 ? frame[i] : 0;  // the glass is round
    uint8_t rgb[3] = {(uint8_t)(v >> 11 << 3), (uint8_t)((v >> 5 & 63) << 2), (uint8_t)((v & 31) << 3)};
    fwrite(rgb, 1, 3, f);
  }
  fclose(f);
}

int main(int argc, char **argv) {
  folder = argc > 1 ? argv[1] : ".";
  lv_init();
  lv_tick_set_cb([]() -> uint32_t { return now; });
  lv_display_t *disp = lv_display_create(SIZE, SIZE);
  lv_display_set_flush_cb(disp, flush);
  lv_display_set_buffers(disp, buffer, NULL, sizeof buffer, LV_DISPLAY_RENDER_MODE_PARTIAL);

  // Run the demo ride and photograph it at chosen moments.
  DashCore core;
  Demo demo;
  RawInputs in;
  Totals saved;
  saved.engineSeconds = 142.6 * 3600;
  saved.odometerMiles = 1284.3;
  saved.tripMiles = 18.4;
  saved.tripTopMph = 61;
  saved.ride = {2832, 11.7f, 61, 7120, 34, 1.9f};
  core.begin(saved, false, 0);
  demo.start(0);
  buildUi(core.settings);
  struct { float t; const char *name; } const moments[] = {
    {2, "status"}, {7, "no-lock"}, {27, "riding"}, {49, "red-zone"}, {59, "hot"},
    {65, "overheat"}, {71.5f, "low-oil"}, {76, "exhaust"}, {90, "summary"},
  };
  size_t next = 0;
  for (uint32_t t = 0; t < 95000; t += 20) {
    demo.step(t, in);
    core.update(in, t);
    if (core.saveDue()) core.saved(t);
    if (next < sizeof moments / sizeof moments[0] && demo.t >= moments[next].t) {
      shot(core.state, core.settings, moments[next].name);
      next++;
    }
  }

  // Screens and states the demo doesn't reach.
  DashState d = core.state;
  d.screen = Screen::details; shot(d, core.settings, "details");
  d.screen = Screen::download; shot(d, core.settings, "download-off");
  d.wifiOn = true; shot(d, core.settings, "download-on");
  d.screen = Screen::motion; d.leanDeg = 28; d.g = 1.3f; d.mph = 41; d.rpm = 5400;
  shot(d, core.settings, "motion");
  d.lowFuel = true; d.leanDeg = -17; shot(d, core.settings, "motion-low-fuel");
  // Everything unplugged, with the widest numbers likely.
  DashState bare;
  bare.screen = Screen::gauges;
  bare.switchesOk = bare.adcOk = bare.gpsOk = false;
  shot(bare, core.settings, "no-sensors", 6400);
  bare.screen = Screen::details;
  bare.totals.odometerMiles = 12345.6; bare.totals.engineSeconds = 1234.5 * 3600;
  bare.totals.tripMiles = 1234.5;
  shot(bare, core.settings, "details-wide");

  lv_mem_monitor_t mem;
  lv_mem_monitor(&mem);
  printf("LVGL memory: %u of %u bytes used at most\n", (unsigned)mem.max_used, (unsigned)mem.total_size);
  return 0;
}
