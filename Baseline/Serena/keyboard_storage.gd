extends SceneTree

const Cycle := preload("res://machines/serena/SelectricCycle.gd")
var failed := false

func check(ok: bool, message: String):
	if not ok:
		push_error(message)
		failed = true

func _initialize():
	for hand in [false, true]:
		verify_storage(hand)
	verify_power_loss()
	if not failed:
		print("Serena keyboard storage baseline passed")
	quit(1 if failed else 0)

func verify_storage(hand: bool):
	var machine := Cycle.new()
	var started: Array[String] = []
	machine.cycle_started.connect(func(cycle): started.append(cycle.key))
	if hand:
		check(not machine.strike("a"), "The exposed power lockout must be released")
		machine.release_blocked_key("a")
		machine.hand_lockout_held = true
	else:
		machine.set_power(true)
		machine.tick(1.0)
	var opening := machine.timing("storage_open")
	check(machine.strike("a"), "First key trips the cycle clutch")
	var first: Dictionary = machine.active
	advance(machine, opening / 2.0, hand)
	var storage: Dictionary = machine.pose(machine.active, machine.phase).storage
	check(storage.occupant == "a" and storage.queued == "", "First interposer occupies the compensator")
	check(is_equal_approx(storage.shaft, 90.0 * opening), "Filter shaft follows the cycle shaft")
	check(not machine.strike("s"), "An early second key is blocked")
	machine.release_blocked_key("s")
	check(machine.pose(machine.active, machine.phase).storage.blocked.is_empty(), "A release at the same shaft angle removes the block")
	check(not machine.strike("s"), "A second attempt at the same angle is still blocked")
	storage = machine.pose(machine.active, machine.phase).storage
	check("s" in storage.blocked, "The blocked attempt is visible")
	advance(machine, opening / 4.0, hand)
	machine.release_blocked_key("s")
	advance(machine, opening / 2.0, hand)
	storage = machine.pose(machine.active, machine.phase).storage
	check(storage.occupant == "" and storage.blocked.is_empty(), "The filter shaft has cleared the released key")
	check(machine.strike("s"), "A fresh press can enter storage")
	machine.release_blocked_key("s")
	check(not machine.strike("d"), "Only one extra interposer can latch")
	advance(machine, 0.05, hand)
	machine.release_blocked_key("d")
	storage = machine.pose(machine.active, machine.phase).storage
	check(storage.occupant == "s" and storage.queued == "s", "A stored key stays latched after release")
	if hand:
		machine.hand_lockout_held = false
		check(not machine.strike("f"), "Releasing the bail restores the power lockout")
		machine.release_blocked_key("f")
	advance(machine, 1.0 - machine.phase + 0.001, hand)
	check(machine.active.get("key") == "s", "The stored key starts at the next clutch stop")
	storage = machine.pose(machine.active, machine.phase).storage
	check(storage.occupant == "s" and storage.queued == "", "The stored interposer now drives selection")
	var impressions_before: int = machine.impressions.size()
	storage = machine.pose(first, opening * 0.6).storage
	check(storage.occupant == "a" and "s" in storage.blocked, "Replay preserves the earlier blocked press")
	storage = machine.pose(first, opening * 1.25 + 0.02).storage
	check(storage.occupant == "s" and storage.queued == "s" and "d" in storage.blocked, "Replay preserves the accepted and blocked overlapping presses")
	check(machine.impressions.size() == impressions_before, "Scrubbing the keyboard does not print")
	advance(machine, 1.0, hand)
	check(started == ["a", "s"] and machine.impressions.size() == 2, "Released blocked keys never acquire a strike")
	check(machine.pose({}, 1.0).storage.shaft == 360.0, "The filter shaft comes to rest after two half-turns")

func verify_power_loss():
	var machine := Cycle.new()
	machine.set_power(true)
	machine.tick(1.0)
	check(machine.strike("a"), "Power-loss example starts a character")
	advance(machine, 0.4, false)
	check(machine.strike("s"), "Power-loss example has a stored successor")
	advance(machine, 0.05, false)
	var first: Dictionary = machine.active
	machine.set_power(false)
	check(machine.pose(machine.active, machine.phase).storage.queued.is_empty(), "Switching off clears the pending powered key")
	machine.tick(1.0)
	check(machine.active.is_empty() and machine.impressions.size() == 1, "The engaged cycle finishes while the motor coasts")
	check(machine.pose(first, 0.42).storage.queued == "s" and machine.pose(first, 0.46).storage.queued == "", "Replay retains the moment the stored key was cleared")
	machine.set_power(true)
	machine.tick(1.0)
	check(machine.active.is_empty() and machine.impressions.size() == 1, "Restoring power does not resurrect the stored key")

func advance(machine: Cycle, fraction: float, hand: bool):
	if hand:
		machine.turn_by_hand(180.0 * fraction)
	else:
		machine.tick(180.0 * fraction / machine.drive_speed())
