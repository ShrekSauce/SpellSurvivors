class_name VfxDirector
extends Node
## Presentation side of the sim's one-frame events: listens to Sim's event signals (bolt_cast,
## projectile_hit, nova_cast, enemy_died, ...) and plays the matching Vfx library effects. It reads
## nothing else from the sim, so a client can feed it events replicated from the host instead.
## Heavy-traffic effects (deaths, hits) are throttled so a 18:00 horde doesn't flood the particle pools.

const POOF_RATE := 16.0            # death poofs per second (token bucket), so a horde wipe doesn't bury the wizard
const POOF_BURST := 6.0
const MAX_FRAME_FX := 14           # hit / muzzle effects per frame
const BUSY := 150                  # above this many live pooled effects, cosmetic ones are skipped

var _poof_tokens := POOF_BURST
var _fx := 0

func _ready() -> void:
	Sim.bolt_cast.connect(_on_bolt_cast)
	Sim.projectile_hit.connect(_on_projectile_hit)
	Sim.orbit_hit.connect(_on_orbit_hit)
	Sim.nova_cast.connect(_on_nova_cast)
	Sim.fireball_cast.connect(_on_fireball_cast)
	Sim.fireball_land.connect(_on_fireball_land)
	Sim.chain_arc.connect(_on_chain_arc)
	Sim.thorn_cast.connect(_on_thorn_cast)
	Sim.thorn_spike.connect(_on_thorn_spike)
	Sim.echo_cast.connect(_on_echo_cast)
	Sim.beam_cast.connect(_on_beam_cast)
	Sim.glaive_cast.connect(_on_glaive_cast)
	Sim.glaive_hit.connect(_on_glaive_hit)
	Sim.burn_spread.connect(_on_burn_spread)
	Sim.enemy_died.connect(_on_enemy_died)
	Sim.xp_collected.connect(_on_xp_collected)
	Sim.player_leveled.connect(_on_player_leveled)
	Sim.player_dash.connect(_on_player_dash)
	Sim.player_dash_end.connect(_on_player_dash_end)
	Sim.player_blink.connect(_on_player_blink)
	Sim.player_dodged.connect(_on_player_dodged)
	Sim.enemy_proj_hit.connect(_on_enemy_proj_hit)
	Sim.spell_gained.connect(_on_spell_gained)
	Sim.landing_slam.connect(_on_landing_slam)
	Sim.fx_event.connect(_on_fx_event)
	Sim.spell_fused.connect(_on_spell_fused)
	Sim.spell_evolved.connect(_on_spell_evolved)
	Sim.gold_collected.connect(_on_gold_collected)
	Sim.pickup_collected.connect(_on_pickup_collected)
	Sim.bomb_blast.connect(_on_bomb_blast)
	Sim.chest_opened.connect(_on_chest_opened)
	Sim.chest_bought.connect(_on_chest_bought)
	Sim.second_wind.connect(_on_second_wind)
	Sim.hazard_fired.connect(_on_hazard_fired)
	Sim.rock_spawned.connect(_on_rock_spawned)
	Sim.shield_popped.connect(_on_shield_popped)
	Sim.boss_phase.connect(_on_boss_phase)
	Sim.boss_defeated.connect(_on_boss_defeated)

func _process(delta: float) -> void:
	# Crowd factor for the library: 0 up to 100 enemies on screen, 1 from 400 (see VfxLibrary.crowd).
	Vfx.crowd = clampf((float(Sim.enemies.count) - 100.0) / 300.0, 0.0, 1.0)
	_poof_tokens = minf(POOF_BURST, _poof_tokens + POOF_RATE * delta)
	_fx = 0

func _color(spell_id: String, fallback: Color) -> Color:
	var d := Sim.spell_def(spell_id)
	return d.color if d else fallback

func _cheap() -> bool:
	_fx += 1
	return _fx > MAX_FRAME_FX or Vfx.active_count() > BUSY

func _on_bolt_cast(pos: Vector2, dir: Vector2, spell_id: String, level: int) -> void:
	if _cheap():
		return
	Vfx.play("bolt_muzzle", pos + dir * 0.6, {"dir": dir, "color": _color(spell_id, Vfx.COL_BOLT),
		"level": level, "height": 1.0, "size": 0.55})

func _on_projectile_hit(pos: Vector2, spell_id: String, level: int) -> void:
	if _cheap():
		return
	Vfx.play("bolt_hit", pos, {"color": _color(spell_id, Vfx.COL_BOLT), "level": level, "height": 1.0, "size": 0.5})

