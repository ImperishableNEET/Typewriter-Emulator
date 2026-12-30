extends RefCounted
## Operator gestures preview the existing rig, then commit through the desk.

const HINGES := {
	"half_backspace": ["HalfBackspace", 36.0, "half_backspace"],
	"copy_setting": ["CopyControlLever", -28.0, "copy_setting"],
	"impression_setting": ["ImpressionLever", 24.0, "impression_setting"],
	"cover": ["Cover", -69.0, "cover_open"],
	"bail": ["PaperBail", 55.0, "bail_open"],
	"paper_release": ["PaperRelease", 28.0, "paper_released"],
	"line_finder": ["LineFinder", 28.0, "platen_detent_released"],
	"pitch": ["PitchSelector", -39.0, "pitch"],
	"spacing": ["LineSpacingSelector", -54.0, "line_spacing"],
}
const LINE_CM := 2.54 / 6.0
const TEETH_PER_RADIAN := 54.0 / TAU
const DRAW_OUT_CM := 10.5
const REMOVE_OVERTRAVEL := 2.5

var desk: Control
var view: Control
var machine
var id := ""
var origin := Vector2.ZERO
var contact := Vector3.ZERO
var origin_value := 0.0
var moved := false
var variable := false
var fine_turn := false
var lateral_axis := Vector2.ZERO
var actuation_axis := Vector2.ZERO
var hinge_path := PackedVector2Array()
var preview := {}
var flexing := false

func setup(host: Control, rig: Control, mechanism) -> void:
	desk = host
	view = rig
	machine = mechanism
	view.paper_flex.mechanism = mechanism
	mechanism.paper_grip_at_contact = view.paper_grip_at_contact

func flexing_sheet() -> bool:
	return id == "sheet" and flexing

func begin(part: String, pixel: Vector2, point: Vector3, modified: bool) -> void:
	id = ""
	preview.clear()
	if part == "cover":
		if not desk.cover_hand_available():
			return
	elif not desk.paper_hand_available():
		return
	if part == "impression_setting" and not view.service.cover_open:
		desk.document_notice.text = "Open the cover to reach the impression control"
		return
	if part == "loose_sheet" and not machine.bail_open:
		desk.document_notice.text = "Open the paper bail before inserting the sheet"
		return
	desk.stop_replay()
	id = part
	origin = pixel
	contact = point
	moved = false
	fine_turn = false
	variable = false
	hinge_path.clear()
	if HINGES.has(id):
		var hinge: Array = HINGES[id]
		match id:
			"copy_setting": origin_value = machine.copy_setting / 4.0
			"impression_setting": origin_value = (machine.impression_setting - 1) / 4.0
			"cover": origin_value = float(view.service.cover_open)
			"pitch": origin_value = float(machine.pitch == 10)
			"spacing": origin_value = float(machine.line_spacing) - 1.0
			_: origin_value = float(machine.get(hinge[2]))
		if id == "impression_setting":
			preview["impression_released"] = true
		var pivot: Node3D = view.parts[hinge[0]]
		for step in 13:
			var fraction := step / 12.0
			var eased := smoothstep(0.0, 1.0, fraction) if id == "cover" else fraction
			var swing: float = deg_to_rad(hinge[1]) * (eased - origin_value)
			var target := pivot.global_position + (point - pivot.global_position).rotated(Vector3.RIGHT, swing)
			hinge_path.append(project(point, target - point))
		actuation_axis = hinge_path[-1] - hinge_path[0]
	elif id.ends_with("_knob"):
		var pivot: Node3D = view.parts.VariableKnob if id == "left_knob" else view.parts.RightPlatenKnob
		var radial := point - pivot.global_position
		radial.x = 0.0
		if radial.length() < 0.4:
			radial = Vector3.UP * 2.1
		actuation_axis = project(point, -Vector3.RIGHT.cross(radial) / TEETH_PER_RADIAN)
		lateral_axis = project(point, Vector3.RIGHT).normalized()
		fine_turn = machine.platen_variable or machine.platen_detent_released
		variable = id == "left_knob" and modified
	elif id == "sheet":
		flexing = not machine.paper_released
		if flexing: view.paper_flex.begin(point)
		fine_turn = modified

func reseat_sheet() -> bool:
	if not machine.paper_loaded or not desk.paper_hand_available() or view.service.away.has("platen"):
		return false
	desk.stop_replay()
	view.paper_flex.restore({})
	machine.paper_flex_state = {}
	machine.paper_skew = 0.
	machine.paper_offset = machine.paper_edge_guide
	machine.changed.emit()
	desk.refresh_display()
	desk.document_notice.text = "Sheet seated at the edge guide"
	return true

func project(point: Vector3, displacement: Vector3) -> Vector2:
	return view.pointer.screen_point(point + displacement) - view.pointer.screen_point(point)

