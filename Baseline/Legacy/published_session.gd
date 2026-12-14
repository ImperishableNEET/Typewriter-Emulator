extends SceneTree

var failed := false

func _initialize():
	call_deferred("run")

func check(ok: bool, message: String):
	if not ok:
		push_error(message)
		failed = true

func run():
	var id := OS.get_environment("TYPEWRITER_LEGACY_MACHINE")
	var profile := ProjectSettings.globalize_path("user://").replace("\\", "/").to_lower()
	var temporary := OS.get_environment("TEMP").replace("\\", "/").to_lower()
	if id not in ["hilda", "serena"] or not profile.begins_with(temporary + "/typewriter-legacy-"):
		push_error("Use an isolated legacy verification profile")
		quit(2)
		return
	var scene := "res://machines/hilda/HildaDesk.tscn" if id == "hilda" else "res://machines/serena/SerenaDesk.tscn"
	change_scene_to_file(scene)
	for frame in 6:
		await process_frame
	var desk = current_scene
	var mode := OS.get_environment("TYPEWRITER_LEGACY_MODE")
	if mode == "capture":
		capture(desk, id)
	var snapshot := capture_state(desk, id, int(mode == "save_retry_verify"))
	print("LEGACY_SNAPSHOT ", JSON.stringify(snapshot))
	if mode in ["verify", "recover", "rewritten", "interrupted", "save_denied", "save_retry"]:
		var reference := FileAccess.get_file_as_string("user://expected.json").strip_edges()
		check(JSON.stringify(snapshot) == reference, id + " mounted draft, controls and archive match published build")
		if mode in ["recover", "interrupted"]:
			var file := "user://current." + id
			var backup := FileAccess.get_file_as_bytes(file + ".bak")
			desk.save_draft()
			check(FileAccess.get_file_as_bytes(file + ".bak") == backup, id + " first autosave preserves the published backup")
			var rewritten = JSON.parse_string(FileAccess.get_file_as_string(file))
			check(rewritten is Dictionary and rewritten.has("finished_pages"), id + " writes a replacement primary")
		if mode in ["save_denied", "save_retry"]:
			if mode == "save_retry":
				append_retry_strike(desk, id)
				var expected := FileAccess.open("user://expected-retry.json", FileAccess.WRITE)
				expected.store_string(JSON.stringify(capture_state(desk, id, 1)))
				expected.close()
			var saved: bool
			if id == "hilda":
				saved = desk.writer.save_file("user://current.hilda")
			else:
				saved = desk.save_draft()
			check(saved == (mode == "save_retry"), id + " save reports the expected result")
	if mode == "save_retry_verify":
		var reference := FileAccess.get_file_as_string("user://expected-retry.json").strip_edges()
		check(JSON.stringify(snapshot) == reference, id + " reopened the edited draft and finished sheet")
	if mode == "crash_save":
		append_retry_strike(desk, id)
		var expected := FileAccess.open("user://expected-retry.json", FileAccess.WRITE)
		expected.store_string(JSON.stringify(capture_state(desk, id, 1)))
		expected.close()
		var boundary := OS.get_environment("TYPEWRITER_SAVE_BOUNDARY")
		preload("res://SessionStorage.gd").write_checkpoint = func(checkpoint: String):
			if checkpoint == boundary:
				var ready := FileAccess.open("user://save-boundary", FileAccess.WRITE)
				ready.store_string("%s:%d" % [checkpoint, OS.get_process_id()])
				ready.close()
				var deadline := Time.get_ticks_msec() + 45000
				while Time.get_ticks_msec() < deadline:
					OS.delay_msec(100)
		if id == "hilda":
			desk.writer.save_file("user://current.hilda")
		else:
			desk.save_draft()
		check(false, "Save returned without reaching the requested crash boundary")
	if not failed:
		print("LEGACY_", id.to_upper(), "_", mode.to_upper(), "_OK")
	quit(1 if failed else 0)

func capture(desk, id: String):
	if id == "hilda":
		for key in "hilda":
			desk.writer.action(key, 0)
		desk.stack_sheet()
		desk.stack_sheet()
		for key in "open":
			desk.writer.action(key, 0)
	else:
		desk.set_motor_power(true)
		for key in ["s", "e", "r", "x", "correct", "x", "e", "n", "a"]:
			desk.strike_key(key)
			desk.mechanism.tick(1.0)
		desk.refresh_display()
		desk.finish_sheet()
		desk.mechanism.set_bail_open(true)
		desk.load_blank_sheet()
		desk.mechanism.set_bail_open(false)
		desk.mechanism.pitch = 10
		desk.mechanism.set_line_spacing(1.5)
		for key in ["m", "return", "w"]:
			desk.strike_key(key)
			desk.mechanism.tick(1.0)
		desk.refresh_display()
	desk.save_draft()

func append_retry_strike(desk, id: String):
	if id == "hilda":
		desk.writer.action("a", 0)
	else:
		desk.set_motor_power(true)
		desk.mechanism.tick(1.0)
		desk.strike_key("a")
		desk.mechanism.tick(1.0)
		desk.refresh_display()

func capture_state(desk, id: String, extra_strikes := 0) -> Dictionary:
	var pages := PackedStringArray()
	var image: Image
	var state := {}
	if id == "hilda":
		var data: Dictionary = desk.writer.data
		check(data.events.size() == 4 + extra_strikes and data.finished_pages.size() == 1,
			"Hilda restores the expected draft strikes and one finished page")
		image = desk.writer.export_image(false)
		for page in data.finished_pages:
			pages.append(str(page.impression_png).sha256_text())
		state = {"column": int(data.column) if data.has("column") else int(data.col), "half": int(data.half), "paper": data.paper}
	else:
		var mechanism = desk.mechanism
		check(mechanism.impressions.size() == 2 + extra_strikes and desk.archive.size() == 1,
			"Serena restores the expected draft impressions and one finished page")
		var page_renderer = load("res://machines/serena/SerenaPage.gd")
		image = page_renderer.render(desk.sheet, mechanism.impressions)
		for page in desk.archive:
			pages.append(page.sha256_text())
		state = {"position": int(mechanism.position), "line": float(mechanism.line), "pitch": int(mechanism.pitch),
			"line_spacing": float(mechanism.line_spacing), "ribbon": int(mechanism.print_count), "correction_tape": int(mechanism.correction_feed)}
	state.finished = Array(pages)
	state.draft = image.get_data().hex_encode().sha256_text()
	return state
