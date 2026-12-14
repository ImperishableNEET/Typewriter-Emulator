extends Node3D
## Selectric sounds follow live mechanism events. Scrubbing a recorded cycle is silent.

const Sound := preload("res://machines/serena/SerenaSound.gd")
const KEY_PARTS := {
	"space": "SpaceKey", "backspace": "BackspaceKey", "correct": "CorrectionKey",
	"index": "IndexKey", "return": "ReturnKey", "tab": "TabKey", "exp": "ExpressKey",
	"margin_release": "MarginReleaseKey", "tab_set": "TabRocker", "tab_clear": "TabRocker",
}
const TRAVEL_START := {"return": 0.055, "tab": 0.09, "exp": 0.025}
const PRINT_KEYS := "1234567890-=qwertyuiop[asdfghjkl;'zxcvbnm,./"
const KEY_SOUNDS := ["key", "key_release", "print", "bare_print", "lift_contact", "space"]
const MOTOR_ORIGIN := Vector3(-11.0, 7.0, -11.5)

var view
var mechanism
var settings: Dictionary
var samples: Dictionary
var motor: AudioStreamPlayer3D
var travel: AudioStreamPlayer3D
var voices: Array[AudioStreamPlayer3D] = []
var step_voices: Array[AudioStreamPlayer3D] = []
var remaining_takes := {}
var previous_take := {}
var cursor := 0
var step_cursor := 0
var action_paused := false
var stepping := false
var motor_speed := 0.0
var motor_on := false
var pawls_engaged := false
var travel_started := false
var travel_restarted := false
var travel_pitch := 1.0
var playback_enabled := DisplayServer.get_name() != "headless"

func setup(host, cycle, levels: Dictionary = {}):
	view = host
	mechanism = cycle
	settings = levels
	samples = Sound.build()
	# The camera's parent belongs to the SubViewport's private 3D world.
	var stage: Node3D = view.camera.get_parent()
	if not get_parent():
		stage.add_child(self)
	motor = make_emitter()
	motor.global_position = part_location("DriveMotor", MOTOR_ORIGIN)
	motor.stream = samples.motor
	motor.pitch_scale = 0.48
	travel = make_emitter()
	travel.stream = samples.travel
	for _index in 20:
		voices.append(make_emitter())
	for _index in 8:
		step_voices.append(make_emitter())
	motor_on = mechanism.powered
	pawls_engaged = mechanism.motor.engaged
	mechanism.changed.connect(on_machine_changed)
	mechanism.cycle_started.connect(on_cycle_start)
	mechanism.space_stored_input.connect(func(): key_input("space", true))
	mechanism.cycle_finished.connect(on_cycle_end)
	mechanism.phase_advanced.connect(on_phase)
	mechanism.contacted.connect(on_contact)
	mechanism.escaped.connect(on_escape)
	mechanism.indexed.connect(on_index)
	mechanism.bell_rang.connect(on_bell)
	mechanism.shift_engaged.connect(on_shift)

func on_shift():
	var tag := "shift_down" if mechanism.shift_requested else "shift_up"
	one_shot(tag, part_location("ShiftArm", Vector3(14, 10, -4)), 0.24)

func make_emitter() -> AudioStreamPlayer3D:
	var emitter := AudioStreamPlayer3D.new()
	emitter.attenuation_model = AudioStreamPlayer3D.ATTENUATION_DISABLED
	emitter.attenuation_filter_cutoff_hz = 20500.0
	emitter.unit_size = 30.0
	emitter.max_db = 0.0
	emitter.volume_db = -80.0
	add_child(emitter)
	return emitter

func part_location(part: String, fallback: Vector3) -> Vector3:
	var node: Node3D = view.parts.get(part)
	return node.global_position if is_instance_valid(node) else fallback

func carrier_location(position: float) -> Vector3:
	var anchor := part_location("Contact", Vector3(0.0, 13.6, -6.7))
	# Contact is downstream of the moving carrier. Use the event coordinate
	# because a tick can cross multiple phases before the mesh refreshes.
	anchor.x = position * float(view.MM_PER_UNIT) / 10.0
	return anchor

func key_location(event: Dictionary) -> Vector3:
	var key := String(event.key)
	var at_key := String(KEY_PARTS.get(key, ""))
	if key.length() == 1:
		var index := PRINT_KEYS.find(key)
		if index >= 0:
			at_key = "PrintKey_%02d" % index
	return part_location(at_key, Vector3(0.0, 7.0, 10.0))

