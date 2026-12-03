extends RefCounted
## Native selector, fork, feed carrier, pawl and wound ribbon poses.
const BAND_SHADER="""
shader_type spatial;
uniform vec4 ink : source_color;
uniform float lift;
uniform float back;
uniform vec3 left_tangent;
uniform vec3 right_tangent;
uniform vec3 left_eye = vec3(10.0);
uniform vec3 right_eye = vec3(10.0);
uniform vec2 ribbon_spans[5];
uniform vec3 slack_offsets[45];
varying vec3 cloth_position;
void vertex() {
	float cloth_x = VERTEX.x;
	float x = abs(VERTEX.x);
	float w = clamp((0.532 - x) / (0.532 - 0.173), 0.0, 1.0);
	VERTEX.y += lift * w;
	VERTEX.z -= back * w;
	if (x > 0.81) {
		VERTEX += VERTEX.x < 0.0 ? left_tangent : right_tangent;
	}
	cloth_position = VERTEX;
	for (int span = 0; span < 5; span++) {
		vec2 guides = ribbon_spans[span];
		if (cloth_x > guides.x && cloth_x < guides.y) {
			float at = (cloth_x - guides.x) / (guides.y - guides.x) * 8.0;
			int i = min(int(at), 7);
			VERTEX += mix(slack_offsets[span*9+i], slack_offsets[span*9+i+1], at-float(i));
		}
	}
}
void fragment() {
	if (min(distance(cloth_position,left_eye),distance(cloth_position,right_eye)) < 0.0065) {
		discard;
	}
	ALBEDO = ink.rgb;
	ROUGHNESS = 0.93;
}
"""
const TOOTH_KNOTS=[0,8,18,19,20,38,60,78,90,92,108,128]
const MODES={"Stencil":0,"Black":1,"Split":2,"Red":3}
const RibbonSlack = preload("res://machines/RibbonSlack.gd")
const RIBBON_SPANS := [
	Vector2(-.955,-.73),Vector2(-.66,-.173),Vector2(-.173,.173),
	Vector2(.173,.556),Vector2(.73,.97),
]
const SPAN_SAMPLES := 9
const RIBBON_THICKNESS_MM := .095
const PULL_LABEL := "Installed ribbon"
var machine
var rig:Dictionary
var lift:Dictionary
var feed:Dictionary
var guide:Dictionary
var tooth:Dictionary
var guide_travel=0.
var selector_mode=1.
var displayed_position=3000.
var position_sample=[]
var last_position=-1.
var moving_keys={}
var last_pose=Vector4(-1,-1,-1,-1)
var slack_spans:Array = []
var slack_offsets := PackedVector3Array()
var ribbon_triangles := PackedVector3Array()
var grab_span := -1
var grab_pixel := Vector2.ZERO
var grab_depth := 0.0
var grab_axis := Vector3.RIGHT
var ribbon_lift := Vector2.ZERO
var reel_tangents := [Vector3.ZERO,Vector3.ZERO]
var feed_scale := 0.0

func setup(host,manifest:Dictionary):
	machine=host
	rig=manifest
	lift=machine.load_actuator_tracks(rig.lift)
	feed=machine.load_actuator_tracks(rig.feed)
	guide=machine.load_actuator_tracks(rig.guide)
	tooth=machine.load_actuator_tracks(rig.tooth)
	for tracks in [lift,feed,guide,tooth]:
		for key in tracks:moving_keys[key]=true
	displayed_position=float(host.writer.data.ribbon_pos)
	selector_mode=float(MODES[host.writer.data.ribbon])
	guide_travel=1. if int(host.writer.data.direction)<0 else 0.
	ribbon_triangles=machine.parts.ribbon.get_faces()
	slack_offsets.resize(RIBBON_SPANS.size()*SPAN_SAMPLES)
	for _span in RIBBON_SPANS:
		slack_spans.append(RibbonSlack.new())
	for band in machine.band_materials:
		band.set_shader_parameter("ribbon_spans",PackedVector2Array(RIBBON_SPANS))
		band.set_shader_parameter("slack_offsets",slack_offsets)
	var transport:Array=rig.transport
	var start:Array=transport.front()
	var finish:Array=transport.back()
	# The right pack's added wound length plus its variable tangent length
	# reproduces the exported material travel between the two eyelets.
	var wound_mm:=PI*(pow(float(finish[9]),2)-pow(float(start[9]),2))/RIBBON_THICKNESS_MM
	feed_scale=(wound_mm+float(finish[14])-float(start[14]))*.01/6000.
	machine.writer.ribbon_state_restored.connect(restore_slack)
	restore_slack()

