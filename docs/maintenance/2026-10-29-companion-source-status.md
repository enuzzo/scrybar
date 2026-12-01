# Companion music-source privacy status

Date: 2026-10-29. Local version 0.3.16 (54), macOS 14+, universal Apple Silicon/Intel.

A connected display could receive a privacy placeholder while the popover labelled
it Paused. The new popover separates music-source state from display connectivity:
Playing, Paused, No music source, or Privacy filter. An excluded browser/video/other
source also gets a category-specific explanation and the text “Titles and artwork
from this source are not shared.” No blocked title, URL, image or app name enters
this notice. Connection count and colour continue to use the existing independent
delivery state.

Privacy reasons now travel with their own provider read instead of a shared global
category. Nil, malformed and empty readings cannot inherit an earlier browser
reason. Returning allowed music clears the notice, including an actually paused
session. Source changes invalidate pending reads; serialized reads and a revision
check prevent an obsolete completion replacing the selected source. The allowlist,
policy defaults, fallback suppression and device wire format are unchanged.

## Verification

- All 99 Swift fixture tests passed. New cases cover blocked-to-allowed playing and
  paused music, unavailable/malformed/empty reads, independent providers, suppressed
  stale fallback, privacy before artwork resolution, and changed-policy reevaluation.
- Six production-section fixtures rendered at 360 logical pixels and 2x scale were
  visually inspected: connected browser/video blocks, disconnected unknown block,
  playing, paused and unavailable. These are synthetic native SwiftUI component
  renders, not screenshots of the running popover. No live playback was changed
  to manufacture a blocked source.
- The first sandboxed suite stopped on an existing private-pasteboard test; rerunning
  the same compiled tests outside the sandbox passed. Xcode's first sandboxed package
  build could not launch SwiftUI macro helpers; the unchanged source built successfully
  outside that sandbox. Both failure logs were preserved.
- Universal Release, strict deep ad-hoc signature, DMG integrity, read-only mounted
  app and all 14 mounted entries matched the built app.
- Normal camera-aware quit/install/relaunch passed. Exactly one installed app and
  its owned Perl reader were found; installed files match the build.
- Post-install read-only checks returned HTTP 200 from both displays. ScryBar was
  playing/inSync with 150 px artwork; Meguru had fresh metadata/stats and ready 512 px
  artwork. No manual upload, firmware write or playback command was performed.

The previous build 53 app and DMG were archived with ZIP CRC and complete byte
comparison before replacement. Applications holds 0.3.16 (54); `dist/` holds only
`ScryBarCompanion-0.3.16.dmg`. New outputs and caches stayed outside Dropbox in
`.noindex` directories. The release remains ad-hoc signed and not notarized.
No new public release, site deployment or firmware change was performed for this
local UI update.

[Structured receipt](2026-10-29-companion-source-status.json) ·
[Connected/privacy fixture](../design/2026-10-29-companion-privacy-status/browser-connected.png) ·
[Allowed-music fixture](../design/2026-10-29-companion-privacy-status/playing-connected.png).
