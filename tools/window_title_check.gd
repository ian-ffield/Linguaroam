extends Node
## Used by tools/test_window_title.py: boots the real main scene in a window, then waits so the window title can be
## read from X11. It quits by itself after about 60 seconds.
func _ready() -> void:
	var main_scene: PackedScene = load("res://scenes/main.tscn")
	add_child(main_scene.instantiate())
	await get_tree().create_timer(60.0).timeout
	get_tree().quit(0)
