extends Node
## Comparison harness: instances main.tscn and applies a look preset at runtime.
## godot --path . res://look/look_compare.tscn -- --look=grounded|dusk|storybook|current \
##       --shot=shots/look_grounded.png --showcase --seed=7
## main.gd handles --shot/--showcase/--seed itself (screenshot includes the post layer).

func _ready() -> void:
	var look := "current"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--look="):
			look = a.substr(7)
	var main: Node = load("res://scenes/main.tscn").instantiate()
	add_child(main) # runs main._ready synchronously; screenshot happens later
	LookPresets.apply(main, look)
	print("LOOK ", look)
