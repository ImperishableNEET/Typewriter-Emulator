extends SceneTree

const SHELF = preload("res://machines/MachineShelf.gd")
const PREFERENCES := "user://machine-shelf.cfg"
var failed := false

func _initialize() -> void:
	var temporary_root := OS.get_environment("TEMP").replace("\\", "/").to_lower()
	var user_directory := ProjectSettings.globalize_path("user://").replace("\\", "/").to_lower()
	if OS.get_environment("TYPEWRITER_STARTUP_QA") != "isolated" or not user_directory.begins_with(temporary_root + "/godiva-player-tools/startup-"):
		push_error("Run startup checks with an isolated user profile")
		quit(1)
		return
	call_deferred("_run")

func _run() -> void:
	var phase := OS.get_environment("TYPEWRITER_STARTUP_PHASE")
	var main_scene: String = ProjectSettings.get_setting("application/run/main_scene")
	if phase == "malformed":
		var file := FileAccess.open(PREFERENCES, FileAccess.WRITE)
		file.store_string("[desk]\nlast_machine=42\n")
		file.close()
	change_scene_to_file(main_scene)
	await _settle()
	match phase:
		"seed":
			_check_scene("godiva")
			current_scene.switch_machine("hilda")
			await _settle()
			_check_scene("hilda")
			current_scene.switch_machine("serena")
			await _settle()
			_check_scene("serena")
		"reopen":
			_check_scene("serena")
			current_scene.switch_machine("hilda")
			await _settle()
			_check_scene("hilda")
		"hilda":
			_check_scene("hilda")
		"malformed":
			_check_scene("godiva")
		_:
			failed = true
	if not failed:
		print("STARTUP_DESK_", phase.to_upper(), "_OK")
	quit(1 if failed else 0)

func _settle() -> void:
	for index in 12:
		await process_frame

func _check_scene(expected: String) -> void:
	var actual := current_scene.scene_file_path if current_scene else "<none>"
	if actual != SHELF.scene_for(expected):
		push_error("Expected %s desk, opened %s" % [expected, actual])
		failed = true
