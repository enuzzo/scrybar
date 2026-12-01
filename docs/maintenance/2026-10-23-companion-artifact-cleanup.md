# Companion local artifact cleanup — 2026-10-23

The owner requested one available Companion app in Applications, the current
DMG in root `dist/`, and compressed archival of old/duplicate executables and DMGs.

## Available artifacts

- `/Applications/ScryBarCompanion.app`: **0.3.14 (50)**, left in place; strict
  signature validation and executable SHA-256 match passed.
- `dist/ScryBarCompanion-0.3.14.dmg`: copied byte-for-byte from the existing
  current package; SHA-256 and `hdiutil verify` passed.

Current executable SHA-256:
`018a142400fa11b8984c93b3ba034f7a2998fd4edef8cce60f33e2a576514978`.
Current DMG SHA-256:
`d77cab3be2d673c9c9794216c2316d442796f90ee4e32eeff95df586735710b3`.

## Verified local archive

`archive/companion/2026-10-23-cleanup/ScryBarCompanion-previous-artifacts-2026-10-23.zip`
contains **18 duplicate app bundles, 8 standalone Companion build executables
and 18 DMG files**. This includes duplicate copies of the current version.
The ZIP is **313,834,893 bytes**, preserving **413,327,073 bytes** of source-file
content, plus directory structure, file modes, symlinks and macOS metadata.

Archive SHA-256:
`f1f1f23172e4b82ec33b4275e2e82ee531300c8f9560a59c0bdcfbb6d1822dd3`.

Before removing originals, the archive passed ZIP CRC, SHA-256 checks for every
file, full trial extraction, file-mode/symlink comparison and signature-status
comparison for all archived apps. A restored 0.3.14 copy from local backup storage
passed strict signature verification. Seven older/duplicate original bundles
already failed strict signature checks (including Finder metadata on the repo
copy); the archive preserves their original state. The installed app passes.

All **44** archived original paths were then removed. The exact source paths,
versions, per-file hashes and restore instructions are in the archive's
`manifest.json` and `RESTORE.txt`. Adjacent `manifest.json` and `verification.json`
provide the same inventory and validation receipt without extracting the ZIP.
This local archive is ignored by Git and remains in the Dropbox project folder.

Sources covered rollback bundles in Applications, build products in this repo,
Companion builds/releases in local release storage, old Companion update
bundles under Meguru's private folder and two temporary test executables. Source
code, original source ZIPs, unrelated firmware packages and Time Machine backup
contents were preserved.

## macOS search verification

Obsolete registrations for this bundle ID were removed from LaunchServices;
the installed app was registered again. Spotlight returned only
`/Applications/ScryBarCompanion.app`, with no stale paths. A native Finder search
on **This Mac**, for **ScryBarCompanion**, with **Kind: Application**, was visually
inspected and showed **one item**, at that exact path. Direct automation of the
Spotlight panel failed; the Finder UI check and Spotlight index query succeeded.
No Companion launch or device acceptance test was needed for this file cleanup.

## Future packaging

- `script/build_companion_dmg.sh` writes the versioned DMG to root `dist/` and
  no longer exports a second loose app bundle into the repository.
- Both packaging and debug helpers default to separate temporary `.noindex`
  derived-data directories outside Dropbox. The explicit
  `SCRYBAR_DERIVED_DATA` override remains available.
- Keep the current installed app and current distribution DMG available; archive
  superseded artifacts before removing originals.
- Companion README and the maintainer packaging guide describe these paths.
- `bash -n` on both helpers and `git diff --check` passed. No rebuild, dependency
  installation, commit, push or publication was performed for this cleanup.

The Git deletions of `companion/mac/ScryBarCompanion-0.3.7.dmg` and
`companion/mac/ScryBarCompanion-0.3.9.dmg` are expected: those two old binary files
were tracked and are now preserved in the verified local archive.
