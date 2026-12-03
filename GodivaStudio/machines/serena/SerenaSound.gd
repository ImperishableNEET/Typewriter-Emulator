extends RefCounted
## CC0 Selectric II recordings and modeled sounds for operations lacking isolated takes.
## Source and extraction notes are in Source/serena/audio.md.

const SAMPLE_RATE := 24000
# Each pulse specifies offset, resonance, decay seconds, dry noise and strength.
const PULSES := {
	"key": [[0.0, 1200, 0.003, 0.66, 0.72], [0.008, 620, 0.006, 0.30, 0.38]],
	"key_release": [[0.0, 950, 0.004, 0.34, 0.53]],
	"print": [[0.0, 285, 0.012, 0.60, 0.95], [0.0, 1330, 0.006, 0.20, 0.64]],
	"bare_print": [[0.0, 380, 0.010, 0.56, 0.84], [0.0, 1680, 0.005, 0.20, 0.62]],
	"lift_contact": [[0.0, 245, 0.011, 0.51, 0.90], [0.0, 990, 0.005, 0.22, 0.51]],
	"lift_off": [[0.0, 1820, 0.003, 0.73, 0.71], [0.003, 640, 0.006, 0.29, 0.26]],
	"restore": [[0.0, 525, 0.007, 0.52, 0.76], [0.007, 1420, 0.004, 0.38, 0.40]],
	"escape": [[0.0, 1020, 0.005, 0.32, 0.81], [0.008, 340, 0.009, 0.39, 0.41]],
	"space": [[0.0, 210, 0.015, 0.40, 0.86], [0.009, 1140, 0.005, 0.40, 0.76]],
	"backspace": [[0.0, 510, 0.006, 0.46, 0.72], [0.011, 870, 0.008, 0.55, 0.78]],
	"index": [[0.0, 650, 0.008, 0.52, 0.82], [0.012, 1050, 0.008, 0.54, 0.66],
		[0.024, 470, 0.012, 0.48, 0.69]],
	"clutch": [[0.0, 165, 0.017, 0.53, 0.85], [0.011, 900, 0.006, 0.59, 0.64]],
	"stop": [[0.0, 150, 0.023, 0.54, 0.88], [0.005, 690, 0.008, 0.44, 0.73]],
	"shift_down": [[0.0, 380, 0.012, 0.51, 0.59], [0.025, 680, 0.009, 0.61, 0.78]],
	"shift_up": [[0.0, 650, 0.007, 0.48, 0.65], [0.018, 410, 0.010, 0.56, 0.69]],
	"switch": [[0.0, 780, 0.005, 0.49, 0.76], [0.012, 380, 0.009, 0.55, 0.56]],
}

const AUDIO := "res://machines/serena/audio/"
const RECORDED_COUNTS := {"print": 12, "paper_in": 3, "paper_out": 3, "return_start": 4, "return_stop": 4}

static func build() -> Dictionary:
	var samples := {}
	for tag in PULSES:
		if RECORDED_COUNTS.has(tag):
			continue
		var takes: Array[AudioStream] = []
		for i in 4:
			takes.append(impact(PULSES[tag], i))
		samples[tag] = takes
	for tag in RECORDED_COUNTS:
		var takes: Array[AudioStream] = []
		for i in RECORDED_COUNTS[tag]:
			takes.append(load(AUDIO + "%s_%02d.wav" % [tag, i + 1]))
		samples[tag] = takes
	var idle: AudioStreamWAV = load(AUDIO + "motor.wav").duplicate()
	idle.loop_mode = AudioStreamWAV.LOOP_FORWARD
	idle.loop_end = roundi(idle.get_length() * idle.mix_rate)
	samples.motor = idle
	samples.travel = running_noise()
	var bells: Array[AudioStream] = []
	for i in 4:
		bells.append(margin_bell(i))
	samples.bell = bells
	return samples

static func margin_bell(take: int) -> AudioStreamWAV:
	# Three inharmonic gong modes measured on working Selectrics. All takes
	# use the same gong; hammer contact and damping vary slightly.
	var damping: float = [1.0, 0.94, 1.04, 0.98][take]
	var brightness: float = [0.59, 0.54, 0.63, 0.57][take]
	var frames := ceili(1.80 * SAMPLE_RATE)
	var pcm := PackedByteArray()
	pcm.resize(frames * 2)
	for frame in frames:
		var t := float(frame) / SAMPLE_RATE
		var ring := sin(TAU * 2373.0 * t) * exp(-t / (0.30 * damping))
		ring += brightness * sin(TAU * 6006.0 * t) * exp(-t / (0.16 * damping))
		ring += 0.20 * sin(TAU * 10655.0 * t) * exp(-t / 0.074)
		var envelope := minf(t * 2800.0, 1.0) * minf((frames - frame) / 240.0, 1.0)
		pcm.encode_s16(frame * 2, roundi(16600.0 * ring * envelope))
	return stream(pcm, false)

static func impact(pulses: Array, take_index := 0) -> AudioStreamWAV:
	# Contact intervals and decay vary slightly; the resonant frequencies stay fixed.
	var duration_scale: float = [1.0, 0.94, 1.06, 0.98][take_index]
	var duration := 0.0
	for pulse in pulses:
		duration = maxf(duration, float(pulse[0]) + float(pulse[2]) * 6.0)
	var frames := ceili(duration * duration_scale * SAMPLE_RATE)
	var pcm := PackedByteArray()
	pcm.resize(frames * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 74 + 811 * take_index
	var previous_noise := 0.0
	for frame in frames:
		var time := float(frame) / SAMPLE_RATE
		var noise := rng.randf_range(-1.0, 1.0)
		var roughness := noise - previous_noise * 0.52
		previous_noise = noise
		var sample := 0.0
		for pulse in pulses:
			var age := time - float(pulse[0]) * duration_scale
			if age < 0.0:
				continue
			var resonance := float(pulse[1])
			var ring := sin(TAU * resonance * age) * 0.72 + sin(TAU * resonance * 2.13 * age) * 0.28
			var envelope := minf(age * 4200.0, 1.0) * exp(-age / (float(pulse[2]) * duration_scale))
			sample += lerpf(ring, roughness, float(pulse[3])) * envelope * float(pulse[4])
		pcm.encode_s16(frame * 2, roundi(tanh(sample * 0.9) * 32760.0))
	return stream(pcm, false)

static func running_noise() -> AudioStreamWAV:
	var pcm := PackedByteArray()
	pcm.resize(SAMPLE_RATE * 2)
	for frame in SAMPLE_RATE:
		var time := float(frame) / SAMPLE_RATE
		# Integer frequencies close both the waveform and its slope at the seam.
		var sample := (sin(TAU * 156.0 * time) * 0.21 + sin(TAU * 313.0 * time) * 0.13
			+ sin(TAU * 634.0 * time) * 0.09 + sin(TAU * 971.0 * time) * 0.06)
		sample *= 0.74 + 0.17 * sin(TAU * 31.0 * time) + 0.09 * sin(TAU * 73.0 * time)
		pcm.encode_s16(frame * 2, roundi(sample * 32760.0))
	return stream(pcm, true)

static func stream(pcm: PackedByteArray, looping: bool) -> AudioStreamWAV:
	var result := AudioStreamWAV.new()
	result.format = AudioStreamWAV.FORMAT_16_BITS
	result.mix_rate = SAMPLE_RATE
	result.data = pcm
	if looping:
		result.loop_mode = AudioStreamWAV.LOOP_FORWARD
		result.loop_end = int(pcm.size() / 2.0)
	return result
