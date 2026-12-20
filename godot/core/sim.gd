extends Node
## Fixed-tick simulation. Owns all game state; ticks in _physics_process.
## Rendering nodes only READ state from here. Input arrives only as InputCommands.

signal player_added(id: int)
signal ticked
## Emitted when a queued level-up becomes the active one (the sim is paused until
## it is answered). `cards` is an Array of card Dictionaries; a UI shows them and
## calls apply_card(player_id, index). levelups_cleared fires when the queue empties.
signal level_up(player_id: int, level: int, cards: Array)
signal levelups_cleared
## The pending level-up's cards were replaced (reroll or banish). The picker redraws; `level_up` is not re-emitted.
signal cards_changed(player_id: int, level: int, cards: Array)
enum RunState { RUNNING, VICTORY, DEFEAT }
signal run_ended(state: int)
signal run_restarted
## The player's landing slam fired (presentation draws the burst).
signal landing_slam(pos: Vector2, radius: float)
## A wizard starts dropping in: `delay` seconds until the landing at `pos` (the run-start drop, see DROP_*).
signal player_drop(player_id: int, pos: Vector2, delay: float)

# ---- One-frame presentation events. Plain values in sim space only, so a host can replicate them
# ---- to clients, who play the VFX locally (see scenes/vfx_director.gd). No state hides in them.
signal bolt_cast(pos: Vector2, dir: Vector2, spell_id: String, level: int)
signal projectile_hit(pos: Vector2, spell_id: String, level: int)
signal orbit_hit(pos: Vector2, spell_id: String, level: int)
signal nova_cast(pos: Vector2, radius: float, spell_id: String, level: int)
signal fireball_cast(pos: Vector2, dir: Vector2, spell_id: String, level: int)
## A fireball landed: explosion radius and how long its burning pool lasts.
signal fireball_land(pos: Vector2, radius: float, pool_time: float, spell_id: String, level: int)
## One lightning link (from the caster or the previous target to the next one).
signal chain_arc(from: Vector2, to: Vector2, spell_id: String, level: int)
signal thorn_cast(pos: Vector2, dir: Vector2, spell_id: String, level: int)
signal thorn_spike(pos: Vector2, radius: float, spell_id: String, level: int)
## Spirit beam fired (the renderer follows the live Beam objects in spells.beams).
signal beam_cast(pos: Vector2, dir: Vector2, length: float, width: float, duration: float, spell_id: String, level: int)
signal glaive_cast(pos: Vector2, dir: Vector2, spell_id: String, level: int)
signal glaive_hit(pos: Vector2, spell_id: String, level: int)
## A player's spell damaged an enemy: final damage (damage tome and crit included) and the crit flag.
## Fires for every hit, so connect cheaply (phase 3 damage numbers will throttle).
signal enemy_damaged(pos: Vector2, amount: float, crit: bool, spell_id: String, owner: int)
## An Arcane Echo repeat is about to fire at the caster.
signal echo_cast(pos: Vector2)
signal burn_spread(from: Vector2, to: Vector2)
signal enemy_died(pos: Vector2, type_id: int, is_elite: bool)
signal xp_collected(pos: Vector2, amount: int, big: bool)
## A player gained at least one level (the level-up UI signal is level_up, above).
signal player_leveled(player_id: int, pos: Vector2)
signal player_dash(player_id: int, pos: Vector2, dir: Vector2)
signal player_dash_end(player_id: int, pos: Vector2)
## Blink tome: the wizard jumped from `from` to `to` (the puffs play at both ends).
signal player_blink(player_id: int, from: Vector2, to: Vector2)
## Dodge tome: a hit was avoided entirely.
signal player_dodged(player_id: int, pos: Vector2)
signal enemy_proj_hit(pos: Vector2)
signal spell_gained(player_id: int, pos: Vector2, spell_id: String)
# ---- Loot (phase 3) and second wind (phase 7)
## A player picked up gold (`amount` is final: Curse's bonus already applied).
signal gold_collected(pos: Vector2, amount: int)
## A power pickup was taken: "food" | "magnet" | "bomb" | "freeze".
signal pickup_collected(kind: String, pos: Vector2, player_id: int)
signal bomb_blast(pos: Vector2, radius: float)
signal freeze_started(duration: float)
## A chest opened (the sim pauses like a level-up; `items` are card-style dicts and are already applied).
## `source` = "elite" | "map". The UI shows them and calls close_chest(player_id).
signal chest_opened(player_id: int, items: Array, source: String)
## An open chest's items changed: `action` "reroll" (item `index` was replaced) or "discard" (item `index` was thrown away for gold). `items` is the new list.
signal chest_changed(player_id: int, items: Array, index: int, action: String)
## A map chest was bought (the buy hold filled): position and gold paid.
signal chest_bought(pos: Vector2, cost: int)
## A player took a hit: damage, and the unit direction the blow travelled (attacker -> player; ZERO if unknown).
signal player_hurt(player_id: int, amount: float, from_dir: Vector2)
## A boss took a spell hit (for hit-stop / shake).
signal boss_hit(pos: Vector2, amount: float, crit: bool)
## A player would have died and was revived by their revive core.
signal second_wind(player_id: int, pos: Vector2)

## Two max-level spells merged into a fused spell / a max spell evolved (the flashy "FUSED!" moment).
signal spell_fused(player_id: int, pos: Vector2, result_id: String, parents: PackedStringArray)
signal spell_evolved(player_id: int, pos: Vector2, result_id: String, from_id: String)
## Effects of fused / evolved spells (strikes, zones, pops); see SpellSystem.fx_event.
signal fx_event(name: String, pos: Vector2, dir: Vector2, size: float, time: float, spell_id: String, level: int)

# ---- Enemy hazards and bosses (phase 4)
## A telegraphed hazard went off. kind: HazardManager.Kind; `style`: HazardManager.Style. A line carries its dir / length.
signal hazard_fired(kind: int, pos: Vector2, radius: float, style: int, dir: Vector2, length: float)
signal rock_spawned(pos: Vector2, radius: float)
signal rock_gone(pos: Vector2, radius: float)
## A Shielded elite's shield popped.
signal shield_popped(pos: Vector2)
## The boss entered phase 1 or 2 (0 based; 0 is the opening phase and isn't announced).
signal boss_phase(phase: int, pos: Vector2)
# ---- Interactables, team objectives and augments (phase 5)
## A charge shrine filled (the sim pauses for the buff pick) / a curse shrine was taken: `reward` is "chest" or "gold".
signal shrine_charged(index: int, pos: Vector2, player_id: int)
## Summoning altars (AltarManager): the channel finished and the warning circle appeared / the elite or champion stepped out. tier 0 elite, 1 champion.
signal altar_started(index: int, pos: Vector2, tier: int)
signal altar_summoned(index: int, pos: Vector2, tier: int)
signal curse_shrine_taken(index: int, pos: Vector2, player_id: int, reward: String)
## A team objective appeared / began / was won / was lost (ObjectiveManager.Kind, position of the clearing).
signal objective_started(kind: int, pos: Vector2)
signal objective_engaged(kind: int, pos: Vector2)
signal objective_succeeded(kind: int, pos: Vector2)
signal objective_failed(kind: int, pos: Vector2, reason: String)
signal crystal_hurt(pos: Vector2, hp_frac: float)
## A small moment of a newer objective (ObjectiveManager.beat): "seal" | "lit" | "reset" | "pickup" | "drop" | "shard" | "flash" | "deliver".
signal objective_beat(pos: Vector2, what: String, idx: int)
## A pick (shrine buff or augment) is waiting; the sim is paused until pick_card(). kind: "shrine" | "augment".
signal pick_offered(player_id: int, kind: String, cards: Array)
## A map event (MapEventManager.Kind) began / ended; outcome: MapEventManager.Outcome (done / goblin killed / goblin escaped).
signal map_event_started(kind: int, pos: Vector2, duration: float)
signal map_event_ended(kind: int, pos: Vector2, outcome: int)
## A presentation burst (EnemyManager.BURST_*): a splitter cracking apart, a centipede's last segment, a goblin portal opening.
signal enemy_burst(pos: Vector2, kind: int, size: float)
## A pick was taken (the card that was chosen).
signal pick_taken(player_id: int, kind: String, card: Dictionary)
signal augment_added(player_id: int, spell_id: String, augment_id: String)
## A Detonate augment went off on a non-projectile (projectile blasts are forwarded from ProjectileManager).
signal aug_blast(pos: Vector2, radius: float, spell_id: String)

## The final boss died: the run is won (run_ended follows at the end of the tick).
signal boss_defeated(pos: Vector2)
# ---- Co-op (M2)
## The set of pending picks changed (a player answered, or a new one was presented). Co-op UIs re-check their own head.
signal pending_changed
## A co-op player fell (no second wind left): one life was spent and a revive circle marks the spot until a teammate fills it.
signal player_downed(player_id: int, pos: Vector2)
## The team's shared co-op life pool changed (`delta` -1 a life was spent, +1 one came back, 0 = synced from the host).
signal lives_changed(lives: int, delta: int)
signal player_revived(player_id: int, pos: Vector2)
## (unused since the revive circle: nobody bleeds out any more; kept so the event table and audio hooks stay stable)
signal player_bled_out(player_id: int, pos: Vector2)
## A player left the run (disconnect after the grace period).
signal player_removed(player_id: int)
## The target time passed with the boss alive: the Gardener's Shades start hunting.
signal final_pressure_started
## The claimed-ground strike was telegraphed under a wizard who stood still (presentation only: the first-run tip listens).
signal claim_telegraph(player_id: int, pos: Vector2)
## A player sent an emote (0 thumbs up, 1 thumbs down, 2 laughing, 3 "Help!"); every peer shows it over that wizard.
## Replicated as the last entry of NetCodec.EVENTS. Presentation only (scenes/emote_layer.gd).
signal player_emote(player_id: int, emote: int)

const MAP_PATHS := {
	"park": "res://content/maps/park.tres",
	"graveyard": "res://content/maps/graveyard.tres",
	# Big maps (4x area): dev flag --map=park_big / --map=graveyard_big only, not listed in map select yet.
	"park_big": "res://content/maps/park_big.tres",
	"graveyard_big": "res://content/maps/graveyard_big.tres",
}
const DEFAULT_MAP := "park"
## Map of the NEXT start_run(). Set by the menu / lobby (or --map=ID) before starting; identical on every peer in co-op.
## start_run() does not reset it, so restart() and PLAY AGAIN keep the map.
var map_id := DEFAULT_MAP
const DEFAULT_WAVES := preload("res://content/wave_config.tres")
static var PROGRESSION: ProgressionConfig = _progression()   # (not const: the editor folds a const before the resource script is attached and reports parse errors)

## The progression config with every fusion / evolution .tres on disk added to its pools (ProgressionConfig.discover).
static func _progression() -> ProgressionConfig:
	var pc: ProgressionConfig = preload("res://content/progression_config.tres")
	pc.discover()
	return pc

var run_seed: int = 0
var tick: int = 0
var _stats_sec := 0              # run second PlayerStats' rolling-DPS rings were last advanced to
var tick_dt: float = 1.0 / 60.0
var players: Dictionary = {}   # id -> PlayerState
var rng_waves: SimRng
var rng_drops: SimRng
var rng_cards: SimRng
var rng_combat: SimRng   # crit rolls
var rng_loot: SimRng     # gold / pickup / chest rolls (own stream so loot never shifts drops or cards)
var rng_haz: SimRng      # hazard targeting (spitter scatter, meteor spots)
var rng_obj: SimRng      # shrine buff rolls, objective schedule / clearings, augment offers
var rng_events: SimRng   # map event schedule and placement (gold rush, treasure goblin)
var rng_dodge: SimRng    # Dodge tome rolls (own stream: owning the tome never shifts crits or loot)
## Dev stats: chests opened this run by source ("elite" | "map" | "champion").
var chests_by_source: Dictionary = {}
## Co-op lives: the team shares `lives` (PlayerConfig.coop_lives at the start); host-authoritative, synced in snapshots.
var lives := 9
var lives_timer := 0.0           # seconds into the current regain (runs only while lives < max)
var _defeat_pending := false     # a wizard died with no life left: the run ends for everyone
var altars: AltarManager         # summoning altars: the only source of elite fights (no automatic elites)
var shrines: ShrineManager       # charge and curse shrines standing on the map
var objectives: ObjectiveManager # team objectives on the event clearings
var map_events: MapEventManager  # short timed twists: gold rush, treasure goblin
var hazards: HazardManager
var final_pressure := false   # past the target time with the final boss alive
var gold := 0            # team gold this run: bought chests spend it (meta currency comes later)
var gold_spent_levelup := 0   # of that, spent on bought rerolls / banishes at the level-up screen (host-side counter, for balance runs)
var gold_earned := 0     # total gold picked up this run
var chests: ChestManager # gold-cost chests standing on the map
var enemies: EnemyManager
var waves: WaveDirector
## Players in the run at tick 0 (fixed for the whole run; CoopScaling reads it). A later disconnect keeps it.
var run_players := 1
var projectiles: ProjectileManager
var spells: SpellSystem
var pickups: PickupManager
var progress: Progression
var run_state: int = RunState.RUNNING
var run_result: Dictionary = {}  # set when the run ends: {time, killer_type}
var paused_for_levelup := false  # sim tick is skipped while true
## Manual pause (pause menu, main menu idle): sim tick is skipped while true. Cleared by start_run.
var paused := false
## Dev toggle (--legacy): the pre-retune pacing and wave behaviour, for before/after comparisons.
var legacy_tuning := false
var player_speed := 0.0
var dash_speed := 0.0
var enemy_projectiles: EnemyProjectileManager
var tick_usec := 0   # last tick's cost, for the debug HUD
## Collision for the current map (boundary, water, blockers). Shared and read-only.
var map: MapCollision
## Half extent of the square the spatial hash and projectile culling cover (from the map).
var arena_half := 60.0

## Join data per player id: {"wizard": WizardDef id}. This is what a client sends to the host on join and
## what the host replicates; restart() re-adds players from it.
var player_joins: Dictionary = {}

## Emotes: at most one per player per EMOTE_COOLDOWN sim seconds (the host / solo sim decides; a client forwards its
## press to the host, so the limit cannot be dodged by editing a client). player id -> first tick it may send again.
const EMOTE_COUNT := 4
const EMOTE_COOLDOWN := 1.0
var _emote_next: Dictionary = {}

