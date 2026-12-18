# Exploration: configurable URL for the Radiance Display app

- **Date:** 2026-12-18
- **Proposed change name:** `add-url-settings`
- **Status:** explored, intent confirmed by owner — handed off to `propose-change`

## Request

Examine the best way to add a basic Settings option to the Radiance Display
application, allowing a change of the displayed URL.

## Findings (verified 2026-12-18)

- The URL is a single hardcoded constant, `RADIANCE_URL =
  "http://192.168.1.79:8000/"` (`app/src/main/java/org/sammy/radiance/MainActivity.kt`),
  referenced at the initial load, the network-recovery retry, the
  renderer-gone rebuild, and `onResume`.
- This is the known follow-up the original design flagged: the radiance IP is
  DHCP-assigned, so a change forces a rebuild until the URL is configurable
  (`changes/archive/2026-12-17-add-t580-radiance-display-app/design.md`,
  Risks). The original exploration had explicitly ruled out a URL settings UI.
- The app has zero dependencies (plain `Activity` + `WebView`, no AndroidX),
  so a settings screen is either hand-rolled or introduces the first
  dependency.
- Cleartext HTTP is permitted only to `192.168.1.79` via
  `app/src/main/res/xml/network_security_config.xml`, asserted structurally by
  spec test T-RADIANCE-DISPLAY-008. A URL change to a different plain-HTTP
  host would be blocked by the platform unless the config is broadened —
  otherwise the feature would not fix the DHCP scenario it exists for.
- The app has no chrome and consumes back (`MainActivity.onBackPressed`), so
  there is no natural way to reach any settings UI; the entry point is a real
  design question.
- `onResume` reloads only when no page ever loaded, so a URL change needs an
  explicit reload path.

## Intent (confirmed by owner 2026-12-18)

**Outcome:** the owner can re-point the dedicated display at a new radiance
URL (e.g. when DHCP changes `192.168.1.79`) from the tablet itself — no
rebuild, no reinstall, no computer.

### In scope

- URL persisted in `SharedPreferences`, defaulting to
  `http://192.168.1.79:8000/`; the app reads the stored URL everywhere the
  constant is used today (initial load, retry, renderer-rebuild, `onResume`).
- A basic `SettingsActivity`: one URL field pre-filled with the current value,
  Save button, inline validation error; on save → persist → return to the
  display, which immediately reloads the new URL.
- Hidden entry gesture: a long hold (~3 s) anywhere on the display opens
  Settings — detected in `MainActivity`'s `dispatchTouchEvent` so it works
  over WebView content (no visible chrome; back stays consumed).
- Network security config changed to permit cleartext app-wide
  (`base-config cleartextTrafficPermitted="true"`), replacing the
  `192.168.1.79`-scoped exception; spec requirement and test
  T-RADIANCE-DISPLAY-008 revised accordingly.
- URL validation as a pure, unit-tested function (matching the `RetryBackoff`
  style); version bump.

### Out of scope

- Any settings beyond the URL; per-host cleartext allowlist management; the
  white unit; boot autostart; changes to self-healing, immersive mode, or
  back-consumption behavior.

### Success

- Long-press opens Settings; a valid new URL reloads the display; the new URL
  survives app restart and reboot; invalid input is rejected inline without
  changing the URL; existing on-device checks still pass (with T-008 revised);
  unit tests pass.

### Decisions

1. Entry point: hidden gesture + in-app screen (owner chose).
2. Cleartext: allowed app-wide; the scoped-cleartext requirement is retired
   (owner chose).
3. Gesture: ~3 s hold anywhere (recommended — the standard ~500 ms long-press
   timeout would collide with WebView text selection).
4. Validation: must start with `http://` or `https://` and have a non-empty
   host; invalid input shows an inline error and is not saved (recommended).
5. Save applies immediately: persist + reload + return to display (recommended).

### Assumptions

- radiance has no long-press interactions, so the hold gesture will not
  collide with web content (prior exploration describes it as a
  self-updating dashboard).
- New URLs will remain home-LAN addresses; app-wide cleartext is acceptable
  on this LAN-only kiosk.
- The default stays `http://192.168.1.79:8000/` for fresh installs.

## Tooling at the gate

- Config `changes/config.yaml` (from the 2026-12-17 setup) validated and
  reused unchanged: version 1, roles implementer/auditors/validators, runner
  `opencode` v2.5.1 installed with stored OpenRouter login; no personal
  config present.
- Implementer: primary (Qwen4 35B A3B, this session). Auditors:
  `openrouter/deepseek/deepseek-v4.1-flash-1214`,
  `openrouter/meta/muse-ember-1.1`. Validator:
  `openrouter/deepseek/deepseek-v4.1-flash-1214` — all via headless opencode
  CLI with the read-only reviewer config.
- OpenRouter approved by the owner for this run's audit/validation reviews.
- No credential files in the project and no symlinks (verified); reviewers
  can read the project's files.
- Working tree clean at `1587b27`; no manual pauses expected.

## Handoff

Proceed with `propose-change` as `add-url-settings`.
