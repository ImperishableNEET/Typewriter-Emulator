extends RefCounted
## Each exposed run shares its guide points, width and material with the
## working ribbon drive. Offsets are stored in centimetres in the run's frame.
signal state_changed

const Slack := preload("res://machines/RibbonSlack.gd")
const SLICES := 16
const FILM_STEP := TAU / 18. * 2.625 * .32
const TAPE_STEP := TAU / 12. * .29
var view
var spans := {}
var medium := ""
var index := -1
var start := Vector3.ZERO
var previous := Vector2(INF,INF)
var replaying := false
var unbound_state := {}

func setup(host):
	view = host

func add(kind: String, run: int, node: MeshInstance3D):
	var id := "%s_span_%d" % [kind,run]
	spans[id] = {"medium":kind,"run":run,"node":node,"slack":Slack.new(Slack.FILM if kind == "ribbon" else Slack.LIFT_OFF),"flat":node.mesh}
	view.pointer.add_target(id,node,true)

func runs(kind: String) -> Array:
	var result := []
	for i in 5:
		var entry: Dictionary = spans.get(id_for(kind,i),{})
		if entry.is_empty(): return []
		result.append(entry.slack)
	return result

func snapshot() -> Dictionary:
	var state := {}
	for kind in ["ribbon","tape"]:
		var solvers := runs(kind)
		var packed: Dictionary = Slack.pack(solvers) if not solvers.is_empty() else unbound_state.get(kind,{})
		if not packed.is_empty() and installed(kind): state[kind] = packed
	return state

static func valid_snapshot(value: Variant) -> bool:
	if not value is Dictionary: return false
	for kind in value:
		if kind not in ["ribbon","tape"] or not Slack.valid_pack(value[kind],5): return false
	return true

func restore(state: Dictionary, film_position: float, tape_position: float):
	medium = ""
	index = -1
	replaying = false
	previous = Vector2(film_position*FILM_STEP,tape_position*TAPE_STEP)
	unbound_state = state.duplicate(true)
	for kind in ["ribbon","tape"]:
		var solvers := runs(kind)
		if not solvers.is_empty(): Slack.unpack(solvers,state.get(kind,{}))

func available(id: String) -> bool:
	if not spans.has(id) or replaying: return false
	var entry: Dictionary = spans[id]
	var service = view.service
	return entry.node.visible and service.cover_open and service.cover_position >= .8 and service.load_mode.is_empty() and installed(entry.medium)

func installed(kind: String) -> bool:
	var service = view.service
	if service.threaded[kind] != 5: return false
	if kind == "ribbon": return not service.away.has("cassette")
	return not service.away.has("supply") and not service.away.has("takeup")

func id_for(kind: String, run: int) -> String:
	return "%s_span_%d" % [kind,run]

func begin(id: String, point: Vector3):
	if not available(id): return
	var entry: Dictionary = spans[id]
	medium = entry.medium
	index = entry.run
	start = point
	var node: MeshInstance3D = entry.node
	var u := 0.
	var nearest := INF
	for i in SLICES:
		var a := float(i)/SLICES
		var b := float(i+1)/SLICES
		var p := node.to_global(local_point(entry,a))
		var q := node.to_global(local_point(entry,b))
		var step := q-p
		var fraction := clampf((point-p).dot(step)/maxf(.00001,step.length_squared()),0.,1.)
		var distance := point.distance_squared_to(p+step*fraction)
		if distance < nearest:
			nearest = distance
			u = lerpf(a,b,fraction)
	entry.slack.begin(u,node.global_basis.x.length())

func drag(pixel: Vector2):
	if medium.is_empty(): return
	var id := id_for(medium,index)
	if not available(id):
		finish(true)
		return
	var camera: Camera3D = view.camera
	var at: Vector2 = view.pointer.viewport_point(pixel)
	var hit = Plane(camera.global_basis.z,start).intersects_ray(camera.project_ray_origin(at),preload("res://machines/ReadingLens.gd").screen_ray(camera,at))
	if hit == null: return
	var entry: Dictionary = spans[id]
	var node: MeshInstance3D = entry.node
	var axes := node.global_basis.orthonormalized()
	var motion: Vector3 = axes.inverse()*(hit-start)
	# Only movement across the strip draws more stock between the guides.
	motion.x = 0.
	entry.slack.drag(motion)
	update_shape(entry)

func finish(cancelled: bool):
	if medium.is_empty(): return
	var entry: Dictionary = spans[id_for(medium,index)]
	entry.slack.finish(cancelled)
	update_shape(entry)
	medium = ""
	index = -1
	state_changed.emit()

func impact_offset(kind: String) -> Vector3:
	if not installed(kind): return Vector3.ZERO
	var entry: Dictionary = spans.get(id_for(kind,2),{})
	if entry.is_empty(): return Vector3.ZERO
	var node: MeshInstance3D = entry.node
	return node.global_basis.orthonormalized()*Vector3(entry.slack.offset_at(.5))

