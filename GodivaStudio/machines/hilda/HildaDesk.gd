extends Control

const Shelf = preload("res://machines/MachineShelf.gd")
const CameraMenu = preload("res://machines/CameraMenu.gd")
const OVERVIEW := 40
const Writer = preload("res://Writer.gd")
const PANGRAM := "The quick brown fox jumps over the lazy dog."
const LINE_SPACING := [1.0, 1.5, 2.0, 0.0]
@export var machine_profile:Resource
var writer
var machine
var paper = preload("res://Paper.gd").new()
var reading_line = preload("res://ReadingLine.gd").new()
var page_title := Label.new()
var status := Label.new()
var stack_action:Button
var previous:Button
var next:Button
var draft:Button
var viewed_page := -1
var save_timer := Timer.new()
var autosave_thread := Thread.new()
var autosave_path := ""
var demo_timer := Timer.new()
var demo_button:Button
var demo_index := -1
var queued_text := ""
var strike_audio
var spacing_control := OptionButton.new()
var tabs_control := MenuButton.new()
var shift_keys := {}
var shift_chord := false
var pending_shift_release := false
var correcting_space_source := ""
var documents = preload("res://machines/hilda/HildaDocuments.gd").new()
const Wooting = preload("res://WootingTouch.gd")
var wooting := Wooting.new()
const ManualTouch = preload("res://ManualTouch.gd")
var analog_control: ManualTouch
var touch_control := OptionButton.new()
var ribbon_control := OptionButton.new()
var ribbon_readout: Label
var layout_control := CheckButton.new()
var machine_settings := AcceptDialog.new()
var setting_controls := {}
var select_view: Callable
var relax_bend_button: Button
var straighten_sheet_button: Button

