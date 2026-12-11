# Proposal

## Why

The Samsung SM-T580 (Galaxy Tab A 10.1 2016, Wi-Fi, `gtaxlwifi`) in this workspace is an unused spare tablet still on its final stock firmware, Android 8.1.0 (`T580UES5CTL1`, security patch 2019-03-01). Stock Android 8.1 no longer receives updates and increasingly cannot run current apps. The owner wants a usable, modern-enough Android on the tablet with the lowest-risk flashing path available for this device.

## What Changes

- Replace the stock Android 8.1.0 system with **LineageOS 18.1 (Android 11)**, keeping a minimal Google Apps set (**MindTheGapps 11.0, arm64**) for application availability. Pinned build: `lineage-18.1-20240218-UNOFFICIAL-gtaxlwifi.zip` (security patch 2024-02-05) by the android-hilfe.de maintainer `h0sch180` — the final build of his monthly 18.1 series for `gtaxlwifi`. (Original pin `lineage-18.1-20221025-UNOFFICIAL-gtaxlwifi.zip` from the XDA thread became unobtainable during execution — the maintainer's XDA/Google Drive account was deleted and no mirror exists; the owner approved this substitution on 2026-12-11. See design.md D1.)
- Install the **official TWRP recovery** for `gtaxlwifi` from twrp.me (version pinned at execution time; a locally computed SHA-256 and the source URL are recorded in the host backup notes) in place of stock recovery, used to format data and sideload the ROM and GApps.
- **BREAKING:** Unlocking the bootloader wipes all userdata. A full pre-flash backup of `/sdcard/` and an EFS partition backup are prerequisites, not optional steps.
- **BREAKING:** Flashing a custom recovery/ROM trips the Knox warranty e-fuse (`ro.boot.warranty_bit` 0 -> 1) irreversibly. Samsung Pay, Secure Folder, and Knox functionality are permanently lost, even after restoring stock firmware. This is accepted because the tablet is an unused spare.
- Root/Magisk is **out of scope** for this change (explicit owner decision). No patched boot image is flashed.
- Stock firmware (`T580UES5CTL1`, CSC XAR) remains the documented rollback path via Download Mode, restoring the factory system (Knox state unchanged).

Explicitly out of scope:

- LineageOS 19.1 (Android 12L, discontinued March 2025), LineageOS 20/21 (Android 13/14), and LineageOS 24 (Android 17, mainline-kernel) builds — rejected for this execution on maturity/performance grounds for the 2 GB RAM unit.
- Rooting (Magisk/SuperSU/one-click tools), stock-ROM retention, and partition-table repartitioning (`super`/`vbmeta` conversion required by the Android 17 build).

## Capabilities

### New Capabilities

- None. This change replaces the operating system on an external device; it introduces no durable software capability in this repository.

### Modified Capabilities

- None. There are no existing specs in this repository (`openspec list --specs` is empty) and no repository code behavior changes.

This change explicitly opts out of delta specs: `.openspec.yaml` sets `skip_specs: true` because no spec-level behavior of any system in this repository changes. Device acceptance criteria (boot, Wi-Fi, sleep/wake, camera, Bluetooth, video, charging, ADB) are recorded as verification tasks in `tasks.md` rather than as invented requirements.

## Impact

- **Device:** SM-T580 (`gtaxlwifi`, Exynos 7870, 2 GB RAM, serial `5203442eece1a39d`) — bootloader unlocked, stock recovery replaced by TWRP, LineageOS 18.1 + MindTheGapps installed, data wiped at unlock/format.
- **Host (Pop!_OS):** ADB/fastboot already installed (34.0.5). A Download-Mode flashing tool for Linux (Heimdall or samloader-rs) plus its udev rules are added at execution time; Odin (Windows-only) is not required.
- **External artifacts (downloaded and hash-verified at execution):** LineageOS 18.1 gtaxlwifi zip, MindTheGapps 11.0 arm64, official TWRP image for gtaxlwifi, and stock `T580UES5CTL1` firmware retained for rollback.
- **Repository:** no code, APIs, or existing specs are affected; this change directory is the only repository artifact.
- **Risks carried into execution:** wrong-variant artifacts (SM-T585 LTE vs SM-T580 Wi-Fi), interrupted Download Mode flashing, TWRP/mass-storage quirks (prefer `adb sideload` over microSD), and frozen 2022 security patch level. Each is mitigated by a named task below.
