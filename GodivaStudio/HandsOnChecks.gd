extends RefCounted

static func mouse(m,pos:Vector2,down:bool):
	var e=InputEventMouseButton.new()
	e.position=pos;e.pressed=down;e.button_index=MOUSE_BUTTON_LEFT
	m._gui_input(e)

static func move(m,pos:Vector2):
	var e=InputEventMouseMotion.new()
	e.position=pos;e.button_mask=MOUSE_BUTTON_MASK_LEFT
	m._gui_input(e)

static func check_caps(desk,depth:float):
	var m=desk.machine
	for label in m.key_grabs.SHIFTERS:
		var group=m.key_grabs.cap_groups[label]
		var frames=m.shared_shift_tracks[group]
		var expected:Transform3D=frames[0].interpolate_with(frames[1],depth)
		desk.check(m.groups[group].transform.is_equal_approx(expected),"same-frame coupled cap: "+label)
	desk.check(is_equal_approx(m.shift_offset,.066*depth),"same-frame basket travel")

static func check_shift_spring_hooks(desk):
	var m=desk.machine
	for side in ["left","right"]:
		var name="shift_part:Shift works | "+side+" balance spring"
		var mesh: ArrayMesh=m.parts[name]
		var hook=Vector3.INF
		for surface in mesh.get_surface_count():
			var vertices: PackedVector3Array=mesh.surface_get_arrays(surface)[Mesh.ARRAY_VERTEX]
			for point in vertices:
				if point.y<hook.y:hook=point
		var posed: Vector3=m.groups[name].transform*hook
		desk.check(posed.distance_to(hook)<.002,"Shift preserves the "+side+" balance spring's fixed hook")

static func check_shift_underside(desk):
	var m=desk.machine
	var g=m.key_grabs
	var camera_pose:Transform3D=m.camera.transform
	var camera_size:float=m.camera.size
	for label in g.SHIFTERS:
		var group=g.cap_groups[label]
		var cap:Node3D=m.groups[group]
		var bounds:AABB=m.parts[group].get_aabb()
		var bottom=bounds.get_center()+Vector3(bounds.size.x*.18,-bounds.size.y*.49,0)
		var tip=cap.to_global(bottom)
		m.camera.size=.45
		m.camera.look_at_from_position(tip+Vector3(0,-.34,.18),tip,Vector3.UP)
		var p=g.screen(tip)
		desk.check(g.locked_shift_surface(p).get("label","")==label,"ray picks underside of "+label)
		mouse(m,p,true)
		desk.check(g.held==label and desk.writer.data.locked,"underside capture preserves latch")
		var rest=m.vec(m.keys[label])
		var frames=m.shared_shift_tracks[group]
		var axis=g.screen(frames[1]*rest)-g.screen(rest)
		if axis.length()<3.:axis=Vector2.DOWN
		var lift=-axis.normalized()*maxf(30.,axis.length())
		move(m,p+lift*.55)
		m._process(.001)
		desk.check(not desk.writer.data.locked and m.shared_shift_depth>.3 and m.shared_shift_depth<.7,"underside pull disengages "+label)
		check_caps(desk,m.shared_shift_depth)
		move(m,p+lift)
		m._process(.001)
		check_caps(desk,0.)
		mouse(m,p+lift,false)
		desk.writer.data.locked=true
		m._process(.1)
	m.camera.transform=camera_pose
	m.camera.size=camera_size

