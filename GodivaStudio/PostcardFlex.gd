extends RefCounted
## A material-space grip on the card. The platen supports its wrapped face
## while each bail roller independently resists motion in its contact patch.
const AXLE := Vector2(1.13, -.91)
const RADIUS := .1519
const NIP_HEIGHT := 1.315 * RADIUS
const ROLLER_RADIUS := .0675
# The collision envelope encloses the 2.80-wide plated scale extrusion,
# its readout face and flying tapes. All share the bail spindle axis.
const SCALE_RADIUS := .048
const SCALE_HALF_SPAN := 1.40
const TIRE_HALF_WIDTH := .103
const RELAX_RATE := 12.

var machine
var grip := Vector2.ZERO
var pull := Vector3.ZERO
var held := false
var pinned := false
var previous_grip := Vector2.ZERO
var previous_pull := Vector3.ZERO
var previous_pin := false
var origin_pull := Vector3.ZERO
var dirty := false
var size_world := Vector2.ONE
var above := 0.
var skew := 0.
var side := 0.
var rollers := Vector2.ZERO
var roller_center := Vector2.ZERO
var pressure := 1.
var loose := false
var grip_sheet := Vector2.ZERO
var slip := Vector2.ZERO
# Residual shear is kept on material lanes. Moving a roller after a slip
# changes the next grab's resistance without moving previous impressions.
const LANES := 24
var residue := PackedVector2Array()
var has_residue := false
var previous_origin := Vector3.ZERO

func supports_stock() -> bool:
	return machine.writer.data.paper == "Postcard"

func setup(host):
	machine = host
	reset()

func reset():
	held = false
	pinned = false
	pull = Vector3.ZERO
	slip = Vector2.ZERO
	residue.resize(LANES+1)
	residue.fill(Vector2.ZERO)
	has_residue = false
	dirty = true
	if not machine.writer or not supports_stock(): return
	var saved = machine.writer.data.get("postcard_flex", [])
	if not saved is Array or saved.size() != 6+2*(LANES+1) or not saved[5] is bool: return
	for i in saved.size():
		if i == 5: continue
		if typeof(saved[i]) not in [TYPE_FLOAT,TYPE_INT] or not is_finite(float(saved[i])): return
		if absf(saved[i]) > 1.: return
	grip = Vector2(saved[0],saved[1]).clamp(Vector2.ZERO,Vector2.ONE)
	pinned = saved[5]
	if pinned: pull = Vector3(saved[2],saved[3],saved[4]).limit_length(.52)
	for i in LANES+1:
		residue[i] = Vector2(saved[6+2*i],saved[7+2*i]).limit_length(.35)
		has_residue = has_residue or residue[i] != Vector2.ZERO
	origin_pull = pull
	refresh()

func save_rest():
	if not supports_stock(): return
	var state := [grip.x,grip.y,pull.x,pull.y,pull.z,pinned]
	for offset in residue:
		state.append(offset.x)
		state.append(offset.y)
	machine.writer.data.postcard_flex = state

func begin(uv: Vector2):
	previous_grip = grip
	previous_pull = pull
	previous_pin = pinned
	previous_origin = origin_pull
	# Continuing a hold at the same spot starts at the existing displacement.
	origin_pull = pull if uv.distance_to(grip) < .08 else Vector3.ZERO
	grip = uv.clamp(Vector2.ZERO, Vector2.ONE)
	pull = origin_pull
	held = true
	pinned = false
	dirty = true
	refresh()

func drag(displacement: Vector3):
	if not held: return
	pull = (origin_pull + displacement).limit_length(.52)
	refresh()
	dirty = true

func finish(pin: bool, cancel: bool):
	if not held: return
	if cancel:
		grip = previous_grip
		pull = previous_pull
		pinned = previous_pin
		origin_pull = previous_origin
	else:
		pinned = pin
		if slip != Vector2.ZERO:
			for i in LANES+1:
				var x := lane_x(float(i)/LANES)
				residue[i] = (residue[i]+slip*traction(x,grip_sheet.x)).limit_length(.35)
			has_residue = true
		origin_pull = pull
	held = false
	refresh()
	save_rest()
	dirty = true

func relax():
	if held: finish(false,false)
	pinned = false
	held = false
	save_rest()

