// What the Qualia's pins connect to (spec 6.2).
#pragma once
#include <Arduino.h>

constexpr uint8_t PIN_TACH   = A0;    // GPIO17
constexpr uint8_t PIN_PADDLE = A1;    // GPIO16
constexpr uint8_t PIN_HOLD   = SCK;   // GPIO5: high keeps the dash powered
constexpr uint8_t PIN_BUZZER = MOSI;  // GPIO7: high sounds the buzzer
// The board's TX pin, for the bench log. The Arduino core's own TX and RX names are
// wrong for this board: they point at A1 and A0, the paddle and tach inputs.
constexpr uint8_t PIN_LOG_TX = 43, PIN_LOG_RX = 44;
