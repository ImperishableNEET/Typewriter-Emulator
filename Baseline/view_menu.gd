extends SceneTree

const Shelf := preload("res://machines/MachineShelf.gd")
var failures := 0

func _initialize():
	call_deferred("verify")

func check(ok: bool, description: String):
	if not ok:
		failures += 1
		push_error(description)

func check_order(menu, machine: String):
	check(menu.get_item_text(0) == "Free camera", "%s lists Free camera first" % machine)
	check(menu.get_item_text(1) == "Internal overview", "%s lists Internal overview second" % machine)

func choose_option(menu: OptionButton, index: int):
	menu.select(index)
	menu.item_selected.emit(index)

func verify():
	if OS.get_environment("SERENA_TEST_PROFILE") != "isolated":
		push_error("Run with an isolated user directory")
		quit(2)
		return
	var godiva = load(Shelf.DESKS.godiva[1]).instantiate()
	root.add_child(godiva)
	check_order(godiva.camera_selector, "Godiva")
	check(godiva.camera_selector.selected == 0 and not godiva.machine.cut, "Godiva starts in free camera")
	await process_frame
	var rig = godiva.machine
	rig.update_camera()
	var motion := InputEventMouseMotion.new()
	motion.relative = Vector2(16, 8)
	motion.button_mask = MOUSE_BUTTON_MASK_MIDDLE
	var origin: Vector3 = rig.inspection.offset
	var yaw: float = rig.yaw
	rig._gui_input(motion)
	var pan: Vector3 = rig.inspection.offset - origin
	check(pan.length() > 0.001 and rig.yaw == yaw, "Middle-drag pans Godiva without orbiting")
	motion.button_mask = MOUSE_BUTTON_MASK_RIGHT
	motion.ctrl_pressed = true
	rig._gui_input(motion)
	check((rig.inspection.offset - origin).is_equal_approx(2 * pan) and rig.yaw == yaw, "Ctrl+right-drag gives the same pan")
	motion.ctrl_pressed = false
	rig._gui_input(motion)
	check(rig.yaw != yaw and (rig.inspection.offset - origin).is_equal_approx(2 * pan), "Plain right-drag orbits without panning")
	var f2 := InputEventKey.new()
	f2.physical_keycode = KEY_F2
	f2.pressed = true
	godiva._input(f2)
	check(godiva.camera_selector.selected == 1 and godiva.machine.cut, "Godiva F2 opens and selects overview")
	choose_option(godiva.camera_selector, 0)
	check(not godiva.machine.cut, "Godiva's View menu restores free camera")
	choose_option(godiva.camera_selector, 1)
	godiva._input(f2)
	check(godiva.camera_selector.selected == 0 and not godiva.machine.cut, "Godiva F2 closes a menu-opened overview")
	root.remove_child(godiva)
	godiva.free()

	var hilda = load(Shelf.DESKS.hilda[1]).instantiate()
	root.add_child(hilda)
	var hilda_menu: PopupMenu
	for button in hilda.find_children("*", "MenuButton", true, false):
		if button.text == "View ▾":
			hilda_menu = button.get_popup()
			break
	check(hilda_menu != null, "Hilda has a View menu")
	if hilda_menu != null:
		check_order(hilda_menu, "Hilda")
		hilda_menu.id_pressed.emit(hilda_menu.get_item_id(1))
		check(hilda.machine.overview_labels.visible, "Hilda's second entry opens overview")
		hilda_menu.id_pressed.emit(hilda_menu.get_item_id(0))
		check(not hilda.machine.overview_labels.visible, "Hilda's first entry leaves overview")
	root.remove_child(hilda)
	hilda.free()

	var serena = load(Shelf.SERENA_SCENE).instantiate()
	root.add_child(serena)
	var serena_menu: OptionButton = serena.view_selector
	check_order(serena_menu, "Serena")
	check(serena_menu.selected == 0 and serena.view.camera_mode == 0, "Serena starts in free camera")
	choose_option(serena_menu, 1)
	check(serena.view.camera_mode == serena.view.Overview.MODE, "Serena's second entry opens overview")
	choose_option(serena_menu, serena_menu.get_item_index(16))
	check(serena.view.camera_mode == 16, "Serena's paper-feed preset retains its ID")
	choose_option(serena_menu, 0)
	check(serena.view.camera_mode == 0, "Serena's first entry restores free camera")
	if failures == 0:
		print("Three-machine View menu baseline passed")
	quit(1 if failures else 0)