var _commands: Dictionary = {} # id -> latest InputCommand
var _victory_pending := false  # the final boss died this tick: end the run when the tick finishes
var boss_name := ""            # display name of the final boss that died (meta unlock: "Brute King")
# ---- Endless mode (2026-12-18): after the final boss the run can go on until the team falls. The win is banked at the kill.
## What the final boss's death does: "end" = the run ends as a victory (tests, bots, balance runs), "ask" = the sim freezes on the
## Keep going / Finish choice (interactive play, set by main.gd), "keep" = straight into endless (dev flag --endless).
var endless_policy := "end"
var endless := false           # the run went on past the boss
var endless_from := 0.0        # run time (s) the endless part began
var endless_bosses := 0        # bosses felled in endless (the first one does not count)
var boss_won := false          # the final boss has fallen: the run counts as a win whatever happens next
var boss_won_at := 0.0         # run time (s) it fell
var victory_wait := false      # frozen on the choice; host / solo answer with choose_endless()
var _victory_delay := 0.0      # a beat of play after the boss falls before the choice appears
var _abandoned := false        # the player left a run whose win was already banked (bank_endless_win)
signal victory_choice
signal endless_started
## Run-start drop: the arena shows the opening crowd and a growing landing marker, then each wizard falls from the sky and
## slams down, killing every ordinary enemy within LANDING_RADIUS. The sim runs the enemies during the drop but not the
## run clock (`tick` stays 0 until the first landing), so the run timer starts at impact. `--no-drop` skips it.
## Movement and dodge tomes (2026-12-18). Ability tables are indexed by tome level - 1 (levels 1..5).
const DASH_COOLDOWN := [6.0, 5.5, 5.0, 4.5, 4.0]   # Dash tome: seconds between dashes
const DASH_TIME := [0.28, 0.31, 0.34, 0.37, 0.40]  # ... how long a dash lasts (at TOME_DASH_SPEED: about 3.1 to 4.4 u)
const TOME_DASH_SPEED := 11.0
const BLINK_COOLDOWN := [7.5, 7.0, 6.5, 6.0, 5.5]  # Blink tome: seconds between blinks
const BLINK_RANGE := [4.0, 4.5, 5.0, 5.5, 6.0]     # ... how far it jumps
const BLINK_MIN := 0.4          # a blink that would move less than this (walled in) does nothing and costs no cooldown
const MOMENTUM_BUILD_S := 3.0   # Pinwheel: seconds of walking to reach full momentum
const MOMENTUM_DECAY_PER_S := 3.0  # ... and how fast it drains when you stand still (gone in a third of a second)
const DROP_WAIT := 1.15        # seconds of marker + crowd before the fall starts
const DROP_FALL := 0.4         # seconds the wizard is falling (the presentation draws it; the sim only counts)
const DROP_STAGGER := 0.0      # co-op: each further wizard lands this much later (0: everyone slams down on the same tick, see docs/COOP.md "Start sync")
const LATE_PARK_S := 3600.0    # `player_drop` delay of a parked late wizard: it stays hidden (and is never drawn as a landing marker) until its own drop
const LANDING_RADIUS := 5.5    # ordinary enemies inside die; elites are hurt and thrown back, bosses only pushed
const LANDING_ELITE_FRAC := 0.3  # share of an elite's max hp the landing takes
var drop_enabled := true
## Co-op: the host holds the run-start drop (and the whole sim) until every client has loaded its arena, so nobody misses the fall.
## Set by Net._begin_run, released by NetHost (all clients ready, or after NetHost.DROP_HOLD_MAX seconds).
var drop_hold := false
var _opening_at := Vector2.INF   # co-op start sync: the opening crowd is spawned when the hold is released, not while the arena loads (see release_hold)
var _drop_lock_until := {}     # client: player id -> Time msec until which that wizard's input is locked
var _pending: Array = []       # queued level-ups, each {player_id, level, cards}
var _sid := 0                  # serial of the next pending entry (clients spot a new head by it)
var _levelup_hold := false     # a magnet's gems are still flying in: level-ups queue up unseen and open back to back when the last one lands
var _hold_t := 0.0

# ---- Co-op (M2). Solo never touches these: with one player every rule below falls back to the solo behaviour.
# Co-op lives and the revive circle (2026-12-18): see PlayerConfig.coop_* (pool, regain, circle size, revive times, drain, drop wait).
## The player this machine controls (the UI shows their picks and HUD). 0 in solo and on the host.
var local_player_id := 0
## Network client mirror: the sim never ticks; scenes/net/net_client.gd writes the host's snapshots into the managers.
var net_client := false
## Client: where InputCommands go instead of _commands (the prediction / send path). Unset = local sim.
var input_sink: Callable
## Client: pick actions (apply_card, reroll, ...) are forwarded here as (method, args) instead of running locally.
var net_forward: Callable
## Client: the end-of-run summary the host sent.
var net_summary: Dictionary = {}
## The card each player's picker highlights (player id -> index): a co-op pick timeout takes this one.
var pick_highlight: Dictionary = {}
## Players who left mid-run: id -> {"wizard", "stats"} (kept for the scoreboard).
var departed: Dictionary = {}

func _ready() -> void:
	tick_dt = 1.0 / Engine.physics_ticks_per_second
	for a in OS.get_cmdline_user_args():   # dev: --map=graveyard
		if a.begins_with("--map=") and MAP_PATHS.has(a.substr(6)):
			map_id = a.substr(6)
		elif a == "--no-drop":   # dev / tests: the old instant start (no run-start drop)
			drop_enabled = false
		elif a == "--no-solid-props":   # dev: chests, altars, shrines and objective props walk-through again (before / after bot runs)
			SolidProps.enabled = false
	start_run(randi())

func start_run(p_seed: int) -> void:
	run_seed = p_seed
	tick = 0
	_emote_next.clear()
	_stats_sec = 0
	players.clear()
	_commands.clear()
	_pending.clear()
	_levelup_hold = false
	gold_spent_levelup = 0
	pick_highlight.clear()
	departed.clear()
	net_summary = {}
	_drop_lock_until.clear()
	if not player_drop.is_connected(_on_player_drop):
		player_drop.connect(_on_player_drop)
	paused_for_levelup = false
	paused = false
	run_state = RunState.RUNNING
	run_result = {}
	rng_waves = SimRng.stream(p_seed, "waves")
	rng_drops = SimRng.stream(p_seed, "drops")
	rng_cards = SimRng.stream(p_seed, "cards")
	rng_combat = SimRng.stream(p_seed, "combat")
	rng_loot = SimRng.stream(p_seed, "loot")
	rng_haz = SimRng.stream(p_seed, "hazards")
	rng_obj = SimRng.stream(p_seed, "objectives")
	rng_events = SimRng.stream(p_seed, "events")
	rng_dodge = SimRng.stream(p_seed, "dodge")
	final_pressure = false
	_victory_pending = false
	boss_name = ""
	endless = false
	endless_from = 0.0
	endless_bosses = 0
	boss_won = false
	boss_won_at = 0.0
	victory_wait = false
	_victory_delay = 0.0
	_abandoned = false
	gold = 0
	gold_earned = 0
	chests_by_source.clear()
	chest_rerolls = 0
	chest_discards = 0
	chest_discard_gold_paid = 0
	player_speed = 7.0 if legacy_tuning else PlayerState.CONFIG.move_speed
	dash_speed = 24.0 if legacy_tuning else PlayerState.CONFIG.dash_speed
	map = MapCollision.for_def(load(MAP_PATHS.get(map_id, MAP_PATHS[DEFAULT_MAP])) as MapDef)
	arena_half = map.arena_half
	enemies = EnemyManager.new(DEFAULT_WAVES.enemy_types, arena_half, legacy_tuning)
	enemies.map = map
	enemies.rng_crit = rng_combat
	enemies.rng_dodge = rng_dodge
	enemies.player_dodged.connect(player_dodged.emit)
	enemies.damaged.connect(enemy_damaged.emit)
	enemies.player_hurt.connect(player_hurt.emit)
	enemies.boss_hit.connect(boss_hit.emit)
	enemies.on_lethal = _on_lethal
	enemies.rng_haz = rng_haz
	map.clear_dynamic()
	hazards = HazardManager.new(enemies, map)
	hazards.player_speed = player_speed
	enemies.hazards = hazards
	hazards.fired.connect(hazard_fired.emit)
	hazards.rock_spawned.connect(rock_spawned.emit)
	hazards.rock_gone.connect(rock_gone.emit)
	enemies.shield_popped.connect(shield_popped.emit)
	enemies.boss_phase.connect(boss_phase.emit)
	enemy_projectiles = EnemyProjectileManager.new(enemies, arena_half)
	enemies.projectiles = enemy_projectiles
	waves = WaveDirector.new(DEFAULT_WAVES, rng_waves, enemies, arena_half, legacy_tuning)
	waves.map = map
	waves.boss_override = map.def.boss
	enemies.ranged_mult = map.def.ranged_damage_mult
	enemies.ranged_scale = DEFAULT_WAVES.enemy_damage_scale * DEFAULT_WAVES.ranged_damage_scale
	enemies.boss_scale = DEFAULT_WAVES.boss_damage_scale
	enemies.knock_cooldown = DEFAULT_WAVES.knock_cooldown
	enemies.knock_max = DEFAULT_WAVES.knock_max
	enemies.boss_roar_s = DEFAULT_WAVES.boss_roar_s
	enemies.boss_hp_floor = DEFAULT_WAVES.boss_phase_hp_floor
	enemies.boss_hp_cap = DEFAULT_WAVES.boss_phase_hp_cap
	enemies.boss_uptime = DEFAULT_WAVES.boss_dps_uptime
	enemies.boss_phase.connect(waves.on_boss_phase)
	enemies.elite_enrage_below = DEFAULT_WAVES.elite_enrage_below
	enemies.elite_enrage_speed = DEFAULT_WAVES.elite_enrage_speed
	enemies.elite_enrage_damage = DEFAULT_WAVES.elite_enrage_damage
	enemies.elite_stomp_every = DEFAULT_WAVES.elite_stomp_every
	enemies.elite_stomp_range = DEFAULT_WAVES.elite_stomp_range
	enemies.elite_stomp_radius = DEFAULT_WAVES.elite_stomp_radius
	enemies.elite_stomp_damage = DEFAULT_WAVES.elite_stomp_damage
	run_players = 1
	waves.coop_n = 1
	drop_hold = false
	_opening_at = Vector2.INF
	lives = PlayerState.CONFIG.coop_lives
	lives_timer = 0.0
	_defeat_pending = false
	projectiles = ProjectileManager.new(enemies, arena_half)
	spells = SpellSystem.new(enemies, projectiles)
	spells.bolt_speed_mult = 20.0 / 15.0 if legacy_tuning else 1.0
	pickups = PickupManager.new(PROGRESSION.max_gems, PROGRESSION.gem_fly_speed)
	progress = Progression.new(PROGRESSION)
	enemies.enemy_died.connect(_on_enemy_died)
	pickups.collected.connect(_on_pickup_collected)
	chests = ChestManager.new(map.def.chest_spots, PROGRESSION.map_chest_cost, (map.def.chest_growth if map.def.chest_growth >= 0.0 else PROGRESSION.map_chest_growth),
		PROGRESSION.map_chest_hold, PROGRESSION.map_chest_restock_s)
	chests.bought.connect(_on_chest_bought)
	shrines = ShrineManager.new(map.def.shrine_spots, map.def.curse_spots)
	shrines.charged.connect(_on_shrine_charged)
	shrines.cursed.connect(_on_shrine_cursed)
	altars = AltarManager.new(map.def.altar_spots, map.def.champion_altar_spots)
	altars.summon_started.connect(altar_started.emit)
	altars.summoned.connect(altar_summoned.emit)
	objectives = ObjectiveManager.new(enemies, waves, map, rng_obj)
	objectives.started.connect(objective_started.emit)
	objectives.engaged.connect(objective_engaged.emit)
	objectives.succeeded.connect(_on_objective_succeeded)
	objectives.failed.connect(objective_failed.emit)
	objectives.crystal_hurt.connect(crystal_hurt.emit)
	objectives.beat.connect(objective_beat.emit)
	_sync_props()
	map_events = MapEventManager.new(rng_events, enemies, waves)
	map_events.started.connect(map_event_started.emit)
	map_events.ended.connect(map_event_ended.emit)
	enemies.burst.connect(enemy_burst.emit)
	enemies.coin_shed.connect(_on_coin_shed)
	enemies.chain_cleared.connect(_on_chain_cleared)
	projectiles.blasted.connect(aug_blast.emit)
	spells.aug_blast.connect(aug_blast.emit)
	spells.bolt_cast.connect(bolt_cast.emit)
	spells.orbit_hit.connect(orbit_hit.emit)
	spells.nova_cast.connect(nova_cast.emit)
	spells.fireball_cast.connect(fireball_cast.emit)
	spells.fireball_land.connect(fireball_land.emit)
	spells.chain_arc.connect(chain_arc.emit)
	spells.thorn_cast.connect(thorn_cast.emit)
	spells.thorn_spike.connect(thorn_spike.emit)
	spells.echo_cast.connect(echo_cast.emit)
	spells.beam_cast.connect(beam_cast.emit)
	spells.glaive_cast.connect(glaive_cast.emit)
	spells.glaive_hit.connect(glaive_hit.emit)
	spells.fx_event.connect(fx_event.emit)
	enemies.burn_spread.connect(burn_spread.emit)
	projectiles.hit.connect(projectile_hit.emit)
	enemy_projectiles.hit_player.connect(enemy_proj_hit.emit)

## Clean, frozen sim for the main menu: a fresh run with no players or enemies, not ticking.
## PLAY calls start_run, which clears the pause.
func enter_idle() -> void:
	Engine.time_scale = 1.0
	Engine.max_physics_steps_per_frame = 8
	legacy_tuning = false
	start_run(randi())
	paused = true

## Elapsed run time in seconds (paused time doesn't count: it's tick based).
func run_time() -> float:
	return tick * tick_dt

## Starts a fresh run with a new seed, keeping the same player ids.
func restart(p_seed: int = -1) -> void:
	var joins := player_joins.duplicate(true)
	start_run(randi() if p_seed < 0 else p_seed)
	for id in joins:
		add_player(id, joins[id].get("wizard", ""), Vector2.INF, joins[id].get("meta", {}), joins[id].get("skin", ""))
	run_restarted.emit()

## Dev helper: jump the run clock to `secs` and fill the arena to that time's density.
func skip_to(secs: float) -> void:
	tick = int(secs / tick_dt)
	enemies.clock = secs
	waves.skip_to(secs)
	var center := map.def.spawn
	for id in players:
		center = players[id].pos
		break
	waves.spawn_burst(DEFAULT_WAVES.target_alive(secs) - enemies.count, center, 8.0, 28.0)

func _check_run_end() -> void:
	var any_alive := false
	for id in players:
		var p: PlayerState = players[id]
		if p.alive:
			any_alive = true
		elif p.downed and p.bleed_left > 0.0:
			any_alive = true   # the revive circle is full: the wizard is already dropping back in
		elif p.stats.died_at < 0.0:
			p.stats.died_at = run_time()   # (a revived wizard clears this again; every wizard down at once ends the run)
	if _victory_pending:
		if endless_policy == "end":
			_end_run(RunState.VICTORY)
		else:
			_victory_delay -= tick_dt
			if _victory_delay <= 0.0:
				_victory_pending = false
				if endless_policy == "keep":
					_enter_endless()
				else:
					victory_wait = true
					victory_choice.emit()
	elif _defeat_pending or (not any_alive and not players.is_empty()):
		_end_run(RunState.DEFEAT)
	elif run_time() >= DEFAULT_WAVES.run_length and not endless and not boss_won:
		if not DEFAULT_WAVES.has_final_boss():
			_end_run(RunState.VICTORY)   # no boss scheduled: surviving to the target time wins
		elif not final_pressure:
			final_pressure = true
			waves.begin_final_pressure()
			final_pressure_started.emit()

const VICTORY_BEAT := 1.6   # seconds of play between the boss's death and the Keep going / Finish choice

## The host's (or the solo player's) answer to the victory prompt: true = keep going (endless), false = finish as a win.
func choose_endless(keep: bool) -> void:
	if not victory_wait or net_client:
		return
	victory_wait = false
	if keep:
		_enter_endless()
	else:
		_end_run(RunState.VICTORY)

func _enter_endless() -> void:
	endless = true
	endless_from = run_time()
	if final_pressure:   # the Shades only hunt while the King lives
		final_pressure = false
		enemies.despawn_unkillable()
	waves.begin_endless()
	objectives.endless = true
	endless_started.emit()

## Leaving to the menu while an endless run is going (or in the beat before the choice): banks the win now (the run never ends otherwise).
func bank_endless_win() -> void:
	if boss_won and run_state == RunState.RUNNING and not net_client:
		victory_wait = false
		_victory_pending = false
		_abandoned = true
		run_state = RunState.DEFEAT   # no end screen, no stinger: the menu follows at once
		run_result = {"time": run_time(), "killer_type": -1, "boss_killed": true, "boss_name": boss_name}
		if not Meta.suppressed:
			Meta.record_run(run_summary(), local_player_id, players.get(local_player_id))

