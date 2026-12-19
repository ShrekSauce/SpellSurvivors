extends RefCounted
## Checks for the eight base spells added 2026-12-18 (Tentacle Slap, Garlic, Trail, Delayed Blasts, Mega Bomb, Traps, Ricochet,
## Time Bomb) and the Wisp -> Traps swap. Run from kit_test (`await NewSpellsTest.new().run(self)`), or alone with
## `godot --headless --path . res://tests/kit_test.tscn -- --newspellsonly`. `t` is the kit_test node (its _check / _setup / _spawn).

const IDS := ["tentacle_slap", "garlic", "trail", "delayed_blasts", "mega_bomb", "traps", "ricochet", "time_bomb"]

var t: Node
var _fx: Array = []
var _cb: Callable

func _begin_log() -> void:
	_fx = []
	_cb = func(n, p, d, s, tm, sid, lv): _fx.append([n, p, d, s, tm, sid, lv])
	Sim.fx_event.connect(_cb)

func _end_log() -> void:
	if Sim.fx_event.is_connected(_cb):
		Sim.fx_event.disconnect(_cb)

func _named(n: String) -> Array:
	return _fx.filter(func(e): return e[0] == n)

func _sim(ticks: int) -> void:
	for i in ticks:
		Sim._physics_process(0.0)

var _hp0 := {}   # enemy index -> hp at spawn

## An enemy that stands still (stunned for good) with lots of HP.
func _dummy(at: Vector2, hp_mult := 100000.0) -> int:
	var i: int = t._spawn(at, 0, hp_mult)
	Sim.enemies.stun_t[i] = 100000.0
	_hp0[i] = Sim.enemies.hp[i]
	return i

## A walking enemy with lots of HP.
func _foe(at: Vector2) -> int:
	var i: int = t._spawn(at, 0, 100000.0)
	_hp0[i] = Sim.enemies.hp[i]
	return i

func _setup(spell_id: String, level := 1) -> PlayerState:
	var p: PlayerState = t._setup("clover", [])
	p.spells.clear()
	var sp := SpellInstance.new(Sim.spell_def(spell_id))
	sp.level = level
	sp.cd_left = 0.0   # no first-cast delay: tests fire on the first tick
	p.spells.append(sp)
	Sim.spells.clear_pending()
	return p

func run(node: Node) -> void:
	t = node
	_pool_checks()
	await _tentacle()
	await _garlic()
	await _trail()
	await _blasts()
	await _mega_bomb()
	await _traps()
	await _ricochet()
	await _time_bomb()
	_no_recipe_checks()
	_wisp_and_saves()
	_augment_rules()

# ---------------------------------------------------------------------------------------- pool, offers

func _pool_checks() -> void:
	var pool_ids: Array = Sim.PROGRESSION.spell_pool.map(func(d): return d.id)
	t._check(pool_ids.size() == 16, "pool: 16 base spells (%d)" % pool_ids.size())
	for id in IDS:
		var d := Sim.spell_def(id)
		t._check(d != null and d.icon != null and pool_ids.has(id) and d.max_level == 8, "%s: in the pool with an icon and 8 levels" % id)
	t._check(not pool_ids.has("wisp_familiar"), "pool: Wisp Familiar is gone")
	var p: PlayerState = t._setup("orbit", [])
	var seen := {}
	for k in 60:
		for c in Sim.make_cards(p):
			seen[c["id"]] = true
	t._check(not seen.has("wisp_familiar"), "offers: Wisp Familiar is never offered (60 hands)")
	var new_seen := 0
	for id in IDS:
		if seen.has(id):
			new_seen += 1
	t._check(new_seen >= 7, "offers: the new spells show up in level-up hands (%d of 8 seen in 60 hands; Time Bomb off = 7)" % new_seen)

# ---------------------------------------------------------------------------------------- Tentacle Slap

