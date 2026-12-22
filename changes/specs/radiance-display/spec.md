# Spec: radiance-display

## Purpose

Introduces the repository's first software capability: a dedicated single-URL display app on the black SM-T580 that keeps the radiance web app (`http://192.168.1.79:8000/`) on screen fullscreen, awake, and self-healing, with no browser chrome and no accidental exits.

### Requirement: Dedicated radiance display
The app SHALL, on launch, display the configured radiance URL — the URL stored in the app's settings, defaulting to `http://192.168.1.79:8000/` — as its sole content, fullscreen, with the status and navigation bars hidden, and SHALL render it through the device's system WebView.

#### Scenario: Cold launch
- **WHEN** the app is launched from the launcher
- **THEN** radiance renders fullscreen with no status or navigation bar

**Test Requirement**
- **ID:** T-RADIANCE-DISPLAY-001
- **File:** scripts/on-device-checks.sh::launch
- **Command:** `./scripts/on-device-checks.sh launch`
- **Pass:** exit code 0 — `am start` succeeds and `org.sammy.radiance/.MainActivity` is the resumed activity; the captured screencap shows radiance with no system bars (visual confirmation recorded in the task log)

#### Scenario: Rotation keeps the page loaded
- **WHEN** the tablet is rotated while radiance is displayed
- **THEN** radiance remains displayed without a reload or blank frame, and the bars stay hidden

**Test Requirement**
- **ID:** T-RADIANCE-DISPLAY-002
- **File:** scripts/on-device-checks.sh::rotate
- **Command:** `./scripts/on-device-checks.sh rotate`
- **Pass:** exit code 0 — after `user_rotation` is changed via adb and screencaps are taken, the resumed activity is still `org.sammy.radiance`, the screencap shows radiance content, and logcat (tag `RadianceDisplay`) shows no new page-load event since before the rotation

### Requirement: Always-on while displayed
The app SHALL keep the screen on for as long as it is in the foreground, regardless of the system screen-timeout setting.

#### Scenario: Idle beyond the screen timeout
- **WHEN** the app has been foregrounded longer than the device's configured screen-off timeout with no user interaction
- **THEN** the screen remains on and radiance remains displayed

**Test Requirement**
- **ID:** T-RADIANCE-DISPLAY-003
- **File:** scripts/on-device-checks.sh::display
- **Command:** `./scripts/on-device-checks.sh display`
- **Pass:** exit code 0 — after waiting past `screen_off_timeout`, `dumpsys power` reports the device awake and the screencap shows radiance on a lit screen

### Requirement: Self-healing load
The app SHALL recover from failed loads without user action: it SHALL retry with capped exponential backoff, and retry immediately when network connectivity returns.

#### Scenario: Wi-Fi drops while displayed
- **WHEN** the tablet loses Wi-Fi and then regains it while the app is foregrounded
- **THEN** radiance reloads on its own without user interaction

**Test Requirement**
- **ID:** T-RADIANCE-DISPLAY-004
- **File:** scripts/on-device-checks.sh::recover
- **Command:** `./scripts/on-device-checks.sh recover`
- **Pass:** exit code 0 — the script disables the tablet Wi-Fi, re-enables it, and the app's load-success log marker (tag `RadianceDisplay`) reappears in logcat within the script's timeout, with a screencap showing radiance

#### Scenario: Server unreachable, then restored
- **WHEN** the radiance server at 192.168.1.79 is down while the app is displayed, and is later restarted
- **THEN** the app keeps retrying with backoff and the page loads again without user interaction once the server returns

**Test Requirement**
- **ID:** T-RADIANCE-DISPLAY-005
- **File:** scripts/on-device-checks.sh::recover-server
- **Command:** `./scripts/on-device-checks.sh recover-server`
- **Pass:** exit code 0 — logcat shows retry-attempt markers (tag `RadianceDisplay`) while the server is down and a load-success marker after the owner restarts it, within the script's timeout

#### Scenario: Repeated failures are capped and reset
- **WHEN** consecutive load failures accumulate
- **THEN** the retry delay grows exponentially but is capped at 30 seconds, and resets to the initial delay after a successful load

