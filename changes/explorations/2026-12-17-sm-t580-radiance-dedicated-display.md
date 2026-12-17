# Exploration: SM-T580 radiance dedicated display app

- **Date:** 2026-12-17
- **Proposed change name:** `add-t580-radiance-display-app`
- **Status:** explored, intent confirmed by owner — handed off to `propose-change`

## Request

Build a simple Android app for the black SM-T580 that displays
`http://192.168.1.79:8000` — in effect a dedicated web browser for a single
URL, sideloaded as an APK.

## Findings (verified 2026-12-17)

### Device

- Black SM-T580 (`gtaxlwifi`, serial `52038eabb840a3dd`) connected over USB,
  running LineageOS 19.1 (Android 12L, SDK 32) — the result of the archived
  change `2026-12-13-upgrade-black-sm-t580-to-lineageos-19-1`.
- System WebView present and healthy: `com.android.webview` 151.0.7922.71
  (AOSP/Chromium-based; on LineageOS it updates with the ROM rather than via
  Play). Multiprocess enabled, `dumpsys webviewupdate` reports a clean state.

### Host (Pop!_OS)

- `adb` 1.0.41 present (`/usr/lib/android-sdk/platform-tools`).
- No JDK, no Gradle, no Android SDK platforms/build-tools, no `apksigner` —
  installing a minimal build toolchain (JDK + Android command-line tools) is
  part of the work.

### Target URL

- `http://192.168.1.79:8000` serves "radiance": a single-page JS app (inline
  scripts, CSP `connect-src 'self'`, dark/light theme support).
- Self-updates via `setInterval` (no WebSocket/EventSource) — the app does
  not need a refresh timer.
- Uses `localStorage` — WebView DOM storage is off by default and must be
  explicitly enabled.
- Cleartext HTTP: Android blocks cleartext by default since API 28 — the app
  must allow it, scoped to this host via a network security config.

### Repository

- No code and no living specs yet (`changes/specs/` holds only `.gitkeep`) —
  this change would be the repository's first code.

## Intent (confirmed by owner 2026-12-17)

**Outcome:** the black SM-T580 becomes a dedicated always-on display for
radiance.

### In scope

- A minimal Android app in this repository: a single activity hosting a
  fullscreen `WebView` on the radiance URL, rendering via the system WebView
  already on the device — no bundled engine.
- Always-on behavior: screen stays awake while the app is foregrounded,
  status/nav bars hidden (immersive), back button intercepted so the app
  cannot be accidentally left.
- Self-healing: on load failure (server down, Wi-Fi drop) retry until the
  page loads again; no user action needed.
- WebView configured for a modern JS app: JavaScript on, DOM storage on,
  cookies accepted and persisted (survive restarts), cleartext HTTP allowed
  scoped to `192.168.1.79` via network-security-config.
- Build path: minimal Gradle project committed to the repo; host gets JDK +
  Android command-line tools installed.
- Sideload: debug-signed APK via `adb install` over the existing USB
  connection.

### Out of scope

- Boot-time autostart / becoming the default launcher (explicitly declined).
- URL configuration UI — the URL is a hardcoded constant.
- The white unit (same APK would install on it later; not part of this
  change).
- Device-level kiosk lockdown (no device-owner provisioning, no safe-mode
  disabling).
- Touch lockdown — touch input stays enabled.

### Success

- `adb install` on the black T580 succeeds; the app opens straight into
  radiance, fullscreen, no bars.
- Screen does not sleep while the app is up.
- Restarting the radiance server or dropping Wi-Fi: the page recovers on its
  own.
- radiance's localStorage/cookies survive an app restart.

### Decisions

1. System WebView, not a bundled engine — verified present and healthy on
   the device.
2. Always-on display behaviors, but manual launch only (no boot autostart).
3. No periodic auto-reload — radiance updates itself via `setInterval`; the
   app only retries on failure. If the 2 GB tablet shows degradation over
   long uptimes, a daily silent reload is a one-line addition later.
4. Debug signing is sufficient for sideloading — no release keystore.
5. Cleartext HTTP allowed via network-security-config scoped to
   `192.168.1.79`, not a blanket `usesCleartextTraffic`.
6. Gradle project committed to the repository; host toolchain installation
   is part of the work.

### Assumptions

- Hardcoded URL, no settings screen.
- Tablet may be touched (radiance could be interactive); touch input stays
  enabled either way.
- Back button intercepted (does not exit the app).

## Handoff

Proceed with `propose-change` as `add-t580-radiance-display-app`.