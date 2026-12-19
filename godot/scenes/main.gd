extends Node
## Entry point: goes straight into the arena. Dev flags (after `--`):
##   --shot=<path>   save a screenshot after a short run (scripted movement) and quit
##   --time=S        with --shot, run S seconds before the shot
##   --stress=N      spawn N enemies at start, no waves, invulnerable player; with --shot,
##                   averages FPS for a few seconds first (killed enemies are replaced)
##   --autopick      answer level-ups with a random card (unattended test runs)
##   --autopick-owned  like --autopick but never takes NEW SPELL cards (upgrades and stats only), so a screenshot
##                   keeps the wizard's own kit
##   --time-scale=N  run the whole game N times faster
##   --skip-to=MM:SS jump the run clock (and fill the arena to that time's density);
##                   gives the player levels, so use with --autopick
##   --seed=N        restart the run with this seed (reproducible comparisons)
##   --kitebot=S     bot runs circles around the arena for S sim seconds, prints damage taken
##   --legacy        pre-retune pacing and wave behaviour (for kite-bot before/after comparisons)
##   --force-ring    trigger an encircle ring right away (after the 1.5 s warning)
##   --shot-warn     with --force-ring and --shot, shoot during the warning instead
##   --showcase      with --shot: spawns casters + chargers around the player and shoots once a
##                   charger telegraph and caster projectiles are both visible
##   --wizard=ID     play this wizard (orbit|kiln|rime|clover); not remembered
##   --spells=a,b    give player 0 these spells too (bolt,orbit,nova,fireball,chain_spark,thornline), at --spell-level=N (default 3)
##   --allspells     all six spells at level 5 (same as --spells=<all> --spell-level=5)
##   --loadout=a:L,b:L  replace player 0's spells with these at these levels (e.g. bolt:8,orbit:8,nova:8,fireball:8)
##   --fuse=a+b      player 0 gets the FUSED spell of these two base spells (e.g. bolt+orbit) at --spell-level (default 3)
##   --evolve=id     player 0 gets the EVOLVED form of this base spell (e.g. bolt) at --spell-level (default 2); both
##                   also accept result ids in --loadout (satellite_battery:3, starfall_volley:2)
##   --fusion-odds=P (no effect since 2026-12-18: every fusion the wizard qualifies for is always shown; use --loadout=bolt:8,chain_spark:8 for screenshots)
##   --grimoire=<png> opens the pause menu's Grimoire with a few recipes discovered and saves the screenshot (--discover=a,b picks them)
##   --tomes=id:L,...   give player 0 these tomes at these levels (area,damage,duration,projectiles,crit,luck,curse,xp,armor,regen,
##                   move_speed,max_hp,magnet,cooldown,dash,blink,alarm_bell,pinwheel,dodge); --alltomes = four tomes at level 5
##   --cards=id,...  force the level-up hands to offer these card ids first (dev: tome / spell ids, e.g. --cards=dash,pinwheel,dodge)
##   --shot-on=EV    with --shot: wait for an event, then shoot ~0.3 s later: chest | secondwind | pickup | bomb | nova | levelup | slam | dash | fireball | chain | thorn | echo | spread | beam | glaive | fx | cast
##   --cam-dist=N    camera distance (default 22), e.g. 11 for a close-up
##   --lineup        frozen sim with one of every enemy (normal row, elite row, optional --boss) facing the
##                   camera next to the wizard, for model / readability screenshots
##   --spawn=type:n[:elite][:mod+mod],...  clear the arena, disable waves, make the player invulnerable and place enemies in a row
##                   ahead of the player, e.g. --spawn=bloater:5  or  --spawn=ghoul:1:elite:molten+hasted (mods: volatile,
##                   molten, hasted, shielded, vampiric, summoner). Type = model name (bloater, spitter, hexer, splitter,
##                   warden, burrower, totem, brute, ...).
##   --king[=P]      spawn the Brute King (boss) ahead of the player, waves off; P = 1, 2, 3, 4 starts him in that phase, 5 = last phase nearly dead
##   --hazard=all    park a demo of every hazard kind (filling circles, a line, puddles, a mortar glob, a meteor, rocks) around the player
##   --nowaves       disable the wave director and clear the arena (invulnerable player)
##   --event=rush|goblin  start that map event right away (gold rush / treasure goblin); --spawn=centipede:1,broodmother:1 for the new enemies
##   --net-fx        with --net-test: the host stages the centipede, broodmother, goblin and gold rush and both sides report NETEVENTS (tools/net_fx_test.sh)
##   --stress-hazards  with --stress: keep ~12 hazards (circles, puddles) live around the player
##   --shot-on=hazard|boss_phase|rock|shield|victory also wait for those events (victory: the run ended)
##   --overview      high top-down debug camera showing the whole map (use with --shot)
##   --nohud         hide the HUD (with --shot)
##   --at=X,Z        start the player at this world position (e.g. --at=-3,39 beside a bridge)
##   --still         with --shot: the scripted player stands still instead of wandering
##   --debug-map     start with the F3 map overlay on (clearings, blockers, walkable edge)
##   --stucktest=S   after a warm-up, S seconds of play (default 3): counts enemies that barely moved
##                   while far from the player, prints them and quits (use with --skip-to / --stress)
##   --pacetest      prints alive-enemy counts at 0:30/1:00/2:00/5:00/10:00/15:00 and a walk-away-from-ghoul
##                   check, then quits (use with --time-scale=8 --autopick --god)
##   --force-rarity=a,b,c  force the rarity of level-up cards by index (e.g. rare,epic,legendary); new-spell cards stay common
##   --force-swarm   release a swarm-line event right away; with --shot, shoots `--time` s (default 2.5) later
##   --bot[=careless|skilled|stationary|wander]  phase 8 autoplay bot: plays the whole real run, prints BOT summary lines (use --headless --seed=N)
##   --speed=N       with --bot: sim ticks per rendered frame;  --bot-until=MIN  stop after MIN minutes
##   --bot-shot=<png>@MM:SS  screenshot at that sim time;  --bot-fps=MM:SS  play 8 s real time from there and print the fps
##   --wavetest      simulates a whole 20 min run (invulnerable, stationary, auto-killing player), prints a
##                   per-minute table (quota, alive, spawned, kills, events), then quits (use headless)
##   --until=MIN     with --wavetest: stop after MIN minutes
##   --vfxbench      rendered FPS probe of the VFX: idle / nova bursts / level-up / mass deaths (use with --god
##                   --skip-to=3:00 --spells=nova,orbit --spell-level=5); prints avg fps, worst frame, GPU ms
##   --gold=N        start with N gold (for the map chests)
##   --objective=hold|totems|defend|hunt|light|rifts|orb|shards|braziers  start that team objective right away at the clearing nearest the player and
##                   move the player next to it (--objective-stand puts the player inside the circle instead)
##   --endless[=MIN] dev: the final boss is already down (win banked), keep going; MIN minutes of endless have gone by ("keep" policy: no prompt)
##   --objective-reward  queue the augment pick reward (pick 1 of 3 augment + spell pairs)
##   --shrine-pick   queue the charge-shrine buff pick (pick 1 of 3 permanent buffs)
##   --augment=spell:aug[,spell:aug]  give player 0 these augments (e.g. bolt:split,bolt:homing); ids: extra split blast
##                   pierce homing echo bigger rapid
##   --shot-on=pick  (also objective | shrine) wait for the pick panel / objective start / shrine charge
##   --chest-hold=S  buy-hold time of the map chests in seconds (default 0.6; 3 lets a shot catch the ring half full)
##   --open-chest=N[:map]  open a chest with N items right away (elite chest unless :map), for the chest UI shot
##   --pickups       drop one of every pickup (gem, gold, food, magnet, bomb, freeze, chest) around the start position
##   --die-at=S      at S sim seconds a lethal hit lands on player 0 (shows the second wind; with --shot-on=secondwind)
##   --god           player can't die
##   --endtest=<dir> forces two defeats: saves <dir>/defeat.png and prints node counts
##                   after each restart
##   --pausetest=<dir> opens the pause menu and saves <dir>/pause.png, checking the sim freezes
##   --uitest=<dir>  scripted UI check: saves <dir>/hud.png and <dir>/levelup.png and
##                   verifies the sim is frozen while cards are shown
## Co-op (M2, with --host / --join, see net/net.gd; only these apply in a network run):
##   --netbot        the local wizard is played by tests/bot.gd in real time (it also walks to a downed teammate)
##   --pick-delay=S  the netbot waits S seconds before answering a pick (screenshots of the waiting chips)
##   --follow        the netbot stays near the host's wizard (screenshots with several wizards in view)
##   --down-at=S[:slot]  host: at S sim seconds that player (default 1) goes down (revive test / screenshot)
##   --netgod        host: every wizard is invulnerable (the forced down still happens)
##   --stress=N      host: N enemies at once, waves off, kept topped up (bandwidth test)
##   --net-test=S    quit after S sim seconds with a NETTEST summary line (tools/net_test.sh)
##   --lootshot=<dir>  both peers (with --net-test): the host opens one elite chest at 3 s, each peer saves its own reel (spinning, then the result) into <dir>
##   --netshots=<dir>  client: saves net_client_view.png, net_levelup_waiting.png and net_downed.png into <dir>

const STRESS_MEASURE_SECONDS := 4.0
const NON_SPELL_DAMAGE := ["bomb", "bloat", "second_wind", "hazard"]   # pickups and enemy blasts: not part of the spell damage shares

var _stress := 0
var _time := 0.0
var _shot_ticks := 0   # --shot-ticks=N: exactly N physics ticks before the shot (the run-start drop sequence)
var _hud: Hud
var _end: EndScreen
var _pause: PauseMenu
var _skip := 0.0
var _kite := 0.0
var _force_ring := false
var _force_swarm := false
var _wavetest := false
var _bot := ""
var _bot_speed := 0
var _bot_until := 99.0
var _bot_players := 1
var _spread := 0.0   # --spread=D (with --bot-players): the extra wizards start D units from the spawn, so the teammate arrows show (screenshots)
var _bot_shot := ""
var _bot_shot_at := -1.0
var _bot_fps_at := -1.0
var _vfxbench := false
var _until := 20.0
var _shot_warn := false
var _showcase := false
var _overview := false
var _nohud := false   # --nohud: hide the HUD (map thumbnails, clean screenshots)
var _still := false
var _pace := false
var _stuck := 0.0
var _arena: Node
var _shot_on := ""
var _lineup_on := false
var _owned_only := false
var _spawn_spec := ""
var _king := 0
var _hazard_demo := ""
var _nowaves := false
var _event_arg := ""   # --event=rush|goblin: start that map event right away (dev)
var _stress_haz := false

func _on_pad_lost() -> void:
	if Sim.run_state == Sim.RunState.RUNNING:
		_pause.open()

