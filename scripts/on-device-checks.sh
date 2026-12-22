#!/usr/bin/env bash
# On-device acceptance checks for the Radiance Display app (black SM-T580).
#
# Usage: on-device-checks.sh <subcommand> [evidence-dir]
#
# Device serial: RADIANCE_SERIAL environment variable (default 52038eabb840a3dd).
# Evidence:      screencaps are written to [evidence-dir] (default ./evidence).
# Exit code:     0 on pass, non-zero on any failed check.
set -euo pipefail

PKG="org.sammy.radiance"
COMPONENT="org.sammy.radiance/.MainActivity"
TAG="RadianceDisplay"
APK="app/build/outputs/apk/debug/app-debug.apk"
SERIAL="${RADIANCE_SERIAL:-52038eabb840a3dd}"
# Script-side copy of the app's default URL (DEFAULT_URL in MainActivity.kt,
# design decision 1); the app itself reads the URL from its SharedPreferences
# at runtime — see the change-url subcommand.
RADIANCE_URL="http://192.168.1.79:8000/"
# Substring of the first-run hint text (settings_hint in strings.xml): the dump
# carries the full sentence; a stable substring keeps the match robust.
HINT_TEXT="Hold anywhere"

SUBCMD="${1:-}"
EVIDENCE_DIR="${2:-evidence}"

usage() {
    cat >&2 <<EOF
Usage: $(basename "$0") <subcommand> [evidence-dir]

Subcommands:
  install          adb install the debug APK (T-RADIANCE-DISPLAY-010)
  launch           cold launch; resumed activity + load-success marker; screencap (T-RADIANCE-DISPLAY-001)
  rotate           force rotation via user_rotation; assert no reload; screencap (T-RADIANCE-DISPLAY-002)
  display          wait past screen_off_timeout; assert device awake; screencap (T-RADIANCE-DISPLAY-003)
  back             KEYCODE_BACK; assert still resumed (T-RADIANCE-DISPLAY-009)
  recover          Wi-Fi off then on; assert load-success marker returns (T-RADIANCE-DISPLAY-004)
  recover-server   simulated server outage (tablet-side iptables block); retry then success markers (T-RADIANCE-DISPLAY-005)
  persist          force-stop + relaunch; before/after screencaps (T-RADIANCE-DISPLAY-007)
  settings-gesture  hold gesture opens Settings; field shows the stored URL; back returns (T-RADIANCE-DISPLAY-011)
  settings-invalid  invalid URL rejected inline; stored URL unchanged (T-RADIANCE-DISPLAY-013)
  first-run-hint    pm clear; hint shown within 8 s; tap dismisses; suppressed after relaunch (T-RADIANCE-DISPLAY-016)
  hold-progress     indicator visible above the touch point during a hold; gone after (T-RADIANCE-DISPLAY-017)
  hold-drift        small finger drift still opens Settings; deliberate drift does not (T-RADIANCE-DISPLAY-018)
  change-url        full URL-change cycle: invalid rejected, change persists across restart and reboot, default restored (T-RADIANCE-DISPLAY-012)

Device serial: RADIANCE_SERIAL env var (default $SERIAL)
Evidence dir:  [evidence-dir] (default ./evidence)
EOF
    exit 2
}

log()  { printf '[on-device-checks] %s\n' "$*"; }
fail() { printf '[on-device-checks] FAIL: %s\n' "$*" >&2; exit 1; }

dev()    { adb -s "$SERIAL" "$@"; }
sh_dev() { dev shell "$@"; }

require_device() {
    dev get-state >/dev/null 2>&1 || fail "device '$SERIAL' not found or not authorized (adb get-state)"
}

require_app_installed() {
    sh_dev pm path "$PKG" >/dev/null 2>&1 || fail "$PKG is not installed (run: $(basename "$0") install)"
}

focus_line() {
    dev shell dumpsys window 2>/dev/null | tr -d '\r' | grep -E 'mCurrentFocus|mFocusedApp' | head -2 || true
}

resumed_ok() {
    # Match on mFocusedApp (the resumed activity record) rather than mCurrentFocus:
    # on a dozing/off screen the focus window is the NotificationShade even while
    # the activity is the resumed, foreground app.
    focus_line | grep -q "$PKG"
}

assert_resumed() {
    resumed_ok || fail "resumed activity is not $PKG (current focus: $(focus_line))"
}

activity_foreground() {
    # activity_foreground <SimpleActivityName> — true when the activity is the
    # foreground (resumed) app. The window-focus line shows the component as
    # "pkg/pkg.Activity"; the focused-app line shows "pkg/.Activity" — and on a
    # dozing screen the focus window is NotificationShade while the app stays
    # the focused app (as-built D6 of the previous change), so match either.
    focus_line | grep -q "$PKG/$PKG.$1" || focus_line | grep -q "$PKG/\.$1"
}

wait_foreground() {
    # wait_foreground <SimpleActivityName> <timeout-seconds> — poll until the
    # activity is foreground (post-boot launches can be slow); non-zero on timeout.
    local name="$1" timeout="$2"
    local deadline=$((SECONDS + timeout))
    while (( SECONDS < deadline )); do
        activity_foreground "$name" && return 0
        sleep 2
    done
    activity_foreground "$name"
}

screencap() {
    local name="$1" out
    mkdir -p "$EVIDENCE_DIR"
    out="$EVIDENCE_DIR/${name}.png"
    dev exec-out screencap -p > "$out" || fail "screencap failed"
    [ -s "$out" ] || fail "screencap produced an empty file"
    log "screencap: $out"
}

dev_logcat_tag() {
    sh_dev logcat -d -s "$TAG:V" 2>/dev/null | tr -d '\r' || true
}