func update(dt: float) -> bool:
	var changed := dirty
	dirty = false
	if pull != Vector3.ZERO or has_residue:
		if pull != Vector3.ZERO and not held and not pinned:
			pull *= exp(-RELAX_RATE * dt)
			if pull.length_squared() < .00000005: pull = Vector3.ZERO
			changed = true
		changed = refresh() or changed
	return changed

func flat(uv: Vector2) -> Vector2:
	return Vector2((uv.x-.5)*size_world.x, above-uv.y*size_world.y).rotated(skew) + Vector2(side,0.)

func refresh() -> bool:
	var d: Dictionary = machine.writer.data
	var pitch: float = .025 / machine.writer.PITCH
	size_world = Vector2(machine.writer.dimensions()) * pitch
	var new_above: float = (machine.writer.BASE + float(d.half)*machine.writer.LEADING*.5)*pitch + machine.sheet_pull
	var new_side: float = float(d.paper_side) + machine.sheet_pull_side
	var new_rollers := Vector2(lerpf(-1.22,1.22,d.bail_left),lerpf(-1.22,1.22,d.bail_right))
	var center: Vector3 = machine.fittings.bail
	var roller: Vector3 = center + (machine.fittings.roller_left-center).rotated(Vector3.RIGHT,machine.bail_angle)
	var new_center := Vector2(roller.y,roller.z)
	var changed := above != new_above or side != new_side or skew != float(d.paper_skew) or rollers != new_rollers or roller_center != new_center or loose != bool(d.paper_loose)
	above = new_above
	side = new_side
	skew = float(d.paper_skew)
	rollers = new_rollers
	roller_center = new_center
	pressure = 1.-smoothstep(.005,.10,absf(machine.bail_angle))
	loose = d.paper_loose
	grip_sheet = flat(grip)
	# A pull past the card's elastic take-up moves material at the strike line.
	# A rear grip feeds in the opposite direction when lifted from the table.
	var delta := pull-origin_pull
	var feed := delta.y-.32*delta.z
	if grip_sheet.y < -.25: feed = -delta.y+.7*delta.z
	var effort := Vector2(.56*delta.x,feed)
	var slack := .065 if loose else .13
	slip = effort.normalized()*maxf(0.,effort.length()-slack)*(.65 if loose else .32) if held else Vector2.ZERO
	return changed

func roller_distance(x: float) -> float:
	return minf(absf(x-rollers.x),absf(x-rollers.y))

func traction(x: float, anchor_x: float) -> float:
	var span := exp(-1.8*absf(x-anchor_x))
	var brake := 1.-pressure*.88*(1.-smoothstep(.035,.29,roller_distance(x)))
	return span*brake

func lane_x(u: float) -> float:
	# Invert the skewed sheet coordinates at the print line (h=0).
	return side+(u-.5)*size_world.x/cos(skew)

func shift_at(x: float) -> Vector2:
	var lane := clampf((.5+(x-side)*cos(skew)/size_world.x)*LANES,0.,LANES)
	var index := mini(floori(lane),LANES-1)
	return slip*traction(x,grip_sheet.x) + residue[index].lerp(residue[index+1],lane-index)

func registration() -> Vector2:
	if slip == Vector2.ZERO and not has_residue: return Vector2.ZERO
	return registration_at(-machine.target_travel)

func registration_at(x: float) -> Vector2:
	if slip == Vector2.ZERO and not has_residue: return Vector2.ZERO
	return shift_at(x)

