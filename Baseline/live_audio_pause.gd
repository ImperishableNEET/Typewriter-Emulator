extends SceneTree
## Use a fresh APPDATA and LIVE_AUDIO_QA=isolated. On Windows, run Godot with
## --display-driver headless --audio-driver WASAPI to use the native mixer.

const Serena := preload("res://machines/serena/SerenaDesk.tscn")
const Hilda := preload("res://machines/hilda/HildaDesk.tscn")
const PLAYHEAD_TOLERANCE := 0.02

var failures := 0

func _initialize():
	call_deferred("verify")

func check(condition: bool, message: String):
	if not condition:
		failures += 1
		push_error(message)

func wait_for_audio(seconds: float):
	for _frame in 3:
		await physics_frame
	await create_timer(seconds, true, false, true).timeout

func wait_for_playhead(voice: AudioStreamPlayer3D, after: float) -> bool:
	var deadline := Time.get_ticks_msec() + 800
	while Time.get_ticks_msec() < deadline:
		if voice.get_playback_position() > after:
			return true
		await process_frame
	return false

func verify_serena():
	var desk := Serena.instantiate()
	root.add_child(desk)
	desk.set_process(false)
	await wait_for_audio(0.05)
	var audio = desk.machine_audio
	var machine = desk.mechanism
	audio.playback_enabled = true
	machine.set_power(true)
	machine.tick(1.0)
	check(machine.locate(400) and machine.strike("return"), "Serena starts a long return")
	machine.tick(0.105)
	var motor_advanced := await wait_for_playhead(audio.motor, 0.02)
	var travel_advanced := await wait_for_playhead(audio.travel, 0.02)
	check(audio.motor.playing and audio.travel.playing, "Serena motor and return sounds are live")
	check(motor_advanced and travel_advanced, "Serena loop playheads advance")
	desk.pause_control.button_pressed = true
	await wait_for_audio(0.04)
	var motor_at: float = audio.motor.get_playback_position()
	var travel_at: float = audio.travel.get_playback_position()
	var live_cursor: int = audio.cursor
	var step_cursor: int = audio.step_cursor
	audio.key_input("m", true)
	machine.set_bail_open(true)
	check(audio.cursor == live_cursor and audio.step_cursor == step_cursor,
		"Serena key and handling events outside a step are silent")
	await wait_for_audio(0.12)
	check(audio.motor.stream_paused and audio.travel.stream_paused, "Serena loops remain paused")
	check(absf(audio.motor.get_playback_position() - motor_at) < PLAYHEAD_TOLERANCE
		and absf(audio.travel.get_playback_position() - travel_at) < PLAYHEAD_TOLERANCE,
		"Serena paused loop playheads are stationary")

	# Finishing the return while paused auditions its stop without letting
	# the travel loop run or resetting the suspended playback position.
	audio.step_action(func(): machine.tick(2.0))
	check(audio.step_voices[step_cursor].get_meta("action", "") == "return_stop",
		"Serena step auditions the return stop")
	check(audio.step_cursor != step_cursor and audio.cursor == live_cursor,
		"Serena step uses its own voices")
	check(absf(audio.travel.get_playback_position() - travel_at) < PLAYHEAD_TOLERANCE,
		"Serena step leaves the travel playhead frozen")
	desk.pause_control.button_pressed = false
	var motor_resumed := await wait_for_playhead(audio.motor, motor_at + 0.02)
	check(not audio.travel.playing and not audio.motor.stream_paused and audio.cursor == live_cursor,
		"Serena resumes only the still-active motor and leaves muted events behind")
	check(motor_resumed, "Serena motor playhead continues from its paused position")

	# Cross a single print contact, then step in its quiet gap.
	var step_button: Button
	for button in desk.find_children("*", "Button", true, false):
		if button.text == "Step live cycle":
			step_button = button
			break
	check(is_instance_valid(step_button), "Serena exposes its live Step control")
	if not is_instance_valid(step_button):
		desk.queue_free()
		return
	check(machine.strike("m"), "Serena starts m")
	machine.tick(machine.cycle_duration(machine.active) * 0.57)
	desk.pause_control.button_pressed = true
	step_cursor = audio.step_cursor
	step_button.pressed.emit()
	var print_voice: AudioStreamPlayer3D = audio.step_voices[step_cursor]
	check(print_voice.get_meta("action", "") == "print", "Serena crossing contact auditions one print")
	check(audio.step_cursor == (step_cursor + 1) % audio.step_voices.size(),
		"Serena contact advances the audition pool exactly once")
	check(await wait_for_playhead(print_voice, 0.0), "Serena contact audition playhead advances")
	step_cursor = audio.step_cursor
	step_button.pressed.emit()
	check(audio.step_cursor == step_cursor, "Serena quiet step makes no sound")
	desk.pause_control.button_pressed = false
	machine.tick(1.0)

	check(machine.locate(400), "Serena repositions for a second return")
	desk.pause_control.button_pressed = true
	check(machine.strike("return"), "Serena accepts a return while paused")
	step_cursor = audio.step_cursor
	audio.step_action(func(): machine.tick(0.08))
	check(audio.step_voices[step_cursor].get_meta("action", "") == "return_start" and not audio.travel.playing,
		"Serena steps past clutch engagement without starting the travel loop")
	desk.pause_control.button_pressed = false
	check(await wait_for_playhead(audio.travel, 0.02), "Serena starts the still-active travel loop on resume")
	desk.queue_free()
	await wait_for_audio(0.05)

