extends RefCounted

# IBM service manual PDF pp. 99–101, figures 1–3. The print-to-space
# interlock shown here is the pivoting-interposer version of figure 3.
# Stations and throws are fitted to the reconstructed chassis.
const SERVICE_LAYER := 12
const SURFACES := 1 | (1 << 5) | (1 << (SERVICE_LAYER - 1))
var geometry := preload("res://machines/serena/SerenaBackspaceHardware.gd").new()
var shared_cam: Node3D
var shared_follower: Node3D
var pivot: Node3D
var cap_on_pivot: Transform3D
var space_cap: Node3D
var pawl: Node3D
var interposer: Node3D
var latch: Node3D
var lever: Node3D
var blocker: Node3D
var interposer_home: Vector3
var latch_home: Vector3

func setup(view) -> void:
	var follower: Node3D = view.parts.get("ReturnFollower")
	if not follower:
		return
	var frame := follower.get_parent_node_3d()
	var trigger: Node3D = view.parts.EscapeTrigger
	var filter_cam: Node3D = view.parts.EscapeCam
	var key: Node3D = view.parts.SpaceKey
	var steel := geometry.steel
	var dark := geometry.blued
	for pair in [[steel, "#b8c1c3"], [dark, "#556976"], [geometry.bronze, "#bd9a66"]]:
		pair[0].albedo_color = Color(pair[1])
		pair[0].metallic = 0.65
		pair[0].roughness = 0.36
		pair[0].cull_mode = BaseMaterial3D.CULL_DISABLED
	var cap := frame.to_local(key.global_position)
	var cam_center := frame.to_local(filter_cam.global_position)
	var toe := frame.to_local(follower.to_global(Vector3(-0.30,-0.75,0.34)))
	var trigger_tip := frame.to_local(trigger.to_global(Vector3(0,-0.36,0.10)))
	var lane := cam_center.x - 0.65
	var operative: Node3D = view.parts.OperationalShaft
	var axle_center := frame.to_local(operative.global_position)
	axle_center.x = toe.x-0.63
	shared_cam = geometry.joint(view,"SpaceBackspaceCam",frame,axle_center)
	var contour := PackedVector2Array()
	for i in 64:
		var a := TAU*i/64.0
		contour.append(Vector2.from_angle(a)*(0.75+0.17*cos(2*a)))
	var disc := Node3D.new()
	shared_cam.add_child(disc)
	disc.rotation.y = PI/2
	geometry.plate(disc,contour,0.26,dark)
	shaft(shared_cam,Vector3.ZERO,0.43,0.29)
	var fulcrum := frame.to_local(follower.global_position)
	fulcrum.x = axle_center.x
	shared_follower = geometry.joint(view,"SpaceBackspaceFollower",frame,fulcrum)
	var roller := axle_center + Vector3(0,0.16,-0.97)-fulcrum
	geometry.beam(shared_follower,Vector3.ZERO,roller,0.19,steel)
	shaft(shared_follower,roller,0.36,0.22)
	var bell_toe := toe-fulcrum
	geometry.beam(shared_follower,roller,bell_toe,0.16,steel)
	shaft(shared_follower,bell_toe,0.49,0.10)
	pivot = geometry.joint(view, "SpacePivotShaft", frame, cap + Vector3(0,-0.75,-1.65))
	space_cap = key
	cap_on_pivot = pivot.global_transform.affine_inverse() * key.global_transform
	shaft(pivot, Vector3.ZERO, lane * 2, 0.11)
	for x in [-6.9,6.9]:
		geometry.beam(pivot, Vector3(x,0,0), Vector3(x,0.6,1.65), 0.16, dark)
	var keylever := geometry.joint(view, "SpaceKeylever", pivot, Vector3(lane,0,0))
	var nose := Vector3(0,-0.28,-2.38)
	geometry.beam(keylever, Vector3.ZERO, nose, 0.18, steel)
	pawl = geometry.joint(view, "SpaceKeyleverPawl", keylever, nose)
	geometry.beam(pawl, Vector3.ZERO, Vector3(0,-0.58,-0.24), 0.14, dark)
	shaft(pawl, Vector3.ZERO, 0.28, 0.10)
	interposer_home = frame.to_local(pawl.to_global(Vector3(0,-0.62,-0.23)))
	interposer = geometry.joint(view, "SpaceInterposer", frame, interposer_home)
	var lug := Vector3(lane, cam_center.y-0.77, cam_center.z+0.36) - interposer_home
	geometry.beam(interposer, Vector3.ZERO, lug, 0.16, steel)
	geometry.beam(interposer, lug, lug + Vector3(0,0.37,0), 0.18, dark)
	latch_home = toe + Vector3(-0.13,-0.16,0.32)
	latch = geometry.joint(view, "SpaceLatch", frame, latch_home)
	geometry.beam(interposer,lug,latch_home-interposer_home,0.10,steel)
	geometry.beam(latch,Vector3.ZERO,Vector3(0,0,-0.27),0.15,dark)
	geometry.beam(latch,Vector3.ZERO,Vector3(0,-0.68,0.12),0.16,steel)
	var heel := latch_home + Vector3(0,-0.68,0.12)
	lever = geometry.joint(view,"SpaceLatchLever",frame,heel+Vector3(0,0,0.71))
	shaft(lever,Vector3.ZERO,0.5,0.12)
	geometry.beam(lever,heel-lever.position,Vector3.ZERO,0.18,dark)
	var screw := trigger_tip - lever.position - Vector3.UP*0.20
	geometry.beam(lever,Vector3.ZERO,screw,0.15,steel)
	var adjuster := geometry.joint(view,"SpaceAdjustingScrew",lever,screw)
	geometry.beam(adjuster,Vector3.DOWN*0.14,Vector3.UP*0.20,0.12,geometry.bronze)
	var cam := geometry.joint(view,"SpaceInterlockCam",filter_cam,Vector3(-0.35,0,0))
	var outline := PackedVector2Array()
	for i in 48:
		var angle := TAU*i/48.0
		outline.append(Vector2.from_angle(angle)*(0.51+0.12*cos(2.0*angle)))
	var profile := Node3D.new()
	cam.add_child(profile)
	profile.rotation.y = PI/2.0
	geometry.plate(profile,outline,0.17,dark)
	blocker = geometry.joint(view,"SpaceInterlockInterposer",frame,cam_center+Vector3(-0.62,-0.71,0.02))
	shaft(blocker,Vector3.ZERO,0.39,0.10)
	geometry.beam(blocker,Vector3.ZERO,Vector3(0.18,0.26,-0.17),0.12,steel)
	geometry.beam(blocker,Vector3.ZERO,Vector3(0,-0.22,0.38),0.14,dark)
	for root in [pivot,interposer,latch,lever,cam,blocker]:
		for mesh in root.find_children("*","MeshInstance3D",true,false):
			mesh.layers = SURFACES
	for root in [shared_cam,shared_follower]:
		for mesh in root.find_children("*","MeshInstance3D",true,false):
			mesh.layers = SURFACES | (1 << 10)
	for id in ["SpaceKey","EscapeTrigger","EscapeTorque","EscapeCam","ReturnEscapementPawl","EscapeRack"]:
		view.include_in_inspection(view.parts.get(id),SERVICE_LAYER)
	apply(view,{})

