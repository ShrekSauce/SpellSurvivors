class_name PadFeedback
extends Node
## Light controller rumble for the local wizard: a hit taken, a landing slam nearby (the run-start drop, a co-op re-entry).
## The boss arrival buzz is in Hud. Nothing happens unless Vibration is on in the settings and a pad is the device in use
## (Pad.rumble), so keyboard and touch players never feel any of it.

func _ready() -> void:
	Sim.player_hurt.connect(_on_hurt)
	Sim.landing_slam.connect(_on_slam)

func _exit_tree() -> void:
	if Sim.player_hurt.is_connected(_on_hurt):
		Sim.player_hurt.disconnect(_on_hurt)
	if Sim.landing_slam.is_connected(_on_slam):
		Sim.landing_slam.disconnect(_on_slam)

func _on_hurt(player_id: int, amount: float, _from_dir: Vector2) -> void:
	if player_id == Sim.local_player_id and amount > 0.0:
		Pad.rumble(0.25, 0.55, 0.16)

func _on_slam(pos: Vector2, radius: float) -> void:
	var p: PlayerState = Sim.players.get(Sim.local_player_id)
	if p != null and p.pos.distance_to(pos) <= radius + 6.0:
		Pad.rumble(0.5, 0.9, 0.32)
