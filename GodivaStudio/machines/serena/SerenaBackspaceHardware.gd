extends RefCounted

# IBM Selectric service manual, printed pp.119–122, figures 1–9.
# Dual-pitch rotary backspace. Profiles, spring dimensions, stud locations
# and angular throws are fitted to the existing centimetre-scale chassis.
const MASK := 1 | (1 << 5) | (1 << 10)
var steel := StandardMaterial3D.new()
var blued := StandardMaterial3D.new()
var bronze := StandardMaterial3D.new()
var frame: Node3D
var drum: Node3D
var bell: Node3D
var driver: Node3D
var links: Node3D
var latch: Node3D
var index_arm: Node3D
var pitch_cam: Node3D
var keylever: Node3D
var interposer: Node3D
var anchor_arm: Node3D
var shock_spring: Node3D
var pitch_wire: MeshInstance3D
var link_bars: Array[MeshInstance3D] = []
var spring: Node3D
var driver_home: Vector3
var latch_home: Vector3

func setup(view) -> void:
	drum = view.parts.get("ReturnDrum")
	if not drum:
		return
	frame = drum.get_parent()
	for pair in [[steel, "#aab6b9"], [blued, "#556874"], [bronze, "#b89b68"]]:
		pair[0].albedo_color = Color(pair[1])
		pair[0].metallic = 0.62
		pair[0].roughness = 0.38
		pair[0].cull_mode = BaseMaterial3D.CULL_DISABLED
	for id in ["BackspaceKey", "CorrectionKey", "CorrectionInterposer", "CorrectionLatch",
			"ReturnCam", "ReturnFollower", "ReturnDrum", "ReturnCordRun", "ReturnCordPath",
			"ReturnPulleyFront", "ReturnPulleyRear", "ReturnEscapementPawl", "IndexPawl"]:
		var part: Node3D = view.parts.get(id)
		if part == null:
			part = frame.find_child("Serena" + id, true, false)
		view.include_in_inspection(part, 11)
	# Section through the rear half of the coaxial drum stack. Preserve the
	# complete imported drum in the open chassis and in other service views.
	for part in drum.find_children("*", "MeshInstance3D", true, false):
		if str(part.name).begins_with("Escapement flange") or part.name in ["Escapement cord drum", "Common spring arbor"]:
			part.set_layer_mask_value(11, false)
	var wheel := joint(view, "BackspaceRatchet", drum, Vector3(0,0,-0.95))
	var outline := PackedVector2Array()
	for tooth in 40:
		for point in [[0.0,0.95],[0.70,1.05],[0.88,1.05]]:
			var angle := TAU * (tooth + float(point[0])) / 40.0
			outline.append(Vector2.from_angle(angle) * float(point[1]))
	plate(wheel, outline, 0.13, steel)
	pin(wheel, Vector3.ZERO, 0.29)
	var center := frame.to_local(wheel.global_position)
	var base := joint(view, "BackspaceBackplate", frame, center + Vector3(0,0,0.24))
	plate(base, PackedVector2Array([Vector2(-1.63,-1.38),Vector2(2.05,-1.38),
		Vector2(2.05,-0.95),Vector2(1.32,-0.84),Vector2(1.32,1.10),
		Vector2(0.77,1.13),Vector2(0.62,-0.61),Vector2(-1.24,-0.75),
		Vector2(-1.30,1.30),Vector2(-1.63,1.30)]),0.13,blued)
	bell = joint(view,"BackspaceBellcrank", frame, center + Vector3(0.86,0.78,-0.21))
	plate(bell, PackedVector2Array([Vector2(-1.70,-0.09),Vector2(0.14,-0.13),
		Vector2(0.84,0.12),Vector2(0.80,0.27),Vector2(0.02,0.11),Vector2(-1.70,0.10)]),0.13,steel)
	pin(bell, Vector3.ZERO,0.13)
	pin(bell, Vector3(-1.62,0,0),0.10)
	driver_home = center + Vector3(-1.53,0.98,0)
	driver = joint(view,"BackspaceDriver", frame, driver_home)
	plate(driver, PackedVector2Array([Vector2(-0.24,0.37),Vector2(0.10,0.40),
		Vector2(0.27,-0.38),Vector2(0.43,-0.66),Vector2(0.31,-0.70),
		Vector2(0.46,-0.82),Vector2(0.33,-0.87),Vector2(0.46,-1.02),
		Vector2(0.27,-1.04),Vector2(0.09,-1.76),Vector2(-0.15,-1.76),
		Vector2(-0.19,-0.60)]),0.16,blued)
	joint(view,"BackspaceDriverTooth",driver,Vector3(0.43,-0.85,0))
	# Two raised edges bound the guide slot around the fixed backplate stud.
	for x in [-0.12,0.08]:
		beam(driver,Vector3(x,0.19,-0.13),Vector3(x,-0.35,-0.13),0.035,steel)
	pin(base, base.to_local(driver.global_position) + Vector3(0,0,-0.14),0.09)
	links = joint(view,"BackspaceLinks",frame,driver_home)
	for side in [-0.18,0.18]:
		link_bars.append(beam(links, Vector3(0,0,side), Vector3(0,1,side), 0.09,steel))
	spring = coil(links)
	latch_home = bell.position + Vector3(0.79,0.23,0.03)
	latch = joint(view,"BackspaceLatch",frame,latch_home)
	var follower: Node3D = view.parts.ReturnFollower
	var toe := latch.to_local(follower.to_global(Vector3(-0.30,-0.75,0.34)))
	beam(latch,Vector3.ZERO, toe,0.11,steel)
	beam(latch,toe,toe+Vector3(-0.24,0,0),0.12,blued)
	pin(latch,Vector3.ZERO,0.09)
	pitch_cam = joint(view,"BackspacePitchCam",frame,driver_home + Vector3(0.02,0.01,-0.23))
	plate(pitch_cam, PackedVector2Array([Vector2(-0.20,0.16),Vector2(0,0.20),
		Vector2(0.23,0.11),Vector2(0.29,-0.15),Vector2(0.11,-0.35),Vector2(-0.14,-0.26)]),0.075,bronze)
	pin(pitch_cam, Vector3.ZERO,0.08)
	var selector: Node3D = view.parts.PitchSelector
	var sheath := joint(view,"BackspacePitchCable",frame,pitch_cam.position+Vector3(-0.81,-0.40,-0.05))
	var cable_route := [Vector3.ZERO,Vector3(-0.83,0,-0.79),Vector3(-1.38,0.37,-1.63),
		Vector3(-1.86,1.25,-3.75),Vector3(-2.99,1.75,-5.12),
		sheath.to_local(selector.global_position)+Vector3(1.35,-2.15,1.54),sheath.to_local(selector.global_position)]
	for i in range(cable_route.size()-1):
		beam(sheath,cable_route[i],cable_route[i+1],0.09,blued)
	pitch_wire = beam(sheath,Vector3.ZERO,Vector3.RIGHT,0.045,steel)
	index_arm = joint(view,"BackspaceIndexInterlock",frame,Vector3(18.63,7.72,-4.93))
	beam(index_arm,Vector3(-0.74,0,0),Vector3(1.32,0,0),0.075,steel)
	beam(index_arm,Vector3(1.32,0,0),Vector3(1.62,0.67,-0.15),0.11,blued)
	beam(index_arm,Vector3(-0.74,0,0),Vector3(-0.74,-0.49,-0.25),0.10,blued)
	keylever = joint(view,"BackspaceKeylever",frame,Vector3(12.95,5.25,2.18))
	beam(keylever,Vector3.ZERO,Vector3(0,0.30,5.66),0.13,steel)
	beam(keylever,Vector3(0,0.30,5.66),keylever.to_local(view.parts.BackspaceKey.global_position),0.14,steel)
	interposer = joint(view,"BackspaceInterposer",frame,Vector3(12.95,5.33,2.36))
	beam(interposer,Vector3.ZERO,Vector3(0.38,0.03,-1.78),0.12,blued)
	beam(interposer,Vector3(0.38,0.03,-1.78),toe + latch_home - interposer.position,0.075,steel)
	anchor_arm = joint(view,"BackspaceCableAnchor",view.parts.Carrier,Vector3(0.08,8.68,-0.05))
	beam(anchor_arm, Vector3.ZERO,Vector3(0.51,-0.39,-0.04),0.11,steel)
	pin(anchor_arm,Vector3.ZERO,0.095)
	shock_spring = coil(view.parts.Carrier)
	apply(view,{})