func _ready():
	writer = Writer.new(machine_profile.load_manifest(), machine_profile)
	writer.load_autosave(machine_profile.autosave_path)
	Shelf.collect_pages(writer)
	var bg := ColorRect.new()
	bg.color = Color("#202b2c")
	add_child(bg)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var padding := MarginContainer.new()
	add_child(padding)
	padding.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["left","right","top","bottom"]:
		padding.add_theme_constant_override("margin_" + side, 18)
	var main := VBoxContainer.new()
	padding.add_child(main)
	main.add_theme_constant_override("separation", 10)
	var header := HBoxContainer.new()
	main.add_child(header)
	header.add_theme_constant_override("separation", 16)
	heading(header, machine_profile.nickname, 40)
	heading(header, machine_profile.model, 17)
	Shelf.selector(header, machine_profile.id, switch_machine)
	main.add_child(HSeparator.new())
	var panels := HSplitContainer.new()
	panels.size_flags_vertical = Control.SIZE_EXPAND_FILL
	main.add_child(panels)
	var left := VBoxContainer.new()
	var right := VBoxContainer.new()
	for pane in [left, right]:
		panels.add_child(pane)
		pane.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.size_flags_stretch_ratio = 1.7
	var tools := HBoxContainer.new()
	left.add_child(tools)
	var title := heading(tools, "Operator’s view", 22)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var views := MenuButton.new()
	tools.add_child(views)
	views.text = "View ▾"
	views.focus_mode = Control.FOCUS_NONE
	CameraMenu.populate(views.get_popup(), 0, OVERVIEW, {
		1: "Carriage close-up", 2: "Rear view", 3: "Linkage cutaway",
		4: "Escapement close-up", 5: "Backspace linkage",
	})
	var trace := CheckButton.new()
	trace.text = "Trace action"
	trace.tooltip_text = "Highlight the key, wires, rocker and typebar of the last action you moved."
	trace.focus_mode = Control.FOCUS_NONE
	trace.button_pressed = true
	trace.hide()
	var inspection := HFlowContainer.new()
	left.add_child(inspection)
	inspection.hide()
	inspection.add_child(trace)
	var speed := OptionButton.new()
	speed.focus_mode = Control.FOCUS_NONE
	for caption in ["Real time", "¼ speed", "¹⁄₁₆ speed"]:
		speed.add_item(caption)
	speed.item_selected.connect(func(index: int): machine.inspection_rate = [1.0, 0.25, 0.0625][index])
	inspection.add_child(speed)
	var replay := button(inspection, "Replay stroke", func(): machine.replay_last())
	replay.tooltip_text = "Repeat the last printing motion on this sheet without adding ink or advancing the ribbon."
	var pause := CheckButton.new()
	pause.text = "Pause action"
	pause.focus_mode = Control.FOCUS_NONE
	inspection.add_child(pause)
	var step := button(inspection, "Step action", func(): machine.step_action())
	step.tooltip_text = "Advance a paused stroke by one thirty-second of its travel time. A step that reaches contact plays the strike."
	step.disabled = true
	var engagement := Label.new()
	inspection.add_child(engagement)
	pause.toggled.connect(func(active: bool):
		machine.inspection_paused = active
		step.disabled = not active)
	trace.toggled.connect(func(enabled: bool):
		machine.trace_enabled = enabled
		machine.show_action_trace(machine.posed_key))
	select_view = func(index):
		match index:
			1: machine.set_carriage_view(true)
			3: machine.set_linkage_view()
			4: machine.set_escapement_view()
			5: machine.set_backspace_view()
			OVERVIEW: machine.set_internal_overview()
			_: machine.set_rear_view(index == 2)
		title.text = views.get_popup().get_item_text(views.get_popup().get_item_index(index))
		trace.visible = index in [3, OVERVIEW]
		inspection.visible = index in [3, 4, 5, OVERVIEW]
		if not inspection.visible:
			pause.button_pressed = false
	views.get_popup().id_pressed.connect(select_view)
	var support := OptionButton.new()
	support.focus_mode = Control.FOCUS_NONE
	for caption in ["Rest folded", "Rest raised", "Rest extended"]:
		support.add_item(caption)
	support.tooltip_text = "Fold, raise or extend the rear paper support"
	support.item_selected.connect(func(index): machine.set_paper_support(index))
	var cover := Button.new()
	tools.add_child(cover)
	cover.text = "Open cover"
	cover.toggle_mode = true
	cover.focus_mode = Control.FOCUS_NONE
	cover.toggled.connect(func(open):
		machine.set_cover_open(open)
		cover.text = "Close cover" if open else "Open cover")
	machine = machine_profile.rig_script.new()
	left.add_child(machine)
	machine.size_flags_vertical = Control.SIZE_EXPAND_FILL
	machine.setup(writer)
	writer.ribbon_contact_shift = Callable(machine, "ribbon_contact_shift_mm")
	ribbon_readout = heading(left,"",14)
	ribbon_readout.tooltip_text = "Wound ribbon on each reel, take-up direction, black and red wear at the type point, and loose ribbon length."
	engagement.text = machine.escape_phase
	machine.escapement_phase_changed.connect(func(phase: String): engagement.text = phase)
	machine.cover_changed.connect(func(open: bool):
		cover.set_pressed_no_signal(open)
		cover.text = "Close cover" if open else "Open cover")
	machine.printing_key_pressed.connect(press_cap)
	machine.carriage_control_requested.connect(operate_carriage)
	support.select(machine.support_setting)
	machine.carriage_controls_changed.connect(func(): support.select(machine.support_setting))
	machine.carriage_controls_changed.connect(carriage_controls_changed)
	machine.return_grabbed.connect(allow_hand_return)
	machine.return_pulled.connect(refresh)
	machine.return_travel_started.connect(func(columns: float):
		sound_service("return_short" if columns < 12 else "return", Time.get_ticks_msec()))
	strike_audio = preload("res://machines/hilda/HildaAudio.gd").new()
	add_child(strike_audio)
	strike_audio.setup(machine)
	right.add_child(page_title)
	page_title.add_theme_font_size_override("font_size", 22)
	right.add_child(paper)
	paper.writer = writer
	paper.clip_contents = true
	paper.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var nav := HFlowContainer.new()
	right.add_child(nav)
	stack_action = button(nav, "Stack sheet", stack_sheet)
	previous = button(nav, "Stack", func():browse(writer.data.finished_pages.size()-1 if viewed_page<0 else viewed_page-1))
	next = button(nav, "Next ›", func():browse(viewed_page+1))
	draft = button(nav, "Back to draft", func():browse(-1))
	relax_bend_button = button(nav, "Relax bend", relax_postcard)
	relax_bend_button.tooltip_text = "Release the held bend. Paper that slipped stays in its new position."
	straighten_sheet_button = button(nav,"Straighten sheet",func(): machine.straighten_sheet())
	straighten_sheet_button.tooltip_text = "Reseat the mounted sheet at its current line and relax any bend."
	right.add_child(reading_line)
	reading_line.writer = writer
	reading_line.custom_minimum_size.y = 64
	var footer := HFlowContainer.new()
	main.add_child(footer)
	footer.add_child(support)
	var layout := layout_control
	footer.add_child(layout)
	if OS.get_name() == "Windows":
		analog_control = ManualTouch.new()
		footer.add_child(analog_control)
		analog_control.setup(wooting,true)
	layout.text = "Olympia layout"
	layout.focus_mode = Control.FOCUS_NONE
	layout.button_pressed = writer.data.physical
	layout.tooltip_text = "Use the photographed key positions. With this off, type the character shown on your computer keyboard."
	layout.toggled.connect(func(enabled):
		writer.data.physical=enabled
		save_timer.start())
	button(footer, "Key guide", show_key_guide)
	demo_button = button(footer, "Type pangram", toggle_pangram)
	demo_button.tooltip_text = "Type the quick brown fox sentence on the mounted sheet"
	add_child(demo_timer)
	demo_timer.one_shot = true
	demo_timer.timeout.connect(type_demo_character)
	var ribbon := ribbon_control
	footer.add_child(ribbon)
	ribbon.focus_mode = Control.FOCUS_NONE
	for color in machine_profile.ribbon_modes: ribbon.add_item(color + " ribbon")
	ribbon.select(machine_profile.ribbon_modes.find(writer.data.ribbon))
	ribbon.item_selected.connect(func(index):
		writer.data.ribbon = machine_profile.ribbon_modes[index]
		refresh()
		save_timer.start())
	footer.add_child(spacing_control)
	spacing_control.focus_mode = Control.FOCUS_NONE
	spacing_control.tooltip_text = "Line-spacing selector on the left carriage end"
	for label in ["Single spacing", "1½ spacing", "Double spacing", "Free platen"]:
		spacing_control.add_item(label)
	spacing_control.item_selected.connect(func(index): operate_carriage("spacing", index))
	footer.add_child(tabs_control)
	tabs_control.text = "Tab stops ▾"
	tabs_control.focus_mode = Control.FOCUS_NONE
	var tab_menu := tabs_control.get_popup()
	tab_menu.add_item("Advance to next stop   (Tab)")
	tab_menu.add_item("Set stop here   (Ctrl+=)")
	tab_menu.add_item("Clear stop here   (Ctrl+−)")
	tab_menu.add_item("Clear all stops   (Ctrl+.)")
	tab_menu.id_pressed.connect(func(index):
		operate_carriage(["tab", "tab_set", "tab_clear", "tab_clear_all"][index], 1.0))
	footer.add_child(status)
	var controls := MenuButton.new()
	controls.text = "Machine ▾"
	controls.focus_mode = Control.FOCUS_NONE
	footer.add_child(controls)
	var operations := controls.get_popup()
	for operation in ["Engage Shift Lock", "Set left margin here", "Set right margin here", "Reset machine · keep sheet", "Touch, ink and sound…", "One-roller postcard", "Escapement study…"]:
		operations.add_item(operation)
	operations.id_pressed.connect(operate_machine_menu)
	operations.about_to_popup.connect(func():
		operations.set_item_text(0, "Release Shift Lock" if writer.data.locked else "Engage Shift Lock")
		for index in [1, 2]: operations.set_item_disabled(index, viewed_page >= 0))
	touch_control.focus_mode = Control.FOCUS_NONE
	touch_control.tooltip_text = "Simulated key touch. Lower settings yield lighter strikes."
	for option in ["Light touch", "Medium touch", "Firm touch", "Heavy touch"]:
		touch_control.add_item(option)
	touch_control.item_selected.connect(func(index):
		writer.set_touch_regulator(index)
		carriage_controls_changed())
	footer.add_child(touch_control)
	build_machine_settings()
	add_child(save_timer)
	save_timer.one_shot = true
	save_timer.wait_time = 0.45
	save_timer.timeout.connect(_autosave)
	writer.ribbon_slack_changed.connect(func():
		ribbon_readout.text = writer.ribbon_summary()
		save_timer.start())
	documents.setup(self, header, right)
	if not writer.data.sheet_loaded and not writer.data.finished_pages.is_empty():
		browse(writer.data.finished_pages.size()-1)
	refresh()

