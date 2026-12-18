class_name Vignette
extends CanvasLayer
## Full-screen edge flash driven by sim events: red when the local player is hurt (strength follows the hit), a bright
## cyan-white one on second wind, and a faint red pulse while HP is low. Presentation only; ignores the mouse.

const SHADER := preload("res://scenes/ui/vignette.gdshader")
const HURT := Color(0.95, 0.06, 0.08)
const WIND := Color(0.55, 0.95, 1.0)

var local_player: int:   # the wizard this machine controls (co-op: not always 0)
	get: return Sim.local_player_id
var _rect: ColorRect
var _mat: ShaderMaterial
var _amount := 0.0

func _ready() -> void:
	layer = 2   # over the HUD, under menus and pickers
	_rect = ColorRect.new()
	_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_mat = ShaderMaterial.new()
	_mat.shader = SHADER
	_rect.material = _mat
	add_child(_rect)
	Sim.player_hurt.connect(_on_hurt)
	Sim.second_wind.connect(_on_wind)

func flash(color: Color, strength: float) -> void:
	_mat.set_shader_parameter("tint", color)
	_amount = maxf(_amount, strength)

func _on_hurt(player_id: int, amount: float, _dir: Vector2) -> void:
	if player_id == local_player:
		flash(HURT, clampf(0.4 + amount * 0.01, 0.4, 0.65))   # QA: at 0.95 repeated hits turned the whole screen (HUD included) red in late game

func _on_wind(player_id: int, _pos: Vector2) -> void:
	if player_id == local_player:
		flash(WIND, 0.6)

func _process(delta: float) -> void:
	_amount = maxf(0.0, _amount - delta * 1.6)
	var a := _amount
	var p: PlayerState = Sim.players.get(local_player)
	if p != null and p.alive and p.hp < p.max_hp * 0.25 and _amount <= 0.01:
		# low-HP warning: a slow faint red throb
		_mat.set_shader_parameter("tint", HURT)
		a = 0.16 + 0.1 * sin(Time.get_ticks_msec() * 0.006)
	_mat.set_shader_parameter("amount", a)
	_rect.visible = a > 0.005
