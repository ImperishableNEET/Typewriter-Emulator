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
	# The raised bonnet screens the rear selector from the operator's front view.
	if view.service.cover_open:
		click_key("cover")
		machine.tick(1.0)
		view.advance_service(1.0, machine.motor.speed)
	desk.refresh_display()
	machine.set_power(false)
	machine.set_copy_setting(0)
	desk.refresh_display()
	var nodes := {}
	for key in ["PlatenFeed", "IndexRatchet", "VariableKnob", "RightPlatenKnob", "PaperBail",
			"FeedRollFront", "FeedRollRear", "PlatenLatchLeft", "PlatenLatchRight"]:
		nodes[key] = view.parts[key].global_position
	var sheet_at: Vector3 = view.platen_paper.global_position
	var ink_at: Vector3 = view.platen_ink.global_position
	var guide_at: Vector3 = view.parts.PaperEdgeGuide.global_position
	var data := [machine.line, machine.position, machine.paper_offset, machine.platen_turn,
		machine.ratchet_turn, machine.impressions.duplicate(true)]
	view.camera_orbit.y = 0.45
	desk.refresh_display()
	var hand = desk.paper_grab
	var at := hold("copy_setting")
	if not at.is_finite():
		quit(1)
		return
	var pivot: Vector3 = view.parts.CopyControlLever.global_position
	var point: Vector3 = grab.pick(at).point
	var axis: Vector2 = grab.screen_point(pivot + (point - pivot).rotated(Vector3.RIGHT, deg_to_rad(-28))) - at
	var end := at + axis.normalized() * maxf(axis.length(), 90)
	drag(end)
	desk.refresh_display()
	check(hand.preview.get("copy_setting", 0) > 3.9 and machine.copy_setting == 0, "Rearward drag previews position E")
	var expected := Vector3.FORWARD * .20 * sin(deg_to_rad(28))
	for key in nodes:
		check(view.parts[key].global_position.distance_to(nodes[key] + expected) < .001,
			"Platen carriage moves " + key)
	check(view.platen_paper.global_position.distance_to(sheet_at + expected) < .001 and
		view.platen_ink.global_position.distance_to(ink_at + expected) < .001, "Paper and ink follow both platen ends")
	check(view.parts.PaperEdgeGuide.global_position.is_equal_approx(guide_at), "Center-cover edge guide stays fixed")
	cancel(end)
	check(machine.copy_setting == 0 and view.parts.PlatenFeed.global_position.is_equal_approx(nodes.PlatenFeed),
		"Cancel returns end plates and platen to A")
	at = hold("copy_setting")
	drag(end)
	release(end)
	check(machine.copy_setting == 4, "Mouse release commits E")
	var path := "user://copy-pointer-test.serena"
	check(desk.Session.save_file(path, machine, desk.archive), "Session saves at E")
	machine.set_copy_setting(0)
	check(desk.Session.load_file(path, machine, desk.archive) and machine.copy_setting == 4, "Session restores E")
	var legacy: Dictionary = desk.Session.read_document(path)
	legacy.state.erase("copy_setting")
	check(desk.Session.write_with_backup(path, JSON.stringify(legacy)), "Write legacy fixture")
	check(desk.Session.load_file(path, machine, desk.archive) and machine.copy_setting == 0, "Legacy session defaults to A")
	desk.refresh_display()
	for step in range(1, 5):
		click_key("copy_setting")
		desk.refresh_display()
		check(machine.copy_setting == step, "Click advances to detent " + str(step))
	check(data == [machine.line, machine.position, machine.paper_offset, machine.platen_turn,
		machine.ratchet_turn, machine.impressions], "Copy adjustment preserves paper, feed, carrier and marks")
	if failures == 0:
		print("SERENA_COPY_POINTER_OK")
	quit(0 if failures == 0 else 1)
