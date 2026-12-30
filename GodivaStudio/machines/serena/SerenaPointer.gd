extends RefCounted
## Direct input on the operator viewport. All committed actions go to the desk.

const Stroke := preload("res://machines/PointerStroke.gd")
const HOLD_KEYS := ["left_shift", "right_shift", "exp", "tab_clear"]
const MARGIN_LEVERS := {"margin_left_lift": "left_margin", "margin_right_lift": "right_margin"}
const PAPER_TARGETS := {
	"half_backspace": "Half backspace · pull toward you and hold while typing",
	"paper_edge_guide": "Paper edge guide · slide along the rear table to register incoming stock",
	"copy_setting": "Multiple copy control · drag toward the rear for thicker stock (A–E)",
	"impression_setting": "Impression control · drag between 1 and 5 to adjust the powered strike",
	"cover": "Cover · click or drag along the hinge",
	"bail": "Paper bail · click or swing clear of the paper",
	"paper_release": "Paper release · click or move the lever",
	"pitch": "Typing pitch · slide between 12 and 10 characters per inch",
	"spacing": "Line spacing · slide or click through single, 1½, and double",
	"line_finder": "Line finder · release the platen detent for temporary positioning",
	"left_roller": "Left bail roller · slide along the rod",
	"right_roller": "Right bail roller · slide along the rod",
	"left_knob": "Left platen knob · drag to turn. Push in or Ctrl-drag for continuous registration",
	"right_knob": "Right platen knob · drag to turn by detents",
	"sheet": "Mounted sheet \u00b7 drag to bend. Ctrl on release holds the bend. Double-click to reseat at the edge guide. With the feed released, drag to position or Shift-drag to straighten.",
	"loose_sheet": "Loose sheet · open the bail and drag this sheet into the platen",
}
const LABELS := {
	"left_shift": "Left Shift", "right_shift": "Right Shift", "shift_lock": "Shift Lock",
	"return": "Return", "index": "Index", "exp": "Express backspace",
	"margin_release": "Margin release", "left_margin": "Left margin stop", "right_margin": "Right margin stop",
	"space": "Space", "tab": "Tab", "tab_set": "Set tab", "tab_clear": "Clear tab",
	"backspace": "Backspace", "correct": "Correct",
	"power_on": "Switch motor on", "power_off": "Switch motor off",
}

var view: Control
var camera: Camera3D
var viewport: SubViewport
var targets: Dictionary = {}
var blockers: Array[MeshInstance3D] = []
var surfaces: Dictionary = {}
var stroke := Stroke.new()
var held := ""
var margin_start := Vector3.ZERO
var held_for := 0.0
var tap_key := ""
var tap_left := 0.0
var suppress_right := false
var paper
var service_grab

func holding_service() -> bool:
	return held in ["cover", "power_on", "power_off"] or (service_grab != null and service_grab.handles(held))

func setup(host: Control, lens: Camera3D, stage: SubViewport) -> void:
	view = host
	camera = lens
	viewport = stage

func add_target(id: String, node: Node3D, dynamic := false) -> void:
	if not node:
		return
	for mesh in meshes(node):
		targets[mesh] = id
		if mesh.mesh and not dynamic:
			surfaces[mesh] = mesh.mesh.get_faces()

func add_blocker(node: Node3D, dynamic := false) -> void:
	for mesh in meshes(node):
		if mesh not in blockers:
			blockers.append(mesh)
			# Paper is rebuilt when it moves. Query its current surface on demand.
			if mesh.mesh and not dynamic:
				surfaces[mesh] = mesh.mesh.get_faces()

func meshes(node: Node3D) -> Array[MeshInstance3D]:
	var result: Array[MeshInstance3D] = []
	if node is MeshInstance3D:
		result.append(node)
	else:
		for mesh in node.find_children("*", "MeshInstance3D", true, false):
			if mesh.mesh:
				result.append(mesh)
	return result

func viewport_point(pointer: Vector2) -> Vector2:
	return pointer * Vector2(viewport.size) / view.size.max(Vector2.ONE)