func _tentacle() -> void:
	var d := Sim.spell_def("tentacle_slap")
	var counts: Array = []
	for lv in range(1, 9):
		var p := _setup("tentacle_slap", lv)
		counts.append(SpellSystem.count_for(p.spells[0], p))
	t._check(counts == [1, 2, 3, 4, 5, 6, 7, 8], "tentacle: one more tentacle per level %s" % str(counts))
	t._check(d.radius_at(8) > d.radius_at(1) * 1.8 and d.radius_at(8) < SpellSystem.SLAP_MAX_ARC * 1.5, "tentacle: the arc widens (%.2f -> %.2f rad)" % [d.radius_at(1), d.radius_at(8)])
	# Level 3, four foes ahead: three slaps, one event each, the foes take damage and are shoved.
	var p := _setup("tentacle_slap", 3)
	var foes: Array = []
	for k in 4:
		foes.append(_foe(p.pos + Vector2(-1.4 + k * 0.9, -2.4)))
	var behind: int = _dummy(p.pos + Vector2(0, 3.3))   # farther than the nearest three foes, so no tentacle picks it
	var d0: float = Sim.enemies.pos[foes[0]].distance_to(p.pos)
	_begin_log()
	_sim(30)
	_end_log()
	t._check(_named("tentacle").size() == 3, "tentacle: level 3 raises 3 tentacles in one slap (%d events)" % _named("tentacle").size())
	_sim(30)
	var hit := 0
	for i in foes:
		if Sim.enemies.hp[i] < _hp0[i] - 0.5:
			hit += 1
	t._check(hit >= 3, "tentacle: the slaps hurt the crowd (%d of 4 hit)" % hit)
	t._check(Sim.enemies.pos[foes[0]].distance_to(p.pos) > d0 - 1.6, "tentacle: the foe is shoved (one capped push per knockback cooldown, then it walks back in: not drawn closer by more than its walk) (%.2f -> %.2f)" % [d0, Sim.enemies.pos[foes[0]].distance_to(p.pos)])
	t._check(Sim.enemies.hp[behind] >= _hp0[behind] - 0.01, "tentacle: a foe behind the wizard is outside the arc")
	t._check(p.stats.damage_by_spell.get("tentacle_slap", 0.0) > 0.0, "tentacle: damage is credited to the spell (stats overlay)")
	# No foe in reach: nothing fires and the cooldown stays ready.
	p = _setup("tentacle_slap", 4)
	_dummy(p.pos + Vector2(0, -12))
	_begin_log()
	_sim(20)
	_end_log()
	t._check(_named("tentacle").is_empty() and p.spells[0].cd_left == 0.0, "tentacle: nothing slaps with no foe in reach, the cooldown waits")

# ---------------------------------------------------------------------------------------- Garlic

func _garlic() -> void:
	var p := _setup("garlic", 1)
	var inside: int = _dummy(p.pos + Vector2(1.6, 0))
	var outside: int = _dummy(p.pos + Vector2(5.5, 0))
	_begin_log()
	_sim(80)
	_end_log()
	var em := Sim.enemies
	t._check(em.hp[inside] < _hp0[inside] - 5.0, "garlic: a foe inside the ring is hurt every tick (%.0f hp lost)" % (_hp0[inside] - em.hp[inside]))
	t._check(em.hp[outside] >= _hp0[outside] - 0.01, "garlic: a foe outside the ring is untouched")
	t._check(not _named("garlic_tick").is_empty(), "garlic: ticks come as events for the ward pulse and the hum (%d)" % _named("garlic_tick").size())
	var r1 := SpellSystem.radius_for(p.spells[0], p)
	var p8 := _setup("garlic", 8)
	t._check(SpellSystem.radius_for(p8.spells[0], p8) > r1 * 1.5, "garlic: the ring widens with levels (%.1f -> %.1f)" % [r1, SpellSystem.radius_for(p8.spells[0], p8)])
	t._check(SpellSystem.count_for(p8.spells[0], p8) > SpellSystem.count_for(p.spells[0], p), "garlic: more runes at higher levels")
	var ep: PlayerState = _setup("garlic", 1)
	ep.area_mult = 1.5
	t._check(SpellSystem.radius_for(ep.spells[0], ep) > r1 * 1.4, "garlic: the Area tome widens the ring")
	# A dead wizard's ward does nothing.
	ep.alive = false
	var far: int = _dummy(ep.pos + Vector2(1.0, 0))
	_sim(60)
	t._check(Sim.enemies.hp[far] >= _hp0[far] - 0.01, "garlic: no ward without a living wizard")

