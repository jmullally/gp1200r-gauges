#include "hold.h"

#include <esp_rtc_time.h>
#include <esp_private/startup_internal.h>
#include <hal/gpio_ll.h>
#include <soc/gpio_periph.h>

#include "pins.h"

static uint32_t raisedMs = 0;

// The chip's own startup code calls this just after its core systems are ready. Few
// system features work this early, so it sets the pin directly.
ESP_SYSTEM_INIT_FN(raiseHold, CORE, BIT(0), 1) {
  gpio_ll_set_level(&GPIO, PIN_HOLD, 1);
  gpio_ll_func_sel(&GPIO, PIN_HOLD, PIN_FUNC_GPIO);
  gpio_ll_output_enable(&GPIO, PIN_HOLD);
  raisedMs = esp_rtc_get_time_us() / 1000;
  return ESP_OK;
}

void setHold(bool on) { gpio_ll_set_level(&GPIO, PIN_HOLD, on); }

uint32_t holdRaisedMs() { return raisedMs; }
