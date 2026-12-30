extends Control

const Shelf = preload("res://machines/MachineShelf.gd")
const Cycle = preload("res://machines/serena/SelectricCycle.gd")
const View = preload("res://machines/serena/SerenaView.gd")
const Sheet = preload("res://machines/serena/SerenaSheet.gd")
const Session = preload("res://machines/serena/SerenaSession.gd")
const Page = preload("res://machines/serena/SerenaPage.gd")
const Cap = preload("res://machines/serena/SerenaCap.gd")
const Wooting = preload("res://WootingTouch.gd")
const Audio = preload("res://machines/serena/SerenaAudio.gd")
const Service = preload("res://machines/serena/SerenaService.gd")
const ServiceGrab = preload("res://machines/serena/SerenaServiceGrab.gd")
const PaperGrab = preload("res://machines/serena/SerenaPaperGrab.gd")
const KEY_ROWS := ["1234567890-=", "qwertyuiop[", "asdfghjkl;'", "zxcvbnm,./"]
const PRINT_TRIP_DEPTH := 0.66
const PRINT_RESET_DEPTH := 0.26
const MODEL_SHIFT_IDS := {"left_shift": -2, "right_shift": -3}

var mechanism := Cycle.new()
var paper_grab := PaperGrab.new()
var service_grab := ServiceGrab.new()
var staged_stock_ready := false
var staged_marks: Array[Dictionary] = []
var view := View.new()
var sheet := Sheet.new()
var summary := Label.new()
var stage_label := Label.new()
var slider := HSlider.new()
var replay_button: Button
var rotate_offset_preview := CheckButton.new()
var rotate_offset_amount := HSlider.new()
var impressions_panel := VBoxContainer.new()
var spring_plot := Control.new()
var release_dialog: AcceptDialog
var spring_setting := OptionButton.new()
var slow_takeup_preview := CheckButton.new()
var copy_selector_trace: Button
var rate := 1.0
var paused := false
var pause_control: Button
var replay := false
var replay_running := false
var replay_phase := 0.0
var last_return_operation: Dictionary
var shift_keys: Dictionary
var power_button: Button
var pitch_selector: OptionButton
var view_selector: OptionButton
var key_buttons: Array[Button] = []
var scale_control := preload("res://machines/serena/MarginScale.gd").new()
var exp_keyboard := false
var clear_keyboard := false
var exp_sources: Dictionary = {}
var clear_sources: Dictionary = {}
var model_key_depths: Dictionary = {}
var model_latches: Dictionary = {}
var model_margin_side := ""
var model_margin_distance := 0.0
var paper_tools := HFlowContainer.new()
var paper_registration_label := Label.new()
var relax_bend_button: Button
var straighten_sheet_button: Button
var paper_button: Button
var spacing_selector: OptionButton
var detent_control: CheckButton
var bail_control: CheckButton
var paper_release_control: CheckButton
var new_sheet_button: Button
var postcard_button: Button
var pending_postcard := false
var variable_control: CheckButton
var replace_sheet_dialog := ConfirmationDialog.new()
var machine_profile := {"nickname": "Serena"}
var archive: Array[String] = []
var archive_index := -1
var document_reader: VBoxContainer
var page_preview: TextureRect
var glyph_sources: CheckButton
var reader_window: Window
var reader_toggle: Button
var browse_button: Button
var prior_page: Button
var next_page: Button
var full_sheet := false
var page_preview_dirty := true
var draft_page_renderer := Page.new()
var autosave := Timer.new()
var document_dialog := FileDialog.new()
var media_dialog := AcceptDialog.new()
var document_action := ""
var document_notice := Label.new()
var preserve_recovery_backup := false
var recovery_blocked := false
var original_quit_behavior := true
var quit_dialog := ConfirmationDialog.new()
var selector_readout := Label.new()
var print_caps: Array[Button] = []
var key_depths: Dictionary = {}
var digital_keys: Dictionary = {}
var analog_latches: Dictionary = {}
var wooting_blocked: Dictionary = {}
var wooting := Wooting.new()
var wooting_enabled := false
var wooting_needs_neutral := true
var shift_lock_button: Button
var analog_control: CheckButton
var audio_settings := {"volume": 1.0}
var machine_audio := Audio.new()
var handling_audio := preload("res://machines/serena/SerenaHandlingAudio.gd").new()
var materials := preload("res://machines/serena/SerenaMaterials.gd").new()
var service_menu := MenuButton.new()
var service_prompt := ConfirmationDialog.new()
var loaded_media := {}
var pending_service := ""
var service_step := ""
var desk_popups: Array[PopupMenu] = []

func _ready():
	original_quit_behavior = get_tree().auto_accept_quit
	get_tree().auto_accept_quit = false
	var backdrop := ColorRect.new()
	backdrop.color = Color("#18252d")
	add_child(backdrop)
	backdrop.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var padding := MarginContainer.new()
	add_child(padding)
	padding.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	for edge in ["top", "bottom", "left", "right"]:
		padding.add_theme_constant_override("margin_" + edge, 18)
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", 10)
	padding.add_child(body)
	var header := HFlowContainer.new()
	body.add_child(header)
	label(header, "Serena", 34)
	label(header, "IBM Correcting Selectric II", 19)
	Shelf.selector(header, "serena", switch_machine)
	setup_documents(header)
	load_startup_draft()
	var controls := HFlowContainer.new()
	body.add_child(controls)
	power_button = button(controls, "Power off")
	power_button.toggle_mode = true
	power_button.toggled.connect(set_motor_power)
	pitch_selector = options(controls, ["12 pitch", "10 pitch"], func(index: int):
		set_pitch(12 if index == 0 else 10))
	pitch_selector.select(0 if mechanism.pitch == 12 else 1)
	view_selector = options(controls, [],
		func(index: int): view.camera_mode = view_selector.get_item_id(index))
	preload("res://machines/CameraMenu.gd").populate(view_selector, 0, view.Overview.MODE, {
		1: "Carrier close-up", 2: "Side of platen", 3: "Selector cutaway", 4: "Tape path",
		5: "Service view", 6: "Drive cutaway", 7: "Consumable guides", 8: "Operator preset",
		9: "Multiple copy linkage", 10: "Impression linkage", 11: "Cycle clutch and handwheel",
		12: "Motor centrifugal clutch", 13: "Carrier return drive", 14: "Return clutch close-up",
		15: "Single-character escapement", 16: "Paper-feed service", view.DETENT_VIEW: "Type element detents",
		view.RIBBON_VIEW: "Ribbon lift and feed", view.BACKSPACE_VIEW: "Rotary backspace",
	})
	view_selector.tooltip_text = "Right-drag to orbit, Ctrl+right-drag or middle-drag to pan, scroll to zoom. Double right-click resets the view."
	var overview_labels := CheckButton.new()
	overview_labels.text = "Part labels"
	overview_labels.focus_mode = Control.FOCUS_NONE
	overview_labels.button_pressed = view.overview_labels_enabled
	controls.add_child(overview_labels)
	overview_labels.hide()
	overview_labels.toggled.connect(func(enabled: bool): view.overview_labels_enabled = enabled)
	view_selector.item_selected.connect(func(index: int):
		overview_labels.visible = view_selector.get_item_id(index) in [view.Overview.MODE, view.DETENT_VIEW, view.RIBBON_VIEW, view.BACKSPACE_VIEW])
	setup_service_menu(controls)
	setup_loading_menu(controls)
	add_child(service_prompt)
	service_prompt.dialog_hide_on_ok = false
	service_prompt.confirmed.connect(advance_service_prompt)
	service_prompt.visibility_changed.connect(func():
		if not service_prompt.visible:
			pending_service = "")
	options(controls, ["Real time", "¼ speed", "¹⁄₁₆ speed"], func(index: int): rate = [1.0, 0.25, 0.0625][index])
	button(controls, "Left test position", func(): locate(-600))
	button(controls, "Right test position", func(): locate(400))
	key_buttons.append(button(controls, "Index (Ctrl+Enter)", func(): strike_key(Cycle.INDEX_KEY)))
	key_buttons.append(button(controls, "Return (Enter)", func(): strike_key(Cycle.RETURN_KEY)))
	var pause := button(controls, "Pause live cycle")
	pause_control = pause
	pause.toggle_mode = true
	pause.toggled.connect(func(on: bool):
		paused = on
		machine_audio.set_action_paused(on)
		pause.text = "Resume live cycle" if on else "Pause live cycle")
	var step_button := button(controls, "Step live cycle", func():
		if not paused:
			pause.button_pressed = true
		if not replay:
			machine_audio.step_action(func():
				if mechanism.active.get("hand_driven", false):
					turn_hand_cycle(3.0)
				else:
					mechanism.tick(0.002)))
	step_button.tooltip_text = "Advance the paused mechanism and play the short sounds crossed by this step. Motor and travel audio stay paused."
	body.add_child(document_notice)
	document_notice.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var panels := HSplitContainer.new()
	panels.size_flags_vertical = SIZE_EXPAND_FILL
	body.add_child(panels)
	view.custom_minimum_size = Vector2(380, 275)
	view.size_flags_horizontal = SIZE_EXPAND_FILL
	view.size_flags_stretch_ratio = 2.2
	panels.add_child(view)
	document_reader = VBoxContainer.new()
	document_reader.size_flags_horizontal = SIZE_EXPAND_FILL
	document_reader.custom_minimum_size.x = 300
	panels.add_child(document_reader)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = SIZE_EXPAND_FILL
	document_reader.add_child(scroll)
	var reader := VBoxContainer.new()
	reader.size_flags_horizontal = SIZE_EXPAND_FILL
	reader.size_flags_vertical = SIZE_EXPAND_FILL
	scroll.add_child(reader)
	reader.add_child(impressions_panel)
	impressions_panel.size_flags_vertical = SIZE_EXPAND_FILL
	label(impressions_panel, "Impressions", 22)
	var pages := HFlowContainer.new()
	impressions_panel.add_child(pages)
	browse_button = button(pages, "Finished sheets", browse_stack)
	prior_page = button(pages, "‹", func(): show_archive(archive_index - 1))
	next_page = button(pages, "›", func(): show_archive(archive_index + 1))
	button(pages, "Full sheet", toggle_full_sheet)
	reader_toggle = button(pages, "Detach reader", toggle_reader)
	glyph_sources = CheckButton.new()
	glyph_sources.text = "Trace glyph sources"
	glyph_sources.focus_mode = Control.FOCUS_NONE
	glyph_sources.tooltip_text = "Show reconstructed glyphs in blue in the close reader"
	glyph_sources.toggled.connect(sheet.show_glyph_sources)
	pages.add_child(glyph_sources)
	impressions_panel.add_child(sheet)
	page_preview = Page.preview()
	impressions_panel.add_child(page_preview)
	page_preview.hide()
	view.media_inventory = mechanism.media_inventory
	view.setup(mechanism.specification.get("rig", {}), sheet.atlas, mechanism.specification.keys)
	if view.model_available:
		sheet.shared_ink = view.paper_ink
	mechanism.cycle_started.connect(view.overview_keys.record_cycle)
	restore_media()
	view.media_grab.state_changed.connect(func(): autosave.start())
	paper_grab.setup(self, view, mechanism)
	mechanism.medium_at_contact = sample_medium_at_contact
	view.paper_flex.restore(mechanism.paper_flex_state)
	view.pointer.paper = paper_grab
	service_grab.setup(self, view, mechanism)
	view.pointer.service_grab = service_grab
	view.service_grab = service_grab
	view.model_key_depth.connect(set_model_key_depth)
	view.model_margin_moved.connect(preview_model_margin)
	view.model_margin_finished.connect(finish_model_margin)
	mechanism.cycle_finished.connect(func(completed: Dictionary):
		if completed.key in [Cycle.RETURN_KEY, Cycle.EXP_KEY, Cycle.INDEX_KEY]:
			last_return_operation = completed.duplicate(true))
	machine_audio.setup(view, mechanism, audio_settings)
	handling_audio.setup(machine_audio, mechanism)
	service_grab.latch_operated.connect(handling_audio.play)
	label(impressions_panel, "Ruler in inches", 14)
	reader.add_child(summary)
	summary.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	reader.add_child(selector_readout)
	selector_readout.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	selector_readout.add_theme_color_override("font_color", Color("#b0d4dc"))
	rotate_offset_preview.text = "Preview fixed rotate offset"
	rotate_offset_preview.tooltip_text = "Compare a fixed indexing error in replay. The recorded cycle and sheet stay intact."
	rotate_offset_preview.focus_mode = FOCUS_NONE
	rotate_offset_preview.hide()
	reader.add_child(rotate_offset_preview)
	rotate_offset_amount.min_value = -5.0
	rotate_offset_amount.max_value = 5.0
	rotate_offset_amount.step = 0.05
	rotate_offset_amount.value = 1.0
	rotate_offset_amount.tooltip_text = "Fixed displacement from −5 to +5 teeth. For T try −5, −4 and +3."
	rotate_offset_amount.hide()
	reader.add_child(rotate_offset_amount)
	rotate_offset_amount.value_changed.connect(func(_value: float): refresh_display())
	rotate_offset_preview.toggled.connect(func(enabled: bool):
		if enabled:
			slow_takeup_preview.set_pressed_no_signal(false)
		refresh_display())
	slow_takeup_preview.text = "Rotate spring"
	slow_takeup_preview.tooltip_text = "Compare spring take-up with the skirt notch reached at detent entry. Estimated capture only."
	slow_takeup_preview.focus_mode = FOCUS_NONE
	slow_takeup_preview.hide()
	var spring_row := HBoxContainer.new()
	reader.add_child(spring_row)
	spring_row.add_child(slow_takeup_preview)
	spring_row.add_child(spring_setting)
	for caption in ["100% reference","50% weak","25% weak","0% detached","5% weak","1% weak"]:
		spring_setting.add_item(caption)
	spring_setting.select(2)
	spring_setting.focus_mode = FOCUS_NONE
	spring_setting.tooltip_text = "Assumed preload. IBM checks 1⅞–2 lb at the shift arm on half-cycled lowercase m with the head removed. Tape tension is relative."
	spring_setting.hide()
	spring_setting.item_selected.connect(func(_i): refresh_display())
	slow_takeup_preview.toggled.connect(func(enabled: bool):
		if enabled:
			rotate_offset_preview.set_pressed_no_signal(false)
		refresh_display())
	spring_plot.custom_minimum_size.y = 66
	spring_plot.tooltip_text = "Gold shows commanded rotation, mint shows the head. The gap includes tape slack and detent correction. Vertical line follows the replay."
	spring_plot.draw.connect(draw_spring)
	reader.add_child(spring_plot)
	copy_selector_trace = button(reader, "Copy selector trace", copy_replay_selector_trace)
	copy_selector_trace.tooltip_text = "Copy the modeled selector positions and detent travel through this replay as CSV."
	copy_selector_trace.hide()
	body.add_child(scale_control)
	scale_control.moved.connect(func(side: String, position: int):
		if service_active():
			return
		stop_replay()
		mechanism.set_margin(side, position))
	var horizontal := HFlowContainer.new()
	body.add_child(horizontal)
	var paper_controls := button(horizontal, "Paper controls")
	paper_controls.toggle_mode = true
	paper_controls.toggled.connect(func(open: bool): paper_tools.visible = open)
	body.add_child(paper_tools)
	setup_paper_controls()
	for pair in [["Space", "space"], ["Tab", "tab"], ["Set tab (Ctrl+=)", "tab_set"], ["Margin release (\\)", "margin_release"]]:
		var control := button(horizontal, pair[0], func(): strike_key(pair[1]))
		if pair[1] in [Cycle.SPACE_KEY, Cycle.TAB_KEY]:
			key_buttons.append(control)
	var clear_button := button(horizontal, "Clear tab (Ctrl+−)")
	clear_button.button_down.connect(func(): set_clear(true))
	clear_button.button_up.connect(func(): set_clear(false))
	var exp_button := button(horizontal, "EXP (hold Ctrl+Backspace)")
	exp_button.button_down.connect(func(): set_exp(true))
	exp_button.button_up.connect(func(): set_exp(false))
	key_buttons.append(exp_button)
	var keys := HFlowContainer.new()
	body.add_child(keys)
	var shift := button(keys, "Shift")
	shift.button_down.connect(func():set_shift_input(-1, true))
	shift.button_up.connect(func():set_shift_input(-1, false))
	shift_lock_button = button(keys, "Shift Lock (F6)", engage_shift_lock)
	shift_lock_button.toggle_mode = true
	var key_faces: Dictionary = mechanism.specification.get("keys", {})
	for row in KEY_ROWS:
		for key in row:
			if key_faces.has(key):
				var caption: String = key.to_upper()
				if key == "[":
					caption = "%s / %s" % [key_faces[key][0].glyph, key_faces[key][1].glyph]
				var cap := Cap.new()
				cap.text = caption
				cap.tooltip_text = "Click to strike or drag down to control key travel"
				cap.focus_mode = Control.FOCUS_NONE
				keys.add_child(cap)
				cap.depth_changed.connect(func(depth: float): set_print_depth(key, depth, "pointer"))
				print_caps.append(cap)
				key_buttons.append(cap)
	key_buttons.append(button(keys, "Backspace", func():strike_key(Cycle.BACKSPACE_KEY)))
	key_buttons.append(button(keys, "Correct (Insert)", func():strike_key(Cycle.CORRECT_KEY)))
	var analog := CheckButton.new()
	analog_control = analog
	analog.text = "Wooting"
	analog.tooltip_text = "Use Wooting key travel for powered character engagement"
	analog.focus_mode = FOCUS_NONE
	keys.add_child(analog)
	analog.toggled.connect(set_wooting)
	var mute := CheckButton.new()
	mute.text = "Mute"
	mute.focus_mode = Control.FOCUS_NONE
	keys.add_child(mute)
	mute.toggled.connect(func(on: bool): audio_settings.volume = 0.0 if on else 1.0)
	var playback := HBoxContainer.new()
	body.add_child(playback)
	replay_button = button(playback, "Replay last cycle", replay_last)
	button(playback, "Live view", stop_replay)
	slider.size_flags_horizontal = SIZE_EXPAND_FILL
	slider.focus_mode = FOCUS_NONE
	slider.max_value = 1.0
	slider.step = 0.001
	slider.value_changed.connect(seek)
	playback.add_child(slider)
	stage_label.custom_minimum_size.x = 270
	playback.add_child(stage_label)
	refresh_display()
	for control in find_children("*", "BaseButton", true, false):
		if control is MenuButton or control is OptionButton:
			desk_popups.append(control.get_popup())
	if not mechanism.paper_loaded and mechanism.impressions.is_empty() and not archive.is_empty():
		show_archive(archive.size() - 1)