func heading(parent:Control, caption:String, points:int) -> Label:
	var label := Label.new()
	parent.add_child(label)
	label.text = caption
	label.add_theme_font_size_override("font_size", points)
	return label

func operate_machine_menu(index: int):
	match index:
		6:
			demo_timer.paused = true
			release_inputs()
			var study := preload("res://machines/hilda/HildaStudy.gd").new()
			add_child(study)
			study.tree_exiting.connect(func(): demo_timer.paused = false)
			study.setup(machine_profile)
		0: set_shift_lock(not writer.data.locked)
		1, 2: machine.set_margin_stop("left" if index == 1 else "right", writer.data.col)
		3: reset_mechanism()
		4:
			release_inputs()
			for key in setting_controls:
				var control: Control = setting_controls[key]
				if control is Slider: control.set_value_no_signal(float(writer.data[key]))
				else: control.set_pressed_no_signal(bool(writer.data[key]))
			machine_settings.popup_centered()
		5:
			if writer.data.sheet_loaded and not writer.data.events.is_empty():
				documents.confirm("One-roller postcard","Stack the mounted sheet and load a one-roller postcard?",load_practice_postcard)
			else: load_practice_postcard()

func load_practice_postcard():
	release_inputs()
	machine.flush()
	if writer.data.sheet_loaded and not writer.data.events.is_empty() and not writer.finish_page():
		documents.notice("Could not stack the mounted sheet")
		return
	writer.new_stock("Postcard")
	writer.data.bail_up = false
	writer.data.bail_lift = 0.
	writer.data.bail_left = .38
	writer.data.bail_right = .92
	writer.data.paper_loose = false
	writer.data.half = 21.
	writer.data.platen_half = 21.
	writer.data.ratchet_half = 21.
	writer.data.grip_half = 21.
	writer.move_col(writer.bank_center_column())
	documents.set_carbon_view(false)
	browse(-1)
	select_view.call(1)
	machine.yaw = -.45
	machine.elevation = .42
	machine.camera_pan = Vector3(0,.22,0)
	machine._frame()
	documents.notice("One roller grips the card. Drag a corner; Ctrl on release holds the bend.")
	save_timer.start()

