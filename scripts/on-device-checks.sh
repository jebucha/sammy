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
# Must match RADIANCE_URL in MainActivity.kt (design decision 8).
RADIANCE_URL="http://192.168.1.79:8000/"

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
    local marker="$1"
    local timeout="$2"
    local deadline=$((SECONDS + timeout))
    while (( SECONDS < deadline )); do
        dev_logcat_tag | grep -q "$marker" && return 0
        sleep 2
    done
    return 1
}

wake_screen() {
    # am start does not necessarily wake a dozing screen; evidence screencaps and
    # keyevents need the display on. A locked keyguard shows over the app and keeps
    # its window invisible (which also voids FLAG_KEEP_SCREEN_ON), so dismiss it
    # (non-secure lock) when it is showing (owner decision 2026-12-17).
    dev input keyevent KEYCODE_WAKEUP >/dev/null 2>&1 || true
    sleep 1
    if dev shell dumpsys window 2>/dev/null | tr -d '\r' | grep -q 'isKeyguardShowing=true'; then
        dev input keyevent 82 >/dev/null 2>&1 || true
        sleep 1
    fi
}

ensure_app_foreground() {
    if ! resumed_ok; then
        sh_dev am start -n "$COMPONENT" -W >/dev/null || fail "am start -n $COMPONENT failed"
        sleep 2
    fi
    assert_resumed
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

case "$SUBCMD" in
    install)        cmd_install ;;
    launch)         cmd_launch ;;
    rotate)         cmd_rotate ;;
    display)        cmd_display ;;
    back)           cmd_back ;;
    recover)        cmd_recover ;;
    recover-server) cmd_recover_server ;;
    persist)        cmd_persist ;;
    ""|-h|--help)   usage ;;
    *)              log "unknown subcommand: $SUBCMD"; usage ;;
esac