func contact_coverage(kind: String) -> Vector2:
	if not installed(kind): return Vector2.ZERO
	var entry: Dictionary = spans.get(id_for(kind,2),{})
	if entry.is_empty() or not entry.slack.active(): return Vector2(0.,1.)
	var node: MeshInstance3D = entry.node
	var axes := node.global_basis.orthonormalized()
	var displacement := impact_offset(kind)
	var tangent: Vector3 = node.global_basis*(local_point(entry,.51)-local_point(entry,.49))
	tangent = tangent.normalized()
	var width_axis := (axes.y-tangent*tangent.dot(axes.y)).normalized()
	# Reference the seated band at its normal struck height. The cycle can
	# cross the impact between display frames; the last rendered lift is
	# not the reference plane for the new imprint.
	var glyph_height := .30
	var half_height := (.26 if kind=="ribbon" else .185)*absf(width_axis.y)
	var top := clampf(.5-(displacement.y+half_height)/glyph_height,0.,1.)
	var bottom := clampf(.5-(displacement.y-half_height)/glyph_height,0.,1.)
	return Vector2(top,bottom) if bottom>top else Vector2.ZERO

func tick(dt: float):
	for entry in spans.values():
		entry.slack.tick(dt)

func observe(pose: Dictionary):
	var replay := bool(pose.get("overview_replay",false))
	if not medium.is_empty() and (replay or not available(id_for(medium,index))):
		finish(true)
	var feed := Vector2(float(pose.get("ribbon_material_step",pose.get("ribbon_position",0.)))*FILM_STEP,float(pose.get("tape_material_step",pose.get("tape_position",0.)))*TAPE_STEP)
	if not replay and not replaying and previous.is_finite():
		for kind in ["ribbon","tape"]:
			var remaining := maxf(0.,feed.x-previous.x if kind=="ribbon" else feed.y-previous.y)
			# The drive first takes slack from the take-up end. One centimetre
			# of actual drive travel cannot empty five centimetres of loose runs.
			for run in range(4,-1,-1):
				var entry: Dictionary = spans.get(id_for(kind,run),{})
				if entry.is_empty(): continue
				if not installed(kind):
					if medium == kind: finish(true)
					entry.slack.clear()
				elif remaining > 0. and entry.slack.active():
					var old_excess: float = entry.slack.excess
					var old_grip: float = entry.slack.grip
					entry.slack.advance(remaining)
					# The take-up physically shortens both free legs immediately,
					# including during a cycle that crosses contact in one frame.
					if old_excess > 0. and not entry.slack.held:
						var before_h := sag_height(entry.slack.span,old_grip,old_excess)
						var after_h := sag_height(entry.slack.span,entry.slack.grip,entry.slack.excess)
						var ratio := minf(1.,after_h/maxf(.000001,before_h))
						entry.slack.displacement *= ratio
						entry.slack.velocity *= ratio
					remaining = maxf(0.,remaining-old_excess+float(entry.slack.excess))
	if not replay: previous = feed
	replaying = replay

func sag_height(span: float, grip: float, extra: float) -> float:
	var length := span+extra
	var asymmetric := span*(2.*grip-1.)
	return sqrt(maxf(0.,(length*length-span*span)*(length*length-asymmetric*asymmetric)))/(2.*length)

func local_point(entry: Dictionary, u: float) -> Vector3:
	var node: MeshInstance3D = entry.node
	var offset: Vector3 = entry.slack.offset_at(u)
	return Vector3(u-.5+offset.x/maxf(.001,node.global_basis.x.length()),offset.y,offset.z)

func update_shape(entry: Dictionary):
	var node: MeshInstance3D = entry.node
	if not entry.slack.active():
		if node.mesh != entry.flat: node.mesh = entry.flat
		entry.erase("shape")
		return
	var pose := [entry.slack.grip, entry.slack.displacement, node.global_basis.x.length()]
	if entry.get("shape",[]) == pose: return
	entry.shape = pose
	var mesh := SurfaceTool.new()
	mesh.begin(Mesh.PRIMITIVE_TRIANGLES)
	var width := .52 if entry.medium=="ribbon" else .37
	var a := local_point(entry,0.)
	var old_side := Vector3.UP
	for i in SLICES:
		var b := local_point(entry,float(i+1)/SLICES)
		# Width follows the guide frame and stays perpendicular to the local
		# tangent. The far end is seated squarely in the next guide.
		var tangent: Vector3 = Vector3((b.x-a.x)*node.global_basis.x.length(),b.y-a.y,b.z-a.z).normalized()
		var side := (Vector3.UP-tangent*tangent.y).normalized()
		if side.length_squared()<.001: side = old_side
		if i == SLICES-1: side = Vector3.UP
		var normal := tangent.cross(side).normalized()
		var side_a := old_side*width*.5
		var side_b := side*width*.5
		side_a.x /= maxf(.001,node.global_basis.x.length())
		side_b.x /= maxf(.001,node.global_basis.x.length())
		for point in [a+side_a,b+side_b,b-side_b,a+side_a,b-side_b,a-side_a]:
			mesh.set_normal(normal)
			mesh.add_vertex(point)
		a = b
		old_side = side
	node.mesh = mesh.commit()
