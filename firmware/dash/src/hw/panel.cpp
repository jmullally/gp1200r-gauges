#include "panel.h"

#include <Arduino.h>
#include <Wire.h>
#include <esp_lcd_panel_ops.h>
#include <esp_lcd_panel_rgb.h>
#include <lvgl.h>

constexpr int SCREEN_W = 480, SCREEN_H = 480;
constexpr size_t FRAME_BYTES = SCREEN_W * SCREEN_H * 2;  // 2 bytes per pixel

// ---- display startup -------------------------------------------------------
// The display has two connections. Pixels arrive over 16 data lines plus timing
// signals. Its settings arrive once at startup over a slow serial link (SPI), and
// that link runs through the Qualia's PCA9554A, an I2C chip that adds extra pins.
constexpr uint8_t EXPANDER_ADDR = 0x3F;
constexpr uint8_t EXPANDER_OUTPUT_REG = 1, EXPANDER_CONFIG_REG = 3;
constexpr uint8_t BIT_SCK = 1 << PCA_TFT_SCK, BIT_CS = 1 << PCA_TFT_CS,
                  BIT_RESET = 1 << PCA_TFT_RESET, BIT_MOSI = 1 << PCA_TFT_MOSI,
                  BIT_BACKLIGHT = 1 << PCA_TFT_BACKLIGHT;

static uint8_t expanderPins = 0;  // the last state sent to the expander's outputs

static bool writeExpander(uint8_t reg, uint8_t value) {
  Wire.beginTransmission(EXPANDER_ADDR);
  Wire.write(reg);
  Wire.write(value);
  return Wire.endTransmission() == 0;
}

static bool setExpanderPins(uint8_t pins) {
  expanderPins = pins;
  return writeExpander(EXPANDER_OUTPUT_REG, pins);
}

// Settings for this display (TL021WVC02, ST7701S chip), from Adafruit's Qualia
// guide. Each row is: command, number of data bytes, data. If the count has 0x80
// added, one more byte follows the data: how many milliseconds to wait.
static const uint8_t PANEL_INIT[] = {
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
static bool sendPanelByte(bool isData, uint8_t value) {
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
static bool configurePanel() {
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

static esp_lcd_panel_handle_t panel = nullptr;
static SemaphoreHandle_t frameSent;  // signaled each time a whole frame has gone out

static bool IRAM_ATTR onFrameSent(esp_lcd_panel_handle_t, const esp_lcd_rgb_panel_event_data_t *, void *) {
  BaseType_t woken = pdFALSE;
  xSemaphoreGiveFromISR(frameSent, &woken);
  return woken == pdTRUE;
}

// Starts the ESP32-S3's display hardware, which then sends frames continuously
// without any help from the main program.
static esp_err_t startPanel() {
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
static uint32_t frameCount = 0;
static bool capturing = false;

// Sends a frame over USB in small pieces, because one big write would time out.
// Gives up if the computer stops reading.
static void sendFrame(const uint8_t *px) {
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
static void flushCb(lv_display_t *disp, const lv_area_t *, uint8_t *px) {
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

uint32_t panelFrames() { return frameCount; }

void panelBacklight(bool on) {
  uint8_t pins = on ? expanderPins | BIT_BACKLIGHT : expanderPins & ~BIT_BACKLIGHT;
  if (pins != expanderPins) setExpanderPins(pins);
}

const char *panelBegin() {
  if (!configurePanel()) return "Display setup failed: no answer from the I/O chip at 0x3F";
  esp_err_t err = startPanel();
  if (err != ESP_OK) {
    static char message[80];
    snprintf(message, sizeof message, "Display failed to start: %s. Is PSRAM set to OPI?", esp_err_to_name(err));
    return message;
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
  return nullptr;
}
