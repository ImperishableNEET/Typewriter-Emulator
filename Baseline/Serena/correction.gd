extends SceneTree

const SCENE := preload("res://machines/serena/SerenaDesk.tscn")
var desk
var machine
var failed := false

func _initialize():
	call_deferred("run")

func check(value: bool, description: String):
	if not value:
		failed = true
		push_error(description)

func press(code: Key):
	var event := InputEventKey.new()
	event.keycode = code
	event.pressed = true
	desk._input(event)

func type_face(character: String):
	var upper := character != character.to_lower()
	desk.set_shift_input(-1, upper)
	machine.tick(1.0)
	press(character.to_upper().unicode_at(0))
	machine.tick(1.0)

func coverage(image: Image) -> float:
	var total := 0.0
	for y in image.get_height():
		for x in image.get_width():
			total += image.get_pixel(x, y).a
	return total

func run():
	desk = SCENE.instantiate()
	root.add_child(desk)
	set_current_scene(desk)
	desk.set_process(false)
	machine = desk.mechanism
	desk.power_button.button_pressed = true
	check(desk.view.parts.has_all(["CorrectionKey", "BackspaceKey", "CorrectionLatch",
		"CorrectionInterposer", "CorrectionTakeup", "CorrectionSupply", "CorrectionLift", "RibbonLift"]),
		"All correcting mechanism pivots are present in the imported model")
	if failed:
		quit(1)
		return
	for station in [["1", "1", "!"], ["[", "½", "¼"]]:
		for shifted in [false, true]:
			desk.set_shift_input(-1, shifted)
			machine.tick(1.0)
			press(station[0].unicode_at(0))
			check(machine.active.get("face", {}).get("glyph") == station[1 + int(shifted)],
				"Physical key selects its assigned face in both case positions")
			machine.tick(1.0)
	check(machine.specification.keys.size() == 44, "All 44 printing positions are assigned")
	for pitch in [10, 12]:
		machine.pitch = pitch
		desk.locate(-600 if pitch == 12 else 400)
		var start: int = machine.position
		var step := 12 if pitch == 10 else 10
		for character in "CaX":
			type_face(character)
		var old_count: int = machine.impressions.size()
		press(KEY_INSERT)
		desk.view.set_pose(machine.pose(machine.active, 0.5))
		check(desk.view.parts.CorrectionKey.position.y < desk.view.rest.CorrectionKey.origin.y - 0.4 and
			is_equal_approx(desk.view.parts.BackspaceKey.position.y, desk.view.rest.BackspaceKey.origin.y),
			"Correct depresses its own cap and holds the ordinary Backspace cap at rest")
		machine.tick(1.0)
		check(machine.position == start + 2 * step, "Correct key backs up exactly one pitch")
		check(machine.impressions.size() == old_count, "Correct key preserves ink until restrike")
		press(KEY_X)
		check(not machine.active.is_empty(), "Physical X starts a correction strike")
		if machine.active.is_empty():
			quit(1)
			return
		var contact: float = machine.timing("contact")
		var pose: Dictionary = machine.pose(machine.active, contact)
		desk.view.set_pose(machine.pose(machine.active, 0.0))
		var parked_tape_y: float = desk.view.parts.CorrectionLift.position.y
		var parked_ribbon_y: float = desk.view.parts.RibbonLift.position.y
		desk.view.set_pose(pose)
		check(desk.view.parts.CorrectionLift.position.y > parked_tape_y and
			desk.view.parts.RibbonLift.position.y > parked_ribbon_y,
			"Rendered ribbon and tape rise for a correction strike")
		check(pose.tape_lift > 0.95 and pose.ribbon_lift > 0.95,
			"Both media reach contact with tape on the paper side")
		machine.tick(1.0)
		var lift: Dictionary = machine.impressions[-1]
		check(lift.get("kind") == "lift" and lift.face == "X" and lift.position == machine.position,
			"Restrike creates a lift footprint at the stationary carrier")
		check(machine.position == start + 2 * step, "Restrike holds the carrier for replacement")
		desk.seek(contact - 0.001)
		desk.refresh_display()
		check(desk.sheet.marks.size() == old_count, "Replay preserves original X until tape contact")
		desk.seek(contact + 0.001)
		desk.refresh_display()
		check(desk.sheet.marks.size() == old_count + 1, "Replay displays lift at contact")
		desk.stop_replay()
		type_face("t")
		check(machine.position == start + 3 * step and machine.impressions[-1].position == lift.position,
			"Replacement t registers on the corrected position and advances")
		press(KEY_BACKSPACE)
		machine.tick(1.0)
		type_face("m")
		check(machine.impressions[-1].get("kind", "ink") != "lift" and machine.position == start + 3 * step,
			"Ordinary backspace permits an ink overstrike")
	var compositor = desk.view.paper_ink
	var test_face := "X"
	var marks: Array[Dictionary] = [{"face": test_face, "position": 0}]
	compositor.update(marks, desk.sheet.atlas, desk.sheet.glyphs, desk.sheet.source_baseline, desk.sheet.inferred_glyphs)
	var original: Image = compositor.masks[test_face]
	var ink := original.duplicate() as Image
	var before := coverage(ink)
	marks.append({"face": "t", "position": 0, "kind": "lift"})
	compositor.update(marks, desk.sheet.atlas, desk.sheet.glyphs, desk.sheet.source_baseline, desk.sheet.inferred_glyphs)
	compositor.lift(ink, compositor.masks["t"], 0)
	var after := coverage(ink)
	check(after > 0.0 and after < before, "Wrong-face lift removes only overlapping ink")
	compositor.lift(ink, original, 0)
	check(coverage(ink) == 0.0, "Matching lift clears the remaining original ink")
	if not failed:
		print("SERENA_CORRECTION_OK")
	quit(1 if failed else 0)