func apply(_view, pose: Dictionary) -> void:
	if not driver:
		return
	var throw := float(pose.get("backspace_bellcrank",0))
	var engagement := float(pose.get("backspace_pawl",0))
	var travel := float(pose.get("backspace_driver",0))
	var pitch_ten := int(pose.get("pitch",12)) == 10
	bell.rotation.z = -0.19 * throw
	latch.position = latch_home + Vector3.DOWN * 0.15 * throw
	latch.rotation.x = 0.08 * float(pose.get("backspace_latch",0))
	driver.position = driver_home + Vector3.UP * (0.25 if pitch_ten else 0.21) * travel
	driver.rotation.z = (-0.06 if pitch_ten else -0.02) + 0.16 * engagement
	pitch_cam.rotation.z = 0.58 if pitch_ten else 0.0
	index_arm.rotation.x = 0.38 * float(pose.get("backspace_index_inhibit",0))
	keylever.rotation.x = 0.064 * float(pose.get("backspace_keylever",0))
	interposer.position.z = 2.36 - 0.24 * float(pose.get("backspace_latch",0))
	anchor_arm.rotation.z = 0.07 * travel
	var hook := anchor_arm.position + anchor_arm.basis * Vector3(0.49,-0.35,0)
	span_spring(shock_spring,hook,anchor_arm.position+Vector3(1.27,-0.35,0))
	set_span(pitch_wire,Vector3.ZERO,pitch_wire.get_parent().to_local(pitch_cam.to_global(Vector3(-0.12,-0.22,0))))
	var top := links.to_local(bell.to_global(Vector3(-1.62,0,0)))
	var bottom := links.to_local(driver.to_global(Vector3(-0.04,-1.58,0)))
	for i in link_bars.size():
		var offset := Vector3.BACK * (-0.18 if i == 0 else 0.18)
		set_span(link_bars[i],bottom+offset,top+offset)
	span_spring(spring,links.to_local(driver.to_global(Vector3(-0.09,-0.44,-0.22))),top + Vector3.FORWARD * 0.14)

