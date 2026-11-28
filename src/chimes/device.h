#pragma once
#include "audio.h"
#include <ArduinoJson.h>
#include <Preferences.h>
#include <time.h>

namespace Chimes {
class Device {
 public:
  Settings settings;
  void begin(AmpSwitch ampControl, CodecWrite codecWrite) {
    amp = ampControl;
    write = codecWrite;
    Preferences prefs;
    Settings saved;
    if (prefs.begin("bambu-audio", true) && prefs.getBytesLength("settings") == sizeof(saved) &&
        prefs.getBytes("settings", &saved, sizeof(saved)) == sizeof(saved) && saved.valid()) settings = saved;
  }
  bool save(const Settings &value) {
    if (!value.valid()) return false;
    if (value.muted == settings.muted && value.volume == settings.volume &&
        value.from == settings.from && value.until == settings.until) return true;
    Preferences prefs;
    if (!prefs.begin("bambu-audio", false) || prefs.putBytes("settings", &value, sizeof(value)) != sizeof(value))
      return false;
    settings = value;
    if (!allowed()) stop();
    return true;
  }
  bool allowed() const {
    time_t now = time(nullptr);
    struct tm local;
    const int minute = now >= 1609459200 && localtime_r(&now, &local) ? local.tm_hour * 60 + local.tm_min : -1;
    return settings.allows(minute);
  }
  bool request(Kind kind) {
    if (!allowed() || kind == Kind::none) return false;
    const bool started = play(kind, settings.volume, amp, write);
    Serial.printf("[CHIME] cue=%s result=%s\n", name(kind), lastResult());
    return started;
  }
  void receive(const String &body, bool connected) {
    if (!connected) { receiver = {}; return; }
    if (body.indexOf("\"chime\"") < 0) return;
    JsonDocument filter, doc;
    filter["chime"] = true;
    if (deserializeJson(doc, body, DeserializationOption::Filter(filter))) return;
    const JsonObjectConst event = doc["chime"];
    if (!event["sequence"].is<uint32_t>()) return;
    if (receiver.accept(event["session"] | "", event["sequence"].as<uint32_t>(),
                        event["expires"] | int64_t(0), time(nullptr), millis())) request(parse(event["kind"] | ""));
  }
  String status() const {
    JsonDocument doc;
    doc["muted"] = settings.muted != 0;
    doc["volume"] = settings.volume;
    doc["quietFrom"] = clockText(settings.from);
    doc["quietUntil"] = clockText(settings.until);
    doc["allowed"] = allowed();
    doc["playing"] = playing();
    doc["completed"] = playedCount();
    doc["last"] = lastResult();
    doc["sessionReady"] = receiver.session[0] != 0;
    String out;
    serializeJson(doc, out);
    return out;
  }
  static String clockText(uint16_t minute) {
    char buffer[6];
    snprintf(buffer, sizeof(buffer), "%02u:%02u", minute / 60, minute % 60);
    return String(buffer);
  }
  static bool readTime(const String &s, uint16_t &minute) {
    if (s.length() != 5 || s[2] != ':' || !isDigit(s[0]) || !isDigit(s[1]) ||
        !isDigit(s[3]) || !isDigit(s[4])) return false;
    int h = s.substring(0,2).toInt(), m = s.substring(3).toInt();
    if (h > 23 || m > 59) return false;
    minute = h * 60 + m;
    return true;
  }
  void appendForm(String &html) const {
    html += F("<form class='vm-card' action='/api/bambu/chimes' method='post'><h2>Printer chimes</h2>"
              "<input type='hidden' name='form' value='1'><div class='vm-grid'><div>"
              "<label class='vm-label' for='chime-mute'>Speaker</label><select class='vm-select' id='chime-mute' name='mute'>");
    html += settings.muted ? F("<option value='0'>On</option><option value='1' selected>Muted</option>") :
        F("<option value='0' selected>On</option><option value='1'>Muted</option>");
    html += F("</select></div><div><label class='vm-label' for='chime-vol'>Volume (%)</label>"
              "<input class='vm-input' id='chime-vol' type='number' min='0' max='100' name='volume' required value='");
    html += (unsigned)settings.volume;
    html += F("'></div><div><label class='vm-label' for='chime-from'>Quiet from</label>"
              "<input class='vm-input' type='time' id='chime-from' name='from' required value='");
    html += clockText(settings.from);
    html += F("'></div><div><label class='vm-label' for='chime-until'>Quiet until</label>"
              "<input class='vm-input' type='time' id='chime-until' name='until' required value='");
    html += clockText(settings.until);
    html += F("'></div></div><p class='vm-help'>Times use the display clock. Equal times turn quiet hours off.</p>"
              "<button class='vm-btn' type='submit'>Save sound settings</button> "
              "<button class='vm-btn vm-btn--secondary' name='preview' value='start' type='submit'>Save and play sample</button></form>");
  }
 private:
  AmpSwitch amp = nullptr;
  CodecWrite write = nullptr;
  Receiver receiver;
};
}
