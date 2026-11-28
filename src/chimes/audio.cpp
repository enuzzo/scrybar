#include "audio.h"
#include <Arduino.h>
#include <atomic>
#include <driver/i2s_std.h>

namespace Chimes {
extern "C" {
extern const int16_t chime_start[], chime_start_end[], chime_half[], chime_half_end[];
extern const int16_t chime_ten[], chime_ten_end[], chime_finish[], chime_finish_end[];
}
struct Clip { const int16_t *first, *end; };
static const Clip clips[] = {{nullptr, nullptr}, {chime_start, chime_start_end},
    {chime_half, chime_half_end}, {chime_ten, chime_ten_end}, {chime_finish, chime_finish_end}};
static i2s_chan_handle_t tx;
static AmpSwitch amplifier;
static std::atomic<bool> cancelled{false}, done{false}, writeOK{false};
static unsigned completed;
static const char *result = "idle";
static bool enabled;

// Waveshare S3_LCD_3_49, ES8311 slave DAC with a 4.096 MHz master clock.
// Clock dividers correspond to the 4096000 / 16000 row of the vendor driver.
static bool configureDAC(CodecWrite write, unsigned volume) {
  static const uint8_t registers[][2] = {
    {0x44,0x08}, {0x01,0x30}, {0x02,0x00}, {0x03,0x10}, {0x04,0x20},
    {0x05,0x00}, {0x06,0x03}, {0x07,0x00}, {0x08,0xff},
    {0x0b,0x00}, {0x0c,0x00}, {0x10,0x1f}, {0x11,0x7f}, {0x00,0x80},
    {0x01,0x3f}, {0x09,0x0c}, {0x0a,0x40}, {0x13,0x10}, {0x0e,0x02},
    {0x12,0x00}, {0x14,0x1a}, {0x0d,0x01}, {0x37,0x08}, {0x45,0x00}, {0x31,0x00}
  };
  write(0x44, 0x08); // First access can require a retry after power-up.
  for (const auto &r : registers) if (!write(r[0], r[1])) return false;
  // ES8311 uses 0.5 dB steps, 0xBF = 0 dB. Cap output at -3 dB.
  return write(0x32, uint8_t(117 + volume * 68 / 100));
}

static void release() {
  if (amplifier) amplifier(false);
  if (enabled) i2s_channel_disable(tx);
  if (tx) i2s_del_channel(tx);
  tx = nullptr;
  enabled = false;
}
static void stream(void *arg) {
  const auto &clip = *static_cast<const Clip *>(arg);
  const size_t frames = (uintptr_t(clip.end) - uintptr_t(clip.first)) / sizeof(int16_t);
  int16_t stereo[192];
  bool ok = true;
  // Three DMA buffers plus one of silence drain the final note before amp-off.
  for (size_t i = 0; i < frames + 384 && !cancelled.load(); i += 96) {
    for (size_t j = 0; j < 96; ++j)
      stereo[2*j] = stereo[2*j+1] = i+j < frames ? clip.first[i+j] : 0;
    size_t bytes = 0;
    if (i2s_channel_write(tx, stereo, sizeof(stereo), &bytes, 80) != ESP_OK || bytes != sizeof(stereo)) {
      ok = false;
      break;
    }
  }
  writeOK.store(ok);
  done.store(true);
  vTaskDelete(nullptr);
}
bool play(Kind kind, unsigned volume, AmpSwitch amp, CodecWrite write) {
  poll();
  if (tx || kind == Kind::none || volume == 0 || volume > 100) return false;
  amplifier = amp;
  result = "amp";
  if (!amp(false)) return false;
  i2s_chan_config_t channel = I2S_CHANNEL_DEFAULT_CONFIG(I2S_NUM_AUTO, I2S_ROLE_MASTER);
  channel.dma_desc_num = 3;
  channel.dma_frame_num = 96;
  channel.auto_clear = true;
  result = "i2s";
  if (i2s_new_channel(&channel, &tx, nullptr) != ESP_OK) return false;
  i2s_std_config_t config = {};
  config.clk_cfg = I2S_STD_CLK_DEFAULT_CONFIG(16000);
  config.slot_cfg = I2S_STD_PHILIPS_SLOT_DEFAULT_CONFIG(I2S_DATA_BIT_WIDTH_16BIT, I2S_SLOT_MODE_STEREO);
  config.gpio_cfg.mclk = GPIO_NUM_7;
  config.gpio_cfg.bclk = GPIO_NUM_15;
  config.gpio_cfg.ws = GPIO_NUM_46;
  config.gpio_cfg.dout = GPIO_NUM_45;
  config.gpio_cfg.din = I2S_GPIO_UNUSED;
  if (i2s_channel_init_std_mode(tx, &config) != ESP_OK || i2s_channel_enable(tx) != ESP_OK) {
    release();
    return false;
  }
  enabled = true;
  result = "codec";
  if (!configureDAC(write, volume) || !amp(true)) { release(); return false; }
  cancelled.store(false);
  done.store(false);
  writeOK.store(false);
  result = "worker";
  if (xTaskCreate(stream, "chime", 3072, (void *)&clips[static_cast<unsigned>(kind)], 2, nullptr) != pdPASS) {
    release();
    return false;
  }
  result = name(kind);
  return true;
}
void stop() {
  if (!tx) return;
  cancelled.store(true);
  amplifier(false);
}
void poll() {
  if (!tx || !done.load()) return;
  release();
  if (cancelled.load()) result = "muted";
  else if (!writeOK.load()) result = "write failed";
  else ++completed;
}
bool playing() { return tx != nullptr; }
unsigned playedCount() { return completed; }
const char *lastResult() { return result; }
}
