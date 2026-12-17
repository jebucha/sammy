# Design: add-t580-radiance-display-app

## Context

See `proposal.md` for intent and `changes/explorations/2026-12-17-sm-t580-radiance-dedicated-display.md` for the exploration record. Verified state as of 2026-12-17:

- **Device:** black SM-T580 (`gtaxlwifi`, serial `52038eabb840a3dd`), connected over USB and authorized, running LineageOS 19.1 (Android 12L, SDK 32) — the result of the archived change `2026-12-13-upgrade-black-sm-t580-to-lineageos-19-1`. System WebView present and healthy: `com.android.webview` 151.0.7922.71 (AOSP/Chromium-based; on LineageOS it updates with the ROM, not Play), multiprocess enabled, clean `dumpsys webviewupdate`.
- **Target content:** `http://192.168.1.79:8000` serves "radiance", a single-page JS app (inline scripts, CSP `connect-src 'self'`, dark/light theme) that self-updates via `setInterval` and uses `localStorage`. The server runs on a different LAN machine (not this host, which is 192.168.1.161/176), so server-restart tests need owner coordination; Wi-Fi-loss tests can be automated over adb.
- **Host:** Pop!_OS with `adb` 1.0.41 (`/usr/lib/android-sdk/platform-tools`) but no JDK, Gradle, or Android SDK platforms — the toolchain install is part of this change.
- **Repository:** no code and no living specs (`changes/specs/` holds only `.gitkeep`); this change adds the repository's first code.

The approach is a single-activity `WebView` app: the smallest thing that satisfies "dedicated browser" while the platform's own WebView provides the rendering engine.

## Goals / Non-Goals

**Goals:**

- A minimal, maintainable Android app (Kotlin, one activity) that shows radiance fullscreen and stays up: awake, immersive, self-healing.
- A reproducible host build path (Gradle project in-repo, pinned toolchain) and a sideload path (`adb install`).
- Acceptance checks that are runnable scripts wherever the platform allows, with honest manual steps where it does not.

**Non-Goals:**

- Boot autostart, default-launcher behavior, or device-owner kiosk provisioning (owner declined boot autostart; no lockdown requested).
- URL configuration UI, multiple URLs, tabs, or bookmarks.
- Touch restrictions, safe-mode blocking, or any system-level changes.
- Installing on the white unit (same APK works; future change if wanted).
- Release signing, Play Store distribution, or versioned release engineering.

## Decisions

### 1. System WebView, no bundled engine

The app hosts `android.webkit.WebView`, which renders via the device's WebView package (`com.android.webview` 151, verified present and multiprocess-healthy). Bundling an engine (e.g., GeckoView) would bloat the APK and duplicate what the OS already provides and updates with the ROM.

### 2. Kotlin, zero AndroidX dependencies

Plain `android.app.Activity` + Kotlin stdlib only — no AppCompat/Material. The app needs no widgets or compat layers: immersive mode, window flags, WebView, and the network callback are all platform APIs. Fewer dependencies means a smaller, faster-to-set-up build and nothing to age.

### 3. SDK levels: minSdk 32, targetSdk 32, compileSdk 34

Both T580 units run Android 12L (SDK 32). Matching target to the device avoids behavior surprises from newer platform levels; minSdk 32 permits current `WindowInsetsController` APIs without compat branches. compileSdk 34 satisfies current AGP; the AGP/Gradle versions are pinned at implementation to a JDK-17-compatible pair.

### 4. Single activity; immersive sticky; keep-screen-on; back consumed

The activity applies immersive-sticky bars (`BEHAVIOR_SHOW_TRANSIENT_BARS_BY_SWIPE`, re-applied on window-focus regain), holds `FLAG_KEEP_SCREEN_ON`, and consumes the back press/gesture so a dedicated display cannot be accidentally left. `configChanges="orientation|screenSize|screenLayout|keyboardHidden|smallestScreenSize"` prevents recreation (and therefore a page reload) on rotation; orientation is not locked.

### 5. Cleartext HTTP scoped to the radiance host

A network-security-config with base `cleartextTrafficPermitted="false"` and a single `<domain-config>` for `192.168.1.79` with `cleartextTrafficPermitted="true"`. A blanket `usesCleartextTraffic="true"` would permit cleartext to every host; scoping keeps the exception minimal (Android blocks cleartext by default since API 28, so this allowance is required for the plain-HTTP URL).

### 6. Self-healing: bounded-backoff retry, network callback, renderer-gone reload

