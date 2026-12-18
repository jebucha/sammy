# Tasks: add-url-settings

## 1. Pure validation

- [x] 1.1 `app/src/main/java/org/sammy/radiance/UrlValidation.kt`: pure `validateRadianceUrl(raw: String): String?` — trims, requires `http`/`https` scheme (case-insensitive) and non-empty host via `java.net.URI`, returns the trimmed URL or null (`URISyntaxException` → null). Plus `app/src/test/java/org/sammy/radiance/UrlValidationTest.kt::urlValidationAcceptsHttpAndHttpsAndRejectsInvalid` (T-RADIANCE-DISPLAY-015): accepts `http://192.168.1.79:8000/` and `https://example.org/app`, accepts uppercase schemes (`HTTP://`, `HtTpS://`), accepts and returns trimmed input with surrounding whitespace; rejects empty/whitespace-only, no scheme (`192.168.1.79:8000`), other scheme (`ftp://192.168.1.79/`), missing host (`http:///`), and malformed URIs (internal space, e.g. `http://192.168.1.79:8000/ /`).

## 2. App changes

- [x] 2.1 `MainActivity.kt` — URL store + single load path: `SharedPreferences` ("radiance_prefs", key `radiance_url`, default `http://192.168.1.79:8000/` per `DEFAULT_URL` constant); replace the `RADIANCE_URL` constant usages at all four load sites (initial `onResume` load, network-callback retry, scheduled retry, `rebuildWebView`) with a `loadRadiance(url)` helper that records `currentUrl` and logs `load: <url>` (tag `RadianceDisplay`); `onResume` reloads when no page ever loaded (plain reload, retry state untouched — 0.1.0 semantics preserved) or when the stored URL differs from `currentUrl`, the latter first cancelling the pending retry and resetting `retryAttempts`/`lastLoadFailed` (design decision 2).
- [x] 2.2 `SettingsActivity.kt` + manifest entry (`android:exported="false"`, no intent filter) + new `app/src/main/res/values/ids.xml` defining `url_field`, `url_error`, `save_button` (programmatic views reference `R.id.*`; named ids are the script's `uiautomator` targets): programmatic vertical layout — `EditText` `R.id.url_field` pre-filled with the stored URL, hidden inline-error `TextView` `R.id.url_error`, Save `Button` `R.id.save_button`; non-immersive platform theme (system bars + soft keyboard visible); Save validates via `UrlValidation` — invalid shows `url_error` and stays, valid persists to the prefs (design decision 1) and `finish()`es; strings added to `res/values/strings.xml` (field label, save, invalid-URL error, settings title).
- [x] 2.3 `MainActivity.kt` — hold gesture: `dispatchTouchEvent` override feeding a custom ~3 000 ms hold timer (started on `ACTION_DOWN`, cancelled on `ACTION_UP`/`ACTION_CANCEL`/movement beyond touch-slop; NOT the ~500 ms GestureDetector long-press — design decision 4); `settingsOpening` guard flag reset in `onResume`; on fire, start `SettingsActivity`.
- [x] 2.4 `app/src/main/res/xml/network_security_config.xml`: base-config `cleartextTrafficPermitted="true"`; delete the `192.168.1.79` `<domain-config>`; update the file comment to reference T-RADIANCE-DISPLAY-014 (design decision 6).
- [x] 2.5 `app/build.gradle.kts`: `versionCode = 2`, `versionName = "0.2.0"`.

## 3. Acceptance script

- [x] 3.1 `scripts/on-device-checks.sh` — constant/comment update + `settings-gesture` subcommand (T-RADIANCE-DISPLAY-011): update the script's `RADIANCE_URL` variable and its "Must match RADIANCE_URL in MainActivity.kt" comment — task 2.1 removes that constant, so the variable becomes the script's copy of the app's `DEFAULT_URL` (comment references it; `recover-server` keeps deriving its outage host from it) (design decision 7); reuse the wake + conditional keyguard-dismiss hardening; simulate the hold with `input swipe <cx> <cy> <cx> <cy> 3500`; assert the resumed activity is `org.sammy.radiance/.SettingsActivity` and the field shows the stored URL (`uiautomator dump`); `KEYCODE_BACK`; assert `org.sammy.radiance/.MainActivity` resumed. Update the usage text.
- [x] 3.2 `scripts/on-device-checks.sh` — `settings-invalid` subcommand (T-RADIANCE-DISPLAY-013): enter Settings via the hold gesture; target the field through `uiautomator dump` bounds; clear the field (`KEYCODE_MOVE_END` + `KEYCODE_DEL` loop); type an invalid value; tap Save; assert the inline error is displayed (`R.id.url_error` visible with text) and the stored URL is unchanged (via the `stored_url` helper of task 3.3) (design decision 7).
- [x] 3.3 `scripts/on-device-checks.sh` — `change-url` subcommand (T-RADIANCE-DISPLAY-012) + shared `stored_url` helper: the helper reads `shared_prefs/radiance_prefs.xml` via `run-as org.sammy.radiance`, treating a missing file or key as the default URL (an upgrade from 0.1.0 has no prefs file until the first successful Save); if `run-as` is unavailable, fall back to `adb root` + direct read, installing an EXIT trap that runs `adb unroot` on every exit path before the escalation (the `rs_restore` pattern). Phases: (a) clear the field, type an invalid value, Save, assert the inline error and the unchanged stored URL; (b) type `http://192.168.1.79:8000/?src=settings-check`, clear logcat (`logcat -c`) first, Save, assert the `load:` marker for the new URL; (c) force-stop + relaunch, clear logcat, assert the new URL loads again; (d) `adb reboot`, wait for the device, `am start` the app (it does not autostart), clear logcat, assert the new URL loads again; (e) restore the default URL through the same UI path, assert the restored load. Field/button targeting through `uiautomator dump` bounds (never fixed coordinates) (design decision 7).

## 4. Verification (host)

- [x] 4.1 Run the full suite: `JAVA_HOME=~/.local/share/java/jdk-17 ./gradlew :app:testDebugUnitTest :app:assembleDebug` — green (RetryBackoffTest + UrlValidationTest); run the T-RADIANCE-DISPLAY-014 structural check (the spec command) — exit 0; record the APK's size and SHA-256.

## 5. Install + on-device acceptance (black SM-T580, serial `52038eabb840a3dd`)

Order: regression first, new checks after; `change-url` runs last — it temporarily changes the stored URL and restores it by design.

- [x] 5.1 `./scripts/on-device-checks.sh install` — `adb install -r` reports `Success` over the 0.1.0 install (T-RADIANCE-DISPLAY-010); confirm app data survived (stored URL, if any, unchanged).
- [x] 5.2 Regression — re-run every existing on-device subcommand (proposal success: "existing on-device checks still pass"): `launch` (T-001), `rotate` (T-002), `display` (T-003), `back` (T-009), `recover` (T-004), `recover-server` (T-005), `persist` (T-007) — all exit 0.
- [x] 5.3 `./scripts/on-device-checks.sh settings-gesture` — hold gesture opens Settings with the stored URL; back returns to the display (T-RADIANCE-DISPLAY-011).
- [x] 5.4 `./scripts/on-device-checks.sh settings-invalid` — invalid value → inline error displayed, stored URL unchanged (T-RADIANCE-DISPLAY-013).
- [x] 5.5 `./scripts/on-device-checks.sh change-url` — invalid input rejected inline; valid change loads, survives app restart and device reboot; default restored (T-RADIANCE-DISPLAY-012).

## 6. Record + commit

- [x] 6.1 Write `as-built.md` in this change folder: acceptance results 5.1–5.5 with evidence paths, deviations from this design, and the device's prefs-read mechanism actually used (`run-as` vs `adb root`).
- [x] 6.2 Commit to git: project code + `scripts/on-device-checks.sh` + this change's workflow files (build outputs excluded via `.gitignore`). — Owner commits per the run rules; the run flips the checkbox once the commit lands.
