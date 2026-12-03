extends RefCounted

# IBM Selectric Service Manual, printed pp. 37–40 and 44–46. Dimensions
# fit the imported carrier and 88-character element, in scene centimetres.
const LAYERS := 1 | (1 << 5) | (1 << 8)
const HEAD := Vector3(0, 3.25, -0.30) # Tilt pivot in rocker coordinates.
const TILT_RAY := Vector3(0, -0.80, 0.60)
const ROTATE_POINT := Vector3(0, -1.00, 1.12)
var steel := StandardMaterial3D.new()
var dark := StandardMaterial3D.new()
var bright := StandardMaterial3D.new()
var tilt_arm: Node3D
var rotate_arm: Node3D
var cam: Node3D
var follower: Node3D
var lever: Node3D
var rocker: Node3D
var springs: Array = []

func setup(view):
	rocker = view.parts.get("Rocker")
	if not rocker or not view.parts.has("TypeElement"):
		return
	for item in [[steel, "#929fa5"], [dark, "#566774"], [bright, "#c9bd9e"]]:
		item[0].albedo_color = Color(item[1])
		item[0].metallic = 0.58
		item[0].roughness = 0.36
		item[0].cull_mode = BaseMaterial3D.CULL_DISABLED
	for id in ["TiltDetent", "RotateDetent"]:
		view.parts[id].hide()
	var proxy := view.parts.Rotate.find_child("Rotate detent wheel", true, false) as Node3D
	if proxy:
		proxy.hide()
	view.include_in_inspection(view.parts.TypeElement, 9)
	var tilt: Node3D = view.parts.Tilt
	var element: Node3D = view.parts.TypeElement
	var skirt := anchor(view, "DetentSkirt", element, Vector3.ZERO)
	var sections: Array = []
	# Each notch valley is centered on a selector column. Its two flanks
	# rise from the adjacent teeth into the underside of the skirt.
	for i in range(89):
		var angle := TAU * i / 88.0
		var radial := Vector3(sin(angle), 0, cos(angle))
		var lower := [-1.00, -1.075, -1.17, -1.075][i % 4] as float
		sections.append([radial * 1.19 + Vector3.UP * -0.77,
			radial * 1.17 + Vector3.UP * lower, radial * 1.07 + Vector3.UP * lower,
			radial * 1.08 + Vector3.UP * -0.77])
	profile(skirt, sections, dark)
	var ring := anchor(view, "DetentRing", tilt, Vector3.ZERO)
	sections.clear()
	for i in range(-1, 8):
		var direction := TILT_RAY.rotated(Vector3.RIGHT, -deg_to_rad(6.0 * i))
		var outer := 1.19 if i % 2 == 0 else 1.36
		sections.append([Vector3.LEFT * 0.94 + direction * 0.98,
			Vector3.LEFT * 0.94 + direction * outer, Vector3.LEFT * 0.77 + direction * outer,
			Vector3.LEFT * 0.77 + direction * 0.98])
	profile(ring, sections, steel)
	var tilt_tip := HEAD + Vector3.LEFT * 0.855 + TILT_RAY * 1.19
	tilt_arm = anchor(view, "DetentTiltArm", rocker, tilt_tip + Vector3(0, -0.48, -0.58))
	var tilt_end := tilt_tip - tilt_arm.position
	finger(view, tilt_arm, "DetentTiltTip", tilt_end, -TILT_RAY, Vector3.RIGHT, bright)
	# The rotate detent is guided on the tilt assembly, so its nose follows
	# the element skirt when a different row is selected.
	rotate_arm = anchor(view, "DetentRotateArm", tilt, Vector3(0, -1.36, -0.30))
	var path := [Vector3.ZERO, Vector3(0, -0.18, 0.40), Vector3(0, -0.19, 0.93),
		Vector3(0, 0.05, 1.35), ROTATE_POINT - rotate_arm.position - Vector3.UP * 0.17]
	for i in range(path.size() - 1):
		rod(rotate_arm, path[i], path[i+1], 0.065, steel)
	finger(view, rotate_arm, "DetentRotateTip", ROTATE_POINT - rotate_arm.position, Vector3.UP, Vector3.BACK, bright, false)
	for z in [-0.26, 0.75]:
		rod(tilt, Vector3(-0.17,-1.53,z), Vector3(0.17,-1.53,z), 0.075, dark)
	for arm in [tilt_arm, rotate_arm]:
		rod(arm, Vector3.LEFT * 0.19, Vector3.RIGHT * 0.19, 0.09, dark)
	var carrier: Node3D = view.parts.Carrier
	cam = anchor(view, "DetentCam", carrier, Vector3(-0.80, 10.62, -3.17))
	sections.clear()
	var timings: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://machines/serena/selection.json")).timing
	for i in range(129):
		var phase := i / 128.0
		var radial := Vector3.UP.rotated(Vector3.RIGHT, -TAU * phase)
		var low := smoothstep(timings.detent_start, timings.tilt_detent_seat, phase) * (1.0 - smoothstep(timings.tilt_detent_release, timings.restore, phase))
		var face := -0.26 + 0.25 * low
		sections.append([radial * 0.21 + Vector3.RIGHT * face, radial * 0.48 + Vector3.RIGHT * face,
			radial * 0.48 + Vector3.RIGHT * 0.16, radial * 0.21 + Vector3.RIGHT * 0.16])
	profile(cam, sections, dark)
	rod(cam, Vector3.LEFT * 0.47, Vector3.RIGHT * 0.38, 0.21, steel)
	follower = anchor(view, "DetentFollower", carrier, cam.position + Vector3(-0.36, 0.42, 0))
	rod(follower, Vector3.FORWARD * 0.10, Vector3.BACK * 0.10, 0.10, bright)
	lever = anchor(view, "DetentLever", carrier, follower.position + Vector3(-0.23,0.73,-0.33))
	rod(follower, Vector3.ZERO, lever.position - follower.position, 0.07, steel)
	var crank_end := Vector3(0.35,0.19,-0.49)
	rod(lever, Vector3.ZERO, crank_end, 0.09, dark)
	# Bent upper end bears against the lower lug of the tilt detent.
	var lug := Vector3(0,-0.32,0.22)
	var pickup := lever.to_local(tilt_arm.to_global(lug))
	rod(lever, crank_end, pickup + Vector3.LEFT * 0.09, 0.075, dark)
	rod(tilt_arm, Vector3.ZERO, lug, 0.085, steel)
	rod(tilt_arm, lug + Vector3.LEFT * 0.085, lug + Vector3.RIGHT * 0.085, 0.065, bright)
	add_spring(tilt_arm, Vector3(0,-0.06,-0.30), rocker, Vector3(-0.86,0.78,0.04))
	add_spring(rotate_arm, Vector3(0.12,-0.12,0.65), tilt, Vector3(0.12,-0.86,0.42))
	apply(view, {})

