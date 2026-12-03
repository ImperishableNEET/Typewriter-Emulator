extends RefCounted

const LEADER := "Ribbon leader"
const STATIONS := ["Left spool", "Left guide", "Ribbon vibrator", "Right guide", "Right spool"]
# Resting centerline of the cloth at the two spool tangents, reversing eyes and vibrator.
const POINTS := [Vector3(-0.98,0.86,-0.707),Vector3(-0.71,0.94,-0.67),
	Vector3(0,1.035,-0.91),Vector3(0.71,0.94,-0.67),Vector3(0.98,0.86,-0.707)]
var rig
var strip := MeshInstance3D.new()
var tip := MeshInstance3D.new()
var bands:Array[StandardMaterial3D] = []
var held := false
var pointer_point := Vector3.ZERO
var candidate := -1

func setup(machine):
	rig = weakref(machine)
	var m = rig.get_ref()
	m.model.add_child(strip)
	m.model.add_child(tip)
	var tip_mesh := BoxMesh.new()
	tip_mesh.size = Vector3(0.095,0.070,0.046)
	tip.mesh = tip_mesh
	var binding := StandardMaterial3D.new()
	binding.albedo_color = Color("#bda36e")
	binding.metallic = 0.68
	tip.material_override = binding
	m.control_meshes[LEADER] = [tip]
	for color in [Color("#802835"),Color("#262027")]:
		var material := StandardMaterial3D.new()
		material.albedo_color = color
		material.cull_mode = BaseMaterial3D.CULL_DISABLED
		bands.append(material)
	for side in ["Left","Right"]:
		var label:String = side + " reverse"
		var guides:Array = []
		for mesh in m.control_meshes[label].duplicate():
			if str(mesh.name).begins_with("Reverse guide post"):
				guides.append(mesh)
				m.control_meshes[label].erase(mesh)
		m.control_meshes[side+" guide"] = guides

func stage() -> int:
	var data:Dictionary = rig.get_ref().writer.data
	return int(data.get("ribbon_route",4 if data.get("ribbon_threaded",true) else 0))

func station(index:int) -> int:
	return 4-index if rig.get_ref().writer.data.get("ribbon_from_right",false) else index

func seat(label:String, fitted:bool):
	var data:Dictionary = rig.get_ref().writer.data
	var key := "spool_"+label.get_slice(" ",0)
	if fitted == data.get(key,true): return
	data[key] = fitted
	if not fitted:
		data.ribbon_from_right = label=="Left spool"
		data.ribbon_route = 0
		data.ribbon_threaded = false

func point(index:int) -> Vector3:
	var idx := station(index)
	if idx == 0 or idx == 4:
		var m = rig.get_ref()
		var spool:Dictionary = m.ribbon_parts[STATIONS[idx]]
		return POINTS[idx] + (spool.part.position - spool.home)
	return POINTS[idx]

func parked_tip() -> Vector3:
	var here := point(stage())
	var direction := -1.0 if station(0)==4 else 1.0
	if stage()==4:
		return here + Vector3(direction * 0.075,0.127,0.045)
	return here + Vector3(direction * 0.072,0.07,0.115)

func installed() -> bool:
	var m = rig.get_ref()
	var d: Dictionary = m.writer.data
	return stage() == 4 and d.get("spool_Left",true) and d.get("spool_Right",true) and d.get("ribbon_threaded",true) and not held

func draw():
	var m = rig.get_ref()
	var count := stage()
	var finished := installed()
	for run in m.ribbon_runs:
		run.web.visible = finished
	tip.position = pointer_point if held else parked_tip()
	strip.visible = not finished
	if finished: return
	var points := PackedVector3Array()
	for i in range(count+1):
		var slot := station(i)
		if i>0 and (slot==2 or station(i-1)==2):
			var on_left := slot==1 or station(i-1)==1
			var side := -1.0 if on_left else 1.0
			var bends := PackedVector3Array([Vector3(side*0.473,0.998,-0.77),
				Vector3(side*0.237,1.028,-0.873),Vector3(side*0.1,1.035,-0.91)])
			if station(i-1)==2: bends.reverse()
			points.append_array(bends)
		points.append(point(i))
	points.append(tip.position)
	var cloth := ImmediateMesh.new()
	for band in range(2):
		cloth.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP,bands[band])
		for p in points:
			cloth.surface_add_vertex(p+Vector3.UP*(band-1)*0.061)
			cloth.surface_add_vertex(p+Vector3.UP*band*0.061)
		cloth.surface_end()
	strip.mesh = cloth

func begin():
	held=true
	pointer_point=parked_tip()
	candidate=-1
	draw()

func drag(pointer:Vector2):
	var m = rig.get_ref()
	var coords:Vector2 = pointer * Vector2(m.view.size) / m.size
	var ray:Vector3 = m.camera.project_ray_normal(coords)
	var origin:Vector3 = m.camera.project_ray_origin(coords)
	var plane := Plane(-m.camera.global_basis.z, m.model.to_global(parked_tip()))
	var hit = plane.intersects_ray(origin,ray)
	if hit != null: pointer_point=m.model.to_local(hit)
	tip.hide()
	var picked:String = m._pick(pointer,true).get("label","")
	tip.show()
	candidate=-1
	for index in [stage()+1,stage()-1]:
		if index<0 or index>4: continue
		var label:String = STATIONS[station(index)]
		if label.ends_with("spool") and not m.writer.data.get("spool_"+label.get_slice(" ",0),true): continue
		if not m.writer.data.get("spool_"+STATIONS[station(0)].get_slice(" ",0),true): continue
		if picked==label or (label.ends_with("guide") and picked==label.replace("guide","reverse")):
			candidate=index
			pointer_point=point(index)
			break
	draw()

func finish(cancel:bool):
	if not held: return
	held=false
	var m = rig.get_ref()
	if not cancel and candidate>=0:
		m.writer.data.ribbon_route = candidate
		m.writer.data.ribbon_threaded = candidate==4
		m.carriage_controls_changed.emit()
	candidate=-1
	draw()