## Dev (--endless=N): the boss is already dead (win banked) and `minutes` of endless have gone by.
func dev_endless(minutes: float) -> void:
	boss_won = true
	boss_won_at = run_time()
	boss_name = waves.final_boss_name()
	_enter_endless()
	dev_endless_jump(minutes)

## Dev / net test: act as if the final boss had just fallen and the Keep going / Finish choice is open (nothing ticks until it is answered).
func dev_force_victory_prompt() -> void:
	boss_won = true
	boss_won_at = run_time()
	boss_name = waves.final_boss_name()
	victory_wait = true
	victory_choice.emit()

## Dev: `minutes` more of endless have gone by (the clock, the escalation, the boss schedule and the crowd all catch up).
func dev_endless_jump(minutes: float) -> void:
	if minutes <= 0.0:
		return
	var secs := minutes * 60.0
	tick += int(secs / tick_dt)
	waves.dev_jump_endless(secs)
	var center := map.def.spawn
	for id in players:
		center = players[id].pos
		break
	waves.spawn_burst(mini(DEFAULT_WAVES.target_alive(run_time()), 180) - enemies.count, center, 8.0, 28.0)

## Minutes past the boss (0 outside endless).
func endless_minutes() -> float:
	return maxf(run_time() - endless_from, 0.0) / 60.0 if endless else 0.0

func _end_run(state: int) -> void:
	run_state = state
	var killer := -1
	var latest := -1.0
	for id in players:
		var st: PlayerStats = players[id].stats
		if st.killed_by_type >= 0 and st.died_at >= latest:
			latest = st.died_at
			killer = st.killed_by_type
	run_result = {"time": run_time() if state == RunState.VICTORY or _abandoned else maxf(latest, 0.0),
		"killer_type": killer, "boss_killed": boss_won, "boss_name": boss_name if boss_won else ""}
	if state == RunState.VICTORY:
		enemies.clear()
		projectiles.count = 0
		enemy_projectiles.count = 0
		hazards.clear()
		pickups.count = 0
	_pending.clear()
	if paused_for_levelup:
		paused_for_levelup = false
		levelups_cleared.emit()
	run_ended.emit(state)

## Everything the end screen shows. Totals are summed over players; the per-player
## breakdown is kept for a future co-op scoreboard.
func run_summary() -> Dictionary:
	if net_client and not net_summary.is_empty():
		return net_summary   # a network client shows the host's numbers
	var by_spell := {}
	var kills := 0
	var taken := 0.0
	var dealt := 0.0
	var per_player := {}
	for id in players:
		var st: PlayerStats = players[id].stats
		kills += st.kills
		taken += st.damage_taken
		dealt += st.damage_dealt()
		for k in st.damage_by_spell:
			by_spell[k] = by_spell.get(k, 0.0) + st.damage_by_spell[k]
		per_player[id] = st.to_dict()
	var gt: float = run_result.get("time", run_time())
	var won := run_state == RunState.VICTORY or boss_won   # the win is banked when the final boss falls, even if endless ends in a death
	var gold_parts: Dictionary = PROGRESSION.gold_parts(kills, progress.level, gt, won)
	var curse_mult := 1.0 + curse_level()
	for k in gold_parts:
		gold_parts[k] = int(gold_parts[k] * curse_mult)   # shown rows scale with Curse like the total
	return {"state": RunState.VICTORY if won else run_state, "time": gt,
		"endless": endless, "endless_time": maxf(gt - endless_from, 0.0) if endless else 0.0, "endless_bosses": endless_bosses,
		"boss_time": boss_won_at, "best_endless": Meta.best_endless,
		"killer_type": run_result.get("killer_type", -1), "boss_killed": run_result.get("boss_killed", false), "boss_name": run_result.get("boss_name", ""), "kills": kills,
		"level": progress.level, "damage_dealt": dealt, "damage_taken": taken,
		"gold": int(PROGRESSION.gold_for(kills, progress.level, gt, won) * (1.0 + curse_level())),
		"gold_parts": gold_parts,
		"gold_picked_up": gold_earned,
		"damage_by_spell": by_spell, "per_player": per_player}

## `wizard_id` is the WizardDef id from the player's join data (unknown / empty = the default wizard).
## `spawn` defaults to the map's player spawn (up to four players fan out within 2 units of it).
func add_player(id: int, wizard_id: String = "", spawn: Vector2 = Vector2.INF, meta: Dictionary = {}, skin := "") -> PlayerState:
	var wiz := WizardDef.by_id(wizard_id if wizard_id != "" else WizardDef.DEFAULT_ID)
	if spawn == Vector2.INF:
		spawn = map.def.spawn + Vector2.from_angle(id * TAU / 4.0) * (2.0 if id > 0 else 0.0)
	var p := PlayerState.new()
	p.id = id
	p.wizard_id = wiz.id
	p.skin_id = SkinDefs.clean(wiz.id, skin)   # cosmetic: unknown / foreign ids are the default skin
	p.pos = spawn
	p.prev_pos = spawn
	p.passive_id = wiz.passive_id
	# Starting spell: the wizard's own, or Magic Bolt if the id isn't a known spell.
	var start := spell_def(wiz.starting_spell_id)
	if start == null:
		start = spell_def(WizardDef.FALLBACK_SPELL)
	p.spells.append(SpellInstance.new(start))
	_apply_passive(p)
	meta = MetaDefs.sanitize(meta)
	player_joins[id] = {"wizard": wiz.id, "meta": meta, "skin": p.skin_id}
	if tick == 0 and not legacy_tuning:
		run_players = clampi(maxi(run_players, players.size() + 1), 1, CoopScaling.MAX_PLAYERS)
		waves.coop_n = run_players
	players[id] = p
	enemies.stats[id] = p.stats
	enemies.owners[id] = p
	p.rerolls_left = PROGRESSION.reroll_charges
	p.skips_left = PROGRESSION.skip_charges
	p.banishes_left = PROGRESSION.banish_charges
	_apply_meta(p, meta)
	if tick == 0 and players.size() == 1 and not legacy_tuning:
		# Run start: groups already walking in, and a landing slam shortly after the drop. Co-op holds the crowd back until the
		# start gate opens (release_hold): nothing may spawn while a slow machine is still loading.
		if drop_hold:
			_opening_at = p.pos
		else:
			waves.opening(p.pos)
	if tick == 0 and drop_enabled and not legacy_tuning:
		p.drop_left = DROP_WAIT + DROP_FALL + DROP_STAGGER * (players.size() - 1)
		p.hurt_cd = 99.0
	player_added.emit(id)
	return p

## Permanent (meta) upgrades of one player, applied once at join through the same fields the tomes use (see
## _apply_stat). `ranks` is MetaDefs-sanitized. Host-authoritative: every peer builds the same PlayerState from the
## roster's ranks, and the sim only ever reads these fields.
func _apply_meta(p: PlayerState, ranks: Dictionary) -> void:
	if ranks.is_empty():
		return
	p.max_hp *= 1.0 + MetaDefs.total("hp", ranks.get("hp", 0)) / 100.0
	p.hp = p.max_hp
	p.armor += MetaDefs.total("armor", ranks.get("armor", 0))
	p.speed_mult += MetaDefs.total("speed", ranks.get("speed", 0)) / 100.0
	p.damage_mult += MetaDefs.total("damage", ranks.get("damage", 0)) / 100.0
	p.cooldown_mult = maxf(0.4, p.cooldown_mult * (1.0 - MetaDefs.total("cooldown", ranks.get("cooldown", 0)) / 100.0))
	p.luck += MetaDefs.total("luck", ranks.get("luck", 0)) / 100.0
	p.xp_mult += MetaDefs.total("xp", ranks.get("xp", 0)) / 100.0
	p.magnet_radius *= 1.0 + MetaDefs.total("magnet", ranks.get("magnet", 0)) / 100.0
	p.rerolls_left += int(MetaDefs.total("reroll", ranks.get("reroll", 0)))
	p.banishes_left += int(MetaDefs.total("banish", ranks.get("banish", 0)))
	p.skips_left += int(MetaDefs.total("skip", ranks.get("skip", 0)))
	var rv: Array = MetaDefs.REVIVE[clampi(int(ranks.get("revive", 0)), 0, MetaDefs.REVIVE.size() - 1)]
	p.meta_revives = int(rv[0])
	p.meta_revive_hp = float(rv[1])
	p.second_wind_left += p.meta_revives

## Wizard passives (WizardDef.passive_id). Arcane Echo lives in SpellSystem (it reads echo_every).
func _apply_passive(p: PlayerState) -> void:
	match p.passive_id:
		"arcane_echo":        # Orbit: every 5th spell cast repeats once for free
			p.echo_every = SpellSystem.ECHO_EVERY
		"burn_spreads":       # Kiln: a burning enemy that dies passes its burn to the 2 nearest enemies
			enemies.spread_owners[p.id] = true
		"chill_lasts_longer": # Rime: slows she applies last 50% longer
			p.chill_mult = 1.5
		"quickstep":          # Volt: see SpellSystem._fire_chain (3 distinct hits in one cast) and _step_player
			p.quickstep = true
		"second_orbit":       # Dusk: every 4th Moon Glaive cast returns a second time for half damage (SpellSystem._cast)
			p.second_orbit_every = SpellSystem.SECOND_ORBIT_EVERY
		"hp_regen":           # Clover: 1% of max HP per second (1 HP/s at 100 max HP), see _step_player
			p.regen_per_sec = 0.01

## Sends emote `emote` (0..EMOTE_COUNT-1) for `player_id`. False when the id is unknown, the player is unknown or the
## per-player cooldown has not passed. A network client forwards the press to the host and shows it from the host's event.
func send_emote(player_id: int, emote: int) -> bool:
	if net_client:
		return _forward("send_emote", [player_id, emote])
	if emote < 0 or emote >= EMOTE_COUNT or not players.has(player_id):
		return false
	if tick < int(_emote_next.get(player_id, 0)):
		return false
	_emote_next[player_id] = tick + int(round(EMOTE_COOLDOWN / tick_dt))
	player_emote.emit(player_id, emote)
	return true

func submit_input(id: int, cmd: InputCommand) -> void:
	if input_sink.is_valid():
		input_sink.call(id, cmd)
		return
	_commands[id] = cmd

## Once per run second: moves every player's rolling-DPS ring on (PlayerStats.roll). Never touches the RNG.
func roll_stats() -> void:
	var sec := int(tick * tick_dt + 0.0001)
	if sec == _stats_sec:
		return
	_stats_sec = sec
	for id in players:
		(players[id] as PlayerState).stats.roll(sec)
	_sample_skin_stats(sec)

## Once a second: the Wardrobe achievement counters that need a look at the whole field (enemies burning / chilled at
## the same moment, a fire spell in the loadout). Only the wizards whose skins use them pay for the scan.
func _sample_skin_stats(sec: int) -> void:
	for id in players:
		var pl: PlayerState = players[id]
		match pl.wizard_id:
			"kiln":
				var n := 0
				for i in enemies.count:
					if enemies.burn_t[i] > 0.0 and enemies.burn_owner[i] == id and enemies.hp[i] > 0.0:
						n += 1
				pl.stats.max_burning = maxi(pl.stats.max_burning, n)
				if pl.stats.fire_pick_t < 0.0:
					for sp in pl.spells:
						if sp.def.id != "fireball" and SkinDefs.is_fire_spell(sp.def):
							pl.stats.fire_pick_t = float(sec)
			"rime":
				var n := 0
				for i in enemies.count:
					if enemies.slow_t[i] > 0.0 and enemies.hp[i] > 0.0:
						n += 1
				pl.stats.max_chilled = maxi(pl.stats.max_chilled, n)

## Render interpolation fraction; frozen at 1 while the sim is paused.
func interp_fraction() -> float:
	return 1.0 if paused or paused_for_levelup or victory_wait or run_state != RunState.RUNNING else Engine.get_physics_interpolation_fraction()

func _physics_process(_delta: float) -> void:
	if net_client or paused or paused_for_levelup or victory_wait or run_state != RunState.RUNNING:
		return
	if drop_hold and tick == 0:
		return   # co-op start gate (NetHost): not one enemy moves, spawns or ticks until every machine is in and the countdown is over
	var t0 := Time.get_ticks_usec()
	if _drop_phase(t0):
		return
	if _levelup_hold:
		_hold_t += tick_dt
		if pickups.surge_left <= 0 or _hold_t >= PROGRESSION.levelup_hold_max_s:
			_levelup_hold = false
			_present_next()
			if paused_for_levelup:
				return
	tick += 1
	roll_stats()
	_tick_late_drops()
	_sync_props()
	for id in players:
		_step_player(players[id], _commands.get(id))
	waves.tick(tick_dt, players)
	enemies.tick(tick_dt, players)
	hazards.tick(tick_dt, players)
	_tick_claims(tick_dt)
	enemy_projectiles.tick(tick_dt, players)
	spells.tick(tick_dt, tick, players)
	projectiles.tick(tick_dt)
	pickups.tick(tick_dt, players)
	chests.tick(tick_dt, players, gold)
	shrines.tick(tick_dt, players)
	altars.tick(tick_dt, players, waves, enemies, hazards)
	objectives.tick(tick_dt, players, run_time())
	map_events.tick(tick_dt, players, run_time(), objectives.active())
	if players.size() > 1:
		_tick_lives()
	_check_run_end()
	# A dash is an edge trigger: consume it so it fires once per command.
	for id in _commands:
		_commands[id].dash = false
	tick_usec = Time.get_ticks_usec() - t0
	ticked.emit()

## Claimed ground: a wizard who stands in one spot gets a telegraphed strike that leaves a puddle (WaveConfig.claim_*).
## Walking on resets it, so only a stationary player is ever hit by it; the telegraph is at least the walk-out time.
func _tick_claims(dt: float) -> void:
	var w := DEFAULT_WAVES
	var t := run_time()
	if legacy_tuning or not waves.enabled or t < w.claim_start:
		return
	var stay := lerpf(w.claim_stay_time, w.claim_stay_time_min, clampf(t / 600.0, 0.0, 1.0))
	for id in players:
		var p: PlayerState = players[id]
		if not p.alive or p.downed:
			p.claim_anchor = Vector2.INF
			continue
		var in_shrine := false   # charging a shrine or channelling an altar means standing still on purpose: never punished
		for si in shrines.count:
			if shrines.near_id[si] == id:
				in_shrine = true
		for ai in altars.count:
			if altars.near_id[ai] == id and altars.state[ai] != AltarManager.State.DORMANT:
				in_shrine = true
		if in_shrine:
			p.claim_t = 0.0
			p.claim_anchor = p.pos
			continue
		if p.claim_anchor == Vector2.INF or p.pos.distance_to(p.claim_anchor) > w.claim_stay_radius:
			p.claim_anchor = p.pos
			p.claim_t = 0.0
			continue
		p.claim_t += dt
		if p.claim_t < stay:
			continue
		p.claim_t = 0.0
		p.claim_anchor = p.pos
		var i := hazards.spawn_circle(p.pos, w.claim_radius, w.claim_delay, w.claim_damage * enemies.contact_damage_mult,
			HazardManager.Style.DANGER, -1, HazardManager.F_SKY)
		claim_telegraph.emit(id, p.pos)
		if i >= 0:
			hazards.puddle_t[i] = w.claim_puddle_life
			hazards.puddle_r[i] = w.claim_radius
			hazards.puddle_dps[i] = w.claim_puddle_dps * enemies.contact_damage_mult

