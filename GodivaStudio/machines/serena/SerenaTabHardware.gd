extends RefCounted

# IBM service manual, rotary-backspace tabulation, figures 2–7. Fitted
# lever lengths and timing; the pawl release travel is specified as .020".
const Cycle := preload("res://machines/serena/SelectricCycle.gd")
var geometry := preload("res://machines/serena/SerenaBackspaceHardware.gd").new()
var trigger: Node3D
var latch: Node3D
var bar: Node3D
var bell: Node3D
var set_arm: Node3D
var tab_link: Node3D
var tab_link_rest: Vector3
var set_link: Node3D

func setup(view) -> void:
	var lever: Node3D = view.parts.TabLever
	var carrier: Node3D = view.parts.Carrier
	var rack: Node3D = view.parts.TabRack
	var frame := rack.get_parent_node_3d()
	var steel := geometry.steel
	var dark := geometry.blued
	var bronze := geometry.bronze
	for pair in [[steel, "#c5c9c4"], [dark, "#435361"], [bronze, "#bc965b"]]:
		pair[0].albedo_color = Color(pair[1])
		pair[0].metallic = 0.65
		pair[0].roughness = 0.38
	var unit: float = view.MM_PER_UNIT / 10.0
	for i in 157:
		var blade: Node3D = view.parts["TabBlade%03d" % i]
		blade.position.x = Cycle.tab_blade_x((i-78)*10) * unit
		view.rest["TabBlade%03d" % i] = blade.transform
	var home := carrier.position
	carrier.position.x = 0
	# Align the operative pawl tip to the set blade with the lever thrown.
	var common: Node3D = view.parts.TabBlade078
	view.rotate_part("TabBlade078", Vector3.RIGHT, 32)
	view.rotate_part("TabLever", Vector3.RIGHT, -12)
	var tip := lever.to_local(common.to_global(Vector3(0,0.36,0.13)))
	tip.x += 8.0 * unit - 0.07
	var nose := geometry.joint(view,"TabLeverPawl",lever,tip)
	geometry.beam(nose,Vector3.ZERO,Vector3(0,-0.15,-0.27),0.12,bronze)
	geometry.beam(lever,Vector3(0,-0.78,0.92),tip+Vector3(0,-0.15,-0.27),0.14,steel)
	view.rotate_part("TabLever", Vector3.RIGHT, 0)
	view.rotate_part("TabBlade078", Vector3.RIGHT, 0)
	# Open slot surrounds the stud. Both side rails are on the moving plate.
	var slot := Vector3(0,0.18,0.08)
	for offset in [-0.12,0.12]:
		geometry.beam(lever,slot+Vector3(-0.14,offset,0),slot+Vector3(0.44,offset,0),0.07,steel)
	for edge in [-0.14,0.44]:
		geometry.beam(lever,slot+Vector3(edge,-0.12,0),slot+Vector3(edge,0.12,0),0.07,steel)
	var stud := geometry.joint(view,"TabMountStud",carrier,carrier.to_local(lever.to_global(slot)))
	geometry.pin(stud,Vector3.ZERO,0.085)
	var pivot := carrier.to_local(lever.global_position)
	trigger = geometry.joint(view,"TabTrigger",carrier,pivot+Vector3(0,0.13,-0.40))
	geometry.beam(trigger,Vector3.ZERO,Vector3(0,-0.36,0.42),0.14,dark)
	latch = geometry.joint(view,"TabLatch",carrier,pivot+Vector3(0.42,-0.37,-0.15))
	geometry.beam(latch,Vector3.ZERO,Vector3(-0.43,0.16,0.15),0.12,bronze)
	var axle := frame.to_local(trigger.global_position)
	axle.x = 0
	bar = geometry.joint(view,"TabTorqueBar",frame,axle)
	geometry.beam(bar,Vector3(-17.0,0,0),Vector3(17.0,0,0),0.15,dark)
	geometry.beam(bar,Vector3(-16.0,0,0),Vector3(-16.0,-0.52,0.26),0.16,steel)
	var key: Node3D = view.parts.TabKey
	var key_at := frame.to_local(key.global_position)
	# Both keyboard links run between the key well and the underside of the deck.
	bell = geometry.joint(view,"TabBellcrank",frame,Vector3(key_at.x-0.72,6.1,6.2))
	geometry.beam(bell,Vector3.ZERO,Vector3(0,0.10,key_at.z-0.6-6.2),0.18,steel)
	tab_link = geometry.joint(view,"TabLink",frame,axle+Vector3(-16,-0.52,0.26))
	tab_link_rest = tab_link.position
	run(tab_link,[Vector3(-16,9.0,3.35),Vector3(-16,6.3,3.6),bell.position],0.12,steel)
	var set_cap: Node3D = view.parts.TabRocker
	var rocker_at := frame.to_local(set_cap.global_position)
	var rack_end := frame.to_local(rack.global_position) + Vector3(-17.0,0,0)
	set_arm = geometry.joint(view,"TabSetClearArm",frame,rack_end+Vector3(0,-0.55,0))
	geometry.beam(set_arm,Vector3.ZERO,Vector3(0,0.55,0),0.16,steel)
	set_link = geometry.joint(view,"TabSetClearLink",frame,set_arm.position)
	run(set_link,[Vector3(-16.6,6.3,4.6),Vector3(rocker_at.x,5.9,10.0),Vector3(rocker_at.x,6.2,11.0)],0.12,dark)
	var bracket := geometry.joint(view,"TabSetClearBracket",carrier,carrier.to_local(common.global_position))
	geometry.beam(bracket,Vector3(-0.42,-0.62,0.65),Vector3(0,-0.47,0.30),0.14,steel)
	geometry.beam(bracket,Vector3(0,-0.47,0.30),Vector3(0,-0.28,0.21),0.14,bronze)
	carrier.position = home
	for joint in [nose,lever,stud,trigger,latch,bar,bell,tab_link,set_arm,set_link,bracket]:
		for surface in joint.find_children("*","MeshInstance3D",true,false):
			surface.layers = 1 | (1 << 5)

func run(joint: Node3D, points: Array, width: float, material: Material) -> void:
	var from := Vector3.ZERO
	for point in points:
		var to: Vector3 = point - joint.position
		geometry.beam(joint,from,to,width,material)
		from = to

func apply(view, pose: Dictionary) -> void:
	var engaged := float(pose.get("tab_lever",0.0))
	view.rotate_part("TabLever",Vector3.RIGHT,-12.0*engaged)
	var lever: Node3D = view.parts.TabLever
	lever.position.x += float(pose.get("tab_lever_slide",0.0))*view.MM_PER_UNIT/10.0
	var key := float(pose.get("tab_key",0.0))
	trigger.rotation.x = -0.22*key
	bell.rotation.x = 0.08*key
	tab_link.position = tab_link_rest + Vector3(0,0.06,0.11)*key
	bar.rotation.x = -0.22*key
	latch.rotation.z = 0.32*float(pose.get("tab_latch",0.0))
	var rocker := float(pose.get("tab_set_key",0.0))-float(pose.get("tab_clear_key",0.0))
	set_arm.rotation.x = 0.18*rocker
	set_link.rotation.x = 0.035*rocker
