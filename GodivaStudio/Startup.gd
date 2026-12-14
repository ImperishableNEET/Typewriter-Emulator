extends Node

const Shelf = preload("res://machines/MachineShelf.gd")
const GODIVA_TOOLS := ["--self-test", "--screenshot", "--draft-check-write", "--draft-check-read"]

func _ready() -> void:
	var scene := Shelf.startup_scene()
	for argument in OS.get_cmdline_user_args():
		if argument in GODIVA_TOOLS:
			scene = Shelf.DESKS["godiva"][1]
			break
	call_deferred("_open", scene)

func _open(scene: String) -> void:
	var result := get_tree().change_scene_to_file(scene)
	if result != OK:
		push_error("Could not open the typewriter desk: %s" % error_string(result))
		get_tree().quit(1)