## The run-start drop. While any wizard is still in the air: enemies keep moving (the opening crowd converges on the
## landing spot), nothing else ticks and `tick` does not advance. Returns true while it owns this physics step.
func _drop_phase(t0: int) -> bool:
	if tick > 0:
		return false   # only the run start freezes the world; a co-op respawn drop (see _tick_lives) runs inside normal ticks
	var any := false
	for id in players:
		if players[id].drop_left > 0.0 and players[id].late_state == 0:
			any = true
	if not any:
		return false
	var landed := []
	for id in players:
		var p: PlayerState = players[id]
		if p.drop_left <= 0.0 or p.late_state != 0:
			continue
		if not p.drop_sent:
			p.drop_sent = true
			player_drop.emit(id, p.pos, p.drop_left)
		p.drop_left -= tick_dt
		p.hurt_cd = maxf(p.hurt_cd, 1.0)
		p.wind_invuln = maxf(p.wind_invuln, 0.1)
		if p.drop_left <= 0.0:
			p.drop_left = 0.0
			landed.append(p)
	_sync_props()
	enemies.tick(tick_dt, players)
	for p in landed:
		_land(p)
		p.hurt_cd = 0.5   # a short grace after impact (survivors just outside the blast are already running at you)
		p.wind_invuln = 0.0
	tick_usec = Time.get_ticks_usec() - t0
	ticked.emit()
	return true

## Co-op start gate opens (host): the run starts for everyone on this tick. The opening crowd spawns now, the drop begins on the
## next physics step (every wizard's `player_drop` goes out on the same tick). `present` = wizards actually in the run (a
## disconnect during the wait lowers the co-op scaling count: it is fixed from here on).
func release_hold(present: int) -> void:
	if not drop_hold:
		return
	drop_hold = false
	if not legacy_tuning and present >= 1 and present < run_players:
		run_players = clampi(present, 1, CoopScaling.MAX_PLAYERS)
		waves.coop_n = run_players
	if _opening_at != Vector2.INF:
		waves.opening(_opening_at)
		_opening_at = Vector2.INF

## Co-op start gate: this wizard's machine is not ready when the gate opens. It stays at the spawn, invulnerable and hidden on
## every peer (the long `player_drop` delay), without holding the world; `late_ready` gives it its own sky-drop.
func park_late(id: int) -> void:
	var p: PlayerState = players.get(id)
	if p == null or p.late_state != 0:
		return
	p.late_state = 1
	p.drop_left = LATE_PARK_S
	p.drop_sent = true
	p.hurt_cd = 99.0
	player_drop.emit(id, p.pos, LATE_PARK_S)

## A parked wizard's machine is ready: its own sky-drop starts now (landing slam, then the usual short grace).
func late_ready(id: int) -> void:
	var p: PlayerState = players.get(id)
	if p == null or p.late_state != 1:
		return
	p.late_state = 2
	p.drop_left = DROP_WAIT + DROP_FALL
	p.drop_sent = true
	p.hurt_cd = 99.0
	player_drop.emit(id, p.pos, p.drop_left)

## Inside the normal ticks: a parked wizard stays safe, a late wizard falls in and slams down.
func _tick_late_drops() -> void:
	for id in players:
		var p: PlayerState = players[id]
		if p.late_state == 0:
			continue
		p.hurt_cd = maxf(p.hurt_cd, 1.0)
		p.wind_invuln = maxf(p.wind_invuln, 0.1)
		if p.late_state == 1:
			continue
		p.drop_left -= tick_dt
		if p.drop_left <= 0.0:
			p.drop_left = 0.0
			p.late_state = 0
			_land(p)
			p.hurt_cd = 0.5
			p.wind_invuln = 0.0
			if _first_entry(p.id).get("held", false):   # rewards that arrived while this wizard was still loading are answered now
				_present_next()

## A wizard's impact: kills every ordinary enemy within LANDING_RADIUS (credited to them, with the normal death effects and
## gems), hurts and throws back elites, pushes bosses.
func _land(p: PlayerState) -> void:
	enemies.landing_blast(p.pos, LANDING_RADIUS, p.id, LANDING_ELITE_FRAC)
	landing_slam.emit(p.pos, LANDING_RADIUS)

func _on_player_drop(id: int, _pos: Vector2, delay: float) -> void:
	if net_client:
		_drop_lock_until[id] = Time.get_ticks_msec() + int(delay * 1000.0)

## Is this wizard's input locked by the run-start drop? (host: still in the air; client: its own clock from `player_drop`)
func drop_locked(id: int) -> bool:
	if net_client:
		return Time.get_ticks_msec() < int(_drop_lock_until.get(id, 0))
	var p: PlayerState = players.get(id)
	return p != null and p.drop_left > 0.0

func _step_player(p: PlayerState, cmd: InputCommand) -> void:
	var dt := tick_dt
	p.prev_pos = p.pos
	p.hurt_flash = maxf(0.0, p.hurt_flash - dt)
	if not p.alive:
		p.moving = false
		p.vel = Vector2.ZERO
		return # dead players can't move, dash or cast
	if p.wind_invuln > 0.0:   # second wind: no damage source gets through (contact and shots check hurt_cd)
		p.hurt_cd = maxf(p.hurt_cd, p.wind_invuln)
		p.wind_invuln = maxf(0.0, p.wind_invuln - dt)
	p.stats.min_hp_frac = minf(p.stats.min_hp_frac, p.hp / p.max_hp)   # Wardrobe: Hot Cocoa
	if p.regen_per_sec > 0.0 and p.hp < p.max_hp:
		var healed := minf(p.max_hp - p.hp, p.max_hp * p.regen_per_sec * dt)
		p.hp += healed
		p.stats.healed += healed
	if p.quickstep_left > 0.0:
		p.stats.quickstep_t += dt
		p.quickstep_left -= dt
		if p.quickstep_left <= 0.0:
			p.quickstep_left = 0.0
			p.speed_mult -= SpellSystem.QUICKSTEP_BONUS
	move_player(p, cmd, true)

## Hands the solid props (chests, altars, shrines, the objective props: SolidProps) to the map's collision, from the managers' current state.
func _sync_props() -> void:
	if map != null and chests != null:
		map.set_props(SolidProps.build(chests, shrines, altars, objectives, enemies))

## Movement and the Space ability of one player for one tick (no damage, regen or casting). Shared by the sim and a network
## client's prediction of its own wizard (`emit` false: the host's events play the dash / blink VFX).
func move_player(p: PlayerState, cmd: InputCommand, emit: bool) -> void:
	var dt := tick_dt
	if net_client:
		_sync_props()   # a client predicts its wizard against the props its snapshots describe (the host synced them at the top of its tick)
	p.dash_cd_left = maxf(0.0, p.dash_cd_left - dt)
	var move := cmd.move if cmd else Vector2.ZERO
	p.moving = move.length_squared() > 0.001
	p.burst_left = maxf(0.0, p.burst_left - dt)
	if p.momentum_max > 0.0:   # Pinwheel: builds while moving, gone within a third of a second of stopping
		p.momentum = minf(1.0, p.momentum + dt / MOMENTUM_BUILD_S) if p.moving \
			else maxf(0.0, p.momentum - dt * MOMENTUM_DECAY_PER_S)

	var blinked := false
	if cmd and cmd.dash and p.has_ability() and p.dash_cd_left <= 0.0 and not p.is_dashing():
		# Along input, else along current facing (yaw 0 faces -Z).
		var dir := move.normalized() if p.moving else Vector2(-sin(p.facing), -cos(p.facing))
		if p.can_blink:
			var to := map.blink_target(p.pos, dir, p.blink_range, PlayerState.RADIUS)
			if p.pos.distance_to(to) >= BLINK_MIN:   # walled in: nothing happens and no cooldown is spent
				var from := p.pos
				p.pos = to
				p.prev_pos = to          # no render smear across the jump
				p.facing = atan2(-dir.x, -dir.y)
				p.dash_cd_left = p.ability_cd
				blinked = true   # the jump is the whole move of this tick
				if emit:
					player_blink.emit(p.id, from, to)
		else:
			p.dash_dir = dir
			p.dash_time_left = p.dash_time if p.dash_time > 0.0 else PlayerState.CONFIG.dash_time
			p.dash_cd_left = p.ability_cd if p.ability_cd > 0.0 else PlayerState.CONFIG.dash_cooldown
			if emit:
				player_dash.emit(p.id, p.pos, p.dash_dir)

	if p.is_dashing():
		p.dash_time_left -= dt
		p.pos = map.advance(p.pos, p.dash_dir * (p.dash_spd if p.dash_spd > 0.0 else dash_speed) * dt, PlayerState.RADIUS)
		if p.dash_time_left <= 0.0 and emit:
			player_dash_end.emit(p.id, p.pos)
	elif p.moving and not blinked:
		p.pos = map.advance(p.pos, move * player_speed * p.move_mult() * objectives.speed_factor(p.id) * dt, PlayerState.RADIUS)
		p.facing = atan2(-move.x, -move.y)
	if map.has_props():
		p.pos = map.eject_props(p.pos, PlayerState.RADIUS)   # a prop that appeared under the wizard (an objective, a restocked chest) lets them out
	p.vel = (p.pos - p.prev_pos) / dt
	var wcfg := DEFAULT_WAVES
	p.move_avg = p.move_avg.lerp(move, 1.0 - exp(-dt / wcfg.bias_tau))

func _on_enemy_died(p: Vector2, type_id: int, is_elite: bool) -> void:
	enemy_died.emit(p, type_id, is_elite)
	objectives.note_kill()
	var d := enemies.defs[type_id]
	if d.behavior == EnemyDef.Behavior.GOBLIN:
		map_events.notify_died(type_id, p)   # the event ends; its own loot below (no elite chest, no ordinary drops)
		_drop_goblin(p, d)
		return
	if d.final_boss and endless:
		endless_bosses += 1   # a returning boss: no victory, its chest and gems drop as usual
		boss_defeated.emit(p)
	elif d.final_boss:
		_victory_pending = true
		_victory_delay = VICTORY_BEAT
		boss_won = true
		boss_won_at = run_time()
		boss_name = d.display_name
		boss_defeated.emit(p)
	var n := d.elite_gem_count if is_elite else 1
	var v := d.xp_value * (2 if is_elite else 1)
	for i in n:
		var off := rng_drops.unit_circle() * rng_drops.randf_range(0.0, 0.8 if is_elite else 0.3)
		pickups.spawn(p + off, v, rng_drops)
	_drop_loot(p, is_elite, (enemies.dead_mods & EnemyManager.MOD_CHAMPION) != 0)

## Gold, power pickups and elite chests (all from the loot stream). Normal enemies: a coin 10% of the time and a
## power pickup 0.4%; elites: a pile of gold, their chest and a power pickup half the time.
func _drop_loot(p: Vector2, is_elite: bool, champion := false) -> void:
	var pc := PROGRESSION
	if champion:
		# An altar champion: a lot of gold, the big chest (value 1 marks it, 5 items) and a power pickup.
		for i in pc.elite_gold_coins * 3:
			pickups.spawn(p + rng_loot.unit_circle() * rng_loot.randf_range(0.3, 2.0), pc.elite_gold_value, rng_loot, PickupManager.KIND_GOLD)
		pickups.spawn(p, 1, rng_loot, PickupManager.KIND_CHEST)
		_spawn_power_pickup(p + rng_loot.unit_circle() * 1.6)
		return
	if is_elite:
		for i in pc.elite_gold_coins * (MapEventManager.RUSH_ELITE_MULT if map_events.rush_active() else 1):
			pickups.spawn(p + rng_loot.unit_circle() * rng_loot.randf_range(0.3, 1.4), pc.elite_gold_value, rng_loot, PickupManager.KIND_GOLD)
		pickups.spawn(p, 0, rng_loot, PickupManager.KIND_CHEST)
		if rng_loot.randf() < pc.elite_pickup_chance:
			_spawn_power_pickup(p + rng_loot.unit_circle() * 1.6)
		return
	if rng_loot.randf() < (MapEventManager.RUSH_COIN_CHANCE if map_events.rush_active() else pc.gold_drop_chance):   # a gold rush: nearly every kill pays
		var big := rng_loot.randf() < pc.gold_big_chance
		pickups.spawn(p + rng_loot.unit_circle() * 0.3, 3 if big else 1, rng_loot, PickupManager.KIND_GOLD)
	var drop_chance: float = pc.pickup_drop_chance * (pc.early_pickup_mult if run_time() < pc.early_pickup_minutes * 60.0 else 1.0)
	if rng_loot.randf() < drop_chance:
		_spawn_power_pickup(p)

## The treasure goblin's reward: a big chest (pickup value GOBLIN_CHEST_VALUE: drawn large and golden, GOBLIN_CHEST_ITEMS items),
## a pile of gold and a burst of gems. Nothing else drops from it.
const GOBLIN_CHEST_VALUE := 2
const GOBLIN_CHEST_ITEMS := 3
const GOBLIN_PILE := 14
func _drop_goblin(p: Vector2, d: EnemyDef) -> void:
	for i in 6:
		pickups.spawn(p + rng_drops.unit_circle() * rng_drops.randf_range(0.2, 1.2), d.xp_value, rng_drops)
	var v := 3 + int(run_time() / 240.0)
	for i in GOBLIN_PILE:
		pickups.spawn(p + rng_loot.unit_circle() * rng_loot.randf_range(0.4, 2.4), v, rng_loot, PickupManager.KIND_GOLD)
	pickups.spawn(p, GOBLIN_CHEST_VALUE, rng_loot, PickupManager.KIND_CHEST)

## A hit goblin sheds a coin (EnemyManager.coin_shed, rate limited): worth a little more later in the run.
func _on_coin_shed(p: Vector2, _uid: int) -> void:
	var v := 1 + int(run_time() / 360.0)
	pickups.spawn(p + rng_loot.unit_circle() * rng_loot.randf_range(0.3, 1.1), v, rng_loot, PickupManager.KIND_GOLD)

## The last segment of a centipede died: bonus gems around it.
func _on_chain_cleared(p: Vector2, _owner: int, bonus: int) -> void:
	for i in bonus:
		pickups.spawn(p + rng_drops.unit_circle() * rng_drops.randf_range(0.2, 1.0), 2, rng_drops)

## One power pickup (heart, magnet, bomb or freeze) at `at`. A heart only stays with ProgressionConfig.food_drop_scale (40%); the rest
## of those rolls drop nothing, so magnets, bombs and freezes keep their own rates.
func _spawn_power_pickup(at: Vector2) -> void:
	var k := _roll_pickup_kind()
	if k == PickupManager.KIND_FOOD and rng_loot.randf() >= PROGRESSION.food_drop_scale:
		return
	pickups.spawn(at, 0, rng_loot, k)

func _roll_pickup_kind() -> int:
	var w := PROGRESSION.pickup_weights
	var total := 0.0
	for x in w:
		total += x
	var roll := rng_loot.randf() * total
	for i in w.size():
		roll -= w[i]
		if roll < 0.0:
			return PickupManager.KIND_FOOD + i
	return PickupManager.KIND_FOOD