func deform(uv: Vector2, point: Vector3) -> Vector3:
	if pull == Vector3.ZERO and not has_residue: return point
	var material := flat(uv)
	var h := material.y
	var contact_dx := roller_distance(point.x)
	var nip := pressure*(1.-smoothstep(.038,.22,contact_dx))*(1.-smoothstep(.018,.21,absf(h-NIP_HEIGHT)))
	var envelope := (material-grip_sheet)/Vector2(.70,.45)
	var bend := exp(-envelope.length_squared())*(1.-nip)
	# The captured arc resists bending much more than the free edges.
	var free_edge := maxf(smoothstep(.06,.39,h), smoothstep(.22,.55,-h))
	var elastic := pull*bend*lerpf(.055 if not loose else .18,1.,free_edge)
	elastic.x *= .74
	var registered := shift_at(point.x)
	var line_weight := 1.-smoothstep(.0,.10,absf(h))
	elastic *= 1.-line_weight
	var result := point + elastic
	result.x += registered.x
	if absf(registered.y) > .000001:
		var width := Vector2(lane_x(0.),lane_x(1.))
		var from: Vector2 = machine.paper_section(h,point.x,width)
		var to: Vector2 = machine.paper_section(h+registered.y,point.x,width)
		result += Vector3(0.,to.x-from.x,to.y-from.y)
	var section := Vector2(result.y,result.z)
	var original := Vector2(point.y,point.z)
	var radial := section-AXLE
	if radial.length() < RADIUS:
		section = AXLE + radial.normalized()*RADIUS
	if minf(absf(result.x),absf(point.x)) < SCALE_HALF_SPAN or signf(result.x) != signf(point.x):
		var shoulder := maxf(0.,roller_distance(result.x)-TIRE_HALF_WIDTH)
		var contact_radius := SCALE_RADIUS
		if shoulder < .006:
			contact_radius = lerpf(ROLLER_RADIUS,SCALE_RADIUS,smoothstep(0.,.006,shoulder))
		section = sweep_bail(original,section,contact_radius)
		# At the nip, pushing out of the bail can push into the platen.
		# Resolve simultaneous contact on the nearest common tangent point.
		var axle_offset := section-AXLE
		if axle_offset.length_squared() < RADIUS*RADIUS:
			section = AXLE + axle_offset.normalized()*RADIUS
		var tire_offset := section-roller_center
		if tire_offset.length_squared() < contact_radius*contact_radius:
			var tire_surface := roller_center+tire_offset.normalized()*contact_radius
			if tire_surface.distance_squared_to(AXLE) >= RADIUS*RADIUS:
				section=tire_surface
			else:
				var axis := roller_center-AXLE
				var distance := axis.length()
				var along := (RADIUS*RADIUS-contact_radius*contact_radius+distance*distance)/(2.*distance)
				var base := AXLE+axis.normalized()*along
				var offset := axis.orthogonal().normalized()*sqrt(maxf(0.,RADIUS*RADIUS-along*along))
				section=base+offset if section.distance_squared_to(base+offset)<section.distance_squared_to(base-offset) else base-offset
	# The two narrow support blades can catch a rearward pull. Test the
	# swept section against the operator-facing surface of each segment.
	var profile = machine.bail_grabs.sheet_profile
	var ears: Vector2 = profile.ears
	if minf(absf(result.x-ears.x),absf(result.x-ears.y)) <= .035:
		var path: PackedVector2Array = profile.obstacles
		for i in range(1,path.size()):
			var a := path[i-1]
			var edge := path[i]-a
			var normal := Vector2(-edge.y,edge.x).normalized()
			if normal.y < 0.: normal = -normal
			var depth := (section-a).dot(normal)
			var start := (original-a).dot(normal)
			if depth >= 0. or start < -.002: continue
			var hit := original.lerp(section,clampf(start/maxf(.00001,start-depth),0.,1.))
			var t := (hit-a).dot(edge)/maxf(.000001,edge.length_squared())
			if t >= 0. and t <= 1.: section -= depth*normal
	return Vector3(result.x,section.x,section.y)

func sweep_bail(original: Vector2, candidate: Vector2, radius: float) -> Vector2:
	# The resting sheet wraps around the back of the spindle. Each nearby
	# material point therefore has a known valid side, even if one mouse
	# event would carry its endpoint completely through the metal.
	var before := original-roller_center
	var direction := candidate-original
	var travel2 := direction.length_squared()
	if travel2 < .0000000001: return candidate
	var nearest := before+direction*clampf(-before.dot(direction)/travel2,0.,1.)
	# Guard the immediate wrap continuously so a triangle spanning adjacent
	# rings cannot cut a chord through the extrusion.
	if before.length_squared() > .14*.14 and nearest.length_squared() > (radius+.01)*(radius+.01):
		return candidate
	var normal := before.normalized()
	var stop := minf(radius+.0015,before.length())
	var clearance := (candidate-roller_center).dot(normal)
	if clearance >= stop: return candidate
	return candidate+(stop-clearance)*normal
