extends "res://PostcardFlex.gd"

const TIRE_RADIUS := .05
const ROD_RADIUS := .014

func refresh() -> bool:
	var writer = machine.writer
	var d: Dictionary = writer.data
	var pitch: float = machine.COLUMN_PITCH / writer.PITCH
	size_world = Vector2(writer.dimensions()) * pitch
	var new_above: float = machine._printed_to(d.half)
	var new_side: float = float(d.paper_side)*machine.COLUMN_PITCH/.025
	var rail: Vector2 = machine.BAIL_RAIL
	var new_rollers := Vector2(lerpf(rail.x,rail.y,d.bail_left),lerpf(rail.x,rail.y,d.bail_right))
	var roller: Node3D = machine.pivots.get(&"HildaBailRollerLeft")
	var new_center := roller_center
	if roller:
		var local: Vector3 = machine.sheet.to_local(roller.global_position)
		new_center = Vector2(local.y,local.z)
	var new_pressure := 1.-smoothstep(.006,.14,machine.bail_position())
	var changed := above != new_above or side != new_side or skew != float(d.paper_skew) or rollers != new_rollers or roller_center != new_center or loose != bool(d.paper_loose) or pressure != new_pressure
	above = new_above
	side = new_side
	skew = float(d.paper_skew)
	rollers = new_rollers
	roller_center = new_center
	pressure = new_pressure
	loose = d.paper_loose
	grip_sheet = flat(grip)
	var delta := pull-origin_pull
	var feed := delta.y if grip_sheet.y >= 0. else -delta.y+.29*delta.z
	var effort := Vector2(.60*delta.x,feed)
	var slack := .055 if loose else .105
	slip = Vector2.ZERO
	if held:
		var depth := -grip_sheet.y
		var at_nip := clampf(depth,0.,PI*float(machine.PAPER_RADIUS))
		var chord: Vector3 = machine._surface_point(grip_sheet.x,depth)-machine._surface_point(grip_sheet.x,at_nip)
		var tension := preload("res://machines/PaperGravity.gd").tension(chord,delta,absf(depth-at_nip),slack)
		slip = effort.normalized()*minf(tension,effort.length())*(.70 if loose else .39)
	return changed

func registration() -> Vector2:
	return strike_registration(machine.writer.strike_column())

func strike_registration(column: float) -> Vector2:
	if slip == Vector2.ZERO and not has_residue: return Vector2.ZERO
	var center_pixel: float = machine.writer.MARGIN + (column+.5)*machine.writer.PITCH
	return registration_at((center_pixel-machine.writer.dimensions().x*.5)*machine.COLUMN_PITCH/machine.writer.PITCH)

func deform(uv: Vector2, point: Vector3) -> Vector3:
	if pull == Vector3.ZERO and not has_residue: return clear_roller(point)
	var material := flat(uv)
	var h := material.y
	var distance_from_nip := absf(h) if h >= 0. else minf(-h,absf(h+PI*machine.PAPER_RADIUS))
	var radial_center: Vector3 = machine.PLATEN_CENTER
	var platen_radius: float = machine.PAPER_RADIUS
	var axle := Vector2(radial_center.y,radial_center.z)
	var original := Vector2(point.y,point.z)
	var nip := pressure*(1.-smoothstep(.04,.22,roller_distance(point.x)))*(1.-smoothstep(.02,.16,original.distance_to(roller_center)))
	var envelope := (material-grip_sheet)/Vector2(.62,.46)
	var local_bend := exp(-envelope.length_squared())*(1.-nip)*smoothstep(.01,.24,distance_from_nip)
	var registered := shift_at(point.x)
	var result := machine._surface_point(point.x+registered.x,-h-registered.y) as Vector3
	result += Vector3(.74*pull.x,pull.y,pull.z)*local_bend
	var section := Vector2(result.y,result.z)
	var radial := section-axle
	if radial.length() < platen_radius:
		section = axle+radial.normalized()*platen_radius
	if roller_center != Vector2.ZERO and absf(result.x) < 1.38:
		var shoulder := .077
		var radius := lerpf(TIRE_RADIUS,ROD_RADIUS,smoothstep(shoulder,shoulder+.02,roller_distance(result.x)))
		section = sweep_bail(original,section,radius)
	return clear_roller(machine.paper_contact(Vector3(result.x,section.x,section.y), -h>PI*platen_radius))

func supports_stock() -> bool:
	return true

func clear_roller(point: Vector3) -> Vector3:
	if roller_center == Vector2.ZERO or absf(point.x)>1.38: return point
	var radius := lerpf(TIRE_RADIUS,ROD_RADIUS,smoothstep(.077,.097,roller_distance(point.x)))+.0007
	var yz := Vector2(point.y,point.z)
	var radial := yz-roller_center
	if radial.length_squared() >= radius*radius: return point
	yz = roller_center+radial.normalized()*radius
	# At the nip both cylinders constrain the same vertex. Choose the
	# nearer circle intersection when a roller projection enters the platen.
	var axle := Vector2(machine.PLATEN_CENTER.y,machine.PLATEN_CENTER.z)
	const RUBBER := .1204
	if yz.distance_squared_to(axle)<RUBBER*RUBBER:
		var axis := roller_center-axle
		var along := (axis.length_squared()+RUBBER*RUBBER-radius*radius)/(2.*axis.length())
		var base := axle+axis.normalized()*along
		var across := axis.orthogonal().normalized()*sqrt(maxf(0.,RUBBER*RUBBER-along*along))
		yz=base+across if radial.dot(across)>=0. else base-across
	return Vector3(point.x,yz.x,yz.y)