func verify_hilda():
	var desk := Hilda.instantiate()
	root.add_child(desk)
	var rig = desk.machine
	var audio = desk.strike_audio
	rig.set_linkage_view()
	rig.set_process(false)
	await wait_for_audio(0.05)
	desk.type_character("h")
	rig._advance_action(0.12)
	var voice: AudioStreamPlayer3D = audio.voices[0]
	var voice_advanced := await wait_for_playhead(voice, 0.02)
	check(voice_advanced and voice.get_meta("action", "") == "strike",
		"Hilda's live strike playhead advances")
	rig.inspection_paused = true
	await wait_for_audio(0.015)
	var frozen_at := voice.get_playback_position()
	var live_cursor: int = audio.cursor
	desk.type_character("h")
	audio.play_service("platen")
	for _step in 10:
		rig.step_action()
	check(audio.step_cursor == 0 and audio.cursor == live_cursor, "Hilda onset and pre-contact steps are silent")
	for _step in 10:
		rig.step_action()
	check(audio.step_cursor == 1 and audio.cursor == live_cursor,
		"Hilda's contact callback starts exactly one separate step voice")
	var audition: AudioStreamPlayer3D = audio.step_voices[0]
	var audition_advanced := await wait_for_playhead(audition, 0.02)
	check(audition.get_meta("action", "") == "strike" and audition_advanced,
		"Hilda contact audition playhead advances during the pause")
	check(voice.stream_paused and absf(voice.get_playback_position() - frozen_at) < PLAYHEAD_TOLERANCE,
		"Hilda's older live strike playhead remains frozen during the audition")
	rig.inspection_paused = false
	rig._advance_action(0.20)
	var voice_resumed := await wait_for_playhead(voice, frozen_at + 0.02)
	check(not voice.stream_paused and voice_resumed,
		"Hilda's live strike resumes at its frozen playhead")
	check(not audition.playing and audio.cursor == live_cursor,
		"Hilda resume does not repeat the stepped strike or play muted service sounds")
	desk.queue_free()
	await wait_for_audio(0.05)

func verify():
	if OS.get_environment("LIVE_AUDIO_QA") != "isolated":
		push_error("Use an isolated profile for live audio QA")
		quit(2)
		return
	AudioServer.set_bus_mute(0, true)
	await verify_serena()
	await verify_hilda()
	if failures == 0:
		print("LIVE_AUDIO_PAUSE_OK")
	quit(1 if failures else 0)