# ---------------------------------------------------------------------------------------- Trail

func _trail() -> void:
	var p := _setup("trail", 1)
	var sp := p.spells[0]
	_begin_log()
	_sim(90)
	t._check(sp.items.is_empty() and _named("trail_seg").is_empty(), "trail: standing still leaves nothing")
	var start: Vector2 = p.pos
	for i in 90:
		Sim.submit_input(0, InputCommand.make(Vector2.RIGHT))
		Sim._physics_process(0.0)
	var walked: float = p.pos.distance_to(start)
	Sim.submit_input(0, InputCommand.make(Vector2.ZERO))
	_sim(2)
	_end_log()
	var segs := _named("trail_seg").size()
	var want := int(walked / Sim.spell_def("trail").range * 0.7)
	t._check(segs >= maxi(want, 3), "trail: walking drops patches along the way (%d for %.1f u walked, spacing %.1f)" % [segs, walked, Sim.spell_def("trail").range])
	t._check(sp.items.size() > 0 and sp.items.size() <= segs, "trail: the patches are kept for a while (%d alive)" % sp.items.size())
	# A foe standing on the path is hurt, one off the path is not.
	var on_path: int = _dummy(p.pos + Vector2(-3.0, 0))
	var off_path: int = _dummy(p.pos + Vector2(-3.0, 4.0))
	_sim(40)
	var em := Sim.enemies
	t._check(em.hp[on_path] < _hp0[on_path] - 1.0, "trail: a foe standing in the trail is burned (%.0f lost)" % (_hp0[on_path] - em.hp[on_path]))
	t._check(em.hp[off_path] >= _hp0[off_path] - 0.01, "trail: a foe beside the trail is not")
	# Patches end: after the duration with the wizard standing still nothing is left.
	_sim(int((Sim.spell_def("trail").duration + 1.0) * 60.0))
	t._check(sp.items.is_empty(), "trail: patches burn out after their duration")
	t._check(Sim.spell_def("trail").duration_at(8) > Sim.spell_def("trail").duration_at(1) * 2.0, "trail: higher levels last longer (%.1fs -> %.1fs)" % [Sim.spell_def("trail").duration_at(1), Sim.spell_def("trail").duration_at(8)])
	var pd := _setup("trail", 1)
	pd.duration_mult = 2.0
	pd.moving = true
	_sim(1)
	for i in 60:
		Sim.submit_input(0, InputCommand.make(Vector2.RIGHT))
		Sim._physics_process(0.0)
	var life: float = pd.spells[0].items[0][1] if not pd.spells[0].items.is_empty() else 0.0
	t._check(life > Sim.spell_def("trail").duration * 1.5, "trail: the Duration tome stretches the patches (%.1fs left on the oldest)" % life)

# ---------------------------------------------------------------------------------------- Delayed Blasts