func shaft(parent: Node3D, at: Vector3, length: float, radius: float) -> void:
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = length
	var axle := geometry.surface(parent,mesh,geometry.bronze)
	axle.position = at
	axle.rotation.z = PI/2.0

func apply(_view, pose: Dictionary) -> void:
	if not pivot:
		return
	var key := maxf(float(pose.get("space_key",0)), float(pose.get("model_keys", {}).get("space", 0)))
	var drive := float(pose.get("space_drive",0))
	var phase := maxf(float(pose.get("space_cam",0)),float(pose.get("backspace_cam",0)))
	shared_cam.rotation.x = PI*phase
	shared_follower.rotation.x = 0.18*(1.0-cos(TAU*phase))
	pivot.rotation.x = 0.26*key
	space_cap.global_transform = pivot.global_transform * cap_on_pivot
	pawl.rotation.x = -0.33*key
	interposer.position = interposer_home + Vector3.FORWARD*0.31*float(pose.get("space_interposer",0))
	latch.position = latch_home + Vector3.FORWARD*0.30*float(pose.get("space_latch",0)) + Vector3.DOWN*0.18*drive
	lever.rotation.x = -0.24*drive
	blocker.rotation.x = -0.67*float(pose.get("space_blocked",0))

func focus() -> Vector3:
	return lever.global_position if lever else Vector3.ZERO


