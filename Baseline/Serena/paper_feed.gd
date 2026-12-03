extends SceneTree

const SCENE := preload("res://machines/serena/SerenaDesk.tscn")
var desk
var machine
var failures := 0

func _initialize():
	call_deferred("verify")

func check(condition: bool, description: String):
	if not condition:
		failures += 1
		push_error(description)

func press(code: Key, ctrl := false):
	var event := InputEventKey.new()
	event.keycode = code
	event.pressed = true
	event.ctrl_pressed = ctrl
	desk._input(event)

func character(letter: String):
	desk.set_shift_input(-1, letter != letter.to_lower())
	machine.tick(1.0)
	press(letter.to_upper().unicode_at(0))
	machine.tick(1.0)

func verify():
	desk = SCENE.instantiate()
	root.add_child(desk)
	set_current_scene(desk)
	desk.set_process(false)
	machine = desk.mechanism
	press(KEY_ENTER)
	check(machine.active.is_empty(), "Powered Return is unavailable with motor off")
	desk.power_button.button_pressed = true
	for letter in "Cat":
		character(letter)
	var column: int = machine.position
	press(KEY_ENTER, true)
	check(machine.active.get("key") == "index", "Ctrl+Enter operates Index")
	machine.tick(1.0)
	check(machine.line == 1 and machine.position == column, "Index feeds at the same column")
	desk.seek(0.45)
	desk.refresh_display()
	check(desk.sheet.active_line > 0.0 and desk.sheet.active_line < 1.0, "Replay shows intermediate paper feed")
	check(desk.sheet.marks.size() == 3, "No print event during Index replay")
	desk.seek(1.0)
	desk.refresh_display()
	if desk.view.parts.has("PlatenFeed"):
		var platen: Node3D = desk.view.parts.PlatenFeed
		check(absf(platen.rotation_degrees.x + 360.0 * 2.0 / 54.0) < 0.02,
			"Single index advances the modeled ratchet by two teeth")
	character("X")
	check(machine.impressions[-1].line == 1 and machine.impressions[-1].position == column,
		"X strikes one line lower at the indexed column")
	press(KEY_KP_ENTER)
	machine.tick(1.0)
	check(machine.line == 2 and machine.position == -600, "Return feeds and runs the carrier to the left margin")
	for letter in "CaX":
		character(letter)
	desk.refresh_display()
	var ink = desk.view.paper_ink
	var first_before: Image = ink.texture.get_image().get_region(
		Rect2i(0, 0, ink.texture.get_width(), 52))
	press(KEY_INSERT)
	machine.tick(1.0)
	character("X")
	var lift: Dictionary = machine.impressions[-1]
	check(lift.kind == "lift" and lift.line == 2 and lift.position == machine.impressions[2].position,
		"Correction logs only its current line at a column shared with line one")
	character("t")
	desk.refresh_display()
	check(machine.impressions[-1].line == 2 and machine.impressions[-1].position == lift.position,
		"Replacement prints at the original strike location")
	var first_after: Image = ink.texture.get_image().get_region(
		Rect2i(0, 0, ink.texture.get_width(), 52))
	check(first_after.get_data() == first_before.get_data(), "Line one raster survives correction byte for byte")
	check(desk.view.parts.has_all(["ReturnKey", "IndexKey", "ReturnClutch", "IndexPawl", "PlatenFeed"]),
		"GLB exposes all transport joints")
	if failures == 0:
		print("SERENA_PAPER_FEED_OK")
	quit(1 if failures else 0)