func focus() -> Vector3:
	return rocker.to_global(HEAD + Vector3(-0.30,-1.18,0.59)) if rocker else Vector3.ZERO

func apply(_view, pose: Dictionary):
	if not cam:
		return
	var tilt := float(pose.get("tilt_detent", pose.get("detent", 0.0)))
	var rotate := float(pose.get("rotate_detent", pose.get("detent", 0.0)))
	cam.rotation.x = deg_to_rad(2.0 * float(pose.get("shaft", 0.0)))
	tilt_arm.rotation.x = deg_to_rad(19.0 * (1.0 - tilt))
	rotate_arm.rotation.x = deg_to_rad(10.0 * (1.0 - rotate))
	follower.position.x = cam.position.x - 0.36 + 0.25 * tilt
	lever.position.x = follower.position.x - 0.23
	for spring in springs:
		var base: Node3D = spring[0]
		var a: Vector3 = base.to_local(spring[1].to_global(spring[2]))
		var b: Vector3 = spring[3]
		var axis := b - a
		var x := axis.cross(Vector3.RIGHT).normalized()
		base.get_node("Coil").transform = Transform3D(Basis(x, axis, x.cross(axis).normalized()), a)

func anchor(view, id: String, parent: Node3D, position: Vector3) -> Node3D:
	var node := Node3D.new()
	node.name = id
	parent.add_child(node)
	node.position = position
	view.parts[id] = node
	return node

func finger(view, arm: Node3D, id: String, end: Vector3, direction: Vector3, width_axis: Vector3, material: Material, stem := true):
	var cross_axis := direction.cross(width_axis).normalized()
	var sections: Array = []
	for item in [[0.18, 0.078], [0.0, 0.008]]:
		var p: Vector3 = end - direction * float(item[0])
		var w: Vector3 = cross_axis * float(item[1])
		var h := width_axis * 0.045
		sections.append([p+w+h, p-w+h, p-w-h, p+w-h])
	profile(arm, sections, material)
	if stem:
		rod(arm, Vector3.ZERO, end - direction * 0.17, 0.077, steel)
	anchor(view, id, arm, end)

func add_spring(arm: Node3D, hook: Vector3, base: Node3D, pin: Vector3):
	var mount := Node3D.new()
	base.add_child(mount)
	var coil := Node3D.new()
	coil.name = "Coil"
	mount.add_child(coil)
	var sections: Array = []
	for i in range(81):
		var phase := i / 80.0
		var radial := Vector3(cos(TAU * phase * 8),0,sin(TAU * phase * 8))
		var p := Vector3.UP * phase + radial * 0.062
		sections.append([p + radial*0.014, p + Vector3.UP*0.018, p-radial*0.014, p-Vector3.UP*0.018])
	profile(coil, sections, steel)
	springs.append([mount, arm, hook, pin])

func rod(parent: Node3D, a: Vector3, b: Vector3, radius: float, material: Material):
	var shape := CylinderMesh.new()
	shape.top_radius = radius
	shape.bottom_radius = radius
	shape.height = a.distance_to(b)
	shape.radial_segments = 16
	shape.rings = 0
	var node := surface(parent, shape, material)
	node.position = (a+b)*0.5
	node.quaternion = Quaternion(Vector3.UP, (b-a).normalized())

func surface(parent: Node3D, mesh: Mesh, material: Material) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = material
	node.layers = LAYERS
	parent.add_child(node)
	return node

func profile(parent: Node3D, sections: Array, material: Material):
	var builder := SurfaceTool.new()
	builder.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in range(sections.size()-1):
		for j in range(4):
			var k := (j+1) % 4
			for point in [sections[i][j],sections[i+1][j],sections[i][k],
					sections[i][k],sections[i+1][j],sections[i+1][k]]:
				builder.add_vertex(point)
	for end in [sections.front(), sections.back()]:
		for j in [0,1,2,0,2,3]:
			builder.add_vertex(end[j])
	builder.generate_normals()
	surface(parent, builder.commit(), material)