func relax_postcard():
	if viewed_page >= 0 or not writer.data.sheet_loaded: return
	machine.postcard_flex.relax()
	carriage_controls_changed()

func build_machine_settings():
	machine_settings.title = "Hilda · Touch, ink and sound"
	add_child(machine_settings)
	var fields := VBoxContainer.new()
	machine_settings.add_child(fields)
	if OS.get_name() == "Windows":
		analog_control.add_settings(fields,machine_settings)
	var captions := {
		"touch": "Touch variation", "alignment": "Alignment wear", "freshness": "Ribbon freshness",
		"volume": "Master volume", "keys_volume": "Keys and spacebar", "controls_volume": "Carriage and controls",
	}
	for key in captions:
		var row := HBoxContainer.new()
		fields.add_child(row)
		var label := heading(row, captions[key], 16)
		label.custom_minimum_size.x = 175
		var slider := HSlider.new()
		slider.max_value = 1.0
		slider.step = 0.01
		slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		slider.custom_minimum_size.x = 155
		slider.value_changed.connect(set_machine_preference.bind(key))
		row.add_child(slider)
		setting_controls[key] = slider
	var spatial := CheckButton.new()
	spatial.text = "3D sound follows the operator’s view"
	spatial.toggled.connect(set_machine_preference.bind("spatial_audio"))
	fields.add_child(spatial)
	setting_controls["spatial_audio"] = spatial

func set_machine_preference(value, key: String):
	writer.data[key] = value
	save_timer.start()

func button(parent:Control, caption:String, action:Callable) -> Button:
	var control := Button.new()
	parent.add_child(control)
	control.text = caption
	control.focus_mode = Control.FOCUS_NONE
	control.pressed.connect(action)
	return control

