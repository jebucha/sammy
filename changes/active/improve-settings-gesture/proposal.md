# Proposal: improve-settings-gesture

## Intent

**Outcome:** The owner can open the Settings screen reliably by holding, without having to remember an invisible gesture, while viewers of the kiosk are given no permanent Settings entry point.
**In scope:** A one-time first-run hint that teaches the hold gesture; a subtle hold-progress indicator; hold robustness over the interactive radiance charts.
**Out of scope:** Any permanent, viewer-visible Settings affordance; changing the gesture's shape or duration (still a ~3 s hold); alternate triggers; the URL-setting behavior itself (shipped and validated in `add-url-settings`).
**Success:** The owner opens Settings confidently with a hold over the charts; the hint is seen once on first run and never again.
**Decisions:** Keep the hidden ~3 s hold as the sole trigger — solve discoverability with a one-time hint, not a visible cue. In-hold feedback is a subtle progress ring at the touch point, not a loud animation. The hint shows once per install (a persisted flag set when it is shown) — the owner explicitly chose this over a hint that reappears when unused.
**Assumptions:** The ~3 s hold duration is unchanged. The movement tolerance widens from touch-slop to a fixed generous radius (48 dp) so slight finger drift — what turns a press into a chart drag — no longer cancels the hold; a deliberate drag still cancels it.

## Why

The hold gesture is the only path to Settings and is completely invisible — nothing teaches it and nothing confirms a hold is registering — and over the radiance dashboard's uplot charts a press tends to become a chart drag with slight finger movement, which cancels the hold before it fires (observed during `add-url-settings` validation).

## What Changes

- A one-time hint overlay ("Hold anywhere for ~3 seconds to open Settings"), shown when its flag is absent — on a fresh install, and once after upgrading — dismissed by the first touch or an 8-second auto-dismiss, and never shown again (persisted flag).
- A subtle hold-progress indicator (a small circular ring) at the touch point during a hold, filling over the 3 s hold duration; removed on release, cancel, or Settings opening.
- The hold's movement tolerance widens from touch-slop to a per-axis 48 dp (48 dp on either axis of the press point), so slight finger drift over the charts no longer cancels it; deliberate movement still cancels.
- Three new on-device checks: `first-run-hint`, `hold-progress`, `hold-drift`.

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `radiance-display`: gains one new requirement, "Settings gesture discoverability" — the one-time first-run hint, the hold-progress indicator, and the chart-tolerant hold. The existing "Configurable radiance URL" requirement keeps its trigger and outcome (same ~3 s hold, same settings screen); the new requirement relaxes movement cancellation so slight finger drift no longer cancels the hold.

## Impact

- Affected code: `app/src/main/java/org/sammy/radiance/MainActivity.kt` (content root, touch handling, hint + indicator overlays), new `HoldProgressView.kt` and pure `HoldTolerance.kt` (+ its JVM unit test), `app/src/main/res/values/strings.xml` + `colors.xml` + `ids.xml`, `app/build.gradle.kts` (version bump to 0.3.0 / versionCode 3), `scripts/on-device-checks.sh` (three new subcommands).
- Affected living specs: `radiance-display` (one requirement added; no existing requirement reworded).
- The radiance server (`http://192.168.1.79:8000/`) and the web app are not touched — the fix is entirely app-side.
