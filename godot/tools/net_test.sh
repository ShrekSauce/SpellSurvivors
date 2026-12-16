#!/bin/bash
# M2 co-op smoke test: a headless host and a headless client on localhost, both driven by bots, for ~90 s.
# The host forces the client's wizard down at 40 s so the host bot has to walk over and revive it.
# Usage: tools/net_test.sh [seconds] [port]
G="/c/Users/andre/AppData/Local/Microsoft/WinGet/Packages/GodotEngine.GodotEngine_Microsoft.Winget.Source_8wekyb3d8bbwe/Godot_v4.8-stable_win64_console.exe"
cd "$(dirname "$0")/.."
T=${1:-90}; PORT=${2:-24690}
LOG=${NET_TEST_LOGS:-$(mktemp -d)}
mkdir -p "$LOG"
timeout $((T + 60)) "$G" --headless --path . -- --host --port=$PORT --autostart=2 --netbot --netgod \
  --down-at=40:1 --net-test=$T --netstats > "$LOG/host.log" 2>&1 &
HPID=$!
sleep 2
timeout $((T + 60)) "$G" --headless --path . -- --join=127.0.0.1:$PORT --netbot --net-test=$T --netstats \
  > "$LOG/client.log" 2>&1
wait $HPID

fail=0
check() { if eval "$2"; then echo "  ok   $1"; else echo "  FAIL $1"; fail=1; fi; }
H=$(grep "^NETTEST host slot" "$LOG/host.log" | tail -1)
C=$(grep "^NETTEST client slot" "$LOG/client.log" | tail -1)
val() { echo "$1" | grep -o "$2=[0-9.]*" | head -1 | cut -d= -f2; }
echo "host:   $H"
echo "client: $C"
check "host finished"                       '[ -n "$H" ]'
check "client finished"                     '[ -n "$C" ]'
check "client received snapshots (>=$((T*15)))" '[ "${C:+1}" ] && [ "$(val "$C" snaps)" -ge $((T * 15)) ]'
check "enemy counts match (mismatch<=2)"    '[ "${C:+1}" ] && [ "$(val "$C" enemy_mismatch)" -le 2 ]'
check "client pick resolved"                '[ "${C:+1}" ] && [ "$(val "$C" picks)" -ge 1 ]'
check "downed player revived (host)"        '[ "${H:+1}" ] && [ "$(val "$H" revived)" -ge 1 ]'
check "revive seen on client"               '[ "${C:+1}" ] && [ "$(val "$C" revived)" -ge 1 ]'
check "no script errors"                    '! grep -qE "SCRIPT ERROR|^ERROR" "$LOG/host.log" "$LOG/client.log"'
grep -hE "SCRIPT ERROR|^ERROR" -A1 "$LOG/host.log" "$LOG/client.log" | head -20
echo "logs: $LOG"
if [ $fail = 0 ]; then echo "NET TEST PASS"; else echo "NET TEST FAIL"; exit 1; fi