func _unhandled_key_input(event:InputEvent):
	if not event is InputEventKey or machine_settings.visible: return
	var code:int = event.physical_keycode if event.physical_keycode else event.keycode
	if documents.shortcut(event, code):
		get_viewport().set_input_as_handled()
		return
	if not documents.can_forward(): return
	if code == KEY_SPACE and (not event.pressed or not (event.ctrl_pressed or event.alt_pressed or event.meta_pressed)):
		if not event.echo: set_correcting_space("keyboard", event.pressed)
		get_viewport().set_input_as_handled()
		return
	if event.ctrl_pressed and not (event.alt_pressed or event.meta_pressed or event.shift_pressed) and code == KEY_V:
		if event.pressed and not event.echo: type_clipboard()
		get_viewport().set_input_as_handled()
		return
	if event.pressed and code == KEY_ESCAPE and demo_index >= 0:
		stop_demo()
		get_viewport().set_input_as_handled()
		return
	if handle_shift(event, code):
		get_viewport().set_input_as_handled()
		return
	if not event.pressed or not (event.ctrl_pressed or event.alt_pressed or event.meta_pressed):
		if code == KEY_END:
			if event.pressed: release_correcting_space()
			if not event.echo: machine.set_carriage_release(event.pressed)
			get_viewport().set_input_as_handled()
			return
		if code == KEY_BACKSLASH:
			if not event.echo: machine.set_margin_release(event.pressed)
			get_viewport().set_input_as_handled()
			return
		if event.pressed and writer.carriage_held() and code in [KEY_LEFT, KEY_RIGHT]:
			writer.slide_carriage(writer.carriage_column() + (-1 if code == KEY_LEFT else 1))
			carriage_controls_changed()
			get_viewport().set_input_as_handled()
			return
	var tab_action := ""
	if not (event.alt_pressed or event.meta_pressed):
		if event.ctrl_pressed:
			if code in [KEY_EQUAL, KEY_PLUS, KEY_KP_ADD]: tab_action = "tab_set"
			elif code in [KEY_MINUS, KEY_KP_SUBTRACT]: tab_action = "tab_clear"
			elif code == KEY_PERIOD and not event.shift_pressed: tab_action = "tab_clear_all"
		elif code == KEY_TAB and not event.shift_pressed:
			tab_action = "tab"
	if not tab_action.is_empty():
		if event.pressed and not event.echo: operate_carriage(tab_action, 1.0)
		get_viewport().set_input_as_handled()
		return
	if event.alt_pressed and not (event.ctrl_pressed or event.meta_pressed or event.shift_pressed) and event.keycode in [KEY_UP,KEY_DOWN]:
		if event.pressed: operate_carriage("platen",-1.0 if event.keycode==KEY_UP else 1.0)
		get_viewport().set_input_as_handled()
		return
	if event.ctrl_pressed or event.alt_pressed or event.meta_pressed:
		var shortcuts:Dictionary = machine_profile.keyboard.SHORTCUTS
		if event.ctrl_pressed and event.alt_pressed and event.shift_pressed and not event.meta_pressed and shortcuts.has(event.keycode):
			if event.pressed and not event.echo:
				stop_demo()
				type_character(shortcuts[event.keycode], false, true)
			get_viewport().set_input_as_handled()
		return
	if not event.pressed or event.echo: return
	if not writer.data.physical and event.unicode>=32:
		var character := String.chr(event.unicode)
		if writer.mappings.has(character) or character==" ":
			stop_demo()
			type_character(character,false,false,-1.,Wooting.hid_for(code))
			get_viewport().set_input_as_handled()
		return
	if not writer.data.physical: code = event.keycode
	if not writer.data.physical and not event.shift_pressed and code in [KEY_1, KEY_KP_1]:
		stop_demo()
		type_character("1",false,false,-1.,Wooting.hid_for(code))
		get_viewport().set_input_as_handled()
		return
	var printable:String = machine_profile.keyboard.physical_pair(code)
	if not printable.is_empty():
		press_cap(printable,event.shift_pressed,-1.,Wooting.hid_for(code))
		get_viewport().set_input_as_handled()
		return
	var chars := {KEY_BACKSPACE:"\b", KEY_ENTER:"\n", KEY_KP_ENTER:"\n"}
	if chars.has(event.keycode):
		stop_demo()
		type_character(chars[event.keycode])
		get_viewport().set_input_as_handled()

func _input(event:InputEvent):
	# A control that acquires focus after key-down must not swallow the release.
	if correcting_space_source == "keyboard" and event is InputEventKey and not event.pressed:
		var code:int = event.physical_keycode if event.physical_keycode else event.keycode
		if code == KEY_SPACE:
			release_correcting_space()
			get_viewport().set_input_as_handled()

func set_correcting_space(source:String, held:bool):
	if not held:
		if source == correcting_space_source: release_correcting_space()
		return
	if not correcting_space_source.is_empty() or viewed_page >= 0 or not documents.can_forward() or machine_settings.visible or machine.registration_pulled: return
	stop_demo()
	var before:float = writer.carriage_column()
	var clock := Time.get_ticks_msec()
	if writer.hold_correcting_space(clock):
		correcting_space_source = source
		machine.set_correcting_space(1.0, before, writer.carriage_column())
		sound_service("space", clock)
		if writer.bell: strike_audio.play_service("bell")
		save_timer.start()
	refresh()

func release_correcting_space():
	if correcting_space_source.is_empty(): return
	var before:float = writer.strike_column()
	correcting_space_source = ""
	writer.correcting_space_held = false
	machine.set_correcting_space(0.0, before, writer.carriage_column())
	refresh()
	save_timer.start()

func handle_shift(event: InputEventKey, code: int) -> bool:
	if code not in [KEY_CTRL, KEY_SHIFT]:
		if event.pressed:
			if shift_chord: pending_shift_release = false
			shift_chord = false
			if not event.ctrl_pressed: release_pending_shift_lock()
		return false
	if event.echo: return true
	if event.pressed:
		shift_chord = not (event.alt_pressed or event.meta_pressed) and (
			(code == KEY_CTRL and event.shift_pressed) or (code == KEY_SHIFT and event.ctrl_pressed))
	elif shift_chord:
		shift_chord = false
		pending_shift_release = false
		set_shift_lock(not writer.data.locked)
	if code == KEY_SHIFT:
		var source := "Right shift" if event.location == KEY_LOCATION_RIGHT else "Left shift"
		if event.pressed and writer.data.locked and not event.ctrl_pressed:
			pending_shift_release = true
		elif not event.pressed:
			release_pending_shift_lock()
		change_shift(source, event.pressed, false)
	return true

func release_pending_shift_lock():
	if not pending_shift_release: return
	pending_shift_release = false
	set_shift_lock(false)