func _ready() -> void:
	_arena = load("res://scenes/arena.tscn").instantiate()
	add_child(_arena)
	_hud = Hud.new()
	add_child(_hud)
	add_child(Vignette.new())
	add_child(LevelUpPicker.new())
	add_child(ChestPanel.new())
	add_child(PickPanel.new())
	_pause = PauseMenu.new()
	add_child(_pause)
	_end = EndScreen.new()
	add_child(_end)
	add_child(VictoryPrompt.new())   # Keep going / Finish run after the final boss (scenes/ui/victory_prompt.gd)
	Sim.endless_policy = "end" if (Net.netbot or _has_flag("--bot") or _has_flag("--endtest=") or _has_flag("--kitebot=")) else "ask"
	var stats_overlay := StatsOverlay.new()   # hold Tab: damage per spell; double-tap: team (scenes/ui/stats_overlay.gd)
	stats_overlay.pause_menu = _pause
	add_child(stats_overlay)
	add_child(TipDirector.new())   # first-run tip cards (scenes/ui/tip_director.gd; off in dev / test runs)
	var emotes := EmoteLayer.new()   # number keys 1-4: emote bubbles over the wizards (scenes/emote_layer.gd)
	emotes.pause_menu = _pause
	add_child(emotes)
	add_child(PadFeedback.new())   # light controller rumble (hit, landing slam) when Settings > Vibration is on
	if KbdNav.inst != null and not KbdNav.inst.pad_lost.is_connected(_on_pad_lost):
		KbdNav.inst.pad_lost.connect(_on_pad_lost)   # the pad in use was unplugged mid-run: open the pause menu
	if TouchMode.enabled():   # phone / --touch: joystick and pause on screen
		var touch := TouchControls.new()
		touch.pause_menu = _pause
		touch.stats = stats_overlay
		touch.pause_pressed.connect(_pause.open)
		add_child(touch)
	if Net.is_active() and Net.in_run:
		add_child(CoopStatus.new())
		add_child(StartGateUi.new())   # "Waiting for players", the shared countdown, this machine's ready report (net/start_gate.gd)
		_net_setup()
		return
	var shot := ""
	var seed_arg := -1
	var uitest := ""
	var endtest := ""
	var pausetest := ""
	var god := false
	var legacy := false
	var spells := ""
	var spell_level := 3
	var loadout := ""
	var tomes := ""
	var fuse := ""
	var evolve := ""
	var grimoire := ""
	var gold_arg := -1
	var open_chest := ""
	var pickups_on := false
	var die_at := -1.0
	var objective := ""
	var endless_min := -1.0   # --endless[=MIN]: the boss is already down; MIN minutes of endless have gone by (dev)
	var obj_stand := false
	var obj_reward := false
	var shrine_pick := false
	var augment := ""
	var discover := "satellite_battery,thunderclap,steam_burst,starfall_volley,cataclysm"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--stress="):
			_stress = int(a.substr(9))
		elif a.begins_with("--shot-ticks="):
			_shot_ticks = int(a.substr(13))
		elif a.begins_with("--time="):
			_time = float(a.substr(7))
		elif a.begins_with("--shot="):
			shot = a.substr(7)
		elif a.begins_with("--uitest="):
			uitest = a.substr(9)
		elif a.begins_with("--pausetest="):
			pausetest = a.substr(12)
		elif a.begins_with("--endtest="):
			endtest = a.substr(10)
		elif a.begins_with("--time-scale="):
			Engine.time_scale = float(a.substr(13))
			Engine.max_physics_steps_per_frame = maxi(8, ceili(Engine.time_scale * 2.0))
		elif a.begins_with("--skip-to="):
			var parts := a.substr(10).split(":")
			_skip = parts[0].to_int() * 60.0 + (parts[1].to_float() if parts.size() > 1 else 0.0)
		elif a.begins_with("--seed="):
			seed_arg = int(a.substr(7))
		elif a.begins_with("--kitebot="):
			_kite = float(a.substr(10))
		elif a == "--lineup":
			_lineup_on = true
		elif a.begins_with("--spawn="):
			_spawn_spec = a.substr(8)
		elif a.begins_with("--king"):
			_king = int(a.substr(7)) if a.length() > 7 else 1
		elif a.begins_with("--hazard="):
			_hazard_demo = a.substr(9)
		elif a == "--nowaves":
			_nowaves = true
		elif a.begins_with("--event="):
			_event_arg = a.substr(8)
		elif a == "--stress-hazards":
			_stress_haz = true
		elif a.begins_with("--spells="):
			spells = a.substr(9)
		elif a == "--allspells":
			spells = "bolt,orbit,nova,fireball,chain_spark,thornline"
			spell_level = 5
		elif a.begins_with("--loadout="):
			loadout = a.substr(10)
		elif a.begins_with("--fuse="):
			fuse = a.substr(7)
		elif a.begins_with("--evolve="):
			evolve = a.substr(9)
		elif a.begins_with("--fusion-odds="):
			Sim.fusion_odds_override = float(a.substr(14))
		elif a.begins_with("--grimoire="):
			grimoire = a.substr(11)
		elif a.begins_with("--discover="):
			discover = a.substr(11)
		elif a.begins_with("--cards="):
			Sim.force_cards = a.substr(8).split(",")
		elif a.begins_with("--tomes="):
			tomes = a.substr(8)
		elif a == "--alltomes":
			tomes = "damage:5,area:5,crit:5,projectiles:5"
		elif a.begins_with("--spell-level="):
			spell_level = int(a.substr(14))
		elif a.begins_with("--shot-on="):
			_shot_on = a.substr(10)
		elif a.begins_with("--cam-dist="):
			_arena.rig.camera.position.z = float(a.substr(11))
		elif a == "--legacy":
			legacy = true
		elif a == "--showcase":
			_showcase = true
		elif a == "--shot-warn":
			_shot_warn = true
		elif a == "--force-ring":
			_force_ring = true
		elif a.begins_with("--force-rarity="):
			Sim.force_rarity = a.substr(15).split(",")
		elif a == "--force-swarm":
			_force_swarm = true
		elif a.begins_with("--until="):
			_until = float(a.substr(8))
		elif a == "--vfxbench":
			_vfxbench = true
		elif a == "--bot" or a.begins_with("--bot="):
			_bot = a.substr(6) if a.length() > 6 else "skilled"
		elif a.begins_with("--speed="):
			_bot_speed = int(a.substr(8))
		elif a.begins_with("--bot-players="):
			_bot_players = clampi(int(a.substr(14)), 1, 4)
		elif a.begins_with("--spread="):
			_spread = float(a.substr(9))
		elif a.begins_with("--bot-until="):
			_bot_until = float(a.substr(12))
		elif a.begins_with("--bot-shot="):
			var bs := a.substr(11).split("@")
			_bot_shot = bs[0]
			_bot_shot_at = _parse_mmss(bs[1]) if bs.size() > 1 else 600.0
		elif a.begins_with("--bot-fps="):
			_bot_fps_at = _parse_mmss(a.substr(10))
		elif a == "--wavetest":
			_wavetest = true
		elif a == "--god":
			god = true
		elif a.begins_with("--gold="):
			gold_arg = int(a.substr(7))
		elif a.begins_with("--open-chest="):
			open_chest = a.substr(13)
		elif a.begins_with("--chest-hold="):
			Sim.chests._hold_time = float(a.substr(13))
		elif a.begins_with("--objective="):
			objective = a.substr(12)
		elif a == "--endless" or a.begins_with("--endless="):
			endless_min = float(a.substr(10)) if a.length() > 10 else 0.0
			Sim.endless_policy = "keep"
		elif a == "--objective-stand":
			obj_stand = true
		elif a == "--objective-reward":
			obj_reward = true
		elif a == "--shrine-pick":
			shrine_pick = true
		elif a.begins_with("--augment="):
			augment = a.substr(10)
		elif a == "--pickups":
			pickups_on = true
		elif a.begins_with("--die-at="):
			die_at = float(a.substr(9))
		elif a == "--overview":
			_overview = true
		elif a == "--nohud":
			_nohud = true
		elif a == "--pacetest":
			_pace = true
		elif a == "--still":
			_still = true
		elif a.begins_with("--at="):
			var xz := a.substr(5).split(",")
			var pl: PlayerState = Sim.players[0]
			pl.pos = Vector2(float(xz[0]), float(xz[1]))
			pl.prev_pos = pl.pos
		elif a.begins_with("--stucktest"):
			_stuck = float(a.substr(12)) if a.length() > 12 else 3.0
		elif a == "--autopick":
			Sim.level_up.connect(_autopick)
			Sim.chest_opened.connect(_autoclose)
			Sim.pick_offered.connect(_autopick_pick)
		elif a == "--autopick-owned":
			_owned_only = true
			Sim.level_up.connect(_autopick)
			Sim.chest_opened.connect(_autoclose)
			Sim.pick_offered.connect(_autopick_pick)
	if _nohud:
		_hud.visible = false
	if _overview:
		_arena.rig.enter_overview()
		for c in _arena.get_children():
			if c is WorldEnvironment:
				c.environment.fog_enabled = false # fog would wash out a 175 u high camera
	if _stress > 0:
		_hud.set_dev_visible(true)
		Sim.waves.enabled = false
		Sim.players[0].invulnerable = true
		if _skip > 0.0:
			Sim.waves.elapsed = _skip   # the stress mix is that time's row (specials included)
		Sim.waves.spawn_burst(_stress, Vector2.ZERO, 5.0, 28.0)
		Sim.ticked.connect(_top_up_stress)
	if legacy:
		Sim.legacy_tuning = true
		Sim.restart(seed_arg if seed_arg >= 0 else randi())
	elif seed_arg >= 0:
		Sim.restart(seed_arg)
	if spells != "":
		for sid in spells.split(","):
			var pl0: PlayerState = Sim.players[0]
			if pl0.find_spell(sid) == null and Sim.spell_def(sid):
				pl0.spells.append(SpellInstance.new(Sim.spell_def(sid)))
			if pl0.find_spell(sid):
				pl0.find_spell(sid).level = spell_level
	if loadout != "":
		var pl1: PlayerState = Sim.players[0]
		pl1.spells.clear()
		for part in loadout.split(","):
			var kv := part.split(":")
			if Sim.spell_def(kv[0]):
				var inst := SpellInstance.new(Sim.spell_def(kv[0]))
				inst.level = int(kv[1]) if kv.size() > 1 else 1
				pl1.spells.append(inst)
	if fuse != "" or evolve != "":
		var fd: SpellDef = null
		if fuse != "":
			var ab := fuse.split("+")
			fd = Sim.fusion_for(ab[0], ab[1]) if ab.size() == 2 else null
		else:
			fd = Sim.evolution_for(evolve)
		if fd == null:
			push_error("--fuse / --evolve: no such recipe")
		else:
			var pl2: PlayerState = Sim.players[0]
			pl2.spells.clear()
			var fi := SpellInstance.new(fd)
			fi.level = mini(fd.max_level, spell_level if spell_level != 3 or fuse != "" else 2)
			pl2.spells.append(fi)
	if tomes != "":
		for part in tomes.split(","):
			var kv := part.split(":")
			if Sim.stat_def(kv[0]):
				Sim.dev_give_tome(Sim.players[0], kv[0], int(kv[1]) if kv.size() > 1 else 1)
	if gold_arg >= 0:
		Sim.gold = gold_arg
	if pickups_on:
		_drop_pickups()
	if die_at >= 0.0:
		Sim.ticked.connect(_die_at_check.bind(die_at))
	if open_chest != "":
		var parts := open_chest.split(":")
		Sim.open_chest(0, parts[1] if parts.size() > 1 else "elite", int(parts[0]))
	Sim.spell_fused.connect(_on_recipe_found.bind(true))
	Sim.spell_evolved.connect(_on_recipe_found.bind(false))
	if augment != "":
		for pair in augment.split(","):
			var ap := pair.split(":")
			if ap.size() == 2 and not Sim.add_augment(Sim.players[0], ap[0], ap[1]):
				push_warning("--augment: %s cannot take %s" % [ap[0], ap[1]])
	if objective != "":
		_dev_objective(objective, obj_stand)
	if shrine_pick:
		Sim.queue_shrine_pick(0)
	if obj_reward:
		Sim.queue_augment_pick(0)
	if _lineup_on:
		_lineup()
	if _spawn_spec != "" or _king > 0 or _hazard_demo != "" or _nowaves:
		_dev_scene()
	if _event_arg != "":
		Sim.map_events.force(MapEventManager.Kind.GOLD_RUSH if _event_arg.begins_with("rush") else MapEventManager.Kind.TREASURE_GOBLIN)
	if _force_ring:
		Sim.waves.force_encircle()
	if _force_swarm:
		Sim.waves.force_swarm()
	if _kite > 0.0:
		_kite_bot(_kite)
	if god:
		Sim.players[0].invulnerable = true
	if _skip > 0.0:
		_hud.set_dev_visible(true)
		Sim.skip_to(_skip)
		# Roughly what a real run would have by now: about one level per 45 s.
		Sim.grant_xp(Sim.PROGRESSION.xp_to_next(int(_skip / 45.0)) * int(_skip / 45.0))
	if endless_min >= 0.0:
		Sim.dev_endless(endless_min)
	if _bot != "":
		for i in range(1, _bot_players):
			Sim.add_player(i, "")
			if _spread > 0.0:
				for k in 24:   # the first clear spot on a ring around the spawn
					var at: Vector2 = Sim.map.def.spawn + Vector2(_spread, 0.0).rotated(i * 2.1 + k * 0.26)
					if Sim.map.spawn_ok(at, 1.0):
						Sim.players[i].pos = at
						Sim.players[i].prev_pos = at
						break
		if _bot_players > 1 and not _nohud:
			add_child(CoopStatus.new())   # the team column / lives heart / revive panel, as in an online run
			_arena.add_child(PlayerMarkers.new())   # rings, nameplates, revive circles and the teammate arrows
		_bot_run(seed_arg)
	elif _vfxbench:
		_vfx_bench()
	elif _wavetest:
		_wave_test()
	elif _pace:
		_pace_test()
	elif _stuck > 0.0:
		_stuck_test(_stuck)
	elif grimoire != "":
		_grimoire_test(grimoire, discover)
	elif pausetest != "":
		_pause_test(pausetest)
	elif endtest != "":
		_end_test(endtest)
	elif uitest != "":
		_ui_test(uitest)
	elif shot != "":
		_shot(shot)

static func _has_flag(prefix: String) -> bool:
	for a in OS.get_cmdline_user_args():
		if a == prefix or (prefix.ends_with("=") and a.begins_with(prefix)) or a.begins_with(prefix + "="):
			return true
	return false

func _exit_tree() -> void:
	if KbdNav.inst != null and KbdNav.inst.pad_lost.is_connected(_on_pad_lost):
		KbdNav.inst.pad_lost.disconnect(_on_pad_lost)
	if Sim.ticked.is_connected(_net_host_tick):
		Sim.ticked.disconnect(_net_host_tick)
	if Sim.player_downed.is_connected(_nt_downed):
		Sim.player_downed.disconnect(_nt_downed)
		Sim.player_revived.disconnect(_nt_revived)
	if Sim.level_up.is_connected(_autopick):
		Sim.level_up.disconnect(_autopick)
	if Sim.pick_offered.is_connected(_autopick_pick):
		Sim.pick_offered.disconnect(_autopick_pick)
	if Sim.chest_opened.is_connected(_autoclose):
		Sim.chest_opened.disconnect(_autoclose)
	if Sim.ticked.is_connected(_top_up_stress):
		Sim.ticked.disconnect(_top_up_stress)
	Engine.time_scale = 1.0
	Engine.max_physics_steps_per_frame = 8

func _autopick_pick(player_id: int, _kind: String, _cards: Array) -> void:
	Sim.pick_card.call_deferred(player_id, 0)

