# Proposal

## Why

The SM-T580 (`gtaxlwifi`) now runs LineageOS 18.1 (Android 11) with a displayed security patch level of 2024-02-05. The 18.1 series is frozen, and its patch tail is now more than two years old. The same maintainer (`h0sch180`) has published a final LineageOS 19.1 (Android 12L) refresh for `gtaxlwifi` — `lineage-19.1-20260802-UNOFFICIAL-gtaxlwifi.zip` — which he states includes all known patches through 2026-06-10. The build string still reads 2025-03-05 because Lineage stopped bumping it; the maintainer's changelog is the source of the newer patch claim. Moving to 19.1 gives the tablet a materially newer security baseline and Android 12L while reusing the existing TWRP install and legacy partition layout. The device is already bootloader-unlocked and Knox-tripped, so this update requires no further irreversible hardware step.

## What Changes

- Replace LineageOS 18.1 (Android 11) with **LineageOS 19.1 (Android 12L)**, pinned to `lineage-19.1-20260802-UNOFFICIAL-gtaxlwifi.zip` (687,061,310 B; SDK 32; legacy block layout with `system.new.dat.br` + `system.transfer.list`; no `super`/`vbmeta`). Fallback only if boot or verification fails: `lineage-19.1-20250528-UNOFFICIAL-gtaxlwifi.zip`.
- **Clean install** (owner decision): take a fresh `/sdcard` backup over ADB from the running 18.1, then boot the existing TWRP 3.7.0_9-0, Format Data, wipe system/cache/dalvik, sideload the 19.1 ROM, then sideload **MindTheGapps 12.1.0 arm64 (20231025)** in the same session, before first boot. The GApps installer's known TWRP legacy-fstab failure is handled with the same lowercase `system` symlink fix used for 18.1.
- **No bootloader unlock, no Download Mode, no recovery reflash.** TWRP remains on RECOVERY; the 19.1 zip's updater-script writes only SYSTEM and BOOT. The sole exception is task 3.1's emergency contingency: reflash TWRP via Download Mode only if stock recovery appears instead of TWRP after a power-cycle retry.
- **Rollback** is a clean reflash of the retained 18.1 artifacts (`lineage-18.1-20240218-UNOFFICIAL-gtaxlwifi.zip` + MindTheGapps 11.0 arm64), again via TWRP. The stock `T580UES5CTL1` firmware kit and the EFS backup remain as the deeper fallback.
- **BREAKING:** The clean install wipes `/data` and app data. `/sdcard` is backed up and restored manually, and the 11 third-party packages are recorded for reinstall. The Google account is removed before the wipe as cheap FRP insurance if the tablet ever returns to stock.

Explicitly out of scope:

- LineageOS 20/21 or the mainline-kernel LineageOS 24 build, and any repartitioning (`super`/`vbmeta`) they might require.
- Root/Magisk.
- A dirty/data-preserving upgrade from 18.1 to 19.1.
- Returning to stock firmware.
- Any repository code changes.

## Capabilities

### New Capabilities

- None. This change replaces the operating system on an external device; it introduces no durable software capability in this repository.

### Modified Capabilities

- None. There are no existing specs in this repository (`openspec list --specs` is empty) and no repository code behavior changes.

This change explicitly opts out of delta specs: `.openspec.yaml` sets `skip_specs: true` because no spec-level behavior of any system in this repository changes. Device acceptance criteria are recorded as verification tasks in `tasks.md` rather than as invented requirements.

## Impact

- **Device:** SM-T580 (`gtaxlwifi`, Exynos 7870, 2 GB RAM) — LineageOS 18.1 to 19.1 (Android 12L), clean install; TWRP 3.7.0_9-0 retained; no bootloader or Download Mode work.
- **Host (Pop!_OS):** existing ADB 34.0.5; no new flashing tools. The 18.1 backup directory `/home/john/backups/sm-t580-20261211/` already holds the 18.1 ROM, MindTheGapps 11.0, TWRP image, EFS backup, and stock firmware; a new dated 19.1 subdirectory holds the new artifacts and notes.
- **External artifacts (downloaded and verified at execution):** h0sch180's 19.1 `gtaxlwifi` build from the android-hilfe.de thread OneDrive links — verified by size, zip integrity, and metadata, with a locally computed SHA-256 recorded (no published ROM hash exists, so this establishes integrity of the downloaded copy, not source authenticity) — and MindTheGapps 12.1.0 arm64 from its official GitHub release, verified against its release signing certificate.
- **Repository:** no code, APIs, or existing specs are affected; this change directory is the only repository artifact.
- **Risks carried into execution:** the displayed security patch remains 2025-03-05 despite the maintainer's 2026-06-10 claim; the 20260802 build is a final EOL refresh that the maintainer could not test on a T580; Android 12L on 2 GB RAM may feel slower than 18.1; MindTheGapps 12.1 hits the same TWRP fstab bug as before; one user reported unlock/launcher trouble after a dirty update, which the clean install is meant to avoid. Each is mitigated by a named task below and addressed in `design.md`.
