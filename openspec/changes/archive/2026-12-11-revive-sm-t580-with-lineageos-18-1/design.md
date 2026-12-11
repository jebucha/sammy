# Design

## Context

See `proposal.md` for motivation. Current state, verified on the device over ADB on 2026-12-11:

- SM-T580 (`gtaxlwifi`), Exynos 7870 (`samsungexynos7870`), 2 GB RAM (the 2/3 GB variants of this model exist; this unit reports `MemTotal: 1991204 kB`), 1200x1920 display, ~11 GB usable `/data` (5.0 GB used).
- Stock Android 8.1.0, build/bootloader `T580UES5CTL1` (bootloader revision 5), CSC XAR (USA), `user` build, SELinux enforcing, security patch 2019-03-01.
- `ro.oem_unlock_supported=1`, `sys.oem_unlock_allowed=1` (OEM unlocking toggle already enabled), `ro.boot.warranty_bit=0` / `ro.warranty_bit=0` (Knox intact), legacy partition layout (separate `SYSTEM`/`RECOVERY` partitions; no `super`/`vbmeta`).
- USB debugging enabled and ADB-authorized from the Pop!_OS host (adb/fastboot 34.0.5). No Download-Mode flashing tool (Heimdall/samloader-rs) is installed on the host yet. OEM unlocking, Download Mode, and custom-recovery flashing have not been attempted.

## Goals / Non-Goals

**Goals:**

- Boot a working LineageOS 18.1 (Android 11) + minimal MindTheGapps 11 system on this unit, verified against an explicit functional checklist (Wi-Fi, sleep/wake, camera, Bluetooth, H.264 video, charging, ADB).
- Preserve a tested rollback path to stock `T580UES5CTL1` firmware via Download Mode at every step.
- Keep the execution on the existing Linux host; no Windows/Odin dependency.

**Non-Goals:**

- Root/Magisk (explicit owner decision: out of scope for this change).
- LineageOS 19.1 (discontinued March 2025), 20/21, or the mainline-kernel LineageOS 24 build, and the partition repartitioning the latter requires.
- Preserving app data across the mandatory unlock wipe (only `/sdcard` contents are backed up and restored manually).
- Any repository code changes (see proposal Capabilities opt-out).

## Decisions

### D1: LineageOS 18.1 (Android 11) over newer unofficial builds

