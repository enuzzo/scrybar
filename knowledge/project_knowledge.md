# ScryBar Project Knowledge

Stable technical context for all AI assistants.

## Repository Layout

- `scrybar.ino`: main firmware sketch in repository root.
- `config.h`: runtime feature toggles, hardware profile constants, firmware build tag/date.
- `src/`: firmware support modules and generated assets (including LVGL fonts in `src/fonts/`).
- `vendor/`: parked third-party modules not in active compile path (for reference/reuse).
- `assets/`: static resources (logos, design system, README previews, source TTFs).
- `assets/scrybar_design_system/`: standalone HTML/CSS design system with runtime theme selector.
- `tools/`: operational scripts (notably screenshot capture via serial framebuffer dump).
- `archive/ansi/`: archived ANSI art viewer (removed in r183 — low replay value; see `archive/ansi/README.md` for restoration).
- `knowledge/`: shared, sanitized cross-assistant knowledge (public, versioned).
- `memory/`: local assistant memory (project-local, not canonical public documentation).

## Core Stack

- Firmware: Arduino sketch (`scrybar.ino`)
- MCU: ESP32-S3
- Display/touch target: Waveshare ESP32-S3-Touch-LCD-3.49
- UI: LVGL 8.x
- Local config UI: embedded HTTP server (`/`, `/config`, `/api/config`, `/api/reload`)
- Companion: macOS SwiftUI app under `companion/mac/ScryBarCompanion/`

## Canonical Board Profile

Use these compile/upload parameters as baseline:

- board: `esp32:esp32:esp32s3`
- CPU: `240MHz`
- Flash: `16MB`
- PSRAM: `OPI`
- Flash mode: `QIO`
- Partition: `custom` via checked-in `partitions.csv` (`app0=0xA00000`, `fatfs=0x5F0000`)
- Upload speed: `921600`
- USB mode: `hwcdc`, CDC on boot enabled

## Build Commands (Template)

Compile:

```bash
arduino-cli compile --clean \
  --build-path /tmp/arduino-build-scrybar \
  --fqbn esp32:esp32:esp32s3:UploadSpeed=921600,USBMode=hwcdc,CDCOnBoot=cdc,CPUFreq=240,FlashMode=qio,FlashSize=16M,PartitionScheme=custom,PSRAM=opi \
  .
```

Upload:

```bash
arduino-cli upload -p <PORT> \
  --fqbn esp32:esp32:esp32s3:UploadSpeed=921600,USBMode=hwcdc,CDCOnBoot=cdc,CPUFreq=240,FlashMode=qio,FlashSize=16M,PartitionScheme=custom,PSRAM=opi \
  --input-dir /tmp/arduino-build-scrybar \
  .
```

## Configuration Boundaries

- Runtime secrets must stay in local non-versioned `secrets.h`.
- `secrets.h.example` is versioned and must contain placeholders only.
- `config.h` and `knowledge/` docs must remain secret-free.

## Firmware Versioning

Two constants in `config.h` must be updated for every firmware release:

```cpp
#define FW_BUILD_TAG     "DB-M0-rNNN"
#define FW_RELEASE_DATE  "YYYY-MM-DD"
```

Both are surfaced on:

- Web control surface hero card (`version` + `last release`)
- Device INFO panel (`ScryBar Stats`, `fw:` line)

Use them to confirm a flash landed (`[FW] Build=...` at boot).

## Runtime Config Model (NVS-backed)

`RuntimeNetConfig` is the runtime/persisted state nucleus. Key user-facing fields:

- Theme id: `uiTheme` (`ui_theme` in web/API payloads)
- System language: `g_wordClockLang` (`wc_lang` in web/API payloads)
- Wikipedia language: `g_wikiLang` (`wiki_lang` in web/API payloads, independent from system language)
- Preferred Wi-Fi SSID: `g_wifiPreferredSsid` (`wifi_pref_ssid` in web/API payloads)
- Wi-Fi direct mode: `g_wifiSetupMode` (`wifi_setup_mode` in web/API payloads, values `off|auto|on`)
- Weather city/lat/lon
- RSS feed slots (multi-feed)
- Dedicated Wiki deck (fixed 3-source rotation, separate from RSS runtime slots)
- Branding logo URL

Apply paths:

- Web form POST `/config`
- API POST `/api/config`
- Serial command `THEME <id>` (theme only)

## Now Playing Companion

Current production direction:

- Firmware advertises `_scrybar._tcp` and accepts `GET/POST /api/now-playing` and `POST /api/mac-stats`.
- Firmware `Now Playing` UI is tuned on real hardware and already consumes live payloads from the companion.
- Companion default provider is the macOS system now-playing feed via JXA/osascript (see below).
- `MusicNowPlayingProvider` (Music.app AppleScript) remains for the Music source mode. The TIDAL local-cache reader was removed in Companion 0.3.19 (2026-12-02): TIDAL desktop now writes `streaming_session_start` with an empty product ID and `playback_session` only when a track ends, so the cache cannot name the current track.
- A browser or video player that holds the macOS now-playing slot while paused hides the music app behind it, because macOS exposes one player at a time. There is no reliable per-app reader for TIDAL; the user hands the slot back by pausing and resuming the music app.
- Firmware sync badge is freshness-based: keep content visible, but flip sync state when payload refresh stops.

### Mandatory Now Playing privacy policy (2026-10-19)

- Binding owner decision for every future Companion and firmware change: studio
  displays may expose Now Playing only from Apple Music (`com.apple.Music`),
  Spotify (`com.spotify.client`) and TIDAL (`com.tidal.desktop`). Colleagues and
  clients must never see what somebody watches.
- VLC, IINA, QuickTime, TV, Safari/Chrome/Firefox/Arc and other browsers, YouTube,
  YouTube Music and unknown/missing sources must never reach a display, a log or
  a cover-art search in this setup. YouTube Music belongs to `browser`, not `music`.
- `SourcePolicy.swift` defines `music`, `browser`, `videoPlayer`, `other`.
  `sourcePolicy.musicOnly` defaults to true in every build when unset;
  `sourcePolicy.allowBrowsers` and `sourcePolicy.allowVideoPlayers` default to false.
  PRIVACY settings disable both extras while music-only is on. Saved choices
  persist; switching music-only off also admits `other`, even with extras off.
  Opt-out settings are incompatible with the mandatory studio configuration.
- `SystemNowPlayingProvider` gates by bundle ID before artwork resolution/cache,
  iTunes Search or metadata logging. `AppModel.refreshPayload` gates every
  provider again. Blocked sessions produce an empty placeholder and the status
  `Hidden for privacy`; `SourcePolicyLog` retains only the category, never the title.
  New providers need the same early gate before lookups, not just the final check.
