class_name SpellRenderer
extends Node3D
## Draws persistent spell visuals from sim state: projectiles (one bolt-shader MultiMesh) and the orbit
## shards with their trails (small node pools from the Vfx library). One-shot effects (muzzle flash, hits,
## nova ring) are not drawn here: VfxDirector plays them from the sim's events. Reads only.

const SHARD_HEIGHT := 1.0
const TRAIL_ARC := 1.0
const TRAIL_WIDTH := 0.16
const LOB_ARC := 3.2     # peak extra height of a lobbed fireball
const SKY_HEIGHT := 14.0 # start height of a falling meteor / star
const LOB_SIZE := 0.95   # bolt-shader size of a fireball (a player bolt is ~0.4)

var _bolts: MultiMeshInstance3D
var _bolt_cap := 0
var _buf := PackedFloat32Array()
var _colors := {}      # spell id -> Color
var _orbits := {}      # "player:spell" -> OrbitSet
var _rays: Array[MeshInstance3D] = []     # Spirit Beam pool (one node per live beam)
var _wisp_nodes: Array[Node3D] = []       # Wisp Familiar pool
var _glaive_nodes: Array[Node3D] = []     # Moon Glaive pool
var _glaive_colors: Array[Color] = []     # colour each pooled glaive node was built with
const WISP_SIZE := 0.45

class OrbitSet extends RefCounted:
	var root: Node3D
	var shards: Array[Node3D] = []
	var trails: Array[MeshInstance3D] = []
	var ring: MeshInstance3D
	var count := 0
	var level := 0
	var dist := 0.0
	var seen := true

func _ready() -> void:
	_bolt_cap = 256
	_bolts = Vfx.make_bolt_multimesh(_bolt_cap)
	add_child(_bolts)
	_buf.resize(_bolt_cap * Vfx.MM_STRIDE)

func _process(_delta: float) -> void:
	var f := Sim.interp_fraction()
	_draw_projectiles(f)
	_draw_orbits(f)
	_draw_beams()
	_draw_glaives(f)
	_draw_wisps(f)

func _color_of(spell_id: String) -> Color:
	if not _colors.has(spell_id):
		var d := Sim.spell_def(spell_id)
		_colors[spell_id] = d.color if d else Vfx.COL_BOLT
	return _colors[spell_id]

var _child_colors := {}
func _child_color_of(spell_id: String) -> Color:
	if not _child_colors.has(spell_id):
		var d := Sim.spell_def(spell_id)
		var other: SpellDef = Sim.spell_def(d.fusion_parents[1]) if d and d.fusion_parents.size() == 2 else null
		_child_colors[spell_id] = other.color if other else _color_of(spell_id)
	return _child_colors[spell_id]

## Drawn size / tail multipliers of a spell's projectiles (SpellDef.proj_size / proj_tail: Ricochet draws a big ball, short tail).
var _looks := {}
func _look_of(spell_id: String) -> Vector2:
	if not _looks.has(spell_id):
		var d := Sim.spell_def(spell_id)
		_looks[spell_id] = Vector2(d.proj_size, d.proj_tail) if d else Vector2.ONE
	return _looks[spell_id]