func axis_amount(drag: Vector2, axis: Vector2, minimum: float) -> float:
	if axis.length_squared() < 0.001:
		return 0.0
	return drag.dot(axis.normalized()) / maxf(minimum, axis.length())

func drag(pixel: Vector2) -> void:
	if id.is_empty():
		return
	var offset := pixel - origin
	if not moved and offset.length() <= 3.0:
		return
	if id == "left_knob" and not variable and not moved:
		var push := offset.dot(lateral_axis)
		var turn := absf(offset.dot(actuation_axis.normalized()))
		if push > maxf(4.0, 1.2 * turn):
			variable = true
			origin = pixel
			offset = Vector2.ZERO
	moved = true
	if HINGES.has(id):
		var depth := hinge_depth(offset)
		match id:
			"half_backspace":
				machine.half_backspace = depth
				preview[id] = depth
			"copy_setting": preview[id] = depth * 4.0
			"impression_setting": preview[id] = 1.0 + depth * 4.0
			_: preview[id] = depth
	elif id == "paper_edge_guide":
		var travel := axis_amount(offset, project(contact, Vector3.RIGHT), 0.2)
		preview[id] = clampf(machine.paper_edge_guide + travel,
			-machine.MAX_PAPER_OFFSET, machine.MAX_PAPER_OFFSET)
	elif id.ends_with("_roller"):
		var side := id.trim_suffix("_roller")
		var x := float(machine.bail_left_x if side == "left" else machine.bail_right_x)
		x += axis_amount(offset, project(contact, Vector3.RIGHT), 0.2)
		preview["bail_" + side + "_x"] = machine.bail_roller_target(side, x)
	elif id.ends_with("_knob"):
		var teeth := axis_amount(offset, actuation_axis, 0.85)
		teeth = teeth if variable or fine_turn else roundf(teeth)
		if variable:
			preview["platen_variable"] = true
		var delta: float = teeth * machine.LINES_PER_PLATEN_TOOTH
		if not machine.paper_travel_fits(delta):
			delta = clampf(delta, -machine.line, machine.MAX_LINE - machine.line)
			if not (variable or fine_turn):
				delta = signf(delta) * floorf(absf(delta) / machine.LINES_PER_PLATEN_TOOTH) * machine.LINES_PER_PLATEN_TOOTH
		preview["teeth"] = delta / machine.LINES_PER_PLATEN_TOOTH
		preview["platen_turn"] = machine.platen_turn + delta
		preview["ratchet_turn"] = machine.ratchet_turn + (0.0 if variable or machine.platen_variable else delta)
		if machine.paper_loaded and not machine.paper_released:
			preview["line"] = machine.line + delta
	elif flexing_sheet():
		var hit = pointer_plane(pixel,view.camera.global_basis.z,contact)
		if hit is Vector3:
			view.paper_flex.drag(hit-contact)
			view.paper_flex.tick(0.)
	elif id == "sheet":
		drag_sheet(offset)
	elif id == "loose_sheet":
		var hit = pointer_plane(pixel, view.camera.global_basis.z, contact)
		if hit is Vector3:
			preview["loose_offset"] = hit - contact
		var guide: Node3D = view.parts.PaperEdgeGuide
		var guide_pixel: Vector2 = view.pointer.screen_point(guide.global_position)
		var tolerance := maxf(9.0, project(guide.global_position, Vector3.RIGHT * 1.5).length())
		var guided := pixel.distance_to(guide_pixel) <= tolerance
		preview["insert"] = guided or view.in_paper_throat(pixel)
		preview["guided"] = guided
		preview["insert_offset"] = machine.paper_edge_guide if guided else machine.paper_offset

func pointer_plane(pixel: Vector2, normal: Vector3, through: Vector3) -> Variant:
	var at: Vector2 = view.pointer.viewport_point(pixel)
	return Plane(normal, through).intersects_ray(view.camera.project_ray_origin(at), preload("res://machines/ReadingLens.gd").screen_ray(view.camera,at))

func hinge_depth(offset: Vector2) -> float:
	if actuation_axis.length() < 16.0:
		return clampf(origin_value + axis_amount(offset, actuation_axis, 16.0), 0.0, 1.0)
	var depth := origin_value
	var nearest := INF
	for index in hinge_path.size() - 1:
		var start := hinge_path[index]
		var end := hinge_path[index + 1]
		var point := Geometry2D.get_closest_point_to_segment(offset, start, end)
		var distance := offset.distance_squared_to(point)
		if distance < nearest:
			nearest = distance
			var segment := end - start
			var fraction := clampf((point - start).dot(segment) / maxf(segment.length_squared(), 0.001), 0.0, 1.0)
			depth = (index + fraction) / float(hinge_path.size() - 1)
	return depth

