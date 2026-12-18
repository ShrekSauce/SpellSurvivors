#!/bin/bash
# Co-op check for the 2026-12-18 enemies and map events: a headless host stages a centipede, a broodmother (split), the treasure
# goblin and a gold rush; the headless client must see all of it (segments, brood stages, event start/end, split bursts).
# Usage: tools/net_fx_test.sh [seconds] [port]
G="/c/Users/andre/AppData/Local/Microsoft/WinGet/Packages/GodotEngine.GodotEngine_Microsoft.Winget.Source_8wekyb3d8bbwe/Godot_v4.8-stable_win64_console.exe"
cd "$(dirname "$0")/.."
T=${1:-70}; PORT=${2:-24692}
LOG=${NET_TEST_LOGS:-$(mktemp -d)}
mkdir -p "$LOG"
timeout $((T + 60)) "$G" --headless --path . -- --host --port=$PORT --autostart=2 --netbot --netgod \
  --net-test=$T --net-fx --name=Sam > "$LOG/host.log" 2>&1 &
HPID=$!
sleep 2
timeout $((T + 60)) "$G" --headless --path . -- --join=127.0.0.1:$PORT --netbot --net-test=$T --net-fx --name=Kay \
  > "$LOG/client.log" 2>&1
wait $HPID
fail=0
check() { if eval "$2"; then echo "  ok   $1"; else echo "  FAIL $1"; fail=1; fi; }
H=$(grep "^NETEVENTS host" "$LOG/host.log" | tail -1)
C=$(grep "^NETEVENTS client" "$LOG/client.log" | tail -1)
val() { local v; v=$(echo "$1" | grep -o "\"$2\":[0-9]*" | head -1 | cut -d: -f2); echo "${v:-0}"; }   # a counter that never fired reads 0 (an empty one broke the $(( )) sums)
echo "host:   $H"
echo "client: $C"
check "host finished"   '[ -n "$H" ]'
check "client finished" '[ -n "$C" ]'
check "client saw a centipede of >= 6 segments (host saw $(val "$H" seg_max))"  '[ "$(val "$C" seg_max)" -ge 6 ] 2>/dev/null'
check "client saw the brood mites after the split" '[ "$(val "$C" mite_seen)" = 1 ]'
check "client received the split burst event"      '[ "$(val "$C" burst_0)" -ge 1 ] 2>/dev/null'
check "client saw the treasure goblin"             '[ "$(val "$C" goblin_seen)" = 1 ]'
check "client received the goblin event start/end" '[ "$(val "$C" started_1)" -ge 1 ] && [ "$(( $(val "$C" ended_1_0) + $(val "$C" ended_1_1) + $(val "$C" ended_1_2) ))" -ge 1 ]'
check "client received the gold rush start"        '[ "$(val "$C" started_0)" -ge 1 ] 2>/dev/null'
# shared loot (2026-12-18): the host stages a chest and a blessing for its own wizard, then for the client's, a big coin pile and a heart
check "client got the reel of a chest the HOST opened (3 items)"    '[ "$(val "$C" chest_hostchest)" -ge 1 ] && [ "$(val "$C" chest_items_hostchest)" = 3 ]'
check "host got its own reel of that chest"                          '[ "$(val "$H" chest_hostchest)" -ge 1 ]'
check "host got the reel of a chest the CLIENT's wizard opened"      '[ "$(val "$H" chest_clientchest)" -ge 1 ] && [ "$(val "$H" chest_items_clientchest)" = 3 ]'
check "client got its own reel of that chest"                        '[ "$(val "$C" chest_clientchest)" -ge 1 ]'
check "client got the blessing pick of a shrine the HOST charged"    '[ "$(val "$C" pick_shrine)" -ge 2 ] 2>/dev/null'
check "host got the blessing pick of a shrine the CLIENT charged"    '[ "$(val "$H" pick_shrine)" -ge 2 ] 2>/dev/null'
check "shared gold: the client saw the host's 777-gold pile (peak $(val "$C" gold_peak))" '[ "$(val "$C" gold_peak)" -ge 777 ] 2>/dev/null'
check "shared heart: the hurt client was healed by the host's heart" '[ "$(val "$C" hp_low_seen)" = 1 ] && [ "$(val "$C" hp_healed_seen)" = 1 ]'
check "no script errors" '! grep -qE "SCRIPT ERROR|^ERROR" "$LOG/host.log" "$LOG/client.log"'
grep -hE "SCRIPT ERROR|^ERROR" -A1 "$LOG/host.log" "$LOG/client.log" | head -20
echo "logs: $LOG"
if [ $fail = 0 ]; then echo "NET FX TEST PASS"; else echo "NET FX TEST FAIL"; exit 1; fi