wait_for_marker() {
    # wait_for_marker <substring> <timeout-seconds>
    # Fixed-string match: markers are log literals, and the change-url markers
    # contain regex metacharacters (e.g. '?src=').
    local marker="$1"
    local timeout="$2"
    local deadline=$((SECONDS + timeout))
    while (( SECONDS < deadline )); do
        dev_logcat_tag | grep -Fq "$marker" && return 0
        sleep 2
    done
    return 1
}

wake_screen() {
    # am start does not necessarily wake a dozing screen; evidence screencaps and
    # keyevents need the display on. A locked keyguard shows over the app and keeps
    # its window invisible (which also voids FLAG_KEEP_SCREEN_ON), so dismiss it
    # (non-secure lock) when it is showing (owner decision 2026-12-17).
    # Poll both states: right after KEYCODE_WAKEUP the keyguard can still be
    # animating in, so a one-shot check races it (observed 2026-12-18: the dump
    # then captured the SystemUI scrim and no app view).
    local i
    for ((i = 0; i < 5; i++)); do
        dev shell dumpsys power 2>/dev/null | tr -d '\r' | grep -q 'mWakefulness=Awake' && break
        sh_dev input keyevent KEYCODE_WAKEUP >/dev/null 2>&1 || true
        sleep 1
    done
    # Keyguard dismissal: observed 2026-12-18 that adb-only dismissal is not
    # reliable on this tablet (KEYCODE_MENU, swipe-up, and HOME all no-op while
    # a lock is configured), and while the keyguard shows the effective screen
    # timeout is a 10 s WindowManager override. Poll patiently instead: retry
    # KEYCODE_MENU each cycle and allow up to 60 s for a human to unlock by
    # hand; fail clearly when nobody can.
    local deadline=$((SECONDS + 60))
    while (( SECONDS < deadline )); do
        if ! dev shell dumpsys window 2>/dev/null | tr -d '\r' | grep -q 'isKeyguardShowing=true'; then
            return 0
        fi
        sh_dev input keyevent 82 >/dev/null 2>&1 || true
        sleep 2
    done
    fail "keyguard is still showing after 60s of wake attempts — unlock the tablet by hand (or set the screen lock to None) and rerun"
}

ensure_app_foreground() {
    if ! resumed_ok; then
        sh_dev am start -n "$COMPONENT" -W >/dev/null || fail "am start -n $COMPONENT failed"
        sleep 2
    fi
    assert_resumed
}

# --- Settings-screen helpers (design decision 7) -----------------------------

ensure_display_foreground() {
    # Like ensure_app_foreground but asserts MainActivity specifically: the
    # settings subcommands must start the hold gesture from the display, not
    # from a stale SettingsActivity (same package, so resumed_ok matches both).
    if ! activity_foreground MainActivity; then
        sh_dev am start -n "$COMPONENT" -W >/dev/null || fail "am start -n $COMPONENT failed"
        sleep 2
    fi
    activity_foreground MainActivity || fail "MainActivity is not resumed (focus: $(focus_line))"
}

assert_settings_open() {
    activity_foreground SettingsActivity || fail "Settings did not open (focus: $(focus_line))"
}

assert_display_resumed() {
    activity_foreground MainActivity || fail "the display did not resume (focus: $(focus_line))"
}

uia_dump() {
    # The current window hierarchy as XML; retries once (uiautomator dump can
    # fail while the window is still animating).
    local i
    for ((i = 0; i < 2; i++)); do
        if sh_dev uiautomator dump /sdcard/radiance_ui.xml >/dev/null 2>&1; then
            sh_dev cat /sdcard/radiance_ui.xml | tr -d '\r'
            return 0
        fi
        sleep 2
    done
    fail "uiautomator dump failed twice"
}