func set_shift_lock(locked: bool):
	if writer.data.locked == locked: return
	writer.data.locked = locked
	writer.message = "Shift Lock engaged" if locked else "Shift Lock released"
	save_timer.start()
	refresh()

func change_shift(source: String, held: bool, pointer := false):
	var input_id := source + (" pointer" if pointer else " keyboard")
	if held == shift_keys.has(input_id): return
	if held:
		shift_keys[input_id] = true
		if pointer: set_shift_lock(false)
	else:
		shift_keys.erase(input_id)
	machine.set_shift(not shift_keys.is_empty())
	strike_audio.play_service("shift_press" if held else "shift_release", 1.0, "normal", source)

func press_cap(key:String, shifted:bool, strength := -1.0, hid := 0):
	stop_demo()
	if key == "Space":
		type_character(" ", false, false, strength)
		return
	var faces:Array = machine_profile.keyboard.faces_for(key)
	if faces.size()==2:
		var upper:bool = shifted or writer.data.locked or not shift_keys.is_empty()
		type_character(faces[int(upper)], upper and faces[0]==faces[1], true, strength, hid)

func show_key_guide():
	var guide := AcceptDialog.new()
	add_child(guide)
	guide.title = "Hilda’s printing keyboard"
	guide.dialog_text = machine_profile.operator_notes
	guide.confirmed.connect(guide.queue_free)
	guide.canceled.connect(guide.queue_free)
	guide.popup_centered()

func stop_demo():
	demo_index = -1
	queued_text = ""
	demo_timer.stop()
	demo_button.text = "Type pangram"

func toggle_pangram():
	if demo_index >= 0:
		stop_demo()
		return
	if viewed_page >= 0 or not writer.data.sheet_loaded: return
	start_typing(PANGRAM)

func type_clipboard():
	if viewed_page >= 0 or not writer.data.sheet_loaded: return
	var copy := DisplayServer.clipboard_get().replace("\r\n", "\n").replace("\r", "\n")
	var unsupported: Array = writer.unsupported(copy)
	if not unsupported.is_empty():
		writer.message = "Hilda has no key for " + ", ".join(unsupported)
		refresh()
		return
	if not copy.is_empty(): start_typing(writer.expanded(copy))

func start_typing(value: String):
	release_correcting_space()
	queued_text = value
	demo_index = 0
	demo_button.text = "Stop typing"
	type_demo_character()

func type_demo_character():
	if demo_index < 0: return
	if demo_index >= queued_text.length() or viewed_page >= 0 or not writer.data.sheet_loaded:
		stop_demo()
		return
	# Return before a word that would cross the right margin.
	if demo_index == 0 or queued_text[demo_index-1] in [" ", "\n", "\t"]:
		var word := queued_text.substr(demo_index).get_slice(" ",0).get_slice("\n",0).get_slice("\t",0)
		var word_length := word.length()
		if word_length > 0 and writer.data.col > writer.data.left and writer.data.col + word_length - 1 > writer.data.right:
			type_character("\n")
			if writer.message != "":
				stop_demo()
				return
	var glyph := queued_text[demo_index]
	if glyph != "\n" and writer.data.col > writer.data.right:
		type_character("\n")
		if writer.message.is_empty() and glyph != " ": type_character(glyph)
	else: type_character(glyph)
	if not writer.message.is_empty():
		stop_demo()
		return
	demo_index += 1
	if demo_index == queued_text.length():
		stop_demo()
	else:
		demo_timer.start(clampf(writer.paste_interval(glyph,queued_text[demo_index],5.5),0.11,0.4))

