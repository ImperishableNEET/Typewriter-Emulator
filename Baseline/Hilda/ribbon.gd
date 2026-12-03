extends SceneTree

var m
var w
var failures := 0

func _initialize():
	run.call_deferred()

func check(ok:bool, explanation:String):
	if not ok:
		failures += 1
		push_error(explanation)

func pick(label:String) -> Vector2:
	var meshes:Array = m.control_meshes.get(label, [])
	if meshes.is_empty() and m.caps.has(label): meshes = [m.caps[label]]
	for mesh in meshes:
		var points := PackedVector3Array([mesh.get_aabb().get_center()])
		var faces:PackedVector3Array = mesh.mesh.get_faces()
		for idx in range(0, faces.size(), 3):
			points.append((faces[idx] + faces[idx+1] + faces[idx+2]) / 3)
		for point in points:
			var at:Vector2 = m.camera.unproject_position(mesh.to_global(point)) * m.size / Vector2(m.view.size)
			if not Rect2(Vector2.ZERO, m.size).has_point(at): continue
			if m._pick(at,true).get("label","") != label: continue
			return at
	check(false,label + " could not be picked")
	return Vector2(-1,-1)

func button(at:Vector2,down:bool,index:=MOUSE_BUTTON_LEFT):
	var event := InputEventMouseButton.new()
	event.button_index=index
	event.position=at
	event.pressed=down
	m._gui_input(event)

func move(at:Vector2):
	var event := InputEventMouseMotion.new()
	event.position=at
	event.button_mask=MOUSE_BUTTON_MASK_LEFT
	m._gui_input(event)

func click(label:String, drag_to := -1) -> bool:
	var at := pick(label)
	if at.x < 0: return false
	button(at,true)
	if drag_to>=0:
		at=m.spool_grab_path[drag_to]
		move(at)
	button(at,false)
	return true

func thread_to(label:String, cancel:=false):
	var at := pick("Ribbon leader")
	var goal := pick(label)
	if at.x<0 or goal.x<0: return
	button(at,true)
	move(goal)
	if cancel:
		button(goal,true,MOUSE_BUTTON_RIGHT)
		button(goal,false,MOUSE_BUTTON_RIGHT)
	button(goal,false)

func ribbon_pixel(span: int) -> Dictionary:
	var nearest := INF
	var picked := {}
	for run in m.ribbon_runs:
		var web: MeshInstance3D = run.web
		var faces := web.mesh.get_faces()
		for i in range(0,faces.size(),3):
			var world := web.to_global((faces[i]+faces[i+1]+faces[i+2])/3.)
			var at: Vector2 = m.camera.unproject_position(world)*m.size/Vector2(m.view.size)
			if not Rect2(Vector2.ZERO,m.size).has_point(at): continue
			var hit: Dictionary = m._pick(at,true)
			if hit.get("label") != m.INSTALLED_RIBBON or hit.span != span: continue
			var gap: float = absf(hit.u-.5)
			if gap >= nearest: continue
			nearest = gap
			picked = hit
			picked.cursor = m.get_global_transform_with_canvas()*at
	return picked

func ribbon_pointer(at: Vector2, which: MouseButton, down: bool):
	var event := InputEventMouseButton.new()
	event.position = at
	event.button_index = which
	event.pressed = down
	root.push_input(event,true)

func ribbon_drag(at: Vector2):
	var event := InputEventMouseMotion.new()
	event.position = at
	event.button_mask = MOUSE_BUTTON_MASK_LEFT
	root.push_input(event,true)

