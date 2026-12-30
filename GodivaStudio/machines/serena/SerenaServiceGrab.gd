extends RefCounted
signal latch_operated(family: String, part: String)
## Direct service gestures share the desk's power, ordering and seating checks.

const PARTS := ["element", "cassette", "supply", "takeup", "platen", "deflector", "front_roll", "rear_roll", "cardholder", "tilt_tape", "rotate_tape", "case", "bottom"]
const LEVERS := {"ribbon_lever": "ribbon", "tape_lever": "tape"}
const CONTROLS := {"element_latch": "ElementReleaseTab", "ribbon_lever": "RibbonLoadLever",
	"tape_lever": "TapeLoadLever", "platen_left_latch": "PlatenLatchLeft",
	"platen_right_latch": "PlatenLatchRight"}
const CABINET_CONTROLS := {
	"paper_table": "Paper table · swing out of the cabinet or back into position",
	"case_left_release": "Left cabinet release · move the lever to release or secure this side",
	"case_right_release": "Right cabinet release · move the lever to release or secure this side",
	"margin_left_lift": "Left margin lever · lift it clear of the cabinet or return it to the scale",
	"margin_right_lift": "Right margin lever · lift it clear of the cabinet or return it to the scale",
	"pointer_lift": "Red margin pointer · lift it clear of the cabinet or return it to the scale",
	"grille": "Vent grille · pull it clear of the cabinet or slide it back into its seat",
	"bottom_release": "Bottom pan catch · swing it clear or secure the pan",
	"chassis_tilt": "Chassis · tilt for access underneath or lower it onto the bench",
}
const TWIST_SCALE := 1.25
const SEAT_TOLERANCE := 12.0
const CLUTCH_HINTS := {
	"clutch_grip": "Hand cycle wheel · drag the rim forward to turn the drive. Release to inspect its position",
	"clutch_trip": "Power-off lockout · hold here and press a print key, Backspace or Correct, or drag to its keycap",
}

var desk: Control
var view: Control
var machine
var id := ""
var latch_open := false
var element_angle := 0.0
var preview := {}
var origin := Vector2.ZERO
var contact := Vector3.ZERO
var action := ""
var medium := ""
var away_at_start := false
var travel := Vector2.ZERO
var world_travel := Vector3.ZERO
var fraction := 0.0
var start_angle := 0.0
var turn_center := Vector2.ZERO
var last_radius := Vector2.ZERO
var wound := 0.0
var original_service
var wheel_plane := Plane()
var wheel_center := Vector3.ZERO
var wheel_radius := Vector3.ZERO
var wheel_backtrack := 0.0

func setup(host: Control, rig: Control, mechanism) -> void:
	desk = host
	view = rig
	machine = mechanism
	reset()

func cancel() -> void:
	if id == "clutch_trip":
		desk.set_hand_lockout(false)
	id = ""
	action = ""
	preview.clear()

func reset() -> void:
	cancel()
	latch_open = false
	element_angle = 0.0

func handles(target: String) -> bool:
	if target == "rotate_spring":
		return true
	return CLUTCH_HINTS.has(target) or target in PARTS or CABINET_CONTROLS.has(target) or CONTROLS.has(target) or target in ["ribbon_wind", "tape_wind", "ribbon_leader", "tape_leader"] or (
		target.trim_suffix(target.right(1)) in ["ribbon_guide_", "tape_guide_"] and target.right(1) in ["0", "1", "2", "3"])

func hint(target: String) -> String:
	if target == "rotate_spring":
		return "Rotate spring · drag around the rim %s to the stop. Right-click to cancel" % ("counterclockwise" if view.service.away.has(target) else "clockwise")
	if CLUTCH_HINTS.has(target):
		return CLUTCH_HINTS[target]
	if CABINET_CONTROLS.has(target):
		return CABINET_CONTROLS[target] + " · click or drag"
	if target == "element_latch":
		return "Element latch · lift to release or lower to lock"
	if target == "element":
		return "Type element · lift with the latch open. Ctrl-drag sideways to align the parked element before seating"
	if target.begins_with("platen_") and target.ends_with("_latch"):
		return "Platen latch · press the rear paddle to release or secure this end"
	if target == "bottom":
		return "Bottom pan · pull downward to clear the chassis or lift it back into its seat"
	if LEVERS.has(target):
		return "%s load lever · swing between type and load" % str(LEVERS[target]).capitalize()
	if target.ends_with("_wind"):
		return "Wind the hub · drag around the spool"
	if "_guide_" in target or target.ends_with("_leader"):
		return view.service.threading_hint()
	return "%s · lift from its mount or drag the parked part back to its seat" % view.service.PARTS[target].label if target in PARTS else ""