func _on_pickup_collected(kind: int, amount: int, pos: Vector2, player_id: int) -> void:
	var pl: PlayerState = players.get(player_id)
	match kind:
		PickupManager.KIND_XP:
			xp_collected.emit(pos, amount, amount >= 5)
			grant_xp(amount * xp_gain() * CoopScaling.xp(run_players))
		PickupManager.KIND_GOLD:
			var g := maxi(1, roundi(amount * (1.0 + curse_level())))   # Curse pays more gold
			gold += g
			gold_earned += g
			gold_collected.emit(pos, g)
		PickupManager.KIND_FOOD:
			for rid in _pickup_recipients(player_id):   # co-op: a heart heals every living wizard, each by their own max HP
				var hp_pl: PlayerState = players[rid]
				var before := hp_pl.hp
				hp_pl.hp = minf(hp_pl.max_hp, hp_pl.hp + hp_pl.max_hp * PROGRESSION.food_heal)
				hp_pl.stats.healed += hp_pl.hp - before
			pickup_collected.emit("food", pos, player_id)
		PickupManager.KIND_MAGNET:
			pickups.vacuum()
			pickup_collected.emit("magnet", pos, player_id)
		PickupManager.KIND_BOMB:
			var c := pl.pos if pl else pos
			enemies.bomb(c, PROGRESSION.bomb_radius, player_id, PROGRESSION.bomb_elite_damage)
			pickup_collected.emit("bomb", pos, player_id)
			bomb_blast.emit(c, PROGRESSION.bomb_radius)
			var blasted: Array = [c]   # co-op: a bomb also goes off around every other living wizard (centres that overlap are one blast)
			for rid in _pickup_recipients(player_id):
				var bp: PlayerState = players[rid]
				if rid == player_id or blasted.any(func(q): return q.distance_to(bp.pos) < PROGRESSION.bomb_radius * 0.6):
					continue
				blasted.append(bp.pos)
				enemies.bomb(bp.pos, PROGRESSION.bomb_radius, rid, PROGRESSION.bomb_elite_damage)
				bomb_blast.emit(bp.pos, PROGRESSION.bomb_radius)
		PickupManager.KIND_FREEZE:
			enemies.freeze(PROGRESSION.freeze_time)
			pickup_collected.emit("freeze", pos, player_id)
			freeze_started.emit(PROGRESSION.freeze_time)
		PickupManager.KIND_CHEST:
			if amount == GOBLIN_CHEST_VALUE:
				open_chest(player_id, "goblin", GOBLIN_CHEST_ITEMS)
			elif amount > 0:
				open_chest(player_id, "champion", CHAMPION_CHEST_ITEMS)
			else:
				open_chest(player_id, "elite")

## Who a power pickup collected by `collector` works for: the collector alone in solo (or with sharing off), otherwise every living wizard
## (the collector first, then id order). Wizards waiting to respawn come back at full HP, so they are left out.
func _pickup_recipients(collector: int) -> Array:
	var c: PlayerState = players.get(collector)
	if c == null:
		return []
	if players.size() < 2 or not PROGRESSION.coop_share_pickups:
		return [collector]
	var out: Array = []
	for id in _team_ids(collector):
		if (players[id] as PlayerState).alive:
			out.append(id)
	return out

## Team XP multiplier: the XP tome and Curse's bonus, averaged over living players (XP is a shared pool).
func xp_gain() -> float:
	var sum := 0.0
	var n := 0
	for id in players:
		var p: PlayerState = players[id]
		if p.alive:
			sum += p.xp_mult * (1.0 + p.curse)
			n += 1
	return sum / n if n > 0 else 1.0

## The curse the wave director applies: the highest among the players (a cursed wizard drags the party in).
func curse_level() -> float:
	var c := 0.0
	for id in players:
		c = maxf(c, (players[id] as PlayerState).curse)
	return c

## Adds team XP. Every level gained queues one card pick per living player.
func grant_xp(amount: float) -> void:
	var gained := progress.add_xp(amount)
	for l in gained:
		for id in players:
			if players[id].alive or players[id].downed:
				_pending.append({"player_id": id, "level": progress.level - gained + l + 1, "sid": _next_sid()})
	if gained > 0:
		for id in players:
			if players[id].alive:
				player_leveled.emit(id, players[id].pos)
	if gained > 0 and pickups.surge_left > 0 and not _levelup_hold:
		_levelup_hold = true   # gems pulled in by a magnet are still on their way: wait for them, then show every level-up in a row
		_hold_t = 0.0
	if not paused_for_levelup:
		_present_next()

func _next_sid() -> int:
	_sid += 1
	return _sid

## Level-ups queued behind the one `player_id` is looking at (the "N more" counter). A network client's mirrored head carries the host's count.
func more_levelups(player_id: int) -> int:
	var h := current_levelup(player_id)
	if h.has("more"):
		return int(h["more"])
	var n := 0
	for e in _pending:
		if e["player_id"] == player_id and not e.has("chest") and not e.has("pick"):
			n += 1
	return maxi(n - 1, 0) if not h.is_empty() else 0

## The first pending entry of `player_id` (their current level-up / chest / pick), or {}. Every player answers their own
## head; with one player this is simply the front of the queue.
func head_for(player_id: int) -> Dictionary:
	var e := _first_entry(player_id)
	return {} if e.get("held", false) else e   # a wizard waiting to respawn has nothing to answer yet

## The first queued entry of `player_id`, shown or not (held entries included).
func _first_entry(player_id: int) -> Dictionary:
	for e in _pending:
		if e["player_id"] == player_id:
			return e
	return {}

## `player_id` -1 = the front of the queue (solo), otherwise that player's head.
func _head(player_id: int) -> Dictionary:
	if player_id < 0:
		for e in _pending:
			if not e.get("held", false) and is_same(_first_entry(e["player_id"]), e):   # not one held for a wizard who is still falling back in, nor queued behind another
				return e
		return {}
	return head_for(player_id)

## The level-up currently waiting for a pick: {player_id, level, cards}, or {} if none.
func current_levelup(player_id := -1) -> Dictionary:
	var h := _head(player_id)
	return h if not h.is_empty() and not h.has("chest") and not h.has("pick") else {}

## The shrine / augment pick being shown right now: {player_id, pick = "shrine" | "augment", cards}, or {}.
func current_pick(player_id := -1) -> Dictionary:
	var h := _head(player_id)
	return h if not h.is_empty() and h.has("pick") else {}

## The chest being shown right now: {player_id, items, source, chest = true}, or {}.
func current_chest(player_id := -1) -> Dictionary:
	var h := _head(player_id)
	return h if not h.is_empty() and h.has("chest") else {}

## Ids of the players who still have something to answer (co-op "Choosing..." chips).
func choosing_players() -> Array:
	var out: Array = []
	for e in _pending:
		if not out.has(e["player_id"]) and not e.get("held", false):
			out.append(e["player_id"])
	return out

## Presents every player's head that isn't shown yet (in solo: the front of the queue, as before). The sim stays paused
## until the queue is empty.
func _present_next() -> void:
	var i := 0
	while i < _pending.size():
		var head: Dictionary = _pending[i]
		if not is_same(_first_entry(head["player_id"]), head) or head.get("shown", false):
			i += 1
			continue
		var who: PlayerState = players.get(head["player_id"])
		if who != null and (who.downed or who.late_state != 0):
			head["held"] = true   # waiting to drop back in (a revive, or a late co-op start): this is answered after the landing (_respawn / _tick_late_drops present it)
			i += 1
			continue
		head.erase("held")
		if head.has("chest"):
			head["shown"] = true
			paused_for_levelup = true   # chests share the level-up pause: the sim waits for close_chest
			chest_opened.emit(head["player_id"], head["items"], head["source"])
			i += 1
			continue
		if head.has("pick"):
			var ppl: PlayerState = players.get(head["player_id"])
			if not head.has("cards"):
				head["cards"] = _make_pick_cards(head["pick"], ppl) if ppl else []
			if head["cards"].is_empty():
				if head["pick"] == "augment" and ppl:
					_grant_gold(AUGMENT_FALLBACK_GOLD)   # nothing to augment (every spell is full): gold instead
				_pending.remove_at(i)
				continue
			head["shown"] = true
			paused_for_levelup = true
			pick_offered.emit(head["player_id"], head["pick"], head["cards"])
			i += 1
			continue
		if _levelup_hold:   # a plain level-up waits for the magnet's last gem
			i += 1
			continue
		var pl: PlayerState = players.get(head["player_id"])
		head["cards"] = make_cards(pl) if pl else []
		if not head["cards"].is_empty():
			head["shown"] = true
			paused_for_levelup = true
			level_up.emit(head["player_id"], head["level"], head["cards"])
			i += 1
			continue
		_pending.remove_at(i)
	pending_changed.emit()
	var showing := false
	for e in _pending:
		if e.get("shown", false):
			showing = true
			break
	if not showing:   # nothing queued, or only picks held for wizards who are still falling back in
		var was := paused_for_levelup
		paused_for_levelup = false
		if _pending.is_empty() or was:
			levelups_cleared.emit()

## Removes an answered pending entry and presents what comes next.
func _resolve(entry: Dictionary) -> void:
	for k in _pending.size():
		if is_same(_pending[k], entry):
			_pending.remove_at(k)
			break
	_present_next()

var _spell_index: Dictionary = {}

## Any spell def by id: base, fused or evolved.
func spell_def(id: String) -> SpellDef:
	if _spell_index.is_empty():
		for pool in [PROGRESSION.spell_pool, PROGRESSION.fusion_pool, PROGRESSION.evolution_pool]:
			for d in pool:
				_spell_index[d.id] = d
	return _spell_index.get(id if not LEGACY_SPELL_IDS.has(id) else LEGACY_SPELL_IDS[id])

## Ids of retired spells and what replaced them (Traps took Wisp Familiar's slot on 2026-12-18; its evolution and fusion were
## remade as Rune Minefield and Cinder Mines). Old saves, dev flags and the Grimoire keep working through this map.
const LEGACY_SPELL_IDS := {"wisp_familiar": "traps", "wisp_choir": "rune_minefield", "ember_sprites": "cinder_mines"}

## The fusion whose parents are exactly these two base spells (either order), or null.
func fusion_for(a: String, b: String) -> SpellDef:
	for f in PROGRESSION.fusion_pool:
		if (f.fusion_parents[0] == a and f.fusion_parents[1] == b) or (f.fusion_parents[0] == b and f.fusion_parents[1] == a):
			return f
	return null

## The evolved form of a base spell, or null.
func evolution_for(base_id: String) -> SpellDef:
	for e in PROGRESSION.evolution_pool:
		if e.evolves_from == base_id:
			return e
	return null

## Fusions this player can take right now: both parents owned at max level.
func fusion_options(pl: PlayerState) -> Array:
	var out: Array = []
	for f in PROGRESSION.fusion_pool:
		if pl.banished.has(f.id):
			continue
		var a := pl.find_spell(f.fusion_parents[0])
		var b := pl.find_spell(f.fusion_parents[1])
		if a != null and b != null and a.level >= a.def.max_level and b.level >= b.def.max_level:
			out.append(f)
	return out

## Evolutions this player can take right now: the base spell at max level (no tome needed since 2026-12-18; `evolve_tome` stays in the data, unused).
func evolution_options(pl: PlayerState) -> Array:
	var out: Array = []
	for e in PROGRESSION.evolution_pool:
		if pl.banished.has(e.id):
			continue
		var sp := pl.find_spell(e.evolves_from)
		if sp != null and sp.level >= sp.def.max_level:
			out.append(e)
	return out

## Recipes one step from ready, for the HUD glow: {spell_id: "fusion"|"evolution", ...} for ready ones and
## "fusion_near"/"evolution_near" when one level is missing (tomes no longer take part in evolutions).
func recipe_hints(pl: PlayerState) -> Dictionary:
	var out := {}
	for f in PROGRESSION.fusion_pool:
		var a := pl.find_spell(f.fusion_parents[0])
		var b := pl.find_spell(f.fusion_parents[1])
		if a == null or b == null:
			continue
		var miss := (a.def.max_level - a.level) + (b.def.max_level - b.level)
		if miss == 0:
			out[a.def.id] = "fusion"
			out[b.def.id] = "fusion"
		elif miss == 1:
			for x in [a, b]:
				if not out.has(x.def.id):
					out[x.def.id] = "fusion_near"
	for e in PROGRESSION.evolution_pool:
		var sp := pl.find_spell(e.evolves_from)
		if sp == null:
			continue
		var miss := sp.def.max_level - sp.level
		if miss == 0:
			out[sp.def.id] = "evolution"
		elif miss == 1 and not out.has(sp.def.id):
			out[sp.def.id] = "evolution_near"
	return out

func stat_def(id: String) -> StatCardDef:
	for d in PROGRESSION.stat_cards:
		if d.id == id:
			return d
	return null

## Icon data for a card: {shape, color, texture}. Cards stay plain ids + text.
func card_visual(card: Dictionary) -> Dictionary:
	if card["type"] == "augment":   # an augment card shows the spell it will go on
		var sd := spell_def(card["spell_id"])
		return {"shape": sd.icon_shape, "color": sd.color, "texture": sd.icon}
	if card["type"] == "stat":
		var s := stat_def(card["id"])
		return {"shape": s.icon_shape, "color": s.color, "texture": s.icon}
	if card["type"] == "boost":   # a basic boost wears the art of the tome it resembles
		var bs := stat_def(String(BoostDefs.TABLE[card["stat"]]["art"]))
		return {"shape": bs.icon_shape, "color": bs.color, "texture": bs.icon}
	var d := spell_def(card["id"])
	return {"shape": d.icon_shape, "color": d.color, "texture": d.icon}

## Visual data of the two ingredients of a FUSION / EVOLUTION card: [{shape, color, texture}, ...].
func ingredient_visuals(card: Dictionary) -> Array:
	var out: Array = []
	if card["type"] == "fusion":
		for pid in card["parents"]:
			out.append(card_visual({"type": "spell_new", "id": pid}))
	elif card["type"] == "evolution":
		out.append(card_visual({"type": "spell_new", "id": card["from"]}))
	return out

## Dev: card index -> forced rarity id (e.g. ["rare", "epic"]; the last entry repeats). Empty = real rolls.
var force_rarity := PackedStringArray()
## Dev (--cards=a,b): level-up hands draw from these card ids only (when any of them is on offer).
var force_cards := PackedStringArray()

## Rarity tier for the `idx`-th card of an offer, rolled from the card RNG (luck grows with run time and the Luck tome).
func _roll_rarity(idx: int, pl: PlayerState) -> int:
	if not force_rarity.is_empty():
		var k := PROGRESSION.rarity_ids.find(force_rarity[mini(idx, force_rarity.size() - 1)])
		if k >= 0:
			return k
	return PROGRESSION.roll_rarity(rng_cards.randf(), run_time() / 60.0, pl.luck)

## Rolls the rarity of an upgrade card and rewrites its numbers and description to match.
## New-spell cards stay common. The card carries its own `mult` / `gain`, so apply_card needs no re-roll.
func _apply_rarity(card: Dictionary, pl: PlayerState, idx: int) -> void:
	card["rarity"] = "common"
	if card["type"] == "spell_new" or card["type"] == "fusion" or card["type"] == "evolution" or card["type"] == "boost":
		return
	var r := _roll_rarity(idx, pl)
	card["rarity"] = PROGRESSION.rarity_ids[r]
	if card["type"] == "stat":
		var sdef := stat_def(card["id"])
		var mult := PROGRESSION.rarity_stat_mult[r]
		if sdef.fixed_rarity != "":   # ability tomes: always their own rarity, never scaled
			mult = 1.0
			card["rarity"] = sdef.fixed_rarity
		card["mult"] = mult
		card["desc"] = sdef.describe(mult, card["level"])
	else:
		var def := spell_def(card["id"])
		var owned := pl.find_spell(card["id"])
		var gain := clampi(PROGRESSION.rarity_spell_levels[r], 1, def.max_level - owned.level)
		card["gain"] = gain
		card["level"] = owned.level + gain
		card["desc"] = def.describe_upgrade(owned.level, owned.level + gain)