func check_pull():
	var pull = m.ribbon_pull
	var side := ribbon_pixel(3)
	check(not side.is_empty(),"The right run of installed ribbon is exposed")
	if side.is_empty(): return
	var start: Vector2 = side.cursor
	var end := start+Vector2(18,-85)
	var before: float = w.data.ribbon_pos
	var mesh_before: Mesh = m.ribbon_runs[0].web.mesh
	ribbon_pointer(start,MOUSE_BUTTON_LEFT,true)
	ribbon_drag(end)
	var span = pull.spans[3]
	check(span.held and span.displacement.length() > .05 and span.displacement.length() <= span.span*.48001,"An installed run follows the drag within its length limit")
	check(m.ribbon_runs[0].web.mesh != mesh_before,"The visible ribbon meshes update during the pull")
	check(pull.spans[1].displacement == Vector3.ZERO and m.ribbon_contact_shift_mm() == 0.,"The guides isolate slack to the exposed run")
	ribbon_pointer(end,MOUSE_BUTTON_RIGHT,true)
	ribbon_pointer(end,MOUSE_BUTTON_RIGHT,false)
	ribbon_pointer(end,MOUSE_BUTTON_LEFT,false)
	check(not span.active() and w.data.ribbon_pos == before,"Right click restores the cloth and leaves feed unchanged")
	ribbon_pointer(start,MOUSE_BUTTON_LEFT,true)
	ribbon_drag(end)
	ribbon_pointer(end,MOUSE_BUTTON_LEFT,false)
	var slack: float = span.excess
	var old_grip: float = span.grip
	check(slack > .03 and w.data.ribbon_pos == before,"Released cloth retains slack without moving the ribbon counter")
	m._process(.4)
	check(span.excess == slack,"Waiting relaxes the bend while leaving slack for the take-up reel")
	w.action(" ",3500)
	check(span.excess == slack,"A space advances the paper without taking up slack")
	w.data.direction = -1
	w.action("a",4100)
	check(span.excess < slack and span.grip < old_grip,"Leftward feed removes slack and moves its peak left")
	var remaining: float = span.excess
	old_grip = span.grip
	w.data.direction = 1
	w.action("a",4600)
	check(span.excess < remaining and span.grip > old_grip,"Rightward feed removes slack and moves its peak right")
	var center := ribbon_pixel(2)
	check(not center.is_empty(),"The central span between Hilda's fork tips is exposed")
	if center.is_empty(): return
	start = center.cursor
	end = start+Vector2(0,-52)
	ribbon_pointer(start,MOUSE_BUTTON_LEFT,true)
	ribbon_drag(end)
	check(m.ribbon_contact_shift_mm() > 2.,"Lifting the central span raises the actual ribbon contact point")
	check(pull.spans[2].offset_at(0.) == Vector3.ZERO and pull.spans[2].offset_at(1.) == Vector3.ZERO,"The vibrator fork tips remain fixed under a central pull")
	var contact: float = m.ribbon_contact_shift_mm()
	var strike: Dictionary = w.action("a",5500,true)
	m.strike(strike,func(): w.deposit(strike))
	m.flush()
	check(is_equal_approx(float(strike.get("ribbon_shift_mm",0.)),contact),"The central ribbon offset is captured at actual ink contact")
	ribbon_pointer(end,MOUSE_BUTTON_RIGHT,true)
	ribbon_pointer(end,MOUSE_BUTTON_RIGHT,false)
	ribbon_pointer(end,MOUSE_BUTTON_LEFT,false)
	check(m.ribbon_contact_shift_mm() == 0.,"Cancel restores the strike point")
	var left := ribbon_pixel(1)
	check(not left.is_empty(),"The left run of the installed ribbon is exposed")
	if not left.is_empty():
		start = left.cursor
		end = start+Vector2(-18,-80)
		ribbon_pointer(start,MOUSE_BUTTON_LEFT,true)
		ribbon_drag(end)
		ribbon_pointer(end,MOUSE_BUTTON_LEFT,false)
		var left_span = pull.spans[1]
		var left_slack: float = left_span.excess
		var right_slack: float = span.excess
		check(left_slack > .02 and right_slack > .02,"Both free runs can hold independent slack")
		var old_position: float = w.data.ribbon_pos
		w.action("a",6400)
		var feed: float = (w.data.ribbon_pos-old_position)*pull.Slack.MANUAL_MM_PER_UNIT*.01
		check(feed > 0. and is_equal_approx(left_slack+right_slack-left_span.excess-span.excess,feed),"A strike removes one feed length across all loose runs")
		check(span.excess < right_slack and is_equal_approx(left_span.excess,maxf(0.,left_slack-maxf(0.,feed-right_slack))),"Right take-up consumes loose ribbon nearest the spool first")
	m.set_cover_open(false)
	m._process(1.)
	check(ribbon_pixel(2).is_empty() and ribbon_pixel(3).is_empty(),"Closing the cover blocks installed cloth grabs")
	var saved: Dictionary = w.data.ribbon_slack.duplicate(true)
	var winding: float = w.data.ribbon_pos
	var wear: Dictionary = w.data.wear.duplicate(true)
	var path := "user://hilda-installed-ribbon-"+str(OS.get_process_id())+".hilda"
	check(not saved.is_empty() and w.save_file(path),"The installed ribbon's loose length can be saved")
	m.ribbon_route.seat("Right spool",false)
	m.sync()
	w.new_stock("Postcard")
	check(not w.data.spool_Right and not w.data.ribbon_threaded and w.data.ribbon_slack.is_empty(),"A sheet change preserves the removed spool and unthreaded state")
	check(w.data.ribbon_pos==winding and w.data.wear==wear,"Changing paper preserves Hilda's winding and color/location wear")
	check(w.load_file(path),"The installed Hilda draft reopens")
	m.sync()
	check(m.ribbon_route.installed() and w.data.ribbon_slack.keys()==saved.keys(),"Reopening restores both fitted spools, threading and recorded spans")
	for key in saved:
		check(is_equal_approx(pull.spans[int(key)].excess,saved[key][2]),"The existing Hilda rig restores span "+key)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))

