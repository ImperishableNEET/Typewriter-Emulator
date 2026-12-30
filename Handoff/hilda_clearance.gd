extends SceneTree
const Probe = preload("res://machines/hilda/HildaClearance.gd")
var study
var probe := Probe.new()
var failed := false
var count := 0
var worst := [INF,INF]
var where := [0.,0.]
var unexpected := 0
var near_lock := [false,false]

func _initialize(): call_deferred("run")

func sample(t: float) -> Vector2:
	var pose: Dictionary = study.sample_at(t)
	var rig = study.rig
	rig._pose_dogs(pose.release,pose.receive,pose.reset,pose.lock)
	rig._place_column(study.column()+pose.travel,0.,pose)
	var gaps := Vector2.ZERO
	count += 1
	for i in 2:
		var result := probe.measure(rig.star,rig.pallets[i])
		if result.is_empty():
			failed = true
			continue
		var gap: float = result.margin
		gaps[i] = gap
		if gap < worst[i]:
			worst[i] = gap
			where[i] = t
		var expected: bool = pose.lock == ["Holding","Receiving"][i] and result.tooth == pose.tooth
		if expected and absf(gap) < .00005: near_lock[i] = true
		if gap < -2.*Probe.EPS and not expected:
			if unexpected < 3: print("Review ",t," dog ",i," ",result," lock ",pose.lock," ",pose.mode)
			unexpected += 1
	return gaps

# Refine sign changes and steep approaches. Unexamined intervals are estimates,
# since the motion equations include changes of state within a single step.
func refine(a: float, left: Vector2, b: float, right: Vector2, depth: int):
	if depth == 0: return
	for i in 2:
		var delta := absf(left[i]-right[i])
		if left[i]*right[i] <= 0. or (delta > Probe.EPS and minf(absf(left[i]),absf(right[i])) < 2.*delta):
			var mid := .5*(a+b)
			var value := sample(mid)
			refine(a,left,mid,value,depth-1)
			refine(mid,value,b,right,depth-1)
			return

func run():
	if OS.get_environment("HILDA_QA") != "isolated":
		quit(2)
		return
	# A crossing with no vertex inside defeats a vertex-only fit test.
	var planes := Probe.planes_for(PackedVector3Array([Vector3(-1,1,0),Vector3(1,1,0),Vector3(1,-1,0),Vector3(-1,-1,0)]),-1.,1.)
	var tri := PackedVector3Array([Vector3(-3,0,0),Vector3(3,0,0),Vector3(0,3,0)])
	if not Probe.intersects(tri,planes,0.) or Probe.intersects(tri,planes,-1.01): failed = true
	if Probe.intersects(Transform3D(Basis.IDENTITY,Vector3(0,0,1.01))*tri,planes,0.): failed = true
	change_scene_to_file("res://machines/hilda/HildaDesk.tscn")
	await process_frame
	await process_frame
	current_scene.operate_machine_menu(6)
	await process_frame
	study = current_scene.get_child(-1)
	var modes := ["Normal","Pile","Skip"]
	modes.append_array(["Slow","Fast"])
	for mode in modes:
		study.preset(mode)
		if mode in ["Slow","Fast"]:
			var fast: bool = mode=="Fast"
			study.delay.value = 24 if fast else 15
			study.pull.value = 150 if fast else 65
			study.mass.value = 75 if fast else 125
			study.spring.value = 125 if fast else 75
		study.stop()
		worst = [INF,INF]
		where = [0.,0.]
		count = 0
		unexpected = 0
		near_lock = [false,false]
		var previous := sample(0.)
		for i in range(1,1001):
			var t := i*.001
			var value := sample(t)
			refine(t-.001,previous,t,value,5)
			previous = value
		# Probe the analytic impact times as well as the regular stroke grid.
		for t in [.69,1.]:
			var hit: Dictionary = study.sample_at(t)
			if hit.hit >= 0.:
				for dt in [0.,hit.peak_time,hit.release_time]:
					sample(minf(1.,hit.hit+dt))
		if mode=="Fast":
			var stop: Dictionary = study.sample_at(1.)
			if stop.travel != 4. or stop.tooth != 3: failed = true
			for t in [stop.hit,stop.hit+stop.peak_time,.92265625,.92275]:
				var clearance := sample(t)
				if clearance.x < -Probe.EPS or clearance.x > .000025: failed = true
		# Explicit regression envelopes in scene units for loaded contacts only.
		if unexpected or near_lock != [true,mode!="Pile"] or worst[0]<-Probe.EPS or worst[1]<-Probe.EPS:
			failed = true
		print(mode," samples ",count," minimum ",worst," phases ",where," near lock ",near_lock," other crossings ",unexpected)
	study.preset("Normal")
	study.inspect.button_pressed = true
	study.phase.value = 32.2
	if study.running or not study.readings.visible or not "Clear" in study.margins[0].text: failed = true
	study.inspect.button_pressed = false
	if study.rig.pallets[0].material_overlay != null or study.phase.step != 1.: failed = true
	study.queue_free()
	await process_frame
	quit(int(failed))