func notice(message: String) -> void:
	desk.document_notice.text = message

func begin(target: String, pixel: Vector2, point: Vector3, modified := false) -> void:
	cancel()
	if not handles(target):
		return
	var service = view.service
	if CLUTCH_HINTS.has(target):
		if not desk.hand_cycle_available():
			notice("Tilt the chassis with the motor off and the drive stopped for hand cycling")
			return
		if target == "clutch_trip":
			if not desk.set_hand_lockout(true):
				return
		else:
			var wheel: Node3D = view.parts.HandCycleWheel
			var axis := wheel.global_basis.x.normalized()
			wheel_center = wheel.global_position + axis * axis.dot(point - wheel.global_position)
			wheel_plane = Plane(axis, wheel_center)
			wheel_radius = point - wheel_center
			wheel_backtrack = 0.0
			if wheel_radius.length() < 0.1 or absf(axis.dot(preload("res://machines/ReadingLens.gd").screen_ray(view.camera,view.pointer.viewport_point(pixel)))) < 0.10:
				notice("Orbit toward the face of the hand cycle wheel and take hold of its rim")
				return
		id = target
		original_service = service
		desk.stop_replay()
		return
	if machine.powered or view.motor_rate > 0.02 or machine.has_pending_motion():
		notice("Switch off the motor and let the drive stop")
		return
	if not CABINET_CONTROLS.has(target) and target != "bottom" and (service.is_busy() or not service.cover_open):
		notice("Wait for the moving assembly to settle" if service.is_busy() else "Open the cover for access")
		return
	original_service = service
	origin = pixel
	contact = point
	medium = str(service.load_mode)
	fraction = 0.0
	if target == "rotate_spring":
		var blocker: String = desk.service_blocker(target)
		if not blocker.is_empty():
			notice(blocker)
			return
		action = "spring"
		away_at_start = service.away.has(target)
		turn_center = view.pointer.screen_point(view.parts.SpringGrip.global_position)
		last_radius = pixel - turn_center
		wound = 0.0
	elif CABINET_CONTROLS.has(target):
		var blocker: String = desk.service_blocker(target)
		if not blocker.is_empty():
			notice(blocker)
			return
		action = "cabinet"
		away_at_start = service.away.has(target)
		var end: Vector3 = view.cabinet_grab_end(target, point, away_at_start)
		travel = view.pointer.screen_point(end) - view.pointer.screen_point(point)
	elif target in PARTS:
		away_at_start = service.away.has(target)
		if target == "element" and not latch_open:
			notice("Raise the element release tab before lifting or seating the element")
			return
		if target == "element" and away_at_start and modified:
			action = "orient"
			start_angle = element_angle
		elif (target == "cassette" and medium == "ribbon" or target == "takeup" and medium == "tape") and not away_at_start and int(service.threaded[medium]) == 4:
			begin_wind(target, pixel)
		else:
			var reason: String = service.obstruction(target, not away_at_start, machine, target == "platen")
			if not reason.is_empty():
				notice(reason)
				return
			action = "part"
			var part: Dictionary = service.PARTS[target]
			world_travel = -Vector3(part.park) if away_at_start else Vector3(part.lift)
			travel = view.pointer.screen_point(point + world_travel) - pixel
	elif CONTROLS.has(target):
		if target in service.platen_latches:
			var reason: String = service.obstruction("platen", false, machine)
			if not reason.is_empty():
				notice(reason)
				return
		if target == "element_latch":
			if service.away.has("element"):
				notice("Seat the type element before lowering its release tab")
				return
			var reason: String = service.obstruction("element", true, machine)
			if not reason.is_empty():
				notice(reason)
				return
		action = "control"
		var pivot: Node3D = view.parts[CONTROLS[target]]
		var platen_control: bool = service.platen_latches.has(target)
		var axis := Vector3.RIGHT if target == "element_latch" or platen_control else Vector3.UP
		var radians := deg_to_rad(-55.0) if target == "element_latch" else (-0.95 if target == "ribbon_lever" else 0.65)
		if platen_control:
			radians = deg_to_rad(-24.0)
		if control_on(target):
			radians *= -1.0
		var end := pivot.global_position + (point - pivot.global_position).rotated(pivot.global_basis * axis, radians)
		travel = view.pointer.screen_point(end) - pixel
	elif target.ends_with("_wind"):
		if medium != target.get_slice("_", 0) or int(service.threaded[medium]) != 4:
			notice(service.threading_hint())
			return
		begin_wind("cassette" if medium == "ribbon" else "takeup", pixel)
	else:
		if medium != target.get_slice("_", 0):
			notice("Move the matching load lever to load first")
			return
		action = "guide"
	id = target
	desk.stop_replay()

