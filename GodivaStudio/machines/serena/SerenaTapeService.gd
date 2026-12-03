extends RefCounted
## Service shapes share the selector's six moving tangent points per tape.

const SEGMENTS := 12
const LAYER := 8
var strips := {}
var spokes: MeshInstance3D
var coil: Array[MeshInstance3D] = []
var materials := {}
var routed := {"Tilt": true, "Rotate": true}

func mesh_node(parent: Node3D, shape: PrimitiveMesh, color: Color) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = shape
	if not materials.has(color):
		var surface := StandardMaterial3D.new()
		surface.albedo_color = color
		surface.metallic = 0.45
		surface.roughness = 0.42
		materials[color] = surface
	node.material_override = materials[color]
	parent.add_child(node)
	node.set_layer_mask_value(LAYER, true)
	return node

func setup(view, stage: Node3D):
	for tape in ["Tilt", "Rotate"]:
		var anchor: Node3D = view.parts[tape + "Tape0"]
		var color := Color("#69c9d8") if tape == "Tilt" else Color("#e6ae65")
		var terminal_shape := BoxMesh.new()
		terminal_shape.size = Vector3(0.83, 0.28, 0.48)
		var terminal := mesh_node(anchor, terminal_shape, color)
		view.parts[tape + "Terminal"] = terminal
		view.rest[tape + "Terminal"] = terminal.transform
		view.pointer.add_target(tape.to_lower() + "_tape", terminal)
		var strip := BoxMesh.new()
		strip.size = Vector3(1, 0.055, 0.19)
		strips[tape] = []
		for index in 3 * SEGMENTS:
			var span := mesh_node(stage, strip, color)
			span.hide()
			strips[tape].append(span)
		for index in 3:
			view.include_in_inspection(view.parts[tape + "Span" + str(index)], LAYER)
	for id in ["TiltArm", "RotateArm", "ShiftArm", "FixedTiltPulley", "TypeElement"]:
		view.include_in_inspection(view.parts[id], LAYER)
	for pattern in ["Rocker trunnion*", "Rocker fork arm*"]:
		for piece in view.parts.Rocker.find_children(pattern, "MeshInstance3D", true, false):
			view.include_in_inspection(piece, LAYER)
	var ring := TorusMesh.new()
	ring.inner_radius = 0.78
	ring.outer_radius = 1.08
	ring.rings = 30
	ring.ring_segments = 8
	var grip := mesh_node(view.parts.RotateTape0, ring, Color("#b99060"))
	grip.position = Vector3(0.65, 0.12, -1.0)
	view.parts.SpringGrip = grip
	view.pointer.add_target("rotate_spring", grip)
	var spoke_shape := BoxMesh.new()
	spoke_shape.size = Vector3(0.78, 0.13, 0.15)
	spokes = mesh_node(grip, spoke_shape, Color("#ffcf80"))
	var wire := BoxMesh.new()
	wire.size = Vector3(1, 0.07, 0.065)
	for index in 60:
		coil.append(mesh_node(grip, wire, Color("#bdab90")))

func between(node: MeshInstance3D, a: Vector3, b: Vector3):
	var delta := b - a
	if delta.length_squared() < 0.000001:
		node.hide()
		return
	node.show()
	var basis := Basis(Quaternion(Vector3.RIGHT, delta.normalized())) * Basis.from_scale(Vector3(delta.length(), 1, 1))
	node.global_transform = Transform3D(basis, (a + b) * 0.5)

func pose(view, grab: Dictionary):
	var spring := float(grab.get("rotate_spring", view.service.amount.get("rotate_spring", 0.0)))
	var grip: MeshInstance3D = view.parts.SpringGrip
	grip.visible = view.service.away.has("cardholder")
	if grip.visible:
		var angle := -TAU * spring
		spokes.position = Vector3(0.43 * cos(angle), 0.13, -0.43 * sin(angle))
		spokes.rotation.y = angle
		var last := grip.global_position
		for i in coil.size():
			var t := float(i + 1) / coil.size()
			var phase := t * TAU * (3.5 - 1.5 * spring) + angle
			var radius := lerpf(0.12, 0.76, t)
			var point := grip.to_global(Vector3(radius * cos(phase), 0.04, -radius * sin(phase)))
			between(coil[i], last, point)
			last = point
	for tape in ["Tilt", "Rotate"]:
		var id: String = tape.to_lower() + "_tape"
		var terminal: Node3D = view.parts[tape + "Terminal"]
		var anchor: Node3D = view.parts[tape + "Tape0"]
		terminal.visible = view.service.away.has("cardholder")
		var offset := terminal.global_position - anchor.global_position
		var blend := smoothstep(0.0, 3.5, offset.length())
		var slack := spring * (1.0 - blend) if tape == "Rotate" else 0.0
		var loose := blend > 0.0001 or slack > 0.0001
		if not loose and routed[tape]:
			continue
		routed[tape] = not loose
		for run in 3:
			view.parts[tape + "Span" + str(run)].visible = not loose
			var a: Vector3 = view.parts[tape + "Tape" + str(2 * run)].global_position
			var b: Vector3 = view.parts[tape + "Tape" + str(2 * run + 1)].global_position
			var last := Vector3.ZERO
			for j in SEGMENTS + 1:
				var index := run * SEGMENTS + j - 1
				if not loose:
					if j > 0:
						strips[tape][index].hide()
					continue
				var t := float(j) / SEGMENTS
				var along := float(run) + t
				var phase := along * TAU * 0.87
				var radius := 3.1 - 0.45 * along
				var parked := terminal.global_position + Vector3(radius * sin(phase), along * 0.09, 3.1 - radius * cos(phase))
				var point := a.lerp(b, t) + Vector3.DOWN * sin(t * PI) * slack * 0.85
				point = point.lerp(parked, blend)
				if j > 0:
					between(strips[tape][index], last, point)
				last = point