static func run(desk):
	var m=desk.machine
	var w=desk.writer
	w.reset()
	m.set_cut(true)
	desk.sync()
	m._process(.1)
	# Both keys work a single basket. A handoff must keep the same recorded
	# stroke open until the second hand lets the basket return.
	m.shift_inputs=Vector2(1.,0.)
	m.update_shift_linkage(.10,0.)
	var take:int=desk.shift_take
	desk.check(take>=0 and desk.mechanism_audio.bank.shift_press.size()>=2 and desk.mechanism_audio.bank.shift_release.size()==desk.mechanism_audio.bank.shift_press.size(),"Shift has paired recorded press and release variations")
	m.shift_inputs=Vector2(0.,1.)
	m.update_shift_linkage(.10,0.)
	desk.check(desk.shift_take==take and m.shift_bottom_contact,"the second Shift holds the original basket stroke")
	m.shift_inputs=Vector2.ZERO
	m.update_shift_linkage(.10,0.)
	desk.check(desk.shift_take==-1 and not m.shift_bottom_contact and m.shift_sound_source=="Right shift","return contact fires at the releasing hand")
	for label in ["Left shift","Right shift","Shift lock"]:
		var g=m.key_grabs
		var rest_point=m.vec(m.keys[label])
		var endpoints=m.shared_shift_tracks[g.cap_groups[label]]
		var origin=g.screen(rest_point)
		var axis=g.screen(endpoints[1]*rest_point)-origin
		if axis.length()<3.:axis=Vector2.DOWN
		var travel=axis.normalized()*maxf(30.,axis.length())
		mouse(m,origin,true)
		move(m,origin+travel*.5)
		m._process(.1)
		desk.check(g.held==label and absf(m.shared_shift_depth-.5)<.02 and absf(m.shift_offset-.033)<.002,"drag "+label+" moves the coupled keys and basket halfway")
		check_shift_spring_hooks(desk)
		move(m,origin+travel)
		m._process(.1)
		desk.check(w.data.locked==(label=="Shift lock"),"full travel engages only the lock key")
		check_shift_spring_hooks(desk)
		mouse(m,origin+travel,false)
		m._process(.1)
		desk.check(is_equal_approx(m.shared_shift_depth,float(w.data.locked)),"release "+label+" follows latch")
	var grabs=m.key_grabs
	for label in ["Right shift","Left shift","Shift lock"]:
		var p=grabs.screen(grabs.point(label))
		var rest=m.vec(m.keys[label])
		var frames=m.shared_shift_tracks[grabs.cap_groups[label]]
		var axis=grabs.screen(frames[1]*rest)-grabs.screen(rest)
		if axis.length()<3.:axis=Vector2.DOWN
		var lift=-axis.normalized()*maxf(30.,axis.length())
		mouse(m,p,true)
		m._process(.3)
		mouse(m,p,false)
		desk.check(w.data.locked,"stationary click and dwell leave "+label+" latched")
		var double=InputEventMouseButton.new()
		double.position=p;double.button_index=MOUSE_BUTTON_LEFT;double.pressed=true;double.double_click=true
		m._gui_input(double)
		mouse(m,p,false)
		desk.check(w.data.locked,"double-click leaves "+label+" latched")
		var pawl=m.groups["shift_part:Shift works | hooked lock pawl"]
		var latched_pawl:Transform3D=pawl.transform
		mouse(m,p,true)
		move(m,p+lift*.15)
		m._process(.1)
		desk.check(w.data.locked and not pawl.transform.is_equal_approx(latched_pawl) and m.shift_pose.z<.9 and m.shared_shift_depth>.9,"partial lift loads the catch on "+label)
		mouse(m,p+lift*.15,false)
		m._process(.1)
		desk.check(w.data.locked and is_equal_approx(m.shift_pose.z,1.),"releasing partial lift reseats catch")
		mouse(m,p,true)
		move(m,p+lift*.55)
		m._process(.1)
		desk.check(not w.data.locked and m.shared_shift_depth>.3 and m.shared_shift_depth<.7,"pulling "+label+" frees catch and guides shared basket")
		var cancel=InputEventMouseButton.new()
		cancel.position=p
		cancel.button_index=MOUSE_BUTTON_RIGHT
		cancel.pressed=true
		m._gui_input(cancel)
		m._process(.1)
		desk.check(w.data.locked and grabs.held=="" and is_equal_approx(m.shared_shift_depth,1.),"cancel restores the latched position")
		cancel.pressed=false
		m._gui_input(cancel)
		if label!="Shift lock":
			mouse(m,p,true)
			move(m,p-lift)
			m._process(.001)
			desk.check(not w.data.locked and is_equal_approx(m.shared_shift_depth,1.),"deliberate press on either Shift trips latch and holds basket")
			mouse(m,p-lift,false)
			w.data.locked=true
			m._process(.1)
	check_shift_underside(desk)
	w.data.locked=false
	m._process(.1)
	var snd=desk.writer.data.volume
	desk.writer.data.volume=0.
	var pos=m.camera.unproject_position(m.key_grabs.point("L"))
	var step=m.camera.unproject_position(Vector3.DOWN*.065)-m.camera.unproject_position(Vector3.ZERO)
	var span=step.normalized()*maxf(30.,step.length()*2.4)
	var group=""
	for name in m.key_action.tracks["L"]:
		if "sublever" in name:group=name
	var neighbour=""
	for name in m.key_action.tracks["K"]:
		if "sublever" in name:neighbour=name
	var rest:Transform3D=m.groups[group].transform
	var other:Transform3D=m.groups[neighbour].transform
	var column=w.data.col
	mouse(m,pos,true)
	move(m,pos+span*.55)
	m._process(.025)
	desk.check(m.key_grabs.held=="L" and m.key_grabs.drive_depth()>.45,"pointer captures the L cap and depresses it progressively")
	desk.check(not m.groups[group].transform.is_equal_approx(rest) and m.groups[neighbour].transform.is_equal_approx(other),"only the selected linkage moves at partial travel")
	desk.check(w.data.events.is_empty() and w.data.col==column,"an incomplete cap stroke makes no impression or letter-space")
	move(m,pos+span*.96)
	m._process(.025)
	desk.check(w.data.events.is_empty() and w.data.col==column,"the L cap can pick up the trip without reaching paper contact")
	move(m,pos+span*.17)
	m._process(.025)
	mouse(m,pos,false)
	m._process(.25)
	desk.check(w.data.events.is_empty() and m.groups[group].transform.is_equal_approx(rest),"partial stroke returns without printing")
	mouse(m,pos,true)
	move(m,pos+span)
	m._process(.016)
	move(m,pos+span*.97)
	desk.check(w.data.events.size()==1 and w.data.events.back().has("pointer_strength") and w.data.events.back().glyph=="l" and w.data.col==column+1,"one lowercase L impression and one letter-space at cap contact")
	mouse(m,pos,false)
	m._process(.25)
	m.set_cut(false)
	return_lever(desk)
	w.reset();w.data.volume=snd;desk.sync()