**Test Requirement**
- **ID:** T-RADIANCE-DISPLAY-006
- **File:** app/src/test/java/org/sammy/radiance/RetryBackoffTest.kt::retryBackoffIsCappedAndResets
- **Command:** `./gradlew :app:testDebugUnitTest`
- **Pass:** exit code 0

### Requirement: Web content support
The WebView SHALL run radiance with JavaScript enabled, DOM storage enabled, and cookies accepted and persisted across app restarts.

#### Scenario: radiance state survives an app restart
- **WHEN** radiance has stored state (localStorage or a session cookie), the app is force-stopped, and it is relaunched
- **THEN** the stored state is still present and radiance behaves as before the restart

**Test Requirement**
- **ID:** T-RADIANCE-DISPLAY-007
- **File:** scripts/on-device-checks.sh::persist
- **Command:** `./scripts/on-device-checks.sh persist`
- **Pass:** exit code 0 — after force-stop and relaunch, the resumed activity is `org.sammy.radiance` and the screencap shows the previously stored radiance state (manual comparison against the pre-restart screencap, recorded in the task log)

### Requirement: No accidental exit
The app SHALL NOT leave the foreground in response to a back press or back gesture.

#### Scenario: Back press
- **WHEN** the back button is pressed (or the back gesture performed) while the app is displayed
- **THEN** radiance remains displayed and the app stays in the foreground

**Test Requirement**
- **ID:** T-RADIANCE-DISPLAY-009
- **File:** scripts/on-device-checks.sh::back
- **Command:** `./scripts/on-device-checks.sh back`
- **Pass:** exit code 0 — after `input keyevent KEYCODE_BACK`, the resumed activity is still `org.sammy.radiance`

### Requirement: Sideloadable APK
The change SHALL produce a debug-signed APK that installs via `adb install` on the black SM-T580 (Android 12L, SDK 32) and launches as the device's dedicated display.

#### Scenario: Build and install on the target device
- **WHEN** the debug APK is built and installed over the existing USB connection
- **THEN** `adb install` reports Success and the app is launchable

**Test Requirement**
- **ID:** T-RADIANCE-DISPLAY-010
- **File:** scripts/on-device-checks.sh::install
- **Command:** `./gradlew :app:assembleDebug && ./scripts/on-device-checks.sh install`
- **Pass:** exit code 0 — the build produces `app/build/outputs/apk/debug/app-debug.apk` and `adb install` prints `Success`

### Requirement: Configurable radiance URL
The app SHALL display the radiance URL stored in its persistent settings (default `http://192.168.1.79:8000/`) and SHALL provide a settings screen — reachable from the display by a hold gesture — in which the owner can replace the URL. The app SHALL validate the entered URL before storing it and SHALL use the stored URL for every load: initial, retry, renderer rebuild, and resume.

#### Scenario: Hold gesture opens the settings screen
- **WHEN** the owner holds a finger on the display for about three seconds without moving it or interacting otherwise
- **THEN** the settings screen opens above the display showing the currently stored URL, and pressing back there returns to the display

**Test Requirement**
- **ID:** T-RADIANCE-DISPLAY-011
- **File:** scripts/on-device-checks.sh::settings-gesture
- **Command:** `./scripts/on-device-checks.sh settings-gesture`
- **Pass:** exit code 0 — the script simulates a ~3.5 s hold at screen center with `input swipe`, the resumed activity becomes `org.sammy.radiance/.SettingsActivity` with the stored URL shown in the field, and after `KEYCODE_BACK` the resumed activity is `org.sammy.radiance/.MainActivity`

#### Scenario: Saving a new URL reloads the display and survives a restart
- **WHEN** the owner enters a valid different URL in the settings screen and saves
- **THEN** the settings screen closes, the display immediately loads the new URL, and after a force-stop and relaunch the new URL is loaded again