func _blasts() -> void:
	var d := Sim.spell_def("delayed_blasts")
	var p := _setup("delayed_blasts", 1)
	var a: int = _dummy(p.pos + Vector2(2, -5))
	var b: int = _dummy(p.pos + Vector2(-5, -4))
	var c: int = _dummy(p.pos + Vector2(8, -2))
	_begin_log()
	_sim(36)   # cast at 0.5 s; look at 0.1 s after it
	var marks := _named("mark")
	var em := Sim.enemies
	t._check(marks.size() == 3, "blasts: level 1 marks 3 spots (%d)" % marks.size())
	t._check(em.hp[a] >= _hp0[a] - 0.01, "blasts: nothing explodes before the fuse")
	var fuse: float = marks[0][4] if not marks.is_empty() else 0.0
	t._check(absf(fuse - d.duration) < 0.01, "blasts: the mark telegraphs for the fuse time (%.2fs)" % fuse)
	var on_enemy := not marks.is_empty() and (marks[0][1] as Vector2).distance_to(em.pos[a]) < 0.5
	t._check(on_enemy, "blasts: the mark sits under a foe")
	_sim(int((d.duration + 0.6) * 60.0))
	_end_log()
	t._check(em.hp[a] < _hp0[a] - 5.0 and em.hp[b] < _hp0[b] - 5.0, "blasts: after the fuse each marked foe is hit (%.0f / %.0f lost)" % [_hp0[a] - em.hp[a], _hp0[b] - em.hp[b]])
	t._check(_named("mark_pop").size() >= 3, "blasts: a pop event per mark (%d)" % _named("mark_pop").size())
	var counts: Array = []
	for lv in [1, 4, 7, 8]:
		var pp := _setup("delayed_blasts", lv)
		counts.append(SpellSystem.count_for(pp.spells[0], pp))
	t._check(counts == [3, 4, 5, 6], "blasts: more marks at higher levels %s" % str(counts))

# ---------------------------------------------------------------------------------------- Mega Bomb

func _mega_bomb() -> void:
	var d := Sim.spell_def("mega_bomb")
	var p := _setup("mega_bomb", 1)
	var big := p.pos + Vector2(-5, -6)
	var small := p.pos + Vector2(6, -5)
	for k in 10:
		_dummy(big + Vector2.from_angle(k * 0.7) * (0.4 + 0.12 * k))
	var lone: int = _dummy(small)
	_begin_log()
	_sim(40)
	var throws := _named("bomb_throw")
	t._check(throws.size() == 1, "mega bomb: one bomb (%d)" % throws.size())
	if not throws.is_empty():
		var target: Vector2 = (throws[0][1] as Vector2) + (throws[0][2] as Vector2)
		t._check(target.distance_to(big) < 2.5 and target.distance_to(small) > 5.0, "mega bomb: it is thrown at the biggest crowd (lands %.1f from it)" % target.distance_to(big))
		t._check(throws[0][4] >= SpellSystem.BOMB_MIN_FLIGHT - 0.01, "mega bomb: a slow lob (%.2fs)" % throws[0][4])
	var em := Sim.enemies
	t._check(em.hp[lone] >= _hp0[lone] - 0.01, "mega bomb: nothing is hit while it is in the air")
	_sim(130)
	_end_log()
	var hurt := 0
	for i in em.count:
		if em.hp[i] < _hp0[i] - 50.0:
			hurt += 1
	t._check(hurt >= 8, "mega bomb: the whole crowd takes a heavy hit (%d foes hurt)" % hurt)
	t._check(not _named("bomb_blast").is_empty(), "mega bomb: a blast event")
	t._check(d.cooldown >= 8.0, "mega bomb: long cooldown (%.0fs)" % d.cooldown)
	var pd := _setup("mega_bomb", 8)
	t._check(d.damage_at(8) > d.damage_at(1) * 4.0, "mega bomb: damage grows hard with level (%.0f -> %.0f)" % [d.damage_at(1), d.damage_at(8)])
	t._check(pd.spells[0].cd_left <= 0.6, "mega bomb: the first bomb comes quickly")

# ---------------------------------------------------------------------------------------- Traps

