class_name EliteLabels
extends Node3D
## Names the modifiers above elites ("Volatile", "Molten Hasted", ...): a small pool of billboard Label3Ds (there are few
## elites on screen). Presentation only; reads Sim.enemies.

const POOL := 14
const SHOW_RANGE := 26.0
const COLORS := {
	EnemyManager.MOD_VOLATILE: Color(1.0, 0.45, 0.2),
	EnemyManager.MOD_MOLTEN: Color(1.0, 0.6, 0.15),
	EnemyManager.MOD_HASTED: Color(1.0, 0.9, 0.35),
	EnemyManager.MOD_SHIELDED: Color(1.0, 0.8, 0.4),
	EnemyManager.MOD_VAMPIRIC: Color(0.95, 0.25, 0.4),
	EnemyManager.MOD_SUMMONER: Color(0.9, 0.35, 0.8),
}

var _labels: Array[Label3D] = []
var _head := {}   # model name -> height of the top of the model at scale 1

func _ready() -> void:
	var manifest = JSON.parse_string(FileAccess.get_file_as_string("res://models/manifest.json"))
	for d in Sim.enemies.defs:
		_head[d.model_name()] = float(manifest.get(d.model_name(), {}).get("crown_y", 1.2)) * d.model_scale
	for k in POOL:
		var l := Label3D.new()
		l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		l.no_depth_test = true
		l.fixed_size = false
		l.pixel_size = 0.0082
		l.font_size = 40
		l.outline_size = 14
		l.outline_modulate = Color(0.1, 0.05, 0.05, 0.95)
		l.render_priority = 5
		l.visible = false
		add_child(l)
		_labels.append(l)

func _process(_delta: float) -> void:
	var em := Sim.enemies
	var pl: PlayerState = Sim.players.get(Sim.local_player_id)
	var f := Sim.interp_fraction()
	var used := 0
	for i in em.count:
		if em.elite[i] == 0 or em.mods[i] == 0 or em.hp[i] <= 0.0:
			continue
		var p := em.prev_pos[i].lerp(em.pos[i], f)
		if pl != null and p.distance_squared_to(pl.pos) > SHOW_RANGE * SHOW_RANGE:
			continue
		if used >= POOL:
			break
		var l := _labels[used]
		used += 1
		var d := em.defs[em.type[i]]
		var top: float = _head.get(d.model_name(), 1.2) * (1.3 if em.elite[i] == 1 else 1.0)
		l.text = em.mod_text(i)
		l.position = Vector3(p.x, top + 0.95, p.y)
		l.modulate = _color_for(em.mods[i])
		l.visible = true
	for k in range(used, POOL):
		_labels[k].visible = false

func _color_for(m: int) -> Color:
	for b in COLORS:
		if (m & b) != 0:
			return COLORS[b]
	return Color.WHITE
