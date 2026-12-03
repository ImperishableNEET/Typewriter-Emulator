extends "pointer.gd"
## End-to-end mounted-sheet pull followed by two powered lift-off strikes.
const Ink := preload("res://machines/serena/SerenaInk.gd")

func key(code: Key):
	for down in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
		event.pressed = down
		root.push_input(event, true)
	machine.tick(0.8)
	desk.refresh_display()

func sample() -> Image:
	var ink = view.paper_ink
	var image: Image = ink.texture.get_image()
	var baseline_px := roundi(desk.sheet.source_baseline)
	var top := roundi(ink.first_line * Ink.LINE_PIXELS) - baseline_px
	var point := Vector2i(0, roundi(machine.line * Ink.LINE_PIXELS))
	var out := Image.create(64, 64, false, Image.FORMAT_RGBA8)
	out.blit_rect(image, Rect2i(point - Vector2i(32, 32) - Vector2i(ink.left_pixel, top), out.get_size()), Vector2i.ZERO)
	return out

func coverage(im: Image) -> float:
	var sum := 0.0
	for y in im.get_height():
		for x in im.get_width():
			sum += im.get_pixel(x,y).a
	return sum

func capture(image: Image, name: String):
	var folder := OS.get_environment("SERENA_PULL_PROOF")
	if not folder.is_empty(): image.save_png(folder.path_join(name + ".png"))

func run():
	if OS.get_environment("SERENA_TEST_PROFILE") != "isolated":
		quit(2)
		return
	desk = Desk.instantiate()
	root.add_child(desk)
	current_scene = desk
	desk.set_process(false)
	machine = desk.mechanism
	view = desk.view
	grab = view.pointer
	await process_frame
	await process_frame
	machine.set_power(true)
	machine.turn_platen(14)
	desk.locate(0)
	desk.refresh_display()
	key(KEY_M)
	var original := sample()
	capture(original, "original")
	var grip_angle: float = view.paper_top()-.12
	var grip_point: Vector3 = view.registered_paper_point(0.,grip_angle,view.SHEET_RADIUS)
	view.paper_flex.begin(view.sheet_node.to_global(grip_point))
	view.paper_flex.drag(Vector3(.18,.18,.1))
	var bent: Vector3 = view.registered_paper_point(0.,grip_angle,view.SHEET_RADIUS)
	check(bent.distance_to(grip_point)>.05 and view.paper_flex.registration_at(0.)==Vector2.ZERO,"Free end bends while the print line stays registered")
	key(KEY_INSERT)
	key(KEY_M)
	view.paper_flex.finish(false,true)
	var aligned := sample()
	check(coverage(aligned) < 0.01 and coverage(original) > 1, "Aligned correction clears this m")
	capture(aligned, "aligned")
	key(KEY_M)
	var top: float = view.paper_top()
	var world: Vector3 = view.registered_paper_point(0.0, top - 0.12, view.SHEET_RADIUS)
	var start: Vector2 = grab.screen_point(world)
	check(grab.pick(start).get("id") == "sheet", "Mounted sheet is reachable over the typed column")
	button(start, MOUSE_BUTTON_LEFT, true)
	var end := start
	var cm := Vector2.ZERO
	for step in range(1, 101):
		end = grab.screen_point(world + view.paper_direction() * step * 0.055)
		drag(end)
		desk.refresh_display()
		cm = view.paper_flex.registration_at(0.0)
		if cm.length() >= 0.025: break
	button(end, MOUSE_BUTTON_LEFT, false)
	key(KEY_INSERT)
	key(KEY_M)
	var residual := sample()
	capture(residual, "slipped")
	var fraction := coverage(residual) / maxf(coverage(original), 1.0)
	check(fraction > 0.005 and fraction < 0.995, "Shifted tape removes only part of the m")
	print("SERENA_PULL_CORRECTION slip_cm=", cm, " remaining=", fraction)
	machine.turn_platen((machine.MAX_LINE-machine.line)/machine.LINES_PER_PLATEN_TOOTH)
	desk.refresh_display()
	var deck_contact := false
	var farthest := 0.
	for i in 201:
		var a: float = lerpf(view.PAPER_RELEASE,view.paper_top(),float(i)/200.)
		var point: Vector3 = view.registered_paper_point(0.,a,view.SHEET_RADIUS)
		var back := -point.z
		if back>12.7 and back<16.85 and point.y<=16.22:
			deck_contact=true
			check(point.y>=16.0,"Supported sheet clears the rear deck")
		farthest=maxf(farthest,back)
	check(deck_contact and farthest>16.85,"Long sheet rests on the case and feeds past its rear edge")
	if failures == 0: print("SERENA_PULL_CORRECTION_POINTER_OK")
	quit(0 if failures == 0 else 1)
