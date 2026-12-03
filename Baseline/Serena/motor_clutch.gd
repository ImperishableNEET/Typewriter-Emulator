extends SceneTree

const Cycle := preload("res://machines/serena/SelectricCycle.gd")
var failures := 0

func check(result: bool, label: String):
	if not result:
		push_error(label)
		failures += 1

func _initialize():
	call_deferred("verify")

func verify():
	var machine := Cycle.new()
	var motor = machine.motor
	machine.set_power(true)
	machine.tick(0.12)
	check(motor.angle > 0.0 and not motor.engaged and machine.operational_angle == 0.0,
		"Free rotor accelerates before either pawl can carry the stationary pulley")
	check(machine.strike("m"), "Key can trip the cycle clutch during run-up")
	machine.tick(0.08)
	check(motor.pawl > 0.0 and motor.pawl < 1.0 and machine.phase == 0.0 and machine.impressions.is_empty(),
		"Pawls swing before pickup while the tripped cycle shaft waits")
	machine.tick(0.18)
	check(motor.engaged and motor.pawl == 1.0 and machine.impressions.size() == 1,
		"Tooth pickup drives the waiting character through one print cycle")
	var shaft: float = machine.pose({}, 1.0).shaft
	var before: float = machine.operational_angle
	machine.tick(0.029)
	check(machine.operational_angle != before and machine.pose({}, 1.0).shaft == shaft,
		"Operational drive runs between characters while cycle shaft waits at the opposite shoulder")
	check(is_zero_approx(wrapf(motor.angle - machine.operational_angle - motor.pickup_offset, -180.0, 180.0)),
		"Pulley tooth matches pawl angle while transmitting torque")
	machine.set_power(false)
	before = machine.operational_angle
	machine.tick(0.06)
	check(motor.engaged and motor.speed < 1.0 and machine.operational_angle != before, "Drive coasts after power is cut")
	machine.tick(0.35)
	check(not motor.engaged and motor.pawl < 1.0 and motor.output_speed < motor.speed, "Pawls return as the belt decelerates independently")
	machine.tick(0.8)
	before = machine.operational_angle
	machine.tick(0.5)
	check(motor.speed == 0.0 and motor.pawl == 0.0 and machine.operational_angle == before, "Drive stops with pawls retracted")
	var rotor: float = motor.angle
	machine.turn_by_hand(70.0)
	check(motor.angle == rotor and machine.operational_angle != before, "Handwheel drives the pulley without back-driving the stopped rotor")
	machine.set_power(true)
	machine.tick(0.40)
	check(motor.engaged and is_zero_approx(wrapf(motor.angle - machine.operational_angle - motor.pickup_offset, -180.0, 180.0)), "Restart catches a tooth after the wheel has moved")
	var desk := preload("res://machines/serena/SerenaDesk.tscn").instantiate()
	root.add_child(desk)
	desk.set_process(false)
	var view = desk.view
	var ids := ["MotorClutchHub", "MotorClutchPawlA", "MotorClutchPawlB", "MotorClutchRatchet",
		"MotorClutchSpringA", "MotorClutchSpringB", "OperationalShaft", "OperationalBearing"]
	check(view.parts.has_all(ids), "Imported model includes both pawls, ratchet, springs, shaft and bearing")
	if view.parts.has_all(ids):
		view.camera_mode = 12
		desk.refresh_display()
		var bearing: Transform3D = view.parts.OperationalBearing.global_transform
		var rest_shaft: Transform3D = view.parts.CycleShaft.global_transform
		var rest_drive: Transform3D = view.parts.OperationalShaft.global_transform
		var rest_belt_mark: Transform3D = view.drive_belt.mark.global_transform
		desk.mechanism.set_power(true)
		desk.mechanism.tick(0.397)
		desk.refresh_display()
		check(view.camera.cull_mask == 4 and view.parts.MotorClutchRatchet.get_layer_mask_value(3),
			"Inspection isolates the motor pawls and pulley ratchet")
		for side in ["A", "B"]:
			var pawl_id: String = "MotorClutchPawl" + side
			var pivot: Node3D = view.parts[pawl_id]
			var expected: Basis = view.rest[pawl_id].basis * Basis(Vector3.RIGHT, deg_to_rad(-12.0))
			check(pivot.get_parent() == view.parts.MotorClutchHub and pivot.basis.is_equal_approx(expected),
				"Weighted pawl swings about its local pivot on rotating hub " + side)
			var spring: MeshInstance3D = view.parts["MotorClutchSpring" + side]
			check(spring.get_blend_shape_count() == 1 and spring.get_blend_shape_value(0) > 0.99,
				"Return spring extends with the moving weight " + side)
			check(view.camera.is_position_in_frustum(pivot.global_position), "Pawl appears inside inspection frame " + side)
		check(view.parts.OperationalBearing.global_transform.is_equal_approx(bearing)
			and view.parts.CycleShaft.global_transform.is_equal_approx(rest_shaft)
			and not view.parts.OperationalShaft.global_transform.is_equal_approx(rest_drive)
			and not view.drive_belt.mark.global_transform.is_equal_approx(rest_belt_mark),
			"Running model moves operational shaft and belt while bearing and idle cycle shaft rest")
		var capture := OS.get_environment("SERENA_MOTOR_CAPTURE")
		if not capture.is_empty():
			var viewport: SubViewport = view.get_child(0)
			viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
			for frame in 6:
				await process_frame
				await RenderingServer.frame_post_draw
			RenderingServer.force_draw(false)
			var picture := viewport.get_texture().get_image()
			check(picture.get_pixel(picture.get_width() / 2, picture.get_height() / 2).v > 0.05, "Native capture contains rendered geometry")
			check(picture.save_png(capture) == OK, "Screenshot saved")
	print("Motor clutch baseline ", "failed" if failures else "passed")
	quit(1 if failures else 0)
