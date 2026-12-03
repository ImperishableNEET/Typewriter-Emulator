extends RefCounted
## Individual print-key paths in the internal overview. Shared bail spindles
## retain their imported joints. Blade spacing and lever profiles are estimates.

const Selector := preload("res://machines/serena/SerenaSelector.gd")
const CHANNELS := {"T1":"t1", "T2":"t2", "R2A":"r2a", "Common":"common", "R1":"r1", "R2":"r2", "Neg5":"neg5"}
const OVERVIEW_MASK := 1 << 5
var trains: Dictionary = {}
var steel := StandardMaterial3D.new()
var blued := StandardMaterial3D.new()

func setup(view, keyboard: Dictionary) -> void:
	steel.albedo_color = Color("#bdc8cb")
	steel.metallic = 0.66
	steel.roughness = 0.32
	blued.albedo_color = Color("#718a92")
	blued.metallic = 0.59
	blued.roughness = 0.42
	var frame: Node3D = view.parts.SelectorInterposer.get_parent()
	var stations: Array[Dictionary] = []
	for i in view.PRINT_KEY_ORDER.length():
		var key: String = view.PRINT_KEY_ORDER[i]
		var cap: Node3D = view.parts["PrintKey_%02d" % i]
		var center := frame.to_local(cap.global_position)
		stations.append({"key": key, "cap": center, "index": i})
	stations.sort_custom(func(a, b): return a.cap.x < b.cap.x)
	for rank in stations.size():
		var station := stations[rank]
		# Fan from the staggered cap centers into separate lanes between the
		# spindle ends. Each blade remains at its own x throughout a cycle.
		var x := lerpf(-11.55, 11.55, rank / float(stations.size() - 1))
		var address: Dictionary = keyboard[station.key][0]
		var lugs: Dictionary = Selector.encode(address.tilt, address.rotate).lugs
		var root := joint(frame, "OverviewKey%02d" % station.index, Vector3.ZERO)
		var cap: Vector3 = station.cap
		var pivot := Vector3(x, 5.12, cap.z - 7.38)
		var lever := joint(root, "Keylever", pivot)
		var tip := Vector3(cap.x, 5.40, cap.z) - pivot
		var elbow := Vector3(0, 0.23, minf(5.8, 11.72 - pivot.z))
		beam(lever, "Lever", Vector3.ZERO, elbow, 0.19, 0.27, blued)
		beam(lever, "KeyArm", elbow, tip, 0.19, 0.27, blued)
		beam(lever, "CapStem", tip, cap - pivot + Vector3.DOWN * 0.45, 0.24, 0.22, steel)
		var pin := CylinderMesh.new()
		pin.top_radius = 0.15
		pin.bottom_radius = 0.15
		pin.height = 0.43
		var bearing := surface(lever, "Pivot", pin, steel)
		bearing.rotation.z = PI / 2
		beam(lever, "Pawl", elbow, Vector3(0, 4.54 - pivot.y, elbow.z), 0.19, 0.23, steel)
		var blade := joint(root, "Interposer", Vector3(x, 4.45, 9.20))
		box(blade, "Blade", Vector3(0, 0.02, -1.05), Vector3(0.16, 0.40, 8.00), steel)
		var fingers: Array[Node3D] = []
		for suffix in CHANNELS:
			var bail: Node3D = view.parts["SelectorBail" + suffix]
			var axle := frame.to_local(bail.global_position)
			var common: bool = suffix == "Common"
			if common or lugs[CHANNELS[suffix]]:
				box(blade, "Lug" + suffix, Vector3(0, -0.37, axle.z - 9.20),
					Vector3(0.18, 0.55, 0.62 if common else 0.32), steel)
			var start := bail.to_local(frame.to_global(Vector3(x, axle.y, axle.z)))
			var end := bail.to_local(frame.to_global(Vector3(x, axle.y + 0.24, axle.z - 0.22)))
			var finger := beam(bail, "OverviewFinger%02d" % station.index, start, end, 0.23, 0.18, steel)
			finger.hide()
			fingers.append(finger)
		root.hide()
		trains[station.key] = {"root":root, "lever":lever, "interposer":blade, "fingers":fingers, "rest":blade.position}

func set_key_pose(key: String, shown: bool, lever_depth: float, down: float, forward: float) -> void:
	if not trains.has(key):
		return
	var train: Dictionary = trains[key]
	train.root.visible = shown
	for finger: Node3D in train.fingers:
		finger.visible = shown
	train.lever.rotation.x = deg_to_rad(3.5 * lever_depth)
	train.interposer.position = train.rest + Vector3(0, -0.40 * down, 0.60 * forward)

func joint(parent: Node3D, id: String, center: Vector3) -> Node3D:
	var node := Node3D.new()
	node.name = id
	parent.add_child(node)
	node.position = center
	return node

func surface(parent: Node3D, id: String, mesh: Mesh, material: Material) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.name = id
	node.mesh = mesh
	node.material_override = material
	node.layers = OVERVIEW_MASK
	parent.add_child(node)
	return node

func box(parent: Node3D, id: String, center: Vector3, size: Vector3, material: Material) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	var node := surface(parent, id, mesh, material)
	node.position = center
	return node

func beam(parent: Node3D, id: String, start: Vector3, end: Vector3, width: float, thickness: float, material: Material) -> MeshInstance3D:
	var delta := end - start
	var node := box(parent, id, (start + end) * 0.5, Vector3(width, thickness, delta.length()), material)
	var z := delta.normalized()
	var y := z.cross(Vector3.RIGHT).normalized()
	node.basis = Basis(y.cross(z), y, z)
	return node
