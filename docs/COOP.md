# How to play co-op

Co-op for 2–4 players. One player hosts and the others join, either **online with a room code** (through a Cloudflare relay, no port forwarding, see `docs/ONLINE.md`) or **over LAN / direct IP** (ENet).

## Online (room code)
1. Host: **MULTIPLAYER**, then **HOST ONLINE**. The lobby shows a 5-character **room code** (with **COPY CODE**) and your ping.
2. Friends: **MULTIPLAYER**, type the code, **JOIN**. Messages explain what went wrong (room not found, room full, update the game, host left).
3. Everything else is the same as below. The relay has to be deployed once, see `docs/ONLINE.md`.

## Host (LAN / direct)
1. Main menu, then **MULTIPLAYER**, then **HOST LAN**.
2. The lobby shows a **join code** (for example `60N00-H2R38`) and your address (`192.168.x.x : 24680`). Send either one to your friends.
3. Pick your wizard with **WIZARD** and the map with **MAP** (host only; the others see it in the lobby). When everyone shows **READY ✓**, press **START**.

## Join
1. Main menu, then **MULTIPLAYER**. Paste the join code or the host's IP into the box, then press **JOIN**.
   - You can type an IP on its own (`192.168.1.17`) or with a port (`192.168.1.17:24680`).
2. Pick a wizard, then press **READY**.

## Over the internet without the relay
- The join code only packs the host's **local** IP and port. On the same Wi-Fi or LAN it just works.
- Over the internet, the host must **forward UDP port 24680** on their router to their PC. Friends then join using the host's **public** IP (search "what is my ip"), not the code.
- A VPN LAN tool (Tailscale, ZeroTier, Radmin VPN) also works without port forwarding: join with the host's VPN IP.
- The online relay (HOST ONLINE) needs none of this.

## Names
- Every player has a name (max 16 characters, no brackets or control characters; default `Player` plus 3 random digits). Change it in **Settings** (Co-op name, applied with APPLY) or in the multiplayer panel (the "Your name" field at the top, applied when you leave the field or press Enter). It is saved with the other settings.
- The client sends its name in `c_hello`; the host cleans it again, makes it unique ("Sam", "Sam (2)") and puts it in the roster, which is the single source for names everywhere (lobby, name tags, HUD bars, Choosing chips, "REVIVING Sam", team stats, end screen). Works the same over ENet and the relay.
- Dev: `--name=Foo` sets the name for one run (not saved).

## During a run
- **Each player has a coloured ring and nameplate.** Teammates' small HP bars sit in a column at the top right, under the gold counter and the shared-lives heart (they never cover the Tab stats panel on the left, the timer, or the touch pause button). Off-screen teammates get a screen-edge arrow in their colour with their name and distance, dimmed while they are down. There are no arrows for elites, altars or champions any more.
- **XP is shared**: everyone levels together.
  - Each player gets their own 3 cards, with their own reroll, skip and banish.
  - The game stays paused until everyone has picked, and chips show who is still **Choosing…** and who is **Ready ✓**.
  - After **20 s** the highlighted card is picked for you.
