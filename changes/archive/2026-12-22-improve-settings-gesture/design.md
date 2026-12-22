# Design: improve-settings-gesture

## Context

The Radiance Display app (`org.sammy.radiance`, black SM-T580) is a zero-dependency, single-activity immersive WebView (living spec `radiance-display`). Settings is reachable only through a hidden ~3 s hold gesture in `MainActivity.dispatchTouchEvent`: `ACTION_DOWN` posts `openSettingsOnHold` after `HOLD_TIMEOUT_MS = 3000`; `ACTION_UP`/`ACTION_CANCEL` or movement beyond `scaledTouchSlop` cancel it; a `settingsOpening` flag prevents stacking. Three weaknesses: nothing teaches the gesture; there is zero in-hold feedback; and the touch-slop tolerance is too tight for a real finger over the dashboard's uplot charts, where a press tends to become a chart drag with slight finger movement that cancels the hold (observed during `add-url-settings` validation). The fix must preserve the deliberate design decision that the gesture stays hidden from viewers.

## Goals / Non-Goals

**Goals:**
- Teach the gesture once: a first-run hint, shown once per install, then suppressed forever.
- Show that a hold is registering: a subtle hold-progress indicator during the hold.
- Make the hold fire reliably over chart content: tolerate slight finger drift; still cancel deliberate movement.
- Keep the app zero-dependency, programmatic-UI, and adb-testable.

**Non-Goals:**
- No permanent viewer-visible Settings affordance — the gesture stays hidden.
- No change to the ~3 s duration or the single-hold shape; no alternate triggers.
- No changes to the radiance web app or server (a permanent fixture).
- No reappear-when-unused hint model (explicitly rejected by the owner).

## Decisions

### 1. One-time hint: shown when the flag is absent, flag set when shown
When the `radiance_prefs` flag `settings_hint_shown` is absent, `onCreate` shows a small semi-transparent overlay (programmatic `TextView`, bottom-center) reading "Hold anywhere for ~3 seconds to open Settings" and sets the flag immediately, so the hint shows exactly once per install — even if the process dies before dismissal. The normative trigger is flag-absence: a fresh install, and once after upgrading to this version (existing installs lack the flag — harmless, the owner knows the gesture). The hint dismisses on the first `ACTION_DOWN` anywhere or after the 8 s auto-timeout (both durations are normative and carried in the spec). The overlay is non-clickable and non-focusable, so it never intercepts page touches. The T-016 check exercises the first-touch dismissal path (tap → hint gone) plus suppression across relaunch; the 8 s timeout path is exercised by the owner's observation task. Rationale: "once, suppressed forever" is the owner's confirmed model; setting the flag at show time makes "once" literal.

### 2. Hold-progress indicator: a small ring at the touch point
A new `HoldProgressView` (custom `View`, ~44 dp — "subtle" is defined by these concrete size/opacity criteria): a faint track circle (`#55808080`) plus an arc sweeping 360° over `HOLD_TIMEOUT_MS` via `ValueAnimator`. The arc is an opaque light core (`#FFFFFFFF`) over a semi-transparent dark halo (`#99000000`) so the fill reads on either page theme — the radiance page renders in dark or light (built during implementation; validation VD-2 aligned this wording). It exposes `setProgress(f)`, `animateHold(durationMs)`, and `cancelHold()` (stops the animator and resets progress); `MainActivity` owns the view reference and calls `cancelHold()` on every removal path. Positioned centered on the touch point, offset ~80 dp above the fingertip so the finger does not cover it, clamped to the window bounds. Removed on `ACTION_UP`/`ACTION_CANCEL`, tolerance-cancel, hold completion, or Settings opening. It carries the named id `hold_progress` in `ids.xml` (house pattern: named ids for programmatic views) plus `contentDescription` "Hold progress indicator" and `importantForAccessibility = View.IMPORTANT_FOR_ACCESSIBILITY_YES` (the real Kotlin property) for accessibility tooling. It is a non-clickable, non-focusable sibling above the WebView. Rationale: proximity to the touch point proves the hold is registering at that spot; the T-017 check verifies presence and position by screencap geometry (decision 5) — a mid-hold hierarchy dump cannot land inside the 3 s window on this device.

### 3. Content root becomes a FrameLayout; overlays are WebView siblings
`rebuildWebView()` calls `setContentView(webView)`, which would destroy any overlay added with `addContentView`. Instead, `onCreate` sets a `FrameLayout` content root holding the WebView, and the hint/hold-progress indicator are added and removed as siblings on top. `rebuildWebView` swaps only the WebView child. Rationale: minimal and robust; the WebView stays the bottom layer so touches reach it normally.

### 4. Chart-proof hold: per-axis 48 dp tolerance in a pure helper
The hold cancels only when the finger moves beyond the tolerance from the `ACTION_DOWN` point, evaluated **per axis** — cancel when `|dx| > tolerance` or `|dy| > tolerance` — matching the existing code's per-axis touch-slop check (pattern consistency); the spec wording is aligned ("48 dp on either axis", not radial). The tolerance lives in a new pure object `HoldTolerance` (`MOVE_TOLERANCE_DP = 48f`, `tolerancePx(density) = MOVE_TOLERANCE_DP * density`, `withinTolerance(dxPx, dyPx, tolerancePx)`), following the `UrlValidation`/`RetryBackoff` pure-helper pattern and pinned by a JVM unit test (T-019) — this catches a wrong dp→px conversion or geometry, which coarse on-device px drifts alone cannot. The px value is computed in `MainActivity` via the existing `by lazy` pattern (evaluated on first touch, when the context is attached — a field initializer would recreate the unattached-context first-launch crash recorded as archived as-built D2). `ACTION_UP`/`ACTION_CANCEL` still cancel (system-level interruptions), and the `settingsOpening` guard is unchanged. Rationale: touch-slop (~8–16 dp) is smaller than typical real-finger drift during a 3 s press; chart drags begin with exactly that kind of drift. 48 dp (~1 cm) is several times worst-case drift yet far below any deliberate drag, so a viewer dragging a chart cannot fire the gesture, while a held finger survives chart hijack attempts. A slow drag that stays inside the tolerance on both axes for the full 3 s does open Settings — intended ("the hold works over the charts"); T-018 pins both sides. The `ViewConfiguration` lazy and now-unused imports are removed with the old check.

