#include "i2c_modules.h"

#include <Arduino.h>
#include <Wire.h>

#include <initializer_list>

constexpr uint32_t RETRY_MS = 1000;

// ---- bus helpers -----------------------------------------------------------
static bool writeBytes(uint8_t addr, const uint8_t *data, size_t n) {
  Wire.beginTransmission(addr);
  Wire.write(data, n);
  return Wire.endTransmission() == 0;
}
static bool writeBytes(uint8_t addr, std::initializer_list<uint8_t> data) {
  return writeBytes(addr, data.begin(), data.size());
}
static bool readBytes(uint8_t addr, uint8_t *out, size_t n) {
  if (Wire.requestFrom(addr, n) != n) return false;
  return Wire.readBytes(out, n) == n;
}
static bool readRegister(uint8_t addr, uint8_t reg, uint8_t *out, size_t n) {
  Wire.beginTransmission(addr);
  Wire.write(reg);
  return Wire.endTransmission(false) == 0 && readBytes(addr, out, n);
}

// Keeps track of whether a part is answering, and when to try it again.
struct Module {
  bool ok = false;
  uint32_t tried = 0;
  bool shouldStart(uint32_t now) {
    if (ok || (tried && now - tried < RETRY_MS)) return false;
    tried = now ? now : 1;
    return true;
  }
};

// ---- MCP23008: warning lines, start signal and buttons ------------------------
constexpr uint8_t MCP = 0x20, MCP_IODIR = 0x00, MCP_IPOL = 0x01, MCP_GPPU = 0x06, MCP_GPIO = 0x09;
static Module mcp;

static void readSwitches(RawInputs &in, uint32_t now) {
  if (mcp.shouldStart(now))
    mcp.ok = writeBytes(MCP, {MCP_IODIR, 0xFF}) &&  // all inputs
             writeBytes(MCP, {MCP_IPOL, 0x00}) &&
             writeBytes(MCP, {MCP_GPPU, 0xC0});     // pull-ups on the two spare pins
  uint8_t pins;
  if (mcp.ok) mcp.ok = readRegister(MCP, MCP_GPIO, &pins, 1);
  in.switchesOk = mcp.ok;
  if (!mcp.ok) return;
  uint8_t active = ~pins;  // every input is active low
  in.oh1 = active & 1 << 0;
  in.oh2 = active & 1 << 1;
  in.exh = active & 1 << 2;
  in.start = active & 1 << 3;
  in.btn1 = active & 1 << 4;
  in.btn2 = active & 1 << 5;
}

// ---- ADS1115: fuel, oil, battery and water temperature --------------------------
constexpr uint8_t ADS = 0x48, ADS_RESULT = 0, ADS_CONFIG = 1;
static Module ads;
static int adsChannel = 0, adsDone = 0;

static bool startConversion(int channel) {
  // One reading of this input against ground, +-4.096 V range, 250 readings a second.
  uint16_t config = 0x8000 | (4 + channel) << 12 | 1 << 9 | 1 << 8 | 5 << 5 | 3;
  return writeBytes(ADS, {ADS_CONFIG, (uint8_t)(config >> 8), (uint8_t)config});
}

// Each call collects the reading started by the last call, which takes 4 ms, then
// starts the next one. All four inputs are refreshed every 80 ms or so.
static void readAdc(RawInputs &in, uint32_t now) {
  if (ads.shouldStart(now)) {
    adsChannel = adsDone = 0;
    ads.ok = startConversion(0);
  } else if (ads.ok) {
    uint8_t raw[2], config[2];
    ads.ok = readRegister(ADS, ADS_CONFIG, config, 2);
    if (ads.ok && config[0] & 0x80) {  // finished
      ads.ok = readRegister(ADS, ADS_RESULT, raw, 2);
      if (ads.ok) {
        in.adc[adsChannel] = (int16_t)(raw[0] << 8 | raw[1]) * 0.000125f;
        if (adsDone < 4) adsDone++;
        adsChannel = (adsChannel + 1) % 4;
        ads.ok = startConversion(adsChannel);
      }
    }
  }
  in.adcOk = ads.ok && adsDone == 4;
}

