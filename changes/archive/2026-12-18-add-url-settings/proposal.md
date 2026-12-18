# Proposal: add-url-settings

## Intent

**Outcome:** The owner can re-point the dedicated SM-T580 display at a new radiance URL (e.g. when DHCP changes `192.168.1.79`) from the tablet itself — no rebuild, no reinstall, no computer. This closes the known follow-up recorded in the archived design of `add-t580-radiance-display-app` ("a configurable URL as the known follow-up").

**In scope:**

- URL persisted in `SharedPreferences`, defaulting to `http://192.168.1.79:8000/`; the app reads the stored URL everywhere the hardcoded constant is used today (initial load, retry, renderer rebuild, `onResume`).
- A basic `SettingsActivity`: one URL field pre-filled with the current value, Save button, inline validation error; on save → persist → return to the display, which immediately reloads the new URL.
- Hidden entry gesture: a long hold (~3 s) anywhere on the display opens Settings — detected in `MainActivity`'s `dispatchTouchEvent` so it works over WebView content (no visible chrome; back stays consumed on the display).
- Network security config changed to permit cleartext app-wide (`base-config cleartextTrafficPermitted="true"`), replacing the `192.168.1.79`-scoped exception; spec requirement "Scoped cleartext HTTP" removed, test T-008 retired.
- URL validation as a pure, unit-tested function (matching the `RetryBackoff` style); version bump to 0.2.0.

**Out of scope:**

- Any settings beyond the URL (no per-host cleartext allowlist management, no other options).
- adb/intent launching of the settings screen (gesture-only entry, owner chose).
- The white unit; boot autostart; changes to self-healing, immersive mode, or back-consumption behavior on the display.

**Success:**

- Long-press on the display opens Settings; a valid new URL reloads the display immediately.
- The new URL survives app restart and reboot; invalid input is rejected inline without changing the URL.
- Existing on-device checks still pass (with T-008 retired and replaced); unit tests pass.

**Decisions:**

1. Entry point: hidden gesture + in-app screen (owner chose, 2026-12-18).
2. Cleartext: allowed app-wide; the scoped-cleartext requirement is retired (owner chose, 2026-12-18).
3. Gesture: ~3 s hold anywhere (recommended — the standard ~500 ms long-press timeout would collide with WebView text selection).
4. Validation: must start with `http://` or `https://` and have a non-empty host; invalid input shows an inline error and is not saved (recommended).
5. Save applies immediately: persist + reload + return to display (recommended).

**Assumptions:**

- radiance has no long-press interactions, so the hold gesture will not collide with web content (prior exploration describes it as a self-updating dashboard).
- New URLs will remain home-LAN addresses; app-wide cleartext is acceptable on this LAN-only kiosk.
- The default stays `http://192.168.1.79:8000/` for fresh installs.

## Why

The radiance server's IP is DHCP-assigned; today a change forces a rebuild and reinstall of the display app because the URL is a hardcoded constant (`RADIANCE_URL` in `MainActivity.kt`). The archived design explicitly recorded a configurable URL as the known follow-up; this change delivers it.

## What Changes

- `MainActivity.kt`: the URL comes from `SharedPreferences` through a single load path that logs the URL on every load attempt; `onResume` reloads when the stored URL differs from the loaded one; a ~3 s hold-anywhere gesture (custom timer in `dispatchTouchEvent`) opens the settings screen.
- New `SettingsActivity.kt`: programmatic single-field UI (EditText pre-filled with the stored URL, inline error text, Save button), plain platform theme with system bars visible, `android:exported="false"`; manifest entry; strings added.
- New `UrlValidation.kt`: pure validation function (http/https + non-empty host) + `UrlValidationTest.kt` (T-015).
- `network_security_config.xml`: base config permits cleartext; the `192.168.1.79` domain-config is removed (T-014 replaces T-008).
- `scripts/on-device-checks.sh`: new subcommands `settings-gesture` (T-011), `settings-invalid` (T-013), and `change-url` (T-012); usage updated.
- `app/build.gradle.kts`: `versionCode` 2, `versionName` "0.2.0".
- Living spec `radiance-display`: requirement "Dedicated radiance display" modified (configured URL), "Scoped cleartext HTTP" removed, "Configurable radiance URL" and "Cleartext HTTP" added; baseline captured.

## Capabilities

### New Capabilities

- None.

### Modified Capabilities

- `radiance-display`: the display URL becomes owner-configurable via a gesture-reached settings screen with persistence and validation; the cleartext-HTTP requirement changes from host-scoped to app-wide (spec delta in `specs/radiance-display/spec.md`).

## Impact

- Affected code: `app/src/main/java/org/sammy/radiance/` (`MainActivity.kt`, new `SettingsActivity.kt`, new `UrlValidation.kt`), `app/src/test/java/org/sammy/radiance/UrlValidationTest.kt`, `app/src/main/AndroidManifest.xml`, `app/src/main/res/xml/network_security_config.xml`, `app/src/main/res/values/strings.xml`, new `app/src/main/res/values/ids.xml`, `app/build.gradle.kts`, `scripts/on-device-checks.sh`.
- Affected living specs: `radiance-display` (modified requirement, removed requirement, two added requirements; baseline at `baseline/radiance-display/spec.md`).
- Device (black SM-T580, `52038eabb840a3dd`): upgraded via `adb install -r` — app data (including any stored URL) is preserved; fresh installs get the default URL. No system changes; uninstalling the app fully reverts the device side.
- Host: no new tooling beyond what `add-t580-radiance-display-app` installed.