func _traps() -> void:
	var d := Sim.spell_def("traps")
	var p := _setup("traps", 1)
	_begin_log()
	# standing still drops one trap, then waits (no stack)
	_sim(300)
	var still_traps := Sim.spells.traps.size()
	t._check(still_traps == 1, "traps: standing still drops one trap and does not stack more (%d)" % still_traps)
	# walking drops more
	for i in 240:
		Sim.submit_input(0, InputCommand.make(Vector2.RIGHT))
		Sim._physics_process(0.0)
	t._check(Sim.spells.traps.size() >= 3, "traps: walking drops a trail of traps (%d lying around)" % Sim.spells.traps.size())
	_end_log()
	# arm and trigger
	p = _setup("traps", 1)
	_sim(2)
	var trap := Sim.spells.traps[0] if not Sim.spells.traps.is_empty() else null
	t._check(trap != null, "traps: the first trap is dropped at once")
	if trap == null:
		return
	var foe: int = _dummy(trap.pos + Vector2(0.2, 0.0))
	_sim(20)   # 0.33 s: not armed yet
	t._check(Sim.spells.traps.has(trap) and Sim.enemies.hp[foe] >= _hp0[foe] - 0.01, "traps: an unarmed trap does not burst")
	_begin_log()
	_sim(30)   # armed (0.6 s) and the foe is standing on it
	_end_log()
	t._check(not Sim.spells.traps.has(trap) and not _named("trap_burst").is_empty(), "traps: once armed it bursts under the foe")
	t._check(Sim.enemies.hp[foe] < _hp0[foe] - 10.0, "traps: the burst hurts (%.0f lost)" % (_hp0[foe] - Sim.enemies.hp[foe]))
	t._check(Sim.enemies.root_t[foe] > 0.0, "traps: and roots (%.1fs)" % Sim.enemies.root_t[foe])
	t._check(d.pool_time > 0.0, "traps: it arms first (%.1fs)" % d.pool_time)
	# a trap far from every foe stays; it ends after its life
	p = _setup("traps", 1)
	_sim(2)
	var lonely := Sim.spells.traps[0]
	lonely.left = 0.2
	_sim(30)
	t._check(not Sim.spells.traps.has(lonely), "traps: an unused trap eventually fades")

# ---------------------------------------------------------------------------------------- Ricochet

func _ricochet() -> void:
	var d := Sim.spell_def("ricochet")
	var p := _setup("ricochet", 1)
	p.cooldown_mult = 100.0   # one shot only: the cooldown after the first cast outlasts the test
	# a ring of stationary foes 3 u apart: the shot hops between them
	var ids: Array = []
	for k in 8:
		ids.append(_dummy(p.pos + Vector2(2.0, -4.0) + Vector2.from_angle(k * TAU / 8.0) * 2.8, 100000.0))
	var hits: Array = []
	var cb := func(pos, sid, lv): hits.append(pos)
	Sim.projectile_hit.connect(cb)
	var bounces: Array = []
	var cb2 := func(n, pos, dir, s, tm, sid, lv): if n == "bounce": bounces.append(pos)
	Sim.fx_event.connect(cb2)
	_sim(110)   # one shot, well inside the cooldown
	Sim.projectile_hit.disconnect(cb)
	Sim.fx_event.disconnect(cb2)
	t._check(hits.size() == d.pierce_at(1) + 1, "ricochet: level 1 hits %d foes in a row (%d hits)" % [d.pierce_at(1) + 1, hits.size()])
	t._check(bounces.size() == d.pierce_at(1), "ricochet: %d bounces (%d events)" % [d.pierce_at(1), bounces.size()])
	var distinct := {}
	for h in hits:
		distinct[Vector2(snappedf(h.x, 0.5), snappedf(h.y, 0.5))] = true
	t._check(distinct.size() >= 3, "ricochet: it hops to different foes (%d spots)" % distinct.size())
	t._check(d.pierce_at(8) > d.pierce_at(1) + 2, "ricochet: more bounces at max level (%d -> %d)" % [d.pierce_at(1), d.pierce_at(8)])
	# a lone foe: one hit, the shot ends
	p = _setup("ricochet", 1)
	p.cooldown_mult = 100.0
	_dummy(p.pos + Vector2(0, -4))
	hits.clear()
	Sim.projectile_hit.connect(cb)
	_sim(100)
	Sim.projectile_hit.disconnect(cb)
	t._check(hits.size() == 1, "ricochet: with nothing to hop to the shot ends after one hit (%d)" % hits.size())

# ---------------------------------------------------------------------------------------- Time Bomb