func _draw_projectiles(f: float) -> void:
	var pm := Sim.projectiles
	var n := pm.count
	var lobs := Sim.spells.lobs
	var total := n + lobs.size()
	if total > _bolt_cap:
		_bolt_cap = maxi(total, _bolt_cap * 2)
		_bolts.multimesh.instance_count = _bolt_cap
		_buf.resize(_bolt_cap * Vfx.MM_STRIDE)
	var pos := pm.pos
	var prev := pm.prev_pos
	var vel := pm.vel
	var src := pm.src
	var lvl := pm.level
	for i in n:
		var p := prev[i].lerp(pos[i], f)
		if lvl[i] >= ProjectileManager.CHILD_LEVEL:   # a composed fusion's child shot: a small bolt in the second parent's colour
			var lc := Vfx.bolt_level(lvl[i] - ProjectileManager.CHILD_LEVEL)
			Vfx.write_bolt(_buf, i, Vector3(p.x, SHARD_HEIGHT, p.y), vel[i], _child_color_of(src[i]),
				lc["size"] * 0.7, lc["intensity"], fposmod(i * 0.37, 1.0), lc["tail_mul"])
			continue
		var lv := Vfx.bolt_level(lvl[i])
		var look := _look_of(src[i])
		Vfx.write_bolt(_buf, i, Vector3(p.x, SHARD_HEIGHT, p.y), vel[i], _color_of(src[i]),
			lv["size"] * look.x, lv["intensity"], fposmod(i * 0.37, 1.0), lv["tail_mul"] * look.y)
	# Lobbed fireballs ride the same bolt MultiMesh: arc over the ground, tail along the flight direction.
	for k in lobs.size():
		var l: SpellSystem.Lob = lobs[k]
		var u := lerpf(l.prev_u, l.u, f)
		var p := l.from.lerp(l.to, u)
		var h := SHARD_HEIGHT + sin(u * PI) * LOB_ARC
		if l.sky:
			h = SHARD_HEIGHT + SKY_HEIGHT * (1.0 - u) * (1.0 - u)
		var heading := l.to - l.from
		Vfx.write_bolt(_buf, n + k, Vector3(p.x, h, p.y), heading, l.def.color,
			LOB_SIZE * (0.8 if l.style == "star" else 1.0), 1.3, fposmod(k * 0.37, 1.0), 0.8)
	_bolts.multimesh.buffer = _buf
	_bolts.multimesh.visible_instance_count = total

## Wisp familiars: a pooled glowing orb each, on the loose ring around the wizard.
func _draw_wisps(f: float) -> void:
	var w := 0
	for id in Sim.players:
		var pl: PlayerState = Sim.players[id]
		if not pl.alive:
			continue
		var center := pl.prev_pos.lerp(pl.pos, f)
		for sp in pl.spells:
			if sp.def.kind != SpellDef.Kind.WISP:
				continue
			var cnt := SpellSystem.count_for(sp, pl)
			var a := lerpf(sp.prev_angle, sp.angle, f)
			for k in cnt:
				if w >= _wisp_nodes.size():
					var n := Vfx.make_wisp(sp.def.color, WISP_SIZE)
					add_child(n)
					_wisp_nodes.append(n)
				var wp := SpellSystem.wisp_pos(center, a, k, cnt)
				var bob := 0.25 * sin(Time.get_ticks_msec() * 0.004 + k * 1.7)
				_wisp_nodes[w].visible = true
				_wisp_nodes[w].position = Vector3(wp.x, SHARD_HEIGHT + 0.3 + bob, wp.y)
				w += 1
	for k in range(w, _wisp_nodes.size()):
		_wisp_nodes[k].visible = false

## Live spirit beams: one pooled ray each, following the wizard (the sim keeps the heading fixed).
func _draw_beams() -> void:
	var beams := Sim.spells.beams
	while _rays.size() < beams.size():
		var r := Vfx.make_ray(beams[_rays.size()].def.color)
		add_child(r)
		_rays.append(r)
	for k in _rays.size():
		if k >= beams.size():
			_rays[k].visible = false
			continue
		var b: SpellSystem.Beam = beams[k]
		(_rays[k].material_override as ShaderMaterial).set_shader_parameter("tint", b.def.color)
		var t := 1.0 - b.left / maxf(b.time, 0.001)
		Vfx.place_ray(_rays[k], b.pl.pos, b.dir, b.length, b.width, t, 0.85 + 0.03 * b.level, SHARD_HEIGHT)