func on_machine_changed():
	if motor_on != mechanism.powered:
		motor_on = mechanism.powered
		one_shot("switch", part_location("PowerSwitch", Vector3(15.5, 6.58, 12.25)), 0.22)
func key_input(key: String, down: bool):
	one_shot("key" if down else "key_release", key_location({"key": key}), 0.20 if down else 0.14)

func on_cycle_start(event: Dictionary):
	travel_started = false
	if event.face.is_empty() and not recorded_return(event) and not event.get("from_space_storage", false):
		one_shot("key", key_location(event), 0.28)

func recorded_return(event: Dictionary) -> bool:
	return event.key == "return" and event.origin != event.destination

func stop_travel(event: Dictionary):
	if not action_paused:
		travel.stop()
	travel_started = false
	var end := float(event.get("interrupted_position", event.destination))
	var at_margin := recorded_return(event) and not event.has("interrupted_position")
	one_shot("return_stop" if at_margin else "stop", carrier_location(end), 0.46 if not event.has("interrupted_position") else 0.31)

func on_cycle_end(event: Dictionary):
	if travel_started:
		stop_travel(event)
	if event.face.is_empty() and not recorded_return(event):
		one_shot("key_release", key_location(event), 0.14)

func on_phase(event: Dictionary, previous: float, next: float):
	var key := String(event.key)
	if event.backspace and crossed(previous, next, mechanism.backspace_engagement(event)):
		# The driver catches the rotary ratchet at the fixed drum on both Backspace
		# and Correction. Pitch selection changes when its tooth engages.
		var drum := part_location("ReturnDrum", Vector3(16.65, 7.80, -5.45))
		one_shot("backspace", part_location("BackspaceRatchet", drum), 0.56)
	if not event.face.is_empty() and crossed(previous, next, mechanism.timing("rocker_end")):
		var position := float(mechanism.carrier_position(event, mechanism.timing("rocker_end")))
		one_shot("lift_off" if event.correcting else "restore", carrier_location(position), 0.27)
	if TRAVEL_START.has(key) and event.origin != event.destination:
		var starts := float(TRAVEL_START[key])
		if key != "tab":
			starts /= float(mechanism.cycle_duration(event))
		if crossed(previous, next, starts):
			one_shot("return_start" if key == "return" else "clutch",
				part_location("ReturnClutch", Vector3(-9.0, 7.0, -6.0)), 0.39)
			travel_started = true
			travel_pitch = 1.26 if key == "tab" else 0.91
			if action_paused:
				travel_restarted = true
			else:
				travel.pitch_scale = travel_pitch
				if playback_enabled:
					travel.play()
		if travel_started and not action_paused:
			travel.global_position = carrier_location(mechanism.carrier_position(event, next))
			mix(travel, "travel", 0.23)
		if key == "return" and travel_started and mechanism.carrier_position(event, next) <= event.destination:
			stop_travel(event)
	if key in ["tab_set", "tab_clear", "margin_release"] and crossed(previous, next, 0.45):
		one_shot("escape", key_location(event), 0.27)

func crossed(previous: float, next: float, point: float) -> bool:
	return previous < point and next >= point

func on_contact(event: Dictionary):
	var paper_contact := bool(event.get("paper_contact", event.paper_loaded))
	var tag := "print" if paper_contact else "bare_print"
	if event.correcting and paper_contact:
		tag = "lift_contact"
	var impact_db := (float(event.get("impression_setting", 3)) - 3.0) * 1.5
	one_shot(tag, carrier_location(event.origin), 0.94 * db_to_linear(impact_db))

func on_escape(event: Dictionary):
	var tag := "space" if event.key == "space" else "escape"
	var pawl := part_location("ReturnEscapementPawl", carrier_location(event.destination))
	# The mesh may still show the previous tick when a cycle crosses the stop.
	pawl.x = carrier_location(event.destination).x
	one_shot(tag, pawl, 0.57 if tag == "space" else 0.47)

func on_index(event: Dictionary):
	# The recording already includes the paper-index operation on a moving return.
	if recorded_return(event):
		return
	var ratchet := part_location("IndexRatchet", Vector3(13.0, 12.0, -8.5))
	one_shot("index", ratchet, 0.52)

func on_bell(_event: Dictionary):
	one_shot("bell", part_location("BellHammer", Vector3(14.0, 9.0, 1.0)), 0.49)

