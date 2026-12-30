extends "res://MechanismAudio.gd"
## Hilda's recorded print strokes and shared service sounds use the spatial mixer.
const SAMPLE_DIR := "res://machines/hilda/audio"
const SHARED_DIR := "res://assets/sounds"
const SERVICE_TAGS := ["space", "return", "return_short", "tab", "platen",
	"shift_press", "shift_release", "bell"]
const SERVICE_EMITTERS := {
	"space":"Spacebar", "backspace":"Key 2-13", "tab":"Key 1-13",
	"return":"HildaReturnGrip", "return_short":"HildaReturnGrip",
	"Left knob":"HildaPlatenKnobLeft", "Right knob":"HildaPlatenKnobRight",
	"Left shift":"Key 4-01", "Right shift":"Key 4-12"
}
var emitters: Dictionary = {}
var shift_take := -1
var service_rng := RandomNumberGenerator.new()
var service_seed: int

# A queued strike can reach the paper before or after a service sound.
# Keep the two shuffle sequences independent of that timing.
func take_generator(tag: String) -> RandomNumberGenerator:
	if tag == "strike": return rng
	if service_seed != rng.seed:
		service_seed = rng.seed
		service_rng.seed = hash([service_seed, "service"])
	return service_rng

var step_voices: Array[AudioStreamPlayer3D] = []
var step_cursor := 0

func _ready():
	rng.randomize()
	sound_directory = SHARED_DIR
	for tag in SERVICE_TAGS:
		bank[tag] = load_service_takes(tag)
	# This synthesized linkage is included in both editions. Do not select
	# Sound Jay recordings, which are only available in the private checkout.
	bank["backspace"] = [load_sample(SHARED_DIR + "/backspace_mechanism.wav")]
	sound_directory = SAMPLE_DIR
	for index in range(1, 7):
		strikes.append(load_sample(SAMPLE_DIR + "/strike_%02d.wav" % index))
	bank["strike"] = strikes

func load_service_takes(tag: String) -> Array[AudioStream]:
	var takes: Array[AudioStream] = []
	var first := "%s/%s.wav" % [SHARED_DIR, tag]
	if not ResourceLoader.exists(first):
		first = "%s/%s_mechanism.wav" % [SHARED_DIR, tag]
	takes.append(load_sample(first))
	var index := 2
	while ResourceLoader.exists("%s/%s_%02d.wav" % [SHARED_DIR, tag, index]):
		takes.append(load_sample("%s/%s_%02d.wav" % [SHARED_DIR, tag, index]))
		index += 1
	return takes

func setup(rig):
	for key in SERVICE_EMITTERS:
		var mesh := rig.model.find_child(SERVICE_EMITTERS[key], true, false) as Node3D
		if mesh:
			emitters[key] = mesh
	bind_machine(rig)
	rig.return_travel_stopped.connect(func():
		for voice in voices:
			if voice.get_meta("action", "") in ["return", "return_short"]:
				voice.stop())
	for _index in 4:
		step_voices.append(make_voice())
	rig.inspection_pause_changed.connect(set_action_paused)
	set_action_paused(rig.inspection_paused)

func set_action_paused(paused: bool):
	for voice in voices:
		voice.stream_paused = paused
		# A play requested this frame may still be pending on the audio server.
		if paused and voice.playing and not voice.stream_paused:
			voice.stop()
	if not paused:
		for voice in step_voices:
			voice.stop()

func output_voice(tag: String) -> AudioStreamPlayer3D:
	if machine.stepping_action:
		var voice := step_voices[step_cursor]
		step_cursor = (step_cursor + 1) % step_voices.size()
		return voice
	return null if machine.inspection_paused else super.output_voice(tag)

func stop_all():
	super.stop_all()
	for voice in step_voices:
		if is_instance_valid(voice):
			voice.stop()

func update_listener():
	var camera: Camera3D = machine.camera
	var camera_axis := camera.global_basis.z
	var platen_center: Vector3 = machine.PLATEN_CENTER
	var distance := (camera.global_position - platen_center).dot(camera_axis)
	listener.global_transform = Transform3D(camera.global_basis,
		camera.global_position - camera_axis * maxf(0.0, distance - clampf(distance * 0.45, 1.8, 3.3)))

func source_point(tag:String, source_key:String="") -> Vector3:
	var key := tag
	match tag:
		"platen": key = source_key if source_key == "Right knob" else "Left knob"
		"shift_press", "shift_release": key = source_key if source_key == "Right shift" else "Left shift"
		"bell": return Vector3(0.93, 0.63, -1.2)
	var emitter: Node3D = emitters.get(key)
	if emitter:
		return machine.world.to_local(emitter.global_position)
	return machine.PLATEN_CENTER + Vector3(0, 0, machine.PAPER_RADIUS)

func read_levels() -> float:
	var settings: Dictionary = machine.writer.data
	key_gain = float(settings.keys_volume)
	mechanism_gain = float(settings.controls_volume)
	spatial = bool(settings.spatial_audio)
	return float(settings.volume)

func play_service(tag: String, power := 1.0, tempo := "normal", source_key := "") -> void:
	if machine.inspection_paused and not machine.stepping_action:
		if tag == "shift_press" or tag == "shift_release":
			shift_take = -1
		return
	var take := -1
	if tag == "shift_press":
		shift_take = select_take(tag)
		take = shift_take
	elif tag == "shift_release":
		take = shift_take
		shift_take = -1
	play_action(tag, read_levels(), power, take, tempo, 0.0, source_key)

func play_strike(event:Dictionary):
	if event.get("miss", false) or event.get("jam", false) or (machine.inspection_paused and not machine.stepping_action):
		return
	var take := int(event.get("sound_take", -1))
	if take < 0 or take >= strikes.size():
		take = select_strike()
		event.sound_take = take
	play_action("strike", read_levels(), float(event.power), take,
		str(event.get("sound_tempo","")))
