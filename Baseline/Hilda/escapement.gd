extends SceneTree
## Verifies the loaded GLB and key/space geometry at five points in one tooth.
var failures := 0

func _initialize():
	call_deferred("run")

func check(ok: bool, description: String):
	if not ok:
		failures += 1
		push_error(description)

func run():
	if OS.get_environment("HILDA_QA") != "isolated":
		quit(2)
		return
	change_scene_to_file("res://machines/hilda/HildaDesk.tscn")
	await process_frame
	await process_frame
	var desk = current_scene
	var rig = desk.machine
	var writer = desk.writer
	writer.reset()
	writer.data.mechanical = false
	desk.browse(-1)
	rig.set_process(false)
	rig.set_linkage_view()
	var car: Node3D = rig.pivots[&"HildaCarriage"]
	var wheel: Node3D = rig.pivots[&"HildaEscapeWheel"]
	var bail: Node3D = rig.pivots[&"HildaUniversalBar"]
	var rack: Node3D = rig.pivots[&"HildaCarriageRack"]
	var band: Node3D = rig.pivots[&"HildaDrawband"]
	check(rack.get_parent() == car, "Rack must ride with carriage")
	for label in ["H","Space"]:
		var x := car.position.x
		var w := wheel.transform.basis
		var b := band.scale.x
		var count: int = writer.data.events.size()
		rig._pose(label,0.82,pow(0.82,1.5),"Black")
		check(not bail.transform.is_equal_approx(rig.rest[&"HildaUniversalBar"]), "Pretrip engages universal bar for "+label)
		rig._pose(label,0.0,0.0,"Black")
		check(bail.transform.is_equal_approx(rig.rest[&"HildaUniversalBar"]) and is_equal_approx(x,car.position.x), "Pretrip reverses without carriage travel")
		desk.type_character("h" if label == "H" else " ")
		var duration: float = clampf(rig.queue[0].event.motion_duration,0.055,0.20)
		rig._advance_action(duration*0.42)
		check(is_equal_approx(car.position.x,x),"Carriage stays loaded before trip")
		rig._advance_action(duration*0.20)
		check(absf(car.position.x-x+rig.COLUMN_PITCH*0.5)<0.00001 and rig.escape_phase=="Receiving dog","Half tooth on receiving dog")
		rig._advance_action(duration*0.08)
		check(absf(car.position.x-x+rig.COLUMN_PITCH*0.5)<0.00001,"Receiving dog holds the half tooth")
		rig._advance_action(duration*0.30+0.001)
		rig._advance_action(1.0)
		check(absf(car.position.x-x+rig.COLUMN_PITCH)<0.00001 and rig.escape_phase=="Holding dog","Next tooth caught once")
		check(absf(w.get_rotation_quaternion().angle_to(wheel.basis.get_rotation_quaternion())-TAU/20)<0.0001,"Pinion rotates one tooth")
		check(band.scale.x<b,"Tensioned band winds onto the drum")
		check(writer.data.events.size()==count+(1 if label=="H" else 0),"Only printing stroke leaves an impression")
		check(wheel.get_child(0).material_overlay!=null,"Trace includes common wheel for "+label)
	var start: float = writer.data.col
	var initial := car.position.x
	var length := band.scale.x
	var drum: Node3D = rig.pivots.HildaDrawDrum
	var orientation := drum.basis
	writer.data.col += 8
	rig.carriage_motion("tab",start,writer.data.half,writer.data.platen_half)
	rig._advance_action(.04)
	check(is_equal_approx(initial,car.position.x),"Tab operates before releasing carriage")
	rig._advance_action(.025)
	check(car.position.x < initial and car.position.x > initial-8.*rig.COLUMN_PITCH,"Partial tab")
	rig._advance_action(1.)
	check(absf(car.position.x-initial+8.*rig.COLUMN_PITCH)<.00001,"Tab stop arrests carriage")
	check(absf((length-band.scale.x)*rig.Drive.SPAN-8.*rig.COLUMN_PITCH)<.00001,"Band takes up carriage travel")
	check(absf(orientation.get_rotation_quaternion().angle_to(drum.basis.get_rotation_quaternion())*rig.Drive.RADIUS-8.*rig.COLUMN_PITCH)<.00001,"No slip on drum")
	writer.data.col = int(start)
	rig.carriage_motion("return",start+8.,writer.data.half,writer.data.platen_half)
	var seconds: float = rig.queue[0].event.motion_duration
	rig._advance_action(seconds*.86)
	check(absf(car.position.x-initial-rig.COLUMN_PITCH*rig.Transfer.RACK_PLAY)<.00001,"Rack crosses backlash")
	check(wheel.basis.is_equal_approx(rig.rest.HildaEscapeWheel.basis.rotated(Vector3.FORWARD,deg_to_rad(9.38)-start*TAU/20.)),"Wheel remains seated")
	rig._advance_action(1.)
	check(is_equal_approx(length,band.scale.x) and orientation.is_equal_approx(drum.basis),"Return restores winding")
	if failures==0: print("HILDA_ESCAPEMENT_OK")
	quit(1 if failures else 0)
