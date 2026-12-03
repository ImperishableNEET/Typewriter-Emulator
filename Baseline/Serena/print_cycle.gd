extends SceneTree

const SCENE := preload("res://machines/serena/SerenaDesk.tscn")
const EPSILON := 0.0001

var failures := 0

func _initialize():
	call_deferred("verify")

func check(condition: bool, message: String):
	if not condition:
		failures += 1
		push_error(message)

func verify():
	var bench := SCENE.instantiate()
	root.add_child(bench)
	set_current_scene(bench)
	bench.set_process(false)
	var machine = bench.mechanism
	check(bench.view.model_available, "Imported model exposes the runtime pivots")
	check(bench.view.parts.has("CycleShaft"), "Imported model exposes the cycle shaft")
	check(bench.sheet.glyphs.has_all(["t", "T", "m", "w"]), "Four observed glyphs are present")
	if failures:
		quit(1)
		return
	check(not machine.strike("t"), "Motor off blocks a new print")
	machine.set_power(true)
	var seconds: float = machine.specification.cycle_seconds
	var contact: float = machine.timing("contact")
	var escape: float = machine.timing("escape")
	var storage: float = machine.timing("storage_open")
	var counts := {"contact": 0, "escape": 0}
	machine.contacted.connect(func(_event): counts.contact += 1)
	machine.escaped.connect(func(_event): counts.escape += 1)
	# The row/column expectations below are independently transcribed from IBM's
	# adjustment manual. The GLB marker is tied to the stationary platen.
	var expected := [
		["z", false, 0, 0], ["t", false, 1, 0], ["j", false, 3, 0],
		["m", false, 2, -5], ["w", false, 2, 5], ["t", true, 1, 0],
	]
	for origin in [-600, 400]:
		for pitch in [10, 12]:
			machine.pitch = pitch
			for spec in expected:
				machine.set_shift(spec[1])
				machine.tick(1.0)
				check(machine.locate(origin), "Idle carrier can be stationed on either side")
				var count: int = machine.impressions.size()
				var prior_contact: int = counts.contact
				var prior_escape: int = counts.escape
				check(machine.strike(spec[0]), "Key engages cycle: " + spec[0])
				var cycle: Dictionary = machine.active
				check(cycle.face.tilt == spec[2] and cycle.face.rotate == spec[3],
					"IBM chart address matches: " + spec[0])
				var prepared: Dictionary = machine.pose(cycle, contact - EPSILON)
				check(prepared.detent > .99 and prepared.ribbon > .99, "Register face and ribbon before contact")
				machine.tick(seconds * (contact - EPSILON))
				check(machine.impressions.size() == count and machine.position == origin,
					"Pre-contact remains blank and stationary")
				machine.tick(seconds * 2.0 * EPSILON)
				check(machine.impressions.size() == count + 1 and machine.position == origin,
					"Contact makes one mark at the original position")
				bench.view.set_pose(machine.pose(cycle, contact))
				var shaft: Node3D = bench.view.parts.CycleShaft
				check(shaft.basis.x.normalized().dot(Vector3.RIGHT) > 0.999,
					"Cycle shaft rotates about the transverse X axis")
				var index := posmod(int(spec[3]) + 11 * int(spec[1]), 22)
				var rotate: Node3D = bench.view.parts.Rotate
				var face := rotate.find_child("SerenaFace_R%d_C%02d" % [spec[2], index], true, false) as Node3D
				if not face:
					face = rotate.get_node_or_null("Face land %02d-%02d" % [spec[2], index]) as Node3D
				check(face != null, "Expected face exists in the GLB")
				if face:
					var outward := face.global_basis.y.normalized()
					var plate := face.global_position + outward * 0.055
					var target: Vector3 = bench.view.parts.Contact.global_position
					check(outward.dot(Vector3.FORWARD) > 0.995 and plate.distance_to(target) < 0.02,
						"Expected face faces the platen and registers within 0.2 mm")
				machine.tick(seconds * (escape - contact + EPSILON))
				check(machine.position == origin + (12 if pitch == 10 else 10), "Escapement honors pitch")
				machine.tick(seconds)
				check(counts.contact == prior_contact + 1 and counts.escape == prior_escape + 1,
					"Exactly one contact and one escapement event")
				bench.seek(contact - EPSILON)
				bench.refresh_display()
				check(bench.sheet.marks.size() == count, "Replay before contact suppresses only this impression")
				bench.seek(contact + EPSILON)
				bench.refresh_display()
				check(bench.sheet.marks.size() == count + 1 and counts.contact == prior_contact + 1,
					"Replay shows the same mark without firing contact again")
				bench.stop_replay()
	machine.set_shift(false)
	machine.tick(1.0)
	machine.strike("t")
	check(not machine.strike("m"), "Compensator blocks early overlapping keys")
	machine.tick(seconds * (storage + EPSILON))
	check(machine.strike("m"), "One key enters mechanical storage later")
	check(not machine.strike("w"), "Storage rejects a third press")
	machine.tick(seconds * (1.0 - storage))
	machine.tick(EPSILON)
	check(machine.active.get("key") == "m", "Stored key starts the next cycle")
	machine.set_shift(true)
	check(machine.active.get("shift") == 0 and machine.shift_position == 0.0,
		"Shift leaves the selected face intact during print")
	machine.tick(seconds)
	machine.tick(1.0)
	check(machine.shift_position == 1.0, "Shift reaches upper case after the print interlock clears")
	var final_count: int = machine.impressions.size()
	check(machine.locate(int(machine.last.origin)), "Return diagnostic position to previous strike")
	machine.strike("t")
	machine.tick(seconds)
	check(machine.impressions.size() == final_count + 1 and
		machine.impressions[-1].position == machine.impressions[-2].position,
		"Overstrike preserves both marks at the same physical position")
	var key := InputEventKey.new()
	key.keycode = KEY_2
	key.pressed = true
	key.shift_pressed = true
	key.unicode = 64
	bench._input(key)
	check(machine.active.get("face", {}).get("glyph") == "@",
		"Shifted punctuation uses the physical number key")
	if failures == 0:
		print("Serena verified: physical contact, both pitches, both ends, replay, interlocks, and overstrikes.")
	quit(1 if failures else 0)
