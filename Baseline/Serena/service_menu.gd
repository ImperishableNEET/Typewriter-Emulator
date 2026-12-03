extends SceneTree

const Desk := preload("res://machines/serena/SerenaDesk.tscn")
var desk
var failures := 0

func _initialize():
	call_deferred("run")

func check(condition: bool, description: String):
	if not condition:
		failures += 1
		push_error(description)

func click(point: Vector2):
	for pressed in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.button_mask = MOUSE_BUTTON_MASK_LEFT if pressed else 0
		event.position = point
		event.global_position = point
		event.pressed = pressed
		Input.parse_input_event(event)
		Input.flush_buffered_events()

func press_key(popup: PopupMenu, key: Key):
	for pressed in [true, false]:
		var event := InputEventKey.new()
		event.keycode = key
		event.pressed = pressed
		event.window_id = popup.get_window_id()
		Input.parse_input_event(event)
		Input.flush_buffered_events()

func choose(menu: MenuButton, prefix: String, pointer := false):
	var point := menu.get_global_rect().get_center()
	click(point)
	await process_frame
	var popup := menu.get_popup()
	check(popup.visible, "Opened " + menu.text)

	var index := -1
	for i in popup.item_count:
		if popup.get_item_text(i).begins_with(prefix):
			index = i
			break
	check(index >= 0, "Found row " + prefix)
	if index < 0:
		popup.hide()
		return
	if pointer:
		# Respect the popup opening grace period before selecting by mouse.
		await create_timer(0.45).timeout
		var origin := Vector2(popup.position)
		for y in range(1, popup.size.y, 3):
			var position := origin + Vector2(20, y)
			var motion := InputEventMouseMotion.new()
			motion.velocity = Vector2(0, 180)
			motion.relative = Vector2(0, 3)
			motion.position = position
			motion.global_position = position
			Input.parse_input_event(motion)
			Input.flush_buffered_events()
			if popup.get_focused_item() == index:
				click(position)
				break
	else:
		for i in index + 1:
			press_key(popup, KEY_DOWN)
		press_key(popup, KEY_ENTER)
	await process_frame
	check(not popup.visible, "Selected row " + prefix)
	if popup.visible:
		popup.hide()

func settle():
	desk.mechanism.tick(1.0)
	desk.view.advance_service(1.0, desk.mechanism.motor.speed)
	desk.refresh_display()

func run():
	if OS.get_environment("SERENA_TEST_PROFILE") != "isolated":
		quit(2)
		return
	root.size = Vector2i(1344, 824)
	desk = Desk.instantiate()
	root.add_child(desk)
	set_current_scene(desk)
	await process_frame
	await process_frame
	var service: MenuButton = desk.service_menu
	var loading: MenuButton
	var sheet: MenuButton
	for node in desk.find_children("*", "MenuButton", true, false):
		if node.text.begins_with("Load ribbon"):
			loading = node
		if node.text.begins_with("Sheet"):
			sheet = node
	var cassette_label: String = desk.view.service.action_label("cassette")
	desk.locate(0)
	desk.power_button.button_pressed = true
	settle()
	await choose(service, "Close cover")
	settle()
	check(not desk.view.service.cover_open, "Cover closes with an idle powered motor")
	desk.document_reader.hide()
	await choose(loading, "Ribbon load lever")
	check(desk.view.service.load_mode == "" and "motor" in desk.document_notice.text
		and desk.document_notice.is_visible_in_tree(), "Powered loading interlock stays visible with the reader hidden")
	await choose(service, cassette_label, true)
	check(not desk.view.service.away.has("cassette") and desk.service_prompt.visible
		and "motor" in desk.service_prompt.dialog_text, "Blocked cassette selection shows its interlock")
	await confirm_step("Switch motor off")
	check(not desk.mechanism.powered, "Prompt stops the motor")
	settle()
	await confirm_step("Open cover")
	check(desk.view.service.cover_open, "Prompt opens the cover")
	settle()
	await confirm_step(cassette_label)
	check(not desk.service_prompt.visible and desk.view.service.away.has("cassette"), "Prompt completes the requested removal")
	settle()
	await choose(service, desk.view.service.action_label("cassette"), true)
	check(not desk.view.service.away.has("cassette"), "Second service row refits the cassette with power off")
	settle()
	await choose(loading, "Ribbon load lever")
	check(desk.view.service.load_mode == "ribbon", "Unpowered loading row enters ribbon load")
	await choose(sheet, "Save session as")
	check(desk.document_dialog.visible and desk.document_action == "save", "Sheet menu opens Save session as")
	desk.document_dialog.hide()
	if failures == 0:
		print("SERENA_SERVICE_MENU_OK")
	quit(0 if failures == 0 else 1)

func confirm_step(caption: String):
	var ok: Button = desk.service_prompt.get_ok_button()
	check(ok.is_visible_in_tree() and ok.text == caption, "Prompt offers " + caption)
	if ok.is_visible_in_tree() and ok.text == caption:
		await process_frame
		var point := ok.get_global_rect().get_center() + Vector2(desk.service_prompt.position)
		click(point)
		await process_frame