## Dev (--objective=): starts the objective now and parks the player beside (or, with stand, inside) the clearing.
func _dev_objective(kind_name: String, stand: bool) -> void:
	var k: int = ["hold", "totems", "defend", "hunt", "light", "rifts", "orb", "shards", "braziers"].find(kind_name)
	if k < 0:
		push_warning("--objective: unknown kind %s" % kind_name)
		return
	Sim.waves.enabled = false
	var pl: PlayerState = Sim.players[0]
	Sim.objectives.start(k, Sim.run_time(), Sim.players)
	var o := Sim.objectives
	if k != ObjectiveManager.Kind.HUNT:
		pl.pos = o.center + (Vector2.ZERO if stand else Vector2(0, 4.0))
		pl.prev_pos = pl.pos
	pl.invulnerable = true

func _autoclose(player_id: int, _items: Array, _source: String) -> void:
	Sim.close_chest.call_deferred(player_id)

func _autopick(player_id: int, level: int, cards: Array) -> void:
	var i := randi() % cards.size()
	if _owned_only:
		var ok: Array[int] = []
		for k in cards.size():
			if cards[k]["type"] != "spell_new":
				ok.append(k)
		if not ok.is_empty():
			i = ok[randi() % ok.size()]
	print("LEVEL UP -> %d (player %d picked: %s)" % [level, player_id, cards[i]["name"]])
	Sim.apply_card.call_deferred(player_id, i)

## Dev (--pickups): one of every kind in a row 5 units ahead of (north of) the player, out of magnet range.
func _drop_pickups() -> void:
	var c: Vector2 = Sim.players[0].pos + Vector2(0, -3.6)
	Sim.players[0].magnet_radius = 0.5
	var kinds := [PickupManager.KIND_XP, PickupManager.KIND_GOLD, PickupManager.KIND_FOOD, PickupManager.KIND_MAGNET,
		PickupManager.KIND_BOMB, PickupManager.KIND_FREEZE, PickupManager.KIND_CHEST]
	for k in kinds.size():
		var p := c + Vector2((k - 3) * 2.3, 0)
		Sim.pickups.spawn(p, 5 if kinds[k] == PickupManager.KIND_XP else 3, Sim.rng_loot, kinds[k])
	for k in 5:
		Sim.pickups.spawn(c + Vector2(-6.9 + k * 0.5, 1.6), 1, Sim.rng_loot, PickupManager.KIND_GOLD)
		Sim.pickups.spawn(c + Vector2(4.6 + k * 0.5, 1.6), 1, Sim.rng_drops, PickupManager.KIND_XP)

func _die_at_check(at: float) -> void:
	var pl: PlayerState = Sim.players.get(0)
	if pl != null and pl.alive and Sim.run_time() >= at:
		Sim.ticked.disconnect(_die_at_check)
		pl.invulnerable = false
		if Sim.players.size() > 1:
			pl.second_wind_left = 0   # co-op: a real fall (a teammate has to revive it), not a Second Wind
		Sim.enemies.hurt_player(pl, 9999.0, 0, pl.pos + Vector2(2.5, 1.0))

func _top_up_stress() -> void:
	var missing := _stress - Sim.enemies.count
	if missing > 0:
		Sim.waves.spawn_burst(missing, Sim.players[0].pos, 14.0, 24.0)
	if _stress_haz and Sim.tick % 20 == 0 and Sim.hazards.count < 14:
		var c: Vector2 = Sim.players[0].pos
		var a := float(Sim.tick) * 0.7
		var q := c + Vector2.from_angle(a) * (4.0 + fposmod(float(Sim.tick) * 0.37, 7.0))
		match (Sim.tick / 20) % 4:
			0: Sim.hazards.spawn_circle(q, 2.0, 1.4, 10.0, HazardManager.Style.DANGER, 0)
			1: Sim.hazards.spawn_zone(q, 1.6, 4.0, 6.0, HazardManager.Style.POISON, 0)
			2: Sim.hazards.spawn_mortar(c + Vector2(8, -8), q, 1.6, 1.4, 8.0, 0, 3.0, 6.0)
			3: Sim.hazards.spawn_line(q, Vector2.from_angle(a + 2.0), 14.0, 0.6, 1.2, 8.0, HazardManager.Style.DANGER, 0)

func _wander(i: int) -> void:
	# Scripted input through the normal command path: wander in a slow loop.
	if _still:
		Sim.submit_input(0, InputCommand.make(Vector2.ZERO, false))
		return
	var a := i * 0.012
	Sim.submit_input(0, InputCommand.make(Vector2(cos(a), sin(a * 0.8)), i % 240 == 45))

func _shot(path: String) -> void:
	var ticks := _shot_ticks if _shot_ticks > 0 else maxi(90, int(_time * 60.0))
	if _shot_on != "":
		await _wait_event(_shot_on)
		await get_tree().create_timer(_time if _time > 0.0 else 0.3).timeout # --time = delay after the event
		await _save(path)
		get_tree().quit()
		return
	if _force_ring:
		# Ring shot: run until the ring has spawned, then --time seconds more (default 0.5).
		var spawned := [_shot_warn]  # --shot-warn: skip the wait, so the shot lands during the warning
		Sim.waves.encircle_spawned.connect(func(_n): spawned[0] = true)
		var i := 0
		while not spawned[0]:
			await get_tree().physics_frame
			_wander(i)
			i += 1
		ticks = int((_time if _time > 0.0 else 0.5) * 60.0)
	if _force_swarm:
		var released := [false]
		Sim.waves.swarm_spawned.connect(func(_n, _d): released[0] = true)
		var j := 0
		while not released[0]:
			await get_tree().physics_frame
			_wander(j)
			j += 1
		ticks = int((_time if _time > 0.0 else 2.5) * 60.0)
	if _showcase:
		await _showcase_wait()
		ticks = 0
	var frames0 := Engine.get_process_frames()
	var t_start := Time.get_ticks_usec()
	for i in ticks:
		await get_tree().physics_frame
		_wander(i)
	if _stress > 0:
		await _measure_fps()
	elif _skip > 0.0 and _time <= 0.0 and not _force_ring and not _showcase:
		while Sim.run_state == Sim.RunState.RUNNING:
			await get_tree().process_frame
		await get_tree().create_timer(2.5).timeout
	else:
		var secs := (Time.get_ticks_usec() - t_start) / 1e6
		print("RUN secs=%.1f avg_fps=%.1f kills=%d level=%d enemies=%d run_time=%.0f sim_ms=%.2f" % [
			secs, (Engine.get_process_frames() - frames0) / secs, Sim.enemies.kills,
			Sim.progress.level, Sim.enemies.count, Sim.run_time(), Sim.tick_usec / 1000.0])
	await get_tree().create_timer(0.1).timeout
	await _save(path)
	get_tree().quit()

## Type id by model / display name (spitter, brute_king, ...), or -1.
func _type_by_name(n: String) -> int:
	for k in Sim.enemies.defs.size():
		if Sim.enemies.defs[k].model_name() == n.to_lower():
			return k
	for k in Sim.enemies.defs.size():   # --spawn=centipede finds the head (model centipede_head)
		if Sim.enemies.defs[k].display_name.to_lower().replace(" ", "_") == n.to_lower():
			return k
	return -1

## Dev (--spawn / --king / --hazard / --nowaves): a quiet arena with exactly what the screenshot needs.
func _dev_scene() -> void:
	Sim.waves.enabled = false
	Sim.enemies.clear()
	var pl: PlayerState = Sim.players[0]
	pl.invulnerable = true
	var armed := false
	for a in OS.get_cmdline_user_args():
		armed = armed or a == "--armed" or a.begins_with("--loadout") or a.begins_with("--spells")
	if not armed:
		pl.spells.clear()   # unarmed unless --armed / --loadout: the enemies under study stay alive
	var c := pl.pos
	if _spawn_spec != "":
		var slot := 0
		for part in _spawn_spec.split(","):
			var f := part.split(":")
			var t := _type_by_name(f[0])
			if t < 0:
				push_error("--spawn: unknown type " + f[0])
				continue
			var n := int(f[1]) if f.size() > 1 else 1
			var kind := 0
			var mods: Array = []
			for k in range(2, f.size()):
				if f[k] == "elite":
					kind = 1
				elif f[k] == "boss":
					kind = 2
				else:
					for mn in f[k].split("+"):
						for m in EnemyManager.ALL_MODS:
							if EnemyManager.MOD_NAMES[m].to_lower() == mn.to_lower():
								mods.append(m)
			if not mods.is_empty() and kind == 0:
				kind = 1
			for k in n:
				var q := c + Vector2((slot % 9 - 4) * 2.6, -5.0 - (slot / 9) * 3.2)
				slot += 1
				var i := Sim.enemies.spawn(t, q, kind, 1.0, false, PI * 0.5)
				for m in mods:
					Sim.enemies.add_mod(i, m)
	if _king > 0:
		var kt := -1
		for k in Sim.enemies.defs.size():
			if Sim.enemies.defs[k].final_boss and (Sim.enemies.defs[k] == Sim.map.def.boss if Sim.map.def.boss != null else Sim.enemies.defs[k].boss_kind == 0):
				kt = k   # the map's own boss (graveyard: the Hollow Sexton), else the last final boss
		var ki := Sim.enemies.spawn(kt, c + Vector2(0, -8), 2, 40.0, false, PI * 0.5)
		match _king:   # the boss has four phases now (EnemyManager.BOSS_PHASES): 1 = first ... 4 = last, 5 = last and nearly dead
			2:
				Sim.enemies.boss_force_phase(ki, 1, 0.8)
			3:
				Sim.enemies.boss_force_phase(ki, 2, 0.8)
			4:
				Sim.enemies.boss_force_phase(ki, 3, 0.8)
			5:
				Sim.enemies.boss_force_phase(ki, 3, 0.02)
	if _hazard_demo != "":
		_hazard_demo_scene(c)

## Dev (--hazard=all): one of everything, parked half-filled so a screenshot can read each telegraph.
func _hazard_demo_scene(c: Vector2) -> void:
	var hz := Sim.hazards
	var items := []
	# Circles at 25 / 60 / 90 % fill, one each style.
	for k in 3:
		var i := hz.spawn_circle(c + Vector2(-7.0 + k * 3.8, -5.5), 1.9, 9.0, 10.0, HazardManager.Style.DANGER, 0)
		hz.age[i] = [0.25, 0.6, 0.9][k] * 9.0
	var b := hz.spawn_circle(c + Vector2(6.5, -6.0), 3.2, 9.0, 26.0, HazardManager.Style.BOSS, 0)
	hz.age[b] = 0.55 * 9.0
	# Line (a hexer beam) at 60 % and a fired beam flash
	var ln := hz.spawn_line(c + Vector2(-9.0, 2.5), Vector2(1, -0.18), 15.0, 0.55, 9.0, 14.0, HazardManager.Style.DANGER, 0)
	hz.age[ln] = 0.6 * 9.0
	# Puddles
	hz.spawn_zone(c + Vector2(4.5, 3.0), 1.7, 600.0, 6.0, HazardManager.Style.POISON, 0)
	hz.spawn_zone(c + Vector2(8.0, 4.0), 1.2, 600.0, 6.0, HazardManager.Style.FIRE, 0)
	# Mortar glob in the air, a meteor falling, a bloater-style orb
	var m := hz.spawn_mortar(c + Vector2(-3.0, -9.0), c + Vector2(-2.5, 3.5), 1.6, 9.0, 8.0, 0, 3.0, 6.0)
	hz.age[m] = 0.5 * 9.0
	var mt := hz.spawn_circle(c + Vector2(2.5, 6.0), 1.8, 9.0, 16.0, HazardManager.Style.FIRE, 0, HazardManager.F_SKY)
	hz.age[mt] = 0.7 * 9.0
	var orb := hz.spawn_circle(c + Vector2(-3.5, 6.0), 2.2, 9.0, 22.0, HazardManager.Style.DANGER, 0, HazardManager.F_ORB)
	hz.age[orb] = 0.45 * 9.0
	# Rock wall
	for k in 3:
		hz.spawn_rock(c + Vector2(9.0, -1.5 + k * 1.7), 0.95, 600.0)

## Dev: freezes the sim with a tidy row of every enemy type, then an elite row, in front of the wizard.
func _lineup() -> void:
	Sim.waves.enabled = false
	Sim.enemies.clear()
	var pl: PlayerState = Sim.players[0]
	pl.invulnerable = true
	pl.spells.clear()
	var c := pl.pos
	var types := Sim.enemies.defs.size()
	for row in 2:
		for t in types:
			var x := (t - (types - 1) * 0.5) * 2.6
			var h := PI * 0.5 + (0.5 if t % 2 == 0 else -0.5) * (1.0 if row == 1 else 0.0)
			Sim.enemies.spawn(t, c + Vector2(x, -3.0 - row * 3.4), row, 1.0, false, h)
	if OS.get_cmdline_user_args().has("--boss"):
		Sim.enemies.spawn(2, c + Vector2(7.5, -8.5), 2, 1.0, false, PI * 0.5)
	Sim.paused = true

