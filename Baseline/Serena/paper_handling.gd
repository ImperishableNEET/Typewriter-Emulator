extends SceneTree

const SCENE := preload("res://machines/serena/SerenaDesk.tscn")
var desk
var machine
var failures := 0

func _initialize():
	call_deferred("verify")

func check(ok: bool, description: String):
	if not ok:
		failures += 1
		push_error(description)

func cycle(key: String):
	desk.strike_key(key)
	machine.tick(1.0)
	desk.refresh_display()

func verify():
	desk = SCENE.instantiate()
	root.add_child(desk)
	set_current_scene(desk)
	desk.set_process(false)
	machine = desk.mechanism
	var initial_turn: float = machine.platen_turn
	desk.turn_paper(-1)
	check(is_equal_approx(machine.platen_turn, initial_turn) and is_zero_approx(machine.line),
		"Feed beyond the top leaves both paper and platen stationary")
	check(desk.view.parts.has_all(["PaperBail", "PaperRelease", "LineSpacingSelector", "LineFinder",
		"VariableKnob", "IndexRatchet", "FeedRollFront", "FeedRollRear", "BailRollerLeft", "BailRollerRight"]),
		"Packaged rig exposes the paper handling pivots")
	desk.power_button.button_pressed = true
	cycle("t")
	desk.spacing_selector.item_selected.emit(1)
	cycle("return")
	check(is_equal_approx(machine.line, 1.5), "1½-spacing Return feeds three ratchet teeth")
	cycle("x")
	var target: Dictionary = machine.impressions[-1]
	check(is_equal_approx(float(target.line), 1.5), "Print registers on the half-line")
	desk.spacing_selector.item_selected.emit(2)
	cycle("index")
	check(is_equal_approx(machine.line, 3.5), "Double Index feeds four teeth")
	desk.power_button.button_pressed = false
	for step in 4:
		desk.turn_paper(-1)
	check(is_equal_approx(machine.line, 1.5), "Manual platen rotation returns to the half-line with power off")
	var ratchet: float = machine.ratchet_turn
	desk.variable_control.button_pressed = true
	desk.turn_paper(1)
	check(is_equal_approx(machine.line, 1.625) and is_equal_approx(machine.ratchet_turn, ratchet),
		"Variable knob moves the paper without moving the ratchet")
	if desk.view.parts.has("IndexRatchet"):
		check(not is_equal_approx(desk.view.parts.IndexRatchet.rotation_degrees.x,
			desk.view.parts.PlatenFeed.rotation_degrees.x), "The imported ratchet and platen move independently")
	desk.turn_paper(-1)
	desk.variable_control.button_pressed = false
	desk.power_button.button_pressed = true
	cycle("correct")
	cycle("x")
	check(machine.impressions[-1].kind == "lift" and machine.impressions[-1].line == target.line and
		machine.impressions[-1].position == target.position, "Correction hits the previous half-line impression")
	var count: int = machine.impressions.size()
	desk.change_sheet()
	check(desk.sheet.paper_loaded, "Closed bail and feed rollers prevent removal")
	desk.bail_control.button_pressed = true
	var line_with_bail_open: float = machine.line
	desk.turn_paper(1)
	check(is_equal_approx(machine.line, line_with_bail_open + 0.5), "Lower feed rollers grip with the bail open")
	desk.paper_release_control.button_pressed = true
	var released_line: float = machine.line
	desk.turn_paper(1)
	check(is_equal_approx(machine.line, released_line), "Released feed rollers let the platen turn without feeding the sheet")
	var released_platen: float = machine.platen_turn
	machine.slide_released_sheet(0.125)
	check(is_equal_approx(machine.line, released_line + 0.125) and
		is_equal_approx(machine.platen_turn, released_platen), "A released sheet can slide independently")
	desk.change_sheet()
	check(not desk.sheet.paper_loaded and not desk.view.platen_paper.visible, "Removal hides the sheet and shows the platen")
	cycle("m")
	check(machine.impressions.size() == count, "A strike without paper creates no ink")
	desk.change_sheet()
	check(desk.sheet.paper_loaded and machine.impressions.size() == count, "Reinserting restores the same sheet")
	desk.change_sheet()
	desk.new_sheet_button.pressed.emit()
	check(desk.replace_sheet_dialog.visible and machine.impressions.size() == count,
		"Replacing an inked sheet requires confirmation")
	desk.replace_sheet_dialog.hide()
	desk.replace_sheet_dialog.confirmed.emit()
	check(desk.sheet.paper_loaded and machine.impressions.is_empty() and machine.last.is_empty(),
		"A blank sheet starts with fresh ink history and replay")
	desk.paper_release_control.button_pressed = false
	for index in 23:
		cycle("index")
	var turn_at_bottom: float = machine.platen_turn
	cycle("index")
	check(is_equal_approx(machine.line, 46.0) and is_equal_approx(machine.platen_turn, turn_at_bottom),
		"Double Index at the lower sheet edge leaves the platen and paper registered")
	if failures == 0:
		print("SERENA_PAPER_HANDLING_OK")
	quit(1 if failures else 0)
