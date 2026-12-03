extends SceneTree

const Desk := preload("res://machines/serena/SerenaDesk.tscn")
var failures := 0

func _initialize(): call_deferred("run")

func check(ok: bool, label: String):
	if not ok:
		failures += 1
		push_error(label)

func run():
	if OS.get_environment("SERENA_TEST_PROFILE") != "isolated":
		quit(2)
		return
	var desk = Desk.instantiate()
	root.add_child(desk)
	desk.set_process(false)
	var machine = desk.mechanism
	var audio = desk.machine_audio
	audio.playback_enabled = false
	machine.set_power(true)
	machine.tick(1)
	var starts := {}
	var stops := {}
	for x in [400, -580, 180, -550]:
		check(machine.locate(x) and machine.strike("return"), "Start powered Return")
		var remaining: float = machine.cycle_duration(machine.active)
		var start: int = audio.cursor
		machine.tick(0.056)
		var voice = audio.voices[start]
		check(voice.get_meta("action", "") == "return_start" and voice.stream.resource_path.contains("/return_start_"), "Recorded attack at start of travel")
		check(voice.global_position.is_equal_approx(desk.view.parts.ReturnClutch.global_position), "Attack at return drive")
		starts[voice.stream.resource_path] = true
		machine.tick(remaining)
		var stop = audio.voices[(start + 1) % audio.voices.size()]
		check(stop.get_meta("action", "") == "return_stop" and stop.stream.resource_path.contains("/return_stop_"), "Recorded stop at left margin")
		check(is_equal_approx(stop.global_position.x, audio.carrier_location(machine.position).x), "Stop follows carrier endpoint")
		check((start + 2) % audio.voices.size() == audio.cursor, "No duplicate index or extra key sounds")
		stops[stop.stream.resource_path] = true
	check(starts.size() == 4 and stops.size() == 4, "Four different field-recorded return attacks and stops")
	for key in ["index", "return"]:
		var previous: int = machine.position
		var begin: int = audio.cursor
		check(machine.strike(key), "Start stationary feed")
		machine.tick(1)
		var tags := []
		while begin != audio.cursor:
			tags.append(audio.voices[begin].get_meta("action", ""))
			begin = (begin + 1) % audio.voices.size()
		check(previous == machine.position and tags == ["key", "index", "key_release"], "Stationary feed uses its own index at the platen")
	if failures == 0: print("SERENA_RETURN_INDEX_AUDIO_OK")
	quit(1 if failures else 0)