## Dev: runs (wandering) until the named sim event fires. levelup = forces one level.
func _wait_event(ev: String) -> void:
	var fired := [false]
	var cb := func(_a = null, _b = null, _c = null, _d = null, _e = null, _f = null, _g = null): fired[0] = true
	match ev:
		"nova": Sim.nova_cast.connect(cb)
		"fireball": Sim.fireball_land.connect(cb)
		"chain": Sim.chain_arc.connect(cb)
		"thorn": Sim.thorn_spike.connect(cb)
		"echo": Sim.echo_cast.connect(cb)
		"spread": Sim.burn_spread.connect(cb)
		"levelup": Sim.player_leveled.connect(cb)
		"beam": Sim.beam_cast.connect(cb)
		"glaive": Sim.glaive_cast.connect(cb)
		"slam": Sim.landing_slam.connect(cb)
		"dash": Sim.player_dash.connect(cb)
		"blink": Sim.player_blink.connect(cb)
		"dodge": Sim.player_dodged.connect(cb)
		"fx": Sim.fx_event.connect(cb)               # any fused / evolved spell effect (zones, strikes, pops)
		"cast": Sim.fireball_cast.connect(cb)
		"chest": Sim.chest_opened.connect(cb)
		"secondwind": Sim.second_wind.connect(cb)
		"pickup": Sim.pickup_collected.connect(cb)
		"bomb": Sim.bomb_blast.connect(cb)
		"died": Sim.enemy_died.connect(cb)
		"hazard": Sim.hazard_fired.connect(cb)
		"boss_phase": Sim.boss_phase.connect(cb)
		"rock": Sim.rock_spawned.connect(cb)
		"shield": Sim.shield_popped.connect(cb)
		"victory": Sim.run_ended.connect(cb)
		"pick": Sim.pick_offered.connect(cb)
		"objective": Sim.objective_started.connect(cb)
		"shrine": Sim.shrine_charged.connect(cb)
	var i := 0
	while not fired[0]:
		await get_tree().physics_frame
		_wander(i)
		i += 1
		if ev == "levelup" and i == 120:
			Sim.grant_xp(Sim.progress.xp_to_next - Sim.progress.xp + 1.0)
		if i > 3600:
			break

## Dev: puts a few casters and chargers around the (stationary) player, then waits for a
## charger telegraph and live caster shots so a screenshot shows all three.
func _showcase_wait() -> void:
	var c: Vector2 = Sim.players[0].pos
	for k in 5:
		Sim.enemies.spawn(3, c + Vector2.from_angle(k * 1.1 + 0.3) * 9.5)
	for k in 3:
		Sim.enemies.spawn(4, c + Vector2.from_angle(2.0 + k * 0.5) * 7.5)
	# near-field mix: two of each melee type, then an elite of a few types and one boss-class Brute
	for t in [0, 1, 2]:
		for k in 2:
			Sim.enemies.spawn(t, c + Vector2.from_angle(t * 2.1 + k * 0.7 + 4.0) * (5.5 + k * 1.5))
	Sim.enemies.spawn(1, c + Vector2(-6.5, 1.0), 1)
	Sim.enemies.spawn(2, c + Vector2(6.0, 3.0), 1)
	Sim.enemies.spawn(3, c + Vector2(-2.0, -7.0), 1)
	if OS.get_cmdline_user_args().has("--boss"):
		Sim.enemies.spawn(2, c + Vector2(0.0, -6.0), 2)
	for f in 900:
		await get_tree().physics_frame
		var tele := false
		for i in Sim.enemies.count:
			if Sim.enemies.type[i] == 4 and Sim.enemies.state[i] == EnemyManager.ST_TELEGRAPH \
					and Sim.enemies.timer[i] < 0.35:
				tele = true
		if tele and Sim.enemy_projectiles.count >= 2:
			return

func _ui_test(dir: String) -> void:
	for i in 300:
		await get_tree().physics_frame
		_wander(i)
		if i == 120:
			Sim.progress.xp += 3.0 # so the XP bar shows some fill
	await _save(dir + "/hud.png")
	# Force level-ups until the three cards show every card type (nicer screenshot).
	for attempt in 40:
		Sim.grant_xp(Sim.progress.xp_to_next - Sim.progress.xp)
		await get_tree().process_frame
		await get_tree().process_frame
		var types := {}
		for c in Sim.current_levelup()["cards"]:
			types[c["type"]] = true
		if types.size() == 3:
			break
		var pick := 0
		for k in Sim.current_levelup()["cards"].size():
			if Sim.current_levelup()["cards"][k]["type"] == "stat":
				pick = k # take stats so spells stay low-level for the shot
		Sim.apply_card(0, pick)
	# Queue a second level-up behind the visible one to check queueing.
	Sim.grant_xp(Sim.progress.xp_to_next - Sim.progress.xp)
	await get_tree().create_timer(1.0).timeout
	var t0 := Sim.tick
	var pos0: Vector2 = Sim.players[0].pos
	await get_tree().create_timer(1.0).timeout
	print("PAUSE CHECK paused=%s tick %d -> %d, player moved=%s" % [
		Sim.paused_for_levelup, t0, Sim.tick, Sim.players[0].pos != pos0])
	await _save(dir + "/levelup.png")
	Sim.apply_card(0, 1)
	await get_tree().create_timer(0.4).timeout
	print("QUEUE CHECK still paused for second level-up: %s" % Sim.paused_for_levelup)
	Sim.apply_card(0, 1)
	var t1 := Sim.tick
	await get_tree().create_timer(0.5).timeout
	print("RESUME CHECK paused=%s tick %d -> %d" % [Sim.paused_for_levelup, t1, Sim.tick])
	get_tree().quit()

## Circle-kiting bot: runs a circle around the map's player spawn at full speed, never dashes.
## Refills its HP when low so the whole window is simulated; damage_taken is the measure.
## --kitebot=S ends at absolute run time S (so with --skip-to=8:00 use 660 for 3 minutes).
func _kite_bot(duration: float) -> void:
	const R := 11.0
	var centre: Vector2 = Sim.map.def.spawn
	var refills := 0
	while Sim.run_time() < duration and Sim.run_state == Sim.RunState.RUNNING:
		await get_tree().physics_frame
		var pl: PlayerState = Sim.players[0]
		if pl.hp < 30.0: # keep the bot alive for the whole window so damage_taken stays comparable
			pl.hp = pl.max_hp
			refills += 1
		var p: Vector2 = pl.pos - centre
		var r := p.length()
		var dir := Vector2(1, 0)
		if r > 1.0:
			var tangent := Vector2(-p.y, p.x) / r
			dir = (tangent + (-p / r) * (r - R) * 0.4).limit_length(1.0)
		Sim.submit_input(0, InputCommand.make(dir, false))
	var st: PlayerStats = Sim.players[0].stats
	print("KITEBOT seed=%d sim_time=%.0f state=%d damage_taken=%.0f hp_refills=%d kills=%d level=%d hp=%.0f alive_enemies=%d" % [
		Sim.run_seed, Sim.run_time(), Sim.run_state, st.damage_taken, refills, st.kills, Sim.progress.level,
		Sim.players[0].hp, Sim.enemies.count])
	get_tree().quit()

## Dev: counts enemies that barely move over `secs` while far from the player. Casters hold a range
## band and chargers pause on purpose, so only approaching (non-caster, non-charger-pause) enemies count.
func _stuck_test(secs: float) -> void:
	for i in 480:
		await get_tree().physics_frame
		_wander(i)
	var n0 := Sim.enemies.count
	var start := {}
	for i in n0:
		start[Sim.enemies.uid[i]] = Sim.enemies.pos[i]
	var i0 := 480
	for i in int(secs * 60.0):
		await get_tree().physics_frame
		_wander(i0 + i)
	var pl: Vector2 = Sim.players[0].pos
	var checked := 0
	var stuck := 0
	var lines := []
	for i in Sim.enemies.count:
		var u: int = Sim.enemies.uid[i]
		if not start.has(u):
			continue
		var t: int = Sim.enemies.type[i]
		if Sim.enemies.defs[t].behavior == EnemyDef.Behavior.CASTER or Sim.enemies.state[i] != EnemyManager.ST_APPROACH:
			continue
		var p: Vector2 = Sim.enemies.pos[i]
		if p.distance_to(pl) < 6.0:
			continue
		checked += 1
		if p.distance_to(start[u]) < 0.3:
			stuck += 1
			lines.append("  uid=%d type=%d pos=(%.1f,%.1f) player_dist=%.1f in_water=%s" % [u, t, p.x, p.y, p.distance_to(pl), Sim.map.in_water(p)])
	print("STUCKTEST enemies=%d checked=%d stuck=%d (moved < 0.3 in %.0fs, > 6 from player)" % [n0, checked, stuck, secs])
	for l in lines.slice(0, 12):
		print(l)
	get_tree().quit()

func _pace_test() -> void:
	# 1) Walk-away check: one enemy of each base type 3 u behind a player walking straight away.
	Sim.waves.enabled = false
	var pl: PlayerState = Sim.players[0]
	pl.invulnerable = true
	pl.spells.clear() # nothing may kill the chasers during the walk
	var start := pl.pos
	for t in [1, 0, 2]:
		Sim.enemies.clear()
		pl.pos = start
		pl.prev_pos = start
		Sim.enemies.spawn(t, start + Vector2(-3, 0))
		var d0 := pl.pos.distance_to(Sim.enemies.pos[0])
		for i in 300:
			await get_tree().physics_frame
			Sim.submit_input(0, InputCommand.make(Vector2(1, 0.15).normalized(), false))
		print("PACE walk-away %s: gap %.1f -> %.1f after 5 s (player %.2f u/s)" % [
			Sim.enemies.defs[t].display_name, d0, pl.pos.distance_to(Sim.enemies.pos[0]), Sim.player_speed])
	Sim.enemies.clear()
	for def in Sim.PROGRESSION.starting_spells:
		pl.spells.append(SpellInstance.new(def))
	if OS.get_cmdline_user_args().has("--pace-walk-only"):
		get_tree().quit()
		return
	# 2) Alive counts over the run (stationary god player, level-ups auto-picked).
	Sim.waves.enabled = true
	var marks := [30.0, 60.0, 120.0, 300.0, 600.0, 900.0]
	for m in marks:
		while Sim.run_time() < m:
			Sim._physics_process(Sim.tick_dt) # tight loop: far faster than waiting for engine frames
			Sim.submit_input(0, InputCommand.make(Vector2.ZERO, false))
			if Sim.paused_for_levelup or Sim.tick % 600 == 0:
				await get_tree().process_frame
		print("PACE t=%d:%02d alive=%d cap=%d speed_mult=%.2f" % [int(m) / 60, int(m) % 60, Sim.enemies.count,
			Sim.DEFAULT_WAVES.target_alive(m), Sim.DEFAULT_WAVES.speed_mult(m)])
	get_tree().quit()

## Simulates the whole run with an invulnerable, stationary player who auto-kills everything within
## WAVETEST_KILL_RADIUS, and prints one line per run minute.
const WAVETEST_KILL_RADIUS := 14.0
const WAVETEST_KILLS_PER_S := 8.0       # kill rate at 0:00 ...
const WAVETEST_KILLS_GROWTH := 2.0      # ... plus this much per minute

func _wave_test() -> void:
	var pl: PlayerState = Sim.players[0]
	pl.invulnerable = true
	pl.magnet_radius = 60.0 # collects every gem, so the level column is meaningful
	var level_at := []
	Sim.set_physics_process(false) # only this loop ticks the sim, so minute boundaries are hit exactly
	var table: WaveTable = Sim.DEFAULT_WAVES.table
	var names := {WaveRow.Event.ENCIRCLE: "ring", WaveRow.Event.SWARM_LINE: "swarm",
		WaveRow.Event.ELITE_AMBUSH: "ambush", WaveDirector.EV_BOSS: "BOSS"}
	var events: Array = []
	for m in table.rows.size():
		events.append([])
	Sim.waves.event_fired.connect(func(k): events[mini(int((Sim.run_time() + (Sim.DEFAULT_WAVES.encircle_warn if k == WaveRow.Event.ENCIRCLE else 0.0)) / 60.0), events.size() - 1)].append(names.get(k, "?")))
	var n_rows := table.rows.size() - 1 # rows 0..19 are played; row 20 is the end of the run
	var alive_at := []     # alive at the start of each minute
	var spawned_at := []   # cumulative spawned / kills / elites at each minute start
	var kills_at := []
	var peak := []
	var wall := Time.get_ticks_msec()
	var worst_sim := 0
	for m in n_rows + 1:
		peak.append(0)
	var last_alive := 0
	while Sim.run_state == Sim.RunState.RUNNING and Sim.run_time() < _until * 60.0:
		var m := int(Sim.tick / 3600)
		if alive_at.size() <= m:
			level_at.append(Sim.progress.level)
			alive_at.append(Sim.enemies.count)
			spawned_at.append(Sim.enemies.spawned)
			kills_at.append(Sim.enemies.kills)
			if m == 5 or m == 10 or m == 15:
				var mix := {}
				var elites := 0
				for k in Sim.enemies.count:
					var nm: String = Sim.enemies.defs[Sim.enemies.type[k]].model_name()
					mix[nm] = int(mix.get(nm, 0)) + 1
					if Sim.enemies.elite[k] > 0:
						elites += 1
				print("WAVETEST mix@%d min (alive %d, elites %d): %s" % [m, Sim.enemies.count, elites, str(mix)])
		Sim.submit_input(0, InputCommand.make(Vector2.ZERO, false))
		Sim._physics_process(Sim.tick_dt)
		last_alive = Sim.enemies.count
		peak[mini(m, n_rows)] = maxi(peak[mini(m, n_rows)], last_alive)
		worst_sim = maxi(worst_sim, Sim.tick_usec)
		if Sim.tick % 15 == 0:
			# The "player": kills the nearest enemies within range, at a rate that grows with the run.
			for k in roundi((WAVETEST_KILLS_PER_S + WAVETEST_KILLS_GROWTH * Sim.run_time() / 60.0) * 0.25):
				var e := Sim.enemies.nearest(pl.pos, WAVETEST_KILL_RADIUS)
				if e < 0:
					break
				Sim.enemies.damage_enemy(e, 1.0e6, 0, "bolt")
		while Sim.paused_for_levelup:
			if not Sim.current_chest().is_empty():
				Sim.close_chest(Sim.current_chest()["player_id"])
			elif not Sim.current_pick().is_empty():
				Sim.pick_card(Sim.current_pick()["player_id"], 0)
			else:
				Sim.apply_card(Sim.current_levelup()["player_id"], 0)
		if Sim.tick % 1200 == 0:
			await get_tree().process_frame
	level_at.append(Sim.progress.level)
	alive_at.append(last_alive)
	spawned_at.append(Sim.enemies.spawned)
	kills_at.append(Sim.enemies.kills)
	print("WAVETEST seed=%d  (stationary invulnerable player killing the nearest enemies within %.0f u at %.0f/s + %.0f/s per minute; alive = at the start of the minute)" % [Sim.run_seed, WAVETEST_KILL_RADIUS, WAVETEST_KILLS_PER_S, WAVETEST_KILLS_GROWTH])
	print(" min | quota(start>end) | alive@start | peak | spawned | kills | level@start | events")
	for m in mini(n_rows, alive_at.size() - 1):
		var r: WaveRow = table.rows[m]
		print("  %2d | %4d > %4d      | %5d       | %4d | %6d  | %5d | %5d       | %s" % [m, r.minimum, r.minimum_end,
			alive_at[m], peak[m], spawned_at[m + 1] - spawned_at[m], kills_at[m + 1] - kills_at[m], level_at[m], ", ".join(events[m])])
	print("WAVETEST levels at 1/3/5/10 min: %s" % [[level_at[1] if level_at.size() > 1 else -1, level_at[3] if level_at.size() > 3 else -1, level_at[5] if level_at.size() > 5 else -1, level_at[10] if level_at.size() > 10 else -1]])
	print("WAVETEST end alive=%d total_spawned=%d total_kills=%d level=%d worst_tick_ms=%.2f wall_s=%.0f" % [
		alive_at[alive_at.size() - 1], Sim.enemies.spawned, Sim.enemies.kills, Sim.progress.level, worst_sim / 1000.0,
		(Time.get_ticks_msec() - wall) / 1000.0])
	get_tree().quit()

