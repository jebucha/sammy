# Design: add-url-settings

## Context

The Radiance Display app (`org.sammy.radiance`, black SM-T580) shows one URL, hardcoded as `RADIANCE_URL` in `MainActivity.kt` and referenced at four load sites (initial `onResume` load, network-recovery retry, renderer-gone rebuild, scheduled retry). The app is a zero-dependency, single-activity, fullscreen immersive WebView with back consumed and self-healing retries (living spec `radiance-display`; archived design decisions 4–9). Its DHCP-assigned target IP makes the hardcoded URL fragile — the archived design recorded a configurable URL as the known follow-up. The new settings surface must fit the app's existing character: no UI framework, programmatic views, pure testable helpers, adb-driven acceptance checks, and no change to the display's always-on behavior.

## Goals / Non-Goals

**Goals:**

- The owner changes the displayed URL from the tablet, with the change applied immediately and persisted across restarts and reboots.
- A hidden, accidental-fire-resistant entry gesture into a minimal settings screen.
- Cleartext HTTP keeps working for any URL the owner sets (the motivating DHCP scenario).
- Existing display behaviors (always-on, immersive, self-healing, no accidental exit) are untouched and re-proven by regression.

**Non-Goals:**

- Any setting besides the URL; per-host cleartext allowlist management; settings reachable via adb/intent; changes to the white unit; boot autostart.

## Decisions

### 1. SharedPreferences as the URL store

A single key `radiance_url` in a private `SharedPreferences` ("radiance_prefs"), default `http://192.168.1.79:8000/` (a `DEFAULT_URL` constant). Chosen for zero dependencies and automatic persistence across app restarts and reboots; the debug-signed app keeps its data across `adb install -r` upgrades (same debug key — archived design decision 9), so an owner-set URL survives the upgrade to 0.2.0.

### 2. One load path, URL-logged

All four load sites go through a single `loadRadiance(url)` helper in `MainActivity` that (a) records the URL in a `currentUrl` field and (b) logs `load: <url>` at info level under tag `RadianceDisplay` before calling `webView.loadUrl`. `onResume` reloads when no page ever loaded — exactly as in 0.1.0, a plain reload with no retry-state reset — **or** when the stored URL differs from `currentUrl`; on the URL-change path only, it first cancels the pending retry and resets `retryAttempts`/`lastLoadFailed` so stale-URL backoff state cannot leak into the new URL. Keeping the never-loaded path byte-identical to 0.1.0 preserves the self-healing behavior the proposal lists as out of scope. The URL log marker is the scriptable evidence for T-012 (which URL the app is actually loading) and useful troubleshooting evidence going forward.

### 3. SettingsActivity: plain Activity, programmatic UI