func drag_sheet(offset: Vector2) -> void:
	var across := project(contact, Vector3.RIGHT)
	var feed_axis := project(contact, view.paper_direction())
	# Solve both projected axes together so a side-on camera introduces no skew
	# or line feed when the pointer follows the other axis.
	var area := across.cross(feed_axis)
	if absf(area) < 0.25:
		return
	var horizontal := offset.cross(feed_axis) / area
	var feed := across.cross(offset) / area
	if fine_turn:
		preview["paper_skew"] = clampf(machine.paper_skew + horizontal * 0.012,
			-machine.MAX_PAPER_SKEW, machine.MAX_PAPER_SKEW)
		return
	var target := float(machine.line) + feed / LINE_CM
	preview["paper_offset"] = clampf(machine.paper_offset + horizontal,
		-machine.MAX_PAPER_OFFSET, machine.MAX_PAPER_OFFSET)
	preview["line"] = clampf(target, 0.0, machine.MAX_LINE)
	if machine.bail_open:
		preview["remove"] = feed >= DRAW_OUT_CM or target > machine.MAX_LINE + REMOVE_OVERTRAVEL / LINE_CM
		preview["sheet_lift"] = maxf(0.0, target - machine.MAX_LINE) * LINE_CM

func finish(cancelled: bool, pin := false) -> void:
	if flexing_sheet():
		view.paper_flex.finish(pin and moved,cancelled)
		view.paper_flex.tick(0.)
		flexing = false
		id = ""
		preview.clear()
		return
	var part := id
	id = ""
	if part == "half_backspace":
		machine.half_backspace = 0.0
		preview.clear()
		return
	var result := preview.duplicate()
	preview.clear()
	if cancelled or part.is_empty():
		return
	if part == "cover":
		var opened := float(result.get(part, origin_value)) >= 0.5 if moved else origin_value < 0.5
		if opened != view.service.cover_open and desk.service_request("cover") and moved:
			view.service.cover_position = float(result.get(part, origin_value))
		return
	if not desk.paper_hand_available():
		return
	match part:
		"copy_setting":
			var detent: int = roundi(result[part]) if result.has(part) else (machine.copy_setting + 1) % 5
			desk.operate_paper(machine.set_copy_setting.bind(detent))
		"impression_setting":
			var detent: int = roundi(result[part]) if result.has(part) else machine.impression_setting % 5 + 1
			desk.operate_paper(machine.set_impression_setting.bind(detent))
		"paper_edge_guide":
			if result.has(part):
				desk.operate_paper(machine.set_paper_edge_guide.bind(result[part]))
		"pitch":
			var alternate := float(result.get(part, origin_value)) >= 0.5 if moved else origin_value < 0.5
			desk.set_pitch(10 if alternate else 12)
		"spacing":
			var step := roundi(float(result.get(part, origin_value)) * 2.0) if moved else posmod(roundi(origin_value * 2.0) + 1, 3)
			desk.operate_paper(machine.set_line_spacing.bind(1.0 + step * 0.5))
		"bail", "paper_release", "line_finder":
			var enabled := float(result.get(part, origin_value)) >= 0.5 if moved else origin_value < 0.5
			var actions := {"bail": machine.set_bail_open, "paper_release": machine.set_paper_released,
				"line_finder": machine.set_platen_detent_released}
			var action: Callable = actions[part]
			desk.operate_paper(action.bind(enabled))
		"left_roller", "right_roller":
			var side := part.trim_suffix("_roller")
			var key := "bail_" + side + "_x"
			if result.has(key):
				desk.operate_paper(machine.move_bail_roller.bind(side, result[key]))
		"left_knob", "right_knob":
			var teeth := float(result.get("teeth", 0.0)) if moved else (0.25 if fine_turn or variable else 1.0)
			desk.operate_paper(func(): turn_knob(teeth))
		"sheet":
			if result.get("remove", false):
				desk.operate_paper(func():
					if machine.remove_sheet():
						view.skip_sheet_animation = true)
			elif moved:
				desk.operate_paper(machine.move_released_sheet.bind(
					float(result.get("paper_offset", machine.paper_offset)) - machine.paper_offset,
					float(result.get("line", machine.line)) - machine.line,
					float(result.get("paper_skew", machine.paper_skew)) - machine.paper_skew))
		"loose_sheet":
			if result.get("insert", false):
				desk.operate_paper(func():
					if machine.load_sheet(false, true, result.get("guided", false)):
						view.skip_sheet_animation = true)

func turn_knob(teeth: float) -> void:
	if is_zero_approx(teeth):
		return
	var temporary: bool = variable and not machine.platen_variable
	if temporary and not machine.set_platen_variable(true):
		return
	machine.turn_platen(teeth)
	if temporary:
		machine.set_platen_variable(false)