func _on_orbit_hit(pos: Vector2, spell_id: String, level: int) -> void:
	if _cheap():
		return
	Vfx.play("orbit_hit", pos, {"color": _color(spell_id, Vfx.COL_ORBIT), "level": level, "height": 1.0})

func _on_nova_cast(pos: Vector2, radius: float, spell_id: String, level: int) -> void:
	Vfx.play("nova_cast", pos, {"radius": radius, "color": _color(spell_id, Vfx.COL_NOVA), "level": level})

func _on_fireball_cast(pos: Vector2, dir: Vector2, spell_id: String, level: int) -> void:
	Vfx.play("bolt_muzzle", pos + dir * 0.6, {"dir": dir, "color": _color(spell_id, Vfx.COL_FIRE),
		"level": level, "height": 1.0, "size": 0.7})

## Impact: blast + the burning pool for its whole life (both scale with the blast radius).
func _on_fireball_land(pos: Vector2, radius: float, _pool_time: float, spell_id: String, level: int) -> void:
	var col := _color(spell_id, Vfx.COL_FIRE)
	Vfx.play("fire_blast", pos, {"radius": radius, "color": col, "level": level})
	Vfx.play("fire_pool", pos, {"radius": radius, "color": col})

## One lightning link plus a small spark where it lands. Beams come from a fixed pool; sparks are throttled.
func _on_chain_arc(from: Vector2, to: Vector2, spell_id: String, level: int) -> void:
	var col := _color(spell_id, Vfx.COL_SHOCK)
	Vfx.play_beam(from, to, {"color": col, "intensity": 1.0 + 0.1 * (level - 1)})
	if _cheap():
		return
	Vfx.play("hit_tick", to, {"color": col, "height": 0.9})

func _on_thorn_cast(pos: Vector2, dir: Vector2, spell_id: String, level: int) -> void:
	if _cheap():
		return
	Vfx.play("bolt_muzzle", pos + dir * 0.6, {"dir": dir, "color": _color(spell_id, Vfx.COL_THORN),
		"level": level, "height": 0.4, "size": 0.5})

func _on_thorn_spike(pos: Vector2, radius: float, spell_id: String, level: int) -> void:
	if Vfx.active_count() > BUSY:
		return
	Vfx.play("thorn_spike", pos, {"color": _color(spell_id, Vfx.COL_THORN), "size": radius / 0.75 * (1.0 + 0.05 * level)})

## Beam: the ray itself is drawn by SpellRenderer from the live beam; this adds the muzzle flare and a cast flash
## at the far end.
func _on_beam_cast(pos: Vector2, dir: Vector2, length: float, _width: float, _duration: float, spell_id: String, level: int) -> void:
	var col := _color(spell_id, Color(0.95, 0.55, 1.0))
	Vfx.play("bolt_muzzle", pos + dir * 0.8, {"dir": dir, "color": col, "level": level, "height": 1.0, "size": 0.9})
	if not _cheap():
		Vfx.play("hit_tick", pos + dir * length, {"color": col, "height": 1.0})

func _on_glaive_cast(pos: Vector2, dir: Vector2, spell_id: String, level: int) -> void:
	if _cheap():
		return
	Vfx.play("bolt_muzzle", pos + dir * 0.6, {"dir": dir, "color": _color(spell_id, Color(0.88, 0.93, 1.0)),
		"level": level, "height": 1.0, "size": 0.6})

func _on_glaive_hit(pos: Vector2, spell_id: String, level: int) -> void:
	if _cheap():
		return
	Vfx.play("bolt_hit", pos, {"color": _color(spell_id, Color(0.88, 0.93, 1.0)), "level": level, "height": 1.0, "size": 0.45})

func _on_echo_cast(pos: Vector2) -> void:
	Vfx.play("orbit_seed", pos, {"color": Vfx.COL_ORBIT, "size": 1.2})

func _on_burn_spread(from: Vector2, to: Vector2) -> void:
	Vfx.play_beam(from, to, {"color": Vfx.COL_FIRE, "dur": 0.3, "height": 0.8})

func _on_enemy_died(pos: Vector2, type_id: int, is_elite: bool) -> void:
	if _poof_tokens < 1.0 or Vfx.active_count() > BUSY * 2:
		return
	_poof_tokens -= 1.0
	var d := Sim.enemies.defs[type_id]
	var size := clampf(d.scale, 0.7, 1.4) * (1.5 if is_elite else 1.0)
	Vfx.play("death_poof", pos, {"size": size * 0.6, "intensity": 0.7})

