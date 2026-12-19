#!/bin/bash
# Online (relay) co-op test: starts a LOCAL relay (npx wrangler dev, no Cloudflare login) and runs two independent
# rooms at once, each a headless host + client driven by bots (same assertions as net_test.sh), then a lobby test:
# a 5th player is refused, a wrong code is refused, and the host leaving closes the room for the clients.
# Usage: tools/relay_test.sh [seconds] [relay-port]
# Env: ROOMS="A B" rooms to run at once (default both; ROOMS=A for one pair)
#      RELAY_DELAY_MS / RELAY_JITTER_MS  simulated one-way latency / jitter added by the local relay (e.g. 40 / 30)
#      STRESS=N  spawn N extra enemies on the host (e.g. 600) to measure at load
G="C:/Users/andre/AppData/Local/Microsoft/WinGet/Packages/GodotEngine.GodotEngine_Microsoft.Winget.Source_8wekyb3d8bbwe/Godot_v4.8-stable_win64_console.exe"
cd "$(dirname "$0")/.."
T=${1:-90}; RPORT=${2:-8791}
ROOMS=${ROOMS:-A B}
MISMAX=${MISMAX:-$([ -n "$RELAY_DELAY_MS" ] && echo 5 || echo 2)}   # count samples compare client vs host across the jitter
SNAPMIN=${SNAPMIN:-12}   # snapshots/s the client must average (20 nominal; a 4-process CPU-starved box does less)
LOG=${NET_TEST_LOGS:-$(mktemp -d)}
mkdir -p "$LOG"
RELAY="ws://127.0.0.1:$RPORT"
EXTRA=""
[ -n "$STRESS" ] && EXTRA="--stress=$STRESS"
VARS=""
[ -n "$RELAY_DELAY_MS" ] && VARS="--var DEV_DELAY_MS:$RELAY_DELAY_MS --var DEV_JITTER_MS:${RELAY_JITTER_MS:-0}"

PIDS=()
cleanup() {
  for p in "${PIDS[@]}"; do taskkill //PID "$p" //T //F >/dev/null 2>&1; kill "$p" >/dev/null 2>&1; done
  # wrangler's node + workerd processes can outlive the subshell and respawn the runtime: stop the wrangler we started (matched by port)
  powershell -NoProfile -Command "Get-CimInstance Win32_Process -Filter \"Name='node.exe'\" | Where-Object { \$_.CommandLine -like '*wrangler*dev --port $RPORT *' } | ForEach-Object { taskkill /PID \$_.ProcessId /T /F | Out-Null }" >/dev/null 2>&1
}
trap cleanup EXIT

# --- the relay
(cd ../relay && npx wrangler dev --port $RPORT --persist-to "$LOG/relay_state" $VARS > "$LOG/relay.log" 2>&1) &
PIDS+=($!)
for i in $(seq 1 60); do curl -s "http://127.0.0.1:$RPORT/" | grep -q protocol && break; sleep 1; done
curl -s "http://127.0.0.1:$RPORT/" | grep -q protocol || { echo "relay did not start"; tail "$LOG/relay.log"; exit 1; }
echo "relay up on $RELAY ${VARS:+($VARS)}"

room_of() { for i in $(seq 1 40); do c=$(grep -o "^NET room [A-Z0-9]*" "$1" | head -1 | cut -d' ' -f3); [ -n "$c" ] && { echo "$c"; return; }; sleep 1; done; }

# --- two rooms at once
for R in $ROOMS; do
  timeout $((T + 90)) "$G" --headless --path . -- --host-online --relay=$RELAY --autostart=2 --netbot --netgod \
    --down-at=40:1 --net-test=$T --netstats --name=Sam $EXTRA > "$LOG/host$R.log" 2>&1 &
  eval "HP$R=\$!"
done
ALLCODES=""
for R in $ROOMS; do
  c=$(room_of "$LOG/host$R.log"); eval "CODE_$R=$c"; ALLCODES="$ALLCODES $c"
  [ -n "$c" ] || { echo "room $R not created"; tail -5 "$LOG/host$R.log"; exit 1; }
done
echo "rooms:$ALLCODES"
[ "$(echo $ALLCODES | tr ' ' '\n' | sort -u | wc -l)" = "$(echo $ALLCODES | wc -w)" ] || { echo "duplicate room codes"; exit 1; }
for R in $ROOMS; do
  code=$(eval echo \$CODE_$R)
  timeout $((T + 90)) "$G" --headless --path . -- --join=$code --relay=$RELAY --net-load-delay=${LOAD_DELAY:-4} --net-hitch=1 --netbot --net-test=$T --netstats --name=Sam \
    --meta-loadout=hp:5,armor:4,revive:3 > "$LOG/client$R.log" 2>&1 &
  eval "CP$R=\$!"
done
for R in $ROOMS; do eval "wait \$HP$R \$CP$R"; done