- **Loot is shared (2026-12-18):** whatever one wizard triggers pays out to every wizard, see "Shared loot" below. Chests, blessing shrines, gold, hearts and bombs all work for the whole team.
- **Objectives** are shared, and each player picks their own augment (an altar's rewards are chests, gold and pickups, so they are shared like the rest). They must be **found**: the banner only says "Something is stirring, go and look for it" (no arrow, no map marker) until a player walks into the clearing; that starts the task and its timer. The search window is 90 s on the small maps and 180 s on the big ones (`MapDef.objective_search_s`); if nobody finds it in time it fades. Once found, the pointers to its remaining parts (rifts, shards, the orb and pedestal) stay.
- **Second Wind** is per player.
- **Shared lives and the revive circle (2026-12-18, HUD and co-op pass):** the team has one pool of **9 lives** (heart counter at the top right, it pulses when a life is lost or regained).
  - At 0 HP a wizard **spends one life at once** and lies down: a glowing circle (radius 2.2 u, in the player's colour) stays on the ground where they fell. There is no automatic respawn any more.
  - A living teammate who **stands in the circle** fills its bar: about **5 s with 1 helper, 3 s with 2, 2 s with 3**. With nobody inside it **drains slowly** (0.1 of the bar per second). The percentage shows on the circle and on the downed player's own screen ("You are down" panel, which also says who is helping).
  - A full bar sends the wizard back **from the sky onto the circle** about 1 s later: the usual landing slam (it damages and knocks back nearby enemies like the run-start drop), full HP and **2.5 s** of invulnerability. Reviving costs no life.
  - A downed player **spectates**: the camera follows the nearest living teammate (it stays on one until they fall), and emotes still work.
  - The run ends when the pool is empty (a death with no life left) **or when every wizard is down at once**.
  - While the pool is below 9 it regains **1 life every 2 minutes** (the timer only runs while below the max).
  - Solo is unchanged (no pool, just Second Wind). Bots (`--bot-players`, `--netbot`) walk to a downed teammate and stand in the circle.
  - Numbers live in `PlayerConfig` (`coop_lives`, `coop_life_regen_s`, `coop_revive_radius`, `coop_revive_secs` (5 / 3 / 2), `coop_revive_drain_per_s`, `coop_revive_drop_wait`, `coop_respawn_invuln`). Code: `Sim._go_down` / `revive_helpers` / `_tick_lives` / `_respawn`. Wire: the snapshot carries `revive_progress` (a 0..1 byte, snapshot version 7 unchanged); the fall reuses `player_drop`, the landing reuses `landing_slam` and `player_revived`.
- **Difficulty scales with the number of players** who started the run: more and tougher enemies (bosses and elites most), and a little less XP per gem. It is fixed at the start, so a disconnect does not make the run easier. Numbers: `godot/core/coop_scaling.gd` (ordinary HP, elite HP, boss HP, quota, XP, chest items, and since the difficulty pass `DAMAGE`: every enemy hit lands x1 / 1.6 / 2.1 / 2.8 harder for 1 to 4 players, because the team shares 9 lives and revives; `ELITE_FOCUS`: the share of team damage that lands on one elite, so an elite lasts about as long in 4P as solo).
- **Boss fight in co-op.** The boss has four phases; its HP is the current phase's budget, sized from what the team actually deals (damage meter), with a minimum phase time, an invulnerable roar between phases (the HUD bar shows pale "SHIELDED" fill and four pips, gate ticks at 25 / 50 / 75 %) and an add wave on every phase change. Clients get the phase count and the shield bit in the boss info (snapshot `NetCodec.VERSION` 8). Elites and champions are sized the same way (about 15 to 25 s).
- The run ends when a wizard dies with the pool empty, when every wizard is down at once, or when the boss falls.
- Pause (Esc) opens the menu for you only. The game keeps running for everyone else.

## Shared loot (2026-12-18)
What one wizard triggers, every wizard receives, at the same moment, each with their own rolls. Solo is exactly as before. Each source has a switch in `ProgressionConfig` (`coop_share_chests`, `coop_share_shrines`, `coop_share_pickups`, all on); gold has none, see below.
- **Chests (every source):** a bought map chest, an elite or champion altar chest, the treasure goblin's chest and a curse shrine's chest. The chest's item count is rolled once (the opener's luck) and every wizard then gets their own reel with their own rolls from the seeded loot stream (the opener first, then the others in id order), so each reel respects that wizard's own spells, tomes, slots and banishes. Every wizard answers their own reel; the run waits for all of them like a level-up. A bought map chest costs the buyer's team gold once, not once per wizard. The chest counts once in the run stats. Code: `Sim.open_chest` / `chest_recipients`.
- **Blessing shrines:** the charge fills for whoever stands in it, then every wizard gets their own 3 blessings (own rarity rolls) and picks one. Only the wizard who charged it counts it in their "shrines used" stat.
- **Curse shrine:** the curse stack is added once (to the wizard who took it; the enemy curse is global anyway) and the reward goes to everyone: a 3-item chest for each wizard, or one pile of 150 gold paid into the team pool once. The banner reads "Everyone found a chest".
- **Gold is one team pool.** `Sim.gold` was always a single counter: every coin, pile, Gold Rush drop, goblin coin and chest gold goes into it and any wizard can spend it on a map chest. So a coin picked up by anyone already counts for everyone, and nothing was changed there. The end-screen "Gold earned" and the banked gold are the run's own figure (kills, level, time, win bonus; `Sim.run_summary`), not the sum of pickups and not per wizard: every player banks that same number once, so it is not multiplied by the team size (kit_test checks it with 2 and 4 wizards). A chest that has nothing left to upgrade turns an item into gold; in a shared chest that gold is paid into the pool once, not once per wizard.
- **Pickups:** gems are shared XP, as before; a gem is collected once, by the nearest wizard, and levels everyone. **Heart** heals every living wizard by 30% of their own max HP. **Bomb** goes off around the wizard who took it and around every other living wizard (wizards standing within 60% of the blast radius share one blast, so overlapping blasts do not stack elite damage). **Magnet** and **Freeze** were already team-wide (the magnet locks on every pickup on the map, the freeze stops every enemy). **Chest pickups** (elite, champion, goblin) are shared as chests above. Gems and coins have no extra effect.
- **A wizard waiting to drop back in** (lost a life) still gets every reward. The reels and picks queue for them and open right after the landing; the run does not wait on them while they are down. This holds for level-ups and objective augments too.
- **Cues:** the reel or blessing screen is the cue for chests and shrines. When a teammate far away takes a heart, the HP bar pulses green; a magnet pulses the XP bar; a coin taken more than 10 u away pulses the gold counter. No text (see the in-run text rules in `docs/DECISIONS.md`, Overnight QA).
- **Net:** the host does the rolls. Each client's reel arrives as its own pending head (`s_head`, as for level-ups); nothing new on the wire. `tools/net_fx_test.sh` stages a chest and a blessing opened by the host, then by the client, a gold pile and a heart, and checks the other side received them.

## Loot and blocking pass (2026-12-18)
- **Chest size:** still rolled once per chest for the team, now from the **best luck among the wizards who get the reel** (`Sim.chest_team_luck`), not the opener's. Sizes are 1 to 4 (elite chest 75.8 / 18.0 / 5.0 / 1.2 % at luck 0, map chest 84.3 / 12.0 / 3.0 / 0.7 %; luck shifts weight to the bigger ones, see `docs/DECISIONS.md`). The old co-op chest-count scaling (`CoopScaling.CHEST`) is no longer applied: each wizard's reel is already a full chest.
- **Reroll and discard on your own reel:** each wizard manages their own reel (own build, own reroll charges; discard gold goes into the shared pot). A client sends `chest_reroll` / `chest_discard` (index of the item); the host redoes that wizard's chest (same `sid`, higher `rev`) and resends the head, the client's panel plays the change. The 20 s pick timer restarts on every change.
- **Take All** on a client is remembered until its cards are ready, so pressing it while the reels spin takes everything as soon as they land; a chest the host closes from outside (the 20 s timer) first shows its cards, then collects them.
- **Solid props:** the circle list is rebuilt from the replicated manager state (chest `opened` flags, altars, shrines, objective points, totem enemies): every tick on the host, before every prediction step on a client, so the predicted wizard stops at the same edges as the host's. `tools/net_fx_test.sh` checks that both peers hold the same number of props and that a client's reroll and discard come back.

## Run-start drop (2026-12-17)
- All wizards drop in together: the host's sim holds the run clock at 0 while the opening crowd converges on the landing spot, then every wizard lands on the **same tick** (`DROP_STAGGER` is 0 since 2026-12-18) and kills the ordinary enemies within `Sim.LANDING_RADIUS`. The run clock starts at the first landing.
- Wire: one event `player_drop(player, pos, delay)` (end of `NetCodec.EVENTS`) and the existing `landing_slam`. Clients keep their own input lock from `player_drop` (`Sim.drop_locked`) and draw the fall in `PlayerView` / `DropFx`. A co-op respawn reuses the same event and slam (without freezing the world). `--no-drop` skips the run-start drop.
- The dash is gone from the base game (the input byte stays on the wire for compatibility; `PlayerState.can_dash` is off).

## Start sync (2026-12-18, "Co-op start sync")
After the host presses START nothing in the world runs until every machine is in. Solo is untouched (it starts at once, as before).
- **Waiting for players.** Every peer shows a "Waiting for players" screen (`scenes/ui/start_gate_ui.gd`): one row per wizard, with that machine's state (`Loading` / `Warming up` / `Ready`, with the seconds it has been in it), and who the run is waiting for, plus the seconds left before it starts without them. The host sees exactly the same list.
- **Two reports per machine** (`StartGate.St`, RPC `c_arena_state`): `LOADED` when its arena is built, `READY` when it also warmed up: at least 12 frames drawn, the last 10 of them smooth (under 0.25 s, or not much slower than the frames before them), and the drop marker / streak drawn once (`DropFx.warm_up`) so their shaders are not first compiled during the real fall. A machine that never settles reports `READY` after 15 s.
- **Then a shared 3-2-1** (the host sends the countdown, every screen counts it), and the gate opens: the sim starts, the opening crowd spawns, and every wizard's `player_drop` goes out on the same sim tick; they slam down together. **Nothing spawns, moves or ticks before that** (`Sim.drop_hold`: `tick` stays 0, no crowd, no waves, no objective clock; the opening crowd is spawned by `Sim.release_hold`). The run timer, wave schedule, objectives, map events and lives regen are all measured from that tick, so a slow loader loses nothing.
- **Cap, 45 s** (`StartGate.CAP_S`). A machine that is still not `READY` then is *late*: the others start, its wizard is parked (invulnerable, hidden on every peer, does not hold the world, rewards queue for it) and when that machine reports `READY` it gets **its own sky-drop** with the landing slam (`Sim.park_late` / `late_ready`). The late machine sees "Joining the run" until it lands; the others see a one-line note that a teammate is still loading. The host's own machine is never parked.
- **A client that leaves during the wait** is removed at once (no grace wizard standing around) and the gate stops waiting for it; if everybody else is gone the host gets a 0.4 s count and a normal start. The co-op scaling count (`Sim.run_players`) is the number of wizards actually present when the gate opens.
- **Why the old hold failed in a real online game** (user report, build 0.3.0): the hold was one-shot with a 15 s cap, after which it silently went on without the slow machine; the "ready" message was sent as soon as the arena node existed, i.e. before the first-frame hitching of a handheld; and the host stared at a frozen, empty map with no explanation. Whatever missed the `player_drop` event (it is sent once) never saw the drop and then ran a few seconds out of step. Over direct ENet there was a second cause: loading the arena blocks the main thread, and ENet drops a peer that was silent for 5 s. From the run start until a machine is `READY`, its ENet link now has a 20 s / 40 s timeout (`Net.PEER_TIMEOUT_*`, default 5 s / 30 s afterwards): a machine that really died is still noticed in about 20-30 s. The relay (TCP) has no such timeout.
- Wire: `c_arena_state(state)` client -> host, `s_gate(phase, count_left, cap_left, states, late)` host -> clients (reliable, 4 Hz while the gate is closed). Snapshot layout and `NetCodec.EVENTS` unchanged (a parked wizard uses `player_drop` with a delay of `Sim.LATE_PARK_S` = 3600 s, which `DropFx` ignores). Everybody must run the same build (adding RPCs changes their ids, as with any release).
- Dev flags: `--net-load-delay=S` (client loads S s late), `--net-hitch=S` (three S-second stalls on the first frames), `--net-gate-cap=S` (host: shorter cap), `--gateshots=<dir>` (every peer saves the waiting screen, the countdown and the drop). Tests: `tests/start_gate_test.tscn`, `tools/net_test.sh` (3 s load delay + stalls), `tools/net_start_test.sh` (`MODE=sync|late|leave`, `CLIENTS=1..3`, `RELAY=1` for the real relay path).

## Disconnects
- If a client drops mid-run, their wizard stays for **10 s**. After that, any pending pick is auto-answered and the wizard is removed.
- If the host leaves, everyone returns to the main menu with a message.
- There is no reconnect yet.

## End of run
The end screen shows a team scoreboard with kills and damage per player. The host's **PLAY AGAIN** takes everyone back to the lobby.

## Dev / testing flags
These go after `--` on the Godot command line. Always add `--position -10000,-10000` to rendered runs.

| flag | effect |
|---|---|
| `--host` / `--join=<code or ip[:port]>` | open the lobby and host or join right away |
| `--host-online` / `--join=<ROOMCODE>` | host / join through the relay (the host prints `NET room CODE`) |
| `--relay=ws://127.0.0.1:8787` | relay address for this run (local `wrangler dev`) |
| `--name=Foo` | co-op display name for this run |
| `--port=N` | port to host on (default 24680) |
| `--autostart=N` | host: start as soon as N players are ready |
| `--netbot` | a bot plays the local wizard (it also answers picks) |
| `--autoready` | a joining client readies up by itself without being a bot (rendered two-instance shots) |
| `--net-load-delay=S` | a joining client waits S seconds before it loads the arena (a slow machine: the start gate must wait for it) |
| `--net-hitch=S` | three S-second stalls on this machine's first frames (a handheld compiling shaders: the warm-up must outlast them) |
| `--net-gate-cap=S` | host: the start gate gives up on a slow machine after S s instead of 45 (tests of the late drop) |
| `--gateshots=<dir>` | every peer saves the waiting screen, the countdown and the drop into `<dir>` as `<role>_<name>.png` |
| `--coopshots=<dir>:<specs>` | every peer saves screenshots into `<dir>` as `<role>_<spec>.png`; `rN` = N real seconds after the arena loaded, `sN` = N seconds of run clock (`host_s21.png`, `client_r5.png`) |
| `--lootshot=<dir>` | with `--net-test=S`: the host opens one chest at 3 s and every peer saves its own reel (spinning, result) into `<dir>` |
| `--netstats` | print a NETSTATS line every 2 s (bandwidth, snapshot size, sim ms, fps, rtt) |
| `--wizard=<id>` | wizard to bring into the lobby (orbit, kiln, rime, clover, volt, dusk) |
| `--bot=skilled --bot-players=N` | (solo dev run) N bot wizards share the run; the team column, lives heart and revive panel show as in an online run |
| `--spread=D` | with `--bot-players`: the extra wizards start D units from the spawn (to see the teammate arrows) |
| `--map=<park\|graveyard>` | map the host starts with (also the solo dev flag) |
| `--follow`, `--pick-delay=S`, `--down-at=S[:slot]`, `--netgod`, `--stress=N`, `--net-test=S`, `--netshots=<dir>`, `--lobbyshot=<png>` | test helpers (see the header of `scenes/main.gd`) |

Automated checks: `bash godot/tools/net_start_test.sh` (start gate with 1-3 slow clients; `MODE=late`, `MODE=leave`, `RELAY=1`), `bash godot/tools/net_test.sh` runs a headless host and client with bots for 90 s over ENet and prints `NET TEST PASS` or `NET TEST FAIL`. `bash godot/tools/relay_test.sh` does the same through a local relay (two rooms at once, plus room full / wrong code / host leaves), optionally with simulated latency and 600 enemies.

## Meta upgrades and unlocks
- Every machine has its own profile (`user://meta.json`): gold wallet, permanent upgrade ranks, wizard unlocks.
- On join a client sends its ranks with `c_hello`; the host sanitizes them (known upgrades, 0..max) into the roster entry (`meta`), the roster goes to everyone, and every peer passes `e.meta` to `Sim.add_player`. Each player's upgrades apply to their own wizard only, in the sim (host-authoritative). The host does not verify ownership.
- At run end each player banks the run's gold (the end-screen "Gold earned" figure, the team's run total, banked once per player and not multiplied by the player count) and updates their own unlock counters from the host's summary. Nothing else is shared.
- A wizard locked on a player's machine cannot be picked there (the lobby's WIZARD screen is the normal select). Dev: `--meta-loadout=hp:5,armor:4` fakes a loadout (used by `tools/net_test.sh` for the client).

## Skins and emotes (2026-12-18)
- Each wizard can wear a skin chosen in the **Wardrobe** (main menu). The choice travels with the wizard pick: the roster entry has a `skin` (`c_hello(wizard, auto_ready, meta, name, skin)` and `c_set_wizard(id, skin)`), the host cleans it (unknown or another wizard's id = default) and everyone shows it. Skin ownership is not verified by the host. Achievement progress is local to each player's own save and judged per player at the end of the run.
- **Emotes:** keys 1-4 send an emote bubble above your wizard, seen by everyone. A client forwards the press to the host (`send_emote` action), the host rate-limits it to 1 per second per player and broadcasts the `player_emote` event (last row of the event table).
