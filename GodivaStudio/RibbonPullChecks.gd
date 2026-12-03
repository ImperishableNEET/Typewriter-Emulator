extends SceneTree
## Run with an isolated APPDATA and --headless --path GodivaStudio --script res://RibbonPullChecks.gd.
const Desk = preload("res://Desk.tscn")
const Pointer = preload("res://HandsOnChecks.gd")
var failures := 0

func _initialize():
	call_deferred("run")

func check(condition:bool,message:String):
	if condition:return
	failures+=1
	push_error(message)

func ribbon_point(machine,span:int)->Vector2:
	var rig=machine.ribbon_rig
	var triangles:PackedVector3Array=rig.ribbon_triangles
	var guides:Vector2=rig.RIBBON_SPANS[span]
	for i in range(0,triangles.size(),3):
		var rest:Vector3=(triangles[i]+triangles[i+1]+triangles[i+2])/3.
		if absf(rest.x-(guides.x+guides.y)*.5)>(guides.y-guides.x)*.15:continue
		var point:Vector2=machine.camera.unproject_position(rig.shaped_point(rest))
		var hit:Dictionary=machine.choose_grab(point)
		if hit.get("owner")==rig and hit.get("span")==span:return point
	return Vector2.INF

func run():
	var desk=Desk.instantiate()
	root.add_child(desk)
	current_scene=desk
	await process_frame
	var machine=desk.machine
	var rig=machine.ribbon_rig
	var writer=desk.writer
	machine.set_process(false)
	desk.set_process(false)
	machine.camera.size=2.0
	machine.camera.look_at_from_position(Vector3(.05,1.62,.28),Vector3(0,1.05,-.65),Vector3.UP)
	var covered:Vector2=machine.camera.unproject_position(Vector3(0,1.05,-.71))
	check(rig.pick(covered,0.).is_empty(),"the closed hood blocks the installed ribbon gesture")
	machine.hood_grab.lift=1.
	machine.hood_grab.goal=1.
	machine.hood_grab.update(0.)
	var point:=ribbon_point(machine,2)
	check(point!=Vector2.INF,"the exposed center ribbon can be picked through the mouse dispatcher")
	if point==Vector2.INF:
		quit(1)
		return
	var pull:=Vector2(0.,-43.)
	Pointer.mouse(machine,point,true)
	Pointer.move(machine,point+pull)
	check(machine.grab_owner==rig and rig.slack_spans[2].held and absf(machine.ribbon_contact_shift_mm())>0.5,
		"mouse pull bends the center band and registers at the type guide")
	var offsets:PackedVector3Array=machine.band_materials[0].get_shader_parameter("slack_offsets")
	check(offsets==rig.slack_offsets and machine.band_materials[1].get_shader_parameter("slack_offsets")==offsets,
		"both dye bands share the same mesh deformation")
	check(not rig.slack_spans[1].active() and not rig.slack_spans[3].active(),
		"the neighboring ribbon spans stay seated")

	var cancel:=InputEventMouseButton.new()
	cancel.button_index=MOUSE_BUTTON_RIGHT
	cancel.position=point+pull
	cancel.pressed=true
	machine._gui_input(cancel)
	cancel.pressed=false
	machine._gui_input(cancel)
	check(is_zero_approx(machine.ribbon_contact_shift_mm()) and not rig.slack_spans[2].active(),
		"right-click restores the initial ribbon exactly")
	Pointer.mouse(machine,point,false)

	Pointer.mouse(machine,point,true)
	Pointer.move(machine,point+pull)
	Pointer.mouse(machine,point+pull,false)
	var retained:float=rig.slack_spans[2].excess
	check(retained>0.,"left release leaves excess ribbon in the pulled span")
	rig.update(1.,writer.data,0.)
	check(is_equal_approx(rig.slack_spans[2].excess,retained),"waiting settles the fabric without winding away the slack")
	var ribbon_before:float=writer.data.ribbon_pos
	writer.action(" ",1000)
	check(writer.data.ribbon_pos==ribbon_before and is_equal_approx(rig.slack_spans[2].excess,retained),
		"spacing does not pretend to take up ribbon")
	writer.action("a",2000)
	check(writer.data.ribbon_pos!=ribbon_before and rig.slack_spans[2].excess<retained,
		"actual print feed takes up the retained cloth")
	for i in 12:
		writer.action("a",3000+i*1000)
	rig.update(2.,writer.data,0.)
	check(not rig.slack_spans[2].active() and is_zero_approx(machine.ribbon_contact_shift_mm()),
		"successive prints recover the original span")
	var outside:=ribbon_point(machine,3)
	check(outside!=Vector2.INF,"the exposed side span has its own mouse target")
	if outside!=Vector2.INF:
		Pointer.mouse(machine,outside,true)
		Pointer.move(machine,outside+pull)
		check(rig.slack_spans[3].held and is_zero_approx(machine.ribbon_contact_shift_mm()),
			"pulling a side span leaves the separately guided section at the type point seated")
		Pointer.mouse(machine,outside+pull,false)
		var saved: Dictionary = writer.data.ribbon_slack.duplicate(true)
		check(saved.has("3") and saved["3"][2]>0.,"a released Godiva pull records its loose ribbon")
		writer.data.direction=-1
		var winding: float = writer.data.ribbon_pos
		var wear: Dictionary = writer.data.wear.duplicate(true)
		var path := "user://godiva-ribbon-pull-check-"+str(OS.get_process_id())+".godiva"
		check(writer.save_file(path),"Godiva saves its consumable state")
		writer.new_stock("Postcard")
		check(writer.data.ribbon_slack==saved and writer.data.direction==-1 and writer.data.ribbon_pos==winding and writer.data.wear==wear,"Fresh paper keeps Godiva's ribbon, winding direction and wear")
		rig.reset_default(rig.PULL_LABEL)
		check(writer.data.ribbon_slack.is_empty(),"Clearing the ribbon changes the current document")
		check(writer.load_file(path) and writer.data.ribbon_slack.has("3") and is_equal_approx(writer.data.ribbon_slack["3"][2],saved["3"][2]),"Opening a saved draft reverses the later change to the ribbon")
		check(rig.slack_spans[3].excess>0. and is_equal_approx(rig.slack_spans[3].excess,saved["3"][2]),"Opening a draft restores slack into the existing Godiva rig")
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	if failures==0:print("GODIVA_RIBBON_PULL_TEST_OK")
	quit(0 if failures==0 else 1)