## Measures frame times over `secs` of real time (the caller keeps the game moving). Returns a stats line.
func _bench_window(label: String, secs: float, each_frame := Callable()) -> void:
	var vp: RID = get_viewport().get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(vp, true)
	var times: Array = []
	var gpu := 0.0
	var cpu := 0.0
	var draws := 0
	var t_end := Time.get_ticks_usec() + int(secs * 1e6)
	var last := Time.get_ticks_usec()
	var n := 0
	while Time.get_ticks_usec() < t_end:
		await get_tree().process_frame
		if each_frame.is_valid():
			each_frame.call(n)
		var now := Time.get_ticks_usec()
		times.append((now - last) / 1000.0)
		if (now - last) > 20000:
			print("VFXBENCH   spike in '%s' frame %d: %.1f ms (process %.1f ms, physics %.1f ms, sim tick %.2f ms, vfx_active %d)" % [label, n, (now - last) / 1000.0, Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0, Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0, Sim.tick_usec / 1000.0, Vfx.active_count()])
		last = now
		gpu += RenderingServer.viewport_get_measured_render_time_gpu(vp)
		cpu += RenderingServer.viewport_get_measured_render_time_cpu(vp)
		draws = maxi(draws, int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)))
		n += 1
	times.sort()
	var total := 0.0
	for t in times:
		total += t
	var p99: float = times[mini(times.size() - 1, int(times.size() * 0.99))]
	print("VFXBENCH %-14s frames=%4d avg_fps=%6.1f worst_ms=%6.1f p99_fps=%6.1f gpu_ms=%5.2f cpu_render_ms=%5.2f max_draws=%d vfx_active=%d" % [
		label, n, n / (total / 1000.0), times[times.size() - 1], 1000.0 / p99, gpu / maxi(n, 1), cpu / maxi(n, 1),
		draws, Vfx.active_count()])

func _vfx_bench() -> void:
	var pl: PlayerState = Sim.players[0]
	pl.invulnerable = true
	for i in 90:
		await get_tree().physics_frame
		_wander(i)
	# CPU cost of starting each pooled effect (min of 5 batches of 20 plays, microseconds per play).
	for fx in ["nova_cast", "death_poof", "level_up", "bolt_hit", "bolt_muzzle", "orbit_hit", "xp_pickup", "landing_slam"]:
		var best := 1.0e9
		for batch in 5:
			var t0 := Time.get_ticks_usec()
			for k in 20:
				Vfx.play(fx, pl.pos + Vector2(k * 0.1, 0), {"radius": 5.0})
			best = minf(best, (Time.get_ticks_usec() - t0) / 20.0)
			await get_tree().process_frame
		print("VFXBENCH play(%s) = %.0f us" % [fx, best])
	await _bench_window("idle", 3.0)
	# Nova bursts: the level-5 nova fires about every 3 s; the window spans several casts.
	var novas := [0]
	Sim.nova_cast.connect(func(_a, _b, _c, _d): novas[0] += 1)
	await _bench_window("nova+orbit", 10.0)
	print("VFXBENCH novas cast in window: %d" % novas[0])
	# Level-up: the VFX plays and the picker opens (sim paused until a card is picked).
	if Sim.level_up.is_connected(_autopick):
		Sim.level_up.disconnect(_autopick)
	Sim.grant_xp(Sim.progress.xp_to_next - Sim.progress.xp + 1.0)
	await _bench_window("levelup", 2.0)
	Sim.apply_card(0, 0)
	await get_tree().process_frame
	# Mass deaths: kill everything near the player repeatedly (death poofs are throttled by the director).
	var spawner := func(f):
		if f % 20 == 0 and Sim.enemies.count < 100:
			Sim.waves.spawn_burst(40, pl.pos, 3.0, 12.0)
		if f % 6 == 0:
			for k in 6:
				var e := Sim.enemies.nearest(pl.pos, 14.0)
				if e >= 0:
					Sim.enemies.damage_enemy(e, 1.0e5, 0, "bolt")
	await _bench_window("mass deaths", 6.0, spawner)
	# Worst case: everything at once, nova + level-up + deaths.
	Sim.grant_xp(Sim.progress.xp_to_next - Sim.progress.xp + 1.0)
	await _bench_window("all at once", 2.0, spawner)
	get_tree().quit()

func _counts(label: String) -> void:
	print("COUNTS %s nodes=%d objects=%d orphans=%d resources=%d" % [label,
		Performance.get_monitor(Performance.OBJECT_NODE_COUNT),
		Performance.get_monitor(Performance.OBJECT_COUNT),
		Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT),
		Performance.get_monitor(Performance.OBJECT_RESOURCE_COUNT)])

func _play(ticks: int) -> void:
	for i in ticks:
		await get_tree().physics_frame
		_wander(i)

func _force_defeat() -> void:
	for id in Sim.players:
		var p: PlayerState = Sim.players[id]
		p.hp = 0.0
		p.alive = false
		p.stats.killed_by_type = 2 # a Brute
	while not _end.visible:
		await get_tree().process_frame

func _end_test(dir: String) -> void:
	await _play(1200)
	_counts("run1")
	await _force_defeat()
	await get_tree().create_timer(1.0).timeout
	await _save(dir + "/defeat.png")
	for n in 2:
		_end.primary_button.pressed.emit() # same path as clicking TRY AGAIN
		await _play(1200)
		_counts("after_restart_%d (running, seed %d, tick %d)" % [n + 1, Sim.run_seed, Sim.tick])
		await _force_defeat()
		await get_tree().create_timer(1.0).timeout
	print("ENDTEST done")
	get_tree().quit()

## The Grimoire remembers fusions and evolutions across runs (user://grimoire.json).
func _on_recipe_found(_pid: int, _pos: Vector2, result_id: String, _x: Variant, _fused: bool) -> void:
	Grimoire.discover(result_id)

func _grimoire_test(path: String, discover: String) -> void:
	print("GRIMOIRE test start")
	Grimoire.path = "user://grimoire_shot.json" # never touch the real save
	Grimoire.clear(true)
	for id in discover.split(","):
		Grimoire.discover(id)
	await _play(60)
	_pause.open()
	_pause._open_grimoire()
	await get_tree().create_timer(0.5).timeout
	await _save(path)
	Grimoire.clear(true)
	get_tree().quit()

func _pause_test(dir: String) -> void:
	await _play(300)
	_pause.open()
	var t0 := Sim.tick
	await get_tree().create_timer(0.8).timeout
	print("PAUSE CHECK paused=%s tick %d -> %d" % [Sim.paused, t0, Sim.tick])
	await _save(dir + "/pause.png")
	_pause.close()
	var t1 := Sim.tick
	await get_tree().create_timer(0.5).timeout
	print("RESUME CHECK paused=%s tick %d -> %d" % [Sim.paused, t1, Sim.tick])
	get_tree().quit()

func _save(path: String) -> void:
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	img.save_png(path)
	print("SHOT saved ", path)

func _measure_fps() -> void:
	var frames := 0
	var worst := 0.0
	var sim_usec := 0
	var draws := 0
	var prims := 0
	var objs := 0
	var t0 := Time.get_ticks_usec()
	var last := t0
	while (Time.get_ticks_usec() - t0) < STRESS_MEASURE_SECONDS * 1e6:
		await get_tree().process_frame
		draws += int(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME))
		prims += int(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME))
		objs += int(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_OBJECTS_IN_FRAME))
		var now := Time.get_ticks_usec()
		worst = maxf(worst, (now - last) / 1000.0)
		last = now
		frames += 1
		sim_usec += Sim.tick_usec
	var secs := (last - t0) / 1e6
	print("STRESS enemies=%d avg_fps=%.1f worst_frame_ms=%.1f avg_sim_ms=%.2f kills=%d level=%d draws=%d prims=%d objects=%d" % [
		Sim.enemies.count, frames / secs, worst, sim_usec / 1000.0 / frames, Sim.enemies.kills, Sim.progress.level,
		draws / maxi(frames, 1), prims / maxi(frames, 1), objs / maxi(frames, 1)])


# ------------------------------------------------------------------ phase 8 autoplay bot

func _parse_mmss(t: String) -> float:
	var parts := t.split(":")
	return parts[0].to_int() * 60.0 + (parts[1].to_float() if parts.size() > 1 else 0.0)

## Plays the whole run with an AutoBot. The sim is ticked straight from this loop (many ticks per frame), so a 20 min
## run takes about a minute headless. Prints one BOT summary line (plus a BOTLOG line every 2 sim minutes).
## Co-op bots: walk to the nearest downed teammate and stand in the revive circle until they are back (the bar needs a helper inside).
func _bot_revive_walk(b: AutoBot) -> void:
	b.override_dir = Vector2.INF
	var to := AutoBot.revive_dir(b.player_id)
	if to != Vector2.INF:
		b.override_dir = to

