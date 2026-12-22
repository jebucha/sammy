# As built: improve-settings-gesture

Recorded 2026-12-18 during the acceptance run; archived 2026-12-22. Companion to `design.md`, `tasks.md`, the resolved audit reports in `audits/`, and the validation report in `validations/`.

## What was built

The Radiance Display app (`org.sammy.radiance`, versionName 0.3.0 / versionCode 3) made the hidden ~3 s hold gesture discoverable and reliable, with no permanent viewer-visible affordance: a one-time first-run hint (shown while the hint-shown flag is absent; dismissed by the first touch or after 8 s; never again once the flag is set), a hold-progress indicator (a ~44 dp ring 80 dp above the fingertip that fills over the hold and is removed on every removal path), and a chart-proof hold (a held finger survives drift up to 48 dp on either axis of its press point; beyond that the hold cancels). The gesture's shape and 3 s duration are unchanged. All existing display behavior is untouched and re-proven by the full regression.

Delivered / changed files:

- `app/src/main/java/org/sammy/radiance/HoldProgressView.kt` (new) — the ring: faint track (`hold_progress_track` `#55808080`), dark halo (`hold_progress_halo` `#99000000`) under an opaque light arc (`hold_progress_arc` `#FFFFFFFF`), `ValueAnimator` 360° sweep over `HOLD_TIMEOUT_MS`; `setProgress(f)` / `animateHold(durationMs)` / `cancelHold()`; named id `hold_progress`, contentDescription "Hold progress indicator", `IMPORTANT_FOR_ACCESSIBILITY_YES`; non-clickable, non-focusable.
- `app/src/main/java/org/sammy/radiance/HoldTolerance.kt` (new) — pure helper: `MOVE_TOLERANCE_DP = 48f`, `tolerancePx(density)`, `withinTolerance(dxPx, dyPx, tolerancePx)` (per axis, not radial).
- `app/src/main/java/org/sammy/radiance/MainActivity.kt` — FrameLayout content root (WebView stays the bottom layer; overlays are siblings); per-axis tolerance check in `dispatchTouchEvent` with the tolerance computed lazily on first touch (dp→px via display density); hint lifecycle (flag set at show time, first-touch dismissal, 8 s auto-dismiss); indicator show/cancel on every removal path (ACTION_UP/CANCEL, tolerance cancel, hold completion, Settings opening); `onDestroy` cleanup.
- `app/src/main/res/values/strings.xml` — `settings_hint` ("Hold anywhere for ~3 seconds to open Settings."), `hold_progress_desc`.
- `app/src/main/res/values/colors.xml` — `hold_progress_track` / `hold_progress_halo` / `hold_progress_arc`, `hint_background`.
- `app/src/main/res/values/ids.xml` — `hold_progress` (house pattern: named ids for programmatic views).
- `app/build.gradle.kts` — `versionCode = 3`, `versionName = "0.3.0"`.
- `app/src/test/java/org/sammy/radiance/HoldToleranceTest.kt` (new) — T-019.
- `scripts/on-device-checks.sh` — `first-run-hint`, `hold-progress`, `hold-drift` subcommands (+ usage entries and dispatch); helpers `touch_center`, `display_density`, `png_box_diff` (screencap box-diff via pngtopnm + python3); `HINT_TEXT` constant.

## APK

- Path: `app/build/outputs/apk/debug/app-debug.apk` (debug-signed, default debug keystore)
- Size: **2,377,850 bytes**
- SHA-256: `9c141f5eb053dc1cb6f01af5d6bd2c18a8d396ab9bf9d90b01603b15de1a7f61`
- Unit tests from this same build are green: `HoldToleranceTest` (1 test, 0 skipped, 0 failures). Full-suite command: `JAVA_HOME=~/.local/share/java/jdk-17 ./gradlew :app:testDebugUnitTest :app:assembleDebug` (`java` is not on `PATH` — archived as-built D1 of `add-url-settings`).

## Acceptance results (tasks 3.1–3.4)

Evidence screencaps live in `evidence/` (gitignored; paths relative to repo root). All checks exit 0 on pass.