func _exit_tree():
	wooting.clean_up()
	get_tree().auto_accept_quit = original_quit_behavior

func sample_medium_at_contact(medium: String) -> Vector2:
	var at := mechanism.timing("contact")
	return view.media_contact_coverage(medium, mechanism.pose(mechanism.active, at))

func setup_service_menu(controls: Control):
	service_menu.text = "Service parts ▾"
	service_menu.focus_mode = Control.FOCUS_NONE
	service_menu.tooltip_text = "Open or close the cover. Switch off the motor to remove assemblies."
	controls.add_child(service_menu)
	var popup := service_menu.get_popup()
	var ids := Service.SERVICE_ORDER
	for index in ids.size():
		popup.add_check_item(view.service.action_label(ids[index]), index)
	popup.add_separator()
	add_child(materials)
	popup.add_item("Center carrier for service", ids.size() + 1)
	popup.add_item("Move margin stops to track ends", ids.size() + 2)
	popup.add_item("Materials · type element",ids.size()+3)
	popup.add_item("Shift release test · T → t",ids.size()+4)
	popup.add_item("Simulated repair · rotate mechanism",ids.size()+5)
	popup.add_item("IBM spring scale · lowercase m",ids.size()+8)
	popup.add_item("Spring vs uniform friction",ids.size()+7)
	popup.add_item("Keyboard repair check · 88 faces",ids.size()+6)
	popup.about_to_popup.connect(func():
		for index in ids.size():
			var id: String = ids[index]
			popup.set_item_checked(index, view.service.cover_open if id == "cover" else view.service.away.has(id))
			popup.set_item_text(index, view.service.action_label(id))
			popup.set_item_tooltip(index, service_blocker(id)))
	popup.id_pressed.connect(func(index: int):
		if index == ids.size()+8:
			scale_test()
		elif index == ids.size()+7:
			torque_test()
		elif index == ids.size()+6:
			keyboard_test()
		elif index == ids.size()+5:
			repair_test()
		elif index == ids.size()+4:
			shift_test()
		elif index == ids.size()+3:
			materials.inspect()
		elif index == ids.size() + 1:
			locate(0)
			if mechanism.position == 0 and not service_active():
				document_notice.text = "Carrier centered"
		elif index == ids.size() + 2:
			if service_active():
				document_notice.text = "Restore the service assemblies before moving the margin stops"
			else:
				mechanism.set_margin("left", Cycle.MIN_POSITION)
				mechanism.set_margin("right", Cycle.MAX_POSITION)
				document_notice.text = "Margin stops moved to both track ends"
		elif index >= 0 and index < ids.size():
			select_service_part(ids[index]))

func select_service_part(id: String):
	if service_request(id):
		if id == "element":
			service_grab.latch_open = view.service.away.has("element")
			service_grab.element_angle = 0.0
		return
	pending_service = id
	service_prompt.title = view.service.action_label(id)
	refresh_service_prompt()
	service_prompt.popup_centered()

func refresh_service_prompt():
	var reason := service_blocker(pending_service)
	var caption := ""
	service_step = ""
	if reason.is_empty():
		service_step = "requested"
		caption = view.service.action_label(pending_service)
	elif paused and (not mechanism.active.is_empty() or mechanism.motor.speed > 0.02 or mechanism.motor.output_speed > 0.02):
		service_step = "resume"
		caption = "Resume live cycle"
		reason = "Resume the paused mechanism so it can settle for service."
	elif mechanism.powered and pending_service != "cover":
		service_step = "power"
		caption = "Switch motor off"
	elif not mechanism.powered and not mechanism.active.is_empty() and not mechanism.active.get("hand_driven", false) and not service_active() and mechanism.motor.speed <= 0.02:
		service_step = "finish_cycle"
		caption = "Switch motor on"
		reason = "The interrupted cycle must finish before service."
	elif reason == "Open the cover for access":
		service_step = "cover"
		caption = "Open cover"
	elif reason == "Center the carrier before pivoting the paper table" and not service_active():
		service_step = "center"
		caption = "Center carrier"
	elif reason == "Move both margin stops clear of the carrier" and not service_active():
		service_step = "margins"
		caption = "Move stops to track ends"
	service_prompt.dialog_text = reason if not reason.is_empty() else "The machine is ready for this operation."
	var ok := service_prompt.get_ok_button()
	ok.visible = not service_step.is_empty()
	ok.text = caption
	service_prompt.get_cancel_button().text = "Close"

func advance_service_prompt():
	match service_step:
		"resume": pause_control.button_pressed = false
		"power": set_motor_power(false)
		"finish_cycle": set_motor_power(true)
		"cover": service_request("cover")
		"center": locate(0)
		"margins":
			mechanism.set_margin("left", Cycle.MIN_POSITION)
			mechanism.set_margin("right", Cycle.MAX_POSITION)
		"requested":
			var id := pending_service
			service_prompt.hide()
			select_service_part(id)
			return
	refresh_service_prompt()

func menu_has_input() -> bool:
	if is_instance_valid(release_dialog) and release_dialog.visible: return true
	if materials.visible: return true
	if service_prompt.visible:
		return true
	for popup in desk_popups:
		if popup.visible:
			return true
	return false

func service_blocker(id: String) -> String:
	if id == "cover" and view.service.cover_open and service_grab.latch_open:
		return "Close the typeball latch before closing the cover"
	if id == "cover" and view.service.cover_open and view.service.platen_latches.values().has(true):
		return "Lock both platen latches before closing the cover"
	if id != "cover" and maxf(mechanism.motor.speed, mechanism.motor.output_speed) > 0.02:
		return "Switch off the motor and let the drive stop" if mechanism.powered else "Wait for the motor and belt to stop coasting"
	var remove := not view.service.cover_open if id == "cover" else not view.service.away.has(id)
	return view.service.obstruction(id, remove, mechanism)

func service_request(id: String, by_hand := false) -> bool:
	var action: String = view.service.action_label(id)
	var blocker := service_blocker(id)
	if blocker.is_empty():
		blocker = view.service.request(id, mechanism, by_hand)
	if not blocker.is_empty():
		document_notice.text = blocker
		return false
	stop_replay()
	if id == "cover":
		document_notice.text = "Cover open" if view.service.cover_open else "Cover closed"
	elif Service.CABINET_CONTROLS.has(id) or id == "rotate_spring":
		document_notice.text = action
	else:
		document_notice.text = "%s %s" % [Service.PARTS[id].label,
			"parked" if view.service.away.has(id) else "refitted"]
	autosave.start()
	handling_audio.service_action(id, not view.service.cover_open if id == "cover" else not view.service.away.has(id))
	return true

func setup_loading_menu(controls: Control):
	var menu := MenuButton.new()
	menu.text = "Load ribbon & tape ▾"
	menu.focus_mode = Control.FOCUS_NONE
	controls.add_child(menu)
	var popup := menu.get_popup()
	for name in ["Center carrier", "Ribbon load lever", "Tape load lever", "Ribbon cassette",
			"Correction supply spool", "Correction take-up spool", "Thread next guide",
			"Inspect installed media…", "Fit fresh ribbon cassette", "Fit fresh correction supply"]:
		popup.add_item(name)
	popup.id_pressed.connect(on_loading_menu)
	media_dialog.title = "Serena ribbon and correction tape"
	media_dialog.exclusive = true
	add_child(media_dialog)

func on_loading_menu(id: int):
	match id:
		0:
			locate(0)
		1, 2:
			request_load("ribbon" if id == 1 else "tape")
		3, 4, 5:
			var medium := "ribbon" if id == 3 else "tape"
			if view.service.load_mode == medium:
				service_request(["cassette", "supply", "takeup"][id - 3])
			else:
				document_notice.text = "Move the %s load lever to load first" % medium
		6:
			thread_consumable()
		7:
			inspect_installed_media()
		8,9:
			fit_fresh_medium("ribbon" if id == 8 else "tape")

