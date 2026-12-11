# Tasks

## 1. Preparation and backup

- [x] 1.1 Confirm device state over ADB matches the proposal baseline (serial `5203442eece1a39d`, model `SM-T580`, build/bootloader `T580UES5CTL1`, `ro.oem_unlock_supported=1`, `sys.oem_unlock_allowed=1`, warranty bits `0`, battery >50% via `dumpsys battery`, `/data` ~5.0 GB used via `df`); verify output matches and stop if any value differs
- [x] 1.2 Back up `/sdcard/` to a dated directory on the host with `adb pull`, and record the baseline props from 1.1 in a notes file in that directory; record `du -sb /sdcard/` (trailing slash — `/sdcard` is a symlink and a bare path reports 0; `/data`'s `df` used space includes app data outside `/sdcard` and is not a valid baseline) and verify the pulled backup size matches it, then spot-open at least one pulled file
- [x] 1.3 Remove the registered Google account from the tablet via Settings -> Accounts before any wipe (stock currently has one `com.google` account and `ro.frp.pst=/dev/block/persistent`); verify `adb shell dumpsys account` lists no `com.google` accounts before proceeding to OEM unlock / Format Data, preventing a Factory Reset Protection lock after the wipe

## 2. Artifacts and host flashing tool

- [x] 2.1 Download and pin the exact artifacts: `lineage-18.1-20240218-UNOFFICIAL-gtaxlwifi.zip` from the android-hilfe.de LineageOS 18.1 gtaxlwifi thread (substituted for the unobtainable XDA 20221025 build — owner-approved 2026-12-11, see design.md D1) and MindTheGapps 11.0 arm64 from its official GitHub release, and the official TWRP build for gtaxlwifi from dl.twrp.me/gtaxlwifi (version pinned at download time); verify the ROM/GApps codename and build strings and their published hashes where the source provides them, compute a local SHA-256 for every artifact (including TWRP, for which published hashes also exist and were verified), and record filenames, source URLs, and SHA-256 values in the host backup notes
- [x] 2.2 Install the Linux Download-Mode flashing tool on the host (primary: samloader-rs incl. `fix-usb` udev rules; fallback: `heimdall-flash`); verify the tool runs (`--help`/`--version`) and the udev rule for Samsung USB devices is present
- [x] 2.3 Stage the rollback kit on the host (host-side and independent of tablet state, so the Download-Mode rollback path exists before any irreversible step): stock firmware `T580UES5CTL1` (CSC XAR) download verified present with BL/AP/CSC components listed; verify the archive contents match the expected SM-T580 firmware for bootloader revision 5

## 3. Bootloader unlock and TWRP flash

- [x] 3.1 On the tablet, confirm OEM unlocking is enabled (Settings -> Developer options; enable it there if not already); verify over ADB that `getprop sys.oem_unlock_allowed` returns `1` before proceeding — do not continue if it is still `0`
- [x] 3.2 Power off and enter Download Mode (Vol Down + Home + Power, then Vol Up on the warning screen), connect USB; verify the host flashing tool detects the Samsung download-mode device and the tablet screen shows Download mode
- [x] 3.3 Flash TWRP to the RECOVERY partition with the selected tool (never PIT/repartition files), using `--no-reboot` (`samloader flash --partition RECOVERY <twrp.img> --no-reboot`, or the equivalent Heimdall option); verify the tool reports success and the tablet stays in Download Mode (screen still shows "Downloading... Do not turn off target!!") rather than auto-rebooting into stock recovery

## 4. TWRP clean install of LineageOS 18.1 + MindTheGapps

- [x] 4.1 Immediately boot TWRP (Vol Up + Home + Power) without an intervening stock boot; if TWRP shows its first-boot "allow system modifications" prompt, accept it so TWRP is not replaced on reboot; verify the TWRP UI appears rather than stock recovery — if stock recovery appears, repeat 3.2–3.3 with correct boot-key timing
- [x] 4.2 Back up the EFS partition from TWRP (Enable ADB, then `adb exec-out "dd if=/dev/block/by-name/EFS 2>/dev/null"` to the host); verify the saved image is exactly 20971520 bytes
- [x] 4.3 In TWRP, Format Data (type `yes`) and wipe system/data/cache/dalvik-cache for a clean install; verify formatting completes and internal storage is accessible and empty over ADB/TWRP
- [x] 4.4 Sideload the LineageOS 18.1 gtaxlwifi zip in TWRP (Apply update -> Apply from ADB); verify the tablet reports `Install completed with status 0.`
- [x] 4.5 In the same TWRP session, before first boot, sideload MindTheGapps 11.0 arm64; verify `Install completed with status 0.` (Root/Magisk is out of scope — do not flash any Magisk zip)

## 5. First boot and verification

- [x] 5.1 Reboot to system and complete initial setup without adding sensitive/banking accounts; verify the device reaches the launcher, `sys.boot_completed=1` over ADB, and Settings -> About shows Android 11 / LineageOS 18.1
- [x] 5.2 Run the functional checklist and record pass/fail in the host backup notes: Wi-Fi association, sleep/wake, camera photo capture, Bluetooth scan/pair, 720p H.264 video playback, charging, ADB shell responsiveness; verify every item is recorded (VP9/AV1 hi-res slowness is expected and is not a failure)
- [x] 5.3 Verify Google apps are present and the Play Store launches; verify no banking apps are installed
- [x] 5.4 Restore selected files from the 1.2 `/sdcard/` backup; verify restored files open on the tablet

## 6. Closeout

- [x] 6.1 Complete the host backup notes with as-built records (exact artifact filenames/hashes used, flashing tool that worked, EFS backup path/size, checklist results from 5.2, rollback kit staged in 2.3); verify the notes file matches the actual files on disk

## Workflow follow-up

- Archive the change after the project's review requirements are satisfied.
- Verify the archived result.