func persist_slack():
	machine.writer.store_ribbon_slack(RibbonSlack.pack(slack_spans))

func restore_slack():
	grab_span=-1
	RibbonSlack.unpack(slack_spans,machine.writer.data.get("ribbon_slack",{}))
	update_slack_geometry()

func feed_ribbon(travel:float):
	var moved:=false
	var remaining:=absf(travel)*feed_scale
	var direction:=signf(travel)
	# The moving reel first collects loose length nearest its own take-up end.
	for i in slack_spans.size():
		if is_zero_approx(remaining):break
		var span:=slack_spans.size()-1-i if direction>0. else i
		var slack=slack_spans[span]
		if not slack.active():continue
		var consumed:=minf(remaining,slack.excess)
		slack.advance(remaining*direction)
		remaining-=consumed
		moved=true
	if moved:
		update_slack_geometry()
		persist_slack()

func update_slack_geometry():
	for i in slack_spans.size():
		for sample in SPAN_SAMPLES:
			slack_offsets[i*SPAN_SAMPLES+sample]=slack_spans[i].offset_at(float(sample)/(SPAN_SAMPLES-1))
	for band in machine.band_materials:
		band.set_shader_parameter("slack_offsets",slack_offsets)

func contact_shift_mm()->float:
	const CENTER_SAMPLE := 2*SPAN_SAMPLES+4
	return slack_offsets[CENTER_SAMPLE].y*100.

func span_at(x:float)->int:
	for i in RIBBON_SPANS.size():
		if x>RIBBON_SPANS[i].x and x<RIBBON_SPANS[i].y:return i
	return -1

func shaped_point(point:Vector3)->Vector3:
	var span:=span_at(point.x)
	var lift_weight:=clampf((.532-absf(point.x))/(.532-.173),0.,1.)
	var result:=point+Vector3(0.,ribbon_lift.x,-ribbon_lift.y)*lift_weight
	if absf(point.x)>.81:result+=reel_tangents[0 if point.x<0. else 1]
	if span<0:return result
	var guides:Vector2=RIBBON_SPANS[span]
	var at:=inverse_lerp(guides.x,guides.y,point.x)*(SPAN_SAMPLES-1)
	var i:=mini(floori(at),SPAN_SAMPLES-2)
	var index:=span*SPAN_SAMPLES+i
	return result+slack_offsets[index].lerp(slack_offsets[index+1],at-i)

func pick(pos:Vector2,_radius:float)->Dictionary:
	if not machine.key_grabs.guide_exposed() or machine.writer.carriage_held():return {}
	var ray_start:Vector3=machine.camera.project_ray_origin(pos)
	var ray:Vector3=machine.camera.project_ray_normal(pos)
	if machine.parts.ribbon.get_aabb().grow(.20).intersects_ray(ray_start,ray)==null:return {}
	var best:Dictionary={}
	var nearest:=INF
	for i in range(0,ribbon_triangles.size(),3):
		var a:=ribbon_triangles[i]
		var span:=span_at(a.x)
		if span<0:continue
		var b:=ribbon_triangles[i+1]
		var c:=ribbon_triangles[i+2]
		var hit=Geometry3D.ray_intersects_triangle(ray_start,ray,shaped_point(a),shaped_point(b),shaped_point(c))
		if hit==null:continue
		var depth:=ray_start.distance_squared_to(hit)
		if depth>=nearest:continue
		nearest=depth
		best={"label":PULL_LABEL,"distance":0.,"tip":"Pull the exposed ribbon. Type to wind the slack back in.",
			"point":hit,"span":span,"rest_x":(a.x+b.x+c.x)/3.}
	return best

