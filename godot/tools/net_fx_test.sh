#!/bin/bash
# Co-op check for the 2026-12-18 enemies and map events: a headless host stages a centipede, a broodmother (split), the treasure
# goblin and a gold rush; the headless client must see all of it (segments, brood stages, event start/end, split bursts).
# Usage: tools/net_fx_test.sh [seconds] [port]
G="/c/Users/andre/AppData/Local/Microsoft/WinGet/Packages/GodotEngine.GodotEngine_Microsoft.Winget.Source_8wekyb3d8bbwe/Godot_v4.8-stable_win64_console.exe"
cd "$(dirname "$0")/.."
T=${1:-100}; PORT=${2:-24692}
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
# the boss fight (difficulty pass 2026-12-18): four phases, the shield bit, the bar through every gate, the add waves
check "client saw the boss, its four phases and the last one (phase max $(val "$C" boss_phase_max) of $(val "$C" boss_phases))" '[ "$(val "$C" boss_seen)" = 1 ] && [ "$(val "$C" boss_phases)" = 4 ] && [ "$(val "$C" boss_phase_max)" = 3 ] 2>/dev/null'
check "host reached the last boss phase too" '[ "$(val "$H" boss_phase_max)" = 3 ] 2>/dev/null'
check "client saw the boss shield between phases" '[ "$(val "$C" boss_shield_seen)" = 1 ] 2>/dev/null'
check "client's boss bar went through every gate (lowest $(val "$C" boss_frac_min_pct)%, host $(val "$H" boss_frac_min_pct)%)" '[ "$(val "$C" boss_frac_min_pct)" -le 26 ] && [ "$(( $(val "$C" boss_frac_min_pct) - $(val "$H" boss_frac_min_pct) ))" -le 2 ] 2>/dev/null'
check "client saw the add waves (peak $(val "$C" boss_enemies_max) enemies, host $(val "$H" boss_enemies_max))" '[ "$(val "$C" boss_enemies_max)" -ge 25 ] 2>/dev/null'
check "one boss body on the client" '[ "$(val "$C" boss_bodies)" = 1 ] 2>/dev/null'
# the chest reel's reroll and discard (2026-12-18): the client rerolls item 0 and discards item 1 of its own 3-item chest over the wire
check "client's reroll of item 0 reached the host and came back (host $(val "$H" rr_host_reroll_0), client $(val "$C" rr_client_reroll_0))" '[ "$(val "$H" rr_host_reroll_0)" = 1 ] && [ "$(val "$C" rr_client_reroll_0)" -ge 1 ] 2>/dev/null'
check "client's discard of item 1 reached the host and came back (host $(val "$H" rr_host_discard_1), client $(val "$C" rr_client_discard_1))" '[ "$(val "$H" rr_host_discard_1)" = 1 ] && [ "$(val "$C" rr_client_discard_1)" -ge 1 ] 2>/dev/null'
check "the chest had 3 items, and 2 were left on both sides after the discard (client $(val "$C" rr_open_items) -> $(val "$C" rr_client_items), host $(val "$H" rr_host_items))" '[ "$(val "$C" rr_open_items)" = 3 ] && [ "$(val "$C" rr_client_items)" = 2 ] && [ "$(val "$H" rr_host_items)" = 2 ]'
check "the discard paid the team pot (host gold +$(val "$H" rr_gold_gain))" '[ "$(val "$H" rr_gold_gain)" -ge 12 ] 2>/dev/null'
check "the client closed the reroll chest afterwards (Take All over the wire)" '[ "$(val "$C" rr_done)" = 1 ] && [ "$(val "$H" l_reroll)" = 1 ]'
check "both peers hold the same solid props ($(val "$H" props_n) on the host, $(val "$C" props_n) on the client)" '[ "$(val "$H" props_n)" -gt 20 ] && [ "$(val "$H" props_n)" = "$(val "$C" props_n)" ] 2>/dev/null'
check "no script errors" '! grep -qE "SCRIPT ERROR|^ERROR" "$LOG/host.log" "$LOG/client.log"'
grep -hE "SCRIPT ERROR|^ERROR" -A1 "$LOG/host.log" "$LOG/client.log" | head -20
echo "logs: $LOG"
if [ $fail = 0 ]; then echo "NET FX TEST PASS"; else echo "NET FX TEST FAIL"; exit 1; fi