**Test Requirement**
- **ID:** T-RADIANCE-DISPLAY-012
- **File:** scripts/on-device-checks.sh::change-url
- **Command:** `./scripts/on-device-checks.sh change-url`
- **Pass:** exit code 0 — through the settings UI the script (a) clears the pre-filled field, saves an invalid URL, and asserts the inline error is displayed and the stored URL is unchanged (a missing prefs file counts as the default URL), (b) saves the valid changed URL `http://192.168.1.79:8000/?src=settings-check` and asserts a load of the new URL in logcat (tag `RadianceDisplay`; logcat cleared before the phase so the marker cannot match a stale entry) and the updated value in the app's SharedPreferences (read via `run-as`, with an `adb root` fallback that unroots on every exit path), (c) force-stops and relaunches and asserts the new URL loads again, (d) reboots the tablet, launches the app, and asserts the new URL loads again, and (e) restores the default URL through the same UI path and asserts the restored load

#### Scenario: Invalid URL rejected without changing the stored URL
- **WHEN** the owner enters a value that is not an `http://` or `https://` URL with a non-empty host and saves
- **THEN** the settings screen shows an inline error and the stored URL is unchanged

**Test Requirement**
- **ID:** T-RADIANCE-DISPLAY-013
- **File:** scripts/on-device-checks.sh::settings-invalid
- **Command:** `./scripts/on-device-checks.sh settings-invalid`
- **Pass:** exit code 0 — the check clears the pre-filled field, enters an invalid value, taps Save, and asserts via `uiautomator dump` that the inline error is displayed and that the stored URL is unchanged (prefs read; a missing file or key counts as the default URL)

#### Scenario: Malformed input rejected by the validator
- **WHEN** a value that is not an `http://` or `https://` URL with a non-empty host is presented to the URL validator
- **THEN** the validator returns no URL for it

**Test Requirement**
- **ID:** T-RADIANCE-DISPLAY-015
- **File:** app/src/test/java/org/sammy/radiance/UrlValidationTest.kt::urlValidationAcceptsHttpAndHttpsAndRejectsInvalid
- **Command:** `./gradlew :app:testDebugUnitTest`
- **Pass:** exit code 0 — the pure validator accepts `http://`/`https://` URLs with a non-empty host (scheme case-insensitive) and returns surrounding whitespace trimmed, and rejects empty/whitespace-only input, missing scheme, other schemes (e.g. `ftp://`), missing host, and malformed URIs (e.g. an internal space)

### Requirement: Cleartext HTTP
The app SHALL permit cleartext HTTP to any host through a network security config that permits cleartext in its base config, and SHALL NOT carry host-scoped domain exceptions.

#### Scenario: Cleartext permitted in the network security config
- **WHEN** the app's network security config is inspected
- **THEN** it permits cleartext by default in the base config and contains no domain-config entries

**Test Requirement**
- **ID:** T-RADIANCE-DISPLAY-014
- **File:** app/src/main/res/xml/network_security_config.xml::cleartext-permitted-app-wide
- **Command:** `python3 -c "import xml.etree.ElementTree as E,sys; r=E.parse('app/src/main/res/xml/network_security_config.xml').getroot(); b=r.find('base-config'); d=r.findall('domain-config'); sys.exit(0 if (b is not None and b.get('cleartextTrafficPermitted')=='true' and len(d)==0) else 1)"`
- **Pass:** exit code 0 — the parsed XML permits cleartext in the base config and contains zero `<domain-config>` elements (the assertion reads the XML structure, not just text presence); runtime load proof: T-RADIANCE-DISPLAY-001
### Requirement: Settings gesture discoverability
The app SHALL show a hint explaining the hold gesture when the hint-shown flag is absent from its settings and SHALL NOT show it again once the flag is set; SHALL show a hold-progress indicator while a hold is in progress and remove it when the hold ends; and SHALL treat a held finger as still holding — completing the hold and opening Settings — when it stays within the hold movement tolerance of its press point, cancelling the hold when the finger moves beyond the tolerance. The tolerance is 48 dp on either axis from the press point (per axis, not radial), computed in px from the device's display density.