func _on_xp_collected(pos: Vector2, _amount: int, big: bool) -> void:
	if Vfx.active_count() > BUSY:
		return
	Vfx.play("xp_pickup", pos, {"size": 1.3 if big else 0.9})

func _on_player_leveled(_player_id: int, pos: Vector2) -> void:
	Vfx.play("level_up", pos)

func _on_player_dash(_player_id: int, pos: Vector2, dir: Vector2) -> void:
	Vfx.play("dash_burst", pos, {"dir": dir})

func _on_player_dash_end(_player_id: int, pos: Vector2) -> void:
	Vfx.play("dash_land", pos)

func _on_player_blink(_player_id: int, from: Vector2, to: Vector2) -> void:
	Vfx.play("blink_out", from)
	Vfx.play("blink_in", to)

func _on_player_dodged(_player_id: int, pos: Vector2) -> void:
	Vfx.play("dodge_puff", pos)

func _on_enemy_proj_hit(pos: Vector2) -> void:
	Vfx.play("enemy_orb_burst", pos, {"hostile": true})

func _on_spell_gained(_player_id: int, pos: Vector2, spell_id: String) -> void:
	if spell_id == "orbit":
		Vfx.play("orbit_seed", pos, {"color": _color(spell_id, Vfx.COL_ORBIT)})

func _on_landing_slam(pos: Vector2, radius: float) -> void:
	Vfx.play("landing_slam", pos, {"radius": radius * 1.1})   # the debris / dust layer; DropFx adds the shockwave, flash and camera punch

## Effects of fused / evolved spells (SpellSystem.fx_event). Zones last `time` seconds; most are tinted with the spell's colour.
func _on_fx_event(fx: String, pos: Vector2, _dir: Vector2, size: float, time: float, spell_id: String, level: int) -> void:
	var col := _color(spell_id, Color.WHITE)
	match fx:
		"zone_bush":   # Seed Shot: a thorn bush takes root (spikes burst up, then a green patch lingers)
			if Vfx.active_count() > BUSY:
				return
			Vfx.play("zone_pool", pos, {"color": col, "radius": size, "dur": time})
			Vfx.play("thorn_spike", pos, {"color": col, "size": size / 0.75})
		"zone_fire":   # Sun Wheel: the burning patch a shard leaves behind
			if Vfx.active_count() > BUSY:
				return
			Vfx.play("fire_pool", pos, {"color": Vfx.COL_FIRE, "radius": size})
		"shatter":   # Shatter Shot: a small frost nova where the bolt hit
			if Vfx.active_count() > BUSY:
				return
			Vfx.play("nova_cast", pos, {"radius": size, "color": col, "level": level})
		"thorn_ring":   # Bramble Guard: a ring of thorns bursts around the wizard
			Vfx.play("nova_cast", pos, {"radius": size, "color": col, "level": level})
			if not _cheap():
				for k in 8:
					Vfx.play("thorn_spike", pos + Vector2.from_angle(k * TAU / 8.0) * size * 0.8, {"color": col, "size": 1.2})
		"zone_mist", "zone_frost", "zone_ice":
			if Vfx.active_count() > BUSY:
				return
			Vfx.play("zone_pool", pos, {"color": col, "radius": size, "dur": time})
		"vine_fire":
			if Vfx.active_count() > BUSY:
				return
			Vfx.play("fire_pool", pos, {"color": Vfx.COL_FIRE, "radius": size})
		"strike":
			Vfx.play("strike", pos, {"color": col})
		"star":
			Vfx.play("fire_blast", pos, {"color": col, "radius": size, "level": level, "intensity": 0.8})
		"shock":
			Vfx.play("fire_blast", pos, {"color": col, "radius": size, "intensity": 0.8})
		"storm_pop":
			if _cheap():
				return
			Vfx.play("bolt_hit", pos, {"color": col, "level": level, "height": 1.0, "size": 1.3})
		"eclipse":
			Vfx.play("nova_cast", pos, {"radius": size, "color": col, "level": level})
		"choir_pulse":
			Vfx.play("nova_cast", pos, {"radius": size, "color": col, "level": 1})
		_:
			if fx.begins_with("kit_"):
				_kit_fx(fx.substr(4), pos, _dir, size, time, spell_id, col, level)

