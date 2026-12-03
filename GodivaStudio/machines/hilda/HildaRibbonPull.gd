extends RefCounted

const Slack = preload("res://machines/RibbonSlack.gd")
const SPAN_ANCHORS := [
	Vector3(-.98,.859,-.707),Vector3(-.71,.934,-.67),Vector3(-.10,1.033,-.91),
	Vector3(.10,1.033,-.91),Vector3(.71,.934,-.67),Vector3(.98,.859,-.707),
]
const PRINT_SPAN := 2
const SAMPLES_PER_SECTION := 6

var host: WeakRef
var spans := [Slack.new(),Slack.new(),Slack.new(),Slack.new(),Slack.new()]
var signature := []
var active_span := -1
var picked_u := 0.
var span_length := 0.
var grab_depth := 0.
var grab_axis := Vector3.ZERO
var last_pose := []
var lift := 0.
var windings := Vector2.ZERO

func setup(rig):
	host = weakref(rig)
	rig.writer.ribbon_advanced.connect(advance)
	rig.writer.ribbon_state_restored.connect(restore_slack)
	for run in rig.ribbon_runs:
		var web: MeshInstance3D = run.web
		var to_model: Transform3D = rig.model.global_transform.affine_inverse()*web.global_transform
		var source: Dictionary = {}
		for vertex in web.mesh.get_faces():
			var p := to_model*vertex
			var key := roundi(absf(p.x)*10000.)
			if not source.has(key): source[key] = [p,p]
			elif source[key][0].y > p.y: source[key][0] = p
			elif source[key][1].y < p.y: source[key][1] = p
		var keys := source.keys()
		keys.sort()
		var stations := []
		for key in keys: stations.append(source[key])
		run.from_model = to_model.affine_inverse()
		run.samples = _samples(stations)
	draw(true)
	restore_slack()

func _samples(stations: Array) -> Array:
	var samples := []
	for i in range(1,stations.size()):
		var a: Vector3 = stations[i-1][0]
		var b: Vector3 = stations[i][0]
		for j in SAMPLES_PER_SECTION:
			var f := float(j)/SAMPLES_PER_SECTION
			samples.append([a.lerp(b,f),stations[i-1][1].lerp(stations[i][1],f)])
	samples.append(stations[-1])
	return samples

func span_at(p: Vector3) -> int:
	for index in spans.size():
		if p.x > SPAN_ANCHORS[index].x and p.x < SPAN_ANCHORS[index+1].x: return index
	return -1

func coordinate(span: int, p: Vector3) -> float:
	return inverse_lerp(SPAN_ANCHORS[span].x,SPAN_ANCHORS[span+1].x,p.x)

func contact_shift_mm() -> float:
	return spans[PRINT_SPAN].offset_at(.5).y*100.

func posed(point: Vector3) -> Vector3:
	var x := absf(point.x)
	point.y += (1.-smoothstep(.10,.47,x))*lift
	point.z -= (windings.x if point.x < 0. else windings.y)*smoothstep(.72,.98,x)
	var span := span_at(point)
	if span >= 0:
		point += spans[span].offset_at(coordinate(span,point))
	return point

func draw(force := false):
	var rig = host.get_ref()
	var pose := [lift,windings]
	for span in spans:
		for step in range(1,8):
			pose.append(span.offset_at(step/8.))
	if not force and pose == last_pose: return
	last_pose = pose
	for run in rig.ribbon_runs:
		var output := SurfaceTool.new()
		output.begin(Mesh.PRIMITIVE_TRIANGLES)
		var samples: Array = run.samples
		for i in range(1,samples.size()):
			for raw: Vector3 in [samples[i-1][0],samples[i][0],samples[i][1],samples[i-1][0],samples[i][1],samples[i-1][1]]:
				output.set_uv(Vector2(.5+raw.x*.5,0.))
				output.add_vertex(run.from_model*posed(raw))
		output.generate_normals()
		run.web.mesh = output.commit()
		run.surface = run.web.mesh.surface_get_arrays(0)

func sync_route():
	var next := route_signature()
	if next != signature:
		clear()
		persist_slack()
	signature = next

