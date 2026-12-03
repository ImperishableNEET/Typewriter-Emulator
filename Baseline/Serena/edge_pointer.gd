extends "paper_pointer.gd"

func run():
	if OS.get_environment("SERENA_TEST_PROFILE") != "isolated":
		quit(2)
		return
	desk = Desk.instantiate()
	root.add_child(desk)
	set_current_scene(desk)
	desk.set_process(false)
	machine = desk.mechanism
	view = desk.view
	grab = view.pointer
	await process_frame
	await process_frame
	if view.service.cover_open:
		click_key("cover")
		machine.tick(1.0)
		view.advance_service(1.0, machine.motor.speed)
	desk.refresh_display()
	var at := hold("paper_edge_guide")
	if not at.is_finite():
		quit(1)
		return
	var guide: Node3D = view.parts.PaperEdgeGuide
	var rest_x := guide.position.x
	var original: float = machine.paper_offset
	var target := offset_from(at, Vector3.RIGHT * 1.8)
	drag(target)
	desk.refresh_display()
	check(guide.position.x > rest_x + 1.0 and is_zero_approx(machine.paper_edge_guide),
		"Dragging previews the guide position before commit")
	cancel(target)
	check(is_equal_approx(guide.position.x, rest_x) and is_zero_approx(machine.paper_edge_guide),
		"Cancelling restores both the guide mesh and its setting")
	at = hold("paper_edge_guide")
	drag(target)
	release(target)
	check(machine.paper_edge_guide > 1.0 and is_equal_approx(guide.position.x - rest_x, machine.paper_edge_guide),
		"Releasing commits the guide at the previewed position")
	check(is_equal_approx(machine.paper_offset, original) and is_equal_approx(view.paper_offset, original),
		"Adjusting the guide leaves the loaded sheet in place")
	machine.set_bail_open(true)
	machine.set_paper_released(true)
	machine.remove_sheet()
	desk.refresh_display()
	at = hold("loose_sheet")
	if not at.is_finite():
		quit(1)
		return
	var guided_drop: Vector2 = grab.screen_point(guide.global_position)
	drag(guided_drop)
	desk.refresh_display()
	check(desk.paper_grab.preview.get("guided", false) and is_equal_approx(
			view.loose_stock.position.x, machine.paper_edge_guide), "Loose sheet previews against the moved guide")
	cancel(guided_drop)
	check(not machine.paper_loaded and is_equal_approx(machine.paper_offset, original),
		"Cancelling a guided drop leaves the stock loose")
	hold("loose_sheet")
	drag(guided_drop)
	release(guided_drop)
	check(machine.paper_loaded and is_equal_approx(machine.paper_offset, machine.paper_edge_guide)
			and is_equal_approx(view.paper_offset, machine.paper_offset), "Guided drop registers the inserted sheet")
	if failures == 0:
		print("SERENA_EDGE_POINTER_OK")
	quit(0 if failures == 0 else 1)
