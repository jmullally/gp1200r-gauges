#include "pulses.h"

#include <driver/gpio.h>
#include <esp_timer.h>

#include "pins.h"

// The interrupt and its data stay in internal RAM. Code and data in flash can't be
// used while flash is being written, and pulses would be missed at every save.
static DRAM_ATTR PulseMeter tachMeter, paddleMeter;
static DRAM_ATTR portMUX_TYPE lock = portMUX_INITIALIZER_UNLOCKED;

static void IRAM_ATTR onPulse(void *meter) {
  int64_t now = esp_timer_get_time();
  portENTER_CRITICAL_ISR(&lock);
  static_cast<PulseMeter *>(meter)->onEdge(now);
  portEXIT_CRITICAL_ISR(&lock);
}

bool pulsesBegin() {
  gpio_config_t c = {};
  c.pin_bit_mask = 1ULL << PIN_TACH | 1ULL << PIN_PADDLE;
  c.mode = GPIO_MODE_INPUT;
  // U5 drives these pins. The pull-downs only keep them quiet with no board attached.
  c.pull_down_en = GPIO_PULLDOWN_ENABLE;
  c.intr_type = GPIO_INTR_POSEDGE;
  return gpio_install_isr_service(ESP_INTR_FLAG_IRAM) == ESP_OK && gpio_config(&c) == ESP_OK &&
         gpio_isr_handler_add((gpio_num_t)PIN_TACH, onPulse, &tachMeter) == ESP_OK &&
         gpio_isr_handler_add((gpio_num_t)PIN_PADDLE, onPulse, &paddleMeter) == ESP_OK;
}

void readPulses(const Settings &s, PulseReading &tach, PulseReading &paddle) {
  static PulseMeter t, p;  // static because they're large for the stack
  portENTER_CRITICAL(&lock);
  tachMeter.minGapUs = (int32_t)s.tachGapUs;
  tachMeter.stopUs = (int32_t)(s.stopMs * 1000);
  t = tachMeter;
  p = paddleMeter;
  portEXIT_CRITICAL(&lock);
  int64_t now = esp_timer_get_time();
  tach = t.read(now, (int)lroundf(s.ppr));
  paddle = p.read(now, 2);  // two pulses per turn of the wheel
}