## Every card this player could be offered right now. Slots full: only upgrades of owned items.
## Banished ids are gone for the run.
func card_pool(pl: PlayerState) -> Array:
	var pool: Array = []
	var spell_room := pl.spells.size() < PROGRESSION.spell_slots
	var tome_room := pl.tome_ids().size() < PROGRESSION.tome_slots
	for def in PROGRESSION.spell_pool:
		if pl.banished.has(def.id) or not def.enabled:
			continue
		var owned := pl.find_spell(def.id)
		if owned == null:
			if spell_room:
				pool.append({"type": "spell_new", "id": def.id, "name": def.display_name,
					"desc": def.describe_new(), "level": 1, "max_level": def.max_level})
		elif owned.level < def.max_level:
			pool.append({"type": "spell_level", "id": def.id, "name": def.display_name,
				"desc": def.describe_upgrade(owned.level), "level": owned.level + 1,
				"max_level": def.max_level, "augments": owned.augments.duplicate()})
	for extra in [PROGRESSION.fusion_pool, PROGRESSION.evolution_pool]:
		for def in extra:
			var owned := pl.find_spell(def.id)
			if owned != null and owned.level < def.max_level and not pl.banished.has(def.id):
				pool.append({"type": "spell_level", "id": def.id, "name": def.display_name,
					"desc": def.describe_upgrade(owned.level), "level": owned.level + 1, "max_level": def.max_level,
					"augments": owned.augments.duplicate()})
	for def in PROGRESSION.stat_cards:
		if pl.banished.has(def.id):
			continue
		var taken: int = pl.stat_levels.get(def.id, 0)
		if def.excludes != "" and pl.stat_levels.get(def.excludes, 0) > 0:
			continue   # Dash <-> Blink: holding one means the other is never offered
		if taken < def.max_level and (taken > 0 or tome_room):
			var card := {"type": "stat", "id": def.id, "name": def.display_name,
				"desc": def.describe(1.0, taken + 1), "level": taken + 1, "max_level": def.max_level}
			if def.offer_weight != 1.0 and taken == 0:
				card["w"] = def.offer_weight   # only the first pick is a rare offer; levelling an owned tome is normal
			pool.append(card)
	return pool

## Draws `cards_offered` distinct cards for a player using the card RNG. Cards whose id is in `avoid`
## are only used when the pool has too few others (a reroll should show something new).
func make_cards(pl: PlayerState, avoid: Array = []) -> Array:
	var pool := card_pool(pl)
	if not force_cards.is_empty():
		var forced := pool.filter(func(c): return force_cards.has(c["id"]))
		if not forced.is_empty():
			pool = forced
	if not avoid.is_empty():
		var fresh := pool.filter(func(c): return not avoid.has(c["id"]))
		if fresh.size() >= PROGRESSION.cards_offered:
			pool = fresh
	var cards: Array = []
	while cards.size() < PROGRESSION.cards_offered and not pool.is_empty():
		cards.append(pool.pop_at(_draw_index(pool)))
	for i in cards.size():
		_apply_rarity(cards[i], pl, i)
	while cards.size() < PROGRESSION.cards_offered:   # nothing normal left for this slot: an endless basic boost keeps three real choices
		var b := _boost_card(pl, cards)
		if b.is_empty():
			break
		cards.append(b)
	_insert_special_cards(cards, pl, avoid)
	return cards

## A basic boost card the hand does not hold yet (random among the ones this wizard has not banished), or {} when none is left.
func _boost_card(pl: PlayerState, hand: Array) -> Dictionary:
	var held: Array = hand.map(func(c): return c["id"])
	var opts: Array = []
	for k in PROGRESSION.boost_ids.size():
		var cid := BoostDefs.card_id(PROGRESSION.boost_ids[k])
		if not pl.banished.has(cid) and not held.has(cid):
			opts.append(k)
	if opts.is_empty():
		return {}
	var k: int = opts[rng_cards.randi_range(0, opts.size() - 1)]
	var bid: String = PROGRESSION.boost_ids[k]
	var amount: float = PROGRESSION.boost_amounts[k]
	var taken: int = pl.boosts.get(bid, 0)
	return {"type": "boost", "id": BoostDefs.card_id(bid), "stat": bid, "name": BoostDefs.TABLE[bid]["name"], "amount": amount,
		"desc": BoostDefs.describe(bid, amount), "level": taken + 1, "max_level": 0, "rarity": "common"}

## Index of the next card to draw from `pool`. Cards carrying a weight "w" < 1 (rare offers) are proportionally less likely;
## with no such card this is the plain uniform draw (the same single RNG call as before).
func _draw_index(pool: Array) -> int:
	var weighted := false
	for c in pool:
		if c.has("w"):
			weighted = true
			break
	if not weighted:
		return rng_cards.randi_range(0, pool.size() - 1)
	var total := 0.0
	for c in pool:
		total += float(c.get("w", 1.0))
	var roll := rng_cards.randf() * total
	for i in pool.size():
		roll -= float(pool[i].get("w", 1.0))
		if roll < 0.0:
			return i
	return pool.size() - 1

## Dev (--fusion-odds=): no longer used, fusion cards are never rolled (kept so old flags and tests still parse).
var fusion_odds_override := -1.0

func _fusion_card(f: SpellDef) -> Dictionary:
	return {"type": "fusion", "id": f.id, "name": f.display_name, "desc": f.describe_new(), "level": 1,
		"max_level": f.max_level, "parents": Array(f.fusion_parents), "rarity": "common"}

func _evolution_card(e: SpellDef) -> Dictionary:
	return {"type": "evolution", "id": e.id, "name": e.display_name, "desc": e.describe_new(), "level": 1,
		"max_level": e.max_level, "from": e.evolves_from, "tome": e.evolve_tome, "rarity": "common"}

## FUSION and EVOLUTION cards (2026-12-18): an available evolution is always offered (one, random if several), as before: it fills
## a free slot or replaces a random ordinary card. EVERY fusion the wizard qualifies for is shown as an extra card beside the normal
## hand (no roll, no limit), after the evolution; the hand grows to 3 + the number of fusions.
func _insert_special_cards(cards: Array, pl: PlayerState, _avoid: Array) -> void:
	var evos := evolution_options(pl)
	if not evos.is_empty():
		var ec := _evolution_card(evos[rng_cards.randi_range(0, evos.size() - 1)])
		if cards.size() < PROGRESSION.cards_offered:
			cards.append(ec)
		else:
			var k := rng_cards.randi_range(0, cards.size() - 1)
			while cards[k]["type"] == "evolution":
				k = (k + 1) % cards.size()
			cards[k] = ec
	for f in fusion_options(pl):
		cards.append(_fusion_card(f))

# ---- Reroll / skip / banish: act on the pending level-up of `player_id` (network-ready like apply_card).

func _pending_for(player_id: int) -> Dictionary:
	if not players.has(player_id):
		return {}
	return current_levelup(player_id)

## Gold price of this wizard's next bought reroll / banish (used when the free charges are spent): base * (1 + growth) ^ times bought.
func reroll_price(pl: PlayerState) -> int:
	return roundi(PROGRESSION.reroll_buy_cost * pow(1.0 + PROGRESSION.reroll_buy_growth, pl.rerolls_bought))

func banish_price(pl: PlayerState) -> int:
	return roundi(PROGRESSION.banish_buy_cost * pow(1.0 + PROGRESSION.banish_buy_growth, pl.banishes_bought))

## Replaces the hand with fresh cards. Costs a reroll charge, or (none left) gold from the team pool at reroll_price().
func reroll(player_id: int) -> bool:
	if net_client:
		return _forward("reroll", [player_id])
	var head := _pending_for(player_id)
	var pl: PlayerState = players.get(player_id)
	if head.is_empty() or pl == null:
		return false
	var buy: bool = pl.rerolls_left <= 0
	if buy and (PROGRESSION.reroll_buy_cost <= 0 or gold < reroll_price(pl)):
		return false
	var ids: Array = head["cards"].map(func(c): return c["id"])
	var cards := make_cards(pl, ids)
	if cards.is_empty():
		return false
	if buy:
		var price := reroll_price(pl)
		gold -= price
		gold_spent_levelup += price
		pl.rerolls_bought += 1
	else:
		pl.rerolls_left -= 1
	head["cards"] = cards
	cards_changed.emit(player_id, head["level"], cards)
	return true

## Declines this level-up. Costs a skip charge; hands back ProgressionConfig.skip_xp_refund XP.
func skip(player_id: int) -> bool:
	if net_client:
		return _forward("skip", [player_id])
	var head := _pending_for(player_id)
	var pl: PlayerState = players.get(player_id)
	if head.is_empty() or pl.skips_left <= 0:
		return false
	pl.skips_left -= 1
	progress.xp += PROGRESSION.skip_xp_refund
	_resolve(head)
	return true

## Removes the card at `card_index` from this player's pool for the rest of the run, and draws a replacement (a fusion card is
## simply dropped from the hand: fusions are extras). Costs a banish charge, or (none left) gold at banish_price().
func banish(player_id: int, card_index: int) -> bool:
	if net_client:
		return _forward("banish", [player_id, card_index])
	var head := _pending_for(player_id)
	var pl: PlayerState = players.get(player_id)
	if head.is_empty() or pl == null:
		return false
	var buy: bool = pl.banishes_left <= 0
	if buy and (PROGRESSION.banish_buy_cost <= 0 or gold < banish_price(pl)):
		return false
	var cards: Array = head["cards"]
	if card_index < 0 or card_index >= cards.size():
		return false
	if buy:
		var price := banish_price(pl)
		gold -= price
		gold_spent_levelup += price
		pl.banishes_bought += 1
	else:
		pl.banishes_left -= 1
	var gone: Dictionary = cards[card_index]
	pl.banished[gone["id"]] = true
	var in_hand: Array = cards.map(func(c): return c["id"])
	if gone["type"] == "fusion":
		cards.remove_at(card_index)
	else:
		var pool := card_pool(pl).filter(func(c): return not in_hand.has(c["id"]))
		if pool.is_empty():
			var bc := _boost_card(pl, cards)
			if bc.is_empty():
				cards.remove_at(card_index)
			else:
				cards[card_index] = bc
		else:
			var c: Dictionary = pool[_draw_index(pool)]
			_apply_rarity(c, pl, card_index)
			cards[card_index] = c
	if cards.is_empty():
		_resolve(head)
	else:
		cards_changed.emit(player_id, head["level"], cards)
	return true

## One level of a tome for `pl`; `mult` is the rarity multiplier on its amount.
func _apply_stat(pl: PlayerState, def: StatCardDef, mult := 1.0, track := true) -> void:
	if track:
		pl.stat_levels[def.id] = pl.stat_levels.get(def.id, 0) + 1
	var amount: float = def.amount * mult
	match def.id:
		"move_speed": pl.speed_mult += amount
		"max_hp":
			pl.max_hp += amount
			pl.hp += amount
		"magnet": pl.magnet_radius *= 1.0 + amount
		"cooldown": pl.cooldown_mult = maxf(0.4, pl.cooldown_mult * (1.0 - amount))
		"area": pl.area_mult += amount
		"damage": pl.damage_mult += amount
		"duration": pl.duration_mult += amount
		"projectiles":
			if def.step_levels.has(pl.stat_levels[def.id]):
				pl.bonus_projectiles += 1
			else:
				pl.proj_speed_mult += amount
		"crit":
			pl.crit_chance = minf(1.0, pl.crit_chance + amount)
			pl.crit_mult += def.amount2 * mult
		"luck": pl.luck += amount
		"curse": pl.curse += amount
		"xp": pl.xp_mult += amount
		"armor": pl.armor += amount
		"regen": pl.regen_per_sec += amount
		"dash", "blink":   # Space ability; only one of the two can be held (a second one is ignored)
			var other := "blink" if def.id == "dash" else "dash"
			if pl.stat_levels.get(other, 0) > 0:
				pl.stat_levels[def.id] = 0
				return
			var lv := clampi(pl.stat_levels[def.id], 1, 5) - 1
			if def.id == "dash":
				pl.can_dash = true
				pl.ability_cd = DASH_COOLDOWN[lv]
				pl.dash_time = DASH_TIME[lv]
				pl.dash_spd = TOME_DASH_SPEED
			else:
				pl.can_blink = true
				pl.ability_cd = BLINK_COOLDOWN[lv]
				pl.blink_range = BLINK_RANGE[lv]
		"pinwheel": pl.momentum_max += amount
		"alarm_bell": pl.burst_bonus += amount
		"dodge": pl.dodge += amount
	if def.id == "curse":
		waves.curse = curse_level()

## One basic boost (slotless, uncapped except by the global caps: move speed +60% in PlayerState.move_mult).
func _apply_boost(pl: PlayerState, bid: String) -> void:
	var k := PROGRESSION.boost_ids.find(bid)
	if k < 0:
		return
	var amount: float = PROGRESSION.boost_amounts[k]
	pl.boosts[bid] = pl.boosts.get(bid, 0) + 1
	match bid:
		"max_hp":
			pl.max_hp += amount
			pl.hp += amount
		"move_speed": pl.speed_mult += amount
		"damage": pl.damage_mult += amount
		"regen": pl.regen_per_sec += amount
		"magnet": pl.magnet_radius *= 1.0 + amount
		"armor": pl.armor += amount

## Dev / test: gives `pl` `levels` levels of tome `id` at common rarity (no card, no slot check).
func dev_give_tome(pl: PlayerState, id: String, levels := 1) -> void:
	for i in levels:
		_apply_stat(pl, stat_def(id))

## Applies the chosen card of the pending level-up. Returns false if the call
## doesn't match the pending pick (wrong player, bad index). Network-ready:
## a host can feed this from a client's message.
func apply_card(player_id: int, card_index: int) -> bool:
	if net_client:
		return _forward("apply_card", [player_id, card_index])
	var head := current_levelup(player_id)
	if head.is_empty() or not head.has("cards"):
		return false
	var cards: Array = head["cards"]
	if card_index < 0 or card_index >= cards.size():
		return false
	var pl: PlayerState = players[player_id]
	var card: Dictionary = cards[card_index]
	match card["type"]:
		"spell_new":
			if pl.find_spell(card["id"]) == null:
				pl.spells.append(SpellInstance.new(spell_def(card["id"])))
				spell_gained.emit(player_id, pl.pos, card["id"])
		"spell_level":
			var sp := pl.find_spell(card["id"])
			sp.level = mini(sp.level + int(card.get("gain", 1)), spell_def(card["id"]).max_level)
		"stat":
			_apply_stat(pl, stat_def(card["id"]), float(card.get("mult", 1.0)))
		"boost":
			_apply_boost(pl, String(card["stat"]))
		"fusion":
			if not _apply_fusion(pl, spell_def(card["id"])):
				return false
		"evolution":
			if not _apply_evolution(pl, spell_def(card["id"])):
				return false
	_resolve(head)
	return true

## Fusion: both parents are removed and the fused spell joins at level 1 (in the first parent's slot). Frees a slot.
func _apply_fusion(pl: PlayerState, f: SpellDef) -> bool:
	if f == null or not fusion_options(pl).has(f):
		return false
	var a := pl.find_spell(f.fusion_parents[0])
	var b := pl.find_spell(f.fusion_parents[1])
	var at := mini(pl.spells.find(a), pl.spells.find(b))
	var fused := SpellInstance.new(f)
	fused.augments = Augments.carry([a, b], f)   # up to 2 augments survive the merge (the ones the new spell can use)
	pl.spells.erase(a)
	pl.spells.erase(b)
	pl.spells.insert(at, fused)
	pl.echoes.clear()
	pl.aug_echoes.clear()
	pl.stats.fusions += 1
	if not _chest_quiet:
		spell_fused.emit(pl.id, pl.pos, f.id, f.fusion_parents)
	return true