A plain `android.app.Activity` (no AppCompat — consistent with the app's zero-dependency style) with a programmatic layout: a vertical `LinearLayout` holding an `EditText` pre-filled with the stored URL (`R.id.url_field`), an inline error `TextView` (hidden until needed, `R.id.url_error` — asserted by T-013 via `uiautomator dump`), and a Save `Button` (`R.id.save_button`). The ids are defined in `res/values/ids.xml` — programmatic views cannot define `@+id/…` inline; `R.id.*` must exist as a resource, and named ids are what the acceptance script targets. Window stays non-immersive (system bars and soft keyboard visible); back exits Settings to the display — the "no accidental exit" requirement governs the display, not the transient settings screen. Save flow: validate (decision 5) → invalid shows the inline error and stays; valid persists (decision 1) and `finish()`es, letting `MainActivity.onResume` apply the change (decision 2). `android:exported="false"`, no intent filter — entry is gesture-only (owner decision); the acceptance script always enters through the gesture.

### 4. Entry gesture: ~3 s hold anywhere, custom timer in `dispatchTouchEvent`

`MainActivity` overrides `dispatchTouchEvent` and feeds a hand-rolled hold detector: on `ACTION_DOWN` start a 3 000 ms `postDelayed` callback; cancel on `ACTION_UP`, `ACTION_CANCEL`, or movement beyond touch-slop; when it fires, open `SettingsActivity` (guarded by a `settingsOpening` flag reset in `onResume`, so the gesture cannot stack two settings instances). `dispatchTouchEvent` sees touches before the WebView consumes them, so the gesture works over page content. The standard `GestureDetector` long-press is deliberately NOT used: its ~500 ms timeout collides with WebView text selection/context menus. Residual risk: on a page with selectable text, the selection UI can appear during the hold; the 3 s timer still fires and Settings opens above it — if that proves noisy on radiance, `webView.isLongClickable = false` is a one-line follow-up.

### 5. Pure URL validator

`UrlValidation.kt`: `fun validateRadianceUrl(raw: String): String?` — trims the input, requires scheme `http` or `https` (case-insensitive) and a non-empty host (parsed with `java.net.URI`; a `URISyntaxException` yields `null`), and returns the trimmed URL or `null`. Pure like `RetryBackoff`, so it is unit-tested directly (T-015): accepts `http://`/`https://` URLs with a non-empty host including uppercase schemes, accepts and returns trimmed input with surrounding whitespace; rejects empty/whitespace-only, missing scheme, other schemes (e.g. `ftp://`), missing host, and malformed URIs (e.g. an internal space). The settings screen shows an inline error (`url_error`) and does not save on `null` (owner decision 4); the end-to-end rejection path is asserted by T-013.

### 6. Cleartext app-wide; scoped exception removed

`network_security_config.xml` becomes base-config `cleartextTrafficPermitted="true"` with the `192.168.1.79` `<domain-config>` deleted entirely. Rationale (owner decision 2, exploration 2026-12-18): the kiosk is LAN-only, and a host-scoped allowlist cannot cover a DHCP-reassigned IP without a rebuild — the scenario this change exists for. The network security config cannot express "any host on the LAN", so app-wide is the only config that makes URL changes actually work. T-008's structural assertion is retired; T-014 asserts the new structure (base permits, zero domain-configs).

### 7. Acceptance script: three new subcommands

`scripts/on-device-checks.sh` gains `settings-gesture` (T-011), `settings-invalid` (T-013), and `change-url` (T-012), reusing the existing hardening (wake + conditional keyguard dismiss) and the `RADIANCE_SERIAL` convention. The script's `RADIANCE_URL` variable and its "Must match RADIANCE_URL in MainActivity.kt" comment are updated in the same pass: the MainActivity constant is removed by this change, so the variable becomes the script's copy of the app's `DEFAULT_URL` (comment references it); `recover-server` keeps deriving its outage host from it. `settings-gesture`: simulate the hold with `input swipe <cx> <cy> <cx> <cy> 3500`, assert the resumed activity is `org.sammy.radiance/.SettingsActivity` and the field shows the stored URL (`uiautomator dump`), then `KEYCODE_BACK` asserts `MainActivity` resumed. `settings-invalid`: enter via the gesture, clear the field, type an invalid value, tap Save, assert the inline error is displayed (`url_error` visible with text) and the stored URL is unchanged. `change-url`: (a) clear the pre-filled field (`KEYCODE_MOVE_END` + `KEYCODE_DEL` loop sized to the current content — appending to the valid pre-filled URL could otherwise leave it valid), type an invalid value, Save, assert the inline error and the unchanged stored URL; (b) type `http://192.168.1.79:8000/?src=settings-check` (no spaces — `input text`-safe), Save, assert the `load:` marker for the new URL in logcat; (c) force-stop + relaunch, assert the new URL loads again; (d) `adb reboot`, wait for the device, `am start` the app (it does not autostart), assert the new URL loads again; (e) restore the default URL through the same UI path and assert the restored load. Logcat is cleared (`logcat -c`) before every marker-assertion phase so no assertion can match a stale entry — the pattern the existing `persist` check already uses. Field/button targeting uses `uiautomator dump` bounds (never fixed coordinates). A `stored_url` helper reads the prefs XML via `run-as` (the debug build is debuggable); a missing file or missing key means the default URL — an upgrade from 0.1.0 has no prefs file until the first successful Save. If `run-as` is unavailable, the script falls back to `adb root` + direct read of `/data/data/org.sammy.radiance/shared_prefs/radiance_prefs.xml`, installing an EXIT trap that runs `adb unroot` on every exit path before the escalation — the `rs_restore` pattern the existing recover-server check uses (validation VD-6 of the previous change). `change-url` runs last in the acceptance sequence: it temporarily changes the stored URL and restores it by design. The usage line lists the new subcommands.

### 8. Version bump

`versionCode` 2, `versionName` "0.2.0" — same identifier scheme as archived design decision 9.

## Risks / Trade-offs

- **Cleartext allowed app-wide** (weaker than the retired scoping) → owner-approved for a LAN-only kiosk displaying trusted content; the device stays on the home LAN; HTTPS URLs keep working; the trade-off and the approval are recorded in the spec delta's REMOVED requirement (Reason section), with the replacement recorded in its Migration note.
- **Hold gesture vs. web content long-press behavior** (text selection, context menus) → 3 s threshold makes accidental fires unlikely; radiance is a self-updating dashboard with no known long-press interactions (assumption); one-line fallback (`isLongClickable = false`) if noisy.
- **Garbage stored URL bypassing UI validation** (e.g. hand-edited prefs) → `WebView.loadUrl` fires `onReceivedError` and the existing self-healing retry loop takes over; Settings stays reachable by gesture to correct it; no crash path identified.
- **Script typing into the settings field** (`input text` limits: no spaces, IME must accept focus) → test URL contains no spaces; the script asserts the *stored* value via prefs read rather than trusting the typed text; if the soft keyboard misbehaves over adb, the run can fall back to a `uiautomator`-driven input path and record the deviation.
- **Settings screen briefly shows system bars** (non-immersive) → intentional and transient; immersive mode is re-applied on return to the display (`onResume`/`onWindowFocusChanged` unchanged).

## Migration Plan

None needed. Upgrade path is `adb install -r` (0.1.0 → 0.2.0): the same debug key signs both, so app data — including any URL the owner has set — is preserved; fresh installs get the default `http://192.168.1.79:8000/`. Rollback is reinstalling the previous APK — a versionCode downgrade (2 → 1), so it needs `adb install -r -d` or an uninstall first (uninstall clears stored preferences, resetting the URL to the default) — plus a git revert of the code commit.

## Test Strategy

**Runner:** Gradle (JVM unit tests via `:app:testDebugUnitTest`) and bash (`scripts/on-device-checks.sh`, adb-based; steps requiring human observation are marked in the task log)
**Full-suite command:** `JAVA_HOME=~/.local/share/java/jdk-17 ./gradlew :app:testDebugUnitTest :app:assembleDebug` — `java` is not on PATH on this host (archived as-built D1); every Gradle invocation needs that `JAVA_HOME`
**Prerequisites:**
- `cmd: ~/.local/share/java/jdk-17/bin/java -version`
- `cmd: adb -s 52038eabb840a3dd get-state`
- `cmd: curl -fsS -m 5 -o /dev/null http://192.168.1.79:8000/`
- `cmd: python3 --version` (T-014's structural check parses the network-security-config as XML)

Test placement: T-006 and T-015 are JVM unit tests run by the full suite on the host; T-014 is a host-side structural check (python3); the remaining Test Requirements (T-001…T-005, T-007, T-009…T-013) are on-device checks run in the acceptance tasks via `scripts/on-device-checks.sh`; T-008 is retired. The acceptance tasks re-run every existing on-device subcommand (`install`, `launch`, `rotate`, `display`, `back`, `recover`, `recover-server`, `persist`) plus the new ones (`settings-gesture`, `settings-invalid`, `change-url`), so every pre-existing on-device check is re-proven; `change-url` runs last because it temporarily changes the stored URL and restores it by design.