- **Chosen:** `lineage-18.1-20240218-UNOFFICIAL-gtaxlwifi.zip` (final build of the android-hilfe.de maintainer `h0sch180`'s monthly 18.1 series; 2024-02-05 patch level), flashed onto the legacy partition layout with the official TWRP build for gtaxlwifi from twrp.me.
- **Substitution during execution (2026-12-11, owner-approved):** the originally pinned `lineage-18.1-20221025-UNOFFICIAL-gtaxlwifi.zip` (XDA thread 4274293) became unobtainable — the maintainer's XDA account was deleted and every Google Drive link in the thread (and its archived copies) returns 404; no mirror was found on AndroidFileHost (which hosts only an older 20220119 build from a different uploader), the LineageOS Build Archive (no gtaxlwifi at all), or the Wayback Machine (Drive binaries are not archived). The owner approved switching to the android-hilfe.de thread 998072 series ("[ROM][SM-T580][UNOFFICIAL] LineageOS 18.1 | Android 11 | monatliche Updates", maintainer `h0sch180`, thread updated 2026-02-08, builds 20220130–20240218 hosted on OneDrive, positive user reports in-thread). Rationale: same Android 11/18.1 target and legacy partition layout as decided here; the final build of a series maintained monthly for two years is the most mature 18.1 artifact available; its 2024-02-05 patch level is 16 months newer than the original pin's. Verified at download: device assert accepts `gtaxlwifi`, `post-sdk-level=30`, `post-security-patch-level=2024-02-05`, `pre-device=gtaxlwifi,gtaxllte`, block-based legacy layout (`system.new.dat.br` -> `by-name/SYSTEM`, `boot.img` -> `by-name/BOOT`, no `super`/`vbmeta`).
- **Why:** It is the most extensively used build for this device, needs no partition-table conversion, runs a Samsung-kernel lineage with the lightest runtime of the candidates on 2 GB RAM, and is a frozen target — the artifact does not change under us during execution.
- **Alternatives rejected:**
  - LineageOS 19.1 (Android 12L) unofficial: the same maintainer's newer thread, but discontinued since March 2025 (final builds 20250312, archived on XDA); less extensively used on this device than 18.1, with a heavier runtime expected on 2 GB RAM. Its final builds carry a newer security-patch tail than 18.1's 2022-10 level — the one point in its favor, recorded for transparency; revisit only if 18.1 proves unusable.
  - LineageOS 20/21 (Android 13/14) unofficial: more modern and still maintained (2025 builds), but heavier on 2 GB RAM and a moving target; the owner's stated priority was the safest usable outcome on a spare tablet.
  - LineageOS 24 (Android 17, mainline kernel 7.3, Panfrost/libcamera): claims enforced SELinux and full hardware function, but is a single-author AI-assisted port requiring one-time repartitioning to a `super`/`vbmeta` layout, is tested only on the author's unit, and Android 17 on Cortex-A53/2 GB is expected to be sluggish. Revisit only as a separate experiment after 18.1 is proven.
  - Rooted stock 8.1: leaves a 2019-patch, end-of-life OS; root is out of scope regardless.

### D2: TWRP route over Magisk-patched stock boot image

- **Chosen:** Flash TWRP to the RECOVERY partition, boot it immediately, format data, sideload ROM + GApps in one TWRP session, and back up EFS from TWRP.
- **Why:** One Download-Mode flash installs recovery, ROM, and GApps; TWRP provides the EFS backup used for rollback insurance and a recovery-side `adb sideload` path that does not depend on storage encryption created by stock Android 8.1.
- **Alternatives rejected:** Patched-stock-boot only makes sense for the rejected root-stock route and cannot install a ROM. The Android 17 build's LineageOS-Recovery route is inseparable from its repartitioning (D1).

### D3: Linux Download-Mode flashing with samloader-rs, Heimdall as fallback

- **Chosen:** Primary tool `samloader-rs` (the tool the LineageOS wiki uses for Samsung devices; pure-Rust Linux binary with `fix-usb` udev rules). Fallback `heimdall-flash` from the distro. Odin only if a Windows machine becomes available.
- **Why:** Odin is Windows-only and this host is Pop!_OS. samloader-rs flashes named partitions (e.g. RECOVERY) directly and downloads exact stock firmware for rollback; Heimdall is the long-standing Linux alternative but has a history of PIT/session quirks on Samsung devices.
- **Open validation:** whichever tool first succeeds against this unit's Download Mode in the execution phase becomes the recorded tool; both are functionally interchangeable for the single-partition RECOVERY flash, so this does not change the approach or task breakdown.

### D4: `adb sideload` as the transfer mechanism

- **Chosen:** Push/sideload ROM and GApps zips over ADB from TWRP (`Apply update -> Apply from ADB` / "Enable ADB"), and back up `/sdcard/` with `adb pull` beforehand.
- **Why:** Avoids dependence on microSD handling in TWRP for this device (64 GB cards misbehave in some TWRP builds on gtaxlwifi while working in LineageOS) and on stock-encrypted `/data` before formatting.
- **Alternative rejected:** microSD transfer — retained only as a fallback if sideload fails.

### D5: Minimal MindTheGapps included, flashed before first boot

- **Chosen:** MindTheGapps 11.0 arm64 (minimal LineageOS-recommended GApps), flashed in the same TWRP session immediately after the ROM and before first boot (owner decision: GApps yes).
- **Why:** Play Store/services availability is part of "usable" for this tablet; the minimal package limits the Play-services memory footprint on 2 GB RAM versus full/nano alternatives from other packagers.
- **Alternatives rejected:** No-GApps/MicroG (fastest, but no Play Store — owner chose otherwise) and full GApps bundles (memory cost disproportionate on this unit).

### D6: Data and identity protection before any irreversible step

- **Chosen:** (1) `adb pull` of `/sdcard/` to the host before unlocking (size baseline via `du -sb /sdcard/`; a bare `/sdcard` is a symlink reporting 0); (2) EFS partition backup (20 MiB image, size-verified) from TWRP once installed, kept on the host; (3) Format Data in TWRP rather than a plain wipe, so the stock Android 8.1 encryption metadata cannot lock the new system out of `/data`.
- **Why:** Bootloader unlock wipes userdata by design; EFS holds per-unit Wi-Fi/Bluetooth identities that no firmware download can restore. Format Data is the documented clean-install requirement when moving from stock encryption to LineageOS on this device family.
- **Alternatives rejected:** Relying on cloud/Google backup (a Google account *is* registered on stock, but the sandbox apps present would not restore cleanly; the account is removed before the wipe per task 1.3 so FRP cannot lock the device afterward); `HOME_CSC` data preservation on rollback (moot: the unlock wipe has already occurred by the time rollback could be needed).

## Risks / Trade-offs

- [Wrong-variant artifacts brick or soft-brick the tablet: SM-T585 (LTE) files are not interchangeable with SM-T580 (Wi-Fi)] -> Pin every artifact by codename `gtaxlwifi` and build `T580UES5CTL1` (XAR) in tasks; verify zip metadata/device assert before sideload; Download Mode + stock firmware is the recovery path.
- [Interrupted cable/Download-Mode session during the RECOVERY flash] -> Battery above 50%, proven data cable (MTP/ADB already work over it), no hub passthrough assumptions; re-flash is idempotent.
- [Stock recovery overwrites TWRP on first non-TWRP boot (`init.svc.flash_recovery`), making TWRP appear to vanish] -> Use `--no-reboot` so the device stays in Download Mode after the flash, boot TWRP immediately from that session (Vol Up + Home + Power), and accept TWRP's first-boot "allow system modifications" prompt, per maintainer instructions.
- [Knox e-fuse trip is irreversible; rollback restores firmware but not warranty/Samsung Pay/Secure Folder] -> Accepted explicitly in the proposal for this unused spare unit; recorded before execution, never discovered after.
- [A Google account left registered through the wipe triggers Factory Reset Protection and blocks first boot] -> Remove all accounts after the `/sdcard` backup and verify none remain over ADB before OEM unlock (task 1.3); stock has one registered `com.google` account and `ro.frp.pst=/dev/block/persistent`.
- [Frozen 2022-10 security patch level; apps with minimum-SDK/Android-version floors will increasingly fail over time] -> Accepted trade-off for the safest build; documented in the proposal. Users should treat the tablet as a no-sensitive-accounts device.
- [Play Integrity / banking apps will not pass on an unlocked custom-ROM system] -> No banking/sensitive accounts on this tablet; a further reason P1 accounts stay on the owner's primary devices.
- [Third-party artifacts are external downloads] -> Download only from the linked XDA thread/official TWRP mirror, verify published hashes where provided and compute/record a local SHA-256 plus source URL where no published hash exists (notably TWRP), and keep the verified files with the EFS backup on the host.

## Migration Plan

Execution order (each step gated on the previous one's verification; the task list is authoritative):

1. Back up `/sdcard` to the host and confirm the copy; remove the registered Google account and verify none remain over ADB (task 1.3); confirm battery > 50%.
2. On the tablet, confirm OEM unlocking is enabled in Developer options (enable it there if not already); verify `sys.oem_unlock_allowed=1` over ADB before proceeding.
3. Enter Download Mode; flash TWRP to RECOVERY with the selected Linux tool using `--no-reboot` so the device stays in Download Mode; boot TWRP immediately from that session.
4. In TWRP: back up EFS to the host (size-verified), then Format Data and wipe system/data/cache/dalvik as required for clean install, then `adb sideload` the LineageOS zip followed by MindTheGapps in the same session (EFS backup precedes Format Data, per D6 and tasks 4.2–4.3).
5. Reboot to system, complete setup, and run the verification checklist (Wi-Fi, sleep/wake, camera, Bluetooth, H.264 playback at 720p, charging, ADB shell). VP9/AV1 high-resolution playback is expected to be slow on any build (no hardware decoder) and is not a failure criterion.
6. **Rollback (any point):** Download Mode -> flash full stock `T580UES5CTL1` firmware (BL/AP/CSC) with the same tool -> factory data reset if prompted -> stock system boots with Developer options reset. Knox warranty bit remains 1; this is expected and documented. The stock firmware kit is staged host-side in task 2.3 before any irreversible step.

## Test Strategy

This change carries no delta specs (`.openspec.yaml` sets `skip_specs: true`; see the proposal's Capabilities opt-out), so there are no spec scenarios with automated Test Requirement blocks. Verification is manual, on-device, and recorded in the host backup notes:

- **Observer/runner:** the Pop!_OS host over ADB (`adb shell getprop`, `dumpsys battery`, `df`) plus direct interaction with the tablet for the functional checklist.
- **Step gates:** each Migration Plan step is gated on the previous step's verification — baseline props match (task 1.1), no `com.google` accounts remain (1.3), OEM-unlock prop `sys.oem_unlock_allowed=1` (3.1), flashing-tool success with the device still in Download Mode after `--no-reboot` (3.3), TWRP UI present rather than stock recovery (4.1), EFS image exactly 20971520 bytes (4.2), `Install completed with status 0.` for ROM and GApps (4.4–4.5), `sys.boot_completed=1` and Android 11 / LineageOS 18.1 in Settings (5.1).
- **Functional checklist (task 5.2):** Wi-Fi association, sleep/wake, camera photo capture, Bluetooth scan/pair, 720p H.264 playback, charging, ADB shell responsiveness — every item recorded pass/fail. VP9/AV1 high-resolution playback is expected slow (no hardware decoder) and is not a failure criterion.
- **Rollback as the regression path:** the Download-Mode stock-firmware flash (Migration Plan step 6) is the escape hatch if any post-flash verification fails; its kit is staged in task 2.3.

## Open Questions

- ~~Exact TWRP version for gtaxlwifi is pinned from twrp.me at execution time~~ — **Resolved 2026-12-11:** official TWRP `3.7.0_9-0` pinned; downloaded from dl.twrp.me (server requires the info page as `Referer`), verified against its published md5 and sha256; local values recorded in the host backup notes.
- ~~Which Linux flashing tool (samloader-rs vs Heimdall) proves reliable against this unit~~ — **Partially resolved 2026-12-11:** `samloader-rs` v2.2.0 installed and verified on the host (Heimdall fallback retained); first actual Download-Mode session (task 3.2) remains the validation point. Note: `samloader fix-usb` needs root and has not been run; the distro `51-android.rules` already covers Samsung ADB/fastboot products.
