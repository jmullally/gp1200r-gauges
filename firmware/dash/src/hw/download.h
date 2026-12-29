// The dash's own Wi-Fi network, with a page for downloading rides as GPX files and
// for changing settings from a phone. It runs only while the engine is stopped.
#pragma once
#include <Arduino.h>

#include "../ui/ui.h"

void downloadRun(bool wanted);       // call often; starts and stops it as needed
DownloadInfo downloadInfo();
uint32_t downloadIdleMs();           // time since a phone last asked for something

// Runs a console command and returns its output. The page's command box uses it.
// It's called from pollDownloadCommand(), so in the main loop.
typedef String (*CommandRunner)(const String &line);
void pollDownloadCommand(CommandRunner run);
