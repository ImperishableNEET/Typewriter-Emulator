extends SceneTree

const SCENE := preload("res://machines/serena/SerenaDesk.tscn")
var failures := 0

func _initialize():
	call_deferred("run")

func check(condition: bool, explanation: String):
	if not condition:
		failures += 1
		push_error(explanation)

func run():
	var desk := SCENE.instantiate()
	root.add_child(desk)
	set_current_scene(desk)
	desk.set_process(false)
	desk.service_menu.get_popup().id_pressed.emit(desk.Service.SERVICE_ORDER.size()+3)
	var panel = desk.materials
	check(panel.visible and desk.menu_has_input(),"Materials blocks live typing")
	check(panel.areas.size()==86 and panel.areas.values().min()>0.,"All distinct faces have area")
	var original = panel.reading.text
	panel.fraction.value = 50
	check(original!=panel.reading.text,"Pressure responds to contact fraction")
	panel.hide()
	var machine = desk.mechanism
	desk.power_button.button_pressed = true
	var masks: Dictionary = desk.sheet.glyphs.duplicate()
	masks.merge(desk.sheet.inferred_glyphs)
	var atlas: Image = desk.sheet.atlas.get_image()
	for binding in machine.specification.keys.values():
		for face in binding:
			check(masks.has(face.glyph), "Atlas includes " + face.glyph)
			if masks.has(face.glyph):
				var cell: Array = masks[face.glyph]
				check(atlas.get_region(Rect2i(cell[0], cell[1], cell[2], cell[3])).get_used_rect().has_area(),
					"Face mask is nonempty")
	var reader_ink = desk.sheet.paper_ink
	var captured: Image = reader_ink.make_mask("C", atlas, desk.sheet.glyphs,
		desk.sheet.inferred_glyphs, int(desk.sheet.source_baseline))
	var reconstructed: Image = reader_ink.make_mask("X", atlas, desk.sheet.glyphs,
		desk.sheet.inferred_glyphs, int(desk.sheet.source_baseline))
	var specimen_cell: Array = desk.sheet.inferred_glyphs["X"]
	var printed := atlas.get_region(Rect2i(specimen_cell[0], specimen_cell[1], specimen_cell[2], specimen_cell[3]))
	check(reconstructed.get_data() == printed.get_data(), "Default reader keeps the same ink as the reconstructed strike")
	desk.glyph_sources.button_pressed = true
	var traced: Image = reader_ink.make_mask("X", atlas, desk.sheet.glyphs,
		desk.sheet.inferred_glyphs, int(desk.sheet.source_baseline))
	check(reconstructed.get_data() != traced.get_data(), "Source tracing is an optional tint")
	var trace_preserves_coverage := true
	for y in traced.get_height():
		for x in traced.get_width():
			trace_preserves_coverage = trace_preserves_coverage and traced.get_pixel(x, y).a == reconstructed.get_pixel(x, y).a
	check(trace_preserves_coverage, "Source tracing preserves ink coverage")
	check(captured.get_data() == reader_ink.make_mask("C", atlas, desk.sheet.glyphs,
		desk.sheet.inferred_glyphs, int(desk.sheet.source_baseline)).get_data(), "Source tracing preserves photographed ink")
	desk.glyph_sources.button_pressed = false
	check(reconstructed.get_data() == reader_ink.make_mask("X", atlas, desk.sheet.glyphs,
		desk.sheet.inferred_glyphs, int(desk.sheet.source_baseline)).get_data(), "Turning off tracing restores neutral ink")
	var view = desk.view
	for index in 44:
		check(view.parts.has("PrintKey_%02d" % index), "Printing cap is independently rigged")
	check(view.parts.has_all(["LeftShiftKey", "RightShiftKey", "LockKey"]), "Shift caps and lock are rigged")
	desk.set_print_depth("m", 0.55, "test")
	machine.tick(1.0)
	desk.refresh_display()
	check(machine.impressions.is_empty(), "Partial key travel leaves the clutch idle")
	var cap: Node3D = view.parts.get("PrintKey_%02d" % view.PRINT_KEY_ORDER.find("m"))
	if cap:
		check(cap.position.y < view.rest["PrintKey_%02d" % view.PRINT_KEY_ORDER.find("m")].origin.y,
			"Partial travel moves the actual cap")
	var lever: Node3D = view.parts.SelectorKeylever
	check(absf(lever.rotation_degrees.x) > 1.0, "Partial M travel also moves its keylever")
	var audio_before: int = desk.machine_audio.cursor
	desk.set_print_depth("m", 0.8, "test")
	machine.tick(1.0)
	desk.set_print_depth("m", 1.0, "test")
	machine.tick(1.0)
	check(machine.impressions.size() == 1, "A held key prints once at engagement")
	var contact_sounds := 0
	for offset in posmod(int(desk.machine_audio.cursor) - audio_before, desk.machine_audio.voices.size()):
		var voice = desk.machine_audio.voices[(audio_before + offset) % desk.machine_audio.voices.size()]
		if voice.get_meta("action", "") == "print":
			contact_sounds += 1
	check(contact_sounds == 1, "One spatial print sound is triggered at contact")
	desk.set_print_depth("m", 0.0, "test")
	var before_tap: int = machine.impressions.size()
	desk.wooting.print_transitions.assign([Vector2(26, 0.78), Vector2(26, 0.0)])
	desk.consume_wooting_travel(false)
	machine.tick(1.0)
	check(machine.impressions.size() == before_tap + 1, "A complete analog tap between frames survives")
	desk.wooting.print_transitions.assign([Vector2(46, 0.9), Vector2(46, 0.0)])
	desk.consume_wooting_travel(true)
	machine.tick(1.0)
	check(machine.impressions.size() == before_tap + 1, "Analog shortcut travel cannot type a character")
	machine.strike("m")
	var shift_sounds := [0]
	machine.shift_engaged.connect(func(): shift_sounds[0] += 1)
	machine.set_shift(true)
	machine.tick(0.015)
	machine.set_shift(false)
	machine.tick(1.0)
	check(shift_sounds[0] == 0, "A Shift tap during interlock does not sound a powered shift")
	for side in [KEY_LOCATION_LEFT, KEY_LOCATION_RIGHT]:
		desk.engage_shift_lock()
		machine.tick(1.0)
		check(machine.shift_locked and is_equal_approx(machine.shift_position, 1.0), "Shift lock seats uppercase")
		desk.set_shift_input(side, true)
		check(not machine.shift_locked and machine.shift_requested, "Either Shift releases the lock and holds uppercase")
		desk.set_shift_input(side, false)
		machine.tick(1.0)
		check(is_zero_approx(machine.shift_position), "Releasing Shift returns to lowercase")
	if failures == 0:
		print("SERENA_ELEMENT_OK")
	quit(1 if failures else 0)
