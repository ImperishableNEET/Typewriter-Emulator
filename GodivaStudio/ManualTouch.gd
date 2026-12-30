extends CheckButton
## Both manual desks use the same keyboard and calibration profile.
const Reader = preload("res://WootingTouch.gd")
const Calibration = preload("res://TouchCalibration.gd")
const PATH = "user://wooting.cfg"
var reader: Reader
var preferences := ConfigFile.new()
var settings_toggle := CheckButton.new()
var status := Label.new()
var save_error := false

func setup(touch: Reader, restore: bool):
	reader = touch
	name = "Wooting"
	text = "Wooting"
	focus_mode = FOCUS_NONE
	if restore and preferences.load(PATH) == OK:
		var stored = preferences.get_value("input","curve",[])
		if Reader.valid_curve(stored): reader.anchors = stored
		if preferences.get_value("input","enabled",false) == true:
			set_pressed_no_signal(true)
			reader.start()
	toggled.connect(set_enabled)
	refresh_status()

func add_settings(parent: Control, window: Window):
	settings_toggle.text = "Wooting analog touch"
	settings_toggle.button_pressed = button_pressed
	settings_toggle.toggled.connect(func(on: bool): button_pressed = on)
	parent.add_child(settings_toggle)
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	parent.add_child(status)
	var calibration := Calibration.new()
	parent.add_child(calibration)
	calibration.setup(reader,preferences,window)
	refresh_status()

func set_enabled(on: bool):
	settings_toggle.set_pressed_no_signal(on)
	if on: reader.start()
	else: reader.clean_up()
	preferences.set_value("input","enabled",on)
	save_error = preferences.save(PATH) != OK
	refresh_status()

func refresh_status():
	var message := reader.status
	if save_error: message += " · Could not save preference"
	if status.text != message:
		status.text = message
		tooltip_text = "Use measured key speed for strike strength. " + message

func _process(_delta: float):
	reader.poll()
	refresh_status()

func _exit_tree():
	if reader: reader.clean_up()