// ---- LSM6DSOX: lean and g-force -----------------------------------------------
constexpr uint8_t IMU = 0x6A;
static Module imu;

static void readImu(RawInputs &in, uint32_t now) {
  if (imu.shouldStart(now)) {
    uint8_t id = 0;
    imu.ok = readRegister(IMU, 0x0F, &id, 1) && id == 0x6C &&
             writeBytes(IMU, {0x12, 0x44}) &&  // CTRL3_C: keep high and low bytes in step
             writeBytes(IMU, {0x10, 0x4A}) &&  // CTRL1_XL: 104 readings/s, +-4 g, extra filter on
             writeBytes(IMU, {0x17, 0x40}) &&  // CTRL8_XL: filter at 1/20 of that, to hide engine vibration
             writeBytes(IMU, {0x11, 0x44}) &&  // CTRL2_G: 104 readings/s, 500 degrees/s
             writeBytes(IMU, {0x13, 0x02}) &&  // CTRL4_C: gyro filter on
             writeBytes(IMU, {0x15, 0x04});    // CTRL6_C: gyro filter setting
    in.imuOk = false;                          // the first reading comes with the next call
    return;
  }
  uint8_t raw[12];
  if (imu.ok) imu.ok = readRegister(IMU, 0x22, raw, sizeof raw);
  in.imuOk = imu.ok;
  if (!imu.ok) return;
  auto value = [&raw](int i) { return (float)(int16_t)(raw[2 * i] | raw[2 * i + 1] << 8); };
  constexpr float DPS = 0.0175f, G = 0.000122f;
  in.gyro = {value(0) * DPS, value(1) * DPS, value(2) * DPS};
  in.accel = {value(3) * G, value(4) * G, value(5) * G};
  // Straight after setup the registers still hold zeros.
  if (in.accel.x == 0 && in.accel.y == 0 && in.accel.z == 0) in.imuOk = false;
}

// ---- NEO-M9N GPS -----------------------------------------------------------------
constexpr uint8_t GPS = 0x42, GPS_WAITING = 0xFD;
static Module gps;
static UbxParser parser;
static uint32_t gpsConfigured = 0, gpsHeard = 0;

static void configureGps(uint32_t now) {
  uint8_t message[80];
  size_t n = buildGpsConfig(message, sizeof message);
  gps.ok = writeBytes(GPS, message, n);
  gpsConfigured = now;
}

static void readGps(RawInputs &in, uint32_t now) {
  in.gpsNew = false;
  if (gps.shouldStart(now)) configureGps(now);
  if (gps.ok) {
    uint8_t count[2], data[64];
    gps.ok = readRegister(GPS, GPS_WAITING, count, 2);
    uint16_t waiting = gps.ok ? count[0] << 8 | count[1] : 0;
    // After that read, the module moves on to its data stream by itself. A report is
    // 100 bytes, so take at most two pieces now and leave the rest for the next call.
    for (int i = 0; i < 2 && gps.ok && waiting > 0 && waiting != 0xFFFF; i++) {
      size_t n = min((size_t)waiting, sizeof data);
      gps.ok = readBytes(GPS, data, n);
      if (!gps.ok) break;
      for (size_t j = 0; j < n; j++)
        if (parser.feed(data[j])) { in.gps = parser.fix; in.gpsNew = true; gpsHeard = now; }
      waiting -= n;
    }
    // It may have missed the setup message while starting up, so send it again.
    if (gps.ok && now - gpsHeard > 3000 && now - gpsConfigured > 3000) configureGps(now);
  }
  in.gpsOk = gps.ok;
}

// ---- all of them -------------------------------------------------------------------
void modulesBegin() {
  // A stuck part must not hold the dash up for long.
  Wire.setTimeOut(10);
}

void readModules(RawInputs &in, uint32_t now) {
  readSwitches(in, now);
  readAdc(in, now);
  readImu(in, now);
  readGps(in, now);
}