func control_on(target: String) -> bool:
	if view.service.platen_latches.has(target):
		return view.service.platen_latches[target]
	return latch_open if target == "element_latch" else view.service.load_mode == LEVERS[target]

func begin_wind(part: String, pixel: Vector2) -> void:
	action = "wind"
	var hub: Node3D = view.parts[view.service.PARTS[part].node]
	if part == "cassette":
		hub = view.parts.get("RibbonWindHub", hub)
	turn_center = view.pointer.screen_point(hub.global_position)
	last_radius = pixel - turn_center
	wound = 0.0

func drag(pixel: Vector2) -> void:
	if id.is_empty():
		return
	if CLUTCH_HINTS.has(id):
		if view.service != original_service or not desk.hand_cycle_available():
			cancel()
		elif id == "clutch_grip":
			turn_wheel(pixel)
		return
	var offset := pixel - origin
	match action:
		"orient":
			preview.element_angle = wrapf(start_angle + offset.x * TWIST_SCALE, -180.0, 180.0)
		"wind", "spring":
			var radius := pixel - turn_center
			if last_radius.length() >= 2.0 and radius.length() >= 2.0:
				var arc := last_radius.angle_to(radius)
				if action == "spring":
					if absf(arc) < PI * 0.75:
						wound = clampf(wound + arc * (-1.0 if away_at_start else 1.0), 0.0, TAU)
				else:
					wound += arc
			last_radius = radius
			if action == "spring":
				fraction = wound / TAU
				preview.rotate_spring = 1.0 - fraction if away_at_start else fraction
				return
			preview.wind_medium = medium
			preview.wind_angle = rad_to_deg(wound)
		"guide":
			if offset.length() >= 3.0:
				preview.leader_pixel = pixel
		"part", "control", "cabinet":
			fraction = clampf(offset.dot(travel.normalized()) / maxf(5.0, travel.length()), 0.0, 1.0)
			if action == "part":
				preview.part_id = id
				var base := Vector3(view.service.PARTS[id].park) if away_at_start else Vector3.ZERO
				preview.part_offset = base + world_travel * fraction
				if id == "case" and away_at_start:
					preview.part_offset = view.service.offset("case", 1.0 - fraction)
			elif action == "cabinet":
				preview[id] = 1.0 - fraction if away_at_start else fraction
			else:
				preview[id] = 1.0 - fraction if control_on(id) else fraction

