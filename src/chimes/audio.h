#pragma once
#include "policy.h"
namespace Chimes {
// Called only on the firmware loop. Only PCM writes run on the worker.
using AmpSwitch = bool (*)(bool enabled);
using CodecWrite = bool (*)(uint8_t reg, uint8_t value);
bool play(Kind kind, unsigned volume, AmpSwitch amp, CodecWrite write);
void stop();
void poll();
bool playing();
unsigned playedCount();
const char *lastResult();
}
