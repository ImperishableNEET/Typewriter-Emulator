extends SceneTree

const Cycle := preload("res://machines/serena/SelectricCycle.gd")
var failed := false

func check(ok: bool, message: String):
	if not ok:
		push_error(message)
		failed = true

func _initialize():
	for pitch in [10, 12]:
		verify_space(pitch)
	verify_storage()
	verify_power_loss()
	verify_correction_cancel()
	if not failed:
		print("SERENA_SPACE_DRIVE_OK")
	quit(1 if failed else 0)

func verify_space(pitch: int):
	var machine := Cycle.new()
	var escapes: Array[String] = []
	machine.escaped.connect(func(cycle): escapes.append(cycle.key))
	machine.pitch = pitch
	machine.locate(0)
	check(not machine.strike("space"), "Space needs motor power")
	machine.hand_lockout_held = true
	check(not machine.strike("space"), "The exposed print lockout cannot arm Space")
	machine.set_power(true)
	machine.tick(1.0)
	check(machine.strike("space"), "Start powered Space")
	var cycle := machine.active
	var duration := machine.cycle_duration(cycle)
	check(is_equal_approx(duration * machine.drive_speed(), 180.0), "Space runs a half-turn cam")
	machine.tick(duration * 0.30)
	var before := machine.pose(cycle, machine.phase)
	check(machine.position == 0 and before.space_interposer > 0.95 and before.space_latch > 0.95,
		"The interposer positions the latch before escapement")
	check(before.space_drive > 0.0 and before.escape_trigger == 0.0, "Cam drive precedes trigger movement")
	machine.tick(duration * 0.24)
	var driving := machine.pose(cycle, machine.phase)
	check(driving.space_cam > before.space_cam and driving.space_drive > 0.95 and driving.escape_trigger > 0.0,
		"The operational cam pulls the latch and trips the shared escapement trigger")
	check(driving.return_cam == 0.0 and driving.escape_follower == 0.0 and driving.rocker == 0.0,
		"Space leaves the return and print mechanisms at rest")
	machine.tick(duration)
	check(machine.position == machine.column_step() and escapes == ["space"] and machine.impressions.is_empty()
		and machine.print_count == 0 and machine.platen_turn == 0.0 and machine.correction_feed == 0,
		"Each powered Space advances exactly one pitch and leaves paper, ribbon, and tape alone")
	var replay := machine.pose(cycle, 0.54)
	check(is_equal_approx(replay.position, driving.position) and is_equal_approx(replay.space_drive, driving.space_drive)
		and escapes == ["space"], "Replay samples the powered stroke without emitting another escape")
	var home := machine.pose(cycle, 1.0)
	check(home.space_interposer == 0.0 and home.space_latch == 0.0 and home.space_drive == 0.0,
		"The Space linkage returns home")

func verify_storage():
	var machine := Cycle.new()
	var started: Array[String] = []
	var finished: Array[String] = []
	var inputs: Array[bool] = []
	machine.cycle_started.connect(func(cycle): started.append(cycle.key))
	machine.cycle_finished.connect(func(cycle): finished.append(cycle.key))
	machine.space_stored_input.connect(func(): inputs.append(true))
	machine.set_power(true)
	machine.tick(1.0)
	var origin := machine.position
	var step := machine.column_step()
	check(machine.strike("m"), "Begin the first print cycle")
	var print_cycle := machine.active
	var duration := machine.cycle_duration(print_cycle)
	machine.tick(duration * 0.10)
	check(machine.strike("space"), "An early Space has its own storage")
	check(not machine.strike("space") and not machine.strike("m"), "Only one Space can store and the early print compensator still blocks a second glyph")
	machine.release_blocked_key("m")
	var stored := machine.pose(print_cycle, machine.phase)
	check(stored.space_stored and stored.space_blocked > 0.95 and stored.space_interposer > 0.0
		and stored.space_interposer < 1.0 and stored.space_latch == 0.0 and stored.space_drive == 0.0,
		"The filter-shaft interlock holds the Space interposer without releasing the operational cam")
	machine.tick(duration * 0.18)
	check(machine.strike("m"), "The next glyph can latch once the print compensator opens")
	machine.tick(duration * 0.71)
	check(machine.active == print_cycle and machine.position == origin + step and machine.space_stored,
		"Space remains stored after print escapement")
	machine.tick((1.0 - machine.phase) * duration)
	check(machine.active.get("from_space_storage", false) and finished == ["m"] and started == ["m", "space"],
		"Finishing the print releases Space before the stored glyph")
	check(inputs == [true] and is_zero_approx(machine.phase), "At the print stop, stored Space starts once and waits for further drive")
	machine.tick(duration * 3.0)
	check(started == ["m", "space", "m"] and finished == started and not machine.has_pending_motion(),
		"Rapid m–Space–m completes all three cycles in order")
	check(machine.impressions.size() == 2 and machine.impressions[0].position == origin
		and machine.impressions[1].position == origin + 2 * step and machine.position == origin + 3 * step,
		"Rapid typing produces two impressions with one blank pitch between them")
	check(not machine.pose(print_cycle, 0.05).space_stored and machine.pose(print_cycle, 0.50).space_stored
		and not machine.pose(print_cycle, 1.0).space_stored, "Replay shows when Space was stored and released")

func verify_power_loss():
	var machine := Cycle.new()
	machine.set_power(true)
	machine.tick(1.0)
	check(machine.strike("m"), "Start the power-loss print cycle")
	var print_cycle := machine.active
	var duration := machine.cycle_duration(print_cycle)
	machine.tick(duration * 0.10)
	check(machine.strike("space"), "Store Space before switching off")
	machine.tick(duration * 0.10)
	machine.set_power(false)
	check(not machine.space_stored, "Power loss clears a stored Space")
	machine.tick(1.0)
	machine.set_power(true)
	machine.tick(1.0)
	check(machine.last == print_cycle and not machine.has_pending_motion(), "Power restoration does not resurrect Space")
	check(machine.pose(print_cycle, 0.15).space_stored and not machine.pose(print_cycle, 0.25).space_stored,
		"Replay retains when the power switch canceled storage")

func verify_correction_cancel():
	var machine := Cycle.new()
	var escapes: Array[String] = []
	machine.escaped.connect(func(cycle): escapes.append(cycle.key))
	machine.set_power(true)
	machine.tick(1.0)
	machine.locate(0)
	check(machine.strike("correct"), "Arm correction")
	machine.tick(1.0)
	var origin := machine.position
	check(machine.correction_armed and machine.strike("space"), "Powered Space can release the correction latch")
	machine.tick(1.0)
	check(not machine.correction_armed and machine.position == origin and machine.correction_feed == 0 and escapes.is_empty(),
		"The shared trigger releases correction without advancing the carrier or correction tape")