func run():
	var profile = load("res://machines/hilda/Hilda.tres")
	w = preload("res://Writer.gd").new(profile.load_manifest(),profile)
	m = profile.rig_script.new()
	root.add_child(m)
	m.size = Vector2(1150,800)
	m.setup(w)
	w.ribbon_contact_shift = Callable(m,"ribbon_contact_shift_mm")
	m.printing_key_pressed.connect(func(key, shifted, strength):
		var ch:String = w.pair_for(key)[int(shifted)]
		var event = w.action(ch,Time.get_ticks_msec(),true,false,strength,true)
		if not event.is_empty(): m.strike(event,func(): w.deposit(event)))
	await process_frame
	m.yaw=0.08
	m.elevation=0.98
	m.distance=5.5
	m._frame()
	if click(m.COVER_HANDLE):
		m._process(1)
	check(m.cover_depth>0.9,"Cover did not open")
	var start:float = w.data.ribbon_pos
	for hand in ["Left","Right"]:
		if click(hand+" spool",32):
			check(not w.data.get("spool_"+hand,true),"Lift failed")
			check(not m.ribbon_runs[0].web.visible,"Detached web visible")
			var removed = w.action("a",1000,true)
			check(removed.ink=="Stencil" and w.data.ribbon_pos==start,"Detached spool transferred ink or fed")
			click(hand+" spool",0)
			check(w.data.get("spool_"+hand,true),"Refit failed")
	check(m.ribbon_route.stage()==0 and not w.data.ribbon_threaded,"Spool refit automatically threaded")
	var order:Array = m.ribbon_route.STATIONS.duplicate()
	if w.data.get("ribbon_from_right",false): order.reverse()
	thread_to(order[2])
	check(m.ribbon_route.stage()==0,"Accepted a skipped guide")
	thread_to(order[1],true)
	check(m.ribbon_route.stage()==0,"Right-click committed a route")
	for stage in range(1,5):
		thread_to(order[stage])
		check(m.ribbon_route.stage()==stage,"Route did not reach "+str(order[stage]))
		if stage==2:
			var file := OS.get_temp_dir().path_join("hilda-ribbon-"+str(OS.get_process_id())+".hilda")
			var restored=preload("res://Writer.gd").new(profile.load_manifest(),profile)
			check(w.save_file(file) and restored.load_file(file),"Could not roundtrip partial threading")
			check(restored.data.get("ribbon_route",-1)==2 and not restored.data.get("ribbon_threaded",true),"Partial route lost on reload")
			DirAccess.remove_absolute(file)
		if stage<4:
			check(m.ribbon_route.strip.visible and not m.ribbon_runs[0].web.visible,"Partial route missing")
			var partial = w.action("a",1100+stage,true)
			check(partial.ink=="Stencil" and w.data.ribbon_pos==start,"Partial route transferred ink or fed")
	check(w.data.ribbon_threaded and m.ribbon_runs[0].web.visible,"Complete route did not reach the vibrator")
	for stage in range(3,-1,-1):
		thread_to(order[stage])
		check(m.ribbon_route.stage()==stage and not w.data.ribbon_threaded,"Could not unthread "+str(order[stage]))
	click("Left spool",32)
	click("Left spool",0)
	check(w.data.ribbon_from_right,"Could not start on right supply spool")
	for stage in range(1,5):
		thread_to(m.ribbon_route.STATIONS[4-stage])
		check(m.ribbon_route.stage()==stage,"Right to left routing failed at "+str(stage))
	var right:Node3D = m.ribbon_parts["Right spool"].part
	var starting_angle := right.rotation.y
	for key in ["A","S"]:
		click(key)
		m.flush()
	check(not is_equal_approx(right.rotation.y,starting_angle),"Take-up spool did not rotate")
	check(w.data.events.back().ink=="Black","Black strike did not register")
	check(w.data.ribbon_pos>start,"First two strokes did not feed right")
	click("Left reverse")
	for key in ["D","F"]:
		click(key)
		m.flush()
	check(is_equal_approx(right.rotation.y,starting_angle),"Spool did not unwind after reversing")
	check(w.data.direction==-1 and is_equal_approx(w.data.ribbon_pos,start),"Reversal failed")
	click("Ribbon selector")
	check(w.data.ribbon=="Stencil","White selector detent failed")
	click("Ribbon selector")
	click("G")
	m.flush()
	check(w.data.events.back().ink=="Red","Red strike did not register")
	var red_pixels := 0
	var region:Rect2i = Rect2i(0,0,w.raster.get_width(),int(w.BASE+w.PITCH))
	for y in range(region.size.y):
		for x in range(region.size.x):
			var pixel:Color = w.raster.get_pixel(x,y)
			if pixel.r-pixel.g > 0.17: red_pixels += 1
	check(red_pixels>0,"Red strike did not color the paper")
	check_pull()
	if failures==0: print("HILDA_RIBBON_OK")
	quit(1 if failures else 0)
