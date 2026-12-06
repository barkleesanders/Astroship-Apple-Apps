#!/bin/bash
# launch-smoke.sh: install a built .app on a booted iOS simulator, launch it, and prove the process is
# alive and still the SAME process after N seconds (default 10). Writes a screenshot and fails on any
# new crash report for the app.
#
# usage: [LAUNCH_ARGS="-AstroshipGameCenter silent"] scripts/launch-smoke.sh <simulator-udid> <path/to/App.app> <label> [out-dir] [seconds]
# exit:  0 alive and stable   1 died / restarted / crash report   2 could not measure (bad arguments, install failure)
set -u

UDID="${1:-}"; APP="${2:-}"; LABEL="${3:-smoke}"; OUT="${4:-.}"; SECS="${5:-10}"
if [ -z "$UDID" ] || [ ! -d "$APP" ]; then echo "usage: $0 <udid> <App.app> <label> [out-dir] [seconds]"; exit 2; fi

BUNDLE="$(/usr/libexec/PlistBuddy -c 'Print CFBundleIdentifier' "$APP/Info.plist" 2>/dev/null)"
EXE="$(/usr/libexec/PlistBuddy -c 'Print CFBundleExecutable' "$APP/Info.plist" 2>/dev/null)"
[ -n "$BUNDLE" ] || { echo "UNMEASURED: no CFBundleIdentifier in $APP/Info.plist"; exit 2; }
mkdir -p "$OUT"

# pid of the app as launchd sees it ("-" or empty means not running)
pid_now() { xcrun simctl spawn "$UDID" launchctl list 2>/dev/null | awk -v b="UIKitApplication:$BUNDLE" 'index($3,b)==1 && $1 ~ /^[0-9]+$/ {print $1; exit}'; }

START_EPOCH=$(date +%s)
xcrun simctl terminate "$UDID" "$BUNDLE" >/dev/null 2>&1
xcrun simctl uninstall "$UDID" "$BUNDLE" >/dev/null 2>&1      # fresh container: a true first launch
if ! xcrun simctl install "$UDID" "$APP"; then echo "UNMEASURED: install failed"; exit 2; fi

# shellcheck disable=SC2086  (LAUNCH_ARGS is a word list on purpose)
LAUNCH_OUT="$(xcrun simctl launch "$UDID" "$BUNDLE" ${LAUNCH_ARGS:-} 2>&1)"; echo "launch: $LAUNCH_OUT"
PID0="$(echo "$LAUNCH_OUT" | sed -n 's/.*: \([0-9][0-9]*\)$/\1/p')"
[ -n "$PID0" ] || { echo "FAIL: simctl launch gave no pid"; exit 1; }

verdict=0
for t in $(seq 1 "$SECS"); do
  sleep 1
  p="$(pid_now)"
  if [ -z "$p" ]; then echo "t+${t}s: NOT RUNNING"; verdict=1; break; fi
  if [ "$p" != "$PID0" ]; then echo "t+${t}s: pid changed $PID0 -> $p (relaunched)"; verdict=1; break; fi
done

xcrun simctl io "$UDID" screenshot "$OUT/$LABEL.png" >/dev/null 2>&1 && echo "screenshot: $OUT/$LABEL.png"

# any crash report for this executable written since we started?
CRASHES=0
for f in "$HOME/Library/Logs/DiagnosticReports/${EXE}"-*.ips; do
  [ -e "$f" ] || continue
  m=$(stat -f %m "$f"); [ "$m" -ge "$START_EPOCH" ] && { echo "CRASH REPORT: $f"; CRASHES=$((CRASHES+1)); cp "$f" "$OUT/$LABEL.ips"; }
done
[ "$CRASHES" -gt 0 ] && verdict=1

if [ "$verdict" -eq 0 ]; then echo "PASS [$LABEL]: $BUNDLE pid $PID0 alive and unchanged after ${SECS}s, 0 new crash reports"; else echo "FAIL [$LABEL]"; fi
exit "$verdict"
