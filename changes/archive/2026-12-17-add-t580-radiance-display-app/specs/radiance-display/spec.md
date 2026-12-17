# Spec Delta: radiance-display

## Purpose

Introduces the repository's first software capability: a dedicated single-URL display app on the black SM-T580 that keeps the radiance web app (`http://192.168.1.79:8000/`) on screen fullscreen, awake, and self-healing, with no browser chrome and no accidental exits.

## ADDED Requirements

### Requirement: Dedicated radiance display
The app SHALL, on launch, display `http://192.168.1.79:8000/` as its sole content, fullscreen, with the status and navigation bars hidden, and SHALL render it through the device's system WebView.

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

### Requirement: Scoped cleartext HTTP
The app SHALL permit cleartext HTTP only to `192.168.1.79` and SHALL deny cleartext HTTP to all other hosts. The runtime dimension — that radiance actually loads over plain HTTP — is proven by T-RADIANCE-DISPLAY-001 (cold launch); this requirement's scenario proves the scoped configuration itself.

#### Scenario: Cleartext scoped to the radiance host in the network security config
- **WHEN** the app's network security config is inspected
- **THEN** it denies cleartext by default and permits it only within the domain-config scoped to `192.168.1.79`

**Test Requirement**
- **ID:** T-RADIANCE-DISPLAY-008
- **File:** app/src/main/res/xml/network_security_config.xml::cleartext-scoped-to-radiance-host
- **Command:** `python3 -c "import xml.etree.ElementTree as E,sys; r=E.parse('app/src/main/res/xml/network_security_config.xml').getroot(); b=r.find('base-config'); g=[d for d in r.findall('domain-config') if d.get('cleartextTrafficPermitted')=='true']; sys.exit(0 if (b is not None and b.get('cleartextTrafficPermitted')=='false' and len(g)==1 and any((d.text or '').strip()=='192.168.1.79' for d in g[0].findall('domain'))) else 1)"`
- **Pass:** exit code 0 — the parsed XML denies cleartext in the base config, exactly one domain-config grants it, and that grant's `<domain>` list contains `192.168.1.79` (the assertion reads the XML structure, not just text presence); runtime load proof: T-RADIANCE-DISPLAY-001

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