#### Scenario: First-run hint shown once
- **WHEN** the app is launched while the hint-shown flag is absent — a fresh install, or the first launch after upgrading to this version
- **THEN** a hint overlay explaining the hold gesture appears above the display, is dismissed by the first touch or after 8 seconds, and never appears again on later launches

**Test Requirement**
- **ID:** T-RADIANCE-DISPLAY-016
- **File:** scripts/on-device-checks.sh::first-run-hint
- **Command:** `./scripts/on-device-checks.sh first-run-hint`
- **Pass:** exit code 0 — the check first fails if the stored URL is not the default, because `pm clear` would reset it (design decision 5); after `pm clear` (a true first launch) and launch, a `uiautomator dump` within 8 s of launch shows the hint text; an `input tap` dismisses the hint (a later dump shows no hint text) while the display stays resumed; after force-stop and relaunch the hint is absent from the dump

#### Scenario: Hold-progress indicator visible during a hold
- **WHEN** the owner presses and holds a finger on the display
- **THEN** a small semi-transparent hold-progress indicator appears at the touch point, above the fingertip, and fills over the hold duration, and it is gone once the hold ends, the finger lifts, or Settings opens

**Test Requirement**
- **ID:** T-RADIANCE-DISPLAY-017
- **File:** scripts/on-device-checks.sh::hold-progress
- **Command:** `./scripts/on-device-checks.sh hold-progress`
- **Pass:** exit code 0 — starting from the display (not a stale Settings screen, via `ensure_display_foreground`), baseline screencaps calibrate the chart-drift noise floor in the expected indicator box; with a ~3.5 s hold injected in the background, a screencap at ~1.6 s shows the box — a 44 dp ring centered on the touch point's x with its bottom 80 dp above the fingertip, ±20 px margin — changed by ≥ noise + 600 pixels: the indicator is present at the expected position, above the touch point. After the hold completes, `org.sammy.radiance/.SettingsActivity` is the resumed activity, and after back to the display the box shows no ring-level change; a separate sub-timeout hold (~800 ms) likewise leaves no ring-level change after the finger lifts. (A mid-hold `uiautomator dump` is deliberately not used: the page's continuous chart rendering makes the dump wait 2.8–10.5 s for UI idle — longer than the 3 s hold window, measured 2026-12-18 — while `screencap` captures without waiting. The `hold_progress` named id and contentDescription remain for accessibility tooling. The arc's visual fill is pixel-level: verified by the owner's observation task, not by this check — design decision 5.)

#### Scenario: Hold fires with slight finger drift, cancels with a deliberate move
- **WHEN** the owner holds a finger on the display and it drifts slightly — as happens when the radiance charts try to turn the press into a drag — or moves deliberately beyond the tolerance
- **THEN** a hold whose finger stays within 48 dp on each axis of its press point still opens Settings, and a hold that moves beyond the tolerance on either axis is cancelled and Settings does not open

**Test Requirement**
- **ID:** T-RADIANCE-DISPLAY-018
- **File:** scripts/on-device-checks.sh::hold-drift
- **Command:** `./scripts/on-device-checks.sh hold-drift`
- **Pass:** exit code 0 — starting from the display, a hold injected with a small drift (~40 px, within tolerance) opens Settings and back returns to the display; a hold injected with a large drift (~400 px, beyond tolerance) does not open Settings and `org.sammy.radiance/.MainActivity` stays resumed

#### Scenario: Movement tolerance is per-axis and density-converted
- **WHEN** the movement-tolerance helper is given drift distances against a px tolerance
- **THEN** it reports the finger within tolerance only when neither axis exceeds the tolerance, and it converts the 48 dp tolerance to px by multiplying the display density

**Test Requirement**
- **ID:** T-RADIANCE-DISPLAY-019
- **File:** app/src/test/java/org/sammy/radiance/HoldToleranceTest.kt::holdToleranceIsPerAxisAndDensityConverted
- **Command:** `./gradlew :app:testDebugUnitTest`
- **Pass:** exit code 0 — the pure helper accepts drift whose each axis is within tolerance (including diagonal drift with both axes inside), rejects drift beyond tolerance on either axis alone, and converts 48 dp at density 2.0 to 96 px
