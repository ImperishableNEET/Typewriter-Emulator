extends SceneTree

const SCENE := preload("res://machines/serena/SerenaDesk.tscn")
var failures := 0

func _initialize():
	call_deferred("run")

func check(condition: bool, description: String):
	if not condition:
		failures += 1
		push_error(description)

func check_tape(view, tape: String):
	for index in 3:
		var start: Node3D = view.parts.get("%sTape%d" % [tape, index * 2])
		var end: Node3D = view.parts.get("%sTape%d" % [tape, index * 2 + 1])
		var span: Node3D = view.parts.get("%sSpan%d" % [tape, index])
		check(start != null and end != null and span != null, "%s tape has all endpoints" % tape)
		if start and end and span:
			var endpoint_a := span.to_global(Vector3(-0.5, 0, 0))
			var endpoint_b := span.to_global(Vector3(0.5, 0, 0))
			check(endpoint_a.distance_to(start.global_position) < 0.005 and endpoint_b.distance_to(end.global_position) < 0.005,
				"%s tape remains attached across the carrier travel" % tape)
			if index == 2:
				check(start.global_position.x > end.global_position.x, "%s tape does not reverse at the right limit" % tape)

func run():
	var desk := SCENE.instantiate()
	root.add_child(desk)
	set_current_scene(desk)
	desk.set_process(false)
	var machine = desk.mechanism
	var view = desk.view
	desk.power_button.button_pressed = true
	# Transcribed from IBM's representative selector examples.
	var examples := [
		["z", 0, 0, [], false], ["t", 1, 0, ["t1"], false],
		["j", 3, 0, ["t1", "t2"], false], ["m", 2, -5, ["t2"], true],
		["w", 2, 5, ["t2", "r2a", "r1", "r2"], false],
	]
	check(view.parts.has_all(["SelectorKeylever", "SelectorInterposer", "LatchNeg5",
		"TiltDifferential", "TiltBalanceBeam", "RotateDifferential", "TiltArm", "RotateArm", "ShiftArm"]),
		"The imported rig contains the complete representative chain")
	for origin in [-600, 590]:
		for shifted in [false, true]:
			machine.set_shift(shifted)
			machine.tick(1.0)
			for example in examples:
				machine.locate(origin)
				check(machine.strike(example[0]), "Key starts a cycle")
				var at: float = machine.timing("contact")
				var pose: Dictionary = machine.pose(machine.active, at)
				var selector: Dictionary = pose.selector
				check(selector.engaged == example[3] and selector.pulled.has("neg5") == example[4],
					"Correct latches drive or release for %s" % example[0])
				check(is_equal_approx(selector.tilt_output, float(example[1])) and
					is_equal_approx(selector.rotate_output, float(example[2])),
					"Linkage sums produce the documented address for %s" % example[0])
				check(is_equal_approx(pose.rotate, float(example[2]) + (11.0 if shifted else 0.0)),
					"Shift adds a half-turn without changing the selector code")
				view.set_pose(pose)
				if view.parts.has("TiltBalanceBeam"):
					var beam: Node3D = view.parts.TiltBalanceBeam
					var rise := beam.to_global(Vector3(0.51, 0, 0)).y - beam.to_global(Vector3(-0.51, 0, 0)).y
					check((example[1] != 1 or rise > 0.35) and (example[1] != 2 or rise < -0.35) and
						(example[1] != 3 or absf(rise) < 0.01), "Tilt balance beam follows its two latch ends")
				if view.parts.has("ShiftArm"):
					var shift_arm: Node3D = view.parts.ShiftArm
					var shift_travel: float = shift_arm.position.x - view.rest.ShiftArm.origin.x
					check(is_equal_approx(shift_travel, 1.43 if shifted else 0.0),
						"The shift pulley takes up eleven rotate steps")
				check_tape(view, "Tilt")
				check_tape(view, "Rotate")
				if view.parts.has("SelectorInterposer"):
					view.set_pose(machine.pose(machine.active, machine.timing("select_start")))
					var interposer: Node3D = view.parts.SelectorInterposer
					check(interposer.position.z > view.rest.SelectorInterposer.origin.z,
						"The filter shaft drives the interposer toward the operator")
				var count: int = machine.impressions.size()
				machine.tick(1.0)
				desk.seek(at - 0.01)
				desk.refresh_display()
				check(desk.sheet.marks.size() == count, "Before contact replay has no new ink")
				desk.seek(at + 0.01)
				desk.refresh_display()
				check(desk.sheet.marks.size() == count + 1 and machine.impressions.size() == count + 1,
					"Replay presents the same strike without depositing again")
				desk.stop_replay()
			machine.locate(600)
			view.set_pose(machine.pose({}, 1.0))
			check_tape(view, "Tilt")
			check_tape(view, "Rotate")
	verify_chart(machine)
	if failures == 0:
		print("SERENA_SELECTOR_OK")
	quit(1 if failures else 0)

func verify_chart(machine):
	# IBM Adjustment Parts Manual, printed p. 58, in rotation order -5 through +5.
	# The first number key and fraction key use Serena's documented substitutions.
	var keys := ["13784z25609", "xudcltnekhb", "mvrao[.'isw", "gf;,/j=pqy-"]
	for shifted in [false, true]:
		machine.locate(-600)
		machine.set_shift(shifted)
		machine.tick(1.0)
		for row in keys.size():
			for column in keys[row].length():
				var key: String = keys[row][column]
				check(machine.strike(key), "Print cycle starts for chart key " + key)
				var pose: Dictionary = machine.pose(machine.active, machine.timing("contact"))
				check(is_equal_approx(pose.tilt, float(row)) and
					is_equal_approx(pose.rotate, float(column - 5 + 11 * int(shifted))),
					"Element reaches the independent chart address for " + key)
				machine.tick(1.0)
