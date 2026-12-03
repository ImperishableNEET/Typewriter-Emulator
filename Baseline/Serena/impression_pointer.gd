extends "paper_pointer.gd"

const Ink := preload("res://machines/serena/SerenaInk.gd")

func strike_at_depth(setting: int, depth: float) -> Dictionary:
	machine.set_impression_setting(setting)
	desk.set_model_key_depth("m", depth)
	desk.set_model_key_depth("m", 0.0)
	machine.tick(1.0)
	if machine.impressions.is_empty():
		check(false, "A key travel past the trip point prints")
		return {}
	return machine.impressions.back().duplicate()

func transfer(mark: Dictionary) -> Image:
	var ink := Ink.new()
	var marks: Array[Dictionary] = [mark]
	ink.update(marks, desk.sheet.atlas, desk.sheet.glyphs, desk.sheet.source_baseline, desk.sheet.inferred_glyphs)
	return ink.texture.get_image()

func coverage(image: Image) -> float:
	var amount := 0.0
	for y in image.get_height():
		for x in image.get_width():
			amount += image.get_pixel(x, y).a
	return amount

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
	desk.locate(0)
	view.camera_mode = 7
	desk.refresh_display()
	check(machine.impression_setting == 3, "Default is IBM's normal setting")
	click_key("impression_setting")
	check(machine.impression_setting == 4, "Click the actual grip to select the next detent")
	var at := hold("impression_setting")
	if at.is_finite():
		var axis: Vector2 = desk.paper_grab.actuation_axis
		var end := at - axis.normalized() * maxf(25.0, axis.length())
		drag(end)
		desk.refresh_display()
		check(machine.impression_setting == 4 and desk.paper_grab.preview.get("impression_setting", 4.0) < 1.1,
			"The released grip traverses the plate before seating")
		release(end)
	check(machine.impression_setting == 1, "Drag to the rear seats detent one")
	machine.set_power(true)
	desk.refresh_display()
	var previous := -1.0
	var previous_impact := -1.0
	var follower := -1.0
	for setting in range(1, 6):
		var mark := strike_at_depth(setting, 0.70)
		if mark.is_empty():
			quit(1)
			return
		var contact: float = machine.timing("contact")
		var almost: Dictionary = machine.pose(machine.last, contact - 0.001)
		var hit: Dictionary = machine.pose(machine.last, contact)
		var velocity := (float(hit.rocker) - float(almost.rocker)) / 0.001
		check(velocity > previous_impact and is_equal_approx(hit.rocker, 1.0), "Higher setting increases speed at the same contact plane")
		check(follower < 0.0 or is_equal_approx(almost.print_follower, follower), "All settings share the same cam profile")
		follower = almost.print_follower
		previous_impact = velocity
		var image := transfer(mark)
		var total := coverage(image)
		check(total > previous, "Successive detents deposit more film, setting %d" % setting)
		previous = total
		var stroke := strike_at_depth(setting, 1.0)
		check(transfer(stroke).get_data() == image.get_data(), "Additional key travel preserves the powered strike")
		if setting == 3:
			check(not mark.has("impression_setting"), "Normal strikes keep the legacy mark format")
			var legacy: Dictionary = {"position": mark.position, "line": mark.line, "face": mark.face}
			check(transfer(legacy).get_data() == image.get_data(), "Legacy marks retain their original transfer")
			var rect: Array = desk.sheet.glyphs[mark.face]
			var atlas: Image = desk.sheet.atlas.get_image()
			if atlas.is_compressed():
				atlas.decompress()
			var sample := atlas.get_region(Rect2i(rect[0], rect[1], rect[2], rect[3]))
			check(is_equal_approx(coverage(sample), total), "Normal transfer preserves the scanned typeface coverage")
	if failures == 0:
		print("SERENA_IMPRESSION_POINTER_OK")
	quit(0 if failures == 0 else 1)
