# Mac Stats option 2 — native layout QA

final result: passed (native LVGL layout and installed-device framebuffer;
physical readability acceptance separate)

The selected reference is [option 2](option-2.png). The implementation translates
its network hierarchy into the actual 640 × 172 LVGL 8 surface and existing Dosis
fonts. The four CPU/GPU/RAM/disk rows and themed header retain their existing
layout. The right half is 320 × 144 pixels: prominent DOWN/UP values, a shared
60-second dual trace, scope and automatic scale context, then TOP APP and its
own two rates. The footer stacks the two app rates to preserve readable text at
the physical strip's resolution. The reference's network chart is implemented
with native LVGL chart primitives and real accepted samples, without a bitmap.
The [reference-versus-native comparison](reference-vs-native.png) records the
selected direction alongside its translation to the strip's actual resolution.

## Verification

- `tools/render_mac_stats_native.py` extracts the current firmware's actual
  Stats structs/functions, theme definitions and Dosis fonts. It rendered 91
  frames: seven themes × waiting/live/stale/idle/unavailable/legacy/long/partial/
  local/all/gap/down-only/up-only, using native LVGL 8.3.11.
- Visual inspection covered all seven live themes and all 13 states in the
  default and monochrome themes. Rates, graph axes, app name and app rates fit
  without overlap. The light Mint Protocol theme uses darker cyan/mint traces
  and legend text. Long app names ellipsize within their reserved width.
- All 91 frames passed actual LVGL label-versus-parent bounds checks with zero
  overflows. These checks supplement visual inspection.
- Measured idle displays zero and a baseline; missing data leaves gaps; stale
  data hides rates and traces. A missing channel has no fabricated trace. The
  up-only state scales against the actual upload peak. Local/All labels and the
  partial-coverage asterisk are present when provided.
- `tests/mac_stats_history_test.cpp` passes strict native C++ compilation and
  execution. It checks zero versus unknown, receipt-time gaps, newest unknown
  samples, shared peak, host/scope/stale boundaries, bounded history, 60-second
  expiry, invalid rates and monotonic timer rollover. Existing rate-format tests
  also pass.
- The installed **r310** firmware was also captured on the actual ScryBar with
  the live Companion feed: device framebuffer, 23 October 2026 at 10:37:26 (private capture).
  Visual inspection confirms that the live CPU/GPU/RAM/disk rows, DOWN/UP rates,
  cyan/mint traces, scope/peak context and TOP APP footer fit without overlap.
  The intended hierarchy remains clear with actual traffic and application data.

The renderer's fixtures are synthetic and establish native layout and state
handling. The initial r310 device capture added evidence from installed firmware and
live Companion feed, before the owner identified the cadence defect. It is a framebuffer capture, not an optical photograph of
the panel or the user's acceptance of physical readability. Measured display
FPS, deployment details and broader hardware results are recorded separately in
the release and performance record.

## Receipt-cadence continuity correction

The user's physical review identified broken network curves in the live view.
The issue was reproduced with native LVGL: 55 uninterrupted samples spaced
1.1 seconds apart produced five empty internal bins when each receipt was only
rounded to its nearest second. These were drawing artifacts, not absent network
measurements. Actual device receipt intervals were 870–1,277 ms in the captured
20-interval sample, consistent with the reproduction.

At r313, the history reconstructed the straight line only between consecutive known
receipts at most 1.75 seconds apart. The same reproduction has zero artificial
holes. Explicit unknown endpoints and genuinely missing updates at least two
seconds apart retain breaks; no smoothing average or invented idle value is
introduced. Small internal chart insets keep strokes and point indicators inside
the widget at both extrema.

The [native before/after comparison](network-continuity-before-after.png)
shows ordinary 1.1-second delivery, an explicit unknown sample and a real receipt
gap. These are synthetic native LVGL fixtures, visually inspected. The expanded
105-frame matrix (seven themes × 15 states) has zero label overflows. Strict C++
tests cover normal 1.1/1.3-second cadence, preserved unknown/missing updates, and
peak bounds when multiple receipts share one bin. Final installed-device capture
and physical feedback are recorded separately.

## Final installed r313 review

The final device framebuffer (private capture) was captured after a complete
60-second live history and again after a quiet minute with no benchmark. The
curves remain connected under ordinary receipt jitter, peak strokes fit, and
true unavailable intervals remain visible. The owner reported substantially
improved swipes before this final graph correction; final physical graph
confirmation subsequently accepted its static appearance. Temporal behavior
required the follow-up below. This is framebuffer evidence, not an optical
photograph. The final 98 actual-LVGL transition comparisons were also rerun
with the corrected chart padding and matched all 10,787,840 pixels.

## Temporal follow-up (r316)

The owner subsequently reported irregular scrolling and interrupted crests. The
static-frame r313 verdict above did not cover clock-phase changes and is
superseded by the [temporal follow-up](../../performance/2026-10-23-network-scroll.md).
The [raw-timestamp sequence](network-raw-time-sequence.png) uses the same 55
observations at seven clock phases. All rates, validity flags and the shared
peak remain unchanged while X coordinates translate coherently. Native checks
cover isolated known indicators and final transition composition separately.

The installed **r316** was then checked with 16 complete device captures against
the 16-frame r313 sequence. Visual review of the final contact sheet (private capture)
confirms intact crests and coherent movement of past observations. Every accepted
frame has its full 220,160-byte payload; an initial short transfer was rejected
and retried. Actual capture timing is irregular because serial screenshots block
device servicing. These captures establish framebuffer behavior, separately from
optical panel inspection or final owner acceptance of r316.

The representative final frame (private capture) preserves the selected option 2
layout with live data. All 98 final native transition comparisons and chart-only
versus full-page comparisons pass. Hardware timing, source/image verification and
the remaining performance limits are recorded in the temporal follow-up.
