#include "gpx.h"

#include <stdio.h>
#include <stdlib.h>

void formatTime(char *out, size_t size, uint32_t time) {
  // The reverse of unixTime() in ubx.cpp.
  uint32_t days = time / 86400 + 719468, secs = time % 86400;
  uint32_t era = days / 146097, doe = days - era * 146097;
  uint32_t yoe = (doe - doe / 1460 + doe / 36524 - doe / 146096) / 365;
  uint32_t doy = doe - (365 * yoe + yoe / 4 - yoe / 100), mp = (5 * doy + 2) / 153;
  unsigned d = doy - (153 * mp + 2) / 5 + 1, m = mp < 10 ? mp + 3 : mp - 9, y = yoe + era * 400 + (m <= 2);
  snprintf(out, size, "%04u-%02u-%02uT%02u:%02u:%02uZ", y, m, d, (unsigned)(secs / 3600),
           (unsigned)(secs / 60 % 60), (unsigned)(secs % 60));
}

bool makeTrackPoint(const GpsFix &fix, TrackPoint &p) {
  if (!fix.lock || !fix.unixTime) return false;
  p.time = fix.unixTime;
  p.lat = fix.lat;
  p.lon = fix.lon;
  p.altitudeM = (int16_t)fix.altitudeM;
  p.speedCms = (uint16_t)(fix.mph * 44.704f + 0.5f);
  return true;
}

static size_t fit(int n, size_t size) { return n < 0 || (size_t)n >= size ? 0 : (size_t)n; }

size_t gpxHeader(char *out, size_t size, uint32_t startTime) {
  char when[40];
  formatTime(when, sizeof when, startTime);
  return fit(snprintf(out, size,
      "<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n"
      "<gpx version=\"1.1\" creator=\"GP1200R dash\" xmlns=\"http://www.topografix.com/GPX/1/1\" "
      "xmlns:dash=\"urn:gp1200r-dash\">\n"
      "<metadata><time>%s</time></metadata>\n<trk><name>GP1200R ride %.10s</name>\n<trkseg>\n", when, when), size);
}

// Prints degrees from whole numbers, which keeps every digit.
static void degrees(char *out, size_t size, int32_t v) {
  uint32_t a = v < 0 ? 0u - (uint32_t)v : (uint32_t)v;
  snprintf(out, size, "%s%u.%07u", v < 0 ? "-" : "", (unsigned)(a / 10000000), (unsigned)(a % 10000000));
}

size_t gpxPoint(char *out, size_t size, const TrackPoint &p, const TrackPoint *previous) {
  char when[40], lat[24], lon[24];
  formatTime(when, sizeof when, p.time);
  degrees(lat, sizeof lat, p.lat);
  degrees(lon, sizeof lon, p.lon);
  bool gap = previous && (p.time < previous->time || p.time - previous->time > 60);
  return fit(snprintf(out, size,
      "%s<trkpt lat=\"%s\" lon=\"%s\"><ele>%d</ele><time>%s</time>"
      "<extensions><dash:speed>%u.%02u</dash:speed></extensions></trkpt>\n",
      gap ? "</trkseg>\n<trkseg>\n" : "", lat, lon, p.altitudeM, when, p.speedCms / 100u, p.speedCms % 100u), size);
}

size_t gpxFooter(char *out, size_t size) { return fit(snprintf(out, size, "</trkseg>\n</trk>\n</gpx>\n"), size); }