static func return_arm_point(m)->Vector2:
	var p=m.paper_grabs
	var group:Node3D=m.groups[p.spec.targets["Carriage return"][0]]
	var spoon=m.camera.unproject_position(p.target("Carriage return"))
	var min_distance=minf(m.size.x,m.size.y)*.038
	for i in range(0,p.return_faces.size(),3):
		var point=(p.return_faces[i]+p.return_faces[i+1]+p.return_faces[i+2])/3.
		var pos=m.camera.unproject_position(group.to_global(point))
		if pos.distance_to(spoon)>min_distance and Rect2(Vector2.ZERO,m.size).has_point(pos) and p.return_hit(pos):
			return pos
	return Vector2.INF

static func return_lever(desk):
	var m=desk.machine
	var w=desk.writer
	var p=m.paper_grabs
	w.move_col(8)
	desk.sync();m._process(.5)
	var before=float(w.data.half)
	var spoon=m.camera.unproject_position(p.target("Carriage return"))
	mouse(m,spoon,true)
	desk.check(m.grab_owner==p and p.active=="Carriage return","the spoon is pickable from the operator view")
	mouse(m,spoon,false)
	desk.check(w.data.col==8 and w.data.half==before,"clicking the spoon only takes hold")
	for cancelled in [true,false]:
		w.move_col(8)
		desk.sync();m._process(.5)
		before=float(w.data.half)
		var ratchet=float(w.data.ratchet_half)
		var arm=return_arm_point(m)
		desk.check(arm.is_finite(),"a visible metal surface outside the spoon's point radius is pickable")
		if not arm.is_finite():return
		mouse(m,arm,true)
		desk.check(m.grab_owner==p and p.active=="Carriage return","the swept arm wins normal pointer picking")
		var axis=p.return_axis
		move(m,arm+axis*.24)
		m._process(.1)
		desk.check(p.sweep>.9 and w.data.col<8 and w.data.half==before+2.,"dragging the arm pivots the lever, feeds, and starts the carriage")
		var held_column=w.data.col
		var held_travel=m.target_travel
		m._process(.5)
		desk.check(w.data.col==held_column and m.target_travel==held_travel,"pausing keeps the carriage at the hand's position")
		move(m,arm+axis*.19)
		m._process(.1)
		desk.check(p.sweep<.75 and w.data.col==held_column and m.target_travel==held_travel and w.data.half==before+2.,"small hand reversal relaxes the lever immediately without unwinding carriage travel or feed")
		if cancelled:
			move(m,arm+axis*.06)
			move(m,arm+axis*.22)
			desk.check(w.data.col==held_column and w.data.half==before+4.,"a relaxed pawl picks up a second line feed on the next push")
			var cancel=InputEventMouseButton.new()
			cancel.position=arm;cancel.button_index=MOUSE_BUTTON_RIGHT;cancel.pressed=true
			m._gui_input(cancel)
			mouse(m,arm,false)
			cancel.pressed=false
			m._gui_input(cancel)
			desk.check(w.data.col==8 and w.data.half==before and w.data.ratchet_half==ratchet,"right-click rolls back the arm's carriage and platen travel")
		else:
			move(m,arm+axis*1.5)
			mouse(m,arm+axis*1.5,false)
			desk.check(w.data.col==w.data.left and w.data.half==before+2.,"finishing the arm drag seats the carriage with one line feed")
		m._process(.5)
		desk.check(p.sweep==0. and p.active.is_empty(),"the lever springs back after releasing the pointer")
		var moved_arm=return_arm_point(m)
		desk.check(moved_arm.is_finite() and m.choose_grab(moved_arm).get("label","")=="Carriage return","the lever can be regripped at its current carriage position")
