# Design

## Context

See `proposal.md` for motivation. Current state, verified over ADB on 2026-12-11:

- SM-T580 (`gtaxlwifi`, Exynos 7870, 2 GB RAM) running LineageOS `18.1-20240218-UNOFFICIAL-gtaxlwifi`, Android 11 (SDK 30), displayed security patch `2024-02-05`; bootloader unlocked, Knox warranty bit already `1` (accepted in the previous change).
- TWRP `3.7.0_9-0` on RECOVERY; `/sdcard` is 10,660 KiB, `/data` uses 3.2 GB of 11 GB, 11 third-party packages are installed, one Google account is registered, battery 100%, USB debugging authorized.
- Host backup root `/home/john/backups/sm-t580-20261211/` already holds the verified 18.1 ROM, MindTheGapps 11.0, TWRP image, EFS image (20,971,520 B), and stock `T580UES5CTL1` firmware. No new host flashing tool is needed.
- Candidate 19.1 artifact: `lineage-19.1-20260802-UNOFFICIAL-gtaxlwifi.zip` from h0sch180's android-hilfe.de thread 1085650, OneDrive link, **687,061,310 bytes**. Range probes verified: `post-sdk-level=32`, `post-security-patch-level=2025-03-05`, `pre-device=gtaxlwifi`, `ota-type=BLOCK`, `post-build-incremental=eng.root.20260801.223448`; zip entries include `system.new.dat.br`, `boot.img`, `recovery.img`, and `system.transfer.list`, with **no `super`/`vbmeta`**. `system.transfer.list` declares 418,339 blocks (4,096 B each) = **1,713,516,544 B** system image, which fits the 3,023,760 KiB SYSTEM partition with about 1.29 GiB free before GApps.
- Fallback 19.1 artifact: `lineage-19.1-20250528-UNOFFICIAL-gtaxlwifi.zip`, 669,900,169 bytes, patch string `2025-05-05`, same thread, verified downloadable.
- Candidate GApps: **MindTheGapps 12.1.0 arm64 20231025** from its official GitHub release, 241,348,063 bytes. Its `update-binary` was inspected: `find_block "system"` falls back to `/dev/block/bootdevice/by-name/system`, which does not exist in TWRP's devtmpfs (TWRP exposes uppercase `SYSTEM` only), so the install aborts with `Could not mount /mnt/system!` unless the lowercase symlink fix from the 18.1 install is applied. The package checks `ro.build.version.sdk=32`, copies into `system/product` and `system/system_ext`, and has a low-space fallback that removes Velvet, TTS, Markup, talkback, GoogleRestore, and SetupWizard.
- Maintenance context: the 19.1 thread is marked **EOL**; the maintainer no longer owns a T580 and calls the 20260802 build a final security refresh. Two users report it running; one reports unlock/launcher trouble after a dirty update. This is why the plan uses a clean install and keeps a 20250528 fallback.

## Goals / Non-Goals

**Goals:**

- Boot a working LineageOS 19.1 (Android 12L) + MindTheGapps 12.1 system on this unit, verified against the same functional checklist used for 18.1 plus Play Store/GApps.
- Reuse TWRP 3.7.0_9-0 and the legacy partition layout; no bootloader unlock, Download Mode, or recovery reflash in the planned path (task 3.1 retains an emergency Download Mode TWRP reflash only if stock recovery appears instead of TWRP).
- Preserve a tested rollback to the retained 18.1 ROM and the existing EFS/stock-firmware fallbacks.
- Record the displayed patch string and the maintainer's patch claim accurately rather than overstating the security level.

**Non-Goals:**

