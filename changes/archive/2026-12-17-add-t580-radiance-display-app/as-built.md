# As built: add-t580-radiance-display-app

Recorded 2026-12-17 during the acceptance run. Companion to `design.md`, `tasks.md`, and the resolved audit reports in `audits/`.

## What was built

A minimal Android app (`org.sammy.radiance`, versionName 0.1.0 / versionCode 1) that turns a black SM-T580 into an always-on radiance display: a single fullscreen WebView activity showing `http://192.168.1.79:8000/`, immersive-sticky bars, keep-screen-on, back consumed, and a self-healing load path (bounded-backoff retry on main-frame errors, `ConnectivityManager` callback retry, renderer-gone rebuild). Zero AndroidX dependencies; Kotlin + system WebView only.

Delivered files (all new; nothing pre-existing was clobbered):

- `app/` — manifest, `MainActivity.kt`, `RetryBackoff.kt`, resources (strings, adaptive icon, network-security-config), unit test `RetryBackoffTest.kt`
- `build.gradle.kts`, `settings.gradle.kts`, `gradle/` + `gradlew`/`gradlew.bat` (wrapper 8.11.1)
- `scripts/on-device-checks.sh` — the 8-subcommand acceptance script
- `.gitignore` (repo root), `local.properties` (root, gitignored)

## Toolchain

| Component | Version / location |
|---|---|
| JDK | Temurin **17.0.21.1+2** at `~/.local/share/java/jdk-17` (symlink → `jdk-17.0.21.1+2`) |
| Gradle | wrapper-pinned **8.11.1** (dist cached at `~/.local/share/gradle-8.11.1`) |
| AGP / Kotlin | **8.7.3** / **2.0.21** (pinned in root `build.gradle.kts`) |
| Android SDK | `~/.local/share/android-sdk`: cmdline-tools build **13114758**, `platforms;android-34`, `build-tools;34.0.0` — **no** SDK platform-tools (system adb 1.0.41 is the single adb, per task 1.2) |
| SDK pointer | root `local.properties` → `sdk.dir=/home/john/.local/share/android-sdk` (gitignored) |
| Host extras | python3 3.15.3 (T-008 structural check, rotate PNG-dimension parsing) |
| Device | SM-T580, serial `52038eabb840a3dd`, LineageOS 19.1 (SDK 32); WebView provider `com.android.webview` **151.0.7922.71** (task 4.9) |

**Build prerequisite:** `java` is not on `PATH` (user-dir JDK choice, deviation D1). Builds require `JAVA_HOME=~/.local/share/java/jdk-17` exported before `./gradlew`.

## APK

- Path: `app/build/outputs/apk/debug/app-debug.apk` (debug-signed, default debug keystore)
- Size: **2,357,170 bytes**
- SHA-256: `2bf175fba872316f4a0e3a7d7471f76a5a2f8ec9f1db6dc48e3db52f3d9bbef2`

## Acceptance results (tasks 4.1–4.9)

Evidence screencaps live in `evidence/` (gitignored; paths relative to repo root). All checks exit 0 on pass.

| Task | Check | Result | Evidence / note |
|---|---|---|---|
| 4.1 | `install` | Pass — `adb install` → Success (T-010) | — |
| 4.2 | `launch` | Pass — resumed activity + `load success` marker; visually confirmed fullscreen, no system bars (T-001) | `evidence/launch.png`; first attempt failed on device state (see findings below), script hardened |
| 4.3 | `rotate` | Pass — orientation exercised 1920x1200 → 1200x1920, zero new `RadianceDisplay` events (no reload), bars hidden (T-002) | `evidence/rotate-pre.png`, `evidence/rotate.png` |
| 4.4 | `display` | Pass — 75 s wait past `screen_off_timeout=60000ms`, `mWakefulness=Awake`, lit screen (T-003) | `evidence/display.png` |
| 4.5 | `back` | Pass — `KEYCODE_BACK` consumed, activity still resumed (T-009) | — |
| 4.6 | `recover` | Pass — network-lost logged within 15 s of `svc wifi disable`; `load success` reappeared within 90 s of re-enable (T-004) | `evidence/recover.png` |
| 4.7 | `recover-server` | Pass — outage **simulated tablet-side** (server never stopped, per owner constraint): iptables REJECT block → retry markers → block lifted → load success, all app-driven; server HTTP 200 before and after; auto-cleanup (rule removed, `adb unroot`) | `evidence/recover-server.png` |
| 4.8 | `persist` | Pass — force-stop + relaunch; resumed + load success within 60 s; stored UI state identical before/after (only live telemetry differs) | `evidence/persist-before.png`, `evidence/persist-after.png` |
| 4.9 | `dumpsys webviewupdate` | Pass — `com.android.webview` 151.0.7922.71 (versionCode 792207101), current + preferred | `evidence/webviewupdate.txt` |

## Deviations from design / plan

