extends "pointer.gd"

func run():
	if OS.get_environment("SERENA_TEST_PROFILE") != "isolated":
		quit(2)
		return
	desk = Desk.instantiate()
	root.add_child(desk)
	set_current_scene(desk)
	view = desk.view
	machine = desk.mechanism
	grab = view.pointer
	await process_frame
	await process_frame
	desk.set_process(false)
	desk.locate(0)
	view.camera_orbit = Vector2(-0.27, 0.1)
	desk.refresh_display()
	var original: Transform3D = view.camera.transform
	choose_view(view.Overview.MODE)
	check(view.clutch_labels.visible and view.service.away.is_empty(), "Overview exposes the installed train")
	for surface in view.parts.Cover.find_children("*", "MeshInstance3D", true, false):
		check(not surface.is_visible_in_tree() or (surface.layers & view.camera.cull_mask) == 0,
			"Hidden cover stays outside the pickable layers")
	desk.power_button.button_pressed = true
	machine.tick(1.0)
	desk.refresh_display()
	var key_at := key_pixel("m")
	check(key_at.is_finite(), "The M cap is exposed in the opening frame")
	if key_at.is_finite():
		click_through_window("m")
		machine.tick(1.0)
		check(machine.impressions.size() == 1 and machine.impressions[0].face == "m", "The exposed key prints once")
		desk.seek(machine.timing("contact"))
		desk.refresh_display()
		check(view.clutch_labels.active_parts.TypeElement and view.clutch_labels.active_parts.DriveMotor,
			"Parallel drive and print engagement appear at contact")
		desk.stop_replay()
	var overview = view.overview_keys
	var space_cap: Transform3D = view.parts.SpaceKey.transform
	var return_cam: Transform3D = view.parts.ReturnCam.transform
	var space_cam: Transform3D = view.parts.SpaceBackspaceCam.transform
	desk.strike_key("m")
	machine.tick(machine.cycle_duration(machine.active) * 0.15)
	desk.strike_key("space")
	desk.refresh_display()
	check(view.clutch_labels.active_parts.SpaceInterlockInterposer
		and not view.parts.SpaceKey.transform.is_equal_approx(space_cap),
		"Early Space moves the cap and identifies the blocked interposer")
	check(view.parts.SpaceBackspaceCam.transform.is_equal_approx(space_cam),
		"Stored Space waits with its operational cam stationary")
	machine.tick(machine.cycle_duration(machine.active) * 0.85)
	machine.tick(machine.cycle_duration(machine.active) * 0.5)
	desk.refresh_display()
	check(view.clutch_labels.active_parts.SpaceBackspaceFollower and
		not view.parts.SpaceBackspaceCam.transform.is_equal_approx(space_cam)
		and view.parts.ReturnCam.transform.is_equal_approx(return_cam),
		"The Space follower operates without turning the Return cam")
	machine.tick(1.0)
	check(overview.caps.size() == 44, "Every physical printing key has an overview cap")
	desk.strike_key("a")
	desk.refresh_display()
	check(overview.displayed.has("a"), "Starting A exposes its own train")
	var a: Dictionary = overview.trains.trains["a"]
	check(a.root.visible and a.lever.rotation.x > 0.0 and a.interposer.position.y < a.rest.y,
		"A depresses its lever and interposer")
	check(a.interposer.has_node("LugCommon") and a.fingers[0].visible, "The active train reaches the shared selector")
	machine.tick(1.0)
	desk.seek(machine.timing("contact"))
	desk.refresh_display()
	check(overview.displayed == ["a"], "Replay isolates the recorded A train at contact")
	desk.stop_replay()
	var partial := {"print_keys": {"[": 0.35, "l": 0.5}}
	overview.update(view, partial)
	for key in ["[", "l"]:
		var train: Dictionary = overview.trains.trains[key]
		check(train.root.visible and train.lever.rotation.x > 0 and train.interposer.position == train.rest,
			"A partial key stroke moves its lever before the powered selection")
		for surface in overview.caps[key]:
			check(surface.get_layer_mask_value(overview.LAYER), "Partial strokes expose complete caps and legends")
	overview.update(view, {})
	check(overview.displayed == ["a", "m"], "Partial strokes and replay preserve typed history")
	for key in ["s", "d", "s", "f"]:
		desk.strike_key(key)
		machine.tick(1.0)
	desk.refresh_display()
	check(overview.displayed == ["f", "s", "d"], "Exactly three distinct physical keys, newest first")
	check(not overview.trains.trains["m"].root.visible and not overview.trains.trains["m"].fingers[0].visible,
		"Eviction hides the whole mechanism")
	for key in ["w", "t", "m", "a", "["]:
		for surface in overview.caps[key]:
			check(not surface.get_layer_mask_value(overview.LAYER) and surface.get_layer_mask_value(1), "Eviction preserves exterior surfaces")
	var labels: CheckButton
	for key in ["backspace", "correct", "space"]:
		desk.strike_key(key)
		machine.tick(1.0)
		desk.seek(0.55)
		desk.refresh_display()
		var ids := []
		for entry in overview.captions:
			ids.append(entry[0])
		var key_id := "BackspaceKey" if key == "backspace" else "CorrectionKey" if key == "correct" else "SpaceKey"
		check(ids.has(key_id) and ids.has("EscapeTrigger" if key == "space" else "BackspaceRatchet"),
			"Overview identifies the input and driven mechanism for " + key)
		desk.stop_replay()
	for toggle in desk.find_children("*", "CheckButton", true, false):
		if toggle.text == "Part labels": labels = toggle
	if labels:
		labels.button_pressed = false
		desk.refresh_display()
	check(labels != null and not view.clutch_labels.visible, "Optional labels leave the overview geometry visible")
	choose_view(0)
	check(view.camera.transform.is_equal_approx(original) and view.camera.cull_mask == 1, "Returning restores the free camera")
	if failures == 0: print("SERENA_INTERNAL_OVERVIEW_OK")
	quit(1 if failures else 0)
