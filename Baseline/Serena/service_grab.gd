extends SceneTree
## Exercise gesture validation against the production service state.

const Grab := preload("res://machines/serena/SerenaServiceGrab.gd")
const Service := preload("res://machines/serena/SerenaService.gd")

class Pointer:
	var target := ""
	func screen_point(point: Vector3) -> Vector2:
		return Vector2(point.x, -point.y - point.z * 0.25) * 10.0
	func pick(_pixel: Vector2) -> Dictionary:
		return {"id": target}

class Rig extends Control:
	var service := Service.new()
	var pointer := Pointer.new()
	var parts := {}

class Host extends Control:
	var document_notice := Label.new()
	var rig: Rig
	var machine := preload("res://machines/serena/SelectricCycle.gd").new()
	func stop_replay():
		pass
	func service_request(id: String) -> bool:
		return rig.service.request(id, machine).is_empty()
	func request_load(medium: String) -> bool:
		return rig.service.load_request(medium, machine).is_empty()
	func thread_consumable() -> bool:
		return rig.service.thread_next().is_empty()

class Bench extends Rig:
	var motor_rate := 0.0

var host := Host.new()
var rig := Bench.new()
var grab := Grab.new()
var errors := 0

func _initialize():
	call_deferred("verify")

func check(result: bool, message: String):
	if not result:
		push_error(message)
		errors += 1

func gesture(id: String, start: Vector2, motion: Vector2, modified := false):
	var contact := Vector3(start.x, -start.y, 0) / 10.0
	grab.begin(id, start, contact, modified)
	grab.release(start + motion)
	rig.service.advance(1.0)

func verify():
	root.add_child(host)
	host.add_child(host.document_notice)
	host.add_child(rig)
	host.rig = rig
	host.machine.position = 0
	host.machine.powered = false
	for name in ["ElementReleaseTab", "RibbonLoadLever", "TapeLoadLever", "RibbonCassette", "CorrectionTakeup"]:
		var node := Node3D.new()
		rig.add_child(node)
		rig.parts[name] = node
	grab.setup(host, rig, host.machine)
	gesture("element", Vector2.ZERO, Vector2.UP * 36)
	check(not rig.service.away.has("element"), "Closed release tab prevents lifting")
	gesture("element_latch", Vector2.ZERO, Vector2.ZERO)
	gesture("element", Vector2.ZERO, Vector2.DOWN * 36)
	check(not rig.service.away.has("element"), "Dragging down cannot lift an element")
	gesture("element", Vector2.ZERO, Vector2.UP * 36)
	check(rig.service.away.has("element"), "Raised tab permits vertical lift")
	gesture("element", Vector2.ZERO, Vector2.RIGHT * 72, true)
	var seat := rig.pointer.screen_point(-Vector3(Service.PARTS.element.park))
	gesture("element", Vector2.ZERO, seat)
	check(rig.service.away.has("element"), "Turned element cannot be seated")
	gesture("element", Vector2.ZERO, Vector2.LEFT * 72, true)
	gesture("element", Vector2.ZERO, seat)
	check(not rig.service.away.has("element"), "Aligned element seats on its mount")
	gesture("element_latch", Vector2.ZERO, Vector2.ZERO)
	gesture("ribbon_lever", Vector2.ZERO, Vector2.ZERO)
	gesture("cassette", Vector2.ZERO, Vector2.UP * 48)
	gesture("cassette", Vector2.ZERO, rig.pointer.screen_point(-Vector3(Service.PARTS.cassette.park)))
	check(rig.service.threaded.ribbon == 0, "Cassette change leaves a loose leader")
	rig.pointer.target = "ribbon_guide_2"
	gesture("ribbon_leader", Vector2.ZERO, Vector2.RIGHT * 15)
	check(rig.service.threaded.ribbon == 0, "An out-of-order guide rejects the leader")
	for index in 4:
		rig.pointer.target = "ribbon_guide_%d" % index
		gesture("ribbon_leader", Vector2.ZERO, Vector2.RIGHT * 15)
	check(rig.service.threaded.ribbon == 4, "Dragging through the four guide points registers the ribbon")
	grab.begin("ribbon_wind", Vector2(12, 0), Vector3(1.2, 0, 0))
	grab.drag(Vector2(8, 8))
	grab.release(Vector2(0, 12))
	check(rig.service.threaded.ribbon == 5, "Turning the spool winds the ribbon")
	gesture("ribbon_lever", Vector2.ZERO, Vector2.ZERO)
	gesture("tape_lever", Vector2.ZERO, Vector2.ZERO)
	gesture("takeup", Vector2.ZERO, Vector2.UP * 42)
	check(not rig.service.away.has("takeup"), "Tape take-up cannot lift before supply")
	for part in ["supply", "takeup"]:
		gesture(part, Vector2.ZERO, Vector2.UP * 42)
	gesture("supply", Vector2.ZERO, rig.pointer.screen_point(-Vector3(Service.PARTS.supply.park)))
	for index in 4:
		rig.pointer.target = "tape_guide_%d" % index
		gesture("tape_leader", Vector2.ZERO, Vector2.RIGHT * 15)
	gesture("takeup", Vector2.ZERO, rig.pointer.screen_point(-Vector3(Service.PARTS.takeup.park)))
	check(not rig.service.away.has("takeup"), "Threaded tape permits seating the take-up spool")
	grab.begin("tape_wind", Vector2(12, 0), Vector3(1.2, 0, 0))
	grab.drag(Vector2(8, 8))
	grab.release(Vector2(0, 12))
	check(rig.service.threaded.tape == 5, "Turning the seated take-up winds the tape")
	gesture("tape_lever", Vector2.ZERO, Vector2.ZERO)
	check(rig.service.load_mode.is_empty(), "The tape lever returns to type")
	if errors == 0:
		print("Serena direct service gestures passed")
	quit(1 if errors else 0)
