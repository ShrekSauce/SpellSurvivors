#!/bin/bash
# Co-op start sync test (docs/COOP.md "Start sync"): headless host + N clients, each client artificially slow to load.
#   MODE=sync   (default) every client loads late; the host must hold the whole run (nothing spawns), count 3-2-1 once all are
#               ready and every wizard must drop on the same tick (host and every client).
#   MODE=late   the last client is slower than the gate's cap (CAP s): the others start, that wizard is parked, then drops in on
#               its own once its machine is ready.
#   MODE=leave  the last client disconnects while the others wait: the gate stops waiting for it and starts the rest.
# Env: CLIENTS=2 (1..3)   DELAYS="3 8"  load delay per client in s (default 3 6 9 ...)   CAP=45  gate cap   HITCH=1.5  first-frame stalls
#      RELAY=1  run through a local relay (npx wrangler dev) instead of direct ENet   SECS=30 (seconds after the start)
# Usage: tools/net_start_test.sh [port]
G="C:/Users/andre/AppData/Local/Microsoft/WinGet/Packages/GodotEngine.GodotEngine_Microsoft.Winget.Source_8wekyb3d8bbwe/Godot_v4.8-stable_win64_console.exe"
cd "$(dirname "$0")/.."
PORT=${1:-24691}
MODE=${MODE:-sync}; N=${CLIENTS:-2}; CAP=${CAP:-45}; HITCH=${HITCH:-1.5}; SECS=${SECS:-30}
LOG=${NET_TEST_LOGS:-$(mktemp -d)}
mkdir -p "$LOG"
DEFAULT_DELAYS=(3 6 9)
if [ -n "$DELAYS" ]; then read -ra DL <<< "$DELAYS"; else DL=("${DEFAULT_DELAYS[@]}"); fi
[ "$MODE" = late ] && [ -z "$DELAYS" ] && { DL=(2 2 2); DL[$((N-1))]=$((CAP + 8)); }
RPORT=${RPORT:-8793}
PIDS=()
cleanup() {
  for p in "${PIDS[@]}"; do taskkill //PID "$p" //T //F >/dev/null 2>&1; kill "$p" >/dev/null 2>&1; done
  [ -n "$RELAY" ] && powershell -NoProfile -Command "Get-CimInstance Win32_Process -Filter \"Name='node.exe'\" | Where-Object { \$_.CommandLine -like '*wrangler*dev --port $RPORT *' } | ForEach-Object { taskkill /PID \$_.ProcessId /T /F | Out-Null }" >/dev/null 2>&1
}
trap cleanup EXIT

TOT=$((CAP + 60 + SECS))
if [ -n "$RELAY" ]; then
  (cd "${RELAY_DIR:-../relay}" && npx wrangler dev --port $RPORT --persist-to "$LOG/relay_state" > "$LOG/relay.log" 2>&1) &
  PIDS+=($!)
  for i in $(seq 1 60); do curl -s "http://127.0.0.1:$RPORT/" | grep -q protocol && break; sleep 1; done
  curl -s "http://127.0.0.1:$RPORT/" | grep -q protocol || { echo "relay did not start"; tail "$LOG/relay.log"; exit 1; }
  timeout $TOT "$G" --headless --path . -- --host-online --relay=ws://127.0.0.1:$RPORT --autostart=$((N + 1)) --net-gate-cap=$CAP --netbot --netgod \
    --net-test=$SECS --name=Host --unlock-skins > "$LOG/host.log" 2>&1 &
  HPID=$!
  for i in $(seq 1 40); do T=$(grep -o "^NET room [A-Z0-9]*" "$LOG/host.log" | head -1 | cut -d' ' -f3); [ -n "$T" ] && break; sleep 1; done
  JOIN="--join=$T --relay=ws://127.0.0.1:$RPORT"
else
  timeout $TOT "$G" --headless --path . -- --host --port=$PORT --autostart=$((N + 1)) --net-gate-cap=$CAP --netbot --netgod \
    --net-test=$SECS --name=Host --unlock-skins > "$LOG/host.log" 2>&1 &
  HPID=$!
  sleep 2
  JOIN="--join=127.0.0.1:$PORT"
fi
PIDS+=($HPID)
CPIDS=()
for i in $(seq 1 $N); do
  timeout $TOT "$G" --headless --path . -- $JOIN --net-load-delay=${DL[$((i-1))]} --net-hitch=$HITCH --netbot --net-test=$SECS --name=C$i \
    > "$LOG/client$i.log" 2>&1 &
  CPIDS+=($!)
  PIDS+=($!)
  sleep 0.5