func type_character(character:String, duplicate_face_shift:=false, exact_face:=false, pointer_strength := -1.0, hid := 0):
	if viewed_page >= 0 or not writer.data.sheet_loaded or machine.registration_pulled or machine.return_pull.active or machine.hand_paper.remaining_feed() > 0: return
	if character in [" ", "\b", "\t", "\n"]: release_correcting_space()
	if writer.data.locked and not exact_face and writer.mappings.has(character):
		var faces:Array = writer.pair_for(writer.mappings[character][0])
		if faces.size() == 2:
			duplicate_face_shift = faces[0] == faces[1]
			character = faces[1]
	var prior_column:int = writer.data.col
	var prior_half:float = writer.data.half
	var prior_platen:float = writer.data.platen_half
	var clock := Time.get_ticks_msec()
	writer.postcard_registration = machine.postcard_flex.registration()
	var analog := hid != 0 and wooting.connected
	var pressed_ms := Time.get_unix_time_from_system()*1000. if analog else 0.
	var event = writer.action(character, clock, true, analog, pointer_strength, true)
	if event.is_empty():
		if character == " " and writer.data.col != prior_column:
			machine.space_advance(prior_column)
			sound_service("space", clock)
		elif character == "\n" and writer.message.is_empty():
			machine.carriage_motion("return",prior_column,prior_half,prior_platen)
			sound_service("return_short" if abs(prior_column - writer.data.col) < 12 else "return", clock)
		elif character == "\t" and writer.message.is_empty():
			machine.carriage_motion("tab",prior_column,prior_half,prior_platen)
			if writer.data.col != prior_column: sound_service("tab", clock)
		elif character == "\b" and writer.data.col != prior_column:
			machine.carriage_motion("backspace", prior_column, prior_half, prior_platen)
			sound_service("backspace", clock)
		refresh()
	else:
		# Both faces on the comma and period slugs print the same character.
		if duplicate_face_shift: event.shift = true
		# A shallow actuation point can generate the key event before the
		# reader has measured the rest of the downstroke.
		if analog: match_downstroke(event,hid,pressed_ms)
		machine.strike(event, func():
			if analog and not event.has("downstroke_speed"):
				match_downstroke(event,hid,pressed_ms)
			if writer.owns_event(event) and not event.miss and not event.jam: strike_audio.play_strike(event)
			writer.postcard_registration = machine.postcard_flex.strike_registration(float(event.col))
			writer.deposit(event)
			refresh())
	if writer.bell: strike_audio.play_service("bell")
	save_timer.start()

func match_downstroke(event: Dictionary, hid: int, pressed_ms: float):
	var speed := wooting.take_speed(hid,pressed_ms)
	if speed > 0.:
		writer.apply_downstroke(event,speed,event.ribbon_transfer,wooting.touch_fraction(speed))

func sound_service(tag: String, clock: int):
	var gesture: Dictionary = writer.service_profile(tag, clock)
	strike_audio.play_service(tag, float(gesture.gain), str(gesture.sound_tempo))

func reset_mechanism():
	stop_demo()
	machine.flush()
	release_inputs()
	writer.reset_mechanism()
	carriage_controls_changed()

func release_inputs():
	wooting.samples.clear()
	release_correcting_space()
	shift_keys.clear()
	shift_chord = false
	pending_shift_release = false
	machine.set_shift(false)
	machine.release_registration()
	machine.release_carriage_controls()

func carriage_controls_changed():
	if writer.carriage_held(): release_correcting_space()
	refresh()
	save_timer.start()

func allow_hand_return():
	if viewed_page >= 0 or not writer.data.sheet_loaded or writer.data.center_locked or writer.carriage_held() or machine.registration_pulled or machine.hand_paper.remaining_feed() > 0: return
	stop_demo()
	release_correcting_space()
	writer.message = ""
	machine.return_pull.permitted = true

func operate_carriage(control:String,value:float):
	if machine.return_pull.active: return
	if control == "correcting_space":
		set_correcting_space("pointer", value > 0.0)
		return
	if viewed_page >= 0 and not (control == "platen" and machine.hand_paper.staged): return
	if machine.registration_pulled and control!="register": return
	stop_demo()
	writer.message=""
	match control:
		"shift_left", "shift_right":
			change_shift("Left shift" if control == "shift_left" else "Right shift", value > 0.0, true)
			return
		"shift_lock":
			set_shift_lock(true)
			return
		"backspace":
			type_character("\b")
			return
		"tab":
			type_character("\t")
			return
		"tab_set", "tab_clear":
			if control == "tab_set": writer.set_tab_here()
			else: writer.clear_tab_here()
			machine.carriage_motion(control, writer.data.col, writer.data.half, writer.data.platen_half)
			var verb := "set" if control == "tab_set" else "cleared"
			writer.message = "Tab %s at column %d" % [verb, writer.data.col + 1]
		"tab_clear_all":
			writer.clear_all_tabs()
			machine.carriage_motion(control, writer.data.col, writer.data.half, writer.data.platen_half)
			writer.message = "All tab stops cleared"
		"return":
			type_character("\n")
			return
		"spacing":
			var index := int(value)
			if index < 0 or index >= LINE_SPACING.size(): return
			writer.data.spacing = LINE_SPACING[index]
			writer.data.free_platen = index==3
		"withdraw":
			if writer.finish_page(): browse(-1)
		"platen":
			if not writer.data.sheet_loaded and machine.hand_paper.staged and value > 0:
				writer.new_stock(machine.hand_paper.stock)
				writer.data.hilda_intake = machine.hand_paper.intake_length()
				writer.data.paper_side = clampf(writer.data.edge_guide_mm*.01*.025/machine.COLUMN_PITCH + writer.dimensions().x*.0125/writer.PITCH,-.8,.8)
				browse(-1)
			var before:float = writer.data.half
			var before_platen:float = writer.data.platen_half
			value = machine.hand_paper.roll_in(value)
			writer.turn(value)
			machine.carriage_motion("platen",writer.data.col,before,before_platen)
			if before_platen != writer.data.platen_half and not writer.data.free_platen:
				sound_service("platen", Time.get_ticks_msec())
		"register":
			if not machine.registration_pulled: return
			writer.PaperGrab.turn(writer,value,false)
		_: return
	refresh()
	save_timer.start()