func inspect_installed_media():
	var inventory = mechanism.media_inventory
	var lines := PackedStringArray([inventory.describe()])
	var paths := {"ribbon":"Film ribbon","tape":"Lift-off tape"}
	for kind in paths:
		var entry: Dictionary = inventory.entries[kind]
		var runs := view.media_grab.runs(kind)
		var loose_cm := 0.
		for run in runs: loose_cm += float(run.excess)
		var mounted := "threaded" if view.media_grab.installed(kind) else "%d/5 threading steps" % int(view.service.threaded[kind])
		var removed := []
		for part in (["cassette"] if kind=="ribbon" else ["supply","takeup"]):
			if view.service.away.has(part): removed.append(part)
		if not removed.is_empty(): mounted = "%s removed" % ", ".join(removed)
		lines.append("")
		lines.append("%s · %s · %.2f mm slack" % [paths[kind],mounted,loose_cm*10.])
		var last: Dictionary = inventory.last_contact(kind)
		var addresses := "Current roll advance %.1f mm" % (float(inventory.quantities(kind).advanced_cm)*10.)
		if not last.is_empty():
			addresses += " · last contact at step %d" % (int(last.step)-int(entry.origin_step))
			if kind=="ribbon": addresses += ", track %d" % (int(last.track)+1)
		else: addresses += " · no recorded contact on this roll"
		lines.append(addresses)
	media_dialog.dialog_text = "\n".join(lines)
	media_dialog.popup_centered()

func fit_fresh_medium(kind: String):
	var part := "cassette" if kind=="ribbon" else "supply"
	if view.service.load_mode!=kind or not view.service.away.has(part):
		document_notice.text = "Move the ribbon load lever to load and lift the cassette first" if kind=="ribbon" else "Move the tape load lever to load and lift the supply spool first"
		return
	if service_request(part) and mechanism.replace_medium(kind):
		for solver in view.media_grab.runs(kind): solver.clear()
		document_notice.text = "Fresh cassette seated. " + view.service.threading_hint() if kind=="ribbon" else "Fresh correction supply seated. " + view.service.threading_hint()
		autosave.start()

func request_load(medium: String) -> bool:
	if maxf(mechanism.motor.speed, mechanism.motor.output_speed) > 0.02:
		document_notice.text = "Switch off the motor and let the drive stop"
		return false
	var blocker := view.service.load_request(medium, mechanism)
	if not blocker.is_empty():
		document_notice.text = blocker
		return false
	stop_replay()
	document_notice.text = "Load lever returned to type" if view.service.load_mode.is_empty() else (
		"Lift or refit the ribbon cassette" if medium == "ribbon" else "Lift the correction supply spool first")
	autosave.start()
	handling_audio.play("latch", "RibbonLoadLever" if medium == "ribbon" else "TapeLoadLever")
	return true

func thread_consumable() -> bool:
	var medium: String = view.service.load_mode
	var old_step := int(view.service.threaded.get(medium, 0))
	var blocker := view.service.thread_next()
	document_notice.text = view.service.threading_hint() if blocker.is_empty() else blocker
	if blocker.is_empty() and old_step != int(view.service.threaded.get(medium, 0)):
		autosave.start()
		handling_audio.play("slide", "RibbonLift" if medium == "ribbon" else "CorrectionLift")
	return blocker.is_empty()

func setup_documents(header: Control):
	var menu := MenuButton.new()
	menu.text = "Sheet ▾"
	menu.focus_mode = Control.FOCUS_NONE
	header.add_child(menu)
	var popup := menu.get_popup()
	for item in ["Finish sheet", "Open session…", "Save session as…", "Export PNG…", "Export PDF…"]:
		popup.add_item(item)
	popup.id_pressed.connect(func(id: int):
		if id == 0:
			finish_sheet()
		else:
			open_document_dialog(["open", "save", "png", "pdf"][id - 1]))
	add_child(autosave)
	autosave.one_shot = true
	autosave.wait_time = 0.55
	autosave.timeout.connect(save_draft)
	mechanism.changed.connect(func():
		if not mechanism.powered:
			exp_sources.clear()
		autosave.start())
	mechanism.contacted.connect(func(_cycle): page_preview_dirty = true)
	add_child(document_dialog)
	document_dialog.access = FileDialog.ACCESS_FILESYSTEM
	document_dialog.file_selected.connect(document_file_selected)
	quit_dialog.title = "Quit without saving Serena’s draft?"
	quit_dialog.dialog_text = "The draft could not be saved. Stay here to use Save session as, or quit without saving these changes."
	quit_dialog.ok_button_text = "Quit without saving"
	add_child(quit_dialog)
	quit_dialog.confirmed.connect(quit_desk)

func load_startup_draft():
	if Session.load_file(Session.AUTOSAVE_PATH, mechanism, archive, loaded_media):
		return
	if Session.load_file(Session.AUTOSAVE_PATH + ".bak", mechanism, archive, loaded_media):
		preserve_recovery_backup = true
		document_notice.text = "Recovered the backup"
	elif FileAccess.file_exists(Session.AUTOSAVE_PATH) or FileAccess.file_exists(Session.AUTOSAVE_PATH + ".bak"):
		recovery_blocked = true
		document_notice.text = "Recovery failed. Use Save session as."

func snapshot_media() -> Dictionary:
	# A switch or explicit save can immediately follow a winding cycle,
	# before the next rendered frame has advanced the loose runs.
	view.media_grab.observe(mechanism.pose({},1.))
	return {"service":view.service.media_state(),"slack":view.media_grab.snapshot()}

func restore_media():
	view.service.restore_media_state(loaded_media.get("service",{}))
	var pose: Dictionary = mechanism.pose({},1.)
	view.media_grab.restore(loaded_media.get("slack",{}),pose.ribbon_material_step,pose.tape_material_step)

func settle_document() -> bool:
	stop_replay()
	if not view.media_grab.medium.is_empty():
		view.pointer.finish(false)
	else:
		view.pointer.cancel()
	exp_sources.clear()
	clear_sources.clear()
	mechanism.release_exp()
	mechanism.set_tab_clear(false)
	mechanism.tick(2.0)
	if mechanism.active.get("hand_driven", false):
		document_notice.text = "Turn the handwheel until the cycle shaft reaches its next stop"
		return false
	if not mechanism.active.is_empty():
		document_notice.text = "Switch the motor on to finish the interrupted cycle"
		return false
	return true

func save_draft() -> bool:
	if recovery_blocked:
		document_notice.text = "Recovery failed. Use Save session as."
		return false
	if mechanism.has_pending_motion():
		autosave.start()
		return false
	if Session.save_file(Session.AUTOSAVE_PATH, mechanism, archive, preserve_recovery_backup, snapshot_media()):
		preserve_recovery_backup = false
		return true
	document_notice.text = "Draft save failed"
	return false

func finish_sheet():
	if not settle_document():
		return
	if mechanism.impressions.is_empty():
		document_notice.text = "Type on a sheet before finishing it"
		return
	var image := Page.render(sheet, mechanism.impressions)
	if image == null or image.is_empty():
		document_notice.text = "Could not render the sheet"
		return
	var marks := mechanism.impressions.duplicate(true)
	var prior: Dictionary = mechanism.last.duplicate(true)
	var mounted := mechanism.paper_loaded
	var previous_flex: Dictionary = mechanism.paper_flex_state.duplicate(true)
	var registration := Vector3(mechanism.paper_offset, mechanism.line, mechanism.paper_skew)
	var png := image.save_png_to_buffer()
	if png.is_empty():
		document_notice.text = "Could not encode the sheet"
		return
	archive.append(Marshalls.raw_to_base64(png))
	mechanism.impressions.clear()
	mechanism.last.clear()
	mechanism.paper_loaded = false
	mechanism.paper_flex_state = {}
	view.paper_flex.restore({})
	mechanism.line = 0.0
	mechanism.paper_offset = 0.0
	mechanism.paper_skew = 0.0
	if not save_draft():
		archive.pop_back()
		mechanism.impressions.assign(marks)
		mechanism.last = prior
		mechanism.paper_loaded = mounted
		mechanism.paper_flex_state = previous_flex
		view.paper_flex.restore(previous_flex)
		mechanism.paper_offset = registration.x
		mechanism.line = registration.y
		mechanism.paper_skew = registration.z
		return
	show_archive(archive.size() - 1)
	document_notice.text = "Sheet placed on the stack"

func show_archive(index: int):
	archive_index = clampi(index, -1, archive.size() - 1)
	page_preview_dirty = true
	refresh_page()

func browse_stack():
	show_archive(archive.size() - 1 if archive_index < 0 else -1)

func toggle_full_sheet():
	full_sheet = not full_sheet
	show_archive(-1)

func refresh_page():
	var reading_archive := archive_index >= 0
	browse_button.text = "Draft" if reading_archive else "Stack (%d)" % archive.size()
	browse_button.disabled = archive.is_empty()
	prior_page.visible = reading_archive
	next_page.visible = reading_archive
	prior_page.disabled = archive_index <= 0
	next_page.disabled = archive_index + 1 >= archive.size()
	var preview := reading_archive or full_sheet
	page_preview.visible = preview
	sheet.visible = not preview
	glyph_sources.visible = not preview
	if preview and page_preview_dirty:
		var image := Session.decode_page(archive[archive_index]) if reading_archive else draft_page_renderer.image(sheet, sheet.marks, 4)
		if reading_archive and image and not image.is_empty():
			image.resize(image.get_width() / 4, image.get_height() / 4, Image.INTERPOLATE_LANCZOS)
		page_preview.texture = ImageTexture.create_from_image(image) if image and not image.is_empty() else null
		page_preview_dirty = false

func toggle_reader():
	if not is_instance_valid(reader_window):
		reader_window = Page.open_reader(self, document_reader, dock_reader,
			func(): return not (media_dialog.visible or document_dialog.visible or replace_sheet_dialog.visible), release_reader_keys)
		reader_toggle.text = "Dock reader"
	elif reader_window.visible:
		dock_reader()
	else:
		reader_window.open(document_reader)
		reader_toggle.text = "Dock reader"

func dock_reader():
	reader_window.close_to_dock(document_reader)
	reader_toggle.text = "Detach reader"

func release_reader_keys():
	view.pointer.cancel()
	shift_keys.clear()
	mechanism.set_shift(mechanism.shift_locked)
	release_print_keys()
	exp_keyboard = false
	clear_keyboard = false
	exp_sources.clear()
	clear_sources.clear()
	mechanism.set_express(false)
	mechanism.set_tab_clear(false)

func open_document_dialog(action: String):
	document_action = action
	document_dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILE if action == "open" else FileDialog.FILE_MODE_SAVE_FILE
	var suffix := action if action in ["png", "pdf"] else "serena"
	document_dialog.filters = PackedStringArray(["*." + suffix])
	document_dialog.current_file = "Serena." + suffix
	document_dialog.popup_centered_ratio(0.7)

func document_file_selected(path: String):
	if not settle_document():
		return
	if document_action == "open":
		if (not recovery_blocked and not save_draft()) or not Session.load_file(path, mechanism, archive, loaded_media):
			document_notice.text = "Could not open session"
			return
		view.paper_flex.restore(mechanism.paper_flex_state)
		view.service = Service.new()
		restore_media()
		service_grab.reset()
		handling_audio.remember()
		machine_audio.on_machine_changed()
		show_archive(-1)
		if recovery_blocked:
			preserve_recovery_backup = true
			recovery_blocked = false
		document_notice.text = "Session opened"
		autosave.start()
		return
	var suffix := document_action if document_action in ["png", "pdf"] else "serena"
	if path.get_extension().to_lower() != suffix:
		path += "." + suffix
	if document_action == "save":
		document_notice.text = "Session saved" if Session.save_file(path, mechanism, archive, false, snapshot_media()) else "Session save failed"
		return
	var image := Session.decode_page(archive[archive_index]) if archive_index >= 0 else Page.render(sheet, mechanism.impressions)
	document_notice.text = "Sheet exported" if image and Page.save(path, image) == OK else "Export failed"

func setup_paper_controls():
	paper_tools.hide()
	relax_bend_button = button(paper_tools, "Relax bend", func():
		view.paper_flex.relax()
		autosave.start())
	relax_bend_button.tooltip_text = "Release the held bend. Paper that slipped stays in its new position."
	straighten_sheet_button = button(paper_tools,"Straighten sheet",paper_grab.reseat_sheet)
	straighten_sheet_button.tooltip_text = "Reseat the sheet against its edge guide at the current platen line."
	paper_tools.add_child(paper_registration_label)
	paper_registration_label.tooltip_text = "Paper displacement at the type element. Drag the mounted sheet and hold Ctrl as you release to keep its bend."
	spacing_selector = options(paper_tools, ["Single spacing", "1½ spacing", "Double spacing"],
		func(index: int): operate_paper(mechanism.set_line_spacing.bind([1.0, 1.5, 2.0][index])))
	bail_control = paper_toggle("Bail open", mechanism.set_bail_open)
	paper_release_control = paper_toggle("Paper release", mechanism.set_paper_released)
	detent_control = paper_toggle("Free platen", mechanism.set_platen_detent_released)
	variable_control = paper_toggle("Hold left knob in", mechanism.set_platen_variable)
	variable_control.tooltip_text = "Disengage the platen from its ratchet to adjust the paper without moving the ratchet"
	var backward := button(paper_tools, "Feed back", func(): turn_paper(-1))
	var forward := button(paper_tools, "Feed forward", func(): turn_paper(1))
	for knob in [backward, forward]:
		knob.tooltip_text = "Turn the platen one tooth, or a quarter tooth with Free platen enabled"
	button(paper_tools, "Slide sheet up", func(): operate_paper(mechanism.slide_released_sheet.bind(0.125)))
	button(paper_tools, "Slide sheet down", func(): operate_paper(mechanism.slide_released_sheet.bind(-0.125)))
	paper_button = button(paper_tools, "Remove sheet", change_sheet)
	new_sheet_button = button(paper_tools, "Load blank sheet", load_blank_sheet)
	postcard_button = button(paper_tools, "Load postcard", load_blank_sheet.bind(true))
	replace_sheet_dialog.title = "Replace the removed sheet?"
	replace_sheet_dialog.dialog_text = "Loading a blank sheet discards the removed sheet's impressions."
	replace_sheet_dialog.ok_button_text = "Load blank sheet"
	add_child(replace_sheet_dialog)
	replace_sheet_dialog.confirmed.connect(func(): operate_paper(load_fresh_stock))
	paper_button.tooltip_text = "Open the bail and release the feed rollers to remove the sheet. Load sheet reinserts it."

