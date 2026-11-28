#pragma once
#include <stdint.h>
#include <initializer_list>
#include <string.h>

namespace Chimes {
enum class Kind : uint8_t { none, start, half, ten, finish };
inline const char *name(Kind kind) {
  static const char *const names[] = {"none", "start", "half", "ten", "finish"};
  return names[static_cast<unsigned>(kind)];
}
inline Kind parse(const char *value) {
  for (Kind k : {Kind::start, Kind::half, Kind::ten, Kind::finish})
    if (value && strcmp(value, name(k)) == 0) return k;
  return Kind::none;
}

struct Settings {
  uint16_t from = 22 * 60, until = 8 * 60;
  uint8_t volume = 35, muted = 0;
  bool valid() const { return from < 1440 && until < 1440 && volume <= 100 && muted <= 1; }
  bool allows(int minute) const {
    if (muted || !volume) return false;
    if (from == until) return true;
    if (minute < 0) return false;
    const bool quiet = from < until ? minute >= from && minute < until : minute >= from || minute < until;
    return !quiet;
  }
};

// The first sequence following a boot, a feed gap or a new MQTT session
// is a silent watermark. Consume muted and expired events as well.
struct Receiver {
  char session[37] = {};
  uint32_t sequence = 0, seenMs = 0;
  bool accept(const char *id, uint32_t seq, int64_t expires, int64_t now, uint32_t ms) {
    if (!id || strlen(id) != 36) return false;
    const bool baseline = strcmp(id, session) != 0 || ms - seenMs > 15000;
    seenMs = ms;
    if (baseline) {
      memcpy(session, id, sizeof(session));
      sequence = seq;
      return false;
    }
    if (seq <= sequence) return false;
    sequence = seq;
    return now > 0 && expires >= now && expires <= now + 12;
  }
};
}
