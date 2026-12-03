extends Control
## Godiva's return gesture follows the measured actuator poses and carriage rail.
var machine
var arm: MeshInstance3D
var tint := StandardMaterial3D.new()
var hovering := false

func setup(host):
	machine = host
	var paper = host.paper_grabs
	arm = host.groups[paper.spec.targets["Carriage return"][0]].get_child(0)
	tint.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	tint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	tint.albedo_color = Color(.95, .79, .38, .46)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	host.view.add_child(self)
	host.mouse_exited.connect(set_hover.bind(false))

func set_hover(value: bool):
	hovering = value
	refresh()

func refresh():
	var paper = machine.paper_grabs
	var show_cue: bool = paper.active == "Carriage return" or (hovering and machine.grab_owner == null)
	if show_cue and arm.material_overlay != tint:
		arm.material_overlay = tint
	elif not show_cue and arm.material_overlay == tint:
		arm.material_overlay = null
	if show_cue or visible:
		visible = show_cue
		queue_redraw()

func _draw():
	if not machine or not arm: return
	var p = machine.paper_grabs
	var t: Array = p.spec.targets["Carriage return"]
	var grip: Vector3 = machine.vec(t[1])
	var positions := PackedVector2Array()
	var cam: Camera3D = machine.camera
	var origin: Vector3 = p.target("Carriage return")
	if cam.is_position_behind(origin) or machine.writer.data.center_locked or machine.writer.carriage_held(): return
	if p.active == "Carriage return" and p.rail_cue:
		var end: float = machine.writer.rail_left() if machine.writer.margin_held else machine.writer.data.left
		var distance := minf(.36, maxf(0., (machine.writer.data.col + p.return_fraction - end) * .025))
		positions.append(cam.unproject_position(origin))
		positions.append(cam.unproject_position(origin + Vector3.RIGHT * distance))
	else:
		for i in 17:
			var pose: Transform3D = p.track_pose(p.tracks["return"][t[0]], lerpf(p.sweep * 4., 4., i / 16.))
			var world := pose * grip + Vector3.RIGHT * float(machine.travel)
			positions.append(cam.unproject_position(world))
	if positions[0].distance_to(positions[-1]) < 4.: return
	var offset := Vector2(0, -8)
	for i in positions.size(): positions[i] += offset
	var tip := positions[-1]
	var tangent := (tip - positions[-2]).normalized()
	var head := PackedVector2Array([tip - tangent.rotated(.53) * 7, tip, tip - tangent.rotated(-.53) * 7])
	for width in [4., 2.]:
		var color := Color("#283029") if width == 4. else Color("#ffe3a2")
		draw_polyline(positions, color, width, true)
		draw_polyline(head, color, width, true)
