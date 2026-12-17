# Proposal: add-t580-radiance-display-app

## Intent

**Outcome:** The black SM-T580 becomes a dedicated always-on display for radiance (`http://192.168.1.79:8000`): one minimal app that opens straight into the page, stays fullscreen and awake, and recovers on its own from server or network failures.

**In scope:**

- A minimal Android app in this repository (its first code): a single-activity fullscreen `WebView` loading the hardcoded radiance URL, rendered by the device's system WebView (`com.android.webview` 151, Chromium-based) — no bundled engine.
- Always-on behaviors: keep-screen-on while foregrounded, immersive (status/nav bars hidden), back button intercepted so the app cannot be accidentally left.
- Self-healing: retry with backoff on load failure; recover automatically when the server or network returns.
- WebView configured for a modern JS app: JavaScript on, DOM storage on, cookies accepted and persisted; cleartext HTTP allowed **only** for `192.168.1.79` via a network-security-config.
- Minimal Gradle (Kotlin) project committed to the repo; JDK + Android command-line tools installed on the host.
- Sideload: debug-signed APK installed via `adb install` over USB onto the black unit (serial `52038eabb840a3dd`).

**Out of scope:**

- Boot-time autostart / becoming the default launcher (explicitly declined by the owner).
- URL configuration UI — the URL is a hardcoded constant.
- The white unit (the same APK would install on it later; not part of this change).
- Device-level kiosk lockdown (no device-owner provisioning, no safe-mode disabling).
- Touch lockdown — touch input stays enabled.

**Success:**

- `adb install` on the black T580 succeeds; launching the app opens straight into radiance, fullscreen, no bars.
- The screen does not sleep while the app is up.
- Restarting the radiance server or dropping Wi-Fi: the page recovers on its own.
- radiance's localStorage/cookies survive an app restart.

**Decisions:**

1. System WebView, not a bundled engine — verified present and healthy on the device (exploration, 2026-12-17).
2. Always-on display behaviors, but manual launch only (no boot autostart).
3. No periodic auto-reload — radiance self-updates via `setInterval`; the app only retries on failure. If long-uptime degradation appears on the 2 GB tablet, a daily silent reload is a one-line addition later.
4. Debug signing is sufficient for sideloading — no release keystore.
5. Cleartext HTTP allowed via network-security-config scoped to `192.168.1.79`, not a blanket `usesCleartextTraffic`.
6. Gradle project committed to the repository; host toolchain installation is part of the work.

**Assumptions:**

- Hardcoded URL, no settings screen (owner confirmed the dedicated-display intent; a settings UI was not requested).
- The tablet may be touched (radiance could be interactive); touch input stays enabled either way.
- Back button intercepted (does not exit the app).

## Why

The black SM-T580 — freshly brought to LineageOS 19.1 by the archived change `2026-12-13-upgrade-black-sm-t580-to-lineageos-19-1` — is an idle spare, and the owner serves "radiance" at `http://192.168.1.79:8000` on the LAN. A purpose-built single-URL display app turns the tablet into a dedicated, always-on panel for it, without the chrome, notifications, and accidental exits of a general browser.

## What Changes

- Adds a single-module Android Gradle project (Kotlin) at the repository root: an `app/` module with one activity and a pure retry-backoff helper, plus the Gradle wrapper and `.gitignore`.
- Adds the app's manifest, a network-security-config scoped to the radiance host, and minimal resources.
- Adds `scripts/on-device-checks.sh`, a small adb-based acceptance-check script for the installed app.
- Installs OpenJDK 17 and Android command-line tools on the Pop!_OS host (today only `adb` 1.0.41 is present).
- Builds a debug-signed APK and installs it on the black SM-T580 via `adb install`; no system changes on the device.
- No changes to existing repository content — `changes/` records are untouched, and no living spec exists to modify.

## Capabilities

### New Capabilities

- `radiance-display`: dedicated single-URL display behavior on the black SM-T580 — fullscreen radiance rendering, always-on, self-healing load retries, scoped cleartext HTTP, web-storage persistence, and no accidental exit.

### Modified Capabilities

- None — `changes/specs/` is empty (no living specs exist), so every requirement is ADDED and no baselines are needed.

## Impact

- Affected code: new `app/` module, Gradle build files, `scripts/on-device-checks.sh` at the repository root (the repository's first code).
- Affected living specs: none exist; the `radiance-display` capability is introduced by this change's delta and becomes a living spec at archive time.
- Device (black SM-T580, `52038eabb840a3dd`): gains one debug-signed app (`org.sammy.radiance`); no system changes, no data wipe, nothing irreversible; uninstalling the app fully reverts the device side.
- Host (Pop!_OS): OpenJDK 17 + Android SDK packages installed (~2–3 GB); existing tooling (adb, samloader-rs, backups) untouched.