## Evolution: the base spell is replaced in its slot by the evolved form (level 1). No tome is involved.
func _apply_evolution(pl: PlayerState, e: SpellDef) -> bool:
	if e == null or not evolution_options(pl).has(e):
		return false
	var sp := pl.find_spell(e.evolves_from)
	var evolved := SpellInstance.new(e)
	evolved.augments = Augments.carry([sp], e)
	pl.spells[pl.spells.find(sp)] = evolved
	pl.echoes.clear()
	pl.aug_echoes.clear()
	if not pl.stats.evolved.has(e.evolves_from):
		pl.stats.evolved.append(e.evolves_from)
	if not _chest_quiet:
		spell_evolved.emit(pl.id, pl.pos, e.id, e.evolves_from)
	return true


# ---------------------------------------------------------------- Chests

## Items in a chest of `source` ("map" = a bought chest, anything else = an elite chest; ProgressionConfig.chest_*): the weights of the bigger
## chests are lifted by `luck`. `u` in [0, 1) is the roll. One item is the norm: 0 Luck gives about 12 / 3 / 0.7 % for 2 / 3 / 4 items on a
## bought chest (loot and blocking pass, 2026-12-18).
func chest_count_at(source: String, luck: float, u: float) -> int:
	var w := PROGRESSION.chest_map_weights if source == "map" else PROGRESSION.chest_weights
	var total := 0.0
	for i in w.size():
		total += w[i] * (1.0 + luck * PROGRESSION.chest_luck_scale[i])
	var roll := u * total
	for i in w.size():
		roll -= w[i] * (1.0 + luck * PROGRESSION.chest_luck_scale[i])
		if roll < 0.0:
			return PROGRESSION.chest_counts[i]
	return PROGRESSION.chest_counts[0]

## One roll of the chest size from the loot stream. `luck` < 0 = this wizard's own Luck (a shared co-op chest passes the team's best).
func chest_item_count(pl: PlayerState, source := "elite", luck := -1.0) -> int:
	return chest_count_at(source, pl.luck if luck < 0.0 else luck, rng_loot.randf())

## The Luck a shared chest is rolled with: the best Luck on the team (loot is shared, so one wizard who builds Luck lifts everybody's chests).
func chest_team_luck(recipients: Array) -> float:
	var best := 0.0
	for id in recipients:
		var o: PlayerState = players.get(id)
		if o != null:
			best = maxf(best, o.luck)
	return best

## Tier of a chest item: 0 common, 1 rare (an upgrade that maxes a spell), 2 epic (fusion), 3 legendary (evolution). The reel, the card frame
## and the discard payout all read it (index into ProgressionConfig.rarity_ids / chest_discard_gold).
static func chest_item_tier(it: Dictionary) -> int:
	match str(it.get("type", "")):
		"evolution": return 3
		"fusion": return 2
		"spell_level": return 1 if int(it.get("level", 1)) >= int(it.get("max_level", 99)) else 0
	return 0

## Opens a chest for `player_id`: rolls and applies the reward right away, then queues it for the UI like a level-up
## (the sim pauses until close_chest). Returns the items. While the chest is open its items can be rerolled or discarded one by one
## (chest_reroll / chest_discard): each entry keeps a snapshot of the build from before its first roll and replays the rest.
func open_chest(player_id: int, source := "elite", forced_count := -1) -> Array:
	var pl: PlayerState = players.get(player_id)
	if pl == null or not pl.alive:
		return []
	chests_by_source[source] = chests_by_source.get(source, 0) + 1
	var recipients := chest_recipients(player_id)
	var n := forced_count if forced_count > 0 else chest_item_count(pl, source, chest_team_luck(recipients))   # one size for the whole team
	_chest_dedupe_gold = recipients.size() > 1   # a gold item (nothing left to upgrade) is one team pile: paid into the pool once per chest
	_chest_gold_paid = false
	var base := pl.build_snapshot()
	var items := roll_chest(pl, source, n)
	_pending.append({"player_id": player_id, "chest": true, "items": items, "source": source, "sid": _next_sid(), "rev": 0, "base": base,
		"discard_gold": 0})
	if recipients.size() > 1:
		for rid in recipients:
			if rid == player_id:
				continue
			var other: PlayerState = players[rid]
			var obase := other.build_snapshot()
			var other_items := roll_chest(other, source, n)
			_pending.append({"player_id": rid, "chest": true, "items": other_items, "source": source, "sid": _next_sid(), "shared": true,
				"rev": 0, "base": obase, "discard_gold": 0})
		_chest_dedupe_gold = false
		_present_next()
	elif not paused_for_levelup:
		_present_next()
	return items

## Who gets a chest `opener` triggered: the opener alone in solo (or with sharing off), otherwise every wizard still in the run, falling or not.
## The opener's rolls come first, then the others in id order, so the seeded loot stream stays the same on every machine.
func chest_recipients(opener: int) -> Array:
	if players.size() < 2 or not PROGRESSION.coop_share_chests:
		return [opener]
	return _team_ids(opener)

## `first`, then every other wizard who is alive or waiting to drop back in, in id order.
func _team_ids(first: int) -> Array:
	var out: Array = [first]
	var ids := players.keys()
	ids.sort()
	for id in ids:
		var o: PlayerState = players[id]
		if id != first and (o.alive or o.downed):
			out.append(id)
	return out

var _chest_gold_paid := false
var _chest_dedupe_gold := false
var _chest_uid := 0
var _chest_quiet := false   # a chest replay re-applies fusions / evolutions without announcing them again

## Dismisses the chest being shown. Returns false if there isn't one for this player.
func close_chest(player_id: int) -> bool:
	if net_client:
		return _forward("close_chest", [player_id])
	var head := current_chest(player_id)
	if head.is_empty():
		return false
	_resolve(head)
	return true

## Dev stats: rerolls and discards used on chest items this run, and the gold the discards paid.
var chest_rerolls := 0
var chest_discards := 0
var chest_discard_gold_paid := 0

## Rerolls item `index` of the chest `player_id` is looking at: the item is taken back and replaced by another one that fits the build (a
## fusion / evolution by another recipe if one is ready, else an ordinary upgrade; never the same item while another exists). Costs a reroll
## charge, or (none left) gold at reroll_price(), the same pool as the level-up screen. Returns false (nothing spent) when it cannot be done.
func chest_reroll(player_id: int, index: int) -> bool:
	if net_client:
		return _forward("chest_reroll", [player_id, index])
	var head := current_chest(player_id)
	var pl: PlayerState = players.get(player_id)
	if head.is_empty() or pl == null:
		return false
	var items: Array = head["items"]
	if index < 0 or index >= items.size() or items[index]["type"] == "gold":
		return false
	var buy: bool = pl.rerolls_left <= 0
	if buy and (PROGRESSION.reroll_buy_cost <= 0 or gold < reroll_price(pl)):
		return false
	var old: Dictionary = items[index]
	var rev: int = head["rev"]
	_chest_rebuild(head, index, -1)
	var now: Dictionary = head["items"][index]
	if str(now["type"]) == str(old["type"]) and str(now["id"]) == str(old["id"]):   # nothing else could come: keep it, charge nothing
		now["uid"] = old["uid"]
		head["rev"] = rev
		return false
	if buy:
		var price := reroll_price(pl)
		gold -= price
		gold_spent_levelup += price
		pl.rerolls_bought += 1
	else:
		pl.rerolls_left -= 1
	chest_rerolls += 1
	chest_changed.emit(player_id, head["items"], index, "reroll")
	return true

## Throws item `index` away for gold (ProgressionConfig.chest_discard_gold by tier, into the team pool). The rest of the chest is replayed
## without it. A chest emptied this way stays open until the panel closes it. Returns false when there is nothing to discard.
func chest_discard(player_id: int, index: int) -> bool:
	if net_client:
		return _forward("chest_discard", [player_id, index])
	var head := current_chest(player_id)
	if head.is_empty() or not players.has(player_id):
		return false
	var items: Array = head["items"]
	if index < 0 or index >= items.size() or items[index]["type"] == "gold":
		return false
	var tier := clampi(chest_item_tier(items[index]), 0, PROGRESSION.chest_discard_gold.size() - 1)
	var amount: int = PROGRESSION.chest_discard_gold[tier]
	_chest_rebuild(head, -1, index)
	_grant_gold(amount)
	head["discard_gold"] = int(head["discard_gold"]) + amount
	chest_discards += 1
	chest_discard_gold_paid += amount
	chest_changed.emit(player_id, head["items"], index, "discard")
	return true

## Takes the chest's build changes back and plays the item list again: item `replace_idx` is rolled anew, `drop_idx` is left out, the others
## are re-applied in order (an item that no longer fits, e.g. an upgrade of a spell an earlier change removed, is visibly swapped for another one).
func _chest_rebuild(head: Dictionary, replace_idx: int, drop_idx: int) -> void:
	var pl: PlayerState = players[head["player_id"]]
	var old: Array = head["items"]
	pl.restore_build(head["base"])
	var out: Array = []
	for i in old.size():
		if i == drop_idx:
			continue
		var it: Dictionary = old[i]
		var card := {}
		if i == replace_idx:
			card = _reroll_chest_item(pl, out, it, old.slice(i + 1))
		else:
			card = _reapply_chest_item(pl, it)
			if card.is_empty():
				card = _roll_chest_slot(pl, out, [])
				card["swapped"] = true
		out.append(card)
	head["items"] = out
	head["rev"] = int(head["rev"]) + 1

## A replacement for `old` (which is not applied right now): another fusion / evolution while the slot is still among the special ones, else an
## ordinary upgrade that is not `old`.
func _reroll_chest_item(pl: PlayerState, out: Array, old: Dictionary, later: Array = []) -> Dictionary:
	var old_special: bool = old["type"] == "fusion" or old["type"] == "evolution"
	if old_special and out.all(func(c): return c["type"] == "fusion" or c["type"] == "evolution"):
		var alts: Array = []
		for e in evolution_options(pl):
			if e.id != old["id"] and not _holds_fusion_partner(pl, e.evolves_from):
				alts.append(e)
		for f in fusion_options(pl):
			if f.id != old["id"]:
				alts.append(f)
		if not alts.is_empty():
			var d: SpellDef = alts[rng_loot.randi_range(0, alts.size() - 1)]
			if d.fusion_parents.size() == 2 and _apply_fusion(pl, d):
				return _stamp(_fusion_card(d))
			if _apply_evolution(pl, d):
				return _stamp(_evolution_card(d))
	return _roll_chest_slot(pl, out, [old["id"]], later.map(func(c): return c.get("id", "")))   # `later` = items kept after this slot: avoid doubling them when something else fits

## Puts an item that was rolled before back onto the (restored) build. Returns its fresh card (same uid), or {} when it no longer fits.
func _reapply_chest_item(pl: PlayerState, it: Dictionary) -> Dictionary:
	var uid: int = it.get("uid", 0)
	match str(it["type"]):
		"gold":
			return it
		"evolution":
			var e := spell_def(it["id"])
			_chest_quiet = true
			var ok := _apply_evolution(pl, e)
			_chest_quiet = false
			if not ok:
				return {}
			var ec := _evolution_card(e)
			ec["uid"] = uid
			return ec
		"fusion":
			var f := spell_def(it["id"])
			_chest_quiet = true
			var okf := _apply_fusion(pl, f)
			_chest_quiet = false
			if not okf:
				return {}
			var fc := _fusion_card(f)
			fc["uid"] = uid
			return fc
		"spell_level", "stat":
			var want: String = it["type"]
			var pool: Array = card_pool(pl).filter(func(c): return c["type"] == want and c["id"] == it["id"] and (want == "spell_level" or c["level"] > 1))
			if pool.is_empty():
				return {}
			var c: Dictionary = pool[0]
			_apply_chest_card(pl, c)
			c["uid"] = uid
			return c
	return {}

func _stamp(card: Dictionary) -> Dictionary:
	_chest_uid += 1
	card["uid"] = _chest_uid
	return card

## Rolls and applies a chest's rewards. An available evolution (never one of a ready fusion's parents), then fusion, is granted first; the rest are +1 level of
## something the player owns (spells below max, tomes already taken), distinct ids first; with nothing left to upgrade
## the item is gold. Items are card dicts ({type: spell_level | stat | fusion | evolution | gold, uid, ...}). `luck` < 0 = the wizard's own.
func roll_chest(pl: PlayerState, source := "elite", forced_count := -1, luck := -1.0) -> Array:
	var n := forced_count if forced_count > 0 else chest_item_count(pl, source, luck)
	var items: Array = []
	var fuses := fusion_options(pl)
	var evos := evolution_options(pl)
	# A chest never evolves a spell that is half of a fusion the wizard holds both parents of (the evolution would eat the pair); the
	# evolution card at level-up is still offered. 2026-12-18 pacing pass.
	evos = evos.filter(func(e): return not _holds_fusion_partner(pl, e.evolves_from))
	if not evos.is_empty() and items.size() < n:
		var e: SpellDef = evos[rng_loot.randi_range(0, evos.size() - 1)]
		if _apply_evolution(pl, e):
			items.append(_stamp(_evolution_card(e)))
			fuses = fusion_options(pl)
	if not fuses.is_empty() and items.size() < n:
		var f: SpellDef = fuses[rng_loot.randi_range(0, fuses.size() - 1)]
		if _apply_fusion(pl, f):
			items.append(_stamp(_fusion_card(f)))
	while items.size() < n:
		items.append(_roll_chest_slot(pl, items, []))
	return items

## One ordinary chest item for `pl`, applied: +1 level of a spell below max or of a tome already held (curse excluded), a different id than the
## items so far when there is one, and not an id in `avoid` when there is another. Gold when nothing is left to upgrade.
func _roll_chest_slot(pl: PlayerState, items: Array, avoid: Array, also_avoid: Array = []) -> Dictionary:
	var pool: Array = card_pool(pl).filter(func(c): return c["type"] == "spell_level" \
		or (c["type"] == "stat" and c["level"] > 1 and c["id"] != "curse"))
	var chosen: Array = items.map(func(c): return c.get("id", ""))
	var fresh := pool.filter(func(c): return not chosen.has(c["id"]))
	if not fresh.is_empty():
		pool = fresh
	if not avoid.is_empty():
		var other := pool.filter(func(c): return not avoid.has(c["id"]) and not also_avoid.has(c["id"]))
		if other.is_empty():
			other = pool.filter(func(c): return not avoid.has(c["id"]))
		if not other.is_empty():
			pool = other
	if pool.is_empty():
		var amount := roundi(PROGRESSION.chest_gold_fallback * (1.0 + curse_level()))
		if not (_chest_dedupe_gold and _chest_gold_paid):
			gold += amount
			gold_earned += amount
		_chest_gold_paid = true
		return _stamp({"type": "gold", "id": "gold", "name": "Gold", "desc": "+%d gold" % amount, "amount": amount,
			"level": 1, "max_level": 1, "rarity": "common"})
	var c: Dictionary = pool[rng_loot.randi_range(0, pool.size() - 1)]
	_apply_chest_card(pl, c)
	return _stamp(c)

## Applies one ordinary chest card to the build and tags its rarity (an upgrade that maxes the spell is rare).
func _apply_chest_card(pl: PlayerState, c: Dictionary) -> void:
	if c["type"] == "spell_level":
		var sp := pl.find_spell(c["id"])
		sp.level = mini(sp.level + 1, spell_def(c["id"]).max_level)
	else:
		_apply_stat(pl, stat_def(c["id"]), 1.0)
	c["rarity"] = PROGRESSION.rarity_ids[clampi(chest_item_tier(c), 0, PROGRESSION.rarity_ids.size() - 1)]

## True when `base_id` is one parent of a fusion recipe whose other parent the wizard also holds (at any level).
func _holds_fusion_partner(pl: PlayerState, base_id: String) -> bool:
	for sp in pl.spells:
		if sp.def.id != base_id and fusion_for(base_id, sp.def.id) != null:
			return true
	return false