func paper_toggle(caption: String, action: Callable) -> CheckButton:
	var control := CheckButton.new()
	control.text = caption
	control.focus_mode = FOCUS_NONE
	control.toggled.connect(func(on: bool): operate_paper(action.bind(on)))
	paper_tools.add_child(control)
	return control

func operate_paper(action: Callable):
	if view.service.cabinet_active():
		document_notice.text = "Return the paper table forward before operating the paper controls"
		return
	if view.service.away.has("platen") or float(view.service.amount.get("platen", 0.0)) > 0.0:
		document_notice.text = "Refit the platen to operate the paper controls"
		return
	stop_replay()
	document_notice.text = ""
	action.call()
	page_preview_dirty = true
	refresh_display()

func set_pitch(pitch: int) -> void:
	if mechanism.has_pending_motion():
		document_notice.text = "Wait for the current key cycle to finish before changing pitch"
		return
	stop_replay()
	mechanism.pitch = pitch
	autosave.start()

func turn_paper(direction: int):
	var teeth := direction * (0.25 if detent_control.button_pressed or variable_control.button_pressed else 1.0)
	operate_paper(mechanism.turn_platen.bind(teeth))

func change_sheet():
	operate_paper(mechanism.remove_sheet if mechanism.paper_loaded else mechanism.load_sheet)

func load_fresh_stock():
	if mechanism.load_sheet(true, false, false, pending_postcard):
		view.paper_flex.restore(mechanism.paper_flex_state)

func load_blank_sheet(postcard := false):
	pending_postcard = postcard
	if mechanism.impressions.is_empty():
		operate_paper(load_fresh_stock)
	else:
		replace_sheet_dialog.popup_centered()

func label(parent: Control, caption: String, points: int) -> Label:
	var control := Label.new()
	control.text = caption
	control.add_theme_font_size_override("font_size", points)
	parent.add_child(control)
	return control

func button(parent: Control, caption: String, pressed: Callable = Callable()) -> Button:
	var control := Button.new()
	control.text = caption
	control.focus_mode = FOCUS_NONE
	if pressed.is_valid():
		control.pressed.connect(pressed)
	parent.add_child(control)
	return control

func options(parent: Control, captions: Array, selected: Callable) -> OptionButton:
	var control := OptionButton.new()
	control.focus_mode = FOCUS_NONE
	for caption in captions:
		control.add_item(caption)
	control.item_selected.connect(selected)
	parent.add_child(control)
	return control

func switch_machine(target: String):
	if not Shelf.DESKS.has(target):
		return
	if settle_document() and save_draft():
		if Shelf.open_desk(get_tree(), target) == OK:
			machine_audio.silence()
		else:
			document_notice.text = "Could not open the selected machine"

func quit_desk():
	machine_audio.silence()
	get_tree().quit()

func locate(target: int):
	if service_active():
		document_notice.text = "Refit the assemblies before relocating the carrier"
		return
	stop_replay()
	mechanism.locate(target)

func strike_key(key: String):
	if service_active() and not (hand_cycle_available() and mechanism.hand_lockout_held and mechanism.hand_cycle_key(key)):
		return
	stop_replay()
	if archive_index >= 0 and mechanism.paper_loaded:
		show_archive(-1)
	mechanism.strike(key)

func set_exp(down: bool, source := "desk"):
	if down and service_active():
		return
	if not down:
		if exp_sources.erase(source) and exp_sources.is_empty():
			mechanism.set_express(false)
		return
	if exp_sources.has(source) and mechanism.express:
		return
	stop_replay()
	if mechanism.express or mechanism.set_express(true):
		exp_sources[source] = true
	else:
		exp_sources.clear()

func set_clear(down: bool, source := "desk"):
	if down and service_active():
		return
	if not down:
		if clear_sources.erase(source) and clear_sources.is_empty():
			mechanism.set_tab_clear(false)
		return
	if clear_sources.has(source):
		return
	stop_replay()
	var first := clear_sources.is_empty()
	clear_sources[source] = true
	if first:
		mechanism.set_tab_clear(true)

func model_action_available() -> bool:
	return not (service_active() or media_dialog.visible or document_dialog.visible or replace_sheet_dialog.visible or quit_dialog.visible)

func hand_cycle_available() -> bool:
	var service = view.service
	if mechanism.powered or maxf(mechanism.motor.speed, mechanism.motor.output_speed) > 0.02 or not service.away.has("chassis_tilt") or service.is_busy():
		return false
	if service_grab.latch_open or service.platen_latches.values().has(true) or not service.load_mode.is_empty():
		return false
	for id in ["platen", "element", "cassette", "supply", "takeup", "tilt_tape", "rotate_tape", "rotate_spring"]:
		if service.away.has(id):
			return false
	return not (media_dialog.visible or document_dialog.visible or replace_sheet_dialog.visible or quit_dialog.visible)

func turn_hand_cycle(degrees: float) -> bool:
	return hand_cycle_available() and mechanism.turn_by_hand(degrees)

func set_hand_lockout(held: bool) -> bool:
	if held and not hand_cycle_available():
		return false
	mechanism.hand_lockout_held = held
	return true

func set_motor_power(on: bool) -> void:
	if on and service_active():
		power_button.set_pressed_no_signal(false)
		document_notice.text = "Refit the assemblies, lock the latches and return the load levers to type before powering up"
		return
	stop_replay()
	mechanism.set_power(on)
	power_button.text = "Power on" if on else "Power off"

func cover_hand_available() -> bool:
	var blocker := service_blocker("cover")
	if not blocker.is_empty():
		document_notice.text = blocker
		return false
	return not (media_dialog.visible or document_dialog.visible or replace_sheet_dialog.visible or quit_dialog.visible)

func paper_hand_available() -> bool:
	if not model_action_available():
		document_notice.text = "Refit and settle the assemblies before handling the paper"
		return false
	if mechanism.has_pending_motion():
		document_notice.text = "Wait for the current key cycle to finish"
		return false
	return true

func set_model_key_depth(key: String, depth: float) -> void:
	var hand_key: bool = mechanism.hand_lockout_held and hand_cycle_available() and mechanism.hand_cycle_key(key)
	if depth > 0.0 and not model_action_available() and not hand_key and key not in ["power_on", "power_off"]:
		return
	if mechanism.specification.get("keys", {}).has(key):
		if depth > 0.0:
			stop_replay()
		set_print_depth(key, depth, "model")
		return
	if depth > 0.0:
		stop_replay()
		model_key_depths[key] = depth
	else:
		model_key_depths.erase(key)
	if depth <= PRINT_RESET_DEPTH and model_latches.erase(key):
		match key:
			Cycle.EXP_KEY: set_exp(false, "model")
			Cycle.TAB_CLEAR_KEY: set_clear(false, "model")
			"left_shift", "right_shift": set_shift_input(MODEL_SHIFT_IDS[key], false)
	if depth < PRINT_TRIP_DEPTH or model_latches.has(key):
		return
	model_latches[key] = true
	match key:
		"power_on", "power_off": set_motor_power(key == "power_on")
		Cycle.EXP_KEY: set_exp(true, "model")
		Cycle.TAB_CLEAR_KEY: set_clear(true, "model")
		"left_shift", "right_shift": set_shift_input(MODEL_SHIFT_IDS[key], true)
		"shift_lock": engage_shift_lock()
		_: strike_key(key)

func preview_model_margin(side: String, distance_cm: float) -> void:
	if not model_action_available() or mechanism.has_pending_motion():
		return
	stop_replay()
	model_margin_side = side
	model_margin_distance = distance_cm

func model_margin_target() -> int:
	var origin: int = mechanism.left_margin if model_margin_side == "left" else mechanism.right_margin
	var delta := roundi(model_margin_distance * 10.0 / View.MM_PER_UNIT)
	if delta == 0:
		return origin
	return mechanism.margin_target(model_margin_side, clampi(origin + delta, Cycle.MIN_POSITION, Cycle.MAX_POSITION))

func finish_model_margin(cancelled: bool) -> void:
	if model_margin_side.is_empty():
		return
	if not cancelled and model_action_available():
		var target := model_margin_target()
		var origin: int = mechanism.left_margin if model_margin_side == "left" else mechanism.right_margin
		if target != origin:
			mechanism.set_margin(model_margin_side, target)
	model_margin_side = ""
	model_margin_distance = 0.0

func set_shift_input(id: int, down: bool):
	if down and service_active():
		return
	if down:
		shift_keys[id] = true
		if mechanism.shift_locked:
			mechanism.shift_locked = false
			autosave.start()
	else:
		shift_keys.erase(id)
	mechanism.set_shift(mechanism.shift_locked or not shift_keys.is_empty())

func engage_shift_lock():
	if service_active():
		return
	mechanism.shift_locked = true
	mechanism.set_shift(true)
	autosave.start()

func set_print_depth(key: String, depth: float, source: String):
	var id := source + key
	depth = clampf(depth, 0.0, 1.0)
	if depth <= PRINT_RESET_DEPTH and analog_latches.has(id):
		analog_latches.erase(id)
		machine_audio.key_input(key, false)
	if is_zero_approx(depth):
		key_depths.erase(id)
		release_interlock_if_up(key)
		return
	key_depths[id] = {"key": key, "depth": depth}
	if depth <= PRINT_RESET_DEPTH:
		release_interlock_if_up(key)
	if depth >= PRINT_TRIP_DEPTH and not analog_latches.has(id):
		analog_latches[id] = true
		machine_audio.key_input(key, true)
		strike_key(key)

func release_interlock_if_up(key: String) -> void:
	if digital_keys.has(key):
		return
	for stroke in key_depths.values():
		if stroke.key == key and stroke.depth > PRINT_RESET_DEPTH:
			return
	mechanism.release_blocked_key(key)

func release_print_keys():
	for cap in print_caps:
		cap.cancel()
	digital_keys.clear()
	key_depths.clear()
	for key in mechanism.specification.get("keys", {}):
		mechanism.release_blocked_key(key)
	analog_latches.clear()
	wooting.print_transitions.clear()
	wooting_blocked.clear()
	wooting_needs_neutral = true

func set_wooting(enabled: bool):
	wooting_enabled = enabled
	release_print_keys()
	wooting.capture_print_transitions = enabled
	if enabled:
		wooting.start()
	else:
		wooting.clean_up()

func poll_wooting():
	if not wooting_enabled:
		return
	wooting.poll()
	analog_control.tooltip_text = wooting.status
	var focused := get_window().has_focus() or (is_instance_valid(reader_window) and reader_window.has_focus())
	if not focused or menu_has_input() or media_dialog.visible or document_dialog.visible or replace_sheet_dialog.visible or quit_dialog.visible:
		release_print_keys()
		wooting_needs_neutral = true
		return
	if wooting_needs_neutral:
		wooting.print_transitions.clear()
		wooting_needs_neutral = not wooting.print_positions.is_empty()
		return
	if not wooting.connected:
		for id in key_depths.keys():
			if str(id).begins_with("wooting"):
				set_print_depth(key_depths[id].key, 0.0, "wooting")
		return
	var shortcut := Input.is_key_pressed(KEY_CTRL) or Input.is_key_pressed(KEY_ALT) or Input.is_key_pressed(KEY_META)
	consume_wooting_travel(shortcut)

func consume_wooting_travel(shortcut: bool):
	for change in wooting.print_transitions:
		var hid := int(change.x)
		var code := Wooting.key_for_hid(hid)
		if code < 32 or code >= 127:
			continue
		var key := String.chr(code).to_lower()
		if mechanism.specification.get("keys", {}).has(key):
			if is_zero_approx(change.y):
				wooting_blocked.erase(hid)
				set_print_depth(key, 0.0, "wooting")
			elif shortcut or wooting_blocked.has(hid):
				wooting_blocked[hid] = true
			else:
				set_print_depth(key, change.y, "wooting")
	wooting.print_transitions.clear()

