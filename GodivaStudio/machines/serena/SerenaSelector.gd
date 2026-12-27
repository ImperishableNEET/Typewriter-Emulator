extends RefCounted
## Standard 88-character Selectric keyboard and differential.
## IBM Selectric service manual PDF pp. 22–24 and 50–56.

const TILT_WEIGHTS := {"t1": 1, "t2": 2}
const ROTATE_WEIGHTS := {"r2a": 2, "r1": 1, "r2": 2}
const ROTATE_LATCHES := [[], ["r1"], ["r2"], ["r1", "r2"], ["r2", "r2a"], ["r1", "r2", "r2a"]]
const POSITIVE_LATCHES := ["t1", "t2", "r2a", "r1", "r2"]
const NEGATIVE_FIVE := "neg5"

# IBM service pp. 52, 62. The spring winds in negative rotation.
# Equivalent preload fractions, not calibrated pulley forces. With viscous
# drag and negligible inertia the unloaded winding rate scales with preload.
const PRELOAD := [1., .5, .25, 0., .05, .01]
const RATE := 36.0 # teeth per nominal print cycle at reference preload

# For a command c(t), the tape can pull the head positive but cannot push.
# h(t) = max over earlier s of c(s) - rate*(t-s), including initial head.
# Smoothstep payout has one local maximum of c(s)+rate*s before peak speed.
static func spring_state(steps: int, phase: float, timing: Dictionary, initial: float, setting: int) -> Dictionary:
	var t := clampf(phase,0.,1.)
	var pull: float = PRELOAD[setting]
	var rate := RATE*pull
	var target := steps*positive_bail_at(t,timing)
	var head := maxf(target,initial-rate*t)
	var start: float = timing.restore if steps>0 else timing.select_start
	var length: float = 1.-start if steps>0 else timing.select_end-start
	var amplitude := absf(steps)
	if amplitude>0. and rate*length<1.5*amplitude:
		var peak := start+length*.5*(1.-sqrt(1.-rate*length/(1.5*amplitude)))
		if t>peak:
			head = maxf(head,steps*positive_bail_at(peak,timing)-rate*(t-peak))
	var speed := 0.
	for interval in [[timing.select_start,timing.select_end,steps],[timing.restore,1.,-steps]]:
		var span: float = interval[1]-interval[0]
		var u := clampf((t-interval[0])/span,0.,1.)
		speed += interval[2]*6.*u*(1.-u)/span
	var slack := maxf(0.,head-target)
	return {"head":head,"slack":slack,"pull":pull,
		"tension":0. if slack>.000001 else maxf(0.,pull+speed/RATE)}

static func encode(tilt: int, rotate: int) -> Dictionary:
	var positive_steps := rotate
	if rotate < 0:
		positive_steps += 5
	var rotate_latches: Array = ROTATE_LATCHES[positive_steps]
	# A lug pulls its positive latch clear. A negative-five lug releases its bail.
	return {
		"lugs": {
			"t1": (tilt & 1) == 0,
			"t2": (tilt & 2) == 0,
			"r2a": not rotate_latches.has("r2a"),
			"r1": not rotate_latches.has("r1"),
			"r2": not rotate_latches.has("r2"),
			NEGATIVE_FIVE: rotate < 0,
		},
		"tilt": tilt,
		"rotate": rotate,
	}

static func pose(key: String, code: Dictionary, at: float, timing: Dictionary) -> Dictionary:
	var state := {
		"key": key,
		"lugs": code.get("lugs", {}),
		"key_lever": 0.0,
		"interposer_down": 0.0,
		"interposer_forward": 0.0,
		"common_bail": 0.0,
		"positive_bail": 0.0,
		"negative_five_release": 0.0,
		"negative_bail": 0.0,
		"selector_bails": {NEGATIVE_FIVE: 0.0},
		"positive_latches_forward": {},
		"positive_latches_down": {},
		"engaged": [],
		"pulled": [],
		"tilt_output": 0.0,
		"rotate_positive": 0.0,
		"rotate_negative": 0.0,
		"rotate_output": 0.0,
	}
	for latch in POSITIVE_LATCHES:
		state.selector_bails[latch] = 0.0
		state.positive_latches_forward[latch] = 0.0
		state.positive_latches_down[latch] = 0.0
	if code.is_empty():
		return state

	var select_start := float(timing.select_start)
	var storage_open := float(timing.storage_open)
	var restore := float(timing.restore)
	var setting := smoothstep(0.0, select_start, at)
	var restoring := 1.0 - smoothstep(lerpf(select_start, storage_open, 0.5), storage_open, at)
	# Phase zero begins at clutch release, with the common lug already down.
	state.key_lever = 1.0 - smoothstep(select_start, storage_open, at)
	state.interposer_down = restoring
	state.interposer_forward = setting * restoring
	state.common_bail = restoring
	state.positive_bail = positive_bail_at(at, timing)
	# The working latch settings persist past keyboard storage release while their bails are active.
	var latch_setting := setting * (1.0 - smoothstep(restore, 1.0, at))
	var lugs: Dictionary = code.lugs
	for latch in POSITIVE_LATCHES:
		if lugs[latch]:
			state.selector_bails[latch] = state.interposer_forward
			state.positive_latches_forward[latch] = latch_setting
			if latch_setting > 0.0:
				state.pulled.append(latch)
		else:
			state.positive_latches_down[latch] = state.positive_bail
			if state.positive_bail > 0.0:
				state.engaged.append(latch)
	if lugs[NEGATIVE_FIVE]:
		state.selector_bails[NEGATIVE_FIVE] = state.interposer_forward
		state.negative_five_release = latch_setting
		state.negative_bail = state.positive_bail
		if latch_setting > 0.0:
			state.pulled.append(NEGATIVE_FIVE)

	for latch in TILT_WEIGHTS:
		state.tilt_output += TILT_WEIGHTS[latch] * state.positive_latches_down[latch]
	for latch in ROTATE_WEIGHTS:
		state.rotate_positive += ROTATE_WEIGHTS[latch] * state.positive_latches_down[latch]
	state.rotate_negative = 5.0 * state.negative_bail
	state.rotate_output = state.rotate_positive - state.rotate_negative
	return state

static func positive_bail_at(at: float, timing: Dictionary) -> float:
	return stroke(at, timing.select_start, timing.select_end, timing.restore, 1.0)

static func stroke(at: float, rise: float, peak: float, fall: float, rest: float) -> float:
	return smoothstep(rise, peak, at) * (1.0 - smoothstep(fall, rest, at))
