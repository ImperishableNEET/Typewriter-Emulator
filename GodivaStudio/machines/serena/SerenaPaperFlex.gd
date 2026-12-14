extends RefCounted
## Mounted sheet in Serena's chassis coordinates (cm). Grip coordinates are
## lateral stock position and arc length below the leading edge.
const LANES := 32
const MAX_PULL := 8.0
const MAX_SLIP := 1.5
const TIRE_RADIUS := .43
const ROD_RADIUS := .13
const HINGE := Vector2(13.24,-6.37)
var view
var mechanism
var held := false
var pinned := false
var anchor := Vector2.ZERO
var pull := Vector3.ZERO
var prior_anchor := Vector2.ZERO
var prior_pull := Vector3.ZERO
var prior_pin := false
var initial := Vector3.ZERO
var lanes := PackedVector2Array()
var has_slip := false
var live_slip := Vector2.ZERO
var dirty := false
var roller_x := Vector2(-14.1,11.6)
var bail := 0.
var spindle := Vector2.ZERO

func setup(host):
	view = host
	lanes.resize(LANES+1)
	lanes.fill(Vector2.ZERO)
	contacts(0.,roller_x)

func contacts(lift: float, positions: Vector2):
	var changed := bail != lift or roller_x != positions
	bail = lift
	roller_x = positions
	var centre := Vector2(view.PLATEN_CENTER.y,view.PLATEN_CENTER.z)
	var seated: Vector2 = centre+(view.SHEET_RADIUS+TIRE_RADIUS)*Vector2(sin(view.PAPER_RELEASE),cos(view.PAPER_RELEASE))
	spindle = HINGE+(seated-HINGE).rotated(deg_to_rad(55.*bail))
	if changed and active():
		dirty = true

func active() -> bool:
	return pull != Vector3.ZERO or has_slip

func material_at(local: Vector3) -> Vector2:
	# Search the actually deformed sheet, including an earlier pinned grip.
	# Refine the closest point in material space over three shrinking windows.
	var top: float = view.paper_top()
	var width: float = view.stock_width()
	var depth: float = (top-view.paper_bottom())*view.SHEET_RADIUS
	var low := Vector2(-width*.5,0)
	var high := Vector2(width*.5,depth)
	var best := Vector2.ZERO
	for pass_index in 4:
		var step := (high-low)/8.
		var distance := INF
		for xi in 9:
			for yi in 9:
				var uv := low+step*Vector2(xi,yi)
				var angle: float = top-uv.y/view.SHEET_RADIUS
				var point: Vector3 = view.registered_paper_point(uv.x,angle,view.SHEET_RADIUS)
				var d := point.distance_squared_to(local)
				if d < distance:
					distance = d
					best = uv
		low = (best-step).max(Vector2(-width*.5,0.))
		high = (best+step).min(Vector2(width*.5,depth))
	return best

func begin(world: Vector3):
	prior_anchor = anchor
	prior_pull = pull
	prior_pin = pinned
	var next := material_at(view.sheet_node.to_local(world))
	initial = pull if anchor.distance_to(next) < 1.4 else Vector3.ZERO
	anchor = next
	pull = initial
	pinned = false
	held = true
	dirty = true

func drag(motion: Vector3):
	if not held: return
	pull = (initial+motion).limit_length(MAX_PULL)
	var tangent: Vector3 = view.paper_direction()
	var effort := Vector2(.45*motion.x,motion.dot(tangent))
	var slack := lerpf(1.45,.85,bail)
	var angle: float = view.paper_top()-anchor.y/view.SHEET_RADIUS
	var span := maxf(0.,(angle-view.PAPER_RELEASE)*float(view.SHEET_RADIUS))
	var chord: Vector3 = view.platen_point(anchor.x,angle,view.SHEET_RADIUS)-view.platen_point(anchor.x,minf(angle,view.PAPER_RELEASE),view.SHEET_RADIUS)
	var tension := preload("res://machines/PaperGravity.gd").tension(chord,pull,span,slack)
	live_slip = (effort.normalized()*minf(tension,effort.length())*.26).limit_length(MAX_SLIP)
	dirty = true

func finish(pin: bool, cancel: bool):
	if not held: return
	if cancel:
		anchor = prior_anchor
		pull = prior_pull
		pinned = prior_pin
	else:
		pinned = pin
		if live_slip != Vector2.ZERO:
			for i in LANES+1:
				var stock_x: float = (float(i)/LANES-.5)*view.stock_width()
				lanes[i] = (lanes[i]+live_slip*traction(machine_x(stock_x))).limit_length(MAX_SLIP)
			has_slip = true
	live_slip = Vector2.ZERO
	held = false
	dirty = true
	commit()

func relax():
	if held: finish(false,false)
	pinned = false
	dirty = true
	commit()

func commit():
	if mechanism:
		var state := stable_state()
		if mechanism.paper_flex_state != state:
			mechanism.paper_flex_state = state
			mechanism.changed.emit()

func stable_state() -> Dictionary:
	if not pinned and not has_slip: return {}
	var offsets := []
	for v in lanes: offsets.append_array([v.x,v.y])
	return {"grip":[anchor.x,anchor.y],"pull":[pull.x,pull.y,pull.z],
		"pinned":pinned,"slip":offsets}

