extends SceneTree

const Cycle := preload("res://machines/serena/SelectricCycle.gd")
const EPSILON := 0.0001
const PHASES := [0.0, 0.40, 0.46, 0.50, 0.58, 0.60, 0.67, 0.73, 0.76, 0.81, 1.0]

var failures := 0

func _initialize():
	call_deferred("verify")

func check(condition: bool, message: String):
	if not condition:
		failures += 1
		push_error(message)

func check_travel(first: Dictionary, second: Dictionary, context: String):
	for field in ["tilt_detent", "rotate_detent", "detent", "tilt", "rotate"]:
		check(absf(first[field] - second[field]) < EPSILON, "%s: %s agrees" % [context, field])

func verify():
	# The five addresses cover both rotation signs, home and a three-step tilt.
	for entry in [["m", 2, -5], ["w", 2, 5], ["z", 0, 0], ["t", 1, 0], ["j", 3, 0]]:
		var key: String = entry[0]
		var powered := Cycle.new()
		var hand := Cycle.new()
		var counts := {"powered": 0, "hand": 0}
		powered.contacted.connect(func(_event): counts.powered += 1)
		hand.contacted.connect(func(_event): counts.hand += 1)
		powered.set_power(true)
		powered.tick(1.0)
		hand.hand_lockout_held = true
		check(powered.strike(key) and hand.strike(key), "Both cycle modes accept " + key)
		if powered.active.is_empty() or hand.active.is_empty():
			continue
		hand.hand_lockout_held = false
		var duration := powered.cycle_duration(powered.active)
		var powered_record: Dictionary = powered.active
		var hand_record: Dictionary = hand.active
		var sampled: Dictionary = {}
		for at in PHASES:
			if at > 0.0:
				powered.tick((at - powered.phase + EPSILON / 10.0) * duration)
				check(hand.turn_by_hand((at - hand.phase + EPSILON / 10.0) * 180.0), "Handwheel advances " + key)
			check(absf(powered.phase - at) < EPSILON and absf(hand.phase - at) < EPSILON,
				"Both drives reach phase %.2f for %s" % [at, key])
			var powered_pose := powered.pose(powered_record, powered.phase)
			var hand_pose := hand.pose(hand_record, hand.phase)
			check_travel(powered_pose, hand_pose, "%s phase %.2f live" % [key, at])
			sampled[at] = powered_pose
			var expected_contacts := int(at >= powered.timing("contact"))
			check(counts.powered == expected_contacts and counts.hand == expected_contacts,
				"%s contacts once, at the same phase in both drives" % key)

		check(sampled[0.0].detent == 0.0 and sampled[0.40].tilt_detent > 0.0
			and sampled[0.40].rotate_detent == 0.0, "Tilt starts first for " + key)
		check(sampled[0.46].tilt_detent == 1.0 and sampled[0.46].rotate_detent < 1.0,
			"Tilt bottoms before rotate for " + key)
		check(sampled[0.58].detent == 1.0 and sampled[0.60].detent == 1.0
			and sampled[0.60].tilt_detent == 1.0 and sampled[0.60].rotate_detent == 1.0,
			"Both detents stay seated across impact for " + key)
		check(absf(sampled[0.60].tilt - entry[1]) < EPSILON and absf(sampled[0.60].rotate - entry[2]) < EPSILON,
			"Selected row and column stay registered at impact for " + key)
		check(sampled[0.67].rotate_detent < 1.0 and sampled[0.67].tilt_detent == 1.0,
			"Rotate starts withdrawing while tilt is seated for " + key)
		var restore := powered.pose(powered_record, powered.timing("restore"))
		check(restore.tilt_detent == 0.0 and restore.rotate_detent == 0.0
			and absf(restore.tilt - entry[1]) < EPSILON and absf(restore.rotate - entry[2]) < EPSILON,
			"Selection holds until both detents clear for " + key)
		check(sampled[1.0].tilt_detent == 0.0 and sampled[1.0].rotate_detent == 0.0
			and sampled[1.0].tilt == 0.0 and sampled[1.0].rotate == 0.0,
			"Both detents and the selection are home after " + key)

		check(powered.active.is_empty() and hand.active.is_empty(), "Both cycles finish for " + key)
		for index in range(PHASES.size() - 1, -1, -1):
			var at: float = PHASES[index]
			var live_at := minf(at + EPSILON / 10.0, 1.0) if at > 0.0 else 0.0
			var replay := powered.pose(powered.last, live_at)
			check_travel(replay, sampled[at], "%s phase %.2f powered replay" % [key, at])
			check_travel(replay, hand.pose(hand.last, live_at), "%s phase %.2f hand replay" % [key, at])
		check(counts.powered == 1 and counts.hand == 1, "Replay fires no additional contacts for " + key)

	var idle := Cycle.new()
	check(idle.pose({}, 1.0).tilt_detent == 0.0 and idle.pose({}, 1.0).rotate_detent == 0.0,
		"Idle pose keeps both detents clear")
	idle.set_power(true)
	check(idle.strike("space"), "Space engages")
	check(idle.pose(idle.active, 0.59).tilt_detent == 0.0 and idle.pose(idle.active, 0.59).rotate_detent == 0.0,
		"Space leaves both detents clear")
	if failures == 0:
		print("SERENA_DETENT_CYCLE_OK")
	quit(1 if failures else 0)