func begin(_label:String,pos:Vector2,_shifted:bool):
	var hit:=pick(pos,0.)
	if hit.is_empty():return
	grab_span=hit.span
	grab_pixel=pos
	grab_depth=-machine.camera.to_local(hit.point).z
	var guides:Vector2=RIBBON_SPANS[grab_span]
	var slope:=.0
	if grab_span==1:slope=-.10
	elif grab_span==3:slope=.16
	grab_axis=Vector3(1.,0.,slope).normalized()
	slack_spans[grab_span].begin(inverse_lerp(guides.x,guides.y,hit.rest_x),(guides.y-guides.x)*sqrt(1.+slope*slope))

func drag(pos:Vector2):
	if grab_span<0:return
	var movement:Vector3=machine.camera.project_position(pos,grab_depth)-machine.camera.project_position(grab_pixel,grab_depth)
	var reach:=.06 if grab_span==2 else .20
	slack_spans[grab_span].drag((movement-grab_axis*movement.dot(grab_axis)).limit_length(reach))
	update_slack_geometry()

func finish(cancelled:bool):
	if grab_span<0:return
	slack_spans[grab_span].finish(cancelled)
	grab_span=-1
	update_slack_geometry()
	persist_slack()

func reset_default(_label:String):
	for slack in slack_spans:
		slack.clear()
	grab_span=-1
	update_slack_geometry()
	persist_slack()

static func lower_knot(position:float,table:Array)->int:
	var low=0
	var high=table.size()-1
	while high-low>1:
		var mid=(low+high)>>1
		if table[mid][0]<=position:low=mid
		else:high=mid
	return low

static func advance(position:float,direction:int,table:Array)->float:
	var i=lower_knot(position,table)
	var a:Array=table[i]
	var b:Array=table[i+1]
	var f=clampf(inverse_lerp(float(a[0]),float(b[0]),position),0.,1.)
	var col=15 if direction<0 else 16
	var dest=clampf(position+lerpf(float(a[col]),float(b[col]),f),0.,6000.)
	if dest<0.000001:return 0.
	if dest>5999.999999:return 6000.
	return dest

func tween(poses:Array,value:float,offset:int=0)->Transform3D:
	var p=clampf(value,0.,1.)*4.
	var i=mini(3,floori(p))
	return poses[offset+i].interpolate_with(poses[offset+i+1],p-i)

func pawl(poses:Array,phase:float)->Transform3D:
	var where=fposmod(phase,1.)*128.
	for i in range(TOOTH_KNOTS.size()-1):
		if where<=TOOTH_KNOTS[i+1]:
			var f=inverse_lerp(float(TOOTH_KNOTS[i]),float(TOOTH_KNOTS[i+1]),where)
			return poses[i].interpolate_with(poses[i+1],f)
	return poses.back()

func tangent(side:String,radius:float)->Vector3:
	# Pack-to-guide tangent on the ribbon surface, in the native millimetre frame.
	var dx=-26.
	var dy=11.857 if side=="left" else 15.771
	var square=dx*dx+dy*dy
	var arc=sqrt(square-radius*radius)
	var sign_x=-1. if side=="left" else 1.
	var x=99.+(radius*radius*dx+radius*arc*dy)/square
	var y=50.+(radius*radius*dy-radius*arc*dx)/square
	return (sign_x*x*machine.vec(rig.root_x)+y*machine.vec(rig.root_y))*.01