done
if [ "$MODE" = leave ]; then
  sleep 12
  # the last client dies while everybody else is waiting for it (found by its --name: MSYS pids are not Windows pids)
  powershell -NoProfile -Command "Get-CimInstance Win32_Process | Where-Object { \$_.CommandLine -like '*--name=C$N *' -or \$_.CommandLine -like '*--name=C$N' } | ForEach-Object { taskkill /PID \$_.ProcessId /F | Out-Null }" >/dev/null 2>&1
  echo "killed client $N"
fi
wait $HPID
for p in "${CPIDS[@]}"; do wait $p 2>/dev/null; done

fail=0
check() { if eval "$2"; then echo "  ok   $1"; else echo "  FAIL $1"; fail=1; fi; }
HL="$LOG/host.log"
evf() { grep "^NETDROP $2 id=$3 delay=1.55" "$1" | head -1 | grep -o "event_frame=[0-9]*" | cut -d= -f2; }
echo "mode=$MODE clients=$N delays=${DL[*]} cap=$CAP${RELAY:+ (relay)}"
grep -h "NET start gate\|NET late" "$HL" | head -20
case $MODE in
sync)
  check "gate opened with everybody ready, nobody late, no enemy before it" 'grep -q "NET start gate opened (all ready, .* late=\[\] enemies_before=0" "$HL"'
  MAXD=0; for d in "${DL[@]:0:$N}"; do [ "$d" -gt "$MAXD" ] && MAXD=$d; done
  check "the host waited for the slowest client (>= ${MAXD} s)" 'awk -v m='$MAXD' '"'"'/NET start gate opened/ { match($0, /waited [0-9.]+/); w = substr($0, RSTART + 7, RLENGTH - 7); exit !(w + 0 >= m - 1) }'"'"' "$HL"'
  check "countdown ran" 'grep -q "NET start gate: countdown (all ready)" "$HL"'
  H0=$(evf "$HL" host 0)
  check "host: all $((N+1)) drops start in one event window at sim tick 0" '[ -n "$H0" ] && [ "$(grep -c "^NETDROP host id=[0-9] delay=1.55 sim_tick=0 event_frame=$H0 " "$HL")" -eq $((N + 1)) ]'
  for i in $(seq 1 $N); do
    C0=$(evf "$LOG/client$i.log" client 0)
    check "client $i: all $((N+1)) drops in one event window, within 3 frames of the host's" '[ -n "$C0" ] && [ "$(grep -c "^NETDROP client id=[0-9] delay=1.55 .* event_frame=$C0 " "$LOG/client'$i'.log")" -eq '$((N + 1))' ] && [ $(( C0 - H0 )) -le 3 ] && [ $(( C0 - H0 )) -ge 0 ]'
    check "client $i: saw a landing slam for everyone" '[ "$(grep "^NETTEST client slot" "$LOG/client'$i'.log" | tail -1 | grep -o "slams=[0-9]*" | cut -d= -f2)" -ge '$((N + 1))' ]'
  done
  ;;
late)
  L=$N
  check "gate gave up at the cap with the last client not ready (late=[$L])" 'grep -q "NET start gate opened (timeout, .* late=\[$L\] enemies_before=0" "$HL"'
  check "the others dropped together at the start" '[ "$(grep -c "^NETDROP host id=[0-9] delay=1.55 sim_tick=0 " "$HL")" -eq $N ]'
  check "the late wizard was parked (hidden) at the start" 'grep -q "^NETDROP host id=$L delay=3600.00 sim_tick=0 " "$HL"'
  check "the late wizard got its own drop when its machine was ready (tick > 0)" 'grep -q "NET late wizard $L is ready" "$HL" && grep -Eq "^NETDROP host id=$L delay=1.55 sim_tick=[1-9][0-9]* " "$HL"'
  check "the late client saw its own drop" 'grep -Eq "^NETDROP client id=$L delay=1.55 sim_tick=[0-9]+ " "$LOG/client$L.log"'
  check "the late client got snapshots afterwards (in the run)" 'grep "^NETTEST client slot" "$LOG/client$L.log" | tail -1 | grep -Eq "snaps=[1-9][0-9]*"'
  ;;
leave)
  check "gate noticed the leaver and went on without waiting" 'grep -q "NET slot $N left during the start gate" "$HL" && grep -q "NET start gate opened (all ready" "$HL"'
  check "the others dropped together" '[ "$(grep -c "^NETDROP host id=[0-9] delay=1.55 sim_tick=0 " "$HL")" -eq $N ]'
  ;;
esac
check "no script errors" '! grep -hE "SCRIPT ERROR" "$LOG"/host.log "$LOG"/client?.log | grep -q .'
grep -hE "SCRIPT ERROR" -A1 "$LOG"/host.log "$LOG"/client?.log | head -10
echo "logs: $LOG"
if [ $fail = 0 ]; then echo "NET START TEST PASS ($MODE)"; else echo "NET START TEST FAIL ($MODE)"; exit 1; fi