func _time_bomb() -> void:
	var d := Sim.spell_def("time_bomb")
	var p := _setup("time_bomb", 1)
	var carrier: int = _dummy(p.pos + Vector2(0, -5))
	var near: int = _dummy(p.pos + Vector2(1.0, -5))
	var far: int = _dummy(p.pos + Vector2(7.0, -9))
	_begin_log()
	_sim(40)
	var sticks := _named("timebomb_stick")
	t._check(sticks.size() == 1, "time bomb: one bomb sticks to a foe (%d)" % sticks.size())
	t._check(not sticks.is_empty() and absf(sticks[0][4] - d.duration) < 0.01, "time bomb: a %.1fs fuse" % d.duration)
	var em := Sim.enemies
	t._check(em.hp[near] >= _hp0[near] - 0.01, "time bomb: nothing happens during the countdown")
	var cd_left: float = Sim.spells.time_bombs[0].left if not Sim.spells.time_bombs.is_empty() else -1.0
	t._check(cd_left > 0.9 and cd_left < d.duration, "time bomb: the countdown runs (%.2fs left)" % cd_left)
	_sim(int((d.duration + 0.4) * 60.0))
	_end_log()
	t._check(not _named("timebomb_pop").is_empty(), "time bomb: it explodes when the fuse runs out")
	t._check(em.hp[carrier] < _hp0[carrier] - 5.0 and em.hp[near] < _hp0[near] - 5.0, "time bomb: the blast hits the carrier and its neighbour")
	t._check(em.hp[far] >= _hp0[far] - 0.01, "time bomb: a distant foe is spared")
	# the one-flag switch
	d.enabled = false
	var seen := false
	var po: PlayerState = t._setup("orbit", [])
	for k in 40:
		for c in Sim.make_cards(po):
			seen = seen or c["id"] == "time_bomb"
	d.enabled = true
	t._check(not seen, "time bomb: enabled = false takes it out of every hand")

# ---------------------------------------------------------------------------------------- no recipe, Wisp, saves, augments

func _no_recipe_checks() -> void:
	for id in IDS:
		var p := _setup(id, 8)
		if id == "traps":   # the one new spell with a (provisional) evolution
			t._check(not Sim.evolution_options(p).is_empty(), "traps at max level: the provisional evolution is on offer")
			continue
		t._check(Sim.fusion_options(p).is_empty() and Sim.evolution_options(p).is_empty() and not Sim.recipe_hints(p).has(id),
			"%s at max level: no fusion, no evolution, no recipe glow" % id)
	# a max-level spell with no recipe and a full hand: ordinary cards only, no crash
	var p := _setup("ricochet", 8)
	for k in 20:
		for c in Sim.make_cards(p):
			if c["type"] == "fusion" or c["type"] == "evolution":
				t._check(false, "ricochet at max: a fusion / evolution card appeared")
				return
	t._check(true, "ricochet at max: 20 hands without a fusion or evolution card")