func _input(event: InputEvent):
	if not event is InputEventKey:
		return
	if not event.pressed and event.keycode >= 32 and event.keycode < 127:
		var released_key := String.chr(event.keycode).to_lower()
		if digital_keys.erase(released_key):
			machine_audio.key_input(released_key, false)
			release_interlock_if_up(released_key)
	if wooting_enabled and event.pressed and (event.ctrl_pressed or event.alt_pressed or event.meta_pressed):
		var hid := Wooting.hid_for(event.keycode)
		if hid > 0:
			wooting_blocked[hid] = true
	if (menu_has_input() or media_dialog.visible or replace_sheet_dialog.visible or document_dialog.visible or quit_dialog.visible) and event.pressed:
		return
	if event.keycode == KEY_BACKSPACE and (exp_keyboard or event.ctrl_pressed):
		if not event.echo:
			exp_keyboard = event.pressed
			set_exp(event.pressed, "keyboard")
		get_viewport().set_input_as_handled()
		return
	if event.keycode in [KEY_MINUS, KEY_KP_SUBTRACT] and (clear_keyboard or event.ctrl_pressed):
		if not event.echo:
			clear_keyboard = event.pressed
			set_clear(event.pressed, "keyboard")
		get_viewport().set_input_as_handled()
		return
	if event.echo and event.keycode != KEY_BACKSPACE:
		return
	if event.keycode == KEY_SHIFT:
		set_shift_input(int(event.location), event.pressed)
		get_viewport().set_input_as_handled()
	elif event.pressed and event.keycode == KEY_F6:
		engage_shift_lock()
		get_viewport().set_input_as_handled()
	elif event.pressed and event.keycode in [KEY_ENTER, KEY_KP_ENTER] and not event.alt_pressed and not event.meta_pressed:
		strike_key(Cycle.INDEX_KEY if event.ctrl_pressed else Cycle.RETURN_KEY)
		get_viewport().set_input_as_handled()
	elif event.pressed and event.ctrl_pressed and event.keycode in [KEY_EQUAL, KEY_PLUS, KEY_KP_ADD]:
		strike_key("tab_set")
		get_viewport().set_input_as_handled()
	elif not event.ctrl_pressed and not event.alt_pressed and not event.meta_pressed:
		var code: int = int(event.keycode)
		var key := String.chr(code).to_lower() if code >= 32 and code < 127 else ""
		if code == KEY_BACKSPACE:
			key = Cycle.BACKSPACE_KEY
		elif code == KEY_INSERT:
			key = Cycle.CORRECT_KEY
		elif code == KEY_SPACE:
			key = "space"
		elif code == KEY_TAB:
			key = "tab"
		elif code == KEY_BACKSLASH:
			key = "margin_release"
		if mechanism.specification.get("keys", {}).has(key):
			if event.pressed:
				if not wooting_enabled or not wooting.connected:
					digital_keys[key] = 1.0
					machine_audio.key_input(key, true)
					strike_key(key)
			else:
				digital_keys.erase(key)
			get_viewport().set_input_as_handled()
		elif event.pressed and key in [Cycle.BACKSPACE_KEY, Cycle.CORRECT_KEY, "space", "tab", "margin_release"]:
			strike_key(key)
			get_viewport().set_input_as_handled()

func _notification(what: int):
	if what == NOTIFICATION_WM_CLOSE_REQUEST and is_node_ready():
		settle_document()
		if save_draft():
			quit_desk()
		else:
			quit_dialog.popup_centered()
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		if is_node_ready():
			view.pointer.cancel()
		exp_keyboard = false
		clear_keyboard = false
		exp_sources.clear()
		clear_sources.clear()
		mechanism.set_express(false)
		mechanism.set_tab_clear(false)
		release_print_keys()
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and not shift_keys.is_empty():
		shift_keys.clear()
		mechanism.set_shift(mechanism.shift_locked)

func return_inspection_ready() -> bool:
	return view.camera_mode in [13, 14] and hand_cycle_available() and not last_return_operation.is_empty()

func replay_available() -> bool:
	if mechanism.has_pending_motion():
		return false
	if service_active():
		return return_inspection_ready()
	return not mechanism.last.is_empty()

func replay_last():
	if not replay_available():
		return
	replay = true
	replay_running = true
	replay_phase = 0.0

func seek(value: float):
	if not replay_available():
		return
	replay = true
	replay_running = false
	replay_phase = value

func stop_replay():
	replay = false
	replay_running = false
	rotate_offset_preview.set_pressed_no_signal(false)
	slow_takeup_preview.set_pressed_no_signal(false)

func service_active() -> bool:
	return not view.service.away.is_empty() or not view.service.load_mode.is_empty() or view.service.is_busy() or service_grab.latch_open or view.service.platen_latches.values().has(true)

func _process(delta: float):
	poll_wooting()
	if model_action_available():
		view.pointer.update(delta)
	elif not view.pointer.holding_service() or media_dialog.visible or document_dialog.visible or replace_sheet_dialog.visible or quit_dialog.visible:
		view.pointer.cancel()
	if paper_grab.id not in ["", "half_backspace"] and not paper_grab.flexing_sheet() and mechanism.has_pending_motion():
		view.pointer.cancel()
	if not replay:
		view.paper_flex.tick(delta)
	view.advance_service(delta, mechanism.motor.speed)
	if mechanism.hand_lockout_held and not hand_cycle_available():
		mechanism.hand_lockout_held = false
	if replay_running:
		replay_phase = minf(1.0, replay_phase + delta / 3.8)
		if replay_phase >= 1.0:
			replay_running = false
	elif not replay and not paused:
		mechanism.tick(delta * rate)
	refresh_display()

func refresh_display():
	if service_prompt.visible and not pending_service.is_empty():
		refresh_service_prompt()
	document_notice.visible = not document_notice.text.is_empty()
	if replay and service_active() and not return_inspection_ready():
		stop_replay()
	var inspecting_return := replay and return_inspection_ready()
	var cycle := mechanism.last if replay and not inspecting_return else mechanism.active
	var at := replay_phase if replay else mechanism.phase
	var pose := mechanism.pose(cycle, at)
	var can_preview_offset: bool = replay and view.camera_mode == view.DETENT_VIEW and not cycle.get("face", {}).is_empty()
	impressions_panel.visible = not can_preview_offset
	summary.visible = not can_preview_offset
	rotate_offset_preview.visible = can_preview_offset
	slow_takeup_preview.visible = can_preview_offset
	copy_selector_trace.visible = can_preview_offset
	if not can_preview_offset:
		rotate_offset_preview.set_pressed_no_signal(false)
		slow_takeup_preview.set_pressed_no_signal(false)
	var fixed_preview := can_preview_offset and rotate_offset_preview.button_pressed
	rotate_offset_amount.visible = fixed_preview
	var preview_offset := rotate_offset_amount.value if fixed_preview else 0.0
	var preview_takeup := can_preview_offset and slow_takeup_preview.button_pressed
	spring_setting.visible = preview_takeup
	spring_plot.visible = preview_takeup
	if preview_takeup: spring_plot.queue_redraw()
	if fixed_preview or preview_takeup:
		var setting := spring_setting.selected if preview_takeup else -1
		var result := mechanism.capture_result(cycle,setting,preview_offset)
		var free: float = pose.rotate+preview_offset
		if preview_takeup:
			pose.spring = mechanism.captured_spring(cycle,at,setting,result)
			free = pose.spring.head
		var contact := Cycle.Capture.pose(result,free,pose.rotate_detent)
		pose.capture = result
		pose.rotate = contact.angle
		pose.rotate_detent = contact.travel
		pose.detent = minf(pose.tilt_detent,contact.travel)
	var caps := {} if replay else digital_keys.duplicate()
	if not replay:
		for stroke in key_depths.values():
			caps[stroke.key] = maxf(caps.get(stroke.key, 0.0), stroke.depth)
	var selected: Dictionary = pose.get("selector", {})
	if not str(selected.get("key", "")).is_empty():
		caps[selected.key] = maxf(caps.get(selected.key, 0.0), float(selected.get("key_lever", 0.0)))
	for blocked in pose.get("storage", {}).get("blocked", []):
		# The linkage reaches the occupied ball row before the key bottoms out.
		caps[blocked] = minf(float(caps.get(blocked, PRINT_TRIP_DEPTH)), PRINT_TRIP_DEPTH * 0.65)
	pose.overview_replay = replay
	pose.print_keys = caps
	pose.model_keys = {} if replay else model_key_depths
	pose.motor_on = mechanism.powered
	pose.paper_hand = {} if replay else paper_grab.preview
	if not model_margin_side.is_empty() and not replay:
		pose.margin_preview_side = model_margin_side
		pose.margin_preview = model_margin_target()
	pose.shift_lock = cycle.get("shift_locked", mechanism.shift_locked)
	pose.shift_key = cycle.get("shift", 0) if replay else int(mechanism.shift_requested)
	shift_lock_button.set_pressed_no_signal(mechanism.shift_locked)
	power_button.set_pressed_no_signal(mechanism.powered)
	power_button.text = "Power on" if mechanism.powered else "Power off"
	pitch_selector.select(0 if int(pose.get("pitch", mechanism.pitch)) == 12 else 1)
	var loaded := bool(pose.get("paper_loaded", true))
	if not loaded and mechanism.impressions.is_empty():
		page_preview_dirty = page_preview_dirty or sheet.paper_loaded
	paper_button.text = "Remove sheet" if loaded else "Load sheet"
	new_sheet_button.disabled = loaded
	postcard_button.disabled = loaded
	straighten_sheet_button.disabled = replay or not loaded or service_active() or mechanism.has_pending_motion()
	relax_bend_button.disabled = replay or not loaded or not view.paper_flex.pinned
	var grip_mm: Vector2 = view.paper_flex.registration_at(float(pose.position) * view.MM_PER_UNIT / 10.0) * 10.0
	paper_registration_label.visible = loaded and not replay
	paper_registration_label.text = "At type point   ↔ %.2f mm   ↕ %.2f mm" % [grip_mm.x, grip_mm.y]
	bail_control.set_pressed_no_signal(float(pose.get("paper_bail", 0.0)) > 0.5)
	paper_release_control.set_pressed_no_signal(float(pose.get("paper_release", 0.0)) > 0.5)
	detent_control.set_pressed_no_signal(float(pose.get("platen_detent_release", 0.0)) > 0.5)
	variable_control.set_pressed_no_signal(float(pose.get("platen_variable", 0.0)) > 0.5)
	spacing_selector.select([1.0, 1.5, 2.0].find(float(pose.get("line_spacing", 1.0))))
	scale_control.left = pose.margin_preview if pose.get("margin_preview_side") == "left" else pose.get("left_margin", mechanism.left_margin)
	scale_control.right = pose.margin_preview if pose.get("margin_preview_side") == "right" else pose.get("right_margin", mechanism.right_margin)
	scale_control.carrier = pose.position
	scale_control.stops = pose.get("tab_stops", mechanism.tab_stops)
	scale_control.pitch = cycle.get("pitch", mechanism.pitch)
	scale_control.queue_redraw()
	if inspecting_return:
		# Animate only the inspection viewport. The live desk stays at its service position.
		var recorded := mechanism.pose(last_return_operation, at)
		recorded.motor_on = false
		recorded.overview_replay = true
		for field in ["paper_loaded", "paper_bail", "paper_release", "line", "paper_offset", "paper_skew", "postcard"]:
			recorded[field] = pose[field]
		view.set_pose(recorded)
	else:
		view.set_pose(pose)
	if sheet.postcard != mechanism.postcard:
		sheet.postcard = mechanism.postcard
		page_preview_dirty = true
		staged_stock_ready = false
	sheet.cursor = pose.position
	sheet.active_line = pose.paper_hand.get("line", pose.line)
	sheet.paper_offset = pose.paper_hand.get("paper_offset", pose.get("paper_offset", 0.0))
	sheet.paper_skew = pose.paper_hand.get("paper_skew", pose.get("paper_skew", 0.0))
	sheet.paper_grip_registration = cycle.get("grip_registration", Vector2.ZERO) if replay else grip_mm / 10.0
	sheet.paper_loaded = loaded
	var end: int = 400 if float(pose.position) >= 400.0 else Cycle.MIN_POSITION
	if pose.position >= Cycle.DEFAULT_LEFT: end=maxi(end,Cycle.DEFAULT_LEFT)
	sheet.anchor = maxi(end, (floori(float(pose.position) / 120.0) - 1) * 120)
	var previous_mark_count := sheet.marks.size()
	if replay and not inspecting_return:
		var count: int = int(cycle.impression_count)
		if cycle.get("paper_contact", false) and at >= mechanism.timing("contact"):
			count += 1
		sheet.marks = mechanism.impressions.slice(0, count)
	else:
		sheet.marks = mechanism.impressions
	if sheet.marks.size() != previous_mark_count:
		page_preview_dirty = true
	view.set_impressions(sheet.marks, sheet.glyphs, sheet.source_baseline, sheet.inferred_glyphs)
	if not loaded and (not staged_stock_ready or staged_marks != sheet.marks):
		var staged := draft_page_renderer.image(sheet, sheet.marks, 6)
		view.set_loose_impressions(staged)
		staged_stock_ready = true
		staged_marks.assign(sheet.marks.duplicate(true))
	sheet.queue_redraw()
	var can_replay := replay_available()
	replay_button.text = "Replay return mechanism" if return_inspection_ready() else "Replay last cycle"
	slider.editable = can_replay
	replay_button.disabled = not can_replay
	slider.set_value_no_signal(at)
	for cap in key_buttons:
		cap.disabled = not mechanism.powered
	var stage := "Motor running" if mechanism.powered else "Motor off"
	if not cycle.is_empty() and cycle.feed:
		stage = "Carrier return and index" if cycle.key == Cycle.RETURN_KEY else "Index"
		if at >= Cycle.FEED_END:
			stage = "Settling at the margin" if cycle.key == Cycle.RETURN_KEY else "Platen indexed"
	elif not cycle.is_empty() and cycle.backspace:
		stage = "Correcting key" if cycle.key == Cycle.CORRECT_KEY else "Backspace key"
		if at >= mechanism.backspace_engagement(cycle):
			stage = "Backspacing"
		if at >= Cycle.BACKSPACE_END:
			stage = "Restoring backspace cam"
	elif not cycle.is_empty() and cycle.face.is_empty():
		stage = str(cycle.key).replace("_", " ").capitalize()
	elif not cycle.is_empty():
		stage = "Selecting face"
		if minf(pose.get("tilt_detent", 0.0), pose.get("rotate_detent", 0.0)) >= 0.999:
			stage = "Detents seated"
		if at >= mechanism.timing("contact"):
			stage = "Lift-off contact" if cycle.correcting else "Impression"
		if at >= mechanism.timing("escape"):
			stage = "Escapement held" if cycle.correcting else "Escapement"
		if at >= mechanism.timing("escape_end"):
			stage = "Restoring"
		stage += "   %3.0f° / 180°" % (at * 180.0)
	stage_label.text = "Inspection replay · " + String(last_return_operation.key).to_upper() if inspecting_return else stage
	if preview_takeup or not is_equal_approx(preview_offset, roundf(preview_offset)):
		stage_label.text = "Nominal cycle · " + stage
	var details := "Shift Lock" if mechanism.shift_locked else "Shift " + ("upper" if mechanism.shift_position > 0.99 else "lower")
	if not mechanism.shift_settled():
		details = "Shift pending" if not cycle.is_empty() else "Shift in motion"
	var shown := cycle if not cycle.is_empty() else mechanism.last
	details += "\nLine %s" % String.num(float(pose.line) + 1.0, 3)
	if not shown.is_empty():
		if not shown.face.is_empty():
			details += "\nFace %s   •   Tilt %d   •   Rotate %+d" % [
				shown.face.glyph, shown.face.tilt, shown.face.rotate]
		details += "\nCarrier step %d / 120 in" % (int(shown.destination) - int(shown.origin))
	if pose.correction_armed > 0.99 and (cycle.is_empty() or not cycle.correcting):
		details += "\nCorrection armed. Retype the character to lift it."
	if not mechanism.message.is_empty():
		details += "\n" + mechanism.message
	if view.camera_mode == 5 and view.service.cabinet_active():
		details += "\nIBM Level 3 cover removal · Service Manual, printed p. 263. Lever shapes and chassis tilt angle are reconstructed."
	elif view.camera_mode == 4 and view.service.away.has("cardholder"):
		var released := float(service_grab.preview.get("rotate_spring", view.service.amount.get("rotate_spring", 0.0)))
		details += "\nTilt tape %s · rotate tape %s · rotate spring %d%% tension." % [
			"disconnected" if view.service.away.has("tilt_tape") else "connected",
			"disconnected" if view.service.away.has("rotate_tape") else "connected", roundi(100.0 * (1.0 - released))]
		details += "\nLift the blue tilt terminal. Turn the spring rim clockwise, then lift the amber rotate terminal. Reverse to refit."
	elif view.camera_mode == 9:
		var copy_detent := clampi(roundi(pose.paper_hand.get("copy_setting", pose.copy_setting)), 0, 4)
		details += "\nCopy %s · The shaft turns two eccentrics. Both end plates carry the platen rearward toward E." % "ABCDE"[copy_detent]
		details += "\nIBM service manual, Fig. 6 · Platen travel estimated from the drawing."
	elif view.camera_mode == 10:
		var impression := clampi(roundi(pose.paper_hand.get("impression_setting", pose.impression_setting)), 1, 5)
		details += "\nImpression %d · The grip shifts the pin in the follower fork. Type a character to watch the cam drive the rocker." % impression
		details += "\nIBM service manual, Figs. 3–4 · Cam profile and impact response are estimated."
	elif view.camera_mode == 11:
		var shaft := fposmod(float(pose.shaft), 360.0)
		details += "\nCycle shaft %3.0f° · %s" % [shaft, "latch clear" if pose.clutch_release > 0.5 else "latch restored"]
		if hand_cycle_available():
			details += "\nHold the lockout bail and press a letter, or drag from the bail onto a print key. Turn the handwheel forward to the next stop."
		else:
			details += "\nUse Service parts to remove the cabinet and tilt the chassis. Refit the element, ribbon, tape and platen for a hand cycle."
	elif view.camera_mode == 12:
		details += "\nRotor %d%% · %s" % [roundi(mechanism.motor.speed * 100), "Pawl engaged" if mechanism.motor.engaged else "Pawls free"]
		details += "\nSwitch off, select slow motion, then switch on to watch the pawls catch. Type a letter to compare the two shafts."
	elif view.camera_mode in [13, 14]:
		if return_inspection_ready():
			details += "\nReplay or scrub the recorded %s with the chassis tilted. Motor power stays off." % String(last_return_operation.key).to_upper()
		else:
			details += "\nFrom Right test position, press Enter to return and feed the sheet. Hold Ctrl+Backspace for EXP, or press Ctrl+Enter for Index."
	elif view.camera_mode == 15:
		details += "\n%d CPI · %.3f mm per tooth. Step a print cycle to watch the pawl find its next tooth. For a hand cycle, engage a key in the clutch view, then step here." % [int(pose.pitch), 25.4 / float(pose.pitch)]
	elif view.camera_mode == 16:
		details += "\nLift the platen and deflector to reach both feed rolls. The correcting cardholder comes out last. Drag each parked part back to its seat to refit it."
		if view.service.away.has("cardholder"):
			details += "\nChoose Tape path to service the tilt tape, rotate spring and rotate tape."
	elif view.camera_mode == view.Overview.MODE:
		details += "\nType M at ¹⁄₁₆ speed. Amber labels show engaged parts. Follow the cyan tilt and gold rotate tapes to the element, then press Return to watch the paper feed."
	if not view.model_available:
		details += "\n3D rig unavailable"
	if mechanism.specification.is_empty():
		details += "\nSelection data unavailable"
	summary.text = details
	refresh_selector(pose, cycle, at, preview_offset, preview_takeup)
	refresh_page()

