#!/bin/bash
# M2 co-op smoke test: a headless host and a headless client on localhost, both driven by bots, for ~90 s.
# The host forces the client's wizard down at 40 s so the host bot has to walk over and stand in its revive circle.
# The client loads its arena 3 s late (--net-load-delay) and then stalls on its first frames (--net-hitch): the host must hold the
# whole run (start gate: waiting, ready report, 3-2-1) and everybody drops from the sky on the same tick.
# Usage: tools/net_test.sh [seconds] [port]
G="/c/Users/andre/AppData/Local/Microsoft/WinGet/Packages/GodotEngine.GodotEngine_Microsoft.Winget.Source_8wekyb3d8bbwe/Godot_v4.8-stable_win64_console.exe"
cd "$(dirname "$0")/.."
T=${1:-90}; PORT=${2:-24690}
LOG=${NET_TEST_LOGS:-$(mktemp -d)}
mkdir -p "$LOG"
timeout $((T + 60)) "$G" --headless --path . -- --host --port=$PORT --autostart=2 --netbot --netgod \
  --down-at=40:1 --endless-at=60 --net-test=$T --netstats --name=Sam --unlock-skins --skin=orbit_librarian > "$LOG/host.log" 2>&1 &
HPID=$!
sleep 2
timeout $((T + 60)) "$G" --headless --path . -- --join=127.0.0.1:$PORT --net-load-delay=3 --net-hitch=2 --netbot --net-test=$T --netstats --name=Sam --meta-loadout=hp:5,armor:4,revive:3 --unlock-skins --skin=orbit_stargazer \
  > "$LOG/client.log" 2>&1
wait $HPID

