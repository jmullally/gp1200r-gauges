// The recorded track of a ride, and its conversion to a GPX file.
#pragma once
#include <stddef.h>
#include <stdint.h>

#include "ubx.h"

struct TrackPoint {     // stored in flash once a second; 16 bytes
  uint32_t time;        // seconds since 1970
  int32_t lat, lon;     // degrees x 10,000,000
  int16_t altitudeM;
  uint16_t speedCms;    // centimeters per second
};
static_assert(sizeof(TrackPoint) == 16, "the stored format must not change");

// Fills in a point. Returns false if the fix has no position or time.
bool makeTrackPoint(const GpsFix &fix, TrackPoint &p);

// Each writes one piece of a GPX file into `out` and returns its length.
// Points more than a minute apart start a new segment, so no line joins them.
size_t gpxHeader(char *out, size_t size, uint32_t startTime);
size_t gpxPoint(char *out, size_t size, const TrackPoint &p, const TrackPoint *previous);
size_t gpxFooter(char *out, size_t size);

// "2027-05-01T14:03:22Z"
void formatTime(char *out, size_t size, uint32_t time);