func update(dt:float,state:Dictionary,stroke:float):
	if not machine:return
	var slack_moving:=false
	for slack in slack_spans:
		slack_moving=slack.tick(dt) or slack_moving
	if slack_moving:update_slack_geometry()
	var position=float(state.ribbon_pos)
	if absf(position-displayed_position)>8.:displayed_position=position
	else:displayed_position=move_toward(displayed_position,position,dt*70.)
	guide_travel=move_toward(guide_travel,1. if state.direction<0 else 0.,dt*8.)
	selector_mode=move_toward(selector_mode,float(MODES[state.ribbon]),dt*16.)
	var pose=Vector4(displayed_position,guide_travel,selector_mode,stroke)
	if pose.is_equal_approx(last_pose):return
	last_pose=pose
	if last_position!=displayed_position:
		var table:Array=rig.transport
		var i=lower_knot(displayed_position,table)
		var a:Array=table[i]
		var b:Array=table[i+1]
		var f=inverse_lerp(float(a[0]),float(b[0]),displayed_position)
		position_sample.resize(a.size())
		for j in a.size():position_sample[j]=lerpf(float(a[j]),float(b[j]),f)
		last_position=displayed_position
	var r=position_sample
	var stage=mini(2,floori(selector_mode))
	for k in moving_keys:
		var transform=Transform3D.IDENTITY
		if lift.has(k):
			var p=tween(lift[k],stroke,stage*5)
			transform=p.interpolate_with(tween(lift[k],stroke,(stage+1)*5),selector_mode-stage)
		if feed.has(k):transform=transform*tween(feed[k],stroke)
		if guide.has(k):transform=transform*tween(guide[k],guide_travel)
		if tooth.has(k):
			var left="Left" in k
			var angle=float(r[1] if left else r[8])
			transform=transform*pawl(tooth[k],3.*stroke+(-1. if left else 1.)*angle/(TAU/80.))
		machine.groups[k].transform=transform
	for k in rig.springs:
		machine.groups[k].get_child(0).set_blend_shape_value(0,guide_travel)
	for side in ["left","right"]:
		var side_index=0 if side=="left" else 1
		var radius=float(r[2] if side=="left" else r[9])
		var displacement=tangent(side,radius)-tangent(side,float(rig.initial_radius[side_index]))
		reel_tangents[side_index]=displacement
		for band in machine.band_materials:
			band.set_shader_parameter(side+"_tangent",displacement)
		var reel=machine.groups.get("reel_"+side)
		if reel:reel.rotation.y=float(r[1] if side=="left" else r[8])
	for k in rig.packs:
		var left=rig.packs[k]=="left"
		var pivot:Vector3=machine.fittings["reel_left" if left else "reel_right"]
		var basis=Basis(Vector3.UP,float(r[1] if left else r[8]))
		machine.groups[k].transform=Transform3D(basis,pivot-basis*pivot)
		var radius=float(r[2] if left else r[9])
		machine.groups[k].get_child(0).set_blend_shape_value(0,(radius-float(rig.initial_radius[0 if left else 1]))/10.)
	for k in rig.eyes:
		var j=1 if rig.eyes[k]=="left" else 8
		var eye=machine.groups[k]
		eye.visible=r[j+5]>=-.1 and r[j+5]<=r[j+6]+.1
		var aperture=Vector3(10.,10.,10.)
		if eye.visible:
			var rest:Array=rig.eye_rest[k]
			var x=machine.vec(rig.root_x)
			var y=machine.vec(rig.root_y)
			var origin=machine.vec(rig.root_origin)
			var from=origin+x*float(rest[0])+y*float(rest[1])
			var to=origin+x*float(r[j+2])+y*float(r[j+3])
			var rotation=Basis(x.cross(y).normalized(),float(r[j+4])-float(rest[2]))
			eye.transform=Transform3D(rotation,to-rotation*from)
			aperture=eye.transform*eye.get_child(0).get_aabb().get_center()
		for band in machine.band_materials:band.set_shader_parameter(rig.eyes[k]+"_eye",aperture)