func refresh():
	machine.sync()
	paper.queue_redraw()
	reading_line.queue_redraw()
	var count:int = writer.data.finished_pages.size()
	var reading := viewed_page >= 0
	spacing_control.disabled = reading
	tabs_control.disabled = reading
	touch_control.select(int(writer.data.touch_regulator))
	ribbon_control.select(machine_profile.ribbon_modes.find(writer.data.ribbon))
	ribbon_readout.text = writer.ribbon_summary()
	layout_control.set_pressed_no_signal(writer.data.physical)
	spacing_control.select(3 if writer.data.free_platen else maxi(0,LINE_SPACING.find(float(writer.data.spacing))))
	page_title.text = ("%s · Sheet %d of %d" % [str(writer.data.finished_pages[viewed_page].get("machine_id","godiva")).capitalize(), viewed_page+1, count]) if reading else ("Mounted sheet" if writer.data.sheet_loaded else "Empty platen")
	reading_line.visible = not reading and writer.data.sheet_loaded
	if demo_button: demo_button.disabled = reading or not writer.data.sheet_loaded
	previous.text = "‹ Previous" if reading else "Stack (%d)" % count
	previous.disabled = count == 0 or viewed_page == 0
	next.visible = reading
	next.disabled = viewed_page >= count-1
	draft.visible = reading and writer.data.sheet_loaded
	relax_bend_button.visible = not reading and writer.data.sheet_loaded
	straighten_sheet_button.visible = not reading and writer.data.sheet_loaded
	stack_action.text = "Stack sheet" if writer.data.sheet_loaded else "Load sheet"
	stack_action.visible = not reading or not writer.data.sheet_loaded
	var column := str(writer.strike_column() + 1.0) if writer.correcting_space_held else str(int(writer.data.col) + 1)
	status.text = writer.message if writer.message else "Line %s   Column %s" % [str(snappedf(1.+float(writer.data.half)/2.,0.01)), column]
	documents.sync()

func browse(index:int):
	if index < -1 or index >= writer.data.finished_pages.size(): return
	stop_demo()
	release_correcting_space()
	viewed_page = index
	paper.show_finished(writer.finished_image(index, paper.carbon) if index >= 0 else null)
	refresh()

func stack_sheet():
	release_correcting_space()
	machine.flush()
	if writer.data.sheet_loaded:
		if writer.finish_page(): browse(writer.data.finished_pages.size()-1)
	else:
		writer.new_stock("Letter")
		browse(-1)
	save_draft()

# Only the detached snapshot crosses threads. The worker never reads
# the live writer or touches the scene tree.
func _write_snapshot(path: String, snapshot: Dictionary, preserve_backup: bool) -> bool:
	var saved := preload("res://SessionStorage.gd").write_with_backup(
		path, JSON.stringify(snapshot), preserve_backup)
	_finish_completed_save.call_deferred()
	return saved

func _finish_completed_save():
	if autosave_thread.is_started() and not autosave_thread.is_alive():
		_finish_autosave()

func _autosave():
	if autosave_thread.is_alive():
		save_timer.start()
		return
	_finish_autosave()
	autosave_path = machine_profile.autosave_path
	var snapshot: Dictionary = writer.data.duplicate(true)
	var work := _write_snapshot.bind(autosave_path, snapshot, writer.recovered_autosave == autosave_path)
	if autosave_thread.start(work) != OK:
		save_draft()

func _finish_autosave():
	if not autosave_thread.is_started(): return
	if not autosave_thread.wait_to_finish():
		status.text = "Could not save Hilda’s draft"
	elif writer.recovered_autosave == autosave_path:
		writer.recovered_autosave = ""

func _exit_tree():
	_finish_autosave()

func save_draft():
	_finish_autosave()
	if not writer.save_file(machine_profile.autosave_path): status.text = "Could not save Hilda’s draft"

func switch_machine(target:String):
	_finish_autosave()
	release_inputs()
	release_correcting_space()
	machine.flush()
	if Shelf.switch_to(self, writer, target) != OK: status.text = "Could not save the draft or open the selected machine"

func _notification(what):
	if what == NOTIFICATION_WM_CLOSE_REQUEST and machine:
		release_correcting_space()
		machine.flush()
		save_draft()
	if what in [NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_WM_WINDOW_FOCUS_OUT] and machine:
		release_inputs()
