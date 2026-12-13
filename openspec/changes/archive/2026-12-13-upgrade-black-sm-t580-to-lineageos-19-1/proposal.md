# Proposal

## Why

A second SM-T580 (Galaxy Tab A 10.1 2016, Wi-Fi, `gtaxlwifi`, black, serial `52038eabb840a3dd`) is an unused spare still on its final stock firmware, Android 8.1.0 (`T580UES5CTL1`, security patch 2019-03-01). Its sibling unit (white, serial `5203442eece1a39d`) was successfully moved to LineageOS 19.1 (Android 12L) + MindTheGapps 12.1 on 2026-12-11 (see the archived `revive-sm-t580-with-lineageos-18-1` and `update-sm-t580-to-lineageos-19-1` changes), proving the exact artifacts, tools, and procedures on this hardware. The owner wants the black unit brought to the same usable state. Device state was re-verified over ADB on 2026-12-13: stock 8.1.0, bootloader/Knox intact (`ro.boot.warranty_bit=0`), OEM-unlock toggle already enabled (`sys.oem_unlock_allowed=1`), battery 100%, no Google account registered (FRP-clean), `/sdcard` holds only ~25 MB across 61 files.

## What Changes

- Replace the stock Android 8.1.0 system with **LineageOS 19.1 (Android 12L)**, pinned to `lineage-19.1-20260802-UNOFFICIAL-gtaxlwifi.zip` (h0sch180's final 19.1 refresh; displayed patch string `2025-03-05`, maintainer claims patches through 2026-06-10) — the same artifact the white unit runs successfully. Fallback only if boot or verification fails: `lineage-19.1-20250528-UNOFFICIAL-gtaxlwifi.zip`.
- Install the **official TWRP `3.7.0_9-0`** for `gtaxlwifi` (image already staged and hash-verified) in place of stock recovery, via Download Mode with `samloader-rs`.
- Install **MindTheGapps 12.1.0 arm64 (20231025)** in the same TWRP session, with the proven lowercase `system` symlink fix applied proactively.
- **Direct clean install to 19.1** — no intermediate LineageOS 18.1 step. The white unit's 18.1→19.1 history was sequential circumstances, not a technical requirement; the 19.1 artifacts are proven on this exact hardware and a single flash session is lower-risk than two.
- **BREAKING:** Unlocking the bootloader wipes all userdata and trips the Knox warranty e-fuse (`ro.boot.warranty_bit` 0 -> 1) irreversibly — Samsung Pay, Secure Folder, and Knox functionality are permanently lost on this unit, even after restoring stock firmware. The owner explicitly accepted both consequences on 2026-12-13, matching the white unit's precedent (unused spare).
- **BREAKING:** The clean install wipes `/data` and app data. `/sdcard` is backed up over ADB before the unlock and restored manually; the 4 third-party packages (Reddit, Spotify, Samsung OneConnect, a puzzle game) are recorded for reinstall.
- Rollback paths, all staged on the host: TWRP clean reflash of the retained 18.1 ROM + MindTheGapps 11.0 (intermediate), or the full stock `T580UES5CTL1` firmware kit via Download Mode (ultimate).
- Root/Magisk is **out of scope** (explicit owner decision, same as both prior changes). No patched boot image is flashed.

Explicitly out of scope:

- LineageOS 18.1 as a target (intermediate only, as a rollback artifact), LineageOS 20/21, and the mainline-kernel LineageOS 24 build with its `super`/`vbmeta` repartitioning.
- Rooting (Magisk/SuperSU/one-click tools), stock-ROM retention, repartitioning.
- Returning to stock firmware as a goal (rollback only).
- Any repository code changes.

## Capabilities

### New Capabilities

- None. This change replaces the operating system on an external device; it introduces no durable software capability in this repository.

### Modified Capabilities

- None. There are no existing specs in this repository (`openspec list --specs` is empty) and no repository code behavior changes.

This change explicitly opts out of delta specs: `.openspec.yaml` sets `skip_specs: true` because no spec-level behavior of any system in this repository changes — the same rationale as both archived sibling changes. Device acceptance criteria (boot, Wi-Fi, sleep/wake, camera, Bluetooth, video, charging, ADB, Play Store) are recorded as verification tasks in `tasks.md` rather than as invented requirements.

## Impact

- **Device:** SM-T580 (black, `gtaxlwifi`, Exynos 7870, 2 GB RAM, serial `52038eabb840a3dd`) — stock Android 8.1.0 to LineageOS 19.1 + MindTheGapps 12.1; bootloader unlocked (data wipe), Knox warranty bit tripped 0 -> 1 (accepted 2026-12-13), stock recovery replaced by TWRP 3.7.0_9-0, `/data` wiped at unlock/format. A fresh EFS backup is taken from this unit (EFS is per-device; the white unit's EFS image is not valid here).
- **Host (Pop!_OS):** ADB/fastboot 34.0.5 and `samloader-rs` v2.2.0 (with its `60-samloader.rules` udev rule) are already installed from the white unit's work — no new flashing tooling. New host artifacts are limited to a dated backup directory for this unit's `/sdcard` pull, EFS image, logs, and as-built notes; the verified ROM/GApps/TWRP/firmware artifacts are reused read-only from `/home/john/backups/sm-t580-20261211/` after hash re-verification (no re-download).
- **Repository:** no code, APIs, or existing specs are affected; this change directory is the only repository artifact.
- **Risks carried into execution:** wrong-variant artifacts (SM-T585 LTE vs SM-T580 Wi-Fi — every artifact is codename-pinned to `gtaxlwifi`), interrupted Download Mode flashing, the repeated-session ODIN handshake quirk observed on the white unit (power-cycle between sessions), TWRP/stock-recovery replacement race (`--no-reboot` + immediate TWRP boot), the MindTheGapps legacy-fstab bug (lowercase `system` symlink), the frozen displayed patch string (2025-03-05 vs the maintainer's 2026-06-10 claim), and Android 12L weight on 2 GB RAM (owner keep/rollback judgment against a recorded baseline, as in the 19.1 update change). Each is mitigated by a named task below.