func _bot_run(seed_arg: int) -> void:
	var skilled := _bot != "careless"   # "stationary" / "wander" pick upgrades like the skilled bot
	var headless := DisplayServer.get_name() == "headless"
	var per_frame := _bot_speed if _bot_speed > 0 else (200 if headless else 8)
	var bot := AutoBot.new(skilled, Sim.run_seed if seed_arg < 0 else seed_arg)
	if _bot == "stationary" or _bot == "wander":
		bot.mode = _bot
	var extra_bots: Array = []   # --bot-players=N: one more bot per extra wizard (they walk to a downed teammate and revive them)
	for i in range(1, _bot_players):
		var xb := AutoBot.new(skilled, (Sim.run_seed if seed_arg < 0 else seed_arg) + i * 101)
		xb.player_id = i
		extra_bots.append(xb)
	bot.override_dir = Vector2.INF
	var coop_log := {"downs": 0, "revives": 0, "events": []}   # BOTCOOP: how often a wizard went down / was brought back (co-op bot runs)
	Sim.player_downed.connect(func(i, _p): coop_log["downs"] += 1; coop_log["events"].append("down%d@%d" % [i, roundi(Sim.run_time())]))
	Sim.player_revived.connect(func(i, _p): coop_log["revives"] += 1; coop_log["events"].append("up%d@%d" % [i, roundi(Sim.run_time())]))
	Sim.set_physics_process(false)
	var wall := Time.get_ticks_msec()
	var shot_done := false
	var crowd := {}   # BOTCROWD: per run minute [samples, sum of enemies within 3 u, within 6 u, sum nearest distance] around wizard 0
	var fps_done := false
	var fps_line := ""
	var next_log := 60.0
	var milestones := {}   # pacing probes: first time each wizard could fuse / had everything maxed (BOTPACE line)
	Sim.spell_fused.connect(func(pid: int, _at: Vector2, _rid: String, _parents: PackedStringArray) -> void:   # a chest fuses on the spot: "available" and "taken" are one tick
		var m: Dictionary = milestones.get(pid, {})
		if not m.has("fusion"):
			m["fusion"] = Sim.run_time()
		milestones[pid] = m)
	while Sim.run_state == Sim.RunState.RUNNING and Sim.run_time() < _bot_until * 60.0:
		for _k in per_frame:
			bot.resolve_pauses()
			if not extra_bots.is_empty():
				_bot_revive_walk(bot)
			bot.step()
			for xb in extra_bots:
				_bot_revive_walk(xb)
				xb.step()
			Sim._physics_process(Sim.tick_dt)
			if Sim.tick % 30 == 0:
				_bot_milestones(milestones)
				_bot_crowd_sample(crowd)
			if Sim.run_state != Sim.RunState.RUNNING or Sim.run_time() >= _bot_until * 60.0:
				break
			if _bot_fps_at >= 0.0 and not fps_done and Sim.run_time() >= _bot_fps_at:
				break
			if _bot_shot_at >= 0.0 and not shot_done and Sim.run_time() >= _bot_shot_at:
				break
		var t := Sim.run_time()
		if t >= next_log:
			next_log += 60.0
			var pl0: PlayerState = Sim.players[0]
			var ready_altars := 0
			for ai in Sim.altars.count:
				if Sim.altars.state[ai] == AltarManager.State.READY:
					ready_altars += 1
			print("BOTLOG t=%d level=%d alive=%d hp=%.0f/%.0f kills=%d gold=%d spells=%d altars_ready=%d summons=%d goal=%s obj=%d/%d/%d dps=%.0f adapt=%.2f" % [t, Sim.progress.level,
				Sim.enemies.count, pl0.hp, pl0.max_hp, Sim.enemies.kills, Sim.gold, pl0.spells.size(), ready_altars, Sim.altars.total_summons, bot._goal_kind if bot._goal != Vector2.INF else "-",
				Sim.objectives.state, Sim.objectives.started_count, Sim.objectives.won_count, Sim.waves.team_dps, Sim.waves.crowd_adapt])
		if _bot_shot_at >= 0.0 and not shot_done and t >= _bot_shot_at:
			shot_done = true
			bot.resolve_pauses()
			await get_tree().process_frame
			await _save(_bot_shot)
		if _bot_fps_at >= 0.0 and not fps_done and t >= _bot_fps_at:
			fps_done = true
			fps_line = await _bot_fps_window(bot, 8.0)
			per_frame = _bot_speed if _bot_speed > 0 else 8
		await get_tree().process_frame
	var pl: PlayerState = Sim.players[0]
	var sm := Sim.run_summary()
	var won: bool = Sim.run_state == Sim.RunState.VICTORY
	var boss_killed: bool = bool(sm.get("boss_killed", false))
	var tdie: float = sm["time"] if sm["time"] > 0.0 else Sim.run_time()
	var by: Dictionary = sm["damage_by_spell"]
	var total := 1.0
	for k in by:
		if not NON_SPELL_DAMAGE.has(k):
			total += by[k]
	var shares: Array = []
	var keys := by.keys().filter(func(k): return not NON_SPELL_DAMAGE.has(k))
	keys.sort_custom(func(a, b): return by[a] > by[b])
	var top_share := 0.0
	for k in keys:
		var sh: float = by[k] / total
		if shares.size() < 6:
			shares.append("%s=%d%%" % [k, roundi(sh * 100.0)])
	if not keys.is_empty():
		top_share = by[keys[0]] / total
	var lows: Array = []
	for mi in bot.min_hp_by_minute.size():
		if bot.min_hp_by_minute[mi] < 0.4:
			lows.append("%d:%d%%" % [mi, roundi(bot.min_hp_by_minute[mi] * 100.0)])
	var boss_fight := -1.0
	if bot.boss_seen_at >= 0.0:
		boss_fight = (tdie if boss_killed else Sim.run_time()) - bot.boss_seen_at
	var killer := ""
	if int(sm["killer_type"]) >= 0:
		killer = Sim.enemies.defs[int(sm["killer_type"])].model_name()
	print("BOT players=%d seed=%d bot=%s result=%s time=%d:%02d level=%d kills=%d boss_killed=%s boss_fight_s=%.0f hp_low=%d%%@%d:%02d low_minutes=[%s] second_wind=%s killer=%s" % [
		Sim.run_players, Sim.run_seed, _bot, "WIN" if won else "DEAD", int(tdie) / 60, int(tdie) % 60, sm["level"], sm["kills"],
		"y" if boss_killed else "n", boss_fight, roundi(bot.hp_low * 100.0), int(bot.hp_low_at) / 60, int(bot.hp_low_at) % 60,
		",".join(lows), "y" if bot.second_wind_at >= 0.0 else "n", killer])
	var taken: Array = []
	for tt in pl.stats.taken_by_type:
		taken.append("%s=%d" % [Sim.enemies.defs[tt].model_name() if tt >= 0 else "env", roundi(pl.stats.taken_by_type[tt])])
	var hpm: Array = []
	for v in bot.hp_lost_by_minute:
		hpm.append(str(roundi(v)))
	print("BOTHPM seed=%d lost_by_min=%s" % [Sim.run_seed, ",".join(hpm)])
	print("BOTCHEST seed=%d summons=%d elite=%d map=%d champion=%d" % [Sim.run_seed, Sim.altars.total_summons, Sim.chests_by_source.get("elite", 0),
		Sim.chests_by_source.get("map", 0), Sim.chests_by_source.get("champion", 0)])
	print("BOTCOOP seed=%d players=%d downs=%d revives=%d lives_left=%d events=%s" % [Sim.run_seed, Sim.run_players, coop_log["downs"], coop_log["revives"], Sim.lives, ",".join(coop_log["events"])])
	print("BOTTAKEN seed=%d %s" % [Sim.run_seed, " ".join(taken)])
	print(_bot_src_line())
	for bi in Sim.enemies.boss_log.size():
		var be: Dictionary = Sim.enemies.boss_log[bi]
		var bt1: float = be["t1"] if be["t1"] >= 0.0 else Sim.enemies.clock
		print("BOTBOSS seed=%d n=%d name=%s start=%s dur=%.0f killed=%s hp=%.0f" % [Sim.run_seed, bi, String(be["name"]).replace(" ", "_"), _mmss(be["t0"]), bt1 - be["t0"], "y" if be["killed"] else "n", be["hp"]])
	print(_bot_crowd_line(crowd))
	print(_bot_elite_line())
	print("BOTMOVE seed=%d walked=%.0fm flee_share=%.0f%% walked_per_min=%.0fm hp30=%.0f%% hp60=%.0f%% hp120=%.0f%% first_hit=%.0fs first_close=%.0fs" % [Sim.run_seed, bot.distance,
		100.0 * bot.flee_ticks / maxf(bot.decide_ticks, 1), bot.distance / maxf(tdie / 60.0, 0.1),
		100.0 * bot.hp_at.get(30, 0.0), 100.0 * bot.hp_at.get(60, 0.0), 100.0 * bot.hp_at.get(120, 0.0), bot.first_hit_at, bot.first_flee_at])
	print("BOTSTUCK seed=%d stuck_s=%.1f prop_s=%.1f" % [Sim.run_seed, bot.stuck_s, bot.stuck_prop_s])
	var sk: Dictionary = pl.stats.to_dict()   # skin achievement counters (content/skin_defs.gd)
	print("BOTSKIN seed=%d wizard=%s healed=%d chain_best=%d glaive_best=%d echoes=%d max_burning=%d max_chilled=%d quickstep_t=%d fire_pick_t=%d min_hp=%.2f boss_hits=%d" % [
		Sim.run_seed, pl.wizard_id, roundi(sk.get("healed", 0.0)), int(sk.get("chain_best", 0)), int(sk.get("glaive_best", 0)), int(sk.get("echoes", 0)),
		int(sk.get("max_burning", 0)), int(sk.get("max_chilled", 0)), roundi(sk.get("quickstep_t", 0.0)), roundi(sk.get("fire_pick_t", -1.0)),
		sk.get("min_hp_frac", 1.0), int(sk.get("boss_hits", 0))])
	print(_bot_pace_line(milestones))
	print("BOTBUILD seed=%d %s gold_left=%d chests_bought=%d objectives=%d" % [Sim.run_seed, bot.build_text(pl), Sim.gold,
		Sim.chests.opened_count, Sim.objectives.won_count])
	print("BOTDMG seed=%d top_share=%.0f%% total=%.0f shares: %s wall_s=%.0f" % [Sim.run_seed, top_share * 100.0, total,
		" ".join(shares), (Time.get_ticks_msec() - wall) / 1000.0])
	if fps_line != "":
		print(fps_line)
	get_tree().quit()

## BOTSRC (difficulty pass): damage the whole team took, melee (a body touching a wizard) against ranged / hazard, in total and by run phase.
func _bot_src_line() -> String:
	var m := 0.0
	var r := 0.0
	var by_min: Dictionary = {}
	for id in Sim.players:
		var st: PlayerStats = Sim.players[id].stats
		m += st.taken_melee
		r += st.taken_ranged
		for k in st.taken_split:
			var e: Array = by_min.get(k, [0.0, 0.0])
			e[0] += st.taken_split[k][0]
			e[1] += st.taken_split[k][1]
			by_min[k] = e
	var parts: Array = []
	var phase_sum := {"early": [0.0, 0.0], "mid": [0.0, 0.0], "late": [0.0, 0.0]}
	for k in by_min:
		var ph := "early" if k < 5 else ("mid" if k < 12 else "late")
		phase_sum[ph][0] += by_min[k][0]
		phase_sum[ph][1] += by_min[k][1]
	for ph in phase_sum:
		var a: Array = phase_sum[ph]
		parts.append("%s=%d/%d" % [ph, roundi(a[0]), roundi(a[1])])
	return "BOTSRC seed=%d players=%d melee=%d ranged=%d melee_share=%.0f%% by_phase(melee/ranged): %s" % [Sim.run_seed, Sim.run_players, roundi(m), roundi(r), 100.0 * m / maxf(m + r, 1.0), " ".join(parts)]

## BOTELITE (difficulty pass): how long elites and champions lasted, first hit to death.
func _bot_elite_line() -> String:
	var el: Array = []
	var ch: Array = []
	for e in Sim.enemies.elite_log:
		(ch if e["champion"] else el).append(e["ttk"])
	el.sort()
	ch.sort()
	return "BOTELITE seed=%d elites=%d elite_ttk_median=%.1f elite_ttks=%s champions=%d champion_ttk_median=%.1f champion_ttks=%s" % [Sim.run_seed, el.size(), el[el.size() / 2] if not el.is_empty() else -1.0,
		",".join(el.map(func(x): return str(roundi(x)))), ch.size(), ch[ch.size() / 2] if not ch.is_empty() else -1.0, ",".join(ch.map(func(x): return str(roundi(x))))]

func _bot_crowd_sample(crowd: Dictionary) -> void:
	var pl: PlayerState = Sim.players.get(0)
	if pl == null or not pl.alive:
		return
	var em := Sim.enemies
	var n3 := 0
	var n6 := 0
	var nearest := 99.0
	for j in em.count:
		if em.hp[j] <= 0.0 or em.state[j] == EnemyManager.ST_SWARM:
			continue
		var d := pl.pos.distance_to(em.pos[j])
		nearest = minf(nearest, d)
		if d < 6.0:
			n6 += 1
			if d < 3.0:
				n3 += 1
	var k := int(Sim.run_time() / 60.0)
	var e: Array = crowd.get(k, [0, 0, 0, 0.0])
	e[0] += 1
	e[1] += n3
	e[2] += n6
	e[3] += nearest
	crowd[k] = e

func _bot_crowd_line(crowd: Dictionary) -> String:
	var parts: Array = []
	for k in crowd.size():
		if crowd.has(k):
			var e: Array = crowd[k]
			parts.append("%d:%.1f/%.1f/%.1f" % [k, e[1] / float(e[0]), e[2] / float(e[0]), e[3] / float(e[0])])
	return "BOTCROWD seed=%d by_min(within3/within6/nearest): %s" % [Sim.run_seed, " ".join(parts)]

## Pacing probes (2026-12-18 progression pass): per wizard the first run time at which a fusion was available, every held spell was at its
## maximum with the spell slots full, every tome slot was full of maxed tomes, and both at once. Called twice a sim second.
func _bot_milestones(ms: Dictionary) -> void:
	var t := Sim.run_time()
	for id in Sim.players:
		var pl: PlayerState = Sim.players[id]
		var m: Dictionary = ms.get(id, {})
		if not m.has("fusion") and not Sim.fusion_options(pl).is_empty():
			m["fusion"] = t
		var spells_ok: bool = pl.spells.size() >= Sim.PROGRESSION.spell_slots
		var at_max := 0
		for sp in pl.spells:
			if sp.level < sp.def.max_level:
				spells_ok = false
			else:
				at_max += 1
		if at_max >= 2 and not m.has("two"):   # recipe-independent stand-in for "a fusion pair is ready"
			m["two"] = t
		if spells_ok and not m.has("spells"):
			m["spells"] = t
		var tomes: Array = pl.tome_ids()
		var tomes_ok: bool = tomes.size() >= Sim.PROGRESSION.tome_slots
		for tid in tomes:
			if pl.stat_levels[tid] < Sim.stat_def(tid).max_level:
				tomes_ok = false
		if tomes_ok and not m.has("tomes"):
			m["tomes"] = t
		if spells_ok and tomes_ok and not m.has("all"):
			m["all"] = t
		ms[id] = m

static func _mmss(t: float) -> String:
	return "-" if t < 0.0 else "%d:%02d" % [int(t) / 60, int(t) % 60]