- Dirty/data-preserving upgrade from 18.1 to 19.1.
- Preserving app data across the clean install (only `/sdcard` is backed up and restored manually).
- LineageOS 20/21/24, repartitioning (`super`/`vbmeta`), root/Magisk, or returning to stock firmware.
- Any repository code changes (see the proposal's `skip_specs: true` opt-out).

## Decisions

### D1: Pin 20260802 over 20250528 and the XDA 19.1 builds

- **Chosen:** `lineage-19.1-20260802-UNOFFICIAL-gtaxlwifi.zip` (h0sch180's final 19.1 refresh; maintainer states patches through 2026-06-10). Fallback only if boot or the verification checklist fails: `lineage-19.1-20250528-UNOFFICIAL-gtaxlwifi.zip`.
- **Why:** It is from the same maintainer and source family as the installed 18.1 build, uses the proven legacy block layout, is the newest available 19.1 artifact, and its OneDrive link is live. h0sch180's builds are stock Lineage without framework modifications, unlike the XDA/K9100ii builds.
- **Alternatives rejected:** 20250528 (older patch tail; retained as fallback), XDA 19.1 `20250312` (different builder, framework modifications, older patches, and the maintainer's account/download links were deleted), LineageOS 20/21/24 (heavier or require repartitioning; out of scope).

### D2: Clean install over a dirty upgrade

- **Chosen:** Pull `/sdcard` over ADB from the running 18.1, boot TWRP, Format Data, wipe system/cache/dalvik, sideload the 19.1 ROM, then sideload MindTheGapps 12.1 in the same session, then reboot.
- **Why:** Moving from Android 11 to 12L across a GApps boundary is not a normal monthly update. `addon.d` would carry GApps 11 into the new system, and the maintainer's "Update Installation" path does not address GApps. At least one user reported unlock/launcher crashes after a dirty update. The data cost is low: ~10.4 MiB on `/sdcard` and 11 third-party packages.
- **Alternatives rejected:** Maintainer's update path (flash ROM only) and a dirty flash with GApps replacement — less deterministic and harder to verify; a full TWRP data backup for rollback — unnecessary because rollback is a clean 18.1 reflash.

### D3: Reuse TWRP 3.7.0_9-0; no Download Mode

- **Chosen:** Use the installed official TWRP 3.7.0_9-0. The 19.1 thread requires TWRP 3.5.1 or newer. The 19.1 zip contains `recovery.img` but its `updater-script` only writes `SYSTEM` and `BOOT`, so TWRP survives.
- **Why:** TWRP is already proven on this unit; reflashing recovery would add a Download Mode/samloader step and risk for no benefit.
- **Alternatives rejected:** Updating or replacing TWRP via samloader before the flash; using K9100ii's TWRP builds (not required by the chosen ROM).

### D4: MindTheGapps 12.1.0 arm64 with the proactive lowercase-system symlink

- **Chosen:** MindTheGapps 12.1.0 arm64 `20231025_200924`. Immediately before the GApps sideload, create the devtmpfs symlink `/dev/block/bootdevice/by-name/system -> /dev/block/platform/13540000.dwmmc0/by-name/SYSTEM` over TWRP ADB. Verify the MTG installer prints `mnt/system mounted`, does not report "Low resource device detected", and finishes with `Done!` / RC=0.
- **Why:** MTG 12.1 is official, minimal, and its release signing cert can be verified. Its `find_block "system"` has the same TWRP legacy-fstab failure as the 18.1 install; the lowercase symlink is the script's own fallback path and worked for MTG 11. The free space (~1.29 GiB before GApps) is sufficient for the ~0.57 GB package, so the low-space removal of optional apps should not trigger.
- **Alternatives rejected:** h0sch180's OpenGApps nano 12L MOD (2022 package from the maintainer's OneDrive; no published hash; kept as the fallback if MTG 12.1 fails), no GApps (owner wants Play Store), full/heavy GApps (2 GB RAM).

### D5: Backup and rollback strategy

- **Chosen:** Create a new dated backup directory, pull `/sdcard/` fresh, record `/sdcard` file/directory counts and regular-file byte total (`du -sk` only as a rough cross-check — toybox `du` lacks apparent-size), and `pm list packages -3`; remove the Google account before wiping; keep the 18.1 ROM, MTG 11 zip, TWRP image, EFS image, and stock firmware in the existing backup root. Rollback is a clean TWRP reflash of 18.1 + MTG 11, followed by `/sdcard` restore and app reinstall.
- **Why:** The update involves no irreversible hardware step, and the 18.1 rollback path is already proven. EFS is already backed up and unchanged by ROM flashes; the stock firmware remains the ultimate fallback.
- **Alternatives rejected:** TWRP data backup (encryption/space, and app data would not restore cleanly onto 19.1), cloud restore as the sole backup.

### D6: Security-patch verification and acceptance

- **Chosen:** Record `ro.build.version.security_patch` on 19.1 (expected `2025-03-05`) and separately record the maintainer's 2026-06-10 patch claim. Do not treat the displayed string as a failure. Verify the build identifier `20260802`/SDK 32/device `gtaxlwifi`, the 7-item functional checklist, and Play Store operation. Judge performance by comparing the same interactions (launcher, Settings, app launch, `MemAvailable`) against the 18.1 baseline snapshot recorded before the flash (task 1.1); the keep/rollback decision is an explicit owner judgment recorded with that comparison evidence, and the device is rolled back if judged unusable relative to the baseline.
- **Why:** The maintainer explicitly stated the build string is frozen at 2025-03-05 while patches through 2026-06-10 are included. The actual patch set cannot be independently verified from the zip metadata, so the claim must be recorded as trust-based.
- **Alternatives rejected:** Rejecting the build solely on the displayed string; claiming the displayed string will show 2026-06.

## Risks / Trade-offs

- [20260802 is untested by the maintainer (no T580) and is an EOL final refresh; one user reported unlock/launcher trouble after an update] -> Clean install, verify thoroughly; keep 20250528 and 18.1 rollback artifacts. If an unlock/launcher loop persists, reflash 20250528 or 18.1.
- [Displayed patch string remains 2025-03-05 while the maintainer claims 2026-06-10] -> Record both values in the notes; treat the maintainer claim as trust-based; keep no sensitive/banking accounts on the tablet.
- [Android 12L is heavier on 2 GB RAM] -> Clean install, minimal GApps, no heavy apps; acceptance is an owner keep/rollback judgment against the recorded 18.1 baseline (D6); roll back if judged unusable.
- [MindTheGapps 12.1 aborts with `Could not mount /mnt/system!`] -> Create the lowercase `system` symlink proactively; verify the mount line in the install log; fall back to OpenGApps nano 12L MOD if needed.
- [ROM/GApps do not fit the SYSTEM partition] -> Verified system image 1.71 GB + MTG ~0.57 GB against 2.88 GiB total; watch the MTG low-space message; if triggered, remove optional GApps or fall back.
- [OneDrive dependency and no published ROM hash] -> Download the artifact now, verify zip integrity/metadata, compute and record a local SHA-256; keep the 20250528 fallback link and both files.
- [Data loss on Format Data] -> Fresh `/sdcard` backup + app list; confirm the pull before wiping; restore after first boot.
- [Android 12L taskbar/keyboard overlap reported by users] -> Known cosmetic quirk, not a failure; a third-party keyboard is the documented workaround if it bothers the owner.
- [Knox/Play Integrity already tripped; no banking apps] -> No change from 18.1; document and keep the tablet free of sensitive accounts.

## Migration Plan

Execution order (each step gated on the previous verification; `tasks.md` is authoritative):

1. **Pre-flight:** verify the 18.1 baseline (build, TWRP, battery >50%, `/sdcard` size) over ADB; pull `/sdcard/` to a new dated backup directory; record `pm list packages -3`; remove the Google account and verify none remain.
2. **Artifacts:** download the 19.1 20260802 zip and MTG 12.1 from their sources; verify zip integrity, metadata (`gtaxlwifi`, SDK 32, legacy layout, no `super`/`vbmeta`), and the MTG signing cert; compute local SHA-256 values and record them; confirm the 18.1 rollback artifacts and 20250528 fallback are present.
3. **Flash:** boot TWRP and verify 3.7.0_9-0; Format Data (type `yes`) and wipe System/Cache/Dalvik; sideload the 19.1 ROM and verify status 0; create the lowercase `system` symlink; sideload MTG 12.1 and verify status 0 with no low-space fallback; reboot.
4. **Verify:** `sys.boot_completed=1`, Android 12/LineageOS 19.1, build `20260802`, SDK 32; run the 7-item checklist (Wi-Fi, sleep/wake, camera, Bluetooth, 720p H.264, charging, ADB); verify Play Store and GApps; record the patch-string caveat and a performance judgment.
5. **Restore:** copy selected `/sdcard` files back, sign in to Google, reinstall the recorded third-party apps, and verify they open.
6. **Rollback (any point):** boot TWRP, Format Data and wipe system/cache/dalvik, sideload the retained 18.1 ROM, create the lowercase `system` symlink (same step as Flash step 3 — MTG 11 aborts with `Could not mount /mnt/system!` without it, proven in the 18.1 install), sideload MTG 11, reboot, and restore `/sdcard`/apps. The stock firmware kit remains the ultimate fallback via Download Mode but is not needed for this change.

## Test Strategy

This change carries no delta specs (`.openspec.yaml` sets `skip_specs: true`), so verification is manual, on-device, and recorded in the host notes:

- **Observer/runner:** the Pop!_OS host over ADB (`getprop`, `dumpsys battery`, `df`, logcat) plus direct tablet interaction.
- **Step gates:** 18.1 baseline matches; backup size/file count matches; ROM metadata says `gtaxlwifi`/SDK 32/legacy; TWRP version 3.7.0_9-0; Format Data yields an empty `/data`; ROM install status 0; MTG `mnt/system mounted` + `Done!` + no low-space removal; `sys.boot_completed=1`; build `20260802` and SDK 32; checklist pass/fail recorded; Play Store launches; performance judged acceptable.
- **Functional checklist:** Wi-Fi association, sleep/wake, camera photo capture, Bluetooth scan (pair only if a peer is available), 720p H.264 playback, charging, ADB shell responsiveness; plus Play Store/GApps presence.
- **Patch caveat:** record displayed `2025-03-05` and the maintainer's `2026-06-10` claim side by side.
- **Rollback as the regression path:** the 18.1 clean reflash in Migration Plan step 6 is the escape hatch if 19.1 fails to boot or is unusable; the 20250528 19.1 build is the intermediate fallback.

## Open Questions

- None blocking. The actual patch set beyond the maintainer's 2026-06-10 claim cannot be independently verified from the artifact; it is recorded as a caveat rather than treated as a hard acceptance criterion.
