extends SceneTree

const Cycle := preload("res://machines/serena/SelectricCycle.gd")
const Session := preload("res://machines/serena/SerenaSession.gd")

var failed := false

func _initialize():
	call_deferred("run")

func check(value: bool, description: String):
	if not value:
		failed = true
		push_error(description)

func check_positions(pose: Dictionary, ribbon: float, tape: float, description: String):
	check(is_equal_approx(pose.ribbon_position, ribbon) and is_equal_approx(pose.tape_position, tape), description)

func run():
	var machine := Cycle.new()
	var origin := machine.position
	var step := machine.column_step()
	var contact := machine.timing("contact")
	machine.set_power(true)
	check(machine.strike("m"), "m starts a print cycle")
	var ink := machine.pose(machine.active, contact)
	check(ink.ribbon_lift == 1.0 and ink.tape_lift == 0.0, "m raises only the ribbon")
	check(ink.ribbon_track == 0, "Initial lift uses the high track")
	check_positions(ink, 0.0, 0.0, "Ribbon feed starts after impact")
	var winding := machine.pose(machine.active, 0.87)
	check(winding.ribbon_feed > 0.0 and winding.ribbon_feed < 1.0, "Ribbon winds during restore")
	machine.tick(1.0)
	check_positions(machine.pose({}, 1.0), 1.0, 0.0, "m completes one ribbon feed")
	check(machine.position == origin + step and machine.impressions.size() == 1, "m prints and escapes one pitch")

	check(machine.strike(Cycle.CORRECT_KEY), "Correct starts its backspace cycle")
	var correct := machine.pose(machine.active, 0.70)
	check(correct.ribbon_lift == 0.0 and correct.tape_lift == 0.0, "Correct does not lift either medium")
	check_positions(correct, 1.0, 0.0, "Correct does not feed either medium")
	machine.tick(1.0)
	check(machine.position == origin and machine.impressions.size() == 1 and machine.correction_armed,
		"Correct backs up and arms the next strike")

	check(machine.strike("m"), "m starts the correcting restrike")
	var lift := machine.pose(machine.active, contact)
	check(lift.ribbon_lift == 1.0 and lift.tape_lift == 1.0, "Both media rise during the correcting restrike")
	check(lift.ribbon_track == 1, "Correcting restrike uses the next ribbon track")
	check_positions(lift, 1.0, 1.0 / 3.0, "One third of tape travel precedes correction contact")
	var rising := machine.pose(machine.active, 0.30)
	check(rising.ribbon_lift > rising.tape_lift, "Ribbon and tape have separate lift timing")
	machine.tick(1.0)
	var correction := machine.last.duplicate(true)
	check_positions(machine.pose({}, 1.0), 2.0, 1.0, "Correcting restrike advances both media")
	check(machine.position == origin and machine.impressions.size() == 2 and not machine.correction_armed,
		"Correcting restrike consumes correction mode and holds the carrier")
	if machine.impressions.size() == 2:
		check(machine.impressions[1].get("kind") == "lift" and machine.impressions[1].face == "m" and
			machine.impressions[1].position == machine.impressions[0].position, "Correction lift covers the original m")

	check(machine.strike("w"), "w starts the replacement stroke")
	check(machine.pose(machine.active, contact).ribbon_track == 2, "w uses the low lift track")
	machine.tick(1.0)
	check(machine.position == origin + step and machine.impressions.size() == 3,
		"Replacement w prints and advances from the original position")
	if machine.impressions.size() == 3:
		check(machine.impressions[2].position == origin and machine.impressions[2].face == "w",
			"w replaces m at its original address")
	check_positions(machine.pose(correction, 1.0), 2.0, 1.0, "Replay ends at recorded media positions")
	check_positions(machine.pose(correction, 0.0), 1.0, 0.0, "Reverse scrub returns both media to recorded starts")
	check_positions(machine.pose(correction, contact), 1.0, 1.0 / 3.0, "Forward scrub reproduces contact")
	check_positions(machine.pose({}, 1.0), 3.0, 1.0, "Scrubbing preserves settled media positions")

	var session_path := OS.get_temp_dir().path_join("serena-ribbon-%d.serena" % OS.get_process_id())
	var pages: Array[String] = []
	var restored := Cycle.new()
	check(Session.save_file(session_path, machine, pages), "Save settled media positions")
	check(Session.load_file(session_path, restored, pages), "Reload settled media positions")
	check_positions(restored.pose({}, 1.0), 3.0, 1.0, "Session restores ribbon and tape positions")
	check(restored.pose({}, 1.0).ribbon_track == 0, "Completed ribbon tracks repeat")
	DirAccess.remove_absolute(session_path)

	var bench := Cycle.new()
	bench.hand_lockout_held = true
	check(bench.strike("m"), "Hand-cycle key engages")
	check(bench.turn_by_hand(180.0 * 0.87), "Hand drive reaches the feed ramp")
	check_positions(bench.pose(bench.active, bench.phase), winding.ribbon_feed, 0.0, "Powered and hand drives share feed timing")
	check(bench.turn_by_hand(180.0), "Hand drive completes one print cycle")
	check_positions(bench.pose({}, 1.0), 1.0, 0.0, "Extra hand travel never advances a second feed step")
	bench.set_power(true)
	check(bench.strike(Cycle.CORRECT_KEY), "Powered Correct arms the bench for a hand restrike")
	bench.tick(1.0)
	bench.set_power(false)
	bench.tick(1.0)
	bench.hand_lockout_held = true
	check(bench.strike("m"), "Hand restrike engages a correction cycle")
	check(bench.turn_by_hand(180.0 * contact), "Hand drive turns through correction contact")
	check_positions(bench.pose(bench.active, bench.phase), 1.0, 1.0 / 3.0, "Hand restrike takes up tape before contact")
	check(bench.turn_by_hand(180.0), "Hand restrike completes")
	check_positions(bench.pose({}, 1.0), 2.0, 1.0, "Hand restrike completes exactly one feed of each medium")
	if not failed:
		print("SERENA_RIBBON_FEED_OK")
	quit(1 if failed else 0)
