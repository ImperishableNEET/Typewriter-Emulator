extends SceneTree

const SCENE := preload("res://machines/serena/SerenaDesk.tscn")
var desk
var machine
var errors := 0

func _initialize():
	call_deferred("run")

func check(ok: bool, message: String):
	if not ok:
		errors += 1
		push_error(message)

func key(code: Key, ctrl := false, pressed := true):
	var event := InputEventKey.new()
	event.keycode = code
	event.ctrl_pressed = ctrl
	event.pressed = pressed
	desk._input(event)

func tap(code: Key, ctrl := false):
	key(code, ctrl)
	machine.tick(1.0)
	key(code, ctrl, false)
	machine.tick(1.0)

func run():
	desk = SCENE.instantiate()
	root.add_child(desk)
	set_current_scene(desk)
	desk.set_process(false)
	machine = desk.mechanism
	desk.refresh_display()
	for control in desk.find_children("*", "Button", true, false):
		if control.text.begins_with("Clear tab") or control.text.begins_with("Set tab") or control.text.begins_with("Margin release"):
			check(not control.disabled, "Manual control is usable with motor off: " + control.text)
	desk.power_button.button_pressed = true
	var bells := [0]
	machine.bell_rang.connect(func(_cycle): bells[0] += 1)
	for pitch in [10, 12]:
		var step := 12 if pitch == 10 else 10
		machine.pitch = pitch
		var left := -360
		var right := 240
		var first := -240
		var second := -120
		desk.locate(0)
		desk.scale_control.moved.emit("left", left)
		desk.scale_control.moved.emit("right", right)
		check(machine.left_margin == left and machine.right_margin == right, "Sliding margins uses physical positions")
		desk.locate(first)
		tap(KEY_EQUAL, true)
		desk.locate(second)
		tap(KEY_EQUAL, true)
		desk.refresh_display()
		var blade: Node3D = desk.view.parts.get("TabBlade066")
		check(blade != null and absf(blade.rotation_degrees.x - 32.0) < 0.02,
			"The stop set at the second column is raised on the rack")
		tap(KEY_ENTER)
		check(machine.position == left, "Return reaches selected margin")
		var line: int = machine.line
		var count: int = machine.impressions.size()
		tap(KEY_SPACE)
		check(machine.position == left + step and machine.impressions.size() == count, "Space advances without printing")
		tap(KEY_TAB)
		check(machine.position == first, "Tab reaches first column")
		tap(KEY_A)
		tap(KEY_TAB)
		check(machine.position == second, "Second tab reaches next stop")
		tap(KEY_B)
		check(machine.impressions[-1].position == second and machine.impressions[-2].position == first, "Typed columns register")
		key(KEY_BACKSPACE, true)
		machine.tick(0.055)
		key(KEY_BACKSPACE, false, false)
		machine.tick(1.0)
		var stopped: int = machine.position
		machine.tick(1.0)
		check(stopped < second + step and stopped >= left and machine.position == stopped and machine.line == line,
			"Releasing EXP stops horizontal travel without indexing")
		desk.locate(first)
		tap(KEY_MINUS, true)
		desk.locate(left)
		tap(KEY_TAB)
		check(machine.position == second, "Cleared tab is skipped")
		desk.locate(second)
		tap(KEY_MINUS, true)
		var previous_bells: int = bells[0]
		desk.locate(right - step * 13)
		for i in 13:
			tap(KEY_SPACE)
		check(machine.position == right and bells[0] == previous_bells + 1, "Right margin approach rings once")
		count = machine.impressions.size()
		tap(KEY_C)
		check(machine.impressions.size() == count, "Right margin line lock blocks printing")
		tap(KEY_SPACE)
		check(machine.position == right + step, "Space can pass the right margin while print is locked")
		tap(KEY_BACKSLASH)
		tap(KEY_C)
		check(machine.impressions.size() == count + 1 and machine.position == right + 2 * step, "Margin release permits the next strike")
		desk.locate(left)
		tap(KEY_BACKSLASH)
		tap(KEY_BACKSPACE)
		check(machine.position == left - step, "Released backspace passes the left margin")
		line = machine.line
		tap(KEY_ENTER)
		check(machine.position == machine.MIN_POSITION and machine.line == line + 1,
			"Return below the left stop travels left and indexes")
		desk.locate(right - step)
		tap(KEY_A)
		tap(KEY_INSERT)
		tap(KEY_A)
		check(machine.impressions[-1].get("kind") == "lift" and machine.position == right - step,
			"Correction backs out of line lock and lifts the last letter without advancing")
		key(KEY_ENTER)
		var duration: float = machine.cycle_duration(machine.active)
		machine.tick(duration * 0.4)
		var partial_feed: float = machine.pose(machine.active, 0.3).line
		key(KEY_TAB)
		var interrupted: Dictionary = machine.last
		check(interrupted.key == "return" and is_equal_approx(machine.pose(interrupted, 0.75).line, partial_feed),
			"Interrupted Return replay retains the partial feed before Tab")
		machine.tick(1.0)
	if errors == 0:
		print("SERENA_HORIZONTAL_OK")
	quit(1 if errors else 0)