func _bot_pace_line(ms: Dictionary) -> String:
	var first := -1.0
	var two := -1.0
	var parts: Array = []
	for id in ms:
		var m: Dictionary = ms[id]
		var tw: float = m.get("two", -1.0)
		if tw >= 0.0 and (two < 0.0 or tw < two):
			two = tw
		var f: float = m.get("fusion", -1.0)
		if f >= 0.0 and (first < 0.0 or f < first):
			first = f
		parts.append("p%d=%s" % [id, _mmss(f)])
	var p0: Dictionary = ms.get(0, {})
	return "BOTPACE seed=%d players=%d first_fusion_s=%d first fusion available at %s per_player=[%s] all_spells_maxed=%s all_tomes_maxed=%s all_slots_maxed=%s two_spells_maxed=%s level_end=%d" % [
		Sim.run_seed, Sim.run_players, int(first), _mmss(first), ",".join(parts), _mmss(p0.get("spells", -1.0)), _mmss(p0.get("tomes", -1.0)),
		_mmss(p0.get("all", -1.0)), _mmss(two), Sim.progress.level]

## Real-time window for the FPS check: the engine runs the sim one tick per physics step again, the bot keeps playing.
func _bot_fps_window(bot: AutoBot, secs: float) -> String:
	Sim.set_physics_process(true)
	var vp: RID = get_viewport().get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(vp, true)
	var times: Array = []
	var gpu := 0.0
	var sim_us := 0
	var t0 := Time.get_ticks_usec()
	var last := t0
	var alive_sum := 0
	var frames := 0
	while (Time.get_ticks_usec() - t0) < secs * 1.0e6 and Sim.run_state == Sim.RunState.RUNNING:
		bot.resolve_pauses()
		bot.step()
		await get_tree().process_frame
		var now := Time.get_ticks_usec()
		times.append((now - last) / 1000.0)
		last = now
		gpu += RenderingServer.viewport_get_measured_render_time_gpu(vp)
		sim_us += Sim.tick_usec
		alive_sum += Sim.enemies.count
		frames += 1
	Sim.set_physics_process(false)
	times.sort()
	var tot := 0.0
	for x in times:
		tot += x
	return "BOTFPS t=%.0f frames=%d avg_fps=%.1f worst_frame_ms=%.1f p99_ms=%.1f avg_gpu_ms=%.2f avg_sim_ms=%.2f avg_alive=%d" % [
		Sim.run_time(), frames, frames * 1000.0 / maxf(tot, 1.0), times[times.size() - 1], times[int(times.size() * 0.99)],
		gpu / maxf(frames, 1), sim_us / 1000.0 / maxf(frames, 1), alive_sum / maxf(frames, 1)]


# ------------------------------------------------------------------ co-op (M2) dev hooks

var _netbot: AutoBot
var _pick_delay := 0.0
var _net_tome1 := ""
var _nt_blinks := 0
var _nt_drop_ids := {}       # player ids whose run-start sky-drop (player_drop event) this peer saw
var _nt_rev_peak := 0.0      # highest revive_progress (0..1) this peer saw on any downed wizard
var _nt_slams := 0           # landing slams seen (the drop's landing, and a revive's)
var _nt_emotes := 0          # player_emote events seen (every wizard sends one at 20 s of a --net-test run)
var _nt_emote_sent := false
var _head_since := {}            # sid -> msec first seen (pick delay)
var _follow := false
var _down_at := -1.0
var _down_slot := 1
var _endless_at := -1.0          # --endless-at=S (host): at S sim seconds the final boss "falls" and the prompt opens; 3 s later the host keeps going
var _net_test := 0.0
var _netshots := ""
var _coopshots := ""     # --coopshots=<dir>:<spec,...>  both peers save <role>_<spec>.png; spec rN = N real s after the arena loaded, sN = N sim s
var _coopshot_specs: Array = []
var _coopshot_t0 := 0
var _lootshot := ""      # --lootshot=<dir> (two rendered instances: the shared chest reel, one shot per peer)
var _shots_done := {}
var _shot_busy := false
var _nt := {"picks": 0, "downed": 0, "revived": 0, "enemy_checks": 0, "enemy_bad": 0, "max_diff": 0, "client_hp_seen": 0}
var _nt_next_check := 0
var _net_fx := false     # --net-fx: the host stages a centipede, a broodmother, the goblin and a gold rush; both sides count what they see
var _nev := {}

func _nev_chest(pid: int, items: Array, src: String) -> void:
	if pid == Sim.local_player_id:
		_nev["chest_%s" % src] = _nev.get("chest_%s" % src, 0) + 1
		_nev["chest_items_%s" % src] = items.size()
		if src == "rerollchest" and Net.is_client():   # 2026-12-18: the client manages its own reel over the wire, before the netbot answers
			_nev["rr_open_items"] = items.size()
			_nev["rr_gold0"] = Sim.gold
			Sim.chest_reroll(pid, 0)   # ... and the discard follows once the reroll came back (one head update carries one change)

## A chest item was rerolled / discarded (host: by anyone, client: from the head the host sent back).
func _nev_chest_changed(pid: int, items: Array, index: int, action: String) -> void:
	var who := "client" if Net.is_client() else "host"
	if Net.is_client() and pid != Sim.local_player_id:
		return
	_nev["rr_%s_%s_%d" % [who, action, index]] = _nev.get("rr_%s_%s_%d" % [who, action, index], 0) + 1
	_nev["rr_%s_items" % who] = items.size()
	if who == "client" and action == "reroll" and not _nev.has("rr_discard_sent"):
		_nev["rr_discard_sent"] = 1
		Sim.chest_discard(pid, 1)
	if who == "client" and _nev.get("rr_client_reroll_0", 0) >= 1 and _nev.get("rr_client_discard_1", 0) >= 1:
		_nev["rr_done"] = 1

func _nev_pick(pid: int, kind: String, _cards: Array) -> void:
	if pid == Sim.local_player_id:
		_nev["pick_%s" % kind] = _nev.get("pick_%s" % kind, 0) + 1

func _net_setup() -> void:
	var god := false
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--pick-delay="):
			_pick_delay = float(a.substr(13))
		elif a == "--follow":
			_follow = true
		elif a.begins_with("--down-at="):
			var parts := a.substr(10).split(":")
			_down_at = float(parts[0])
			if parts.size() > 1:
				_down_slot = int(parts[1])
		elif a.begins_with("--endless-at="):
			_endless_at = float(a.substr(13))
		elif a == "--netgod":
			god = true
		elif a.begins_with("--net-tome1="):   # host: give slot 1 this tome (id:level) once it joins (co-op ability smoke)
			_net_tome1 = a.substr(12)
		elif a.begins_with("--stress="):
			_stress = int(a.substr(9))
		elif a.begins_with("--net-test="):
			_net_test = float(a.substr(11))
		elif a == "--net-fx":
			_net_fx = true
			Sim.map_event_started.connect(func(k, _p, _d): _nev["started_%d" % k] = _nev.get("started_%d" % k, 0) + 1)
			Sim.map_event_ended.connect(func(k, _p, o): _nev["ended_%d_%d" % [k, o]] = _nev.get("ended_%d_%d" % [k, o], 0) + 1)
			Sim.enemy_burst.connect(func(_p, k, _s): _nev["burst_%d" % k] = _nev.get("burst_%d" % k, 0) + 1)
			# shared loot (2026-12-18): what reaches THIS peer's own wizard
			Sim.chest_opened.connect(_nev_chest)
			Sim.chest_changed.connect(_nev_chest_changed)
			Sim.pick_offered.connect(_nev_pick)
		elif a.begins_with("--netshots="):
			_netshots = a.substr(11)
		elif a.begins_with("--lootshot="):
			_lootshot = a.substr(11)
		elif a.begins_with("--coopshots="):
			var cs := a.substr(12).rsplit(":", true, 1)
			_coopshots = cs[0]
			_coopshot_specs = Array(cs[1].split(",")) if cs.size() > 1 else []
			_coopshot_t0 = Time.get_ticks_msec()
	if Net.netbot:
		_netbot = AutoBot.new(true, Net.run_seed + Net.my_slot * 101)
		_netbot.player_id = Net.my_slot
		_netbot.own_clock = true
		if _arena.input_node:
			_arena.input_node.set_physics_process(false)
	Sim.player_downed.connect(_nt_downed)
	Sim.player_revived.connect(_nt_revived)
	Sim.player_blink.connect(func(_i, _f, _t): _nt_blinks += 1)
	Sim.player_emote.connect(func(_i, _e): _nt_emotes += 1)
	Sim.player_drop.connect(func(i, _p, d):
		if d < 60.0:
			_nt_drop_ids[i] = true
		var ef: int = Net.client_node.last_event_frame if Net.client_node else (Net.host_node.frame if Net.host_node else -1)
		print("NETDROP %s id=%d delay=%.2f sim_tick=%d event_frame=%d enemies=%d msec=%d" % ["host" if Net.is_host() else "client", i, d, Sim.tick, ef, Sim.enemies.count, Time.get_ticks_msec()]))
	Sim.landing_slam.connect(func(_p, _r): _nt_slams += 1)
	if Net.is_host():
		if god:
			for id in Sim.players:
				Sim.players[id].invulnerable = true
		if _stress > 0:
			_hud.set_dev_visible(true)
			Sim.waves.enabled = false
			for id in Sim.players:
				Sim.players[id].invulnerable = true
			Sim.waves.spawn_burst(_stress, Sim.map.def.spawn, 5.0, 28.0)
			Sim.ticked.connect(_top_up_stress)
		Sim.ticked.connect(_net_host_tick)

func _nt_downed(id: int, _p: Vector2) -> void:
	_nt["downed"] += 1
	print("NETTEST downed player %d" % id)

func _nt_revived(id: int, _p: Vector2) -> void:
	_nt["revived"] += 1
	print("NETTEST revived player %d" % id)

## Host: the forced down (--down-at).
func _net_host_tick() -> void:
	if _endless_at >= 0.0 and Sim.run_time() >= _endless_at:   # (net test of the victory prompt + endless flags over the wire)
		_endless_at = -1.0
		Sim.endless_policy = "ask"
		Sim.dev_force_victory_prompt()
		get_tree().create_timer(3.0).timeout.connect(func(): Sim.choose_endless(true))   # the host answers (the sim is frozen: no more ticks)
	if _down_at >= 0.0 and Sim.run_time() >= _down_at:
		_down_at = -1.0
		var pl: PlayerState = Sim.players.get(_down_slot)
		if pl and pl.alive and Sim.players.size() > 1:
			pl.second_wind_left = 0
			Sim._go_down(pl)

func _physics_process(_delta: float) -> void:
	if not (Net.is_active() and Net.in_run):
		return
	if Sim.victory_wait:
		_nt["vwait"] = _nt.get("vwait", 0) + 1
	if _netbot:
		_net_bot_step()
	if _net_tome1 != "" and Net.is_host() and Sim.players.has(1):
		var tp := _net_tome1.split(":")
		_net_tome1 = ""
		Sim.dev_give_tome(Sim.players[1], tp[0], int(tp[1]) if tp.size() > 1 else 1)
	if _net_test > 0.0 or _netshots != "" or _lootshot != "" or _coopshots != "":
		_net_checks()

func _net_bot_step() -> void:
	var me: PlayerState = Sim.players.get(Net.my_slot)
	if me == null:
		return
	if _net_test > 0.0 and not _nt_emote_sent and Sim.run_time() > 20.0:   # emote sync check (tools/net_test.sh)
		_nt_emote_sent = true
		Sim.send_emote(Net.my_slot, 3)
	# answer our own pick (after --pick-delay)
	var h := Sim.head_for(Net.my_slot)
	if not h.is_empty() and h.get("source", "") == "rerollchest" and _net_fx and not _nev.has("rr_done") and Sim.run_time() < 120.0:
		h = {}   # the reroll / discard staging is still on its way over the wire: do not close the chest under it
	if not h.is_empty():
		var sid: int = h.get("sid", 0)
		if not _head_since.has(sid):
			_head_since[sid] = Time.get_ticks_msec()
		if Time.get_ticks_msec() - _head_since[sid] >= _pick_delay * 1000.0:
			if _netbot.resolve_own():
				_nt["picks"] += 1
				print("NETTEST pick answered by player %d (%s)" % [Net.my_slot, "chest" if h.has("chest") else h.get("pick", "levelup")])
	if Sim.paused_for_levelup or Sim.run_state != Sim.RunState.RUNNING:
		return
	# walk to a downed teammate, or (--follow) stay near the host's wizard
	_netbot.override_dir = AutoBot.revive_dir(Net.my_slot)
	if me.alive and _netbot.override_dir == Vector2.INF:
		if _follow and Net.my_slot != 0:
			var lead: PlayerState = Sim.players.get(0)
			if lead and lead.alive:
				var d := lead.pos.distance_to(me.pos)
				if d > 4.5:
					_netbot.override_dir = (lead.pos - me.pos).normalized()
				elif d < 2.5:   # both bots wander the same way from the same spawn: keep them apart
					var away := me.pos - lead.pos
					_netbot.override_dir = (away if away.length() > 0.01 else Vector2.RIGHT).normalized().rotated(0.6)
	_netbot.step()