## Composed fusions (SpellKit payloads): "kit_<look>" events. A look ending in "_b" is tinted with the second parent's colour, so a
## fusion's payload reads as the other spell's contribution. Shapes reuse the library effects; nothing here is spell specific.
func _kit_fx(look: String, pos: Vector2, dir: Vector2, size: float, time: float, spell_id: String, col: Color, level: int) -> void:
	if look.ends_with("_b"):
		look = look.trim_suffix("_b")
		col = _alt_color(spell_id, col)
	match look:
		"burst":
			if _cheap():
				return
			Vfx.play("bolt_hit", pos, {"color": col, "level": level, "height": 0.8, "size": clampf(size * 0.8, 0.4, 2.5)})
		"nova":
			if Vfx.active_count() > BUSY:
				return
			Vfx.play("nova_cast", pos, {"radius": size, "color": col, "level": level})
		"fire", "ember":
			if Vfx.active_count() > BUSY:
				return
			Vfx.play("fire_blast", pos, {"radius": size, "color": col, "level": level, "intensity": 0.7 if look == "ember" else 1.0})
		"bomb":
			Vfx.play("fire_blast", pos, {"radius": size * 0.6, "color": col, "level": 3, "intensity": 1.1})
			Vfx.play("nova_cast", pos, {"radius": size, "color": col.lightened(0.2), "level": 2})
		"spark":
			if _cheap():
				return
			Vfx.play("bolt_hit", pos, {"color": col, "level": level, "height": 1.0, "size": 1.1})
			Vfx.play("hit_tick", pos, {"color": Color.WHITE, "height": 1.0})
		"thorn":
			if Vfx.active_count() > BUSY:
				return
			Vfx.play("thorn_spike", pos, {"color": col, "size": size / 0.75})
		"pull":
			Vfx.play("nova_cast", pos, {"radius": size, "color": col.darkened(0.2), "level": 1})
		"ray":
			pass   # drawn by SpellFx (a lingering straight ray)
		_:
			if _look_plugins().has(look):   # scenes/kit_looks/<batch>.gd: new looks without editing this file
				if not _cheap():
					_look_plugins()[look].play(look, pos, dir, size, time, col, level)
			elif not _cheap():
				Vfx.play("bolt_hit", pos, {"color": col, "level": level, "height": 0.8, "size": 0.8})

const LOOK_DIR := "res://scenes/kit_looks"
var _looks = null   # look name -> plug-in instance (scenes/kit_looks/*.gd: const LOOKS := [...]; func play(look, pos, dir, size, time, col, level))
func _look_plugins() -> Dictionary:
	if _looks == null:
		_looks = {}
		var files: Array = Array(ResourceLoader.list_directory(LOOK_DIR)).filter(func(f): return String(f).ends_with(".gd"))
		files.sort()
		for f in files:
			var pi = load(LOOK_DIR + "/" + f).new()
			for l in pi.LOOKS:
				_looks[l] = pi
	return _looks

var _alts := {}
## The second parent's colour of a fusion (the base spell's for an evolution): the tint of "_b" looks and kit child shots.
func _alt_color(spell_id: String, fallback: Color) -> Color:
	if not _alts.has(spell_id):
		var d := Sim.spell_def(spell_id)
		var other: SpellDef = null
		if d and d.fusion_parents.size() == 2:
			other = Sim.spell_def(d.fusion_parents[1])
		elif d and d.evolves_from != "":
			other = Sim.spell_def(d.evolves_from)
		_alts[spell_id] = other.color if other else fallback
	return _alts[spell_id]

## FUSED!: a big gold burst in the result spell's colour (the HUD adds the banner).
func _on_spell_fused(_pid: int, pos: Vector2, result_id: String, _parents: PackedStringArray) -> void:
	Vfx.play("fused_burst", pos, {"color": _color(result_id, Color(1.0, 0.82, 0.25)).lerp(Color(1.0, 0.82, 0.25), 0.5)})

func _on_spell_evolved(_pid: int, pos: Vector2, _result_id: String, _from: String) -> void:
	Vfx.play("evolve_burst", pos, {"color": Color.WHITE})

const GOLD := Color(1.0, 0.82, 0.25)

func _on_gold_collected(pos: Vector2, amount: int) -> void:
	if Vfx.active_count() > BUSY:
		return
	Vfx.play("xp_pickup", pos, {"color": GOLD, "size": 0.9 if amount < 3 else 1.4, "height": 0.6})