func refresh_selector(pose: Dictionary, cycle: Dictionary, phase: float, preview_offset: float, preview_takeup: bool):
	var selector: Dictionary = pose.get("selector", {})
	var storage: Dictionary = pose.get("storage", {})
	selector_readout.visible = view.camera_mode in [3, 4, 5, 6, 7, view.Overview.MODE, view.DETENT_VIEW, view.RIBBON_VIEW, view.BACKSPACE_VIEW] or not view.service.load_mode.is_empty()
	if not selector_readout.visible:
		return
	if view.camera_mode == 7 or not view.service.load_mode.is_empty():
		selector_readout.text = view.service.threading_hint()
		return
	if view.camera_mode == view.DETENT_VIEW:
		var positions: Array[String] = []
		for name in ["tilt", "rotate"]:
			var travel := float(pose.get(name + "_detent", 0.0))
			var state := "seated" if travel >= 0.999 else ("clear" if travel <= 0.001 else "%d%% travel" % roundi(travel * 100))
			positions.append("%s detent %s" % [name.capitalize(), state])
		selector_readout.text = " · ".join(positions)
		var fractional := not is_equal_approx(preview_offset, roundf(preview_offset))
		if preview_takeup or fractional:
			selector_readout.text = "Nominal cam timing · " + selector_readout.text
		var face: Dictionary = cycle.get("face", {})
		if not face.is_empty():
			selector_readout.text += "\n%s key · %s · Typeface %s · Cycle %d%%" % [
				str(cycle.key).to_upper(), "Uppercase" if int(cycle.shift) else "Lowercase",
				str(face.glyph), roundi(phase * 100.0)]
			selector_readout.text += "\nTilt %.2f / %d · Rotate %+.2f / %+d relative to case" % [
				float(selector.get("tilt_output", 0.0)), int(face.tilt),
				float(selector.get("rotate_output", 0.0)), int(face.rotate)]
			if pose.has("capture"):
				var capture: Dictionary = pose.capture
				if preview_takeup:
					selector_readout.text += "\nStart %+.2f · Slack %.2f teeth · Tension %.2f×" % [
						pose.spring.initial,pose.spring.slack,pose.spring.tension]
				else:
					selector_readout.text += "\nFixed offset %+.2f teeth" % preview_offset
				if capture.seated:
					selector_readout.text += "\nPreview at contact: %s · %s (%+d)" % [
						offset_contact_face(face,int(cycle.shift),capture.delta),capture.outcome,capture.delta]
				else:
					selector_readout.text += "\nBlocked at %.0f%% · print uncertain" % (100.*capture.limit)
		return
	if view.camera_mode == view.BACKSPACE_VIEW:
		var pitch := int(pose.get("pitch", mechanism.pitch))
		var correcting := float(pose.get("correction_armed", 0.0)) > 0.5
		selector_readout.text = "%d pitch · One space %.3f mm · %s" % [pitch, 25.4 / pitch,
			"Correction latch set" if correcting else "Correction latch clear"]
		return
	if view.camera_mode == view.RIBBON_VIEW:
		selector_readout.text = "Film lift %d%% · Tape lift %d%%\nFilm advance %.2f increments · Tape advance %.2f increments" % [
			roundi(100.0 * float(pose.get("ribbon_lift", 0.0))), roundi(100.0 * float(pose.get("tape_lift", 0.0))),
			float(pose.get("ribbon_position", 0.0)), float(pose.get("tape_position", 0.0))]
		return
	if view.camera_mode == view.Overview.MODE:
		var occupant := str(storage.get("occupant", "")).to_upper()
		var next_key := str(storage.get("queued", "")).to_upper()
		var blocked := PackedStringArray(storage.get("blocked", []))
		var info := "Compensator free" if occupant.is_empty() else "Compensator occupied by " + occupant
		if pose.get("space_stored", false):
			info = "Space held until print finishes"
		elif pose.get("operating_key", "") == Cycle.SPACE_KEY:
			info = "Space cam driving escapement" if pose.get("space_drive", 0.0) > 0.05 else "Space cam cycle"
		if not next_key.is_empty():
			info += " · " + next_key + " latched for the next cycle"
		if not blocked.is_empty():
			info += " · Blocked: " + ", ".join(blocked).to_upper()
		selector_readout.text = "%s · Filter shaft %d°" % [info, roundi(fposmod(float(storage.get("shaft", 0.0)), 360.0))]
		return
	if view.camera_mode == 5:
		selector_readout.text = "Select an assembly in Service parts to lift it out or refit it."
		return
	if view.camera_mode == 6:
		selector_readout.text = "The motor and belt drive the clutch pulley. The cycle shaft turns when a print cycle engages."
		return
	var text := "Type a character, then replay and scrub its selection."
	if not str(selector.get("key", "")).is_empty():
		text = "Selector for %s\nPositive latches driving  %s\nLatches moved forward  %s\nTilt %.2f   Rotate %+.2f" % [
			str(selector.key).to_upper(), selector_labels(selector.get("engaged", [])),
			selector_labels(selector.get("pulled", [])),
			float(selector.get("tilt_output", 0.0)), float(selector.get("rotate_output", 0.0))]
	if view.camera_mode == 4:
		text += "\nBlue tape: tilt   Gold tape: rotate"
	selector_readout.text = text

# Independent bench. Drive the actual shift and selector cycles on a fresh
# mechanism, never the user's live page. Pause starts after the shift cam ends.
func release_sample(ms: int) -> Dictionary:
	var bench := Cycle.new()
	bench.set_power(true)
	bench.tick(1.)
	bench.set_shift(true)
	bench.tick(.2)
	bench.strike("t")
	bench.tick(.1)
	var upper := bench.last
	bench.set_shift(false)
	bench.tick(float(bench.specification.shift_seconds)+ms*.001)
	bench.strike("t")
	bench.tick(.1)
	bench.last.upper_sample = upper
	return bench.last

const IndexDial = preload("res://machines/serena/SerenaIndex.gd")

# Independent copies of the same Shift release trial, never live impressions.
func repair_report(sample: Dictionary, clear_rub: bool, restore_pull: bool, home: bool) -> Dictionary:
	var setting := 0 if restore_pull else 1
	var drag := 0. if clear_rub else .49
	var bias := 0. if home else -4.
	var upper := mechanism.capture_result(sample.upper_sample,setting,bias)
	var first := offset_contact_face(sample.upper_sample.face,1,upper.delta) if upper.seated else "?"
	var report := {"marks":[], "correct":0, "blocked":0, "returned":0}
	for ms in 151:
		var hit := mechanism.rub_return(ms,drag,setting,bias,30.)
		var glyph := offset_contact_face(sample.face,0,hit.delta) if hit.seated else "?"
		if not hit.seated: report.blocked += 1
		if first=="T" and glyph=="t": report.correct += 1
		if is_zero_approx(hit.after): report.returned += 1
		if ms in [53,69,96]: report.marks.append(first+" "+glyph)
		if ms==53:
			report.angles = PackedFloat64Array([11.+bias,hit.end_angle,hit.after])
	return report

const KEYBOARD_CASES := [
	["Original fault",.5,.49,-4], ["Index fixed",.5,.49,0],
	["Weak pull",.5,0.,0], ["Rub only",1.,.49,0], ["Fully repaired",1.,0.,0],
	["Uniform friction",1.,0.,0,.50], ["Stress · 25% pull",.25,0.,0], ["Stress · 98% rub",1.,.98,0]]

func keyboard_report(config: Array, following: bool, dt := .00005) -> Dictionary:
	var traces := {}
	var result := {"correct":0,"blocked":0,"wrong":0,"faces":[],"times":[]}
	for pair in mechanism.specification["keys"].values():
		for upper in 2:
			var face: Dictionary = pair[upper]
			var steps := int(face.rotate)
			var target := 11*upper+steps
			if not traces.has(target):
				traces[target] = mechanism.keyboard_probe(steps,upper,config[1],config[2],following,dt,config[4] if config.size()>4 else 0.)
			var trace: Dictionary = traces[target]
			var hit := Cycle.Capture.decide(trace.head+config[3],target)
			var printed := offset_contact_face(face,upper,hit.delta) if hit.seated else "×"
			if not hit.seated: result.blocked += 1
			elif hit.delta==0: result.correct += 1
			else: result.wrong += 1
			result.faces.append(str(face.glyph)+" → "+printed)
	for target in [-5,6]:
		result.times.append(traces[target].arrival)
	return result

const ScaleBench = preload("res://machines/serena/SerenaScale.gd")