## --net-test / --netshots bookkeeping, once per physics frame.
func _net_checks() -> void:
	var t := Sim.run_time()
	if Net.is_client() and Net.client_node and Time.get_ticks_msec() >= _nt_next_check and t > 3.0:
		_nt_next_check = Time.get_ticks_msec() + 1000
		var nc: NetClient = Net.client_node
		var host_n: int = nc.last_snapshot.get("en", {}).get("n", 0)
		var diff := absi(Sim.enemies.count - host_n)
		_nt["enemy_checks"] += 1
		_nt["max_diff"] = maxi(_nt["max_diff"], diff)
		if diff > maxi(10, int(host_n * 0.15)):
			_nt["enemy_bad"] += 1
	for pid in Sim.players:
		_nt_rev_peak = maxf(_nt_rev_peak, Sim.players[pid].revive_progress)
	if _net_fx:
		_net_fx_step(t)
	if _netshots != "" and Net.is_client() and not _shot_busy:
		_net_shots(t)
	if _lootshot != "":
		_loot_shots(t)
	if _coopshots != "":
		_coop_shots(t)
	if _net_test > 0.0 and (t >= _net_test or Sim.run_state != Sim.RunState.RUNNING):
		_net_test = 0.0
		_net_finish()

func _net_shots(t: float) -> void:
	var me: PlayerState = Sim.players.get(Net.my_slot)
	if me == null:
		return
	if not _shots_done.has("view") and t > 22.0 and Sim.enemies.count >= 8 and not Sim.paused_for_levelup \
			and Sim._pending.is_empty() and Sim.progress.xp < Sim.progress.xp_to_next * 0.8:
		var near := false
		for id in Sim.players:
			if id != Net.my_slot and Sim.players[id].alive and Sim.players[id].pos.distance_to(me.pos) < 9.0:
				near = true
		if near:
			_take_net_shot("view", "net_client_view.png", 0.2)
	if not _shots_done.has("wait") and Sim.paused_for_levelup and Sim.head_for(Net.my_slot).is_empty() \
			and not Net.pick_status.is_empty():
		_take_net_shot("wait", "net_levelup_waiting.png", 0.8)
	if not _shots_done.has("down"):
		for id in Sim.players:
			if Sim.players[id].downed and Sim.players[id].revive_progress > 0.3:
				_take_net_shot("down", "net_downed.png", 0.1)
				break

## --coopshots=<dir>:<spec,...> (both peers): one screenshot per spec, <role>_<spec>.png. rN = N real seconds after the arena
## loaded (the run-start drop), sN = N seconds of run clock.
func _coop_shots(t: float) -> void:
	if _shot_busy or _coopshot_specs.is_empty():
		return
	var spec: String = _coopshot_specs[0]
	var v := float(spec.substr(1))
	var real := float(Time.get_ticks_msec() - _coopshot_t0) / 1000.0
	if (spec.begins_with("r") and real >= v) or (spec.begins_with("s") and t >= v):
		_coopshot_specs.pop_front()
		_shot_busy = true
		await _save(_coopshots.path_join("%s_%s.png" % ["host" if Net.is_host() else "client", spec]))
		_shot_busy = false

## --lootshot: the host opens one chest; every peer's own reel is captured while it spins and again on the result view.
func _loot_shots(t: float) -> void:
	if Net.is_host() and t > 3.0 and not _shots_done.has("loot_open"):
		_shots_done["loot_open"] = true
		Sim.open_chest(0, "elite", 3)
	var who := "host" if Net.is_host() else "client"
	if _shot_busy or Sim.current_chest(Net.my_slot).is_empty():
		return
	if not _shots_done.has("loot_spin"):
		_shots_done["loot_spin"] = true
		_shot_busy = true
		await get_tree().create_timer(1.7).timeout
		await _save(_lootshot.path_join("coop_loot_%s_spin.png" % who))
		_shot_busy = false
	elif not _shots_done.has("loot_result"):
		_shots_done["loot_result"] = true
		_shot_busy = true
		await get_tree().create_timer(3.6).timeout
		await _save(_lootshot.path_join("coop_loot_%s_result.png" % who))
		_shot_busy = false

func _take_net_shot(key: String, file: String, delay: float) -> void:
	_shots_done[key] = true
	_shot_busy = true
	await get_tree().create_timer(delay).timeout
	await _save(_netshots.path_join(file))
	_shot_busy = false

## --net-fx (tools/net_test.sh): the host stages the 2026-12-18 enemies and events; every side counts what reached it
## (segments of the longest centipede seen, goblin seen, brood stages seen, events and bursts received).
func _net_fx_step(t: float) -> void:
	var em := Sim.enemies
	var segs := 0
	for i in em.count:
		var b: int = em.defs[em.type[i]].behavior
		if b == EnemyDef.Behavior.CENTIPEDE:
			segs += 1   # (a client has no Chain objects: count the segment enemies it was sent)
		elif b == EnemyDef.Behavior.GOBLIN:
			_nev["goblin_seen"] = 1
		elif em.defs[em.type[i]].display_name == "Brood Mite":
			_nev["mite_seen"] = 1
	_nev["seg_max"] = maxi(_nev.get("seg_max", 0), segs)
	_nev["gold_peak"] = maxi(_nev.get("gold_peak", 0), Sim.gold)
	var bi := em.boss_info   # the boss fight as this peer sees it (tools/net_fx_test.sh)
	if not bi.is_empty():
		_nev["boss_seen"] = 1
		_nev["boss_phase_max"] = maxi(_nev.get("boss_phase_max", 0), int(bi.get("phase", 0)))
		_nev["boss_phases"] = int(bi.get("phases", 0))
		_nev["boss_frac_min_pct"] = mini(_nev.get("boss_frac_min_pct", 100), roundi(float(bi.get("frac", 1.0)) * 100.0))
		if bi.get("shield", false):
			_nev["boss_shield_seen"] = 1
		_nev["boss_enemies_max"] = maxi(_nev.get("boss_enemies_max", 0), em.count)
		_nev["boss_bodies"] = maxi(_nev.get("boss_bodies", 0), (func() -> int:
			var n := 0
			for j in em.count:
				if em.elite[j] == 2:
					n += 1
			return n).call())
	if t > 26.0 and not _nev.has("props_logged"):   # both peers count the solid props they collide with (the same list: the managers' state is in every snapshot)
		_nev["props_logged"] = 1
		_nev["props_n"] = Sim.map.prop_count()
	var mine: PlayerState = Sim.players.get(Net.my_slot)
	if mine != null and Net.my_slot == 1 and mine.max_hp > 0.0:
		var frac := mine.hp / mine.max_hp
		if frac <= 0.25:
			_nev["hp_low_seen"] = 1
		elif _nev.has("hp_low_seen") and frac >= 0.45:
			_nev["hp_healed_seen"] = 1
	if not Net.is_host() or Sim.run_state != Sim.RunState.RUNNING:
		return
	var me: PlayerState = Sim.players.get(0)
	if me == null:
		return
	if t > 4.0 and not _nev.has("staged"):
		_nev["staged"] = 1
		em.spawn(_type_by_name("centipede_head"), me.pos + Vector2(0, -9), 0, 1.0)
		em.spawn(_type_by_name("broodmother"), me.pos + Vector2(6, -5), 0, 1.0)
	if t > 10.0 and not _nev.has("split"):
		_nev["split"] = 1
		for i in em.count:
			if em.defs[em.type[i]].display_name == "Broodmother":
				em.damage_enemy(i, 99999.0, 0, "bolt")
	if t > 12.0 and not _nev.has("goblin"):
		_nev["goblin"] = 1
		Sim.map_events.force(MapEventManager.Kind.TREASURE_GOBLIN)
	if t > 52.0 and not _nev.has("rush"):
		_nev["rush"] = 1
		Sim.map_events.force(MapEventManager.Kind.GOLD_RUSH)
	# the boss fight (difficulty pass): a boss with four short phases; the host spends a phase at a time, the client must see the phase
	# number, the shield between phases, the bar passing every gate and the add waves
	if t > 56.0 and not _nev.has("boss"):
		_nev["boss"] = 1
		em.boss_plan = {"phase_secs": 10.0, "min_secs": 2.0, "prior_dps": 600.0, "extra": 1.0, "floor_mult": 1.0}
		em.spawn(_type_by_name("brute_king"), me.pos + Vector2(0, -12), 2, 1.0)
	for k in 3:
		if t > 64.0 + 8.0 * k and not _nev.has("boss_p%d" % k):
			_nev["boss_p%d" % k] = 1
			var bj := em.boss_index()
			if bj >= 0:
				em.hp[bj] = 0.0   # this phase's hit points are spent: hold, then the transition beat and the add wave
	_net_loot_step(t, me)

## Host side of the shared-loot staging (tools/net_fx_test.sh): a chest and a blessing triggered by the host's wizard, then by the
## client's, a big coin pile and a heart taken by the host's wizard while the client is hurt. Each peer's counters are in _nev.
func _net_loot_step(t: float, me: PlayerState) -> void:
	var other: PlayerState = Sim.players.get(1)
	if other == null:
		return
	if t > 16.0 and not _nev.has("l_chest0"):
		_nev["l_chest0"] = 1
		Sim.open_chest(0, "hostchest", 3)
	if t > 22.0 and not _nev.has("l_chest1"):
		_nev["l_chest1"] = 1
		Sim.open_chest(1, "clientchest", 3)
	if t > 25.0 and not _nev.has("l_reroll"):   # the client rerolls item 0 and discards item 1 of its own 3-item chest (net_fx_test.sh)
		_nev["l_reroll"] = 1
		_nev["rr_gold_host0"] = Sim.gold
		_nev["rr_props_host"] = Sim.map.prop_count()
		Sim.open_chest(1, "rerollchest", 3)
	if t > 27.0 and _nev.has("l_reroll") and not _nev.has("rr_gold_logged") and _nev.has("rr_host_discard_1"):
		_nev["rr_gold_logged"] = 1
		_nev["rr_gold_gain"] = Sim.gold - int(_nev.get("rr_gold_host0", 0))
	if t > 28.0 and not _nev.has("l_shrine0"):
		_nev["l_shrine0"] = 1
		Sim._on_shrine_charged(0, 0)
	if t > 34.0 and not _nev.has("l_shrine1"):
		_nev["l_shrine1"] = 1
		Sim._on_shrine_charged(0, 1)
	if t > 40.0 and not _nev.has("l_gold"):
		_nev["l_gold"] = 1
		Sim.pickups.spawn(me.pos, 777, Sim.rng_loot, PickupManager.KIND_GOLD)
	if t > 44.0 and not _nev.has("l_hurt"):
		_nev["l_hurt"] = 1
		other.hp = other.max_hp * 0.2
	if t > 46.0 and not _nev.has("l_heart"):
		_nev["l_heart"] = 1
		Sim.pickups.spawn(me.pos, 0, Sim.rng_loot, PickupManager.KIND_FOOD)

func _net_finish() -> void:
	if _net_fx:
		print("NETEVENTS %s %s" % ["host" if Net.is_host() else "client", JSON.stringify(_nev)])
	var line := "NETTEST %s slot=%d t=%.0f players=%d enemies=%d picks=%d downed=%d revived=%d" % [
		"host" if Net.is_host() else "client", Net.my_slot, Sim.run_time(), Sim.players.size(), Sim.enemies.count,
		_nt.picks, _nt.downed, _nt.revived]
	line += " blinks=%d emotes=%d drops=%d slams=%d rev_peak=%.2f" % [_nt_blinks, _nt_emotes, _nt_drop_ids.size(), _nt_slams, _nt_rev_peak]
	line += " vwait=%d endless=%d boss_won=%d" % [_nt.get("vwait", 0), 1 if Sim.endless else 0, 1 if Sim.boss_won else 0]
	var skin_ids: Array = []
	for pid in Sim.players:
		skin_ids.append("%d:%s" % [pid, Sim.players[pid].skin_id])
	print("NETTEST wizards %s" % str(Sim.players.keys().map(func(k): return Sim.players[k].wizard_id)))
	print("NETTEST skins %s %s" % ["host" if Net.is_host() else "client", ",".join(skin_ids)])
	var p1: PlayerState = Sim.players.get(1)   # meta upgrades of slot 1 (tools/net_test.sh gives the client --meta-loadout)
	if p1:
		line += " p1_maxhp=%d p1_armor=%d" % [roundi(p1.max_hp), roundi(p1.armor)]
	if Net.is_client() and Net.client_node:
		var nc: NetClient = Net.client_node
		line += " snaps=%d events=%d enemy_checks=%d enemy_mismatch=%d max_enemy_diff=%d corrections_smooth=%d corrections_snap=%d" % [
			nc.snaps_received, nc.events_received, _nt.enemy_checks, _nt.enemy_bad, _nt.max_diff, nc.corrections_smooth,
			nc.corrections_snap]
		var sm: Dictionary = nc.stats_model   # the stats overlay's table as the host sent it (tools/net_test.sh checks it)
		line += " stats_rx=%d stats_rows=%d stats_team=%d stats_dealt=%d" % [nc.stats_received,
			(sm.get("me", {}).get("rows", []) as Array).size(), (sm.get("team", []) as Array).size(), roundi(sm.get("me", {}).get("dealt", 0.0))]
	if Net.is_host() and Net.host_node:
		var hs: Dictionary = Net.host_node.stats
		line += " level=%d kills=%d snap_avg=%.0f wire_kbs=%.1f sim_ms=%.2f" % [Sim.progress.level, Sim.enemies.kills,
			hs.get("snap_avg", 0.0), hs.get("wire_kbs", 0.0), hs.get("sim_ms", 0.0)]
	print(line)
	await get_tree().create_timer(1.5 if Net.is_host() else 0.3).timeout
	get_tree().quit()
