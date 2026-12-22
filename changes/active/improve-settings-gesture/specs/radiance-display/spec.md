# Spec Delta: radiance-display

## Purpose

The hidden hold gesture is the only path to Settings, but it is undiscoverable (nothing teaches it, nothing confirms a hold is registering) and unreliable over the interactive radiance charts (slight finger drift cancels it). This delta adds a one-time first-run hint, a hold-progress indicator, and a chart-tolerant hold — with no permanent viewer-visible affordance. The existing "Hold gesture opens the settings screen" scenario's "without moving it" describes the no-movement happy path, which remains valid; the new requirement adds the drift allowance.

## ADDED Requirements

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