- **D1 — User-dir JDK; `JAVA_HOME` required.** Task 1.1's sudo/apt route was replaced by an owner decision (2026-12-17): sudo needs interactive authentication the run cannot supply. Temurin 17 was installed under `~/.local/share/java/`. Consequence vs the Test Strategy prerequisite `cmd: java -version`: java is not on `PATH`; the equivalent check is `~/.local/share/java/jdk-17/bin/java -version`, and every Gradle invocation needs `JAVA_HOME` exported.
- **D2 — `CookieManager` instance call.** Design prose (task 2.5) said `CookieManager.setAcceptCookie(true)`; no static variant exists in android.jar. Implemented as `CookieManager.getInstance().setAcceptCookie(true)` (the public API path chosen in audit round 1). Code-only fix; spec/test semantics unchanged (task 3.1 note).
- **D3 — RetryBackoff cap applied after doubling.** The first implementation could emit 32 s (> the 30 s cap); fixed so 16 s × 2 = 32 s clamps to 30 s. Caught by the unit test (T-006); recorded in the task 3.1 note. Final sequence: 2, 4, 8, 16, 30, 30, …
- **D4 — `.gitignore` gained `evidence/`.** Beyond task 2.8's list, because the acceptance script's default evidence directory (`./evidence`) holds untracked screencaps.
- **D5 — `recover-server` cold-launches into the outage.** A displayed (stale) page generates no main-frame load attempts, so the outage phase must cold-launch the app to exercise the retry loop; everything after the server restart is app-driven. Documented in the script's output.
- **D6 — Script `resumed_ok` matches `mFocusedApp`, not `mCurrentFocus`.** On a dozing/off screen the focus window is `NotificationShade` even while the activity is the resumed foreground app.
- **D7 — Acceptance-stage script hardening** (each verified on-device; all in `scripts/on-device-checks.sh`):
  - `wake_screen`: explicit `KEYCODE_WAKEUP` (am start does not reliably wake a dozing screen) plus a **conditional keyguard dismiss** (`KEYCODE_MENU`, only when `isKeyguardShowing=true`). Owner decision 2026-12-17 (option "Dismiss + harden script"): no kiosk/lockdown, consistent with the design's non-goals. See findings below.
  - `rotate`: pauses auto-rotate for the check (restores the previous value after) and asserts the display orientation actually changes (pre/post PNG dimensions). With `accelerometer_rotation=1` the accelerometer overrides `user_rotation` — verified on-device: forced 0/1/2 all stayed landscape. The spec's mechanism ("user_rotation changed via adb") only works while auto-rotate is paused.
  - `recover-server`: (historical — superseded by D8) the original owner-coordinated mechanism grew a terminal-conditional confirmation gate and an outage-verification guard during this run, after the owner's first stop attempt did not take effect and an earlier check run idle-spun. Both were removed when D8 replaced the mechanism.
- **D8 — `recover-server` simulates the outage tablet-side; the server is never stopped.** Owner constraint (2026-12-17): the server on 192.168.1.79 is a permanent fixture that must never be stopped or impacted, so task 4.7's original method (owner stops the server) was off the table. Owner approved the tablet-side alternative: `adb root` → `iptables -A OUTPUT -d 192.168.1.79/32 -j REJECT` on the tablet → cold launch → retry markers → lift block → load success → `adb unroot`. The server stays up and serves other clients throughout (with REJECT it does not even see the test traffic); the app's load path is unchanged, so T-005's app-observable behavior (main-frame error → bounded-backoff retry → recovery) is exercised identically. Requires a one-time "ADB root access" toggle on the tablet (owner enabled it during this run). The check is now fully automated — no owner coordination mid-test — with an EXIT-trap cleanup that lifts the block and unroots on any failure path.

## Device-state findings (keyguard / doze)

First `launch` attempt failed although the app itself was healthy: the tablet was **dozing with a locked keyguard**. Chain observed: screen off → wake shows the keyguard over the app → the app window never becomes visible → `FLAG_KEEP_SCREEN_ON` is not held (wakelock list showed only Doze) → screen dozes again; on wake the keyguard re-covers the app. Once the keyguard was dismissed, `dumpsys power` showed `SCREEN_BRIGHT_WAKE_LOCK … ON_AFTER_RELEASE` held by WindowManager — **keep-screen-on works correctly whenever the window is visible**; the app needed no change.

Residual risk (accepted by the owner, option 1): after a power cycle the keyguard returns and the display stays dark until the next launch (or a manual keyguard dismiss). The owner declined both `showWhenLocked`/`turnScreenOn` manifest attributes and disabling the device screen lock.

## Operational notes

- Task 5.2 (git commit) is deliberately left to the owner; the run never commits.
- `./scripts/on-device-checks.sh recover-server` needs "ADB root access" enabled on the tablet (one-time Developer-options toggle); it restores non-root adbd and lifts its iptables rule on every exit path.
- The radiance server is a permanent fixture: nothing in the app or the acceptance suite may stop or degrade it. The app is a read-only client; during an outage its retries are bounded (2 s doubling to a 30 s cap, ≈2 requests/min at worst).