func screen_point(world: Vector3) -> Vector2:
	return camera.unproject_position(world) * view.size / Vector2(viewport.size).max(Vector2.ONE)

func pick(pointer: Vector2) -> Dictionary:
	if not viewport or not camera.is_inside_tree() or not Rect2(Vector2.ZERO, view.size).has_point(pointer):
		return {}
	var pixel := viewport_point(pointer)
	var origin := camera.project_ray_origin(pixel)
	var direction := preload("res://machines/ReadingLens.gd").screen_ray(camera,pixel)
	var nearest := INF
	var result := {}
	for mesh: MeshInstance3D in targets:
		var id: String = targets[mesh]
		# These handles also slide the everyday margin stops while they are fitted.
		if MARGIN_LEVERS.has(id) and not view.service.away.has("platen") and not view.service.away.has(id):
			id = MARGIN_LEVERS[id]
		if service_grab and service_grab.handles(id) and not view.service_target_visible(id):
			continue
		if view.media_grab.spans.has(id) and not view.media_grab.available(id): continue
		var point = ray_hit(mesh, origin, direction)
		if point == null:
			continue
		var distance := origin.distance_squared_to(point)
		if distance < nearest:
			if id == "tab_rocker":
				id = "tab_clear" if mesh.to_local(point).z < 0.0 else "tab_set"
			elif id == "power_rocker":
				id = "power_on" if mesh.to_local(point).z < 0.0 else "power_off"
			nearest = distance
			result = {"id": id, "point": point}
	if not result.is_empty():
		for mesh in blockers:
			var point = ray_hit(mesh, origin, direction)
			if point != null and origin.distance_squared_to(point) + 0.001 < nearest:
				return {}
	return result

func ray_hit(mesh: MeshInstance3D, origin: Vector3, direction: Vector3) -> Variant:
	if not mesh.is_visible_in_tree() or not mesh.mesh or (mesh.layers & camera.cull_mask) == 0:
		return null
	var inverse := mesh.global_transform.affine_inverse()
	var local_origin := inverse * origin
	var local_direction := inverse.basis * direction
	if mesh.get_aabb().grow(0.003).intersects_ray(local_origin, local_direction) == null:
		return null
	var faces: PackedVector3Array = surfaces[mesh] if surfaces.has(mesh) else mesh.mesh.get_faces()
	var nearest := INF
	var result = null
	for i in range(0, faces.size(), 3):
		var hit = Geometry3D.ray_intersects_triangle(local_origin, local_direction, faces[i], faces[i + 1], faces[i + 2])
		if hit != null and local_origin.distance_squared_to(hit) < nearest:
			nearest = local_origin.distance_squared_to(hit)
			result = mesh.to_global(hit)
	return result

func tooltip(pointer: Vector2) -> String:
	var id: String = pick(pointer).get("id", "")
	if id.is_empty():
		return ""
	if view.media_grab.spans.has(id):
		var label := "Ribbon" if id.begins_with("ribbon") else "Correction tape"
		return "%s run: drag to draw slack, release to relax, or right-click to cancel" % label
	if PAPER_TARGETS.has(id):
		return PAPER_TARGETS[id]
	if service_grab and service_grab.handles(id):
		return service_grab.hint(id)
	if id.ends_with("_margin"):
		return "%s · hold and slide along the scale" % LABELS[id]
	var name: String = LABELS.get(id, id.to_upper())
	return "%s · %s" % [name, "hold, or drag to engage" if id in HOLD_KEYS else "click or drag to press"]