- Recommendation only, not implemented: add an independent music-source allowlist
  at ScryBar firmware ingestion, before metadata logging/artwork handling. Clear
  the old title/cover for blocked or unknown sources and continue accepting empty
  clearing placeholders. Current firmware still trusts the Companion's filter.
  See the [decision](decisions.md#2026-10-19--mandatory-music-only-studio-privacy-and-optional-tv-push)
  and [protocol recommendation](../docs/companion-multidevice-v1.md#recommended-firmware-defence-not-implemented).

### Studio TV destination and cover URL

- Optional third destination: `YakamozPush.swift`, controlled by STUDIO TV settings.
  `yakamoz.enabled` defaults to false; `yakamoz.url` stores the configurable HTTPS
  endpoint, documented only as `https://<HOST>/api/musica_push`.
- Push key `<API_KEY>` stays in Keychain service
  `com.netmilk.ScryBarCompanion.yakamoz`, account `push-key`, and is sent as
  `X-Yakamoz-Key`. No private endpoints or keys belong in versioned files.
- With Auto-send enabled, TV push consumes the already filtered current payload;
  it sends on change and every 10 seconds while a nonempty permitted track exists.
  When no permitted session exists, send `{"bundleId":"none"}` to clear the previous track.
  The TV server has an independent music-only allowlist and a documented 30-second
  silence expiry; receiver state is separate from local Companion verification.
- `NowPlayingPayload.webArtworkURL` (unreleased `092b279d`) retains the public URL
  of the actual resolved cover, including the verified iTunes fallback.
  TV push prefers it. `NowPlayingWirePayload` is unchanged: this internal field
  is not transmitted to ScryBar/Meguru.

### Companion package boundary (2026-10-19)

- `e68add4` implements privacy/TV push as `0.3.9 (44)`; `da6bf78` adds
  `companion/mac/ScryBarCompanion-0.3.9.dmg`. The owner reports it installed in
  `/Applications`. The implementation session reports 44/44 Swift tests passed,
  including six source-policy tests; the documentation pass does not rerun them.
- `092b279d` is after the DMG and remains unreleased. Next package: `0.3.10`.
  Source version metadata still says `0.3.9 (44)` until that release bump; it is
  not proof that a rebuilt executable matches the 0.3.9 DMG.
- Published baseline remains Companion `0.3.5 (40)` with ScryBar `v0.9.4 / r307`;
  that older Companion predates the privacy rule. Local packaging/owner-reported
  installation does not establish publication or fresh physical acceptance.

### Earlier multi-display source checkpoint (2026-10-19, before 0.3.9)

- Source version: `0.3.8 (43)`; published baseline remains `0.3.5 (40)` with ScryBar
  `v0.9.4 / r307`. The retained `companion/mac/ScryBarCompanion-0.3.7.dmg` packages
  the earlier `0.3.7 (42)` Apple Silicon candidate. No 0.3.8 package, tag or public
  release accompanies this source checkpoint.
- `DisplayTargetStore` persists selection in `displayTargets.v1`, migrates the
  old manual target, merges Bonjour identity with address updates, and keeps
  disabled devices disabled. Discovery browses `_scrybar._tcp` and `_meguru._tcp`;
  Meguru TXT requires `product=meguru`, `protocol=1`.
- `DisplayDelivery` owns independent destination/feed tasks. `GET /api/companion`
  negotiates protocol v1; only ScryBar/manual HTTP 404/405 permits legacy fallback.
  Metadata requests time out after 2 seconds, snapshots older than 15 seconds
  are dropped, and connected status ages out after 8 seconds without success.
- Meguru artwork uses a separate RGB565 binary POST and resolution-aware cache:
  legacy 150 px / 45000 bytes, or negotiated 512 px / 524288 bytes. Metadata stays
  within 16 KiB and never embeds HD pixels. ScryBar keeps its 150 px JSON format.
  Known TIDAL cover URLs prefer a 640 px source; opaque system identifiers use
  local TIDAL metadata only when title and artist match. Mock payloads identify
  themselves with `isDemo:true`.
- One Bambu connection and camera stream serve all viewers. Independent 5-second
  leases and frame revisions isolate displays. Persisted command revisions prevent
  restart replay; Meguru light commands require valid timestamps and a maximum
  5-second TTL. ON retries expire, OFF cleanup remains durable, and actual
  `lights_report` telemetry confirms state. Printer credentials stay in Keychain;
  reads run off the main thread. There are no print or playback control commands.
- The launch scene uses an uninserted `MenuBarExtra`; AppDelegate retains the real
  status item/popover. Icon Composer files under `companion/assets/icon-proposals/`
  remain proposals; the bundled `AppIcon.icns` is unchanged.
- Full protocol and dated local evidence: `docs/companion-multidevice-v1.md`.
  Historical installation/device reports are not fresh physical acceptance.
  The 2026-10-19 validation outcome is recorded in `CHANGELOG.md`.
- Six obsolete tracked DMGs (0.2.4 and 0.3.1 through 0.3.5) are removed from the
  current tree, with their history retained. Untracked `output/` is deliberately
  outside the checkpoint; do not stage or delete its unknown contents.

### macOS 15.4+ MediaRemote Entitlement Restriction

**Critical:** macOS 15.4 blocks unsigned apps from using `MediaRemote.framework` C function APIs (`MRMediaRemoteGetNowPlayingInfo`, etc.). Calls return `Operation not permitted` (error code 3). The notification registration API (`MRMediaRemoteRegisterForNowPlayingNotifications`) is silently accepted but notifications never fire.

**Solution:** Use JXA (JavaScript for Automation) via `/usr/bin/osascript`, which is an entitled system binary. The JXA script accesses `MRNowPlayingRequest` (Objective-C class) through the JXA bridge:

```javascript
var Req = $.NSClassFromString("MRNowPlayingRequest");
var dict = Req.localNowPlayingItem.nowPlayingInfo;  // all metadata
var isPlaying = Req.localIsPlaying;                  // playback state
var client = Req.localNowPlayingPlayerPath.client;   // bundle ID
```

Key classes: `MRNowPlayingRequest` (static), `MRContentItem` (returned by `.localNowPlayingItem`).

### Artwork Resolution by Source

`kMRMediaRemoteNowPlayingInfoArtworkIdentifier` format varies by player app:

| Source | Format | Action |
|--------|--------|--------|
| Apple Music | Direct HTTPS URL | Use as-is |
| Spotify | URL/identifier exposed by the permitted session | Resolve URL when available; otherwise iTunes fallback |
| TIDAL | Often an opaque hex hash | Native player artwork first; otherwise verified iTunes fallback |
| Browser, video player or other/unknown | Blocked by studio policy | No artwork resolution, cache or search |

URL-template expansion remains a resolver capability, not permission to expose
Podcasts or any other source outside the three music-app bundle IDs.

iTunes Search API fallback: `https://itunes.apple.com/search?term=ARTIST+TITLE&media=music&limit=1` → `artworkUrl100` → replace `100x100` with `600x600`.

`kMRMediaRemoteNowPlayingInfoArtworkData` exists in the dictionary but is NOT extractable via JXA (binary blob type not bridged properly — `base64EncodedStringWithOptions` fails).

### Companion Build Commands

```bash
cd companion/mac/ScryBarCompanion
xcodegen generate
swift build
# or open ScryBarCompanion.xcodeproj in Xcode → Cmd+R
```

Bump `CURRENT_PROJECT_VERSION` in `project.yml` for every release.

### Companion DMG Export (CLI)

Build a universal Release app and drag-to-install DMG without Xcode GUI, from
the repository root:

```bash
./script/build_companion_dmg.sh
```

Output lands in root `dist/ScryBarCompanion-<VERSION>.dmg`; the script does not
export a loose app bundle into the repository. Version comes from `project.yml`.
Derived data defaults to a temporary `.noindex` directory outside Dropbox;
`SCRYBAR_DERIVED_DATA` overrides it. The debug helper `script/build_and_run.sh`
uses a separate temporary `.noindex` directory by default.

Keep only the current distributable DMG in `dist/` and the current installed app
at `/Applications/ScryBarCompanion.app`. Old bundles and DMGs are preserved as
ZIP files under `archive/companion/2026-10-23-cleanup/`; archive superseded
packages before moving them out of the available builds.

Signing notes:

- Ad-hoc signing (`-`) is sufficient for local/GitHub distribution.
- First launch on another Mac triggers Gatekeeper: right-click → Open, or System Settings → Privacy & Security → "Open Anyway".
- To eliminate Gatekeeper warnings: sign with a Developer ID Application certificate ($99/yr Apple Developer Program) + notarize via `xcrun notarytool submit`.

Wi-Fi preference behavior:

- `wifi_pref_ssid=""` means automatic rotation across known credentials.
- `wifi_pref_ssid="<known ssid>"` pins reconnect priority to that SSID.
- Value is validated against provisioned credentials only (no runtime password entry).
- NVS key: `wifi_pref`.
- On change, firmware schedules immediate reconnect and disconnects current STA only if needed.

Wi-Fi direct/provisioning behavior:

- Firmware keeps cycling all known SSIDs (from `secrets.h` + runtime NVS list).
- When mode is `auto`, setup AP is started after prolonged disconnect (`WIFI_SETUP_AP_AUTOSTART_MS`) or immediately if no known SSID exists.
- Setup AP mode is `2.4 GHz` only by hardware/network stack constraints.
- New credentials can be provisioned from web UI scan (`GET /api/wifi/scan`) and saved to runtime known list in NVS.
- Runtime credentials persist across reboot/reflash, and are cleared only when NVS is erased.
- Setup URL in AP mode: `http://<DEVICE_IP>:<PORT>`; use the device-provided address exposed via QR endpoint `GET /api/wifi/setup-qr.svg`.
- Captive portal probes are redirected, but popup behavior is OS-dependent; docs and operators should treat QR/direct URL as authoritative.
- The Wi-Fi scan API waits up to 6.5 seconds for the radio and reports a timeout or driver failure separately. The HTTP worker waits while the display continues to service input.

## UI Theming System (Unified)

The theming architecture is token-driven and unified across firmware UI and web UI.

Core structure in firmware:

- `UiThemeDefinition` = `{ id, label, web tokens, lvgl tokens }`
- `kUiThemes[]` contains all runtime themes
- `activeUiTheme()` + `setActiveUiThemeById()` drive runtime switching

Current theme ids:

- `scrybar-default`
- `cyberpunk-2077`
- `toxic-candy`
- `tokyo-transit`
- `minimal-brutalist-mono`
- `mint-protocol` *(LIGHT — sage green, Vibemilk DS v3, added r217)*
- `cathode-ray` *(DARK — phosphor green #33FF33 + amber #FFAA00 on near-black, CRT aesthetic, added r217)*

Theme switch inputs:

- Web UI `<select name="ui_theme">`
- API `ui_theme=<id>`
- Serial `THEME <id>` (plus `THEME` for list/status)

Where tokens are applied:

- Device LVGL palette/styling (`UiThemeLvglTokens`)
- Embedded web control surface CSS vars (`appendWebThemeCssVars`)
- Standalone design system (`assets/scrybar_design_system/`, HTML `data-theme` selector)

Important behavior rules:

- Weather artwork uses Meteocons Fill (MIT) from `assets/meteocons/`: 19 WMO-aware day/night and intensity variants, each pre-rendered to ten tightly cropped 84 x 84 RGB565+A frames. The main current-condition icon animates at 5 fps only while Home is visible. The compact forecast uses a separate native 30 x 30 Meteocons Monochrome render, recolored black or white from the resolved card luminance.
- Weather cards use a dark, theme-tinted stage rather than an unresolved light fallback. `lvglResolvedWeatherBg()` blends the active panel/header hues and pulls the result into a narrow dark-luma band; `lvglResolvedWeatherForecastBg()` gives the three-hour rail a restrained lift. This preserves white cloud, fog and snow detail while automatic contrast helpers resolve the primary, secondary and forecast text for every theme.
- Bambu header stage/status metadata uses fixed near-black badges over the inherited theme header. Stage text is white; live status is Bambu green; paused/error/offline states remain amber/red/light gray. Do not place these semantic colors directly on bright theme headers.
- Bambu progress owns the complete left body rail below the 30 px header: use a 126 px ring centred at `(83, 101)`, leaving 8 px above and below, with 12 px track/indicator widths, `#343434` remaining track, and rounded indicator ends. Telemetry tile captions use Dosis SemiBold 18 px; values remain Dosis Regular 18 px. The rotating footer also uses Dosis Regular 18 px with green field labels and white values/separators via LVGL recolor markup.
- Light/dark detection: `lvglColorLuma(screenBg) >= 128` — automatic from palette, no per-theme flag needed.
- Sharp corners: enabled for `minimal-brutalist-mono` and `cathode-ray` via `lvglThemeIsCathodeRay()` helper + luma check; all other themes use rounded corners.
- **GOTCHA (Mint Protocol)**: `screenBg=#DBE8DB` (luma 220) and `panelBg=#FFFFFF` (luma 255) are close but distinguishable. `weatherCardBg=#EEF7EF` (tinted) instead of pure white — without the tint, the weather card was invisible against the near-white bg.
- **GOTCHA (Cathode Ray)**: phosphor green `#33FF33` is extremely saturated — web CSS `--text-muted` must stay at `#2D5A2D` (dark) not a light green, or it washes out on near-black bg.
- **Adding a new theme**: add `UiThemeDefinition` entry to `kUiThemes[]` in `scrybar.ino`, CSS vars block in `web/src/styles/tokens.css`, pill in `web/src/components/ThemeSelector.astro`. No other files need touching.

## Font System (Web + LVGL)

### Display typeface (LVGL)

**Dosis** (Google Fonts, SIL OFL 1.1) — unified across ALL physical-display themes since r286.
- Condensed display face, optimized for narrow 640×172 display
- 12 sizes generated: 12, 14, 16, 18, 20, 22, 23, 24, 25, 30, 32, 38 px
- Basic Latin + Latin-1 + Latin Extended-A, with size-matched Montserrat fallback
- Official source TTFs: `assets/fonts/Dosis-Regular.ttf` and `assets/fonts/Dosis-SemiBold.ttf`
- Bundled font license: `assets/fonts/Dosis-OFL-1.1.txt`
- Generated files: `src/fonts/scry_font_dosis_*.c`
- Primary page-header titles use `lvglFontHeaderTitle()` = Dosis SemiBold 20 px; secondary header status/time/meta remain at their smaller existing sizes. Thirty-pixel headers need no geometry change, while the compact Mac Stats header is 28 px so the 26 px font line-height cannot clip.
- Now Playing is the compact exception: its 24 px header uses Dosis SemiBold 18 px, its track title uses SemiBold 25 px, and its 150 px live artwork is zoomed to the resulting 148 px body rather than cropped. Artist Y follows the measured one- or two-line title height plus an 8 px gap; never reserve a fixed two-line title box for a one-line title.
- No per-theme font dispatch — all `lvglFont*()` functions are simple one-liners

### Web UI typography (per-theme, unchanged)

- `scrybar-default`: Montserrat web stack
- `cyberpunk-2077`: Space Mono terminal style
- `toxic-candy`: Delius Unicase (web), Chakra fallback
- `tokyo-transit`: Chakra Petch (web), Space Mono fallback
- `minimal-brutalist-mono`: IBM Plex Mono stack

Web Wi-Fi provisioning input policy:

- Password field (`#wifi_new_password`) is forced monospaced independent of active theme.
- Password field has show/hide eye toggle (`#wifi_pwd_toggle`) to avoid ambiguity under all-uppercase/stylized themes.

### Generated LVGL fonts

Sources:

- `assets/fonts/SpaceMono-Regular.ttf`
- `assets/fonts/DeliusUnicase-Regular.ttf`

Generated outputs:

- `src/fonts/scry_font_space_mono_{12,16,18,20,24,28,32}.c`
- `src/fonts/scry_font_delius_unicase_{12,16,18,20,24,28,32}.c`

Generation constraints:

- Use static TTFs (non-variable fonts)
- `lv_font_conv` with `--no-compress`
- Glyph range: `0x20-0x7E`
- Montserrat fallback enabled per size

## Build-Scope Hygiene

Arduino sketch behavior:

- Sources under `src/` are part of the active compile scope.
- Parked modules should stay under `vendor/` to avoid implicit compile.

Audio stack policy:

- Legacy audio/codec tree was moved from `src/audio` to `vendor/audio`.
- It is retained for future work but intentionally excluded from default firmware builds.
- Reactivation should be explicit and partial (import only required modules), not full-tree restore.

Reference:

- `src/README.md`
- `vendor/audio/README.md`

### Clock sentence auto-fit

Clock line `g_lvglClockL1` uses runtime auto-fit:

- Collect Dosis font cascade (38→32→30→24→22→20→18 px)
- Apply candidate, measure label height against available clock body space
- Select largest fitting font and re-center

This keeps clock text visually full across resolutions/themes without clipping.

## Language System (Word Clock + Full Display UI)

`g_wordClockLang` is the single language pivot for display content.

Supported 13 language codes:

- Standard: `it`, `en`, `fr`, `de`, `es`, `pt`, `la`, `eo`, `tlh`
- Creative/fun: `l33t`, `sha`, `val`, `bellazio`

Bellazio sentence style rule:

- `bellazio` keeps slang always-on with rotating lead/closer expressions (for variety), while preserving correct Italian grammar (`all'` / `alle`) and writing minute values in words (not digits).

Character safety rule:

- Displayed text is normalized to printable ASCII before rendering (clock/date/RSS/weather metadata), with UTF-8 folding + HTML entity decode + whitespace normalization.
- Goal: avoid unsupported glyph boxes on LVGL fonts constrained to `0x20-0x7E`.

Screensaver thought localization rule:

- Cow thought balloon quotes are language-aware and follow `wc_lang`.
- Supported with dedicated quote packs for all configured language codes; unknown codes fallback to Italian.

Localization architecture:

- `src/ui_strings.h`: `UiStrings` struct + one instance per language
- `activeUiStrings()` dispatcher at runtime
- Weather text dispatchers (`weatherCodeUiLabel*`, `weatherCodeShort*`)
- Date formatting dispatchers per language

Persistence + runtime apply:

- Web form/API payload key: `wc_lang`
- Saved in NVS key `wc_lang`
- UI re-renders with selected language

Web config selector groups languages in two `<optgroup>` blocks:

- `Creative & Constructed`
- `Modern Languages`

## Design System (`assets/scrybar_design_system`)

Purpose:

- Canonical token/documentation playground for ScryBar UI
- Theme selector in top bar writes `<html data-theme="...">`
- Mirrors real product theme ids/nomenclature

Notable features:

- Runtime theme selector with contrast-safe dropdown states
- Cyberpunk geometric chamfers and clipped corners via `clip-path` + pseudo-layer borders
- Theme-reactive FX grid animation section
- Responsive layout behavior across theme presets

Main files:

- `index.html`
- `scrybar.css`
- `SCRYBAR_DESIGN_SYSTEM.md`

Theme ideation backlog:

- `knowledge/theme_proposals_catalog.md` tracks candidate themes, palettes, font pairings, and external style references before implementation.

## README Preview Assets

Theme preview screenshots used in `README.md` are tracked in:

- `assets/readme_previews/home_weather_scrybar-default.png`
- `assets/readme_previews/home_weather_cyberpunk-2077.png`
- `assets/readme_previews/home_weather_toxic-candy.png`
- `assets/readme_previews/home_weather_tokyo-transit.png`
- `assets/readme_previews/home_weather_minimal-brutalist-mono.png`

This location is intentionally outside ignored `screenshots/` paths.

## LVGL UI Init Architecture (M1, r200)

`initLvglUi()` is a ~94-line orchestrator that delegates to focused sub-functions:

- `lvglCreatePageRoot()` — reusable transparent page container helper (13 lines)
- `initLvglInfoPanel()` — INFO page: stats header, body text, QR code (132 lines)
- `initLvglClockPanel()` — HOME clock block: header, WiFi bars, date, word clock labels (131 lines)
- `initLvglWeatherPanel()` — HOME weather card: structure, header, city/sun labels (119 lines)
- `initLvglWeatherBodyWidgets()` — weather body: temp, icon, glyph, forecast bar (153 lines)
- `initLvglScreensaverUi()` — cow screensaver: sky, stars, cow, balloon, footer (90 lines)
- `lvglInitFeedDeck()` — AUX/WIKI feed deck widgets (161 lines, uses shared helpers)
- `lvglInitNowPlayingUi()` — Now Playing UI (148 lines, uses shared helpers)

Each sub-function locally computes its layout dimensions and theme colors from `canvasWidth()`, `canvasHeight()`, and `activeUiTheme()`, matching the self-contained pattern of `lvglInitFeedDeck()`.

## LVGL Style Helper Library (M9, r213)

Shared helper functions that eliminate repeated LVGL boilerplate across all `initLvgl*` and `lvglApplyTheme*` functions:

| Helper | Purpose | Replaces |
|---|---|---|
| `lvglSetBgFlat(obj, hex)` | Flat bg_color + bg_grad_color from hex | 2-line bg pair pattern |
| `lvglSetBgFlatR(obj, hex, radius)` | Flat bg + radius | 3-line bg+radius pattern |
| `lvglSetTextHex(obj, hex)` | Null-guarded text color from hex | `if (obj) lv_obj_set_style_text_color(...)` |
| `lvglSetHeaderBorder(obj, show, hex)` | Conditional header border (bordered themes) | 3-line border_width/color/opa pattern |
| `lvglSetBtnBorder(obj, hex)` | Button accent border (1px, 80% opacity) | 3-line border pattern |
| `lvglCreatePanel(parent, w, h, x, y, bg, radius)` | Opaque container: flat bg, no border/shadow/scroll | 10-line object init boilerplate |
| `lvglCreateDeckButton(parent, w, h, x, y, bgHex, radius, label, textHex, outText)` | Deck action button with centered label | 16-line button init pattern |

`lvglApplyThemeStyles()` (156 lines) delegates feed deck theming to `lvglApplyThemeStylesFeedDecks()` (67 lines).

### Weather Display Helpers (M10, r214; Meteocons r287)

Weather icon/label update extracted from `updateLvglUi()`:

| Helper | Purpose |
|---|---|
| `lvglShowWeatherMainIcon(code, isDay, glyphFallback)` | Show bitmap icon or glyph fallback for current weather |
| `lvglShowWeatherForecastIcon(code, isDay)` | Show/hide forecast bitmap icon |
| `lvglSetWeatherOfflineLabels(desc, glyph, color, setColor)` | Set all weather labels to offline/placeholder state |
| `lvglUpdateWeatherDisplay(glyphOnline, glyphOffline)` | Full weather section (online + offline branches) |

`weatherMeteoconIdFromCode(code, isDay)` is the canonical WMO-to-art mapping. `WEATHERICON <code> [day|night]` previews a mapping on physical hardware without modifying the live feed; `WEATHERICON LIVE` restores the real condition. Asset regeneration is documented in `assets/meteocons/README.md`.

`kWmoFallbackCode = 2` ("partly cloudy") — named constant for offline weather icon fallback.

### NVS Load Helpers (M10, r214)

| Helper | Purpose |
|---|---|
| `nvsLoadRssFeeds(prefs, loadedAny)` | Legacy single-URL key + multi-slot feed loop |
| `nvsLoadLanguageConfig(prefs, langNeedsPersist)` | Language load + genz→bellazio + bellazi→bellazio migration |

**When creating new LVGL containers:** Use `lvglCreatePanel()` as the default starting point. Override individual properties (gradient, opacity, border) after the call. Only use raw `lv_obj_create()` if the panel pattern doesn't fit.

## Language Dispatch Architecture (M2, r201)

Table-driven dispatch via `LangVtable` in `src/lang_types.h`:

- `kLangTable[13]` in `scrybar.ino` — one entry per language, maps code to:
  - `wordClock` function pointer (per-language compose logic)
  - `weatherShort` → `WeatherShortLabels` struct (8 category strings)
  - `weatherUi` → `const char*[WMO_UI_COUNT]` array (24 detailed WMO labels)
  - `formatDate` function pointer (per-language date formatting)
  - `uiStrings` → `UiStrings*` (from `src/ui_strings.h`)
- `findLangVtable()` — single lookup by `g_wordClockLang`, returns Italian default
- Dispatcher wrappers (`weatherCodeShort()`, `weatherCodeUiLabel()`, `composeWordClockSentenceActive()`, `activeUiStrings()`, `formatDateActive()`) are 1-2 line pass-throughs

**To add a new language:** 1 `kLangTable` entry + 4 functions (wordClock, weatherShort data, weatherUi data, formatDate) + 1 UiStrings in `ui_strings.h` + add code to `kAllowedLangs[]`. Zero dispatcher changes needed.

## Transit Departure Board (r240+, layout r248)

Live departure board using the [Transitous](https://transitous.org) community GTFS API (Motis backend). Free, global, no API key required.

### Key endpoints

| Endpoint | Purpose |
|---|---|
| `GET /api/v1/geocode?text=X&limit=12` | Station search — returns plain JSON array; filter `type === 'STOP'` only (excludes city POIs) |
| `GET /api/v1/stoptimes?stopId=X&n=8&time={utcISO}` | Next departures from a stop |
| `GET /api/v1/trip?tripId=X` | Full trip legs — used to get destination arrival time (`legs[0].to.arrival`) |

The `stopId` must be **fully percent-encoded** (colons, slashes, etc.) — use `urlEncodeParam()`.

### GTFS feed field variations — critical gotchas

Different national operators export different JSON field shapes for the same API endpoint:

| Operator / Feed | `headsign` | Destination source | Notes |
|---|---|---|---|
| **Trenord** (Lombardia IT) | ✅ populated | `headsign` | `routeShortName` = "S30", "R21" |
| **Trenitalia** (IT national) | `""` empty | `tripTo.name` | NeTEx format gap — all headsigns blank |
| **UK rail** (TransXChange) | ✅ populated | `headsign` | `routeShortName` can be long ("Greater Anglia") → badge scroll |
| **Emilia-Romagna** (IT regional) | ✅ populated | `headsign` | Confirmed working (Fidenza) |
| **French RER/Transilien** (IDFM) | 4-letter mission code | `tripTo.name` | e.g., "ROPO" → "Corbeil-Essonnes". Firmware detects `^[A-Z]{4}$` and prefers `tripTo.name` |
| **French SNCF** (CDG, TGV) | train number (all digits) | `tripTo.name` | e.g., "5470" → "Rennes". Firmware detects all-digit headsigns and prefers `tripTo.name` |
| **Trenitalia France** (Lyon) | ✅ populated | `headsign` | `routeShortName` can be "---/---" (placeholder) or full route "Origin/Dest" |
| **Renfe AVE** (Barcelona) | ✅ populated | `headsign` | `mode` = "HIGHSPEED_RAIL"; `routeColor` near-white `#F2F5F5` (luma guard) |
| **DB local** (M\u00fcnchen DELFI) | ✅ populated | `headsign` | Geocode may return tram/bus stop, not main station platforms |
| **SBB** (CH, opentransportdata) | ✅ populated | `headsign` | `routeShortName` = "IC5", "RE48"; `realTime` = true; `mode` = "LONG_DISTANCE" |
| **Renfe** (ES) | ✅ populated | `headsign` | `routeShortName` very long ("PROXIMDAD 17192"); `routeColor` = near-white `#F2F5F5` (luma guard skips it) |
| **LIRR** (US, NY) | ✅ populated | `headsign` | `routeShortName` = train number ("1510"), not line name; `routeColor` populated per branch |
| **UK coach** (National Express) | route name | `headsign` | Format: "Origin - Destination" (e.g., "Belgravia, Victoria - Poole"); `mode` = "COACH" |
| **FlixBus** (EU) | ✅ populated | `headsign` | `routeShortName` = "FlixBus 075"; `mode` = "COACH"; `routeColor` = FlixBus green `#73D700` |
| **UK tube** (TfL) | ✅ populated | `headsign` | `routeShortName` = full line name ("Piccadilly", "Elizabeth line"); `mode` = "SUBWAY" or "METRO" |

**Rule:** use `headsign` unless it looks like a code (4 uppercase ASCII letters = mission code, OR all digits = train number, both with `tripTo.name` available) or is empty (Trenitalia). Firmware: `const char *dest = (headsign[0] && !looksLikeCode) ? headsign : tripToName`.

### Destination filter

Web UI field "FILTER BY DESTINATION" — stored in NVS as `transit_arr`. Implemented as case-insensitive **substring** match (`transitHeadsignContains()`) against the effective destination. Empty = show all departures. **GOTCHA:** if the filter contains the departure station name and you change the departure station, the filter will drop all results. Clear the filter field when switching stations.

### Badge line name

`routeShortName` is displayed in the left badge. Length varies hugely by network (3 chars for "S30" vs 14 chars for "Greater Anglia"). Firmware uses adaptive font shrink (20→18→16→14px by char count) + `LV_LABEL_LONG_SCROLL` at 15 px/s for overflow — gives ~5-8 second reveal cycle.

### Row layout fonts (r248)
All transit row labels use `lvglFontMeta()` = **20px Dosis** for visual consistency:
- **Destination**: 20px (`lvglFontMeta`), left-aligned, truncated with `…`
- **Departure time** ("HH:MM"): 20px (`lvglFontMeta`), right-aligned
- **Arrival time** (">HH:MM"): 20px (`lvglFontMeta`), left-aligned, muted color
- **Platform / LIVE**: 20px (`lvglFontMeta`), right-aligned
- **Delay** ("+Xm"/"-Xm"): 16px (`lvglFontMini`), center-aligned, colored
- **Badge line name**: adaptive 20→18→16→14px (see Badge line name section above)
- All labels: +2px vertical offset for Dosis ascender optical centering
- **GOTCHA**: theme-override block (around line 12301) re-applies fonts after creation — must stay in sync with creation-time fonts.

### Stop ID selection

Geocode returns both `type=STOP` and `type=PLACE` results — filter to `type === 'STOP'`. For stations with multiple stops at the same name, the first result (highest Transitous relevance score) is used. Major junctions may have separate stop IDs per operator (Trenord vs Trenitalia at Gallarate) — the user should verify via the Transitous web map if results are unexpected.

### Known working stations (tested r247)
Porto Ceresio (IT, Trenord), Luino (IT, Trenord), Fidenza (IT, Emilia-Romagna), Gallarate (IT, Trenitalia), Ancona (IT, Trenitalia), London Liverpool Street (UK, TransXChange), Frankfurt Hbf (DE, nl-OpenOV cross-border ICE), Berlin Hbf (DE, nl-OpenOV cross-border EC/ES), Paris Gare de Lyon (FR, IDFM RER+bus+metro), Zürich HB (CH, SBB IC/RE), Wien Hbf (AT, tram via PTA-Eastern), Madrid Atocha (ES, Renfe Cercanías/MD/REG), NY Penn Station (US, LIRR+NJTransit), Heathrow T5 (UK, Piccadilly+Heathrow Express+Elizabeth), Amsterdam Schiphol (NL, FlixBus COACH), Victoria Coach Station (UK, National Express COACH+bus), München Hbf Süd (DE, DELFI tram+bus), Barcelona Sants (ES, Renfe AVE+Cercanías), Lyon Part-Dieu (FR, Trenitalia France), CDG Terminal 2 (FR, SNCF regional).

### Known mode values (from global testing r247)
`REGIONAL_RAIL`, `LONG_DISTANCE`, `HIGHSPEED_RAIL`, `NIGHT_RAIL`, `SUBURBAN_RAILWAY`, `SUBWAY`, `METRO`, `TRAM`, `BUS`, `COACH`, `FERRY`. Badge shape: `BUS`/`TRAM`/`COACH` → pill (radius=14); all others → rect (radius=6).

### Geocode relevance gotchas
- **Wien Hbf**: first STOP result is Ukrainian Railways feed (`ua-ukrzaliznytsya_8101003`) — shows only 1 daily international train. Use Transitous web map to find the ÖBB stop ID.
- **Frankfurt/Berlin Hbf**: first STOP result is `nl-OpenOV` (Netherlands feed) — shows only cross-border ICE/EC services, not local DB/S-Bahn. A DE-DELFI feed stop ID is needed for full coverage.
- **München Hbf**: first STOP result is a tram/bus stop ("Hauptbahnhof Süd"), not the main train platforms.
- **SF Caltrain**: empty stopTimes (GTFS schedule data gap for queried date range).
- **Tokyo Station**: NO STOP results at all — Japanese rail data is NOT in Transitous (only PLACE results returned).

### Airports — coverage and limitations
Transitous covers **ground transport only** (trains, metro, trams, buses, coaches). No flight data. Airport stops show rail/metro connections departing from the airport, not flight departures. Examples: Heathrow T5 shows Piccadilly/Elizabeth/Heathrow Express; CDG T2 shows SNCF regional trains; Schiphol shows FlixBus only (geocode points to coach terminal, not NS rail).

### Testing targets (not yet verified)
JFK AirTrain, NJ Transit, BART (geocode returned bus stop, not rail).

---

## Global State Struct Architecture (M7, 2026-03-24)

Firmware globals are grouped into 16 typed structs. Each struct instance keeps the `g_` prefix for grep-ability. Struct definitions sit inside the same `#if` guards as the original variables.

Key struct instances and their subsystems:

| Instance | Struct | Subsystem | Fields |
|---|---|---|---|
| `g_batt` | `BatteryState` | Battery + energy saver | 14 |
| `g_pwrBtn` | `PwrButtonState` | Power button debounce | 7 |
| `g_navBtn` | `NavButtonState` | Nav/BOOT button | 4 |
| `g_wifiSt` | `WifiState` | WiFi + credentials + reconnect | 28 |
| `g_touch` | `TouchState` | Touch input + gestures | 15 |
| `g_doom` | `DoomState` | DOOM tilt/neutral/palette | 24 |
| `g_imu` | `ImuState` | IMU sensor state | 6 |
| `g_clock` | `ClockState` | NTP + clock rendering | 8 |
| `g_saver` | `ScreensaverState` | Cow screensaver | 34 |
| `g_perf` | `PerfCounters` | Frame perf counters | 7 |
| `g_webCfg` | `WebConfigState` | Web server + mDNS + QR | 10 |
| `g_clockUi` | `LvglClockUi` | Clock LVGL widgets | 10 |
| `g_weatherUi` | `LvglWeatherUi` | Weather LVGL widgets | 22 |
| `g_infoUi` | `LvglInfoUi` | INFO page LVGL widgets | 10 |
| `g_dispHw` | `DisplayHwState` | Display HW handles + DMA | 7 |
| `g_pageAnim` | `LvglPageAnimState` | Page drag/animation | 3 |

Access pattern: `g_batt.voltage`, `g_wifiSt.connected`, `g_doom.moveBin`, etc.

Remaining independent `g_` globals (35) are pre-existing struct instances (`g_weather`, `g_rss`, `g_wiki`, `g_auxDeck`, `g_wikiDeck`, `g_nowPlayingUi`, `g_liveNowPlaying`, etc.), LVGL page roots, hardware objects (`g_qmi`, `g_gfx`), and standalone config state.

## LVGL Configuration Baselines

Key settings:

- `LV_COLOR_16_SWAP=1` in `lv_conf.h` (AXS15231B byte order)
- `full_refresh=0` in the current display driver: LVGL copies invalid regions
  into the logical canvas; the physical driver still transfers the full canvas.

### Display performance and Stats (r316, 2026-10-23)

- `src/lvgl_updates.h` compares exact local style overrides and label text before
  setters. Preserve null and same-owned-pointer text refresh semantics.
- Refresh/animation timers use 16 ms during page motion; register the display's
  refresh timer explicitly because Arduino's cached LVGL library can retain a
  different compile-time default.
- Adjacent supported pages use two temporary native-order PSRAM snapshots
  (440,320 bytes total). A strip is composed with contiguous copies through the
  existing two 64-row DMA buffers. Snapshot preparation remains separate work;
  values freeze during a gesture and refresh when LVGL regains ownership.
- Never reuse a DMA strip while a transfer is in flight. Keep the AXS15231B
  sequential RAMWR/RAMWRC strip path;
  its QSPI implementation does not support arbitrary skipped dirty windows.
- Arduino ESP32 3.3.6 uses IDF 5.5.2. Its SPI LCD callback discards the Boolean
  yield result, so `onDisplayFlushDone` explicitly requests the deferred ISR yield
  and returns false after handling it locally. Do not remove this workaround
  based solely on the callback's documented return contract.
- Stats concept 2 adds a shared-scale 60-second network history using monotonic
  receipt time. r316 uses raw XY samples, not NOW-relative one-second bins:
  those bins could discard peaks and change the scale as the clock moved.
  Known endpoints connect at actual spacing; explicit unknowns stay gaps, zero
  stays zero; host/scope changes or stale gaps clear continuity. Scroll updates
  every 200 ms. A chart-local callback preserves isolated known indicators that
  LVGL 8 scatter otherwise omits. Optional fields reset on every snapshot.
- The page orchestrator admits valid Stats at the 200 ms chart deadline, not
  only when the wall clock changes. Waiting Stats retain the normal idle guard.
  `SNAP` counts accepted serial bytes and reports stalls rather than claiming
  that discarded bytes were sent.
- `NETGRAPH` is an on-demand read-only diagnostic: bounded sample ages, rates and
  validity flags, with no host/app/destination identifiers. Follow-up evidence:
  `docs/performance/2026-10-23-network-scroll.md`.
- `PERF` and bounded `PERFBENCH 5..30` distinguish rendering, transfers and active
  motion intervals. Hardware measurements, scope and acceptance limits are in
  `docs/performance/2026-10-23-display-and-stats.md`. Do not generalize one page
  transition workload into a universal 60 FPS claim.

## Display Orientation

Default: `DISPLAY_FLIP_180=1` in `config.h` (USB-C left, speaker top, mic bottom).
Touch mapping is direct (`x=rawX`, `y=rawY`) with no axis swap in current baseline.

## Touch Anti-Ghost Filtering (AXS15231B)

Discard touch frames where:

- `point_count == 0` or `point_count > 5`
- Any coordinate ≥ `0x0FFF`
- Raw coords outside panel bounds

## View Model and Navigation

- Runtime pages: `INFO`, `HOME`, `AUX` (RSS), `WIKI`, `NOW PLAYING`, `DOOM`, `TRANSIT`, `LAUNCH`, `MAC STATS`.
- Swipe graph (r264, 9 pages):
  - `INFO <-> HOME <-> AUX <-> WIKI <-> NOW PLAYING <-> DOOM <-> TRANSIT <-> LAUNCH <-> MAC STATS`
  - `AUX/WIKI` share the same content deck widgets and controls.
  - `DOOM` is a direct-render page and bypasses LVGL page dragging while active.
  - `TRANSIT` gated: `UI_VIEW_FLAG_TRANSIT AND g_transitConfig.configured`
  - `LAUNCH` gated: `UI_VIEW_FLAG_LAUNCH AND g_wifiSt.connected`
  - `MAC STATS` gated: `UI_VIEW_FLAG_MAC_STATS AND g_wifiSt.connected` — shows "Waiting for companion app…" placeholder until first `POST /api/mac-stats` arrives.
- View flag bits (r264): `UI_VIEW_FLAG_INFO=0x01`, `UI_VIEW_FLAG_AUX=0x02`, `UI_VIEW_FLAG_WIKI=0x04`, `UI_VIEW_FLAG_MAC_STATS=0x08` (reused archived ANSI slot), `UI_VIEW_FLAG_DOOM=0x10`, `UI_VIEW_FLAG_NOW_PLAYING=0x20`, `UI_VIEW_FLAG_TRANSIT=0x40`, `UI_VIEW_FLAG_LAUNCH=0x80`.
- AUX/WIKI controls:
  - `SKIP` = next item
  - `NXT` = next feed
  - `QR` = modal on-demand (not always visible)
- DOOM control baseline:
  - `TITLEPIC` welcome screen first; `FIRE` boots the live core
  - centered 4:3 frame (`230x172`) inside the `640x172` display
  - left/right pillarbox bands are gameplay HUD + touch buttons
  - IMU is active only in `UI_PAGE_DOOM`
  - neutral is captured only after a short stable settle window
  - left band = `USE`, right band = `FIRE`, center tap = recenter, swipe = exit
- WIKI deck model:
  - 3 feed families: `Featured`, `On this day`, `Random Article`
  - up to 3 items per family (total max 9 items/cycle)
  - Wikipedia language (`wiki_lang`) is independent from system language — supports `en`, `it`, `fr`, `de`, `es`, `pt`, `la`, `eo`
  - Random Article fetched via REST API (`/api/rest_v1/page/random/summary`) in selected wiki language
  - refresh cadence uses `RSS_REFRESH_MS` / `RSS_RETRY_MS` (defaults 15m / 2m)
- Physical buttons (current mapping):
  - `PWR` short press: screensaver toggle (debounced)
  - `PWR` long press `1.5s`: hard-off (TCA9554 SYS_EN cut on battery) / soft-off fallback on USB
  - `PWR` long press `1.5s` in soft-off: wake to `HOME`
  - `BOOT` short press: jump to `HOME`
  - `RST`: hardware reset
- Power button GOTCHAs:
  - Pin: GPIO16, active-low, INPUT_PULLUP. Confirmed via `[PWR] raw level change` serial events.
  - 3 seconds without visual feedback = users release early → threshold was halved to 1.5s.
  - Hard-off (`shutdownFromPowerButton(true)`): tries TCA9554 EXIO6=LOW first; if USB holds chip alive, falls back to soft-off (display off, MCU busy-wait). This is expected USB behavior, not a bug.
  - Short press toggles screensaver — can confuse shutdown attempt if user taps before holding.

## DOOM Integration Baseline

- Donor source: `ducalex/retro-go`, but only `prboom-go` is vendored into `src/doom/prboom/`.
- ScryBar glue:
  - `src/doom/scrybar_prboom.cpp`
  - `src/doom/scrybar_prboom_runtime.h`
  - `build_opt.h`
- Current embedded DOOM assets:
  - `src/doom/doom1.wad`
  - `src/doom/doom_iwad.S`
  - `src/doom/doom_titlepic.h`
- Direct framebuffer path:
  - DOOM writes an 8-bit `320x200` frame
  - `doomScrybarBlitIndexedFrame()` maps it into the centered `230x172` live frame
  - DOOM owns the display and flushes directly through `dispFlush()`
- Memory/runtime gotchas now part of the stable baseline:
  - `DB_CHUNK_ROWS=64` is the current r220+ baseline; the earlier 32-row TLS
    workaround was superseded after network/TLS work moved off the display path
  - DOOM task stack/framebuffer must be allowed to use PSRAM
  - IMU must stay DOOM-only to avoid wasted CPU/log spam
  - neutral calibration must reset filter state and wait for a stable window
- Supporting deep note:
  - `knowledge/doom_integration_gotchas.md`

## Power Policy

- Long-press `1.5s`: hard-off via TCA9554 on battery, soft-off fallback on USB
- Long-press `1.5s` in soft-off: wake and resume on `HOME`
- Serial `PWROFFHARD` remains available for diagnostics
- Boot always re-asserts `SYS_EN` via TCA9554
- Battery monitor: ADC1 CH3, 12dB attenuation, ×3 divider
- Display inactivity: the screensaver defaults to 15 minutes and backlight shutoff to 25 minutes total on USB and battery. The web panel saves both timers in one NVS key. A value of 0 disables its timer. When both are enabled, the screensaver must start before shutoff. QR overlays and telemetry do not reset the timers. Touch must persist for 40 ms, and a stuck contact counts for at most 30 s. Touch and physical buttons can wake the display. Brightness updates respect idle-off. `SAVERSTAT` reports both timeouts, idle age, off state and applied backlight. `SAVERIDLE <seconds>` lets diagnostics simulate time since the last interaction.
- Power short-press hardening:
  - press debounce window: `45ms`
  - minimum short-press duration: `70ms`
  - sub-threshold pulses are treated as bounce/glitch and ignored

## FAT Filesystem

- FAT partition: 5.9 MB at offset `0xA10000` (see `partitions.csv`).
- Currently unused after ANSI viewer removal (r183). Available for future features.
- `FFat.begin(false)` is called at boot (no format-on-fail) for readiness.

## RSS Favicon System (r215+)

- Source: Google Favicon API — `https://www.google.com/s2/favicons?domain={host}&sz=32`
- Decode: `pngle` library (streaming PNG decoder, ~10KB flash)
- Output: RGB565 in PSRAM, alpha-blended onto white background
- Cache: 8 slots × 2KB = 16KB PSRAM; LRU eviction when full
- Prefetch: triggered after each RSS fetch; skips already-cached hosts
- Display: `lv_img` inside source badge panel; hides text badge when favicon available
- Fallback: text badge ("NYT", "BBC", etc.) shown if favicon download fails
- GOTCHA: `LV_COLOR_16_SWAP=1` — store RGB565 big-endian (high byte first)
- GOTCHA: PNG transparent pixels must be alpha-blended (not ignored) — favicon PNGs have non-zero RGB in transparent areas

## RSS/WIKI Data Pipeline Notes

- Text sanitization:
  - feed text passes through HTML entity decode + tag stripping + whitespace collapse
  - goal: avoid raw HTML leakage in article body and keep ASCII-safe render path
- Thumbnail compatibility:
  - if image host is Wikimedia thumb JPG, firmware first tries a PNG thumb variant
  - JPEG payloads are normalized with JFIF APP0 injection when missing, to maximize LVGL decoder compatibility
  - thumbnail budget is tuned for richer cards (`RSS_THUMB_MAX_BYTES=65536`)
- QR policy in AUX/WIKI:
  - QR can open immediately with canonical long URL
  - short URL replacement happens opportunistically when ready (non-blocking UX)

## Web UI — Architecture & Rules

The embedded panel uses a twelve-column layout on wide screens and one column on phones. Display, Wi-Fi and Content share the same form and save bar. The selected display palette supplies the initial CSS variables and a native Home preview. System fonts and all built-in previews work on the setup network.

`buildWebConfigPage()` renders the current settings. `appendWebThemeCssVars()` emits the active palette, and `buildWebJsBlock()` supplies palette and feed data before loading the controls. The main CSS and JavaScript sources live in `src/settings_assets/`. The device serves these from flash in plain or gzip form. Only asset URLs with the current firmware tag receive the immutable cache policy. The settings document is fetched afresh on each visit.

The HTTP worker handles the Wi-Fi scan and static asset routes. Routes that read or change UI-owned models still go through `serviceUiRequest()`. A scan occupies the single HTTP worker until the radio responds or the request times out. Captive DNS and display servicing continue on the UI owner. If the worker cannot start, the synchronous fallback handles requests between transitions.

## Serial Command Reference (Operational)

| Command | Effect |
|---|---|
| `HELP` | Print available commands |
| `THEME` | Print current theme + list |
| `THEME <id>` | Switch theme at runtime (and persist) |
| `VIEW` | Toggle HOME ↔ AUX |
| `VIEWFIRST` | Jump to first main view (`HOME`, INFO excluded) |
| `VIEWLAST` | Jump to last main view (`DOOM`) |
| `VIEW0` / `VIEWINFO` | Force INFO page |
| `VIEW1` / `VIEWHOME` | Force HOME page |
| `VIEW2` / `VIEWAUX` / `VIEWRSS` | Force AUX/RSS page |
| `VIEW3` / `VIEWWIKI` | Force WIKI page |
| `VIEW4` / `VIEWDOOM` / `DOOM` | Force DOOM page |
| `VIEW5` / `VIEWTRANSIT` | Force TRANSIT page |
| `VIEW6` / `VIEWLAUNCH` / `LAUNCH` | Force LAUNCH page (resets hero viewIndex=0) |
| `VIEW8` / `VIEWMACSTATS` / `MACSTATS` | Force MAC STATS page |
| `SNAP` | Emit framebuffer snapshot protocol |
| `BATSTAT` | Print battery status |
| `SAVERON` / `SAVEROFF` | Toggle screensaver |
| `SAVERSTAT` | Report firmware, inactivity timeouts, idle age, display-off and applied backlight |
| `SAVERIDLE <seconds>` | Diagnostic inactivity aging (0–3600 s); thresholds stay unchanged |
| `PWRSTAT` | Print power button status |
| `PWROFFHARD` | Hard power-off |
| `WEBCFG` | Print active web config summary |

Runtime summary (`[SUMMARY]`) is emitted every 30s.

## Screenshot Workflow

Base capture:

```bash
python3 tools/capture_snapshot.py --port <PORT> --out-dir screenshots
```

Wire format with current LVGL settings is `rgb565be`.
For deterministic theme captures:

1. Send serial theme/view command(s) first.
2. Wait a short settle delay (`~1-2s`).
3. Capture frame.

## Recurring Gotchas

- Do not compile with default bare board profile: wrong partition/flash settings can fail with "Sketch too big".
- Keep `TEST_TOUCH=1` for swipe navigation.
- `arduino-cli monitor` can drop on USB re-enumeration after reset/upload.
- Use `lv_color_hex(0xRRGGBB)` (not RGB565 literals).
- Degree symbol in LVGL labels must be UTF-8 `"\xC2\xB0"`.
- Prefer non-variable font sources for deterministic LVGL conversion.
- If Wiki hero image appears missing on first draw, stay on WIKI briefly: visible-item progressive preload now fills summary/thumb/icon without requiring page changes.
- **Web UI emoji:** Never put raw multi-byte emoji (🎨🌐📖 etc.) in Arduino `F()` strings — they get double-encoded through the toolchain (each UTF-8 byte re-encoded as UTF-8, producing 8 bytes of mojibake). Use HTML numeric entities instead: `&#x1F3A8;` for 🎨, `&#x1F310;` for 🌐, etc.
- **Web UI box nesting:** Never wrap form content in inner containers (`vm-card--inner` was removed). One `vm-card` per section is the visual boundary — content sits directly inside, no wrapper divs. See "Web UI — Architecture & Rules" for the full pattern.
- **MediaRemote artist field:** macOS MediaRemote only exposes the primary artist, not collaborators. "Rihanna, Kanye West, Paul McCartney" shows as just "Rihanna". This is a system-level limitation, not a companion bug.
- **Now Playing LVGL labels:** Use `LV_LABEL_LONG_DOT` for single-line truncation (artist). Title uses `LV_LABEL_LONG_WRAP` with max 2 lines + manual clipping. LVGL 8 has no native multi-line ellipsis.
- **Struct grouping enum ordering:** When grouping globals into structs, any enum types used as struct members (e.g. `TouchAuxButton`, `UiClockMode`) must be defined *before* the struct definition. The Arduino/GCC single-pass compilation model requires forward declarations for types used in in-class member initializers.
- **LVGL panel helper vs raw create:** Use `lvglCreatePanel()` for new containers — it handles the 10-line boilerplate (opaque bg, no border/shadow/scroll, pad zero). Override specific properties after. Only use raw `lv_obj_create()` when the panel pattern doesn't fit (e.g. labels, images, canvases).
- **PSRAM heap for ephemeral large buffers:** Use `heap_caps_malloc(sz, MALLOC_CAP_SPIRAM)` + `heap_caps_free()` for any stack buffer >256B that is ephemeral (used within one function call). LVGL `lv_label_set_text()` copies the string, so the source buffer can be freed immediately after. Always check the allocation return for null.
- **Web flasher first install — bootloader mode:** Factory Waveshare firmware does not yield USB-CDC control to the browser via DTR/RTS. The `esp-web-tools` button will show "No device found". Fix: hold `BOOT`, tap `RST` once, release `BOOT` — the chip enters the ROM bootloader (shows as a bare CDC-JTAG device, no driver needed). This is a one-time step; subsequent OTA-style flashes work without it once ScryBar firmware is installed.
- **lvglCreatePanel sets bg_grad_color = bg_color:** This means no visible gradient by default. If you need a gradient, call `lv_obj_set_style_bg_grad_color()` and `lv_obj_set_style_bg_grad_dir()` after `lvglCreatePanel()`. The panel's bg_opa is `LV_OPA_COVER` — override to `LV_OPA_TRANSP` or `LV_OPA_40` etc. if transparency is needed.
- **Adding a new `UI_PAGE_*` — checklist of 9 matching sites:** When you add a new entry to the `UiPageMode` enum, the web-UI toggle, NVS persistence, and swipe carousel will silently lie until you touch EVERY site. Missing any one creates either a dead toggle (checkbox writes a flag nobody reads — happened with Transit in r247 through r261) or a zero-toggle page (user can't disable — happened with Launch in r252 through r261). The full checklist: (1) declare `UI_VIEW_FLAG_* = 0xNN`; (2) include the flag in `UI_VIEW_MASK_DEFAULT`; (3) add the `case` to `uiViewFlagForPage()`; (4) gate it in `uiPageEnabledNoEnsure()` as `flag AND any_functional_gate` (not one or the other); (5) add an `id='view_X_cb'` checkbox in `buildWebViewToggles()`; (6) add the parser entry to `parseViewsConfig()`'s `kViewArgs[]`; (7) add `hasArg("view_X")` to `webRequestHasConfigParams()`; (8) add the field to the `/api/config` JSON response; (9) add the pair to the JS `[[view_X, view_X_cb]]` list near `kWebJsCorePost`. If you also add the page to the swipe carousel, touch `kSwipePageOrder[]` and `uiPageInSwipeCarousel()`. Missing any of 1/2/3/5/6 means the checkbox exists but does nothing. Missing 4 means the flag persists to NVS but the page is always/never enabled. Grep anchor: search for `UI_VIEW_FLAG_WIKI` — every touch site reads that flag, so the list of files the grep returns IS the set of sites you need to update.
- **uint32_t `millis()` underflow (CRITICAL — cost us a full session r256→r259):** `loop()` captures `const uint32_t now = millis();` once at the top and passes the same `now` to many handlers. Handlers called *later* in the same iteration (`handleTouchSwipeInput`, `runImuLoop`, web/event callbacks, and the async `onWiFiEvent` task) read their **own fresh `millis()`** and stamp timestamp fields (`lastUserInteractionMs`, `lastShakeMs`, `lastDisconnectMs`, `noLinkSinceMs`, `receivedAtMs`, …). When a later handler — e.g. `handleScreenSaverLoop(now)` — computes `(now - storedMs) >= threshold`, `storedMs` can be a handful of ms *ahead* of the stale `now`. The `uint32_t` subtraction wraps to ≈4.29×10⁹, which is ≥ any sane threshold, so the check *fires falsely*. Concrete symptom: rapid-tapping WIKI would trigger the 2-hour-idle screensaver within seconds. **Rule: any handler called from `loop()` with a passed `nowMs` that compares it against a field stampable elsewhere MUST refresh `nowMs = millis();` at entry, OR clamp every subtraction as `(now >= stored) ? (now - stored) : 0`.** Never trust the stale loop snapshot for cross-handler time deltas. Prefer the entry-refresh pattern (one line, covers every subtraction in the function). Reserve the clamp for single-call-site subtractions against async-stamped fields (WiFi event handler). Fixed sites: `handleScreenSaverLoop` (idle + shake-wake), `wifiHandleSetupModeLoop`, `wifiSetupApActiveRecently`. See `knowledge/decisions.md` (r259) for the full incident writeup.

## Toolchain Setup (macOS — reference install)

Everything needed to compile, flash, and operate ScryBar from a macOS machine.

> **Quick start**: run `tools/bootstrap.sh` from the repository root.
> It installs, checks, and validates everything below — safe to re-run.

### 1. arduino-cli

```bash
# Install via Homebrew
brew install arduino-cli

# Initialize config (creates ~/.arduino15/arduino-cli.yaml)
arduino-cli config init

# Update index
arduino-cli core update-index
```

Verify:
```bash
arduino-cli version
# arduino-cli  Version: 1.x.x  ...
```

### 2. ESP32 Arduino Core

```bash
# Add Espressif board index (only if not already present)
arduino-cli config add board_manager.additional_urls \
  https://raw.githubusercontent.com/espressif/arduino-esp32/gh-pages/package_esp32_index.json

# Update index again and install
arduino-cli core update-index
arduino-cli core install esp32:esp32

# Verify
arduino-cli core list | grep esp32
# esp32:esp32   x.x.x  ...
```

Tested core: `esp32:esp32` version 3.x (LTS branch). The FQBN must always include the full parameter string — do not use the bare `esp32:esp32:esp32s3`.

### 3. Required Arduino Libraries

Install via arduino-cli before first compile:

```bash
arduino-cli lib install "ArduinoJson"        # config/API serialization
arduino-cli lib install "lvgl"               # LVGL UI framework (8.x branch)
```

Check installed:
```bash
arduino-cli lib list
```

> LVGL config lives in `src/lv_conf.h` (not the library default). Ensure the library lookup finds this file via the sketch's `src/` path.

### 4. Python (screenshot tool)

The capture script (`tools/capture_snapshot.py`) requires Python 3 and `pyserial`:

```bash
pip3 install pyserial Pillow
```

Usage:
```bash
python3 tools/capture_snapshot.py --port <PORT> --out-dir screenshots
```

### 5. Identify Device Port

```bash
ls /dev/cu.usbmodem*
# Use the verified device port as <PORT> in commands below
```

If the device is not found, check:
- USB cable supports data (not charge-only)
- Board booted with `USBMode=hwcdc` (correct FQBN)
- If upload hangs: hold BOOT, press+release RST, release BOOT

### 6. Recommended shell aliases (optional)

```bash
alias scry-build='arduino-cli compile --clean \
  --build-path /tmp/arduino-build-scrybar \
  --fqbn esp32:esp32:esp32s3:UploadSpeed=921600,USBMode=hwcdc,CDCOnBoot=cdc,CPUFreq=240,FlashMode=qio,FlashSize=16M,PartitionScheme=custom,PSRAM=opi \
  .'

alias scry-flash='arduino-cli upload \
  -p $(ls /dev/cu.usbmodem* | head -1) \
  --fqbn esp32:esp32:esp32s3:UploadSpeed=921600,USBMode=hwcdc,CDCOnBoot=cdc,CPUFreq=240,FlashMode=qio,FlashSize=16M,PartitionScheme=custom,PSRAM=opi \
  --input-dir /tmp/arduino-build-scrybar \
  .'

alias scry-monitor='arduino-cli monitor -p $(ls /dev/cu.usbmodem* | head -1) --config baudrate=115200'
```

### 7. lv_font_conv (LVGL font generation — optional)

Only needed when adding/regenerating custom LVGL fonts:

```bash
npm install -g lv_font_conv
```

Usage example (Dosis, 20px):
```bash
lv_font_conv \
  --font assets/fonts/Dosis-Regular.ttf \
  --size 20 --bpp 4 --no-compress \
  --range 0x20-0x7E \
  --lv-fallback lv_font_montserrat_20 \
  --lv-font-name scry_font_dosis_20 \
  --format lvgl -o src/fonts/scry_font_dosis_20.c \
  --lv-include lvgl.h
```

### 8. git (standard macOS git or Homebrew)

```bash
xcode-select --install    # includes git
# or
brew install git
```

Repository uses no LFS. Assets are tracked directly.

## Public Logging Rule

If you add session notes to versioned docs:

- keep only generalized lessons
- avoid local identifiers
- do not copy raw serial logs with personal/network metadata
