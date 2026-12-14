extends SceneTree

const Cycle := preload("res://machines/serena/SelectricCycle.gd")
var failed := false

func check(ok: bool, message: String):
	if not ok:
		push_error(message)
		failed = true

func _initialize():
	var hand := Cycle.new()
	var motor := Cycle.new()
	motor.set_power(true)
	motor.tick(1.0) # Compare the handwheel with a motor at operating speed.
	var counts := {"contacts": 0, "escapes": 0}
	hand.contacted.connect(func(_cycle): counts.contacts += 1)
	hand.escaped.connect(func(_cycle): counts.escapes += 1)
	check(not hand.strike("t"), "The power-off lockout blocks a print key")
	check(hand.turn_by_hand(40.0), "An idle service wheel turns the operational shaft")
	check(hand.operational_angle == 40.0 and hand.pose({}, 1.0).shaft == 0.0, "The sleeve remains at the stop")
	for cycle_index in 2:
		if cycle_index == 1:
			# Select uppercase under power, then compare the same case by hand.
			hand.set_power(true)
			for machine in [hand, motor]:
				machine.set_shift(true)
				machine.tick(1.0)
			hand.set_power(false)
			hand.tick(1.0)
		hand.hand_lockout_held = true
		check(hand.strike("t"), "The released keyboard trips the clutch")
		hand.hand_lockout_held = false
		check(motor.strike("t"), "The powered keyboard trips the clutch")
		check(not hand.strike("w"), "Releasing the lockout blocks a second key")
		hand.tick(4.0)
		check(hand.phase == 0.0, "A hand-tripped shaft waits for wheel travel")
		check(not hand.turn_by_hand(-12.0), "Reverse drag cannot unwind an impression")
		for increment in [30.0, 77.0, 28.0, 45.0]:
			hand.turn_by_hand(increment)
			motor.tick(increment / motor.drive_speed())
			var manual_pose := hand.pose(hand.active, hand.phase)
			var powered_pose := motor.pose(motor.active, motor.phase)
			for field in ["shaft", "rocker", "tilt", "rotate", "tilt_detent", "rotate_detent",
					"clutch_release", "check_pawl", "sleeve_lead"]:
				check(is_equal_approx(manual_pose[field], powered_pose[field]), "Shared manual and powered pose: " + field)
		check(hand.active.is_empty() and counts.contacts == cycle_index + 1 and counts.escapes == cycle_index + 1,
			"Exactly one contact and one escape per alternating stop")
		check(hand.pose({}, 1.0).shaft == (cycle_index + 1) * 180.0, "The shaft catches at the next shoulder")
		hand.turn_by_hand(230.0)
		hand.pose(hand.last, 0.86)
		check(hand.impressions.size() == cycle_index + 1 and hand.print_count == cycle_index + 1, "Idle travel and replay leave the page alone")
		var expected := "t" if cycle_index == 0 else "T"
		check(hand.impressions.back().face == expected and motor.impressions.back().face == expected,
			"Both drives print the same requested face")
		motor.tick(0.005)
	print("Cycle clutch baseline ", "failed" if failed else "passed")
	quit(1 if failed else 0)