func route_signature() -> Array:
	var rig = host.get_ref()
	var data: Dictionary = rig.writer.data
	return [rig.ribbon_route.stage(),data.get("spool_Left",true),data.get("spool_Right",true)]

func restore_slack():
	var rig = host.get_ref()
	active_span = -1
	signature = route_signature()
	Slack.unpack(spans,rig.writer.data.get("ribbon_slack",{}))
	draw()

func persist_slack():
	host.get_ref().writer.store_ribbon_slack(Slack.pack(spans))

func clear():
	for span in spans: span.clear()
	active_span = -1

func advance(travel: float):
	var remaining := absf(travel)*Slack.MANUAL_MM_PER_UNIT*.01
	var direction := signf(travel)
	var changed := false
	# The take-up reel collects the nearest loose span before pulling the next.
	for i in spans.size():
		if is_zero_approx(remaining): break
		var index := spans.size()-1-i if direction > 0. else i
		var slack = spans[index]
		if not slack.active(): continue
		var consumed := minf(remaining,slack.excess)
		slack.advance(remaining*direction)
		remaining -= consumed
		changed = true
	if changed: persist_slack()

func pick(origin: Vector3, direction: Vector3, maximum: float) -> Dictionary:
	var rig = host.get_ref()
	if rig.cover_depth < .58 or not rig.ribbon_route.installed(): return {}
	var best := {}
	for run in rig.ribbon_runs:
		var web: MeshInstance3D = run.web
		if not web.is_visible_in_tree() or (web.layers & rig.camera.cull_mask) == 0: continue
		var inverse := web.global_transform.affine_inverse()
		var local_origin := inverse*origin
		var local_direction := inverse.basis*direction
		if web.get_aabb().intersects_ray(local_origin,local_direction) == null: continue
		var vertices: PackedVector3Array = run.surface[Mesh.ARRAY_VERTEX]
		var uv: PackedVector2Array = run.surface[Mesh.ARRAY_TEX_UV]
		for i in range(0,vertices.size(),3):
			var local = Geometry3D.ray_intersects_triangle(local_origin,local_direction,vertices[i],vertices[i+1],vertices[i+2])
			if local == null: continue
			var point := web.to_global(local)
			var distance := origin.distance_squared_to(point)
			if distance >= maximum: continue
			maximum = distance
			var w := Geometry3D.get_triangle_barycentric_coords(local,vertices[i],vertices[i+1],vertices[i+2])
			var x := 2.*(uv[i].x*w.x+uv[i+1].x*w.y+uv[i+2].x*w.z)-1.
			var material := Vector3(x,0.,0.)
			var span := span_at(material)
			best = {"point":point,"span":span,"u":coordinate(span,material)} if span >= 0 else {}
	return best

func begin(picked: Dictionary):
	var rig = host.get_ref()
	active_span = picked.span
	picked_u = picked.u
	grab_depth = -rig.camera.to_local(picked.point).z
	var first: Vector3 = SPAN_ANCHORS[active_span]
	var end: Vector3 = SPAN_ANCHORS[active_span+1]
	grab_axis = first.direction_to(end)
	span_length = first.distance_to(end)

func drag(start: Vector2, pointer: Vector2):
	if active_span < 0: return
	if not spans[active_span].held:
		spans[active_span].begin(picked_u,span_length)
	var rig = host.get_ref()
	var camera: Camera3D = rig.camera
	var scale: Vector2 = Vector2(rig.view.size)/rig.size.max(Vector2.ONE)
	var delta := camera.project_position(pointer*scale,grab_depth)-camera.project_position(start*scale,grab_depth)
	var pull: Vector3 = rig.model.global_basis.inverse()*delta
	pull = pull.slide(grab_axis)
	pull.y = maxf(-.045,pull.y)
	pull.z = clampf(pull.z,-.13,.24)
	spans[active_span].drag(pull)
	draw()

func finish(cancelled: bool):
	if active_span < 0: return
	spans[active_span].finish(cancelled)
	active_span = -1
	draw()
	persist_slack()

func tick(dt: float):
	for span in spans: span.tick(dt)
	draw()