func _wisp_and_saves() -> void:
	t._check(Sim.spell_def("wisp_familiar") == Sim.spell_def("traps"), "saves: the old id wisp_familiar loads as Traps")
	t._check(Sim.spell_def("wisp_choir") == Sim.spell_def("rune_minefield") and Sim.spell_def("ember_sprites") == Sim.spell_def("cinder_mines"),
		"saves: wisp_choir / ember_sprites map to the remade Traps evolution / fusion")
	t._check(Sim.fusion_for("traps", "fireball") == Sim.spell_def("cinder_mines") and Sim.evolution_for("traps") == Sim.spell_def("rune_minefield"),
		"traps: the provisional fusion (with Fireball) and evolution exist")
	t._check(Sim.fusion_for("wisp_familiar", "fireball") == null, "wisp: no fusion recipe uses it any more")
	# Grimoire file with the old ids
	var old_path := Grimoire.path
	Grimoire.path = "user://grimoire_newspells_test.json"
	var f := FileAccess.open(Grimoire.path, FileAccess.WRITE)
	f.store_string(JSON.stringify({"version": 1, "discovered": ["wisp_choir", "ember_sprites", "storm_lord", "no_such_thing"]}))
	f.close()
	Grimoire.load_file()
	t._check(Grimoire.is_discovered("rune_minefield") and Grimoire.is_discovered("cinder_mines") and Grimoire.is_discovered("storm_lord"),
		"saves: an old Grimoire file keeps its finds (wisp ones carry over to the remade recipes)")
	Grimoire.clear(true)
	Grimoire.path = old_path
	Grimoire.clear()
	# a net player-detail with an old spell id still decodes (Traps)
	var pl := PlayerState.new()
	NetCodec.apply_detail(pl, {"spells": [["wisp_familiar", 3, []]]})
	t._check(pl.spells.size() == 1 and pl.spells[0].def.id == "traps" and pl.spells[0].level == 3, "saves: a loadout holding wisp_familiar loads as Traps")
	# Rune Minefield chain reaction
	var p := _setup("rune_minefield", 1)
	_sim(2)
	var n0 := Sim.spells.traps.size()
	t._check(n0 == 3, "rune minefield: three traps at a time (%d)" % n0)
	var tp: SpellSystem.Trap = Sim.spells.traps[0]
	_sim(40)
	_begin_log()
	var foe: int = _dummy(tp.pos)
	_sim(90)
	_end_log()
	t._check(_named("trap_burst").size() >= 3, "rune minefield: one burst sets off the neighbouring traps (%d bursts)" % _named("trap_burst").size())
	# Cinder Mines burn
	p = _setup("cinder_mines", 1)
	_sim(2)
	var c: SpellSystem.Trap = Sim.spells.traps[0]
	var burned: int = _dummy(c.pos)
	_sim(80)
	t._check(Sim.enemies.burn_t[burned] > 0.0 or Sim.enemies.hp[burned] < _hp0[burned] - 10.0, "cinder mines: the burst burns")

func _augment_rules() -> void:
	var garlic := Sim.spell_def("garlic")
	var trail := Sim.spell_def("trail")
	var ric := Sim.spell_def("ricochet")
	t._check(not Augments.applies(garlic, "echo") and not Augments.applies(trail, "echo"), "augments: Echo is not offered for the always-on Garlic / Trail")
	t._check(not Augments.applies(garlic, "extra") and not Augments.applies(trail, "extra"), "augments: Extra is not offered for Garlic / Trail (no count)")
	t._check(Augments.applies(garlic, "rapid") and Augments.applies(garlic, "bigger") and Augments.applies(trail, "bigger"), "augments: Rapid and Bigger fit Garlic and Trail")
	t._check(Augments.applies(ric, "split") and Augments.applies(ric, "homing") and Augments.applies(ric, "pierce"), "augments: Ricochet takes the projectile augments")
	# Bigger widens the ring; Rapid ticks faster
	var p := _setup("garlic", 1)
	var r0 := SpellSystem.radius_for(p.spells[0], p)
	p.spells[0].augments.append("bigger")
	t._check(SpellSystem.radius_for(p.spells[0], p) > r0 * 1.25, "augments: Bigger widens the Garlic ring")
	# Pierce adds bounces to a Ricochet
	p = _setup("ricochet", 1)
	p.cooldown_mult = 100.0
	var ids: Array = []
	for k in 8:
		ids.append(_dummy(p.pos + Vector2(2.0, -4.0) + Vector2.from_angle(k * TAU / 8.0) * 2.8))
	p.spells[0].augments.append("pierce")
	var hits := [0]
	var cb := func(pos, sid, lv): hits[0] += 1
	Sim.projectile_hit.connect(cb)
	_sim(110)
	Sim.projectile_hit.disconnect(cb)
	t._check(hits[0] == Sim.spell_def("ricochet").pierce_at(1) + Augments.PIERCE_BONUS + 1, "augments: Piercing adds %d bounces to Ricochet (%d hits)" % [Augments.PIERCE_BONUS, hits[0]])
