extends SceneTree

const DESK := preload("res://machines/serena/SerenaDesk.tscn")
var failures := 0

func _initialize():
	call_deferred("run")

func check(ok: bool, detail: String):
	if not ok:
		failures += 1
		push_error(detail)

func run():
	var desk = DESK.instantiate()
	root.add_child(desk)
	desk.set_process(false)
	var m = desk.mechanism
	var view = desk.view
	desk.locate(400)
	desk.set_motor_power(true)
	m.tick(1.0)
	var start_line: int = m.line
	check(m.strike("return"), "Return interposer tripped")
	var r: Dictionary = m.active.duplicate(true)
	var middle: Dictionary = m.pose(r, 0.5)
	var done: Dictionary = m.pose(r, 1.0)
	view.set_pose(middle)
	check(middle.return_latch > .99 and middle.position < 400 and middle.position > m.left_margin, "Latched travel toward margin")
	check(view.parts.ReturnWinding.get_blend_shape_count() == 1 and view.parts.ReturnWinding.get_blend_shape_value(0) > .99, "Shoe closes winding around pinion")
	var length_at_mid: float = view.parts.ReturnCordRun.scale.x
	var middle_drum: Basis = view.parts.ReturnDrum.basis
	view.set_pose(done)
	check(done.return_latch == 0.0 and done.position == m.left_margin and done.line == start_line + 1, "Left margin releases clutch after indexing")
	check(view.parts.ReturnCordRun.scale.x < length_at_mid and not view.parts.ReturnDrum.basis.is_equal_approx(middle_drum), "Driven drum winds up the shrinking cord run")
	check(view.parts.ReturnKeeper.transform != view.rest.ReturnKeeper, "Margin overbank moves keeper")
	m.tick(1.0)
	check(m.strike("return"), "Return operates while banked")
	var bank: Dictionary = m.pose(m.active, .5)
	check(bank.position == m.left_margin and bank.return_cam > 0 and bank.return_latch > 0, "Banked Return operates the cam without winding more cord")
	m.tick(1.0)
	desk.locate(400)
	check(m.set_express(true), "Express shoe starts travel")
	var exp_pose: Dictionary = m.pose(m.active, .5)
	check(exp_pose.return_drive > .99 and exp_pose.return_latch == 0 and exp_pose.feed_pawl == 0, "EXP uses its own shoe and leaves escapement and index alone")
	m.tick(m.cycle_duration(m.active) * .5)
	m.release_exp()
	check(m.position < 400 and m.position > m.left_margin and m.line == start_line + 2, "Releasing EXP midtravel holds its place on the typing line")
	check(m.strike("index"), "Index key accepted")
	var index: Dictionary = m.pose(m.active, .4)
	check(index.position == m.position and index.feed_pawl > 0 and index.return_drive == 0 and index.return_cam == 0, "Index advances the feed pawl alone")
	if failures == 0:
		print("SERENA_RETURN_DRIVE_OK")
	quit(1 if failures else 0)