func scale_test():
	if is_instance_valid(release_dialog) and release_dialog.visible: return
	var dialog := AcceptDialog.new()
	release_dialog = dialog
	add_child(dialog)
	dialog.title = "Serena   ·   IBM rotate spring scale"
	dialog.confirmed.connect(dialog.queue_free)
	dialog.canceled.connect(dialog.queue_free)
	var box := VBoxContainer.new()
	dialog.add_child(box)
	box.add_theme_constant_override("separation",6)
	var m: Dictionary = mechanism.specification["keys"]["m"][0]
	label(box,"Half-cycle lowercase m   ·   Tilt %d   ·   Rotate %d   ·   Typehead removed" % [m.tilt,m.rotate],16)
	label(box,"Just before the arm reaches the lowercase stop. Diagram proportions estimated.",13)
	var sketch := ScaleBench.new()
	box.add_child(sketch)
	label(box,"IBM target   1.875–2.000 lbf   ·   8.34–8.90 N   ·   approximately 850–900 gf",14)
	var row := HBoxContainer.new()
	box.add_child(row)
	var inputs := []
	for title in ["Pull %","Drag %","Angle °"]:
		label(row,title,14)
		var field := SpinBox.new()
		field.min_value = -10 if title=="Angle °" else 0
		field.max_value = 10 if title=="Angle °" else 150
		field.value = 100 if title=="Pull %" else 0
		field.custom_minimum_size.x = 96
		row.add_child(field)
		inputs.append(field)
	var presets := HBoxContainer.new()
	box.add_child(presets)
	var predicted := label(box,"",15)
	predicted.modulate = Color("#ffce83")
	var tension := label(box,"",14)
	var measure := HBoxContainer.new()
	box.add_child(measure)
	label(measure,"Your reading",15)
	var entry := LineEdit.new()
	entry.placeholder_text = "Optional"
	entry.custom_minimum_size.x = 130
	entry.max_length = 12
	measure.add_child(entry)
	var units := OptionButton.new()
	for unit in ["lbf","N","gf"]: units.add_item(unit)
	measure.add_child(units)
	var comparison := label(box,"",14)
	var inferred := label(box,"",14)
	label(box,"100% pull uses IBM’s midpoint as a reference. Drag reduces return force.",13)
	label(box,"Band uses lbf limits. One reading cannot separate spring pull from drag.",13)
	var update := func():
		sketch.angle = inputs[2].value
		var model := ScaleBench.predict(inputs[0].value*.01,inputs[1].value*.01,sketch.angle)
		sketch.reading = model.force if model.valid else -1.
		sketch.queue_redraw()
		predicted.text = "Model   "+ScaleBench.format_force(model.force) if model.valid else "Model stalled · no free approach to stop"
		tension.text = "Scale / tape   %.3f   ·   Per run   %.3f N" % [ScaleBench.ratio(sketch.angle),model.tension] if model.valid else "Static resistance prevents a valid reading."
		var raw := entry.text.strip_edges()
		inferred.text = ""
		if raw.is_empty():
			comparison.text = "Enter a scale reading to compare with the model."
			return
		if not raw.is_valid_float() or not is_finite(raw.to_float()) or raw.to_float()<=0. or raw.to_float()*ScaleBench.UNITS[units.selected]>1000.:
			comparison.text = "Enter a positive force up to 1000 N."
			return
		var n: float = raw.to_float()*ScaleBench.UNITS[units.selected]
		var per_run := n/ScaleBench.ratio(sketch.angle)
		var aligned := per_run*ScaleBench.ratio(0.)
		comparison.text = "Horizontal equivalent %.4f lbf · %s IBM band" % [aligned/ScaleBench.LBF,ScaleBench.band(aligned)]
		inferred.text = "Per run %.3f N   ·   Net pull %.1f%%" % [per_run,100.*aligned/ScaleBench.REFERENCE]
		if model.valid: inferred.text += "   ·   Measured − model %+.3f N" % (n-model.force)
	for field in inputs: field.value_changed.connect(func(_v): update.call())
	for preset in [["Reference",100,0],["Weak pull",50,0],["Uniform drag",100,50]]:
		button(presets,preset[0],func():
			inputs[0].value = preset[1]
			inputs[1].value = preset[2]
			inputs[2].value = 0.
			update.call())
	entry.text_changed.connect(func(_s): update.call())
	units.item_selected.connect(func(_i): update.call())
	update.call()
	dialog.popup_centered()

func torque_test():
	if is_instance_valid(release_dialog) and release_dialog.visible: return
	var dialog := AcceptDialog.new()
	release_dialog = dialog
	add_child(dialog)
	dialog.title = "Serena   ·   Spring vs uniform friction"
	dialog.confirmed.connect(dialog.queue_free)
	dialog.canceled.connect(dialog.queue_free)
	var box := VBoxContainer.new()
	dialog.add_child(box)
	box.add_theme_constant_override("separation",8)
	label(box,"Equal return torque, different effort on the outward stroke",17)
	label(box,"Compare reduced pull with the same loss from sliding friction.",14)
	var caption := label(box,"",15)
	var loss := HSlider.new()
	loss.max_value = 95
	loss.value = 50
	box.add_child(loss)
	var summary := label(box,"",15)
	var grid := GridContainer.new()
	grid.columns = 4
	grid.add_theme_constant_override("h_separation",24)
	box.add_child(grid)
	for title in ["Virtual pulley test","Weak spring","Uniform drag","Healthy"]:
		label(grid,title,15).modulate = Color("#a9d8ea")
	for title in ["Correct faces / 88","After w or W / 88","Pull out · 5 teeth/s","Return · 5 teeth/s",
			"Pull out · 15 teeth/s","Return · 15 teeth/s","Inferred spring","Inferred dry friction","w · outward midpoint"]:
		label(grid,title,15)
		for i in 3: label(grid,"",15)
	label(box,"Torque as % of nominal spring torque. The w row uses peak tape speed.",14)
	label(box,"The midpoint gives spring pull. Two speeds separate sliding friction",14)
	label(box,"from viscous drag. Assumes symmetric losses and steady motion.",14)
	label(box,"Virtual test only. IBM’s scale check uses a different setup.",14)
	var update := func():
		var f := loss.value*.01
		caption.text = "Loss of return drive   ·   %d%%" % int(loss.value)
		var baseline := []
		var same := true
		var col := 0
		for config in [["Weak",1.-f,0.,0,0.],["Drag",1.,0.,0,f],["Healthy",1.,0.,0,0.]]:
			col += 1
			for j in 2:
				var report := keyboard_report(config,j==1)
				grid.get_child(4*(j+1)+col).text = str(report.correct)
				if col==1: baseline.append(report)
				if col==2 and (report.faces!=baseline[j].faces or report.times!=baseline[j].times): same = false
			var a := mechanism.torque_pair(config[1],config[4],5.)
			var b := mechanism.torque_pair(config[1],config[4],15.)
			var estimate := Cycle.infer_torque(a,b)
			var steps := int(mechanism.specification["keys"]["w"][0].rotate)
			var values := [a.outward,a.returning,b.outward,b.returning,estimate.pull,estimate.friction,
				mechanism.outward_midpoint(steps,config[1],config[4])]
			for j in values.size():
				grid.get_child(4*(j+3)+col).text = "%.1f%%" % maxf(0.,values[j]*100.)
		summary.text = "Weak and drag cases match on all faces and x/X times" if same else "Keyboard results differ"
		summary.modulate = Color("#9ce1c1") if same else Color("#ffcd84")
	loss.value_changed.connect(func(_v): update.call())
	update.call()
	dialog.popup_centered()

func keyboard_test():
	if is_instance_valid(release_dialog) and release_dialog.visible: return
	var dialog := AcceptDialog.new()
	release_dialog = dialog
	add_child(dialog)
	dialog.title = "Serena   ·   Keyboard repair check"
	dialog.confirmed.connect(dialog.queue_free)
	dialog.canceled.connect(dialog.queue_free)
	var box := VBoxContainer.new()
	dialog.add_child(box)
	box.add_theme_constant_override("separation",7)
	label(box,"44 keys in both cases   ·   Independent strikes",18)
	var follow := CheckBox.new()
	follow.text = "Start each strike immediately after w or W in the same case"
	box.add_child(follow)
	var grid := GridContainer.new()
	grid.columns = 6
	grid.add_theme_constant_override("h_separation",18)
	box.add_child(grid)
	for title in ["Condition","Right","Wrong","Blocked","x ms","X ms"]:
		label(grid,title,15).modulate = Color("#a9d8ea")
	var picker := OptionButton.new()
	for config in KEYBOARD_CASES:
		picker.add_item(config[0])
		label(grid,config[0],15)
		for i in 5: label(grid,"",15)
	var end := Cycle.Capture.entry_time(mechanism.specification.timing)*float(mechanism.specification.cycle_seconds)*1000.
	label(box,"x / X   ·   Five-tooth travel into capture range before %.1f ms" % end,14)
	label(box,"Times exclude indexing error. A dash means late arrival.",14)
	box.add_child(picker)
	var detail := label(box,"",14)
	var list := ItemList.new()
	list.max_columns = 6
	list.fixed_column_width = 82
	list.custom_minimum_size = Vector2(540,155)
	box.add_child(list)
	label(box,"Requested → captured   ·   × blocked   ·   Model estimates only",14)
	var reports := []
	var show_faces := func():
		var config: Array = KEYBOARD_CASES[picker.selected]
		detail.text = "Pull %.0f%%   ·   Rub %.0f%%   ·   Index %+d teeth" % [config[1]*100.,config[2]*100.,config[3]]
		if config.size()>4: detail.text = "Pull 100%   ·   Uniform drag 50%   ·   Index +0 teeth"
		list.clear()
		for text in reports[picker.selected].faces: list.add_item(text)
	var update := func():
		reports.clear()
		for config in KEYBOARD_CASES:
			var report := keyboard_report(config,follow.button_pressed)
			reports.append(report)
			var offset := reports.size()*6
			for i in 3: grid.get_child(offset+i+1).text = str([report.correct,report.wrong,report.blocked][i])
			for i in 2:
				var ms: float = report.times[i]
				grid.get_child(offset+i+4).text = "—" if is_inf(ms) else "%.2f" % ms
		show_faces.call()
	picker.item_selected.connect(func(_i): show_faces.call())
	follow.toggled.connect(func(_on): update.call())
	update.call()
	dialog.popup_centered()

func repair_test():
	if is_instance_valid(release_dialog) and release_dialog.visible: return
	var dialog := AcceptDialog.new()
	release_dialog = dialog
	add_child(dialog)
	dialog.title = "Serena   ·   Simulated rotate repair"
	dialog.confirmed.connect(dialog.queue_free)
	dialog.canceled.connect(dialog.queue_free)
	var box := VBoxContainer.new()
	dialog.add_child(box)
	box.add_theme_constant_override("separation",6)
	label(box,"Print T, release Shift, pause, then print t",18)
	label(box,"Starting fault   ·   49% rub torque   /   50% spring pull   /   −4 teeth",14)
	var fixes := []
	for caption in ["Clear pulley rub","Restore nominal spring pull","Correct indexing"]:
		var toggle := CheckBox.new()
		toggle.text = caption
		box.add_child(toggle)
		fixes.append(toggle)
	var actions := HBoxContainer.new()
	box.add_child(actions)
	var grid := GridContainer.new()
	grid.columns = 5
	grid.add_theme_constant_override("h_separation",22)
	box.add_child(grid)
	for caption in ["Pause","53 ms","69 ms","96 ms","Correct pairs"]:
		label(grid,caption,15).modulate = Color("#a9d8ea")
	var sample := release_sample(53)
	var before := repair_report(sample,false,false,false)
	for title in ["Before","Current"]:
		label(grid,title,16)
		for i in 3: label(grid,before.marks[i],16)
		label(grid,"%d / 151" % before.correct,16)
	var detail := label(box,"",14)
	label(box,"53 ms trial   ·   Check the triangle 30 ms after the cycle",15)
	var dial := IndexDial.new()
	box.add_child(dial)
	var status := label(box,"",15)
	label(box,"151 independent pauses from 0 to 150 ms. ? means blocked.",14)
	label(box,"Model assumptions only. Live paper and machine settings stay unchanged.",13)
	var update := func():
		var report := repair_report(sample,fixes[0].button_pressed,fixes[1].button_pressed,fixes[2].button_pressed)
		for i in 3: grid.get_child(11+i).text = report.marks[i]
		grid.get_child(14).text = "%d / 151" % report.correct
		detail.text = "%d blocked   ·   %d / 151 back at 12 o’clock within 30 ms" % [report.blocked,report.returned]
		dial.readings = report.angles
		dial.queue_redraw()
		var passed: bool = report.correct==151 and report.returned==151
		status.modulate = Color("#9ce1c1") if passed else Color("#ffcd84")
		if not passed:
			status.text = "Check failed · inspect the selected repairs"
		elif not fixes[0].button_pressed:
			status.text = "Print check passed · rub still present"
		elif not fixes[1].button_pressed:
			status.text = "Print check passed · spring pull still reduced"
		else:
			status.text = "All repairs applied · print and return checks passed"
	for toggle in fixes: toggle.toggled.connect(func(_on): update.call())
	for apply_all in [true,false]:
		button(actions,"Apply all repairs" if apply_all else "Reset fault",func():
			for toggle in fixes: toggle.set_pressed_no_signal(apply_all)
			update.call())
	update.call()
	dialog.popup_centered()