On a main-frame `onReceivedError`, the app schedules a reload with exponential backoff (2 s doubling, capped at 30 s, reset on success) implemented as a pure function (`RetryBackoff.kt`) so it is unit-testable. Every attempt and success is logged with tag `RadianceDisplay` — the log markers double as acceptance evidence for the recovery checks. A `ConnectivityManager` network callback (needs the `ACCESS_NETWORK_STATE` permission) triggers an immediate retry when connectivity returns; `onRenderProcessGone` rebuilds the WebView and reloads (relevant on a 2 GB-RAM device) — defense-in-depth beyond the spec's tested scope: a renderer process cannot be killed over adb without root, so the spec requirement commits only to the retry and network-callback recoveries. `onResume` reloads only if no page was ever loaded. No periodic auto-reload: radiance updates itself via `setInterval` (exploration finding); a daily silent reload stays a one-line follow-up if long-uptime degradation is ever observed.

### 7. WebView settings for a modern JS app

`javaScriptEnabled` (set explicitly even though it is the default), `domStorageEnabled = true` (**off by default** — radiance uses `localStorage`), `CookieManager.setAcceptCookie(true)` plus `CookieManager.getInstance().flush()` on `onPause`/`onStop` so cookies and session state survive restarts (persistent cookie storage is on by default; `flush()` ensures pending cookie writes reach disk before the process can be killed — both public API; `setFlushPersistentCookies` is not available to apps), and the default cache mode. No file-access or broad-permission extras: radiance is served over HTTP and needs nothing else.

### 8. Hardcoded URL constant

`RADIANCE_URL = "http://192.168.1.79:8000/"` as a single `const` in one file. Changing it later is a one-line edit and rebuild; a settings screen was explicitly ruled out.

### 9. Debug signing, stable identifiers

Signed with the standard host debug keystore (`~/.android/debug.keystore`), sufficient for sideloading; because the same debug key signs every rebuild on this host, `adb install -r` upgrades preserve app data. `applicationId` `org.sammy.radiance`, `versionName` `0.1.0`, `versionCode` `1`.

### 10. Repository layout and tooling boundary

Single-module Gradle project at the repository root: `settings.gradle.kts`, `gradle` wrapper, `app/` module — standard layout, `./gradlew` works from the root, and nothing existing conflicts (the repo has no code). The repository is restructurable later if more projects appear. `scripts/on-device-checks.sh` holds the adb-based acceptance checks — usage `on-device-checks.sh <subcommand> [evidence-dir]`, subcommands: `install`, `launch`, `rotate`, `display`, `back`, `recover`, `recover-server`, `persist`. The subcommand is the first argument (matching every spec Test Requirement command); the optional second argument is the directory screencap evidence is written to; the device serial comes from the `RADIANCE_SERIAL` environment variable, defaulting to `52038eabb840a3dd`. The script exits non-zero on failure. `.gitignore` excludes `build/`, `.gradle/`, `local.properties`. The SDK install deliberately skips `platform-tools`: the system adb 1.0.41 is already verified working against the device, and keeping one adb avoids version conflicts.

## Risks / Trade-offs

- **2 GB RAM over long uptimes** (WebView memory growth, renderer kills) → renderer-gone reload + retry handle crashes; log markers make degradation visible; a daily silent reload is a deferred one-line follow-up if symptoms appear.
- **radiance's IP is DHCP-assigned** → if `192.168.1.79` changes, the display shows errors until a rebuild; accepted under the hardcoded-URL assumption, with a configurable URL as the known follow-up.
- **System WebView on LineageOS updates only with the ROM** → version 151 is current, so modern radiance renders fine; if a future radiance needs a newer engine, a ROM refresh is the path (out of scope here).
- **First-time host toolchain install** (AGP/Gradle/JDK compatibility) → versions pinned at implementation; the host-only suite (unit tests + build) runs before any device work, so toolchain failures surface early and cost nothing.
- **Static content on an always-on display** → the SM-T580 panel is TFT LCD, so no burn-in risk; no mitigation needed.
- **Server-down acceptance needs the owner to restart radiance** (the server is on a different machine) → task 4.7 sequences it explicitly; the fully automated Wi-Fi-loss check (4.6) still proves the self-healing path independently.

## Migration Plan

None needed — this is a new app on a dedicated device. Rollback is `adb uninstall org.sammy.radiance` (device returns to its prior state exactly) plus a git revert of the code commit. No system changes, no data migration.

## Test Strategy

**Runner:** Gradle (JVM unit tests via `:app:testDebugUnitTest`) and bash (`scripts/on-device-checks.sh`, adb-based; steps requiring human observation are marked in the task log)
**Full-suite command:** `./gradlew :app:testDebugUnitTest :app:assembleDebug`
**Prerequisites:**
- `cmd: java -version`
- `cmd: adb -s 52038eabb840a3dd get-state`
- `cmd: curl -fsS -m 5 -o /dev/null http://192.168.1.79:8000/`
- `cmd: python3 --version` (T-RADIANCE-DISPLAY-008's structural check parses the network-security-config as XML)

The full suite is host-only and gates the build; the on-device checks (spec Test Requirements T-RADIANCE-DISPLAY-001…010) run in the acceptance tasks against the prerequisites above.