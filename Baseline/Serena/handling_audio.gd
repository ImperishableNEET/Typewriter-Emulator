extends "pointer.gd"

func last_sound() -> String:
	var audio = desk.machine_audio
	return str(audio.voices[posmod(audio.cursor - 1, audio.voices.size())].get_meta("action", ""))

func run():
	if OS.get_environment("SERENA_TEST_PROFILE") != "isolated":
		quit(2)
		return
	desk = Desk.instantiate()
	root.add_child(desk)
	set_current_scene(desk)
	desk.set_process(false)
	machine = desk.mechanism
	var audio = desk.machine_audio
	var before: int = audio.cursor
	check(not machine.remove_sheet() and before == audio.cursor, "Blocked removal is silent")
	machine.set_bail_open(true)
	var first := last_sound()
	check(first.begins_with("handling_latch_"), "Bail opening actuates its local latch")
	var voice = audio.voices[posmod(audio.cursor - 1, audio.voices.size())]
	check(voice.global_position.is_equal_approx(desk.view.parts.PaperBail.global_position), "Bail sound is emitted at its hinge")
	machine.set_bail_open(false)
	check(last_sound() != first, "Consecutive bail movements use different takes")
	machine.set_bail_open(true)
	machine.set_paper_released(true)
	check(machine.remove_sheet() and last_sound() == "paper_out", "Withdrawing the sheet triggers the recorded paper bank")
	check(machine.load_sheet() and last_sound() == "paper_in", "Inserting the sheet triggers the recorded paper bank")
	before = audio.cursor
	machine.set_bail_open(true)
	check(before == audio.cursor, "Repeating a settled control does not make a second sound")
	if failures == 0: print("SERENA_HANDLING_AUDIO_OK")
	quit(1 if failures else 0)