ui_center() {
    # ui_center <resource-id-name> — "cx cy" of the view's center; reads the
    # window-hierarchy XML on stdin; exits 1 when the view is absent.
    python3 -c '
import sys, re
name = sys.argv[1]
xml = sys.stdin.read()
m = re.search(r"resource-id=\"(?:[^\"]*:id/)?" + re.escape(name) + r"\"[^>]*?bounds=\"\[(\d+),(\d+)\]\[(\d+),(\d+)\]\"", xml)
if not m:
    sys.exit(1)
x1, y1, x2, y2 = map(int, m.groups())
print((x1 + x2) // 2, (y1 + y2) // 2)
' "$1"
}

ui_text() {
    # ui_text <resource-id-name> — the view's text attribute; reads the
    # window-hierarchy XML on stdin; exits 1 when the view is absent. A GONE
    # view is absent from the dump, so presence means the view is visible.
    # The text attribute can precede the resource-id in the node, so the whole
    # node tag is scoped out before extracting the text.
    python3 -c '
import sys, re
name = sys.argv[1]
xml = sys.stdin.read()
m = re.search(r"resource-id=\"(?:[^\"]*:id/)?" + re.escape(name) + r"\"", xml)
if not m:
    sys.exit(1)
start = xml.rfind("<", 0, m.start())
end = xml.find(">", m.end())
node = xml[start:end + 1] if start != -1 and end != -1 else ""
t = re.search(r"text=\"([^\"]*)\"", node)
sys.stdout.write(t.group(1) if t else "")
' "$1"
}

touch_center() {
    # "cx cy" — the content view's center in the coordinate space `input` uses
    # (the rotated logical space); same source as open_settings_via_gesture.
    local xml pos
    xml="$(uia_dump)"
    pos="$(printf '%s' "$xml" | ui_center content)" || return 1
    printf '%s\n' "$pos"
}

display_density() {
    # Display density factor (240 dpi -> 1.5) for dp->px geometry. Density does
    # not change with rotation, unlike the size spaces (see touch_center).
    local dpi
    dpi="$(sh_dev wm density 2>/dev/null | tr -d '\r' | grep -oE '[0-9]+' | head -1)"
    [ -n "$dpi" ] || return 1
    python3 -c "import sys; print(int(sys.argv[1]) / 160.0)" "$dpi"
}

png_box_diff() {
    # png_box_diff <png-a> <png-b> <x0> <y0> <x1> <y1> — count of pixels in the
    # box differing by more than 30 on any channel. Used by the hold-progress
    # check: a mid-hold uiautomator dump cannot land inside the 3 s hold window
    # (the page renders continuously, so the dump waits 2.8-10.5 s for UI idle —
    # measured 2026-12-18), while screencap captures without waiting. Requires
    # pngtopnm (netpbm) and python3, both Test Strategy prerequisites.
    local tmpa tmpb out
    tmpa="$(mktemp "${TMPDIR:-/tmp}/radiance-diff.XXXXXX")"
    tmpb="$(mktemp "${TMPDIR:-/tmp}/radiance-diff.XXXXXX")"
    pngtopnm "$1" > "$tmpa" 2>/dev/null || { rm -f "$tmpa" "$tmpb"; fail "pngtopnm failed on $1 (is netpbm installed?)"; }
    pngtopnm "$2" > "$tmpb" 2>/dev/null || { rm -f "$tmpa" "$tmpb"; fail "pngtopnm failed on $2 (is netpbm installed?)"; }
    out="$(python3 -c '
import sys

def read(path):
    with open(path, "rb") as f:
        header = []
        while len(header) < 4:
            line = f.readline()
            if line.startswith(b"#"):
                continue
            header += line.split()
        w, h = int(header[1]), int(header[2])
        return w, h, f.read()

wa, ha, a = read(sys.argv[1])
wb, hb, b = read(sys.argv[2])
if (wa, ha) != (wb, hb):
    sys.exit("image sizes differ: %dx%d vs %dx%d" % (wa, ha, wb, hb))
x0, y0, x1, y1 = (int(v) for v in sys.argv[3:7])
n = 0
for y in range(max(0, y0), min(y1, ha)):
    row = y * wa * 3
    for x in range(max(0, x0), min(x1, wa)):
        i = row + x * 3
        if max(abs(a[i] - b[i]), abs(a[i+1] - b[i+1]), abs(a[i+2] - b[i+2])) > 30:
            n += 1
print(n)
' "$tmpa" "$tmpb" "$3" "$4" "$5" "$6")" || { rm -f "$tmpa" "$tmpb"; fail "png_box_diff failed"; }
    rm -f "$tmpa" "$tmpb"
    printf '%s\n' "$out"
}

open_settings_via_gesture() {
    # Simulate the ~3 s hold at screen center (design decision 4); Settings
    # must open (T-RADIANCE-DISPLAY-011).
    wake_screen
    ensure_display_foreground
    # Center in the coordinate space `input` uses (the rotated logical space):
    # the content view's bounds from the live hierarchy. `wm size` reports the
    # native size and can disagree with the input space after a rotation.
    local xml pos cx cy
    xml="$(uia_dump)"
    pos="$(printf '%s' "$xml" | ui_center content)" || fail "could not read the screen center from the UI dump"
    cx="${pos%% *}"; cy="${pos#* }"
    log "hold gesture: input swipe $cx $cy $cx $cy 3500"
    sh_dev input swipe "$cx" "$cy" "$cx" "$cy" 3500
    sleep 2
    assert_settings_open
}

clear_url_field() {
    # Clear the URL field: focus it, cursor to end, delete every character
    # (the field is pre-filled with the stored URL — design decision 7: an
    # appended invalid suffix could otherwise leave the URL valid).
    local xml pos cx cy text n i
    xml="$(uia_dump)"
    pos="$(printf '%s' "$xml" | ui_center url_field)" || fail "url_field not found in the UI dump"
    cx="${pos%% *}"; cy="${pos#* }"
    text="$(printf '%s' "$xml" | ui_text url_field)"
    sh_dev input tap "$cx" "$cy"
    sleep 1
    sh_dev input keyevent KEYCODE_MOVE_END
    n=$(( ${#text} + 20 ))
    log "clearing url_field ($n KEYCODE_DEL for a '$text' field)"
    for ((i = 0; i < n; i++)); do
        sh_dev input keyevent KEYCODE_DEL
    done
}

tap_view() {
    # tap_view <resource-id-name> — re-dump (the soft keyboard may have resized
    # the layout) and tap the view's center.
    local xml pos cx cy
    xml="$(uia_dump)"
    pos="$(printf '%s' "$xml" | ui_center "$1")" || fail "$1 not found in the UI dump"
    cx="${pos%% *}"; cy="${pos#* }"
    sh_dev input tap "$cx" "$cy"
    sleep 1
}

exit_settings() {
    # Leave the settings screen: the first BACK dismisses the soft keyboard
    # when it is showing, the next BACK exits the activity.
    sh_dev input keyevent KEYCODE_BACK
    sleep 1
    if activity_foreground SettingsActivity; then
        sh_dev input keyevent KEYCODE_BACK
        sleep 1
    fi
    assert_display_resumed
}

# --- Stored-URL reads (design decision 7) ------------------------------------
# The app stores the URL in its SharedPreferences; the checks read it back to
# prove what was actually persisted. Reads go through run-as (the debug build
# is debuggable); a missing prefs file or key means the default URL — an
# upgrade from 0.1.0 has no prefs file until the first successful Save. When
# run-as is unavailable, the script falls back to adb root + a direct read,
# with an EXIT trap that unroots on every exit path (the rs_restore pattern,
# validation VD-6 of the previous change).

RUN_AS_PROBED=""
run_as_works() {
    if [ -z "$RUN_AS_PROBED" ]; then
        RUN_AS_PROBED=0
        if sh_dev run-as "$PKG" id >/dev/null 2>&1; then
            RUN_AS_PROBED=1
        fi
    fi
    [ "$RUN_AS_PROBED" = 1 ]
}

ROOT_ESCALATED=0
prefs_restore() {
    dev unroot >/dev/null 2>&1 || true
}

escalate_for_prefs() {
    # Install the trap BEFORE the escalation so no failure path between adb
    # root and the root check can leave adbd rooted (rs_restore pattern).
    if [ "$ROOT_ESCALATED" = 0 ]; then
        trap prefs_restore EXIT
        if ! sh_dev id 2>/dev/null | tr -d '\r' | grep -q '^uid=0('; then
            dev root >/dev/null 2>&1 || true
            sleep 2
            dev wait-for-device >/dev/null 2>&1 || true
            sleep 1
        fi
        sh_dev id 2>/dev/null | tr -d '\r' | grep -q '^uid=0(' || \
            fail "run-as is unavailable and the tablet shell is not root — cannot read the stored URL"
        ROOT_ESCALATED=1
    fi
}

stored_url() {
    # Print the radiance URL currently stored in the app's settings.
    local xml="" url=""
    if run_as_works; then
        # A missing file is a valid state (no successful Save yet): cat's error
        # goes to stderr and is discarded, leaving xml empty => default URL.
        xml="$(sh_dev run-as "$PKG" cat shared_prefs/radiance_prefs.xml 2>/dev/null | tr -d '\r' || true)"
    else
        escalate_for_prefs
        xml="$(sh_dev cat "/data/data/$PKG/shared_prefs/radiance_prefs.xml" 2>/dev/null | tr -d '\r' || true)"
    fi
    url="$(printf '%s' "$xml" | python3 -c '
import sys
import xml.etree.ElementTree as E
raw = sys.stdin.read().strip()
if raw:
    try:
        root = E.fromstring(raw)
        for el in root.findall("string"):
            if el.get("name") == "radiance_url":
                print(el.text or "")
                break
    except E.ParseError:
        pass
')"
    printf '%s\n' "${url:-$RADIANCE_URL}"
}

cmd_install() {
    require_device
    [ -f "$APK" ] || fail "$APK not found — build first: ./gradlew :app:assembleDebug"
    local out
    out="$(dev install -r "$APK" 2>&1)" || { echo "$out"; fail "adb install failed"; }
    echo "$out"
    printf '%s' "$out" | grep -q "Success" || fail "adb install did not report Success"
    log "install: Success ($APK)"
}

cmd_launch() {
    require_device
    require_app_installed
    wake_screen
    sh_dev am force-stop "$PKG"
    sh_dev logcat -c 2>/dev/null || true
    sh_dev am start -n "$COMPONENT" -W >/dev/null || fail "am start failed"
    assert_resumed
    wait_for_marker "load success" 60 || fail "no '$TAG: load success' marker within 60s of cold launch"
    screencap launch
    log "launch: $COMPONENT resumed; load-success marker seen."
    log "Visual check (manual, record in task log): screencap shows radiance fullscreen, no system bars."
}

png_dims() {
    # "WxH" of a PNG (IHDR); python3 is a Test Strategy prerequisite.
    python3 -c "
import struct,sys
d=open(sys.argv[1],'rb').read(33)
w,h=struct.unpack('>II', d[16:24])
print(f'{w}x{h}')" "$1"
}

cmd_rotate() {
    require_device
    require_app_installed
    wake_screen
    ensure_app_foreground
    sh_dev logcat -c 2>/dev/null || true
    # user_rotation is only honored while auto-rotate is off — the accelerometer
    # overrides it otherwise (verified on-device 2026-12-17: forced 0/1/2 all stayed
    # landscape with accelerometer_rotation=1). Pause auto-rotate for the forced
    # rotation and restore the previous value on EVERY exit path (EXIT trap), so a
    # failed check cannot leave auto-rotate disabled (validation VD-6).
    ROT_AUTO="$(sh_dev settings get system accelerometer_rotation | tr -d '\r[:space:]')"
    rot_restore() {
        if [ -n "${ROT_AUTO:-}" ]; then
            dev shell settings put system accelerometer_rotation "$ROT_AUTO" >/dev/null 2>&1 || true
        fi
    }
    trap rot_restore EXIT
    sh_dev settings put system accelerometer_rotation 0
    local before new dpre dpost
    before="$(sh_dev settings get system user_rotation | tr -d '\r[:space:]')"
    { [ -n "$before" ] && [ "$before" != "null" ]; } || before=0
    new=$(( (before + 1) % 4 ))
    screencap rotate-pre
    log "rotating: accelerometer_rotation $ROT_AUTO -> 0; user_rotation $before -> $new"
    sh_dev settings put system user_rotation "$new"
    sleep 5
    screencap rotate
    dpre="$(png_dims "$EVIDENCE_DIR/rotate-pre.png")"
    dpost="$(png_dims "$EVIDENCE_DIR/rotate.png")"
    [ "$dpre" != "$dpost" ] || fail "display orientation did not change ($dpre both ways) — rotation not exercised"
    log "orientation changed: $dpre -> $dpost"
    assert_resumed
    local events
    events="$(dev_logcat_tag | grep -c . || true)"
    if [ "$events" -gt 0 ]; then
        dev_logcat_tag
        fail "new $TAG log events after rotation — the page must not reload"
    fi
    rot_restore
    trap - EXIT
    log "rotate: rotation exercised ($dpre -> $dpost); no reload (no new $TAG events); resumed activity intact."
    log "Visual check (manual, record in task log): screencap shows radiance content, bars hidden."
}

cmd_display() {
    require_device
    require_app_installed
    ensure_app_foreground
    sh_dev input keyevent KEYCODE_WAKEUP >/dev/null 2>&1 || true
    local timeout_ms wait_s wakefulness
    timeout_ms="$(sh_dev settings get system screen_off_timeout | tr -d '\r[:space:]')"
    [[ "$timeout_ms" =~ ^[0-9]+$ ]] || fail "could not read screen_off_timeout (got '$timeout_ms')"
    wait_s=$(( timeout_ms / 1000 + 15 ))
    log "screen_off_timeout=${timeout_ms}ms — waiting ${wait_s}s (past the timeout, no interaction)..."
    sleep "$wait_s"
    wakefulness="$(dev shell dumpsys power 2>/dev/null | tr -d '\r' | grep -E 'mWakefulness=' | head -1)"
    log "power: ${wakefulness:-<no mWakefulness line>}"
    printf '%s' "$wakefulness" | grep -q "Awake" || fail "device is not awake after the screen-timeout wait"
    assert_resumed
    screencap display
    log "display: still awake with $COMPONENT resumed."
    log "Visual check (manual, record in task log): screencap shows radiance on a lit screen."
}

cmd_back() {
    require_device
    require_app_installed
    wake_screen
    ensure_app_foreground
    sh_dev input keyevent KEYCODE_BACK
    sleep 2
    assert_resumed
    log "back: KEYCODE_BACK consumed — $COMPONENT still resumed."
}

cmd_recover() {
    require_device
    require_app_installed
    wake_screen
    ensure_app_foreground
    sh_dev logcat -c 2>/dev/null || true
    log "disabling Wi-Fi..."
    sh_dev svc wifi disable
    wait_for_marker "network lost" 15 || fail "app did not report the Wi-Fi loss (no '$TAG: network lost' marker within 15s)"
    log "Wi-Fi down detected by the app. Re-enabling Wi-Fi..."
    sh_dev svc wifi enable
    wait_for_marker "load success" 90 || fail "no '$TAG: load success' marker within 90s of Wi-Fi returning"
    screencap recover
    log "recover: radiance reloaded on its own after connectivity returned."
    log "Visual check (manual, record in task log): screencap shows radiance."
}

cmd_recover_server() {
    require_device
    require_app_installed
    wake_screen
    # The radiance server is a permanent fixture (owner constraint 2026-12-17):
    # it is never stopped and must not be impacted. Simulate the outage from the
    # tablet side instead: block the tablet's own route to the server host with
    # iptables REJECT (immediate connection refused). Requires ADB root access
    # on the tablet (Settings -> System -> Developer options). The server
    # process is never touched; with REJECT it does not even see the traffic.
    # (Superseded the owner-stops-the-server method — see as-built.md D8.)
    server_host="${RADIANCE_URL#*://}"
    server_host="${server_host%%/*}"
    server_host="${server_host%%:*}"
    log "This check simulates the server outage from the tablet — the server on $server_host is never stopped or touched."
    log "NOTE: a displayed (stale) page does not itself generate main-frame load attempts, so the"
    log "outage phase cold-launches the app into the simulated outage to exercise the retry loop;"
    log "everything after the block is lifted is app-driven recovery (no tablet interaction)."
    # Sanity: the server is expected up at all times; if it is not, this check
    # would be confounded by a real outage.
    curl -fsS -m 5 -o /dev/null "$RADIANCE_URL" 2>/dev/null || fail "$RADIANCE_URL is not reachable from this host — the server is expected up at all times; fix that first."
    # Cleanup on any exit path (fail exits 1 through the EXIT trap): lift the
    # block if set and restore the normal (non-root) adbd. Installed BEFORE the
    # root escalation so a failure between adb root and the root check cannot
    # leave adbd rooted (validation VD-6).
    RS_BLOCKED=0
    rs_restore() {
        if [ "${RS_BLOCKED:-0}" = 1 ]; then
            dev shell iptables -D OUTPUT -d "$server_host"/32 -j REJECT >/dev/null 2>&1 || true
            RS_BLOCKED=0
            log "iptables block lifted (cleanup)."
        fi
        dev unroot >/dev/null 2>&1 || true
    }
    trap rs_restore EXIT
    # Escalate to root (skip if the shell already is).
    if ! sh_dev id 2>/dev/null | tr -d '\r' | grep -q '^uid=0('; then
        dev root >/dev/null 2>&1 || true
        sleep 2
        dev wait-for-device >/dev/null 2>&1 || true
        sleep 1
    fi
    sh_dev id 2>/dev/null | tr -d '\r' | grep -q '^uid=0(' || fail "tablet shell is not root — enable 'ADB root access' in Settings -> System -> Developer options on the tablet, then rerun."
    sh_dev logcat -c 2>/dev/null || true
    log "Blocking tablet -> $server_host (iptables REJECT; tablet-side only)..."
    sh_dev iptables -A OUTPUT -d "$server_host"/32 -j REJECT || fail "iptables block failed"
    RS_BLOCKED=1
    sh_dev iptables -S OUTPUT 2>/dev/null | tr -d '\r' | grep -q "$server_host" || fail "could not verify the iptables block"
    log "Block active: $server_host unreachable from the tablet (server itself untouched and still serving other clients)."
    sh_dev am force-stop "$PKG"
    sh_dev am start -n "$COMPONENT" -W >/dev/null || fail "am start failed"
    assert_resumed
    log "Waiting for retry-attempt markers (tag $TAG) — up to 300s..."
    wait_for_marker "retry" 300 || fail "no retry marker within 300s of the simulated outage"
    log "Retry markers seen: the app is in its bounded-backoff retry loop."
    log "Lifting the block (the server never went down; it stayed up the whole time)..."
    dev shell iptables -D OUTPUT -d "$server_host"/32 -j REJECT || fail "could not lift the iptables block"
    RS_BLOCKED=0
    log "Waiting for the load-success marker — up to 300s..."
    wait_for_marker "load success" 300 || fail "no load-success marker within 300s of lifting the block"
    screencap recover-server
    log "recover-server: retry markers during the simulated outage, load success after the block was lifted — recovered without touching the tablet or the server."
    dev unroot >/dev/null 2>&1 || true
    trap - EXIT
}

cmd_persist() {
    require_device
    require_app_installed
    wake_screen
    ensure_app_foreground
    sleep 2
    screencap persist-before
    log "Force-stopping $PKG..."
    sh_dev am force-stop "$PKG"
    sh_dev logcat -c 2>/dev/null || true
    sh_dev am start -n "$COMPONENT" -W >/dev/null || fail "am start failed"
    assert_resumed
    wait_for_marker "load success" 60 || fail "no '$TAG: load success' marker within 60s of relaunch"
    screencap persist-after
    log "persist: relaunched and reloaded; $COMPONENT resumed."
    log "Manual comparison (record in task log): persist-before.png vs persist-after.png"
    log "must show the same stored radiance state (localStorage/cookie-backed)."
}

cmd_settings_gesture() {
    require_device
    require_app_installed
    open_settings_via_gesture
    # The field shows the stored URL.
    local stored shown xml
    stored="$(stored_url)"
    xml="$(uia_dump)"
    shown="$(printf '%s' "$xml" | ui_text url_field)"
    [ "$shown" = "$stored" ] || fail "url_field shows '$shown', expected the stored URL '$stored'"
    log "settings-gesture: hold opened Settings; field shows the stored URL ($stored)."
    exit_settings
    log "settings-gesture: back returned to the display."
}

cmd_settings_invalid() {
    require_device
    require_app_installed
    local before after xml err
    before="$(stored_url)"
    open_settings_via_gesture
    clear_url_field
    # An invalid value: ftp scheme — rejected by the validator (design decision 5).
    sh_dev input text "ftp://192.168.1.79/"
    sleep 1
    tap_view save_button
    sleep 2
    # The inline error is displayed...
    assert_settings_open
    xml="$(uia_dump)"
    err="$(printf '%s' "$xml" | ui_text url_error)" || fail "url_error is not displayed after the invalid Save"
    [ -n "$err" ] || fail "url_error has no text"
    # ...and the stored URL is unchanged.
    after="$(stored_url)"
    [ "$after" = "$before" ] || fail "stored URL changed on the invalid Save ($before -> $after)"
    log "settings-invalid: invalid value rejected inline ('$err'); stored URL unchanged ($after)."
    exit_settings
    log "settings-invalid: passed."
}

cmd_change_url() {
    require_device
    require_app_installed
    local default_url="$RADIANCE_URL"
    local changed_url="http://192.168.1.79:8000/?src=settings-check"
    local before after xml err boot deadline

    open_settings_via_gesture

    # (a) Invalid value: inline error shown, stored URL unchanged.
    before="$(stored_url)"
    clear_url_field
    sh_dev input text "ftp://192.168.1.79/"
    sleep 1
    tap_view save_button
    sleep 2
    assert_settings_open
    xml="$(uia_dump)"
    err="$(printf '%s' "$xml" | ui_text url_error)" || fail "(a) url_error is not displayed after the invalid Save"
    [ -n "$err" ] || fail "(a) url_error has no text"
    after="$(stored_url)"
    [ "$after" = "$before" ] || fail "(a) stored URL changed on the invalid Save ($before -> $after)"
    log "(a) invalid input rejected inline ('$err'); stored URL unchanged."

    # (b) Valid change: clear logcat first so the load marker cannot match a
    # stale entry, save, assert the new URL loads and is persisted.
    clear_url_field
    sh_dev logcat -c 2>/dev/null || true
    sh_dev input text "$changed_url"
    sleep 1
    tap_view save_button
    sleep 2
    wait_foreground MainActivity 15 || fail "(b) the display did not resume after saving"
    wait_for_marker "load: $changed_url" 30 || fail "(b) no load marker for the changed URL within 30s"
    after="$(stored_url)"
    [ "$after" = "$changed_url" ] || fail "(b) stored URL is '$after', expected '$changed_url'"
    log "(b) changed URL saved, loaded (logcat marker), and persisted in the prefs."

    # (c) Survives a force-stop and relaunch.
    sh_dev am force-stop "$PKG"
    sh_dev logcat -c 2>/dev/null || true
    sh_dev am start -n "$COMPONENT" -W >/dev/null || fail "(c) am start failed"
    wait_foreground MainActivity 20 || fail "(c) MainActivity is not resumed after the relaunch"
    wait_for_marker "load: $changed_url" 60 || fail "(c) the changed URL did not load after the relaunch"
    log "(c) the changed URL survived force-stop + relaunch."

    # (d) Survives a device reboot. The app does not autostart; launch it.
    log "(d) rebooting the tablet..."
    dev reboot
    dev wait-for-device >/dev/null
    deadline=$((SECONDS + 180))
    boot=""
    while (( SECONDS < deadline )); do
        boot="$(sh_dev getprop sys.boot_completed 2>/dev/null | tr -d '\r[:space:]' || true)"
        [ "$boot" = 1 ] && break
        sleep 5
    done
    [ "$boot" = 1 ] || fail "(d) the device did not finish rebooting within 180s"
    wake_screen
    sleep 3
    sh_dev logcat -c 2>/dev/null || true
    sh_dev am start -n "$COMPONENT" -W >/dev/null || fail "(d) am start failed"
    wait_foreground MainActivity 30 || fail "(d) MainActivity is not resumed after the reboot"
    wait_for_marker "load: $changed_url" 90 || fail "(d) the changed URL did not load after the reboot"
    log "(d) the changed URL survived a device reboot."

    # (e) Restore the default URL through the same UI path.
    open_settings_via_gesture
    clear_url_field
    sh_dev logcat -c 2>/dev/null || true
    sh_dev input text "$default_url"
    sleep 1
    tap_view save_button
    sleep 2
    wait_foreground MainActivity 15 || fail "(e) the display did not resume after saving"
    wait_for_marker "load: $default_url" 30 || fail "(e) the restored URL did not load within 30s"
    after="$(stored_url)"
    [ "$after" = "$default_url" ] || fail "(e) stored URL is '$after', expected the default '$default_url'"
    log "(e) default URL restored through the settings UI."
    log "change-url: full cycle passed — invalid rejected, change persisted across restart and reboot, default restored."
}

# --- Gesture-discoverability checks (improve-settings-gesture) ----------------

cmd_first_run_hint() {
    require_device
    require_app_installed
    # Preflight (design decision 5): pm clear resets app data irreversibly
    # (stored URL, cookies, DOM storage). The production state is the default
    # URL; a check must never silently wipe a custom URL.
    local stored
    stored="$(stored_url)"
    [ "$stored" = "$RADIANCE_URL" ] ||
        fail "stored URL is '$stored', not the default '$RADIANCE_URL' — pm clear would reset it; restore the default URL first (change-url)"
    wake_screen
    log "pm clear (a true first launch)..."
    sh_dev pm clear "$PKG" >/dev/null || fail "pm clear failed"
    sh_dev logcat -c 2>/dev/null || true
    sh_dev am start -n "$COMPONENT" -W >/dev/null || fail "am start failed"
    assert_resumed
    # Evidence first (the hint is up from onCreate): the 8 s window (design
    # decision 1) is running. A dump right after launch is fast — the page has
    # not started its continuous chart rendering yet (measured ~2.7 s, vs
    # 2.8-10.5 s once charts animate, 2026-12-18) — so the hint text lands
    # inside the window; retry until it closes in case an attempt errors.
    # The marker check runs first: the logcat buffer flushes fast under the
    # page's render-jank spam, so the marker is read while it is fresh.
    screencap first-run-hint
    wait_for_marker "first-run hint - shown" 10 ||
        fail "no '$TAG: first-run hint - shown' marker within 10s"
    local xml="" hint=0 attempts=0
    local deadline=$((SECONDS + 6))
    while (( SECONDS < deadline )); do
        attempts=$((attempts + 1))
        if xml="$(sh_dev uiautomator dump /sdcard/radiance_ui.xml >/dev/null 2>&1 &&
                   sh_dev cat /sdcard/radiance_ui.xml | tr -d '\r')"; then
            hint="$(printf '%s' "$xml" | grep -cF "$HINT_TEXT" || true)"
            [ "$hint" -gt 0 ] && break
        fi
        sleep 1
    done
    [ "$hint" -gt 0 ] ||
        fail "hint text not found in $attempts dump attempt(s) within the 8 s window"
    log "hint shown within 8 s ($attempts dump attempt(s)); screencap: first-run-hint."
    # The first touch dismisses the hint (design decision 1)...
    local pos cx cy
    pos="$(printf '%s' "$xml" | ui_center content)" || fail "could not read the screen center from the UI dump"
    cx="${pos%% *}"; cy="${pos#* }"
    sh_dev input tap "$cx" "$cy"
    sleep 1.5
    xml="$(uia_dump)"
    [ "$(printf '%s' "$xml" | grep -cF "$HINT_TEXT" || true)" = 0 ] ||
        fail "hint is still present after the dismiss tap"
    assert_display_resumed
    # ...and never returns: force-stop + relaunch (the flag was set at show time).
    sh_dev am force-stop "$PKG"
    sh_dev am start -n "$COMPONENT" -W >/dev/null || fail "am start failed (suppression relaunch)"
    assert_resumed
    sleep 2
    xml="$(uia_dump)"
    [ "$(printf '%s' "$xml" | grep -cF "$HINT_TEXT" || true)" = 0 ] ||
        fail "hint reappeared after relaunch — the shown-flag is not suppressing it"
    log "first-run-hint: shown within 8 s, dismissed by the first touch (display stayed resumed), suppressed after relaunch."
    log "Visual check (manual, record in task log): first-run-hint.png shows the hint; the 8 s auto-dismiss path is owner-observed (task 3.4)."
}

cmd_hold_progress() {
    require_device
    require_app_installed
    wake_screen
    # ensure_display_foreground, NOT ensure_app_foreground: the latter matches
    # any activity of the package, so a stale SettingsActivity would invalidate
    # the check (archived as-built D3).
    ensure_display_foreground
    local pos cx cy
    pos="$(touch_center)" || fail "could not read the screen center from the UI dump"
    cx="${pos%% *}"; cy="${pos#* }"
    # Expected indicator geometry, mirroring HoldProgressView/MainActivity:
    # a 44 dp ring centered on the touch point's x, its bottom 80 dp above the
    # fingertip, clamped to the window (the center touch is never clamped).
    local dens box bx0 by0 bx1 by1
    dens="$(display_density)" || fail "could not read the display density"
    box="$(DENS="$dens" CX="$cx" CY="$cy" python3 -c '
import os
d = float(os.environ["DENS"])
size = int(44 * d)   # HoldProgressView.INDICATOR_SIZE_DP
off = int(80 * d)    # HoldProgressView.FINGER_OFFSET_DP
cx, cy, m = int(os.environ["CX"]), int(os.environ["CY"]), 20
x, y = cx - size // 2, cy - off - size
print(x - m, y - m, x + size + m, y + size + m)
')" || fail "could not compute the expected indicator box"
    read -r bx0 by0 bx1 by1 <<< "$box"
    log "hold at $cx $cy; expected indicator box ($bx0,$by0)-($bx1,$by1) at density $dens"
    # Baseline + chart-drift noise floor, both before the hold (the radiance
    # charts render continuously, so every capture carries drift).
    screencap hp-base1
    sleep 1.3
    screencap hp-base2
    local noise signal post_diff sub_diff threshold
    noise="$(png_box_diff "$EVIDENCE_DIR/hp-base1.png" "$EVIDENCE_DIR/hp-base2.png" "$bx0" "$by0" "$bx1" "$by1")"
    # Inject the ~3.5 s hold in the background; capture at ~1.6 s so the
    # snapshot lands ~1.7-2.1 s in (the ring ~50% filled; the arc's sweep is
    # pixel-level and owner-observed — the script check proves presence and
    # position). Margins measured 2026-12-18: signal 795-1351 with noise 0,
    # threshold noise+600; the snapshot stays ~1 s clear of the 3.0 s hold
    # completion (a late capture would see the Settings transition instead).
    sh_dev input swipe "$cx" "$cy" "$cx" "$cy" 3500 &
    local swipe_pid=$!
    sleep 1.6
    screencap hp-mid
    wait "$swipe_pid" 2>/dev/null || true
    signal="$(png_box_diff "$EVIDENCE_DIR/hp-base1.png" "$EVIDENCE_DIR/hp-mid.png" "$bx0" "$by0" "$bx1" "$by1")"
    threshold=$((noise + 600))
    [ "$signal" -ge "$threshold" ] ||
        fail "hold-progress indicator not visible at the expected position during the hold (changed=$signal, noise=$noise, need >= $threshold)"
    # The hold completes: Settings opens...
    assert_settings_open
    log "indicator visible during the hold (changed=$signal vs noise=$noise); hold opened Settings."
    # ...and the indicator is gone once the hold ends (back to the display)...
    sh_dev input keyevent KEYCODE_BACK
    sleep 1.5
    assert_display_resumed
    screencap hp-post
    post_diff="$(png_box_diff "$EVIDENCE_DIR/hp-base1.png" "$EVIDENCE_DIR/hp-post.png" "$bx0" "$by0" "$bx1" "$by1")"
    [ "$post_diff" -le "$threshold" ] ||
        fail "hold-progress indicator still present after the hold ended (changed=$post_diff, threshold=$threshold)"
    # ...a sub-timeout hold (~800 ms) leaves nothing behind after the lift.
    sh_dev input swipe "$cx" "$cy" "$cx" "$cy" 800
    sleep 1.2
    screencap hp-sub
    sub_diff="$(png_box_diff "$EVIDENCE_DIR/hp-base1.png" "$EVIDENCE_DIR/hp-sub.png" "$bx0" "$by0" "$bx1" "$by1")"
    [ "$sub_diff" -le "$threshold" ] ||
        fail "hold-progress indicator survived a sub-timeout hold (changed=$sub_diff, threshold=$threshold)"
    log "hold-progress: ring present during the hold, gone after completion and after a sub-timeout hold (post=$post_diff, sub=$sub_diff)."
    log "Visual check (manual, record in task log): hp-mid.png shows the ring filling above the fingertip; the arc's visual fill is owner-observed (task 3.4)."
}

cmd_hold_drift() {
    require_device
    require_app_installed
    wake_screen
    ensure_display_foreground
    local pos cx cy
    pos="$(touch_center)" || fail "could not read the screen center from the UI dump"
    cx="${pos%% *}"; cy="${pos#* }"
    # (a) Small drift (~40 px, inside the 48 dp ≈ 72 px per-axis tolerance at
    # 1.5x): the finger travels cx -> cx+40 over the swipe, so at t=3 s the
    # drift is ~34 px — the hold completes and Settings opens.
    log "(a) small-drift hold: input swipe $cx $cy $((cx + 40)) $cy 3500"
    sh_dev input swipe "$cx" "$cy" "$((cx + 40))" "$cy" 3500
    sleep 1.5
    assert_settings_open
    sh_dev input keyevent KEYCODE_BACK
    sleep 1.5
    assert_display_resumed
    log "(a) small drift (~40 px) opened Settings; back returned to the display."
    # (b) Deliberate drift (~400 px, far beyond tolerance): cancelled at ~0.6 s,
    # Settings must not open and the display stays resumed.
    log "(b) large-drift hold: input swipe $cx $cy $((cx + 400)) $cy 3500"
    sh_dev input swipe "$cx" "$cy" "$((cx + 400))" "$cy" 3500
    sleep 2
    if activity_foreground SettingsActivity; then
        fail "(b) the large-drift hold opened Settings — the movement tolerance is too wide"
    fi
    assert_display_resumed
    screencap hold-drift
    log "hold-drift: small drift (~40 px) opened Settings; large drift (~400 px) did not — the display stayed resumed."
}

case "$SUBCMD" in
    install)          cmd_install ;;
    launch)           cmd_launch ;;
    rotate)           cmd_rotate ;;
    display)          cmd_display ;;
    back)             cmd_back ;;
    recover)          cmd_recover ;;
    recover-server)   cmd_recover_server ;;
    persist)          cmd_persist ;;
    settings-gesture) cmd_settings_gesture ;;
    settings-invalid) cmd_settings_invalid ;;
    first-run-hint)   cmd_first_run_hint ;;
    hold-progress)    cmd_hold_progress ;;
    hold-drift)       cmd_hold_drift ;;
    change-url)       cmd_change_url ;;
    ""|-h|--help)     usage ;;
    *)                log "unknown subcommand: $SUBCMD"; usage ;;
esac