### 5. Testing: four test requirements, bounded captures, full regression
`first-run-hint` (T-016): preflight — the check fails if the stored URL (existing `stored_url` helper) is not the default, because `pm clear` is irreversible for app data (stored URL, cookies, DOM storage): the production state is the default URL, which `change-url` restores, and the check must never silently wipe a custom URL. Then `pm clear` (a true first launch) → launch → `uiautomator dump` within 8 s shows the hint → `input tap` dismisses it (dump: gone, display still resumed) → force-stop + relaunch → hint absent. `hold-progress` (T-017): preconditions via `wake_screen` + `ensure_display_foreground` — the helper documented for hold subcommands; `ensure_app_foreground` is package-only and would accept a stale `SettingsActivity` (archived as-built D3). The ~3.5 s hold is injected with `input swipe` in the background (the house injection; `input motionevent` exists on this build but its events were never observed to reach the app and a stuck injected pointer corrupted later swipes — measured 2026-12-18, so the checks never use it). The mid-hold capture is a **screencap box-diff**, not a hierarchy dump: the radiance page renders continuously (chart animation), so `uiautomator dump` waits 2.8–10.5 s for UI idle — longer than the 3 s hold window (measured 2026-12-18) — while `screencap` captures without waiting. Two baseline screencaps calibrate the chart-drift noise floor in the expected indicator box (44 dp ring centered on the touch point's x, bottom 80 dp above the fingertip, ±20 px margin — geometry mirroring `HoldProgressView`); a capture at ~1.6 s must show the box changed by ≥ noise + 600 pixels (observed: signal 795–1351, noise 0). The arc's visual fill is pixel-level: it is verified by the owner's observation task (task 3.4), not by the check. Settings opening and removal after back are asserted, plus a separate ~800 ms sub-timeout hold leaving no ring-level change after lift (removal-on-lift). `hold-drift` (T-018): same display preconditions; small-drift hold (~40 px, inside tolerance) opens Settings; large-drift hold (~400 px, beyond tolerance) does not and the display stays resumed. `HoldTolerance` (T-019): JVM unit test per decision 4. Regression: the FULL existing set — `launch`, `rotate`, `display`, `back`, `recover`, `recover-server`, `persist`, `settings-gesture`, then `change-url` last — because the content-root change (decision 3) and the hint overlay touch every display check's path; the first post-upgrade `launch`/`persist` screencap may include the hint overlay within its 8 s window (expected, not a failure).

## Risks / Trade-offs

- The hint is briefly visible to viewers on first launch → small, auto-dismissing within 8 s, once per install; owner-accepted trade-off.
- The hint overlay may appear in `launch`/`persist` screencaps taken within 8 s of an upgrade install → expected within the window; subsequent runs are clean.
- Wider tolerance could let an unusual sustained drag fire the gesture → the 3 s near-stationary requirement plus the per-axis 48 dp cap; T-018 proves a deliberate drag does not fire, and T-019 pins the tolerance semantics.
- Overlays could intercept page touches → non-clickable, non-focusable siblings; the full regression set (task 3.3) re-proves the page, display, and settings flows end to end after the content-root change.
- A mid-hold `uiautomator dump` cannot land inside the 3 s hold window (the page's continuous chart rendering keeps the UI from idle: dumps measured 2.8–10.5 s) → T-017 verifies the indicator by screencap box-diff with a noise-floor-calibrated threshold (decision 5); it fails clearly if the indicator is never observed.
- `pm clear` resets app data (URL, cookies, DOM storage) → preflight guard fails the check rather than wiping a custom URL; documented in decision 5.
- The indicator covers a small part of the chart during a hold → ~44 dp, semi-transparent, gone the instant the finger lifts.

## Migration Plan

None needed beyond a normal install: the hint appears once on the first launch after this version (existing installs lack the flag — harmless, the owner knows the gesture). Rollback: reinstalling the previous 0.2.0 APK is a versionCode downgrade (3 → 2) and needs `adb install -r -d` or uninstall-first; uninstall resets the stored URL to the default and clears the hint flag (the hint would show again — harmless). Version bump: versionCode 2 → 3, versionName 0.2.0 → 0.3.0. The owner commits; this run never commits, pushes, or archives.

## Test Strategy

**Runner:** Gradle (JVM unit tests via `:app:testDebugUnitTest`) and bash (`scripts/on-device-checks.sh`, adb-based; steps requiring human observation are marked in the task log)
**Full-suite command:** `JAVA_HOME=~/.local/share/java/jdk-17 ./gradlew :app:testDebugUnitTest :app:assembleDebug` — `java` is not on PATH on this host; every Gradle invocation needs that `JAVA_HOME`
**Prerequisites:**
- `cmd: ~/.local/share/java/jdk-17/bin/java -version`
- `cmd: adb -s 52038eabb840a3dd get-state`
- `cmd: curl -fsS -m 5 -o /dev/null http://192.168.1.79:8000/`
- `cmd: python3 --version`
- `cmd: command -v pngtopnm` (netpbm — `png_box_diff` converts screencaps for the T-017 box-diff)