## Thrown moon glaives: a spinning crescent each.
func _draw_glaives(f: float) -> void:
	var gl := Sim.spells.glaives
	while _glaive_nodes.size() < gl.size():
		var g: SpellSystem.Glaive = gl[_glaive_nodes.size()]
		var n := Vfx.make_glaive(g.def.color, g.radius)
		add_child(n)
		_glaive_nodes.append(n)
		_glaive_colors.append(g.def.color)
	for k in _glaive_nodes.size():
		if k >= gl.size():
			_glaive_nodes[k].visible = false
			continue
		var g: SpellSystem.Glaive = gl[k]
		var p := g.prev_pos.lerp(g.pos, f)
		_glaive_nodes[k].visible = true
		_glaive_nodes[k].position = Vector3(p.x, SHARD_HEIGHT, p.y)
		_glaive_nodes[k].rotation.y = g.spin
		_glaive_nodes[k].scale = Vector3.ONE * (g.radius / 0.75)

func _draw_orbits(f: float) -> void:
	for k in _orbits:
		_orbits[k].seen = false
	for id in Sim.players:
		var pl: PlayerState = Sim.players[id]
		if not pl.alive:
			continue
		var center := pl.prev_pos.lerp(pl.pos, f)
		for sp in pl.spells:
			if sp.def.kind != SpellDef.Kind.ORBIT:
				continue
			var key := "%d:%s" % [id, sp.def.id]
			var n := SpellSystem.shard_total(sp, pl)
			var dist := SpellSystem.reach_for(sp.def.range, pl)
			var rad := SpellSystem.radius_for(sp, pl)
			var set: OrbitSet = _orbits.get(key)
			if set == null or set.count != n or set.level != sp.level or not is_equal_approx(set.dist, dist):
				if set:
					set.root.queue_free()
				set = _build_orbit(sp, pl, n, dist, rad)
				_orbits[key] = set
			set.seen = true
			set.root.visible = true
			var a := lerpf(sp.prev_angle, sp.angle, f)
			var c3 := Vector3(center.x, SHARD_HEIGHT, center.y)
			set.ring.position = c3
			for k in n:
				var ang := SpellSystem.shard_angle(sp, pl, k, a)
				var p := center + Vector2.from_angle(ang) * SpellSystem.shard_dist(sp, pl, k)
				set.shards[k].position = Vector3(p.x, SHARD_HEIGHT, p.y)
				set.shards[k].scale = Vector3.ONE * (1.0 - 0.3 * Vfx.crowd)      # late game: smaller crystals, no halos
				set.shards[k].get_child(1).visible = Vfx.crowd < 0.5
				set.trails[k].position = c3
				set.trails[k].rotation.y = -ang
				if sp.def.ability == "sun_wheel":   # the trail is drawn on the resting ring: stretch it with the shard
					var sc := SpellSystem.shard_dist(sp, pl, k)   # (the trail mesh is scaled by its radius)
					set.trails[k].scale = Vector3(sc, 1.0, sc)
	for k in _orbits.keys():
		var s: OrbitSet = _orbits[k]
		if not s.seen:
			s.root.queue_free() # owner died or spell gone
			_orbits.erase(k)

func _build_orbit(sp: SpellInstance, pl: PlayerState, n: int, dist: float, rad: float) -> OrbitSet:
	var def := sp.def
	var level := sp.level
	var s := OrbitSet.new()
	s.count = n
	s.level = level
	s.dist = dist
	s.root = Node3D.new()
	add_child(s.root)
	s.ring = Vfx.make_orbit_trail(dist, def.color, 1.0, 0.12, true)
	s.root.add_child(s.ring)
	for k in n:
		var tr := Vfx.make_orbit_trail(SpellSystem.shard_base(sp, pl, k), def.color, TRAIL_ARC, TRAIL_WIDTH)
		s.root.add_child(tr)
		s.trails.append(tr)
		var sh := Vfx.make_orbit_shard(def.color, rad)
		s.root.add_child(sh)
		s.shards.append(sh)
	return s