static func valid_state(value: Variant) -> bool:
	if not value is Dictionary: return false
	if value.is_empty(): return true
	if not value.get("pinned") is bool: return false
	for field in [["grip",2,80.],["pull",3,MAX_PULL],["slip",2*(LANES+1),MAX_SLIP]]:
		var data = value.get(field[0])
		if not data is Array or data.size() != field[1]: return false
		for number in data:
			if typeof(number) not in [TYPE_INT,TYPE_FLOAT] or not is_finite(float(number)) or absf(number)>field[2]: return false
	return true

func restore(state: Dictionary):
	live_slip = Vector2.ZERO
	held = false
	pinned = false
	has_slip = false
	pull = Vector3.ZERO
	dirty = true
	lanes.resize(LANES+1)
	lanes.fill(Vector2.ZERO)
	if state.is_empty() or not valid_state(state): return
	pinned = state.pinned
	anchor = Vector2(state.grip[0],state.grip[1])
	if pinned: pull = Vector3(state.pull[0],state.pull[1],state.pull[2]).limit_length(MAX_PULL)
	for i in LANES+1:
		lanes[i] = Vector2(state.slip[i*2],state.slip[i*2+1]).limit_length(MAX_SLIP)
		has_slip = has_slip or lanes[i] != Vector2.ZERO

func tick(dt: float):
	if pull != Vector3.ZERO and not pinned and not held:
		pull *= exp(-11.*dt)
		if pull.length_squared() < .000003: pull = Vector3.ZERO
		dirty = true
	if dirty and view and view.platen_paper.is_inside_tree():
		dirty = false
		view.update_paper_mesh()
		view.update_ink_mesh()

func machine_x(stock_x: float) -> float:
	# At the print line the material's down-sheet coordinate before rotation
	# depends on feed. Its inverse maps the carrier into the sampled lanes.
	var feed: float = view.active_line*view.Ink.LINE_PIXELS*view.CM_PER_PIXEL
	return view.paper_offset+(stock_x-feed*sin(view.paper_skew))/cos(view.paper_skew)

func traction(x: float) -> float:
	var grip_x: float = view.paper_offset + cos(view.paper_skew)*anchor.x - sin(view.paper_skew)*(anchor.y+(view.PRINT_ANGLE-view.INITIAL_PAPER_TOP)*view.SHEET_RADIUS)
	var spread := exp(-absf(x-grip_x)/9.)
	var contact := minf(absf(x-roller_x.x),absf(x-roller_x.y))
	return spread*(1.-(1.-smoothstep(0.,.45,bail))*.91*(1.-smoothstep(.9,3.7,contact)))

func registration_at(x: float) -> Vector2:
	if not has_slip and live_slip == Vector2.ZERO: return Vector2.ZERO
	var zero := machine_x(0.)
	var lane := clampf((.5+(x-zero)*cos(view.paper_skew)/view.stock_width())*LANES,0.,LANES)
	var i := mini(floori(lane),LANES-1)
	if live_slip == Vector2.ZERO: return lanes[i].lerp(lanes[i+1],lane-i)
	var left := lanes[i]+live_slip*traction(machine_x((float(i)/LANES-.5)*view.stock_width()))
	var right := lanes[i+1]+live_slip*traction(machine_x((float(i+1)/LANES-.5)*view.stock_width()))
	return left.limit_length(MAX_SLIP).lerp(right.limit_length(MAX_SLIP),lane-i)

func deform(stock_x: float, angle: float, point: Vector3, physical_angle: float, radius: float) -> Vector3:
	if not active(): return point
	var uv := Vector2(stock_x,(view.paper_top()-angle)*view.SHEET_RADIUS)
	var grip_weight := exp(-((uv-anchor)/Vector2(8.4,6.)).length_squared())
	var distance := minf(absf(point.x-roller_x.x),absf(point.x-roller_x.y))
	var nip := (1.-smoothstep(.9,3.0,distance))*(1.-smoothstep(.04,1.25,absf(physical_angle-view.PAPER_RELEASE)))*(1.-smoothstep(0.,.45,bail))
	var free := smoothstep(view.PRINT_ANGLE,view.PAPER_RELEASE+1.7,physical_angle)
	var elastic := pull*grip_weight*free*(1.-nip)
	elastic.x *= .65
	var offset := registration_at(point.x)
	var result: Vector3 = view.platen_point(point.x+offset.x,physical_angle+offset.y/view.SHEET_RADIUS,radius)+elastic
	var centre := Vector2(view.PLATEN_CENTER.y,view.PLATEN_CENTER.z)
	var yz := Vector2(result.y,result.z)
	var radial := yz-centre
	if radial.length_squared() < radius*radius: yz = centre+radial.normalized()*radius
	if absf(result.x) <= 19.4:
		var from := Vector2(point.y,point.z)-spindle
		var ray := yz-spindle-from
		var closest := from+ray*clampf(-from.dot(ray)/maxf(ray.length_squared(),.000001),0.,1.)
		var obstacle := lerpf(TIRE_RADIUS,ROD_RADIUS,smoothstep(.9,1.08,distance))
		if from.length_squared() <= 1. or closest.length_squared() <= pow(obstacle+.04,2):
			var normal := from.normalized()
			var limit := minf(from.length(),obstacle+.012)
			yz += normal*maxf(0.,limit-(yz-spindle).dot(normal))
	return view.paper_case_contact(Vector3(result.x,yz.x,yz.y),radius) if physical_angle>view.PAPER_RELEASE else Vector3(result.x,yz.x,yz.y)
