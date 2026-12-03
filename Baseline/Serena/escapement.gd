extends SceneTree

const DESK := preload("res://machines/serena/SerenaDesk.tscn")
var failures := 0

func _initialize():
	call_deferred("run")

func check(ok: bool, message: String):
	if not ok:
		failures += 1
		push_error(message)

func run():
	var desk = DESK.instantiate()
	root.add_child(desk)
	desk.set_process(false)
	var m = desk.mechanism
	var v = desk.view
	for pitch in [10, 12]:
		m.pitch = pitch
		var step := 12 if pitch == 10 else 10
		for hand in [false, true]:
			m.locate(0)
			m.set_power(not hand)
			m.tick(2.0)
			m.hand_lockout_held = hand
			check(m.strike("m"), "M engages")
			var record: Dictionary = m.active.duplicate(true)
			if hand:
				m.turn_by_hand(180 * .675)
			else:
				m.tick(m.cycle_duration(record) * .675)
			var lifted: Dictionary = m.pose(m.active, m.phase)
			check(lifted.escape_pawl > .95 and lifted.position == 0, "Pawl clears before carrier moves")
			v.set_pose(lifted)
			check(v.parts.ReturnEscapementPawl.position.z < v.rest.ReturnEscapementPawl.origin.z, "Pawl clears selected rack")
			var hold_phase: float = m.phase
			if hand:
				m.tick(1.0)
				check(m.phase == hold_phase, "Handwheel holds the trip")
				m.turn_by_hand(180)
			else:
				m.tick(1.0)
			var caught: Dictionary = m.pose(record, .70)
			check(caught.escape_pawl < .001 and is_equal_approx(caught.escape_slide, step), "Pawl catches one tooth before the carrier follows")
			v.set_pose(caught)
			var escaped_run: float = v.parts.EscapeRun.scale.x
			var return_run: float = v.parts.ReturnCordRun.scale.x
			v.set_pose(m.pose(record, 1.0))
			check(v.parts.EscapeRun.scale.x < escaped_run and v.parts.ReturnCordRun.scale.x > return_run, "Opposed cords exchange travel")
			check(m.position == step, "One selected-pitch space")
		m.set_power(true)
		m.tick(1)
		for key in ["m", "space"]:
			m.locate(step)
			m.strike("correct")
			m.tick(1)
			check(m.strike(key), "Correction follow-up engages")
			var inhibited: Dictionary = m.pose(m.active, .675)
			check(inhibited.escape_trigger > 0 and inhibited.escape_pawl == 0 and inhibited.escape_slide == 0, "Trigger bypasses torque bar")
			m.tick(1)
			check(m.position == 0 and not m.correction_armed, "Inhibited cycle restores without travel")
	if failures == 0:
		print("SERENA_ESCAPEMENT_OK")
	quit(1 if failures else 0)