## Power pickups: a burst in the pickup's colour; bomb and freeze add a big ground ring, magnet a wide pull ring.
func _on_pickup_collected(kind: String, pos: Vector2, player_id: int) -> void:
	var pl: PlayerState = Sim.players.get(player_id)
	var at := pl.pos if pl else pos
	match kind:
		"food":
			Vfx.play("xp_pickup", at, {"color": Color(1.0, 0.4, 0.5), "size": 2.4, "height": 1.0})
			Vfx.play("level_up", at, {"color": Color(1.0, 0.45, 0.55), "size": 0.6})
		"magnet":
			Vfx.play("xp_pickup", at, {"color": Color(0.5, 0.65, 1.0), "size": 2.4, "height": 1.0})
			Vfx.play("nova_cast", at, {"radius": 9.0, "color": Color(0.5, 0.65, 1.0), "level": 1})
		"freeze":
			Vfx.play("nova_cast", at, {"radius": 14.0, "color": Color(0.6, 0.92, 1.0), "level": 3})
			Vfx.play("xp_pickup", at, {"color": Color(0.6, 0.92, 1.0), "size": 2.4, "height": 1.0})
		"bomb":
			Vfx.play("xp_pickup", at, {"color": Color(1.0, 0.6, 0.2), "size": 2.4, "height": 1.0})

func _on_bomb_blast(pos: Vector2, radius: float) -> void:
	Vfx.play("fire_blast", pos, {"radius": radius * 0.5, "color": Color(1.0, 0.55, 0.2), "level": 3})
	Vfx.play("nova_cast", pos, {"radius": radius * 0.6, "color": Color(1.0, 0.6, 0.25), "level": 3})

func _on_chest_opened(player_id: int, _items: Array, _source: String) -> void:
	var pl: PlayerState = Sim.players.get(player_id)
	if pl:
		Vfx.play("fused_burst", pl.pos, {"color": GOLD})

func _on_chest_bought(pos: Vector2, _cost: int) -> void:
	Vfx.play("xp_pickup", pos, {"color": GOLD, "size": 2.2, "height": 0.9})

func _on_second_wind(_player_id: int, pos: Vector2) -> void:
	Vfx.play("nova_cast", pos, {"radius": 10.0, "color": Color(0.6, 0.95, 1.0), "level": 2})
	Vfx.play("level_up", pos, {"color": Color(0.7, 0.97, 1.0), "size": 1.2})
	Vfx.play("evolve_burst", pos, {"color": Color.WHITE})

# ---- Enemy hazards (phase 4): all warm. HazardManager draws the telegraphs; these are the bursts. ----

const HOSTILE := [Color("FF5235"), Color("E040C8"), Color("FF8A2A"), Color("FF2A38")]   # by HazardManager.Style

func _on_hazard_fired(kind: int, pos: Vector2, radius: float, style: int, dir: Vector2, length: float) -> void:
	var col: Color = HOSTILE[clampi(style, 0, 3)]
	if kind == HazardManager.Kind.LINE:
		Vfx.play_beam(pos, pos + dir * length, {"color": col, "dur": 0.35, "height": 0.8, "intensity": 1.6})
		Vfx.play("bolt_muzzle", pos + dir * 0.8, {"dir": dir, "color": col, "level": 3, "height": 0.8, "size": 1.0})
		return
	if Vfx.active_count() > BUSY * 2:
		return
	Vfx.play("fire_blast", pos, {"radius": radius, "color": col, "level": 2, "hostile": true})
	if radius >= 2.0 and Vfx.active_count() < BUSY:
		Vfx.play("death_poof", pos, {"size": radius * 0.5, "intensity": 0.8, "hostile": true})

func _on_rock_spawned(pos: Vector2, _radius: float) -> void:
	if Vfx.active_count() > BUSY:
		return
	Vfx.play("death_poof", pos, {"size": 1.3, "intensity": 0.6, "hostile": true})

func _on_shield_popped(pos: Vector2) -> void:
	Vfx.play("nova_cast", pos, {"radius": 2.6, "color": Color("FFB347"), "level": 2})
	Vfx.play("hit_tick", pos, {"color": Color("FFD27A"), "height": 1.0})

func _on_boss_phase(_phase: int, pos: Vector2) -> void:
	Vfx.play("nova_cast", pos, {"radius": 11.0, "color": Color("FF4A2A"), "level": 4})
	Vfx.play("fire_blast", pos, {"radius": 4.0, "color": Color("FF2A38"), "level": 3})

func _on_boss_defeated(pos: Vector2) -> void:
	Vfx.play("fused_burst", pos, {"color": Color("FFD27A")})
	Vfx.play("nova_cast", pos, {"radius": 14.0, "color": Color("FFB347"), "level": 4})
