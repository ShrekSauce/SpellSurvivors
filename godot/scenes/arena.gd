extends Node3D
## Builds the arena (ground, props, light, environment) and spawns the local player.

const GROUND_SIZE := 500.0 # far larger than the play area so the camera never sees the edge

var park: Node3D   # ParkMap or GraveyardMap (same contract), picked by Sim.map_id
var rig: CameraRig

func _ready() -> void:
	_build_environment()
	_build_ground()
	var gy := Sim.map_id.begins_with("graveyard")
	park = (GraveyardBigMap.new() if Sim.map_id == "graveyard_big" else GraveyardMap.new()) if gy else ParkMap.new()
	park.name = "GraveyardMap" if gy else "ParkMap"
	add_child(park)
	_spawn_local_player()
	if Sim.map.def.boss_arena.z > 0.0:
		add_child(BossBeacon.new())   # big maps: fixed boss arena marker + screen-edge arrow
	add_child(EnemyRenderer.new())
	add_child(VfxDirector.new())
	add_child(SpellRenderer.new())
	add_child(SpellFx.new())   # 2026-12-18 base spells: ground runes, tentacles, bombs, traps, the Garlic ward
	add_child(EnemyProjectileRenderer.new())
	add_child(HazardRenderer.new())
	add_child(ShieldRenderer.new())
	add_child(EliteLabels.new())
	add_child(PickupRenderer.new())
	add_child(ChestRenderer.new())
	add_child(ShrineRenderer.new())
	add_child(AltarRenderer.new())
	add_child(EventFx.new())
	add_child(ObjectiveRenderer.new())
	add_child(DamageNumbers.new())
	var juice := Juice.new()
	juice.rig = rig
	add_child(juice)
	var drop_fx := DropFx.new()
	drop_fx.rig = rig
	drop_fx.juice = juice
	add_child(drop_fx)
	# Approved camera look (2026-12-15). LookPost goes on layer 0 so HUD/menus (layer >= 1) stay ungraded.
	LookPresets.apply(self, "grounded")
	var post := get_node_or_null("LookPost") as CanvasLayer
	if post:
		post.layer = 0
	GraphicsPreset.tune_env((get_node_or_null("WorldEnvironment") as WorldEnvironment).environment if get_node_or_null("WorldEnvironment") else null)
	GraphicsPreset.tune_sun(get_node_or_null("DirectionalLight3D") as DirectionalLight3D)

func _build_environment() -> void:
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.25, 0.4, 0.75)
	sky_mat.sky_horizon_color = Color(0.85, 0.75, 0.8)
	sky_mat.ground_horizon_color = Color(0.7, 0.65, 0.7)
	sky_mat.ground_bottom_color = Color(0.3, 0.3, 0.4)
	var sky := Sky.new()
	sky.sky_material = sky_mat
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.8
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.fog_enabled = true
	env.fog_light_color = Color(0.75, 0.7, 0.8)
	env.fog_density = 0.008
	env.fog_sky_affect = 0.4
	env.ssao_enabled = RenderingServer.get_current_rendering_method() == "forward_plus" # SSAO is Forward+ only
	env.glow_enabled = true
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-55, -35, 0)
	sun.light_color = Color(1.0, 0.95, 0.85)
	sun.light_energy = 1.2
	sun.shadow_enabled = true
	sun.shadow_blur = 2.0
	sun.directional_shadow_max_distance = 80.0
	add_child(sun)

## Collider for mouse/ray queries: a flat slab under the whole map (the visible ground is ParkMap).
func _build_ground() -> void:
	var body := StaticBody3D.new()
	add_child(body)
	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(GROUND_SIZE, 0.2, GROUND_SIZE)
	col.shape = box
	col.position.y = -0.1
	body.add_child(col)

func _spawn_local_player() -> void:
	if Net.is_active() and Net.in_run:
		_spawn_coop()
		return
	var wiz := Meta.resolve_wizard(GameSettings.wizard)
	Sim.add_player(0, wiz, Vector2.INF, Meta.loadout(), Meta.skin_of(wiz)) # the join data a client would send the host
	var view := PlayerView.new()
	view.player_id = 0
	add_child(view)
	rig = CameraRig.new()
	rig.player_id = 0
	add_child(rig)
	var input := LocalInput.new()
	input.player_id = 0
	input.camera = rig.camera
	add_child(input)
	rig.ready.connect(func(): input.camera = rig.camera)

## Co-op (M2): one wizard per lobby slot (slot = sim player id), the camera and input on this machine's slot, the
## identity rings / nameplates, and the host or client network node.
var input_node: LocalInput
var _views: Dictionary = {}

func _spawn_coop() -> void:
	var me := Net.my_slot
	Sim.local_player_id = me
	var entries: Array = Net.roster.duplicate()
	entries.sort_custom(func(a, b): return a.slot < b.slot)
	for e in entries:
		Sim.add_player(e.slot, e.wizard, Vector2.INF, e.get("meta", {}), e.get("skin", ""))
		var view := PlayerView.new()
		view.player_id = e.slot
		add_child(view)
		_views[e.slot] = view
	Sim.player_removed.connect(_on_player_removed)
	rig = CameraRig.new()
	rig.player_id = me
	add_child(rig)
	input_node = LocalInput.new()
	input_node.player_id = me
	input_node.camera = rig.camera
	add_child(input_node)
	rig.ready.connect(func(): input_node.camera = rig.camera)
	add_child(PlayerMarkers.new())
	if Net.is_host():
		add_child(NetHost.new())
	else:
		add_child(NetClient.new())

func _on_player_removed(id: int) -> void:
	var v: Node = _views.get(id)
	if v:
		v.queue_free()
		_views.erase(id)

func _exit_tree() -> void:
	if Sim.player_removed.is_connected(_on_player_removed):
		Sim.player_removed.disconnect(_on_player_removed)
