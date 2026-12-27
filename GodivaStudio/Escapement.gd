extends RefCounted
## G6 pp. 6–8 and Source/escape_take.py. Fitted dog angles with compliant rack-equivalent contact.
const PIVOT=Vector3(0,.815,-1.010)
const WHEEL="carriage_control:escape wheel"
const PITCH=.025
const EARLY=.004
const Drive=preload("res://EscapementDrive.gd")
var material_study=preload("res://ToothMaterial.gd").new()
var drive
# HP-2/66 pp. 60, 64–65. The exporter encodes a 4 mm chord
# (rig_rigid_action.py). Use that same radius for the reverse trigger.
const TRIP_MM=4.
const RETURN_MM=13.5 # midpoint of 11–16 mm, slug base approximated by face
static func radius_mm(bar)->float:
	return TRIP_MM/(2.*sin(.5*absf(bar.angle)*(1.-bar.trip_fraction)))

# Session adjustments. Service readings, not turns of a screw.
const STANDARD=[4.,4.,13.5,5.2]
var settings=STANDARD.duplicate()
var left_x=INF
var right_x=-INF

func gap_for(bar,values:Array)->float:
	return lerpf(values[0],values[1],inverse_lerp(left_x,right_x,bar.pivot[0]))

static func pickup_depth(bar,gap:float)->float:
	if gap==TRIP_MM:return bar.trip_fraction
	return 1.-2.*asin(gap/(2.*radius_mm(bar)))/absf(bar.angle)

static func return_depth(bar,gap:=TRIP_MM,interval:=RETURN_MM)->float:
	return pickup_depth(bar,gap)-2.*asin(interval/(2.*radius_mm(bar)))/absf(bar.angle)

static func bar_throw(bar,depth:float,trip_mm:=TRIP_MM)->float:
	var gap=2.*radius_mm(bar)*sin(.5*absf(bar.angle)*(1.-depth))
	return clampf(1.-gap/trip_mm,0.,1.)

var hand_key=""
var delay=0.
var destination=0.
var live_pose=-1.

func start_step(wait:float):
	var a=m.action_grabs
	hand_key=a.key if a.held!="" and a.contact and m.writer.meta.bars.has(a.key) else ""
	drive=Drive.new()
	drive.pull=settings[3]
	drive.tooth=posmod(int(m.writer.data.col)-1,18)
	destination=m.target_travel
	delay=wait

func driven_position(normal:float,dt:float)->float:
	live_pose=-1.
	if drive==null:return normal
	if not is_equal_approx(destination,m.target_travel) or m.writer.carriage_held() or m.tab_rig.waiting or not m.tab_rig.run.is_empty():
		drive=null
		return normal
	if hand_key!="":
		var a=m.action_grabs
		var hold=0.
		if a.key==hand_key and (a.held!="" or a.returning):
			var bar=m.writer.meta.bars[hand_key]
			var remaining=a.depth-return_depth(bar,gap_for(bar,settings),settings[2])
			if remaining>0.:hold=remaining/a.RETURN_RATE if a.returning else INF
		# A completed hand impression is already at the initial stop.
		if not drive.seated:drive.tick(.020)
		if hold>=dt and hold>0.:
			live_pose=1.
			return destination+PITCH-EARLY
		dt-=hold
		hand_key=""
		delay=0.
		drive.recovering=true
	var wait=minf(delay,dt)
	delay-=wait
	if delay>0.:return destination+PITCH
	drive.cycle(minf(.15,dt-wait))
	live_pose=drive.pose()
	var result=destination+PITCH-drive.rack*.01
	if drive.done():
		drive=null
		return destination
	return result

var loose_id=""
var pickups=[]
var m

func setup(machine):
	m=machine
	for bar in m.writer.meta.bars.values():
		left_x=minf(left_x,bar.pivot[0])
		right_x=maxf(right_x,bar.pivot[0])
	for id in m.groups:
		if id.begins_with("tab_part:Escapement | Loose dog"):loose_id=id
		if "F anchor pickup" in id or "F pickup foot" in id:pickups.append(id)
	if m.groups.has("escape:post") and loose_id!="":
		m.groups["escape:post"].reparent(m.groups[loose_id],false)

static func dog(t:float,fixed:bool)->Transform3D:
	var spin=Basis(Vector3.BACK,(.23 if fixed else -.22)*t)
	return Transform3D(spin,PIVOT-spin*PIVOT+Vector3.FORWARD*(.008*t if fixed else 0.))

func hand_position(normal:float)->float:
	var a=m.action_grabs
	if a.held=="" or not m.writer.meta.bars.has(a.key) or a.key=="^ / "+char(96) or m.writer.data.jammed:return normal
	# Uncommitted drags preview the first stop. After printing the drive
	# owns both catches, even if the operator reverses direction again.
	if a.contact or a.start_column!=m.writer.data.col:return normal
	var bar=m.writer.meta.bars[a.key]
	if a.depth<=pickup_depth(bar,gap_for(bar,settings)):return normal
	return m.target_travel-EARLY

func update(trip:float):
	if loose_id=="" or not m.groups.has("escape:fixed"):return
	if live_pose>=0.:trip=live_pose
	var loose=m.groups[loose_id]
	var fixed=m.groups["escape:fixed"]
	# Spacing has its own sampled pickup. Tab and hand release override the working catch.
	var space=float(m.key_grabs.service_prevs.get("Space",0.))
	if live_pose<0. and space>0. and not pickups.is_empty() and trip<=0.:
		fixed.transform=m.groups[pickups[0]].transform
		trip=clampf(fixed.rotation.z/.23,0.,1.)
	else:
		fixed.transform=dog(trip,true)
		for id in pickups:m.groups[id].transform=fixed.transform
	if trip>0. and absf(loose.rotation.z)<.22*trip:
		loose.transform=dog(trip,false)