fail=0
check() { if eval "$2"; then echo "  ok   $1"; else echo "  FAIL $1"; fail=1; fi; }
val() { echo "$1" | grep -o "$2=[0-9.]*" | head -1 | cut -d= -f2; }
for R in $ROOMS; do
  H=$(grep "^NETTEST host slot" "$LOG/host$R.log" | tail -1)
  C=$(grep "^NETTEST client slot" "$LOG/client$R.log" | tail -1)
  echo "room $R host:   $H"; echo "room $R client: $C"
  check "[$R] host finished"                  '[ -n "$H" ]'
  check "[$R] client finished"                '[ -n "$C" ]'
  check "[$R] client received snapshots (>=$((T*SNAPMIN)))" '[ "${C:+1}" ] && [ "$(val "$C" snaps)" -ge $((T * SNAPMIN)) ]'
  check "[$R] enemy counts match (mismatch<=$MISMAX)" '[ "${C:+1}" ] && [ "$(val "$C" enemy_mismatch)" -le $MISMAX ]'
  check "[$R] client pick resolved"           '[ "${C:+1}" ] && [ "$(val "$C" picks)" -ge 1 ]'
  check "[$R] downed player revived (host)"   '[ "${H:+1}" ] && [ "$(val "$H" revived)" -ge 1 ]'
  check "[$R] revive seen on client"          '[ "${C:+1}" ] && [ "$(val "$C" revived)" -ge 1 ]'
  check "[$R] client meta loadout on host"    '[ "${H:+1}" ] && [ "$(val "$H" p1_maxhp)" -ge 150 ] && [ "$(val "$H" p1_armor)" -ge 4 ]'
  check "[$R] names: duplicate Sam made unique, reaches the client" 'grep -q "NET roster names: Sam, Sam (2)" "$LOG/client$R.log"'
  check "[$R] start gate over the relay: the slow client (load delay + stalls) was waited for, then both wizards dropped on one tick on both peers" '[ "${H:+1}" ] && [ "${C:+1}" ] && [ "$(val "$H" drops)" -eq 2 ] && [ "$(val "$C" drops)" -eq 2 ] && grep -Eq "NET start gate opened \(all ready, waited ([3-9]|[1-9][0-9])\.[0-9]*s.* late=\[\] enemies_before=0" "$LOG/host$R.log" && [ "$(grep "^NETDROP host id=. delay=1.55 sim_tick=0 " "$LOG/host$R.log" | grep -o "event_frame=[0-9]*" | sort -u | wc -l)" -eq 1 ] && [ "$(grep "^NETDROP client id=. delay=1.55 " "$LOG/client$R.log" | grep -o "event_frame=[0-9]*" | sort -u | wc -l)" -eq 1 ]'
  check "[$R] only 2 players in the room (no cross-talk)" '[ "${C:+1}" ] && [ "$(val "$C" players)" -eq 2 ] && [ "$(val "$H" players)" -eq 2 ]'
  echo "[$R] last client stats: $(grep '^NETSTATS client' "$LOG/client$R.log" | tail -2 | head -1)"
  echo "[$R] last host stats:   $(grep '^NETSTATS host' "$LOG/host$R.log" | tail -2 | head -1)"
done

# --- lobby tests: room full, wrong code, host leaves
timeout 120 "$G" --headless --path . -- --host-online --relay=$RELAY > "$LOG/hostL.log" 2>&1 &
HL=$!; PIDS+=($HL)
CODE_L=$(room_of "$LOG/hostL.log")
for i in 1 2 3; do
  timeout 100 "$G" --headless --path . -- --join=$CODE_L --relay=$RELAY --netbot > "$LOG/clientL$i.log" 2>&1 &
  PIDS+=($!)
done
sleep 12
timeout 30 "$G" --headless --path . -- --join=$CODE_L --relay=$RELAY --netbot > "$LOG/client5.log" 2>&1 &
P5=$!; PIDS+=($P5)
timeout 30 "$G" --headless --path . -- --join=BCDFG --relay=$RELAY --netbot > "$LOG/clientBad.log" 2>&1 &
PB=$!; PIDS+=($PB)
sleep 12
check "5th player refused (room full)"      'grep -q "NET session ended: That room is full" "$LOG/client5.log"'
check "wrong code refused (room not found)" 'grep -q "NET session ended: Room not found" "$LOG/clientBad.log"'
check "3 clients joined (slots 1..3)"       '[ "$(grep -l "NET connected, my peer id" "$LOG"/clientL?.log | wc -l)" -eq 3 ]'
taskkill //PID $HL //T //F >/dev/null 2>&1; kill $HL 2>/dev/null
sleep 8
check "host leaving closes the room for clients" '[ "$(grep -l "NET session ended: The host left the game" "$LOG"/clientL?.log | wc -l)" -eq 3 ]'
LATE=$(curl -s -o /dev/null -w "%{http_code}" "http://127.0.0.1:$RPORT/room/$CODE_L/ws")
check "relay no longer knows the closed room" '[ -n "$LATE" ]'

ERRS='SCRIPT ERROR|^ERROR: (?!BUG: Unreferenced|[0-9]+ RID alloc|Pages in use)'
grep -hP "$ERRS" -A1 "$LOG"/host?.log "$LOG"/client?.log "$LOG"/clientL?.log "$LOG"/client5.log "$LOG"/clientBad.log | head -20
check "no script errors (exit-time leak noise of killed lobby processes ignored)" '! grep -qP "$ERRS" "$LOG"/host?.log "$LOG"/client?.log "$LOG"/clientL?.log "$LOG"/client5.log "$LOG"/clientBad.log'
echo "logs: $LOG"
if [ $fail = 0 ]; then echo "RELAY TEST PASS"; else echo "RELAY TEST FAIL"; exit 1; fi