func shift_test():
	if is_instance_valid(release_dialog) and release_dialog.visible: return
	var dialog := AcceptDialog.new()
	release_dialog = dialog
	add_child(dialog)
	dialog.title = "Serena   ·   Shift release and resting angle"
	dialog.confirmed.connect(dialog.queue_free)
	dialog.canceled.connect(dialog.queue_free)
	var box := VBoxContainer.new()
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	dialog.add_child(scroll)
	scroll.add_child(box)
	box.add_theme_constant_override("separation",2)
	label(box,"Uppercase T  →  release Shift  →  pause  →  lowercase t",17)
	var pause := HSlider.new()
	pause.max_value = 2200
	pause.step = 1
	pause.value = 40
	var time := label(box,"",15)
	box.add_child(pause)
	var bias := HSlider.new()
	bias.min_value = -5
	bias.max_value = 5
	bias.step = 1
	var bias_text := label(box,"",15)
	box.add_child(bias)
	var grid := GridContainer.new()
	grid.columns = 6
	grid.add_theme_constant_override("v_separation",1)
	grid.add_theme_constant_override("h_separation",22)
	box.add_child(grid)
	for title in ["Preload","T prints","t entry","t prints","Capture","After wait"]:
		label(grid,title,15).modulate = Color("#a9d8ea")
	var settings := [0,1,2,4,5,3]
	for i in settings:
		label(grid,"%d%%" % roundi(Cycle.Selector.PRELOAD[i]*100.),16)
		for j in 5: label(grid,"",16)
	var wait := HSlider.new()
	wait.max_value = 2500
	wait.value = 2000
	var delay := label(box,"",15)
	box.add_child(wait)
	var row := HBoxContainer.new()
	box.add_child(row)
	label(row,"Index triangle at",15)
	var choice := OptionButton.new()
	for setting in settings:
		choice.add_item("%d%%" % roundi(Cycle.Selector.PRELOAD[setting]*100.),setting)
	choice.select(settings.find(5))
	row.add_child(choice)
	var dial := IndexDial.new()
	box.add_child(dial)
	var settle_label := label(box,"",14)
	var bind := OptionButton.new()
	for mode in ["Constant return","Timed hold · comparison","Pulley rub · hypothesis"]:
		bind.add_item(mode)
	box.add_child(bind)
	var hold := HSlider.new()
	hold.max_value = 250
	hold.value = 100
	hold.step = .05
	var bind_time := label(box,"",14)
	box.add_child(hold)
	var samples := {}
	var simulate := func(setting: int) -> Dictionary:
		if bind.selected==2:
			return mechanism.rub_return(pause.value,hold.value*.002,setting,bias.value,wait.value)
		return mechanism.delayed_return(pause.value,hold.value,setting,bias.value,wait.value)
	var after := func():
		var trial: Dictionary = samples.trial
		delay.text = "Wait after lowercase cycle ends   ·   %d ms" % int(wait.value)
		for i in settings.size():
			var angle := mechanism.index_after(trial,settings[i],bias.value,wait.value*.001)
			if bind.selected!=0:
				angle = simulate.call(settings[i]).after
			grid.get_child(5+6*(i+1)).text = IndexDial.clock_text(angle)
		var setting := choice.get_selected_id()
		dial.readings = PackedFloat64Array([
			mechanism.index_after(trial.upper_sample,setting,bias.value,0.),
			mechanism.index_after(trial,setting,bias.value,0.),
			mechanism.index_after(trial,setting,bias.value,wait.value*.001)])
		var rate: float = Cycle.Selector.PRELOAD[setting]*Cycle.Selector.RATE
		var slack: float = maxf(0.,dial.readings[1]-bias.value)
		var eta := "No spring return" if rate==0. else "Settles in %d ms" % roundi(1000.*slack*float(mechanism.specification.cycle_seconds)/rate)
		if bind.selected!=0:
			var snap: Dictionary = simulate.call(setting)
			dial.readings[1] = snap.end_angle
			dial.readings[2] = snap.after
			eta = "No spring return" if is_inf(snap.eta) else "Home in %d ms" % roundi(1000.*snap.eta)
		settle_label.text = "%s after t   ·   Gold tick = 2 o’clock" % eta
		dial.queue_redraw()
	wait.value_changed.connect(func(_value): after.call())
	choice.item_selected.connect(func(_index): after.call())
	var update := func(ms):
		var trial := release_sample(int(ms))
		samples.trial = trial
		hold.editable = bind.selected!=0
		bind_time.text = ("Held until %.2f ms after Shift returns · 10 ms response" % hold.value
			if bind.selected!=0 else "Off · standard constant-speed return")
		if bind.selected==2:
			bind_time.text = "Rub arc 0.8 tooth · sliding torque %.2f%% of nominal" % (hold.value*.2)
		time.text = "Pause after Shift returns   ·   %d ms" % int(ms)
		bias_text.text = "Fixed indexing error   ·   %+d teeth" % int(bias.value)
		for j in settings.size():
			var r := mechanism.capture_result(trial,settings[j],bias.value)
			if bind.selected!=0:
				r = simulate.call(settings[j])
			var upper := mechanism.capture_result(trial.upper_sample,settings[j],bias.value)
			var index := 6*(j+1)
			grid.get_child(index+1).text = offset_contact_face(trial.upper_sample.face,1,upper.delta) if upper.seated else "?"
			grid.get_child(index+2).text = "%+.2f" % r.entry
			grid.get_child(index+3).text = offset_contact_face(trial.face,0,r.delta) if r.seated else "?"
			grid.get_child(index+4).text = r.outcome
			grid.get_child(index+4).modulate = Color("#9ce1c1") if r.outcome=="correct" else Color("#ffcd84")
		after.call()
	for ms in [75,620,2000]:
		button(row,"%d ms" % ms,func():
			bind.select(0)
			choice.select(settings.find(5))
			bias.set_value_no_signal(-4.)
			wait.set_value_no_signal(2000.)
			pause.set_value_no_signal(ms)
			update.call(ms)).tooltip_text = "Combined example at −4 teeth, 1% spring and a 2 s wait"
	var examples := HBoxContainer.new()
	box.add_child(examples)
	label(examples,"Delayed release trials",14)
	for ms in [80,93,120]:
		button(examples,"%d ms" % ms,func():
			bind.select(1)
			choice.select(settings.find(1))
			bias.set_value_no_signal(-4.)
			hold.set_value_no_signal(100.)
			wait.set_value_no_signal(30.)
			pause.set_value_no_signal(ms)
			update.call(ms)).tooltip_text = "100 ms bind, 50% pull, −4 teeth, check 30 ms after t"
	var rub := HBoxContainer.new()
	box.add_child(rub)
	label(rub,"Pulley rub trials",14)
	for ms in [53,69,96]:
		button(rub,"%d ms" % ms,func():
			bind.select(2)
			choice.select(settings.find(1))
			bias.set_value_no_signal(-4.)
			hold.set_value_no_signal(245.)
			wait.set_value_no_signal(30.)
			pause.set_value_no_signal(ms)
			update.call(ms)).tooltip_text = "49% sliding resistance, 50% pull, −4 teeth, check 30 ms after t"
	hold.value_changed.connect(func(_v): update.call(pause.value))
	bind.item_selected.connect(func(_v): update.call(pause.value))
	bias.value_changed.connect(func(_v): update.call(pause.value))
	pause.value_changed.connect(update)
	update.call(pause.value)
	label(box,"Platen at 12. Entry in teeth. ? = blocked. Estimates only.",14)
	var needed := box.get_combined_minimum_size()
	scroll.custom_minimum_size = Vector2(needed.x+22.,minf(needed.y,get_window().size.y-110.))
	dialog.popup_centered()

func offset_contact_face(face: Dictionary, shift: int, offset: int) -> String:
	var tooth := posmod(int(face.rotate) + 11 * shift + offset, 22)
	for pair in mechanism.specification.get("keys", {}).values():
		for case_index in pair.size():
			var candidate: Dictionary = pair[case_index]
			if int(candidate.tilt) == int(face.tilt) and posmod(int(candidate.rotate) + 11 * case_index, 22) == tooth:
				return str(candidate.glyph)
	return "Unknown"

func copy_replay_selector_trace() -> void:
	if not replay or view.camera_mode != view.DETENT_VIEW:
		return
	var offset := rotate_offset_amount.value if rotate_offset_preview.button_pressed else 0.0
	var trace := selector_trace(mechanism.last, offset, slow_takeup_preview.button_pressed)
	if not trace.is_empty():
		DisplayServer.clipboard_set(trace)
		document_notice.text = "Modeled selector trace copied"

func draw_spring():
	var cycle := mechanism.last
	if cycle.get("selector_code",{}).is_empty(): return
	var command := PackedVector2Array()
	var head := PackedVector2Array()
	var home := 11.*int(cycle.shift)
	var capture := mechanism.capture_result(cycle,spring_setting.selected)
	var low := -1.
	var high := 1.
	for i in 101:
		var t := i*.01
		var state := mechanism.captured_spring(cycle,t,spring_setting.selected,capture)
		var lift := Cycle.stroke(t,mechanism.timing("rotate_detent_start"),mechanism.timing("detent_end"),
			mechanism.timing("rotate_detent_release"),mechanism.timing("rotate_detent_clear"))
		var angle: float = Cycle.Capture.pose(capture,state.head,lift).angle-home
		low = minf(low,state.head-home-state.slack)
		high = maxf(high,angle)
		command.append(Vector2(spring_plot.size.x*t,state.head-home-state.slack))
		head.append(Vector2(spring_plot.size.x*t,angle))
	for points in [command,head]:
		for i in points.size():
			points[i].y = 4.+(spring_plot.size.y-8.)*inverse_lerp(high,low,points[i].y)
	spring_plot.draw_rect(Rect2(Vector2.ZERO,spring_plot.size),Color("#122027"))
	spring_plot.draw_polyline(command,Color("#eab457"),3.,true)
	spring_plot.draw_polyline(head,Color("#89e8d2"),1.5,true)
	var x := replay_phase*spring_plot.size.x
	spring_plot.draw_line(Vector2(x,0),Vector2(x,spring_plot.size.y),Color.WHITE)

func slow_takeup_angle(cycle: Dictionary, phase: float) -> float:
	return mechanism.spring_preview(cycle,phase,spring_setting.selected).head

func selector_trace(cycle: Dictionary, offset_preview: float, takeup_preview := false) -> String:
	var face: Dictionary = cycle.get("face", {})
	if face.is_empty():
		return ""
	var landmarks := {
		mechanism.timing("rotate_detent_start"): "rotate_detent_entry",
		mechanism.timing("contact"): "contact",
		mechanism.timing("rotate_detent_release"): "rotate_detent_release",
	}
	landmarks[Cycle.Capture.entry_time(mechanism.specification.timing)] = "skirt_entry"
	var phases: Array = landmarks.keys()
	for step in range(21):
		var phase := step / 20.0
		if not landmarks.has(phase):
			phases.append(phase)
	phases.sort()
	var rows := PackedStringArray([
		"event,cycle_percent,shaft_degrees,key,case,requested_glyph,contact_preview_glyph,tilt_target,rotate_target_teeth,tilt,rotate_selector_teeth,element_teeth_from_lowercase_home,nominal_tilt_detent_fraction,nominal_rotate_detent_fraction,preview,spring_preload_fraction,start_error_teeth,slack_teeth,tape_tension_relative,capture,entry_teeth,actual_detent_fraction"
	])
	var glyph := csv_field(str(face.glyph))
	var key := csv_field(str(cycle.key))
	var case_name := "upper" if int(cycle.shift) else "lower"
	var contact_glyph := ""
	var preview := "nominal"
	if not is_equal_approx(offset_preview, roundf(offset_preview)):
		preview = "fractional_rotate_offset"
	elif not is_zero_approx(offset_preview):
		preview = "one_tooth_offset" if absf(offset_preview)==1. else "multi_tooth_offset"
	if takeup_preview:
		preview = "illustrative_slow_takeup"
	var capture := mechanism.capture_result(cycle,spring_setting.selected if takeup_preview else -1,offset_preview)
	contact_glyph = csv_field(offset_contact_face(face,int(cycle.shift),capture.delta)) if capture.seated else ""
	for phase in phases:
		var pose := mechanism.pose(cycle, phase)
		var element := slow_takeup_angle(cycle, phase) if takeup_preview else float(pose.rotate) + float(offset_preview)
		var fields := ",,,,"
		if takeup_preview:
			var state := mechanism.captured_spring(cycle,phase,spring_setting.selected,capture)
			element = state.head
			fields = ",%.3f,%.5f,%.5f,%.5f" % [state.pull,state.initial,state.slack,state.tension]
		var actual := Cycle.Capture.pose(capture,element,pose.rotate_detent)
		element = actual.angle
		fields += ",%s,%.5f,%.5f" % [capture.outcome,capture.entry,actual.travel]
		rows.append("%s,%.4f,%.4f,%s,%s,%s,%s,%d,%d,%.5f,%.5f,%.5f,%.5f,%.5f,%s" % [
			landmarks.get(phase, ""), phase * 100.0, phase * 180.0, key, case_name,
			glyph, contact_glyph, int(face.tilt), int(face.rotate), float(pose.tilt),
			float(pose.selector.rotate_output), element,
			float(pose.tilt_detent), float(pose.rotate_detent), preview]+fields)
	return "\n".join(rows) + "\n"

func csv_field(value: String) -> String:
	return "\"" + value.replace("\"", "\"\"") + "\""

func selector_labels(ids: Array) -> String:
	var labels := PackedStringArray()
	for id in ids:
		labels.append("R−5" if id == "neg5" else str(id).to_upper())
	return ", ".join(labels) if not labels.is_empty() else "None"