func next_stream(tag: String) -> AudioStream:
	var bank: Variant = samples[tag]
	if bank is AudioStream:
		return bank
	var bag: Array = remaining_takes.get(tag, [])
	if bag.is_empty():
		bag = range(bank.size())
		bag.shuffle()
		if bag.size() > 1 and bag.back() == previous_take.get(tag, -1):
			bag.reverse()
		remaining_takes[tag] = bag
	var selected := int(bag.pop_back())
	previous_take[tag] = selected
	return bank[selected]

func one_shot(tag: String, origin: Vector3, level: float):
	if action_paused and not stepping:
		return
	var voice: AudioStreamPlayer3D
	if stepping:
		voice = step_voices[step_cursor]
		step_cursor = (step_cursor + 1) % step_voices.size()
	else:
		voice = voices[cursor]
		cursor = (cursor + 1) % voices.size()
	voice.global_position = origin
	voice.stream = next_stream(tag)
	voice.pitch_scale = 1.0
	voice.set_meta("action", tag)
	voice.set_meta("level", level)
	mix(voice, tag, level)
	if playback_enabled:
		voice.play()

func set_action_paused(paused: bool):
	if action_paused == paused:
		return
	action_paused = paused
	if not paused:
		for voice in step_voices:
			voice.stop()
		if mechanism.motor.speed <= 0.0:
			motor.stop()
		if not travel_started or travel_restarted:
			travel.stop()
		if travel_started:
			travel.pitch_scale = travel_pitch
			travel.global_position = carrier_location(mechanism.carrier_position(mechanism.active, mechanism.phase))
			mix(travel, "travel", 0.23)
		travel_restarted = false
	for voice in voices:
		set_voice_paused(voice, paused)
	set_voice_paused(motor, paused)
	set_voice_paused(travel, paused)
	if not paused and travel_started and playback_enabled and not travel.playing:
		travel.play()

func set_voice_paused(voice: AudioStreamPlayer3D, paused: bool):
	voice.stream_paused = paused
	# Godot queues 3D playback until the next physics tick. Drop a pending
	# onset if the audio server has no registered playback to pause yet.
	if paused and voice.playing and not voice.stream_paused:
		voice.stop()

func step_action(advance: Callable):
	stepping = action_paused
	advance.call()
	update_motor_pawls()
	stepping = false

func mix(voice: AudioStreamPlayer3D, tag: String, level: float):
	var spatial := bool(settings.get("spatial_audio", true))
	voice.panning_strength = 1.0 if spatial else 0.0
	var distance: float = view.camera.global_position.distance_to(voice.global_position)
	var perspective := clampf(32.0 / maxf(distance, 1.0), 0.52, 1.10) if spatial else 1.0
	var group := "keys_volume" if tag in KEY_SOUNDS else "controls_volume"
	var gain := float(settings.get("volume", 1.0)) * float(settings.get(group, 1.0)) * level * perspective
	voice.volume_db = linear_to_db(gain) if gain > 0.0001 else -100.0

func silence():
	set_process(false)
	for voice in voices + step_voices:
		if is_instance_valid(voice):
			voice.stop()
	if is_instance_valid(motor):
		motor.stop()
	if is_instance_valid(travel):
		travel.stop()

func _process(_delta: float):
	if not is_instance_valid(motor):
		return
	for voice in step_voices:
		if voice.playing:
			mix(voice, voice.get_meta("action"), voice.get_meta("level"))
	if action_paused:
		return
	motor.global_position = part_location("DriveMotor", MOTOR_ORIGIN)
	motor_speed = mechanism.motor.speed
	update_motor_pawls()
	if motor_speed > 0.0:
		motor.pitch_scale = lerpf(0.48, 1.0, motor_speed)
		mix(motor, "motor", 0.105 * motor_speed)
		if playback_enabled and not motor.playing:
			motor.play()
	elif motor.playing:
		motor.stop()
	if travel.playing:
		mix(travel, "travel", 0.23)
	for voice in voices:
		if voice.playing:
			mix(voice, voice.get_meta("action"), voice.get_meta("level"))

func update_motor_pawls():
	if pawls_engaged != mechanism.motor.engaged:
		pawls_engaged = mechanism.motor.engaged
		one_shot("clutch" if pawls_engaged else "key_release",
			part_location("MotorClutchRatchet", motor.global_position), 0.19 if pawls_engaged else 0.09)
