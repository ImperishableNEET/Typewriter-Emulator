extends RefCounted
## A guided strip with one transverse grip. Length units match its owning rig.
const WOVEN := 0
const FILM := 1
const LIFT_OFF := 2
const MANUAL_MM_PER_UNIT := 1.925097694
# Representative installed-media parameters, not measured original supplies.
# line mass (g/m), effective bending resistance, retained loose length,
# damping ratio and take-up preload relative to the fabric path.
const PROFILES := [
	[1.0, 0.12, 0.65, 0.94, 1.0],
	[0.24, 0.26, 0.47, 0.48, 1.15],
	[0.45, 0.42, 0.35, 0.78, 1.65],
]
var medium: int
var held := false
var span := 1.0
var grip := 0.5
var excess := 0.0
var displacement := Vector3.ZERO
var velocity := Vector3.ZERO
var bow_direction := Vector3.DOWN
var before := {}
var fed_while_held := 0.0
var winding_distance := 0.0

func _init(kind := WOVEN):
	medium = clampi(kind, WOVEN, LIFT_OFF)

func active() -> bool:
	return held or excess > 0.0 or displacement != Vector3.ZERO or velocity != Vector3.ZERO

func clear():
	held = false
	excess = 0.0
	displacement = Vector3.ZERO
	velocity = Vector3.ZERO
	before.clear()
	fed_while_held = 0.0
	winding_distance = 0.0

func begin(u: float, length: float):
	before = {"grip":grip, "delta":displacement, "velocity":velocity,
		"excess":excess, "direction":bow_direction}
	span = maxf(0.000001, length)
	var existing := offset_at(u)
	grip = clampf(u, 0.025, 0.975)
	displacement = existing
	before["start"] = existing
	fed_while_held = 0.0
	winding_distance = 0.0
	velocity = Vector3.ZERO
	held = true

func drag(delta: Vector3):
	if not held: return
	displacement = (Vector3(before.start) + delta).limit_length(span * 0.48)

func finish(cancelled: bool):
	if not held: return
	held = false
	if cancelled:
		grip = before.grip
		displacement = before.delta
		velocity = before.velocity
		excess = before.excess
		bow_direction = before.direction
		excess = maxf(0.0, excess - winding_distance)
		if winding_distance > 0.: grip = clampf(grip+fed_while_held/span,0.025,0.975)
	else:
		var a := grip * span
		var b := span - a
		var h2 := displacement.length_squared()
		var drawn_length := sqrt(a*a+h2) + sqrt(b*b+h2) - span
		excess = maxf(excess, drawn_length * float(PROFILES[medium][2]))
		if h2 > 0.0: bow_direction = displacement.normalized()
	before.clear()
	fed_while_held = 0.0
	winding_distance = 0.0

func advance(distance: float):
	if held:
		fed_while_held += distance
		winding_distance += absf(distance)
	if excess <= 0.0 or is_zero_approx(distance): return
	excess = maxf(0.0, excess - absf(distance))
	if not held: grip = clampf(grip + distance/span, 0.025, 0.975)

func tick(dt: float) -> bool:
	if held or not active() or dt <= 0.0: return false
	var profile: Array = PROFILES[medium]
	var mass: float = profile[0]
	var tension: float = profile[4]
	var length := span + excess
	# Exact height of the two straight legs at the held material station.
	var asymmetry := span * (2.0*grip - 1.0)
	var h := sqrt(maxf(0.0,(length*length-span*span)*(length*length-asymmetry*asymmetry)))/(2.0*length)
	var gravity_share := mass / (mass + tension * float(profile[1]) * 4.0)
	var direction := bow_direction.lerp(Vector3.DOWN,gravity_share)
	var target := (Vector3.DOWN if direction.length_squared()<0.00001 else direction.normalized()) * h
	# Closed form for a damped oscillator. Results stay stable across display rates.
	var omega := 16.0 * sqrt(tension / mass)
	var decay := float(profile[3])*omega
	var w := sqrt(omega*omega-decay*decay)
	var a := displacement-target
	var b := (velocity + a*decay)/w
	var c := cos(w*dt)
	var s := sin(w*dt)
	var attenuation := exp(-decay*dt)
	var old := displacement
	displacement = target + (a*c+b*s)*attenuation
	velocity = ((b*w-a*decay)*c-(a*w+b*decay)*s)*attenuation
	if displacement.distance_squared_to(target) < pow(span*0.00008,2) and velocity.length() < span*0.001:
		displacement = target
		velocity = Vector3.ZERO
	return displacement != old

func offset_at(u: float) -> Vector3:
	if u <= 0.0 or u >= 1.0 or displacement == Vector3.ZERO: return Vector3.ZERO
	var t := u/grip if u <= grip else (1.0-u)/(1.0-grip)
	var rounded := t*t*(3.0-2.0*t)
	return displacement * lerpf(t,rounded,float(PROFILES[medium][1]))

## Only settled mechanical state belongs in a draft. A snapshot taken mid-grab
## records the bow that releasing the mouse there would leave, without ending
## the live gesture. Velocities and mouse ownership are transient.
static func pack(spans: Array) -> Dictionary:
	var state := {}
	for i in spans.size():
		var strip = spans[i]
		var remaining := float(strip.excess)
		var direction: Vector3 = strip.bow_direction
		if strip.held:
			var a := float(strip.span * strip.grip)
			var b := float(strip.span) - a
			var h2 := float(strip.displacement.length_squared())
			var drawn := sqrt(a*a+h2) + sqrt(b*b+h2) - float(strip.span)
			remaining = maxf(remaining, drawn * float(PROFILES[strip.medium][2]))
			if h2 > 0.: direction = strip.displacement.normalized()
		if remaining <= 0.: continue
		state[str(i)] = [strip.span, strip.grip, remaining, direction.x, direction.y, direction.z]
	return state

static func valid_pack(state: Variant, count: int) -> bool:
	if not state is Dictionary or state.size() > count: return false
	for key in state:
		if not key is String or not key.is_valid_int(): return false
		var index := int(key)
		if index < 0 or index >= count or str(index) != key: return false
		var row: Variant = state[key]
		if not row is Array or row.size() != 6: return false
		for number in row:
			if typeof(number) not in [TYPE_FLOAT,TYPE_INT] or not is_finite(float(number)): return false
		if row[0] <= 0. or row[0] > 100. or row[1] < .02499 or row[1] > .97501: return false
		if row[2] <= 0. or row[2] > row[0]: return false
		if absf(Vector3(row[3],row[4],row[5]).length_squared()-1.) > .001: return false
	return true

static func unpack(spans: Array, state: Dictionary) -> void:
	if not valid_pack(state,spans.size()): return
	for i in spans.size():
		var strip = spans[i]
		strip.clear()
		var row: Array = state.get(str(i),[])
		if row.is_empty(): continue
		strip.span = float(row[0])
		strip.grip = float(row[1])
		strip.excess = float(row[2])
		strip.bow_direction = Vector3(row[3],row[4],row[5])
		strip.tick(10.0)