fail=0
check() { if eval "$2"; then echo "  ok   $1"; else echo "  FAIL $1"; fail=1; fi; }
H=$(grep "^NETTEST host slot" "$LOG/host.log" | tail -1)
C=$(grep "^NETTEST client slot" "$LOG/client.log" | tail -1)
val() { echo "$1" | grep -o "$2=[0-9.]*" | head -1 | cut -d= -f2; }
ge() { awk -v a="$1" -v b="$2" 'BEGIN { exit !(a + 0 >= b + 0) }'; }
echo "host:   $H"
echo "client: $C"
check "host finished"                       '[ -n "$H" ]'
check "client finished"                     '[ -n "$C" ]'
check "client received snapshots (>=$((T*15)))" '[ "${C:+1}" ] && [ "$(val "$C" snaps)" -ge $((T * 15)) ]'
check "enemy counts match (mismatch<=2)"    '[ "${C:+1}" ] && [ "$(val "$C" enemy_mismatch)" -le 2 ]'
check "client pick resolved"                '[ "${C:+1}" ] && [ "$(val "$C" picks)" -ge 1 ]'
check "downed player revived (host)"        '[ "${H:+1}" ] && [ "$(val "$H" revived)" -ge 1 ]'
check "sky-drop for every player on the host (drops=2) and the client (drops=2, even with a late load) + a landing slam each" '[ "${H:+1}" ] && [ "${C:+1}" ] && [ "$(val "$H" drops)" -eq 2 ] && [ "$(val "$C" drops)" -eq 2 ] && [ "$(val "$H" slams)" -ge 2 ] && [ "$(val "$C" slams)" -ge 2 ]'
check "start gate: the host waited for the slow client (>= 3 s), counted down and opened with everyone ready, no enemy before it" 'grep -Eq "NET start gate opened \(all ready, waited ([3-9]|[1-9][0-9])\.[0-9]*s.* late=\[\] enemies_before=0" "$LOG/host.log" && grep -q "NET start gate: countdown (all ready)" "$LOG/host.log"'
check "start gate: the client's warm-up came after its hitch (ready line, then the host's open)" 'grep -q "NET start gate: this machine is ready" "$LOG/client.log" && grep -q "NET start gate: slot 1 is ready" "$LOG/host.log"'
dropf() { grep "^NETDROP $2 id=$3 delay=1.55" "$1" | head -1 | grep -o "event_frame=[0-9]*" | cut -d= -f2; }
check "both wizards' drops start on the same sim tick (tick 0, same event window) on the host" '[ -n "$(dropf "$LOG/host.log" host 0)" ] && [ "$(dropf "$LOG/host.log" host 0)" = "$(dropf "$LOG/host.log" host 1)" ] && grep -q "^NETDROP host id=1 delay=1.55 sim_tick=0 " "$LOG/host.log"'
check "... and in the same event window on the client, within one snapshot window of the host" '[ -n "$(dropf "$LOG/client.log" client 0)" ] && [ "$(dropf "$LOG/client.log" client 0)" = "$(dropf "$LOG/client.log" client 1)" ] && [ $(( $(dropf "$LOG/client.log" client 0) - $(dropf "$LOG/host.log" host 0) )) -le 3 ]'
check "revive bar filled over the wire (the client saw the downed wizard's circle reach >= 0.9 on both peers)" '[ "${H:+1}" ] && [ "${C:+1}" ] && ge "$(val "$H" rev_peak)" 0.9 && ge "$(val "$C" rev_peak)" 0.9'
check "revive seen on client"               '[ "${C:+1}" ] && [ "$(val "$C" revived)" -ge 1 ]'
check "client meta loadout applied on the host (max HP >= 150, armor >= 4)" '[ "${H:+1}" ] && [ "$(val "$H" p1_maxhp)" -ge 150 ] && [ "$(val "$H" p1_armor)" -ge 4 ]'
check "client meta loadout seen on the client" '[ "${C:+1}" ] && [ "$(val "$C" p1_maxhp)" -ge 150 ] && [ "$(val "$C" p1_armor)" -ge 4 ]'
check "names: duplicate \"Sam\" is made unique and reaches the client" 'grep -q "NET roster names: Sam, Sam (2)" "$LOG/client.log" && grep -q "NET roster names: Sam, Sam (2)" "$LOG/host.log"'
check "stats table reached the client (>= $((T / 2 * 8 / 10)) messages, own rows, whole team, damage > 0)" '[ "${C:+1}" ] && [ "$(val "$C" stats_rx)" -ge $((T / 2 * 8 / 10)) ] && [ "$(val "$C" stats_rows)" -ge 1 ] && [ "$(val "$C" stats_team)" -eq 2 ] && [ "$(val "$C" stats_dealt)" -gt 0 ]'
check "skins: each wizard's skin reaches the other peer (host Librarian, client Stargazer, both Orbit)" 'grep -q "^NETTEST skins host 0:orbit_librarian,1:orbit_stargazer" "$LOG/host.log" && grep -q "^NETTEST skins client 0:orbit_librarian,1:orbit_stargazer" "$LOG/client.log"'
check "emotes: both players' emotes were seen by both peers" '[ "${H:+1}" ] && [ "${C:+1}" ] && [ "$(val "$H" emotes)" -eq 2 ] && [ "$(val "$C" emotes)" -eq 2 ]'
check "victory prompt + endless over the wire: both peers saw the frozen prompt, then endless (and the banked win)" '[ "${H:+1}" ] && [ "${C:+1}" ] && [ "$(val "$H" vwait)" -ge 1 ] && [ "$(val "$C" vwait)" -ge 1 ] && [ "$(val "$H" endless)" -eq 1 ] && [ "$(val "$C" endless)" -eq 1 ] && [ "$(val "$C" boss_won)" -eq 1 ]'
check "no script errors"                    '! grep -qE "SCRIPT ERROR|^ERROR" "$LOG/host.log" "$LOG/client.log"'
grep -hE "SCRIPT ERROR|^ERROR" -A1 "$LOG/host.log" "$LOG/client.log" | head -20
echo "logs: $LOG"
if [ $fail = 0 ]; then echo "NET TEST PASS"; else echo "NET TEST FAIL"; exit 1; fi