func handle(event: InputEvent) -> bool:
	if suppress_right:
		if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT and not event.pressed:
			suppress_right = false
			return true
		if event is InputEventMouse and event.button_mask & MOUSE_BUTTON_MASK_RIGHT:
			return true
		suppress_right = false
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_LEFT:
			if event.pressed:
				var hit := pick(event.position)
				if hit.is_empty():
					return false
				release_tap()
				if hit.id == "sheet" and event.double_click and paper:
					finish(true)
					paper.reseat_sheet()
					return true
				held = hit.id
				held_for = 0.0
				var point: Vector3 = hit.point
				stroke.begin(event.position, screen_point(point + Vector3.DOWN * 0.45) - screen_point(point))
				if view.media_grab.spans.has(held):
					if paper and paper.desk.model_action_available(): view.media_grab.begin(held,point)
				elif is_margin():
					margin_start = point
					view.model_margin_moved.emit(held.trim_suffix("_margin"), 0.0)
				elif PAPER_TARGETS.has(held) and paper:
					paper.begin(held, event.position, point, event.shift_pressed if held == "sheet" else event.ctrl_pressed)
				elif service_grab and service_grab.handles(held):
					service_grab.begin(held, event.position, point, event.ctrl_pressed)
				return true
			if not held.is_empty():
				if service_grab and service_grab.handles(held):
					held = ""
					service_grab.release(event.position)
					return true
				if view.media_grab.spans.has(held):
					view.media_grab.drag(event.position)
				elif is_margin():
					move_margin(event.position)
				elif PAPER_TARGETS.has(held) and paper:
					paper.drag(event.position)
				finish(false,event.ctrl_pressed)
				return true
		elif not held.is_empty():
			if event.button_index == MOUSE_BUTTON_RIGHT and event.pressed:
				finish(true)
				suppress_right = true
			return true
	elif event is InputEventMouseMotion:
		if held.is_empty():
			view.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if not pick(event.position).is_empty() else Control.CURSOR_ARROW
			return false
		if not event.button_mask & MOUSE_BUTTON_MASK_LEFT:
			finish(true)
		elif view.media_grab.spans.has(held):
			view.media_grab.drag(event.position)
		elif is_margin():
			move_margin(event.position)
		elif PAPER_TARGETS.has(held) and paper:
			paper.drag(event.position)
		elif service_grab and service_grab.handles(held):
			service_grab.drag(event.position)
		else:
			var depth := stroke.drag(event.position)
			if stroke.moved:
				view.model_key_depth.emit(held, depth)
		return true
	return false

func is_margin() -> bool:
	return held.ends_with("_margin")

func move_margin(pointer: Vector2) -> void:
	var distance := margin_axis(pointer) - margin_axis(stroke.origin)
	view.model_margin_moved.emit(held.trim_suffix("_margin"), distance)

func margin_axis(pointer: Vector2) -> float:
	var pixel := viewport_point(pointer)
	var direction := preload("res://machines/ReadingLens.gd").screen_ray(camera,pixel)
	var offset := camera.project_ray_origin(pixel) - margin_start
	var den := 1.0 - direction.x * direction.x
	return (offset.x - direction.x * offset.dot(direction)) / den if den > 0.0001 else 0.0

func finish(cancelled: bool, pin := false) -> void:
	var id := held
	held = ""
	if view.media_grab.spans.has(id):
		view.media_grab.finish(cancelled)
	elif id.ends_with("_margin"):
		view.model_margin_finished.emit(cancelled)
	elif PAPER_TARGETS.has(id) and paper:
		paper.finish(cancelled,pin)
	elif service_grab and service_grab.handles(id):
		service_grab.cancel()
	elif not id.is_empty():
		if not cancelled and not stroke.moved and not stroke.tripped:
			view.model_key_depth.emit(id, 1.0)
			if id in HOLD_KEYS:
				tap_key = id
				tap_left = 0.10
				return
		view.model_key_depth.emit(id, 0.0)

func update(delta: float) -> void:
	if not tap_key.is_empty():
		tap_left -= delta
		if tap_left <= 0.0:
			release_tap()
	if held in HOLD_KEYS and not stroke.moved and not stroke.tripped:
		held_for += delta
		if held_for >= 0.14:
			stroke.tripped = true
			view.model_key_depth.emit(held, 1.0)

func release_tap() -> void:
	if not tap_key.is_empty():
		view.model_key_depth.emit(tap_key, 0.0)
		tap_key = ""

func cancel() -> void:
	# Service mode may cancel every frame. handle() owns the right button
	# until it lifts, so cancelling a grip cannot turn into an orbit drag.
	finish(true)
	release_tap()