| Task | Check | Result | Evidence / note |
|---|---|---|---|
| 3.1 | full suite | Pass — `:app:testDebugUnitTest` + `:app:assembleDebug` exit 0 (T-019) | HoldToleranceTest XML: 1 test, 0 skipped, 0 failures |
| 3.2 | `first-run-hint` | Pass — hint in the dump within 8 s (1 attempt); tap-dismissed with the display resumed; suppressed after force-stop + relaunch; marker `first-run hint - shown` seen (T-016) | `evidence/first-run-hint.png` |
| 3.2 | `hold-progress` | Pass ×2 — ring visible at the expected box mid-hold (changed=795/828 vs threshold noise+600 with noise 0); Settings opened; box clean after back and after a sub-timeout hold (post=0, sub=0) (T-017) | `evidence/hp-base1/2.png`, `hp-mid.png`, `hp-post.png`, `hp-sub.png` |
| 3.2 | `hold-drift` | Pass — ~40 px drift opened Settings and back returned; ~400 px drift did not open Settings, display stayed resumed (T-018) | `evidence/hold-drift.png` |
| 3.3 | regression | Pass — 9/9: `launch`, `rotate`, `display` (full 615 s wait), `back`, `recover`, `recover-server`, `persist`, `settings-gesture`, `change-url` (reboot + default-URL restore), 23:31–23:46 UTC | log `/tmp/opencode/regression.log` (ephemeral) |
| 3.4 | owner observation | Pass — the ring visibly fills and reads subtle; the hint shows once and never again; a hold over the charts opens Settings (owner message: "I've validated my end") | recorded in `tasks.md` |

Post-regression fresh re-runs of all three new checks (validation evidence): all exit 0 again.

## Deviations from design / plan

- **D1 — T-017 verifies the indicator by screencap box-diff, not a mid-hold hierarchy dump.** The radiance page renders continuously (chart animation; OpenGLRenderer jank spam), so `uiautomator dump` waits 2.8–10.5 s for UI idle — longer than the 3 s hold window; during an injected swipe, dumps took 3.5–5.2 s and often failed to write at all (measured 2026-12-18). `screencap` captures without waiting. The check computes the expected box from the touch point and `HoldProgressView` constants (44 dp ring centered on the touch point's x, bottom 80 dp above the fingertip, ±20 px margin; density 1.5 → box (907,349)–(1013,455) at screen center), calibrates the chart-drift noise floor with two baseline captures, and asserts the mid-hold capture changed the box by ≥ noise + 600 px (observed signal 795–1351, noise 0). The spec delta, design (decisions 2/5, Risks, prerequisites), and tasks were updated to match during implementation — a feasibility-driven mechanism change. The `hold_progress` named id and contentDescription remain for accessibility tooling.
- **D2 — `input motionevent` is banned on this build.** Its events were never observed to reach the app (no log markers, no ring in any dump), and a stuck injected pointer from it corrupted later swipe holds: one `settings-gesture` run failed with "Settings did not open" until `am force-stop` + fresh launch made the identical hold succeed — state corruption, not a code regression (the regression run's `settings-gesture` passes). All checks inject with `input swipe` only.
- **D3 — indicator colors.** Design decision 2 originally specified "semi-transparent strokes in dark-palette colors"; as built, the arc is an opaque light core (`#FFFFFFFF`) over a semi-transparent dark halo (`#99000000`) on a faint track (`#55808080`), so the fill reads on either page theme — the radiance page renders in dark or light. Design wording aligned post-validation (validation VD-2).
- **D4 — owner-observed items (declared, not machine-asserted).** The 8 s auto-dismiss path and the arc's visual fill are verified by the owner's observation task, not by the checks (spec/design/tasks declare this; validation VD-1). Owner-validated 2026-12-18.
- **D5 — T-016 keeps its dump-based hint assertion; VD-3 deferred.** Right after `pm clear` + launch the page has not started chart rendering, so the dump completes in ~2.7 s (2/2 cycles) — comfortably inside the 8 s hint window. Validation VD-3 noted the dump-loop deadline starts after the screencap/marker steps (worst case on a slow host: a slow FAIL, never a false pass, since the hint is gone after 8 s); re-anchoring the deadline would trade that safe behavior for a new false-FAIL risk on slow cycles. Recorded as optional polish, not applied.

## Operational notes

- The owner validated task 3.4 while the regression's `display` check was in its 615 s quiet window; no check was disturbed (all nine passed).
- The radiance server (`http://192.168.1.79:8000/`) is a permanent fixture: nothing in the app or the checks stops or degrades it. HTTP 200 at every probe during the run.
- Device screen lock stays None — the standing requirement from the `add-url-settings` archive (a credential re-applies at every boot and adb cannot bypass it).
- Commits are the owner's: the implementation + workflow artifacts were committed as `ff7f251` ("Add hold-gesture discoverability (improve-settings-gesture)"); the archive merge (living spec) and this folder move are a separate follow-up commit.
