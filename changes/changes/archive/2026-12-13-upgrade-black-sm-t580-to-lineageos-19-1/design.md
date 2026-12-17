# Design

## Context

See `proposal.md` for motivation. Current state, verified over ADB on 2026-12-13 on the black unit (serial `52038eabb840a3dd`):

- SM-T580 (`gtaxlwifi`, Exynos 7870, 2 GB RAM), stock Android 8.1.0, build/bootloader `T580UES5CTL1` (same firmware version the white unit shipped with), SDK 27, security patch 2019-03-01, SELinux enforcing.
- `ro.oem_unlock_supported=1`, `sys.oem_unlock_allowed=1` (OEM unlocking toggle already enabled); `ro.boot.warranty_bit=0` / `ro.warranty_bit=0` (Knox intact — this is the unit's first flash); legacy partition layout (separate `SYSTEM`/`RECOVERY`; no `super`/`vbmeta`); `ro.frp.pst=/dev/block/persistent`.
- Battery 100% (USB powered); `/data` 6.1 GB used of 11 GB; `/sdcard` holds 61 files / 185 directories, ~25 MB total (20 MB of it app-generated data under `Android/`, the rest empty directories). Four third-party packages installed (Reddit, Spotify, Samsung OneConnect, a puzzle game). **No Google account is registered** (the only account is a Reddit one) — the FRP gate is satisfied with no account-removal step needed, but the check is retained as a gate.
- Host: ADB/fastboot 34.0.5; `samloader-rs` v2.2.0 at `~/.local/bin/samloader` with the `60-samloader.rules` udev rule (both installed for the white unit's work and re-verified present on 2026-12-13).
- Host backup root `/home/john/backups/sm-t580-20261211/` already holds the hash-verified artifacts the white unit's work produced: `lineage-19.1-20260802-UNOFFICIAL-gtaxlwifi.zip` (687,061,310 B) and `MindTheGapps-12.1.0-arm64-20231025_200924.zip` (241,348,063 B) in `lineage-19.1-20261211/`; `lineage-18.1-20240218-UNOFFICIAL-gtaxlwifi.zip`, `MindTheGapps-11.0.0-arm64-20230922_081122.zip`, and `twrp-3.7.0_9-0-gtaxlwifi.img` (with published md5/sha256) in `artifacts/`; the stock `T580UES5CTL1` firmware kit (2.1 GB, BL/AP/CSC components) in `firmware-stock/`; and the white unit's EFS image in `efs/` (per-unit — **not** reusable for this device). Hashes for all of these are recorded in the two `NOTES.md` files at that root.
- Proven record: the white unit ran exactly these ROM + GApps artifacts successfully (build `20260802`, SDK 32, full functional checklist passed), and its as-built notes document the pitfalls this design carries forward: the repeated-session ODIN handshake failure (only a device-side power cycle clears it), the TWRP first-boot "Swipe to Allow Modifications" prompt, stock recovery's ability to replace TWRP on a first non-TWRP boot (`init.svc.flash_recovery`), and the MindTheGapps `find_block` legacy-fstab failure fixed by the lowercase `system` symlink.
- Unlock mechanism for this device family (confirmed by research 2026-12-13): Samsung does not use fastboot. With the OEM-unlock toggle enabled, the bootloader unlock is confirmed **from the Download Mode screen** (Vol Down + Home + Power, then Vol Up on the warning screen), and the unlock wipes userdata. The white unit's as-built notes do not record an explicit on-screen confirmation step, so this unit's Download Mode screen behavior is treated as an observation point during execution (task 3.2) rather than a known quantity.

## Goals / Non-Goals

**Goals:**

- Boot a working LineageOS 19.1 (Android 12L) + MindTheGapps 12.1 system on this unit, verified against the same functional checklist used for the white unit (Wi-Fi, sleep/wake, camera, Bluetooth, 720p H.264 video, charging, ADB) plus Play Store/GApps.
- Bring the black unit to parity with the white unit using the proven artifacts, tools, and procedures — minimizing new risk to zero-new-download reuse and hash re-verification.
- Preserve a staged rollback path at every step: 18.1 + MindTheGapps 11 reflash via TWRP (intermediate) and full stock `T580UES5CTL1` firmware via Download Mode (ultimate).
- Take a fresh, size-verified EFS backup from this unit before any wipe-adjacent step, and record the displayed security-patch string alongside the maintainer's claim without overstating either.

**Non-Goals:**

- An intermediate LineageOS 18.1 install (18.1 artifacts exist only as the rollback path).
- Dirty/data-preserving upgrade, app-data preservation across the wipe (only `/sdcard` is backed up and restored manually).
- LineageOS 20/21/24, `super`/`vbmeta` repartitioning, root/Magisk, or returning to stock as a goal.
- Any repository code changes (see the proposal's `skip_specs: true` opt-out).

## Decisions

### D1: Direct clean install to 19.1 — no intermediate 18.1

- **Chosen:** Flash TWRP, Format Data, sideload `lineage-19.1-20260802-UNOFFICIAL-gtaxlwifi.zip`, then MindTheGapps 12.1 in the same session, straight from stock 8.1.
- **Why:** The white unit's 18.1→19.1 sequence was historical, not technical — the revive change predated the 19.1 refresh being proven, and the update change was a separate owner decision. The 19.1 artifacts are now proven on this exact hardware model with the full checklist passed; the 19.1 zip is a complete legacy-layout ROM whose updater-script asserts only `gtaxlwifi` and writes SYSTEM and BOOT, so nothing in the flash sequence requires an 18.1 base. One flash session is strictly lower-risk than two, and the 18.1 + MTG 11 kit remains staged as the rollback path either way.
- **Alternatives rejected:** Replicating the white unit's two-step path (18.1 first) — doubles the irreversible-session work and the sideload surface for no benefit; the 18.1 target itself — frozen 2024-02 patch tail, superseded.

### D2: Stock-to-custom via Download Mode + samloader-rs + TWRP (the revive route)

- **Chosen:** The white unit's proven route: verify the OEM-unlock toggle over ADB, power off, enter Download Mode (Vol Down + Home + Power, Vol Up on the warning screen), confirm the unlock from the device screen (userdata wipe happens here — expected and gated), flash TWRP to RECOVERY with `samloader flash --partition RECOVERY /home/john/backups/sm-t580-20261211/artifacts/twrp-3.7.0_9-0-gtaxlwifi.img --no-reboot`, and boot TWRP immediately (Vol Up + Home + Power) without an intervening stock boot.
- **Why:** There is no other path from locked stock firmware to a custom ROM on this device: Samsung exposes no fastboot protocol, the stock recovery cannot sideload a third-party ROM zip reliably, and Download Mode is the only flashed-partition entry point. samloader-rs v2.2.0 is installed, udev-covered, and already succeeded on the sibling unit (`exit 0`, device stayed in Download Mode).
- **Alternatives rejected:** Heimdall (retained only as a fallback tool if samloader misbehaves on this unit; functionally interchangeable for a single-partition RECOVERY flash); Odin (Windows-only; no Windows host); a rooted-stock path (cannot install a ROM; root is out of scope).

### D3: Reuse the staged artifacts after hash re-verification — no re-download

- **Chosen:** Verify every reused artifact's SHA-256/md5 against the values recorded in the white unit's `NOTES.md` files at execution time (19.1 zip, MTG 12.1, TWRP image, 18.1 zip, MTG 11 zip, stock firmware kit), then use the files in place from `/home/john/backups/sm-t580-20261211/`. Record this unit's own backup directory, logs, and notes separately under a new dated root.
- **Why:** The 19.1 source is a OneDrive link with no published ROM hash (integrity of the downloaded copy was established locally on 2026-12-11), and the artifacts are byte-identical in purpose for this unit — same device codename, same legacy layout. Re-verifying hashes catches any post-download corruption at zero network cost; re-downloading adds failure modes (link decay, partial transfers) without adding assurance. The white unit's EFS image is explicitly excluded from reuse — EFS is per-unit.
- **Alternatives rejected:** Fresh downloads of every artifact (no assurance gain; OneDrive link fragility already documented); trusting files without re-hashing (weakens the chain of evidence the archived changes established).

### D4: Fresh EFS backup from this unit, before Format Data

- **Chosen:** In the first TWRP session, back up this unit's EFS partition to the host (`dd` of `/dev/block/platform/13540000.dwmmc0/by-name/EFS` over TWRP ADB, as in the white unit's run; this TWRP build has no `/dev/block/by-name/` symlinks) and verify the image is exactly 20,971,520 bytes, before any Format Data/wipe step.
- **Why:** EFS holds per-unit Wi-Fi/Bluetooth identities and radio calibration that no firmware download can restore; the unlock wipe and Format Data make it unrecoverable from the device afterwards. The white unit's EFS image is useless here (different unit).
- **Alternatives rejected:** Skipping the EFS backup because stock firmware "contains it" (it does not — EFS is written per-device at manufacture); backing up after the wipe (too late).

### D5: Format Data (not plain wipe) for the clean install

- **Chosen:** TWRP Format Data (type `yes`) followed by wipes of System, Cache, and Dalvik, then the ROM + GApps sideloads in the same session.
- **Why:** Stock Android 8.1 on this device family encrypts `/data` with metadata that a plain wipe leaves behind and can lock a new system out; Format Data removes it. This is the documented clean-install requirement for stock→LineageOS on gtaxl and was used successfully on the white unit from the identical stock baseline. The unlock itself already wipes userdata, so the additional cost is zero.
- **Alternatives rejected:** Plain wipe partitions only (encryption-metadata lockout risk); TWRP data backup/restore across the install (no value here — `/sdcard` pull + app reinstall covers everything worth keeping, and app data would not carry across the Android major version anyway).

### D6: MindTheGapps 12.1 with the proactive lowercase `system` symlink

- **Chosen:** Immediately before the GApps sideload, create the devtmpfs symlink `/dev/block/bootdevice/by-name/system -> /dev/block/platform/13540000.dwmmc0/by-name/SYSTEM` over TWRP ADB; verify the installer prints `mnt/system mounted`, finishes `Done!` with RC=0, and does not report "Low resource device detected".
- **Why:** MTG 12.1's `update-binary` resolves `find_block "system"` against a path TWRP's devtmpfs does not expose (uppercase `SYSTEM` only), so without the symlink the install aborts with `Could not mount /mnt/system!` — proven twice on the white unit (MTG 11 during the 18.1 install, MTG 12.1 during the 19.1 install). The symlink is the installer's own fallback path, created proactively this time instead of discovered by failure. Free space (~1.29 GiB after the 1.71 GB system image) exceeds the package's needs, so the low-space app-removal fallback should not trigger; its absence is a verification gate.
- **Alternatives rejected:** h0sch180's OpenGApps nano 12L MOD (`open_gapps-arm64-12L-nano-20220705-UNOFFICIAL_MOD.zip`, 237,895,797 B, source recorded in the white-unit notes §2.5; no published hash — retained as the named fallback if MTG 12.1 fails); no-GApps/microG (owner wants Play Store, consistent with both prior changes); full GApps bundles (memory cost on 2 GB RAM).

### D7: Acceptance — checklist, patch-string caveat, and owner keep/rollback judgment

- **Chosen:** Capture a performance baseline (`MemAvailable`, launcher/Settings/app-launch responsiveness) before the flash, then after first boot gate on `sys.boot_completed=1`, Android 12 (SDK 32), build identifier `20260802`/`gtaxlwifi`; record `ro.build.version.security_patch` (expected `2025-03-05`) next to the maintainer's 2026-06-10 patch claim as two separate values; run the 7-item functional checklist; and record the owner's explicit keep/rollback judgment against the baseline, mirroring the 19.1 update change. Sign in and verify Play Store/GApps only after a keep decision; if that verification fails, execute the tier-1 or 20250528 fallback rollback before restore. The displayed patch string is recorded, not treated as a failure criterion; the maintainer's claim is trust-based and labeled as such.
- **Why:** The actual patch set beyond the maintainer's claim cannot be independently verified from the zip metadata, and Android 12L's weight on 2 GB RAM is a genuine judgment call that only the owner can make with side-by-side evidence. Both facts were handled exactly this way for the white unit and produced a clean accept.
- **Alternatives rejected:** Treating the displayed 2025-03-05 string as a failure (misreads the maintainer's frozen build string); skipping the performance judgment (12L-on-2GB regressions would go unmeasured); installing banking/sensitive accounts during verification (excluded — no-sensitive-accounts policy from both prior changes).

### D8: Backup layout and rollback strategy

- **Chosen:** New dated backup root for this unit (`BACKUP_DIR=/home/john/backups/sm-t580-black-$(date +%Y%m%d)`, created with mode 700 and `umask 077` for pulls) holding: the `/sdcard` pull with count/byte verification, this unit's EFS image (mode 600), the third-party package list, all execution logs, and as-built notes referencing the shared artifact paths. Rollback tiers, all staged before the irreversible step: (1) TWRP clean reflash of 18.1 + MTG 11 (with the D6 symlink step, which MTG 11 also requires); (2) Download Mode flash of the full stock `T580UES5CTL1` kit — extract the `BL_...tar.md5`, `AP_..._meta.tar.md5`, and `CSC_XAR_...tar.md5` members from the staged zip and use `CSC` (full wipe), not `HOME_CSC`, with `samloader flash` using the extracted BL, AP, and CSC paths; (3) the 20250528 fallback build if 20260802 specifically fails boot/checklist (link recorded, downloaded only if needed).
- **Why:** Keeps this unit's evidence trail separate from the white unit's while reusing the shared artifacts read-only; every tier was proven or staged by the prior changes, and tier 2 requires no new downloads because the stock firmware kit is already on the host.
- **Alternatives rejected:** A TWRP full-data backup for rollback (encryption/space cost; app data would not restore onto 19.1); cloud-only backup (same objections as the prior changes).

## Risks / Trade-offs

- [Wrong-variant artifacts brick or soft-brick the unit (SM-T585/LTE or SM-P580 files are not interchangeable with SM-T580 Wi-Fi)] -> Every artifact is codename-pinned to `gtaxlwifi` and was verified as such on 2026-12-11 for the white unit; re-verify the device assert in the 19.1 updater-script during task 2.1; Download Mode + stock firmware (tier 2) is the recovery path.
- [Unlock/Format Data destroys data the owner wanted] -> `/sdcard` pull with exact count/byte verification and spot-open before the irreversible step; the unit's `/sdcard` is only ~25 MB and mostly app-generated; app reinstall list recorded. Owner confirmed the wipe acceptance on 2026-12-13.
- [Interrupted Download Mode session during the RECOVERY flash] -> Battery 100% (re-check >50% at execution), proven data cable (ADB authorized over it), no hub; the flash is idempotent (re-flash after a power cycle).
- [Repeated ODIN sessions rejected with "Unexpected handshake response" (white-unit incident: stale Download-Mode session state, only a device-side power cycle clears it)] -> One flash session per Download Mode entry; if a re-flash is ever needed, power-cycle the tablet first, then re-enter Download Mode; this blocks re-flashing but not booting an already-written TWRP.
- [Stock recovery replaces TWRP on a first non-TWRP boot (`init.svc.flash_recovery`), making TWRP appear to vanish] -> Use `--no-reboot` so the device stays in Download Mode, boot TWRP immediately from that session (Vol Up + Home + Power), and accept TWRP's first-boot "Swipe to Allow Modifications" prompt.
- [MindTheGapps 12.1 aborts with `Could not mount /mnt/system!`] -> Create the lowercase `system` symlink proactively (D6); verify the mount line in the install log; fall back to OpenGApps nano 12L MOD if needed.
- [20260802 is an EOL final refresh the maintainer could not test on a T580; one user reported unlock/launcher trouble after an update] -> The white unit runs this exact build cleanly as a clean install; this change is also a clean install; 20250528 fallback and 18.1 rollback stay staged.
- [Displayed security patch remains 2025-03-05 while the maintainer claims 2026-06-10] -> Record both values side by side in the notes (D7); treat the claim as trust-based; keep the tablet free of sensitive/banking accounts.
- [Android 12L on 2 GB RAM may feel slower than stock or 18.1] -> Baseline before flash, side-by-side judgment after (D7); roll back to 18.1 if the owner judges it unusable.
- [Knox e-fuse trip is irreversible] -> Accepted explicitly by the owner on 2026-12-13 before execution (same as the white unit); rollback restores firmware but not warranty/Samsung Pay/Secure Folder; recorded in the proposal, never discovered after.
- [EFS lost if wiped before backup] -> EFS backup is the first action in the first TWRP session (D4), size-verified before any wipe.

## Migration Plan

Execution order (each step gated on the previous step's verification; `tasks.md` is authoritative):

1. **Pre-flight (reversible):** create the new dated backup root (`BACKUP_DIR`, mode 700, `umask 077`) and notes file; verify the device baseline over ADB matches the 2026-12-13 exploration (props, battery >50%, `/sdcard` accessible, no `com.google` accounts); pull `/sdcard/` with count/byte verification and spot-open; record `pm list packages -3`; capture the performance baseline snapshot (including launcher/Settings/app launch timings). Re-verify all staged artifact hashes against the recorded values; confirm samloader runs. Stop and report if any gate fails.
2. **Irreversible point — unlock + TWRP:** verify `sys.oem_unlock_allowed=1`; power off; enter Download Mode and observe/record the unlock confirmation behavior on the device screen (the unlock wipes userdata — expected); flash TWRP to RECOVERY with `--no-reboot`; verify exit 0 and that the tablet stays in Download Mode; boot TWRP immediately.
3. **TWRP clean install:** verify TWRP `3.7.0_9-0` (not stock recovery); back up EFS from `/dev/block/platform/13540000.dwmmc0/by-name/EFS` and verify 20,971,520 bytes; Format Data (type `yes`) + wipe System/Cache/Dalvik; sideload the 19.1 ROM and verify status 0 / RC=0; create the lowercase `system` symlink; sideload MTG 12.1 and verify `mnt/system mounted`, `Done!`, RC=0, no low-space fallback; reboot to system.
4. **Verify:** `sys.boot_completed=1`; Android 12 / SDK 32 / build `20260802` / `gtaxlwifi`; record the patch-string pair (D7); run the 7-item functional checklist; capture the post-flash performance snapshot and the owner's keep/rollback judgment. After a keep decision, sign in and verify Play Store and GApps presence; if that verification fails, execute the tier-1 (task 7.1) or 20250528 fallback (task 7.3) rollback before restore.
5. **Restore:** copy selected `/sdcard` files back, reinstall the recorded third-party packages, verify a restored file opens and each app launches.
6. **Rollback (any point, tiered; executable tasks in tasks.md §7):** tier 1 — TWRP Format Data + wipe, sideload 18.1 ROM, lowercase `system` symlink, sideload MTG 11, reboot, restore `/sdcard`/apps; tier 2 — extract the BL/AP/CSC members from the staged stock zip, enter Download Mode, and run `samloader flash` with the extracted BL, AP, and CSC paths using `CSC` (full wipe; power-cycle first if a session was rejected); tier 3 — the 20250528 fallback build via the step-3 procedure. The keep/rollback judgment (step 4) is the trigger for tiers 1/3; any boot failure that tier 1 cannot clear escalates to tier 2.

## Test Strategy

This change carries no delta specs (`.openspec.yaml` sets `skip_specs: true`), so verification is manual, on-device, and recorded in the host notes, exactly as in both archived changes:

- **Observer/runner:** the Pop!_OS host over ADB (`getprop`, `dumpsys battery`, `df`, `dumpsys account`, logcat) plus direct tablet interaction for the functional checklist.
- **Step gates:** backup root created with mode 700 and baseline props match the 2026-12-13 exploration (1.1); backup file/dir counts and regular-file byte totals match device and host exactly, and a pulled file opens (1.2); no `com.google` accounts (1.4); every reused artifact hash matches the recorded values (2.1–2.4), and the flashing tool plus both fallback links are verified (2.5–2.6); `sys.oem_unlock_allowed=1` (3.1); samloader exit 0 with the device still in Download Mode (3.3); TWRP UI present with `ro.twrp.version=3.7.0_9-0` rather than stock recovery (4.1); EFS image exactly 20,971,520 bytes (4.2); Format Data leaves `/data` empty (4.3); `Updater process ended with RC=0` for the ROM (4.4) and for MTG with `mnt/system mounted`, `Done!`, and no `Low resource device detected` (4.6); `sys.boot_completed=1` with Android 12 / SDK 32 / build `20260802` (5.1); every checklist item recorded (5.2); keep/rollback judgment recorded (5.3); after a keep decision, Play Store launches and no banking apps (5.4); failure at 5.4 triggers the tier-1 or 20250528 fallback rollback (7.1/7.3).
- **Functional checklist:** Wi-Fi association, sleep/wake, camera photo capture, Bluetooth scan (pair only if a peer is available; if none is available, record SKIP with the reason and do not count it as a failure), 720p H.264 playback, charging, ADB shell responsiveness. Play Store/GApps presence is verified after a keep decision. VP9/AV1 high-resolution playback is expected slow (no hardware decoder) and is not a failure criterion.
- **Patch caveat:** record displayed `2025-03-05` and the maintainer's `2026-06-10` claim side by side (D7).
- **Rollback as the regression path:** tier 1 (18.1 clean reflash), tier 2 (stock firmware), and tier 3 (20250528 fallback) are staged before the irreversible step; executable procedures are in tasks.md §7.

## Open Questions

- The exact on-screen unlock confirmation flow on this unit's Download Mode screen is not documented in the white unit's as-built notes (the unlock evidently completed during the white unit's Download Mode session without a separately recorded prompt). It does not change the approach — the sequence is identical — but task 3.2 observes and records what this unit shows (checking the screen before `samloader detect` and confirming any prompt first), so the white unit's notes can be corrected for future units.