func _on_chest_bought(index: int, player_id: int, cost: int) -> void:
	gold -= cost
	chest_bought.emit(chests.pos[index], cost)
	open_chest(player_id, "map")

# ---------------------------------------------------------------- Second wind

## EnemyManager.on_lethal: a hit that would kill a player is answered by their revive core (one per player per run;
## in co-op this is per player until networking decides a team rule). Back at 50% HP, 2 s invulnerable, and a nova
## that damages, stuns and shoves away everything around them. Returns true if the player was saved.
func _second_wind(pl: PlayerState) -> bool:
	if pl.second_wind_left <= 0:
		return false
	var pc := PROGRESSION
	# The free base core is used first (50%); the extra cores of the meta Revive upgrade follow at their own share.
	var hp_share: float = pl.meta_revive_hp if pl.meta_revives > 0 and pl.second_wind_left <= pl.meta_revives else pc.second_wind_hp
	pl.second_wind_left -= 1
	pl.hp = pl.max_hp * hp_share
	pl.wind_invuln = pc.second_wind_invuln
	pl.hurt_cd = maxf(pl.hurt_cd, pc.second_wind_invuln)
	enemies.knockback(pl.pos, pc.second_wind_radius, pc.second_wind_knockback)
	enemies.blast(pl.pos, pc.second_wind_radius, pc.second_wind_damage, pl.id, "second_wind",
		EnemyManager.FX_STUN, pc.second_wind_stun)
	second_wind.emit(pl.id, pl.pos)
	return true

# ---------------------------------------------------------------- Shrines, objectives and augments (phase 5)

const AUGMENT_FALLBACK_GOLD := 100   # an objective reward when no spell can take an augment
const CHAMPION_CHEST_ITEMS := 5      # altar champion chest: always 5 items (an available evolution / fusion comes first)
const CURSE_GOLD := 150              # curse shrine: the gold reward (before the curse bonus)
const CURSE_CHEST_ODDS := 0.5        # curse shrine: chance the reward is a 3-item chest instead of gold
const CURSE_CHEST_ITEMS := 3
## Charge shrine buffs: permanent run bonuses, each rolled for rarity (x1 / 1.5 / 2 / 3 like tomes). They do not take a tome slot.
## `amount` is the common value; `text` is the card line for it.
const SHRINE_BUFFS := [
	{"id": "damage", "amount": 0.08, "unit": "%", "text": "damage"},
	{"id": "area", "amount": 0.10, "unit": "%", "text": "area"},
	{"id": "armor", "amount": 1.0, "unit": "", "text": "armor"},
	{"id": "crit", "amount": 0.05, "unit": "%", "text": "crit chance"},
	{"id": "move_speed", "amount": 0.10, "unit": "%", "text": "move speed"},
	{"id": "magnet", "amount": 0.15, "unit": "%", "text": "pickup range"},
]

func _grant_gold(amount: int) -> void:
	gold += amount
	gold_earned += amount

func _on_shrine_charged(index: int, player_id: int) -> void:
	shrine_charged.emit(index, shrines.pos[index], player_id)
	var pl: PlayerState = players.get(player_id)
	if pl:
		pl.shrines_used += 1
	var recipients: Array = _team_ids(player_id) if players.size() > 1 and PROGRESSION.coop_share_shrines else [player_id]
	for rid in recipients:   # co-op: every wizard picks their own blessing (own cards, own rarity rolls)
		_pending.append({"player_id": rid, "pick": "shrine", "sid": _next_sid()})
	_present_next()

## Curse shrine: +1 curse stack for the run (the Curse tome's amount on the player's curse stat: tougher, faster and more
## numerous enemies, richer XP and gold) and an immediate reward: a free 3-item chest, or a pile of gold.
func _on_shrine_cursed(index: int, player_id: int) -> void:
	var pl: PlayerState = players.get(player_id)
	if pl == null:
		return
	add_curse_stack(pl)
	var reward := "chest" if rng_obj.randf() < CURSE_CHEST_ODDS else "gold"
	curse_shrine_taken.emit(index, shrines.pos[index], player_id, reward)
	if reward == "chest":
		open_chest(player_id, "map", CURSE_CHEST_ITEMS)
	else:
		_grant_gold(roundi(CURSE_GOLD * (1.0 + curse_level())))

const CURSE_SHRINE_STACK := 0.1   # one curse shrine = +0.10 curse (it used to be the Curse tome's amount; the tome's levels got smaller on 2026-12-18, the shrine did not)
func add_curse_stack(pl: PlayerState) -> void:
	pl.curse += CURSE_SHRINE_STACK
	pl.curse_stacks += 1
	waves.curse = curse_level()

func _on_objective_succeeded(kind: int, pos: Vector2) -> void:
	objective_succeeded.emit(kind, pos)
	for id in players:
		if players[id].alive or players[id].downed:
			_pending.append({"player_id": id, "pick": "augment", "sid": _next_sid()})
	if not paused_for_levelup:
		_present_next()

func _make_pick_cards(kind: String, pl: PlayerState) -> Array:
	return _make_shrine_cards(pl) if kind == "shrine" else make_augment_cards(pl)

## Three distinct shrine buffs, each with its own rarity roll.
func _make_shrine_cards(pl: PlayerState) -> Array:
	var pool: Array = SHRINE_BUFFS.duplicate()
	var cards: Array = []
	while cards.size() < 3 and not pool.is_empty():
		var b: Dictionary = pool.pop_at(rng_obj.randi_range(0, pool.size() - 1))
		var r := PROGRESSION.roll_rarity(rng_obj.randf(), run_time() / 60.0, pl.luck)
		var mult: float = PROGRESSION.rarity_stat_mult[r]
		var amt: float = b["amount"] * mult
		var val := ("+%d%%" % roundi(amt * 100.0)) if b["unit"] == "%" else ("+%d" % roundi(amt) if is_equal_approx(amt, roundf(amt)) else "+%.1f" % amt)
		cards.append({"type": "stat", "id": b["id"], "name": stat_def(b["id"]).display_name, "desc": "%s %s" % [val, b["text"]],
			"level": 1, "max_level": 1, "rarity": PROGRESSION.rarity_ids[r], "mult": mult, "amount": amt, "shrine": true})
	return cards

## Offers for an objective reward: up to 3 (augment, spell) pairs from this player's spells, preferring different
## augments on different spells. Empty if every spell is full or nothing applies.
func make_augment_cards(pl: PlayerState) -> Array:
	var pool: Array = []
	for sp in pl.spells:
		for id in Augments.options(sp):
			pool.append([sp, id])
	for i in range(pool.size() - 1, 0, -1):   # seeded shuffle
		var j := rng_obj.randi_range(0, i)
		var t = pool[i]
		pool[i] = pool[j]
		pool[j] = t
	var cards: Array = []
	var ids := {}
	var spells_used := {}
	for tier in 3:
		for e in pool:
			if cards.size() >= 3:
				break
			var sp: SpellInstance = e[0]
			var id: String = e[1]
			if cards.any(func(c): return c["id"] == id and c["spell_id"] == sp.def.id):
				continue
			if tier == 0 and (ids.has(id) or spells_used.has(sp.def.id)):
				continue
			if tier == 1 and ids.has(id):
				continue
			ids[id] = true
			spells_used[sp.def.id] = true
			cards.append({"type": "augment", "id": id, "spell_id": sp.def.id, "spell_name": sp.def.display_name,
				"name": Augments.name_of(id), "desc": "For %s\n%s" % [sp.def.display_name, Augments.describe(id)],
				"level": sp.augments.size() + 1, "max_level": Augments.MAX_PER_SPELL, "rarity": "common",
				"augments": sp.augments.duplicate()})
	return cards

## Takes card `card_index` of the pending shrine / augment pick. Returns false if there is no such pick for this player.
func pick_card(player_id: int, card_index: int) -> bool:
	if net_client:
		return _forward("pick_card", [player_id, card_index])
	var head := current_pick(player_id)
	if head.is_empty() or not head.has("cards"):
		return false
	var cards: Array = head["cards"]
	if card_index < 0 or card_index >= cards.size():
		return false
	var pl: PlayerState = players.get(player_id)
	var card: Dictionary = cards[card_index]
	if pl != null:
		if head["pick"] == "shrine":
			apply_shrine_buff(pl, card)
		else:
			add_augment(pl, card["spell_id"], card["id"])
	for k in _pending.size():
		if is_same(_pending[k], head):
			_pending.remove_at(k)
			break
	pick_taken.emit(player_id, head["pick"], card)
	_present_next()
	return true

## Applies a shrine buff card to a player (permanent for the run, no tome slot).
func apply_shrine_buff(pl: PlayerState, card: Dictionary) -> void:
	var a: float = card.get("amount", 0.0)
	match card["id"]:
		"damage": pl.damage_mult += a
		"area": pl.area_mult += a
		"armor": pl.armor += a
		"crit": pl.crit_chance = minf(1.0, pl.crit_chance + a)
		"move_speed": pl.speed_mult += a
		"magnet": pl.magnet_radius *= 1.0 + a

## Puts augment `aug_id` on the player's spell `spell_id`. False if the spell is missing, full, already has it, or it
## doesn't apply to that spell.
func add_augment(pl: PlayerState, spell_id: String, aug_id: String) -> bool:
	var sp := pl.find_spell(spell_id)
	if sp == null or sp.augments.size() >= Augments.MAX_PER_SPELL or sp.augments.has(aug_id) or not Augments.applies(sp.def, aug_id):
		return false
	sp.augments.append(aug_id)
	augment_added.emit(pl.id, spell_id, aug_id)
	return true

## Dev: queue an augment reward for player `id` right now (--objective-reward, tests).
func queue_augment_pick(id: int) -> void:
	_pending.append({"player_id": id, "pick": "augment", "sid": _next_sid()})
	if not paused_for_levelup:
		_present_next()

## Dev: queue a shrine buff pick for player `id` right now.
func queue_shrine_pick(id: int) -> void:
	_pending.append({"player_id": id, "pick": "shrine", "sid": _next_sid()})
	if not paused_for_levelup:
		_present_next()

# ---------------------------------------------------------------- Co-op (M2): downed / revive, leaving, net hooks

func _forward(method: String, args: Array) -> bool:
	if net_forward.is_valid():
		net_forward.call(method, args)
	return true

## EnemyManager.on_lethal: the revive core first (per player), then in co-op the player goes down instead of dying.
## Solo: exactly the old second-wind rule.
func _on_lethal(pl: PlayerState) -> bool:
	if _second_wind(pl):
		return true
	if players.size() > 1:
		return _go_down(pl)
	return false

## Co-op death: one life is spent at once and the wizard lies down; a teammate has to fill the revive circle (see _tick_lives).
## With the pool empty there is no way back: the wizard dies and the run ends for everyone.
func _go_down(pl: PlayerState) -> bool:
	pl.hp = 0.0
	pl.alive = false
	pl.dash_time_left = 0.0
	pl.moving = false
	if lives <= 0:
		_defeat_pending = true
		return false
	lives -= 1
	pl.downed = true
	pl.bleed_left = 0.0   # (counts the seconds to the landing once the circle is full)
	pl.drop_sent = false
	pl.revive_progress = 0.0
	player_downed.emit(pl.id, pl.pos)
	lives_changed.emit(lives, -1)
	return true

## Wizards standing in `pl`'s revive circle: alive, on the ground (not still falling in) and not themselves down.
func revive_helpers(pl: PlayerState) -> int:
	var r: float = PlayerState.CONFIG.coop_revive_radius
	var n := 0
	for id in players:
		var o: PlayerState = players[id]
		if o != pl and o.alive and o.drop_left <= 0.0 and o.pos.distance_squared_to(pl.pos) <= r * r:
			n += 1
	return n

## Seconds a full bar takes with `helpers` wizards in the circle (PlayerConfig.coop_revive_secs, the last entry for more).
func revive_secs(helpers: int) -> float:
	var t = PlayerState.CONFIG.coop_revive_secs   # (untyped: the analyzer folds a const resource's array property to null)
	if t == null or t.size() == 0:
		return 3.0
	return maxf(0.1, float(t[clampi(helpers - 1, 0, t.size() - 1)]))

## Shared life pool regain, and the downed wizards: helpers in the circle fill the bar (faster with more of them), it drains slowly
## when the circle is empty; a full bar starts the fall (landing marker, then the sky drop on the same spot with the slam).
func _tick_lives() -> void:
	var cfg := PlayerState.CONFIG
	if lives < cfg.coop_lives:
		lives_timer += tick_dt
		if lives_timer >= cfg.coop_life_regen_s:
			lives_timer = 0.0
			lives += 1
			lives_changed.emit(lives, 1)
	else:
		lives_timer = 0.0
	for id in players:
		var pl: PlayerState = players[id]
		if not pl.downed:
			continue
		if pl.bleed_left > 0.0:   # the bar is full: the wizard is falling in
			pl.bleed_left -= tick_dt
			pl.drop_left = maxf(pl.bleed_left, 0.0)
			if pl.bleed_left <= 0.0:
				_respawn(pl)
			continue
		var helpers := revive_helpers(pl)
		if helpers > 0:
			pl.revive_progress = minf(1.0, pl.revive_progress + tick_dt / revive_secs(helpers))
			if pl.revive_progress >= 1.0:
				pl.bleed_left = cfg.coop_revive_drop_wait
				pl.drop_left = pl.bleed_left
				pl.drop_sent = true
				player_drop.emit(id, pl.pos, pl.drop_left)
		elif pl.revive_progress > 0.0:
			pl.revive_progress = maxf(0.0, pl.revive_progress - cfg.coop_revive_drain_per_s * tick_dt)

## The landing of a revived wizard, on the spot of the revive circle: full HP, a short invulnerability, the landing slam.
func _respawn(pl: PlayerState) -> void:
	var inv: float = PlayerState.CONFIG.coop_respawn_invuln
	pl.downed = false
	pl.alive = true
	pl.drop_left = 0.0
	pl.revive_progress = 0.0
	pl.bleed_left = 0.0
	pl.hp = pl.max_hp
	pl.wind_invuln = inv
	pl.hurt_cd = maxf(pl.hurt_cd, inv)
	pl.stats.killed_by_type = -1
	pl.stats.died_at = -1.0
	_land(pl)
	player_revived.emit(pl.id, pl.pos)
	if _first_entry(pl.id).get("held", false):   # rewards that arrived while this wizard was down are answered now
		_present_next()

## A player leaves the run for good (network disconnect after the grace period). Their stats stay for the scoreboard
## and anything they still had to answer is dropped.
func remove_player(id: int) -> void:
	var pl: PlayerState = players.get(id)
	if pl == null:
		return
	departed[id] = {"wizard": pl.wizard_id, "stats": pl.stats}
	players.erase(id)
	_commands.erase(id)
	enemies.owners.erase(id)
	player_joins.erase(id)
	pick_highlight.erase(id)
	var keep: Array = []
	for e in _pending:
		if e["player_id"] != id:
			keep.append(e)
	var changed := keep.size() != _pending.size()
	_pending = keep
	player_removed.emit(id)
	if changed:
		_present_next()

## Auto-answers `player_id`'s head (co-op pick timeout, or a player who left): the highlighted card, or closes the chest.
func auto_resolve(player_id: int) -> bool:
	var h := head_for(player_id)
	if h.is_empty():
		return false
	if h.has("chest"):
		return close_chest(player_id)
	var n: int = h.get("cards", []).size()
	var idx: int = clampi(pick_highlight.get(player_id, 0), 0, maxi(n - 1, 0))
	if h.has("pick"):
		return pick_card(player_id, idx)
	return apply_card(player_id, idx)
