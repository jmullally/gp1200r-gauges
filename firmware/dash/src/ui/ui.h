// The dash's screens, drawn with LVGL. Nothing here touches the hardware, so
// test/render_screens.cpp can draw the same screens on a PC.
#pragma once
#include <stdint.h>

#include "../core/dash_core.h"

// What the download screen tells the rider.
struct DownloadInfo { const char *network = "", *password = "", *address = ""; };

// Creates everything once at startup. LVGL and its display must already be set up.
void buildUi(const Settings &settings);

// Copies the current state onto the screen. LVGL redraws only what changed.
void updateUi(const DashState &state, const Settings &settings, const DownloadInfo &download, uint32_t now);