func release(pixel: Vector2) -> void:
	if id.is_empty():
		return
	if CLUTCH_HINTS.has(id):
		drag(pixel)
		if id == "clutch_trip":
			var key: String = view.pointer.pick(pixel).get("id", "")
			if machine.hand_cycle_key(key):
				desk.set_model_key_depth(key, 1.0)
				desk.set_model_key_depth(key, 0.0)
		cancel()
		return
	if view.service != original_service or view.service.is_busy() or machine.powered or view.motor_rate > 0.02:
		cancel()
		return
	if action == "cabinet":
		drag(pixel)
		var offset := pixel - origin
		var side_error := absf(offset.cross(travel.normalized()))
		if view.service.away.has(id) != away_at_start:
			notice("The assembly has already moved")
		elif offset.length() <= 3.0:
			desk.service_request(id, true)
		elif fraction >= 0.5 and side_error <= maxf(12.0, travel.length() * 0.45):
			if desk.service_request(id, true):
				view.service.amount[id] = preview[id]
		else:
			notice(hint(id))
		cancel()
		return
	if id != "bottom" and not view.service.cover_open:
		cancel()
		return
	drag(pixel)
	var offset := pixel - origin
	var picked: String = str(view.pointer.pick(pixel).get("id", ""))
	var step := int(view.service.threaded.get(medium, 5))
	var expected := "%s_guide_%d" % [medium, step]
	var source := ("cassette" if medium == "ribbon" else "supply") if step == 0 else "%s_guide_%d" % [medium, step - 1]
	if step < 4 and view.service.load_mode == medium and (id == source or id == medium + "_leader") and picked == expected and offset.length() >= 3.0:
		desk.thread_consumable()
	elif action == "guide":
		if id == expected and picked == expected and step < 4:
			desk.thread_consumable()
		else:
			notice(view.service.threading_hint())
	elif action == "spring":
		if fraction >= 0.995 and view.service.away.has(id) == away_at_start:
			if desk.service_request(id, true):
				view.service.amount[id] = float(view.service.away.has(id))
		else:
			notice("Keep hold of the rim for one complete turn to reach the service stop")
	elif action == "wind":
		if absf(wound) >= PI / 3.0:
			desk.thread_consumable()
		else:
			notice("Drag around the winding hub through at least a sixth of a turn")
	elif action == "orient":
		element_angle = float(preview.element_angle)
		notice("Element aligned for seating" if absf(element_angle) <= SEAT_TOLERANCE else "Element turned %d°. Align the index at 0° before seating" % roundi(element_angle))
	elif action == "control":
		if offset.length() <= 3.0 or fraction >= 0.5:
			if id == "element_latch":
				latch_open = not latch_open
				latch_operated.emit("plastic", CONTROLS[id])
				notice("Element latch raised · lift the type element" if latch_open else "Element latch locked")
			elif view.service.platen_latches.has(id):
				var released := not control_on(id)
				var blocker: String = view.service.set_platen_latch(id, released, machine)
				if blocker.is_empty():
					latch_operated.emit("latch", CONTROLS[id])
				notice(blocker if not blocker.is_empty() else ("Platen latch released" if released else "Platen latch locked"))
			else:
				desk.request_load(LEVERS[id])
		else:
			notice(hint(id))
	elif action == "part":
		var side_error := absf(offset.cross(travel.normalized()))
		if view.service.away.has(id) != away_at_start:
			notice("The assembly has already moved")
		elif fraction < (0.78 if away_at_start else 0.45) or side_error > maxf(12.0, travel.length() * 0.45) or (away_at_start and offset.distance_to(travel) > maxf(12.0, travel.length() * 0.25)):
			notice(hint(id))
		elif id == "element" and away_at_start and absf(element_angle) > SEAT_TOLERANCE:
			notice("Ctrl-drag the parked element sideways to align its index at 0°")
		elif move_part(id):
			var lift_stage := 0.32 if id == "case" else 0.45
			view.service.amount[id] = 0.0 if away_at_start else lift_stage * fraction
			if id == "element" and away_at_start:
				element_angle = 0.0
				notice("Type element seated · lower the release tab to lock")
	cancel()

func move_part(part: String) -> bool:
	return desk.service_request(part, true) if part == "platen" else desk.service_request(part)

func turn_wheel(pixel: Vector2) -> void:
	var at: Vector2 = view.pointer.viewport_point(pixel)
	var origin: Vector3 = view.camera.project_ray_origin(at)
	var direction: Vector3 = preload("res://machines/ReadingLens.gd").screen_ray(view.camera,at)
	var hit = wheel_plane.intersects_ray(origin, direction)
	if hit == null:
		wheel_radius = Vector3.ZERO
		return
	var radius: Vector3 = hit - wheel_center
	# Passing through the axle gives no reliable direction for this segment.
	if radius.length() < 0.15:
		wheel_radius = Vector3.ZERO
		return
	if not wheel_radius.is_zero_approx():
		var degrees := rad_to_deg(wheel_radius.signed_angle_to(radius, wheel_plane.normal))
		if absf(degrees) < 120.0:
			var advance := degrees + wheel_backtrack
			wheel_backtrack = minf(advance, 0.0)
			if advance > 0.001:
				desk.turn_hand_cycle(advance)
	wheel_radius = radius
