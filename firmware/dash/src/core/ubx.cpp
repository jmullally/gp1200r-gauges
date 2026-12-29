#include "ubx.h"

#include <math.h>
#include <string.h>

uint32_t unixTime(int y, int m, int d, int hour, int minute, int second) {
  // Days since 1970, counting years from March so that leap days fall at the end.
  y -= m <= 2;
  int era = y / 400, yoe = y - era * 400;
  int doy = (153 * (m + (m > 2 ? -3 : 9)) + 2) / 5 + d - 1;
  int doe = yoe * 365 + yoe / 4 - yoe / 100 + doy;
  uint32_t days = era * 146097 + doe - 719468;
  return days * 86400 + hour * 3600 + minute * 60 + second;
}

static uint32_t u32(const uint8_t *p) {
  return p[0] | (uint32_t)p[1] << 8 | (uint32_t)p[2] << 16 | (uint32_t)p[3] << 24;
}
static int32_t i32(const uint8_t *p) { return (int32_t)u32(p); }

bool UbxParser::feed(uint8_t b) {
  // Layout: B5 62, class, id, length (2 bytes), payload, checksum (2 bytes).
  if (state >= 2 && state < 7) { sumA += b; sumB += sumA; }
  switch (state) {
    case 0: state = b == 0xB5; break;
    case 1:
      state = b == 0x62 ? 2 : b == 0xB5 ? 1 : 0;
      sumA = sumB = 0;
      break;
    case 2: case 3: case 4: case 5:
      head[state - 2] = b;
      if (++state == 6) {
        length = head[2] | head[3] << 8;
        pos = 0;
        if (length > 1024) state = 0;  // not a real message
        else if (length == 0) state = 7;
      }
      break;
    case 6:
      if (pos < sizeof payload) payload[pos] = b;
      if (++pos == length) state = 7;
      break;
    case 7: gotA = b; state = 8; break;
    case 8:
      state = 0;
      if (gotA == sumA && b == sumB && head[0] == 0x01 && head[1] == 0x07 && length == sizeof payload) {
        decode();
        return true;
      }
  }
  return false;
}

void UbxParser::decode() {
  const uint8_t *p = payload;
  uint8_t valid = p[11], fixType = p[20], flags = p[21];
  fix.sats = p[23];
  fix.lon = i32(p + 24);
  fix.lat = i32(p + 28);
  fix.altitudeM = i32(p + 36) / 1000.0f;
  constexpr float MMS_TO_MPH = 0.00223694f;
  fix.mph = i32(p + 60) * MMS_TO_MPH;
  fix.headingDeg = i32(p + 64) * 1e-5f;
  fix.speedAccMph = u32(p + 68) * MMS_TO_MPH;
  // The receiver's own "good fix" flag, plus a speed it believes to within 5 mph.
  fix.lock = (fixType == 2 || fixType == 3) && (flags & 1) && fix.speedAccMph < 5;
  if (fix.mph < 1) fix.mph = 0;  // a drifting position isn't movement
  fix.unixTime = (valid & 3) == 3
      ? unixTime(p[4] | p[5] << 8, p[6], p[7], p[8], p[9], p[10]) : 0;
}

size_t buildGpsConfig(uint8_t *out, size_t size) {
  // Keys from the u-blox M9 interface description. Bits 28 to 30 give the value's size.
  struct { uint32_t key; uint16_t value; } const items[] = {
    {0x10720001, 1},    // I2C sends UBX
    {0x10720002, 0},    // I2C doesn't send NMEA text
    {0x30210001, 200},  // one measurement every 200 ms
    {0x30210002, 1},    // one report per measurement
    {0x20910006, 1},    // send NAV-PVT with each report
    // The motion model stays at its default, "portable". "Sea" would suit the water
    // but is limited to 25 m/s (56 mph), which this ski can pass.
  };
  uint8_t body[64] = {0, 1, 0, 0};  // version 0, store in RAM
  size_t n = 4;
  for (auto &item : items) {
    for (int i = 0; i < 4; i++) body[n++] = item.key >> (8 * i);
    body[n++] = item.value & 0xFF;
    if ((item.key >> 28 & 7) == 3) body[n++] = item.value >> 8;
  }
  if (size < n + 8) return 0;
  const uint8_t header[] = {0xB5, 0x62, 0x06, 0x8A, (uint8_t)n, 0};  // CFG-VALSET
  memcpy(out, header, 6);
  memcpy(out + 6, body, n);
  uint8_t a = 0, b = 0;
  for (size_t i = 2; i < n + 6; i++) { a += out[i]; b += a; }
  out[n + 6] = a;
  out[n + 7] = b;
  return n + 8;
}
