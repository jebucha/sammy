# As built: add-url-settings

Recorded 2026-12-18 during the acceptance run. Companion to `design.md`, `tasks.md`, and the resolved audit reports in `audits/`.

## What was built

The Radiance Display app (`org.sammy.radiance`, versionName 0.2.0 / versionCode 2) gained an owner-configurable displayed URL, changeable from the tablet itself: a hidden ~3 s hold gesture anywhere on the display opens a minimal settings screen with a single URL field; Save validates the URL (pure helper), persists it to `SharedPreferences`, and the display reloads immediately. The change survives app restarts and device reboots. Cleartext HTTP is now permitted app-wide (the `192.168.1.79`-scoped network-security-config exception is retired), so a DHCP-reassigned target IP works without a rebuild. All existing display behavior (always-on, immersive, self-healing retry, no accidental exit) is untouched and re-proven by regression.

Delivered / changed files:

- `app/src/main/java/org/sammy/radiance/UrlValidation.kt` (new) — pure `validateRadianceUrl(raw: String): String?`.
- `app/src/main/java/org/sammy/radiance/SettingsActivity.kt` (new) — programmatic settings screen (`url_field`, `url_error`, `save_button`).
- `app/src/main/java/org/sammy/radiance/MainActivity.kt` — URL store (`DEFAULT_URL`, prefs), single `loadRadiance(url)` load path with `load: <url>` logging, `onResume` URL-change handling, hold gesture in `dispatchTouchEvent`.
- `app/src/main/res/values/ids.xml` (new) — named ids for the programmatic views (the script's `uiautomator` targets).
- `app/src/main/res/values/colors.xml` — `error_red`.
- `app/src/main/res/values/strings.xml` — settings strings (field label, save, invalid-URL error, title).
- `app/src/main/res/xml/network_security_config.xml` — base-config `cleartextTrafficPermitted="true"`; the `192.168.1.79` `<domain-config>` deleted.
- `app/src/main/AndroidManifest.xml` — `SettingsActivity` entry (`android:exported="false"`, no intent filter).
- `app/build.gradle.kts` — `versionCode = 2`, `versionName = "0.2.0"`.
- `app/src/test/java/org/sammy/radiance/UrlValidationTest.kt` (new) — T-015.
- `scripts/on-device-checks.sh` — `settings-gesture`, `settings-invalid`, `change-url` subcommands + `stored_url` helper; script bug fixes and hardening (see below).

## APK

- Path: `app/build/outputs/apk/debug/app-debug.apk` (debug-signed, default debug keystore)
- Size: **2,387,451 bytes**
- SHA-256: `772615d1bd37cbf5cc6bcf3270779e600a3d76ed66ee338f3e64088166fe5af6`
- Unit tests from this same build are green: `RetryBackoffTest` + `UrlValidationTest` (1 test each, 0 failures). Full-suite command: `JAVA_HOME=~/.local/share/java/jdk-17 ./gradlew :app:testDebugUnitTest :app:assembleDebug` (`java` is not on `PATH` — archived as-built D1).

## Acceptance results (tasks 5.1–5.5)

Evidence screencaps live in `evidence/` (gitignored; paths relative to repo root). All checks exit 0 on pass. The three settings checks assert via `uiautomator dump` / logcat / prefs reads and produce no screencap by design.

| Task | Check | Result | Evidence / note |
|---|---|---|---|
| 5.1 | `install` | Pass — `adb install -r` → Success over the 0.1.0 install; versionName 0.2.0; app data survived (no prefs file pre/post install → default URL) (T-010) | — |
| 5.2 | regression | Pass — `launch`, `rotate`, `display`, `back`, `recover`, `recover-server`, `persist` all exit 0 | per-subcommand detail below |
| 5.3 | `settings-gesture` | Pass — the hold opened Settings, the field showed the stored URL, back returned to the display (T-011) | — |
| 5.4 | `settings-invalid` | Pass — invalid value rejected inline (`Enter a valid http:// or https:// URL`), stored URL unchanged (T-013) | — |
| 5.5 | `change-url` | Pass — full cycle: invalid rejected; change loaded, persisted, survived force-stop+relaunch and a device reboot; default restored (T-012) | — |

Regression detail (5.2):

- `launch` (T-001): `evidence/launch.png` — resumed + `load success`, visually confirmed fullscreen, no system bars.
- `rotate` (T-002): `evidence/rotate-pre.png`, `evidence/rotate.png` — orientation exercised 1920x1200 → 1200x1920, zero new `RadianceDisplay` events (no reload).
- `display` (T-003): `evidence/display.png` — 615 s wait past `screen_off_timeout=600000ms`, `mWakefulness=Awake`, `org.sammy.radiance/.MainActivity` resumed, lit fullscreen screen. Two earlier runs were invalidated (see operational notes); the clean re-run passed.
- `back` (T-009): `KEYCODE_BACK` consumed, activity still resumed.
- `recover` (T-004): `evidence/recover.png` — network-lost logged within 15 s of `svc wifi disable`; `load success` reappeared within 90 s of re-enable.
- `recover-server` (T-005): `evidence/recover-server.png` — outage simulated tablet-side (server never stopped, per owner constraint): iptables REJECT → retry markers → block lifted → load success; server HTTP 200 before and after; auto-cleanup (rule removed, `adb unroot`).
- `persist` (T-007): `evidence/persist-before.png`, `evidence/persist-after.png` — force-stop + relaunch; stored UI state identical before/after (only live telemetry differs).

Host verification (task 4.1): full suite green; T-014 structural check (python3 parse of the network-security-config) exit 0.

## Deviations from design / plan

- **D1 — `onResume` checks the URL change before `pageLoadedEver`.** Design decision 2 lists the two reload paths but not their order. The implementation tests `stored != currentUrl` first, so a URL change made before the first successful load also cancels the old URL's pending retry and resets `retryAttempts`/`lastLoadFailed` — stale-URL backoff state cannot leak into the new URL. The never-loaded path stays byte-identical to 0.1.0.
- **D2 — `touchSlopPx` is `by lazy`.** `ViewConfiguration.get(this)` needs an attached context; the base context is null during construction, so reading `scaledTouchSlop` in a field initializer throws. Deferring it to the first touch (lazy) fixes a first-launch crash; caught at the first on-device launch.
- **D3 — hold-gesture center from the live UI dump.** `open_settings_via_gesture` derives `<cx> <cy>` from the `android:id/content` bounds in a live `uiautomator dump`, not from `wm size`: `input` coordinates live in the rotated logical space, which `wm size` (native size) can disagree with after a rotation. Consistent with design decision 7's "never fixed coordinates".
- **D4 — prefs-read mechanism actually used: `run-as`.** The `stored_url` helper's primary path (`run-as org.sammy.radiance`, available because the build is debuggable) was used throughout; the `adb root` + direct-read fallback (with EXIT-trap unroot) was never needed.
- **D5 — `error_red` color resource.** Design decision 3 specifies the inline-error `TextView` but not its color; `res/values/colors.xml` gained `error_red`, applied in `SettingsActivity`.

## Acceptance-script fixes and hardening (this change)

- **`dev input` → `sh_dev input` (13 occurrences).** The script's `dev` is `adb -s <serial>` without `shell`, so `dev input …` was invalid (`adb: unknown command input`). In `wake_screen` this had been silently masked by `|| true` since 0.1.0 — the previous change's wake/keyguard keyevent hardening was in fact a no-op on this device; the new settings subcommands exposed it. All input injections now go through `sh_dev`.
- **`activity_foreground` / `wait_foreground` helpers.** The strict `focus_line | grep "$PKG.MainActivity"` did not match the `pkg/.Activity` form of `mFocusedApp`, and on a dozing screen the focus window is `NotificationShade` while the activity remains the resumed foreground app (the previous change's D6). The new helpers match either component form and poll with a timeout for post-boot launch delays; every resumed-activity assertion now uses them.
- **`wake_screen` keyguard polling.** Adb-only keyguard dismissal proved unreliable on this tablet (KEYCODE_MENU/82, swipe-up, and HOME all no-op while a lock is configured), and while the keyguard shows the effective screen timeout is a 10 s WindowManager override. `wake_screen` now polls the wake state and, if the keyguard is showing, retries KEYCODE_MENU for up to 60 s (allowing a human to unlock by hand) before failing clearly. The durable fix was removing the device screen lock (next section).

## Device-state finding: screen lock blocks unattended reboot checks

`change-url`'s reboot phase initially failed: after `adb reboot` the tablet came back **locked** (`deviceLocked=1`, `strongAuthRequired=0x1`) with the keyguard showing, and the screen re-dozed within ~10 s. Android does not let adb dismiss a secure lock by design — KEYCODE_MENU, swipe-up, and HOME all no-op — and `dumpsys device_policy` showed no device admin or profile re-applying it, so the lock was set on the device itself. **Resolution (owner action):** the screen lock was removed entirely (set to None) and verified to persist across a controlled `adb reboot` (`deviceLocked=0`, `strongAuthRequired=0x0`, boots to the launcher) before `change-url` was re-run, which then passed the full cycle. **Standing requirement:** for the kiosk to survive reboots unattended, the screen lock must be removed (None), not merely unlocked — a credential re-applies at every boot and adb cannot bypass it.

## Operational notes

- Task 6.2 (git commit) is deliberately left to the owner; the run never commits.
- The two earlier `display` runs were invalidated before the clean pass: the first exited 2 because `scripts/on-device-checks.sh` was edited while it ran (bash reads scripts incrementally — assertions passed, exit code not clean); the second re-run's quiet window was touched externally (device events log: app force-stopped, Settings→Network navigation, manual app relaunch, HOME, App Info — the app itself resumed and loaded fine, no crash; the check correctly caught the app not being foreground).
- Earlier in the run the tablet also needed its "ADB root access" developer-options toggle re-enabled by the owner (reset by a power cycle since the 2026-12-17 run) for `recover-server`; the script unroots adbd automatically after the check.
- The radiance server (`http://192.168.1.79:8000/`) is a permanent fixture: nothing in the app or the acceptance suite stops or degrades it. It served HTTP 200 throughout and after the run.
- After the run the device is in its normal state: `MainActivity` resumed, stored URL back to the default, server healthy, adbd non-root, 0 iptables rules.
