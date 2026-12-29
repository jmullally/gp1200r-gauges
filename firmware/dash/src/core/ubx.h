// Talks to the u-blox GPS in its own binary format (UBX).
#pragma once
#include <stddef.h>
#include <stdint.h>

struct GpsFix {
  bool lock = false;
  uint8_t sats = 0;
  float mph = 0, headingDeg = 0, speedAccMph = 0;
  int32_t lat = 0, lon = 0;   // degrees x 10,000,000
  float altitudeM = 0;
  uint32_t unixTime = 0;      // 0 until the date and time are known
};

// Takes bytes one at a time and picks out position reports (NAV-PVT).
class UbxParser {
 public:
  bool feed(uint8_t b);       // true when `fix` has just been updated
  GpsFix fix;

 private:
  void decode();
  uint8_t payload[92];
  uint8_t head[4], sumA = 0, sumB = 0, gotA = 0;
  uint16_t length = 0, pos = 0;
  int state = 0;
};

// Builds the message that sets the receiver up: position reports 5 times a second in
// UBX format only. Returns its length. The receiver forgets it when power goes.
size_t buildGpsConfig(uint8_t *out, size_t size);

uint32_t unixTime(int year, int month, int day, int hour, int minute, int second);
