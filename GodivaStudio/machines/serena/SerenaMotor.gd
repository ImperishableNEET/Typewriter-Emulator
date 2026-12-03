extends RefCounted
## Normalized motor rates and ramp durations are illustrative, not service specifications.
## IBM service manual, printed p. 10, Fig. 2. The opposed pawls catch alternate
## faces of the five-tooth ratchet (a possible pickup every 36 relative degrees).

const PAWL_START := 0.40
const PAWL_EXTENDED := 0.82
const PAWL_RELEASE := 0.48
const PICKUP_DEGREES := 36.0
const RUN_UP_SECONDS := 0.30
const RUN_DOWN_SECONDS := 0.58
const BELT_COAST_SECONDS := 0.33

var speed := 0.0
var output_speed := 0.0
var angle := 0.0
var pawl := 0.0
var engaged := false
var pickup_offset := 0.0

# Return the actual belt travel in degrees. Integrate acceleration in short
# steps only during transitions. Cruise and rest can consume a whole frame.
func advance(seconds: float, on: bool, drive_speed: float, output_angle: float) -> float:
	var target := float(on)
	var travel := 0.0
	while seconds > 0.0:
		if (on and engaged and speed == 1.0) or (not on and maxf(speed, output_speed) == 0.0):
			var cruise := seconds * speed * drive_speed
			angle = fposmod(angle + cruise, 360.0)
			return travel + cruise
		var dt := minf(seconds, 1.0 / 480.0)
		var next_speed := move_toward(speed, target, dt / (RUN_UP_SECONDS if on else RUN_DOWN_SECONDS))
		var rotor_step := (speed + next_speed) * 0.5 * dt * drive_speed
		if engaged and next_speed < PAWL_RELEASE:
			engaged = false
		var next_output := move_toward(output_speed, 0.0, dt / BELT_COAST_SECONDS)
		var belt_step := (output_speed + next_output) * 0.5 * dt * drive_speed
		if engaged:
			belt_step = rotor_step
			next_output = next_speed
		elif next_speed >= PAWL_EXTENDED:
			var to_tooth := fposmod(output_angle + travel - angle, PICKUP_DEGREES)
			if rotor_step - belt_step >= to_tooth:
				engaged = true
				pickup_offset = snappedf(angle + to_tooth - output_angle - travel, PICKUP_DEGREES)
				belt_step = rotor_step - to_tooth
				next_output = next_speed
		travel += belt_step
		angle = fposmod(angle + rotor_step, 360.0)
		speed = next_speed
		output_speed = next_output
		pawl = 1.0 if engaged else smoothstep(PAWL_START, PAWL_EXTENDED, speed)
		seconds -= dt
	return travel