func focus() -> Vector3:
	return frame.to_global(drum.position + Vector3(0.1,0.24,-0.95)) if drum else Vector3.ZERO

func joint(view,id: String,parent: Node3D,at: Vector3) -> Node3D:
	var node := Node3D.new()
	node.name = id
	parent.add_child(node)
	node.position = at
	view.parts[id] = node
	return node

func surface(parent: Node3D, mesh: Mesh, material: Material) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.layers = MASK
	node.material_override = material
	parent.add_child(node)
	return node

func set_span(node: MeshInstance3D,a: Vector3,b: Vector3) -> void:
	node.position = (a+b)*0.5
	node.quaternion = Quaternion(Vector3.UP,(b-a).normalized())
	node.scale.y = a.distance_to(b)

func beam(parent: Node3D,a: Vector3,b: Vector3,width: float,material: Material) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = Vector3(width,1.0,width)
	var node := surface(parent,mesh,material)
	set_span(node,a,b)
	return node

func pin(parent: Node3D,at: Vector3,radius: float) -> void:
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = 0.32
	var node := surface(parent,mesh,bronze)
	node.position = at
	node.rotation.x = PI/2

func plate(parent: Node3D,outline: PackedVector2Array,depth: float,material: Material) -> void:
	var builder := SurfaceTool.new()
	builder.begin(Mesh.PRIMITIVE_TRIANGLES)
	var indices := Geometry2D.triangulate_polygon(outline)
	for side in [-1,1]:
		for i in indices.size():
			var j := indices[i if side > 0 else indices.size()-i-1]
			builder.add_vertex(Vector3(outline[j].x,outline[j].y,side*depth*0.5))
	for i in outline.size():
		var a := outline[i]
		var b := outline[(i+1)%outline.size()]
		for p in [Vector3(a.x,a.y,-depth/2),Vector3(b.x,b.y,-depth/2),Vector3(a.x,a.y,depth/2),
				Vector3(a.x,a.y,depth/2),Vector3(b.x,b.y,-depth/2),Vector3(b.x,b.y,depth/2)]:
			builder.add_vertex(p)
	builder.generate_normals()
	surface(parent,builder.commit(),material)

func coil(parent: Node3D) -> Node3D:
	var axis := Node3D.new()
	parent.add_child(axis)
	var builder := SurfaceTool.new()
	builder.begin(Mesh.PRIMITIVE_TRIANGLES)
	var previous := PackedVector3Array()
	for i in 57:
		var t := i/56.0
		var radial := Vector3(cos(TAU*7*t),0,sin(TAU*7*t))
		var point := radial*0.055 + Vector3.UP*t
		var section := PackedVector3Array([point+radial*0.013,point+Vector3.UP*0.013,
			point-radial*0.013,point-Vector3.UP*0.013])
		if i > 0:
			for j in 4:
				var k := (j+1)%4
				for vertex in [previous[j],section[j],previous[k],previous[k],section[j],section[k]]:
					builder.add_vertex(vertex)
		previous = section
	builder.generate_normals()
	surface(axis,builder.commit(),steel)
	return axis

func span_spring(axis: Node3D,a: Vector3,b: Vector3) -> void:
	axis.position = a
	axis.quaternion = Quaternion(Vector3.UP,(b-a).normalized())
	axis.scale.y = a.distance_to(b)




