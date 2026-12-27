extends "pointer.gd"

func run():
	if OS.get_environment("SERENA_TEST_PROFILE") != "isolated":
		quit(2)
		return
	desk = Desk.instantiate()
	root.add_child(desk)
	set_current_scene(desk)
	await process_frame
	await process_frame
	desk.set_process(false)
	view = desk.view
	machine = desk.mechanism
	desk.locate(0)
	desk.set_motor_power(true)
	machine.tick(1)
	choose_view(view.DETENT_VIEW)
	check(view.camera.cull_mask == 1 << (view.DETENT_LAYER - 1), "The contact close-up has a dedicated layer")
	for key in "mwztj":
		desk.strike_key(key)
		machine.tick(1)
		desk.seek(machine.timing("contact"))
		desk.refresh_display()
		check(desk.selector_readout.text.begins_with("Tilt detent seated · Rotate detent seated\n"), "Both stops seat at impact for " + key)
		check(desk.selector_readout.text.contains("%s key · Lowercase · Typeface %s" % [key.to_upper(), key]),
			"Replay identifies the lowercase key and typeface at contact")
		if key in ["m", "w"]:
			check_slow_takeup(key)
		if key == "w":
			desk.rotate_offset_preview.button_pressed = true
			check(desk.selector_readout.text.contains("Preview at contact: M"),
				"One tooth wraps from the lowercase half into the uppercase half")
			desk.rotate_offset_preview.button_pressed = false
		check(view.clutch_labels.active_parts.get("DetentTiltTip") and view.clutch_labels.active_parts.get("DetentRotateTip"), "Both tip callouts follow contact")
		for id in ["DetentTiltTip", "DetentRotateTip", "DetentCam"]:
			var anchor: Vector3 = view.parts[id].global_position
			check(view.camera.is_position_in_frustum(anchor), "Camera contains " + id + " on " + key)
		desk.seek(1.0)
		desk.refresh_display()
		check(desk.selector_readout.text.begins_with("Tilt detent clear · Rotate detent clear\n"), "Both stops release after " + key)
		desk.stop_replay()
	choose_view(view.Overview.MODE)
	check(machine.impressions.size() == 5, "Five live impressions across five replay inspections")
	choose_view(view.DETENT_VIEW)
	machine.set_shift(true)
	machine.tick(1)
	desk.strike_key("t")
	machine.tick(1)
	desk.seek(machine.timing("contact"))
	desk.refresh_display()
	check(desk.selector_readout.text.contains("T key · Uppercase · Typeface T"),
		"Replay uses the case recorded at selection")
	var saved_marks: Array = machine.impressions.duplicate(true)
	var element: Node3D = view.parts["Rotate"]
	desk.seek(0.0)
	desk.refresh_display()
	var home_basis := element.basis
	desk.rotate_offset_preview.button_pressed = true
	check(not element.basis.is_equal_approx(home_basis),
		"The indexing error is visible before the selector starts moving")
	desk.rotate_offset_preview.button_pressed = false
	desk.seek(machine.timing("contact"))
	desk.refresh_display()
	var healthy_basis := element.basis
	check(desk.rotate_offset_preview.visible, "The offset toggle appears during print replay")
	desk.rotate_offset_preview.button_pressed = true
	check(desk.selector_readout.text.contains("Preview at contact: N"),
		"One tooth moves the model from uppercase T to uppercase N")
	var nominal_trace: String = desk.selector_trace(machine.last, 0.0)
	var offset_trace: String = desk.selector_trace(machine.last, 1.0)
	check(nominal_trace.contains(",\"t\",upper,\"T\",\"T\",1,0,1.00000,0.00000,11.00000,1.00000,1.00000"),
		"The trace records the nominal T address and seated detents")
	check(offset_trace.contains(",\"t\",upper,\"T\",\"N\",1,0,1.00000,0.00000,12.00000,1.00000,1.00000"),
		"The trace separates selector effort from the displaced head")
	check(offset_trace.split("\ncontact,").size() == 2, "The exact contact phase appears once")
	check(desk.selector_readout.text.begins_with("Tilt detent seated · Rotate detent seated\n"),
		"The full-tooth comparison leaves both detents seated at contact")
	check(not element.basis.is_equal_approx(healthy_basis), "The preview changes the element pose")
	check(machine.impressions == saved_marks and machine.last.face.glyph == "T",
		"The comparison leaves the actual cycle and paper intact")
	for step in [-5,-4,3]:
		var expected: String = {-5:"X",-4:"U",3:"K"}[step]
		desk.rotate_offset_amount.value = step
		check(desk.selector_readout.text.contains("Preview at contact: "+expected),"T replay at "+str(step))
		check(desk.offset_contact_face(machine.last.face,0,step)==expected.to_lower(),"Lowercase t replay")
		check(desk.selector_trace(machine.last,step).contains("multi_tooth_offset"),"Distinguish multi-tooth trace")
		check(machine.impressions==saved_marks,"Replay must not overwrite typing")
	var negative_basis: Basis
	for offset in [-0.25, 0.25]:
		desk.rotate_offset_amount.value = offset
		check(desk.selector_readout.text.contains("%+.2f teeth" % offset) and desk.selector_readout.text.contains("Blocked at"),
			"Fractional offsets show a signed displacement and leave capture unresolved")
		check(not desk.selector_readout.text.contains("Preview at contact:"),
			"Fractional offsets do not predict a glyph")
		var fractional: String = desk.selector_trace(machine.last, offset)
		check(fractional.contains(",\"T\",,1,0,1.00000,0.00000,%.5f,1.00000,1.00000,fractional_rotate_offset" % (11.0 + offset)),
			"The trace records signed head displacement and omits the contact glyph")
		if offset < 0:
			negative_basis = element.basis
		else:
			check(not element.basis.is_equal_approx(negative_basis), "Opposite offsets lead to distinct head poses")
	check(machine.impressions == saved_marks, "Fractional preview leaves the document intact")
	desk.stop_replay()
	desk.refresh_display()
	check(not desk.rotate_offset_preview.visible and not desk.rotate_offset_preview.button_pressed,
		"Returning to live view removes the preview")
	check(desk.impressions_panel.visible and not desk.spring_plot.visible,"Live sheet restored")
	check(not desk.copy_selector_trace.visible, "The trace control appears only in print replay")
	var seen := {}
	for ms in range(0,361,5):
		var trial = desk.release_sample(ms)
		var r = machine.capture_result(trial,4)
		var mark = desk.offset_contact_face(trial.face,0,r.delta) if r.seated else "?"
		if not seen.has(mark): seen[mark] = ms
		check(machine.capture_result(trial,0).outcome=="correct","Reference returns to t")
		check(machine.capture_result(trial,3).delta==11,"Detached stays shifted")
	print("First pause in ms for each predicted t substitution ",seen)
	for mark in ["U","X","k","?","t"]:
		check(seen.has(mark),"Reachable "+mark)
	check(not seen.has("u"),"Release alone cannot reach lowercase u")
	var combined := {}
	for ms in range(0,2201,10):
		var trial = desk.release_sample(ms)
		var upper = machine.capture_result(trial.upper_sample,5,-4.)
		check(upper.seated and desk.offset_contact_face(trial.upper_sample.face,1,upper.delta)=="U","Fixed offset at uppercase T")
		var r = machine.capture_result(trial,5,-4.)
		if r.seated:
			var mark = desk.offset_contact_face(trial.face,0,r.delta)
			if not combined.has(mark): combined[mark]=ms
	print("Combined first pause in ms ",combined)
	for mark in ["u","k","X"]:
		check(combined.has(mark),"Combined faults reach "+mark)
	check_fastest_return()
	var scale_model = desk.ScaleBench
	check(is_equal_approx(scale_model.ratio(0.),2.),"Two parallel tape spans")
	for angle in [-10.,0.,10.]:
		# Virtual work: unit angular motion gives axle velocity (1,0.2).
		var work_ratio = 2./(cos(deg_to_rad(angle))-.2*sin(deg_to_rad(angle)))
		check(absf(work_ratio-scale_model.ratio(angle))<.00001,"Lever virtual work")
		var weak = scale_model.predict(.5,0.,angle)
		var rub = scale_model.predict(1.,.5,angle)
		check(weak.valid and rub.valid and weak.force==rub.force,"Single force ambiguity")
		check(absf(weak.force/work_ratio-weak.tension)<.00001,"Invert scale reading")
	check(not scale_model.predict(.5,.5,0.).valid,"No static reading on stalled return")
	check(scale_model.band(scale_model.LOW)=="within" and scale_model.band(scale_model.HIGH)=="within","IBM inclusive endpoints")
	check(scale_model.band(8.)=="below" and scale_model.band(9.)=="above","Outside band")
	check(absf(scale_model.REFERENCE-8.61843)<.0001,"Reference newtons")
	desk.scale_test()
	var fields = desk.release_dialog.find_children("*","SpinBox",true,false)
	var units = desk.release_dialog.find_children("*","OptionButton",true,false)[0]
	var entry = desk.release_dialog.find_children("*","LineEdit",true,false).filter(func(node): return node.placeholder_text=="Optional")[0]
	for index in 3:
		units.select(index)
		entry.text = ["1.95","8.674","885"][index]
		entry.text_changed.emit(entry.text)
		check(desk.release_dialog.find_children("*","Label",true,false).any(func(l): return l.text.contains("within IBM band")),"Unit conversion")
	fields[1].value = 100
	check(desk.release_dialog.find_children("*","Label",true,false).any(func(l): return l.text.contains("Model stalled")),"Show stalled model")
	desk.release_dialog.hide()
	desk.release_dialog.queue_free()
	for loss in [0.,.25,.5,.75,.95]:
		for following in [false,true]:
			var weak = desk.keyboard_report(["weak",1.-loss,0.,0],following)
			var drag = desk.keyboard_report(["uniform",1.,0.,0,loss],following)
			check(weak.faces==drag.faces and weak.times==drag.times,"Matched torque keyboard comparison")
		var difference = machine.outward_midpoint(5,1.,loss)-machine.outward_midpoint(5,1.-loss,0.)
		check(absf(difference-2.*loss)<.00001,"Opposed torque contrast")
		for pull in [1.-loss,1.]:
			var drag = loss if pull==1. else 0.
			var a = machine.torque_pair(pull,drag,5.)
			var b = machine.torque_pair(pull,drag,15.)
			var fit = machine.infer_torque(a,b)
			check(absf(fit.pull-pull)<.00001 and absf(fit.friction-drag)<.00001,"Recover pull and drag")
			check(machine.infer_torque(a,a).is_empty(),"Two speeds required")
	check(not machine.torque_pair(1.,.999,1.).valid,"Cannot break away")
	check(not machine.torque_pair(.1,0.,100.).valid,"Tape cannot push")
	check(not machine.torque_pair(.5,0.,0.).valid,"Exclude stiction")
	desk.torque_test()
	var loss_slider = desk.release_dialog.find_children("*","HSlider",true,false)[0]
	loss_slider.value = 95
	loss_slider.value = 0
	desk.release_dialog.hide()
	desk.release_dialog.queue_free()
	for following in [false,true]:
		for config in desk.KEYBOARD_CASES:
			var result = desk.keyboard_report(config,following)
			print("Keys ",following," ",config[0]," ",result.correct," ",result.wrong," ",result.blocked," ",result.times)
			check(result.faces.size()==88 and result.correct+result.blocked+result.wrong==88,"All faces tested")
			var fine = desk.keyboard_report(config,following,.00001)
			check(result.faces==fine.faces,"Capture convergence "+config[0])
			for i in 2:
				var ms: float = result.times[i]
				check(is_inf(fine.times[i]) if is_inf(ms) else absf(ms-fine.times[i])<.15,"Timing convergence "+config[0])
			if config[0] in ["Fully repaired","Weak pull","Rub only"]: check(result.correct==88,"All faces restored")
			if config[0]=="Weak pull": check(result.times[0]>28. and result.times[0]==result.times[1],"Weak in both cases")
			if config[0]=="Rub only": check(result.times[1]-result.times[0]>1.,"Local drag asymmetry")
			if config[0]=="Fully repaired":
				for pair in result.faces:
					var glyphs = pair.split(" → ")
					check(glyphs[0]==glyphs[1],"Glyph match "+pair)
	var bench_sample = desk.release_sample(53)
	for mask in 8:
		var report = desk.repair_report(bench_sample,bool(mask&1),bool(mask&2),bool(mask&4))
		print("Repair ",mask," ",report)
		if mask==0: check(report.marks==["U X","U k","U u"],"Reproduce baseline")
		if mask in [5,6,7]:
			check(report.correct==151 and report.returned==151 and report.blocked==0,"Correct after transport and index repair")
		else: check(report.correct<151,"Incomplete repair")
	desk.repair_test()
	var actions = desk.release_dialog.find_children("*","Button",true,false)
	for title in ["Apply all repairs","Reset fault"]:
		for action in actions:
			if action.text==title: action.pressed.emit()
		var pointer = desk.release_dialog.find_children("*","Control",true,false).filter(func(node): return node.get_script()==desk.IndexDial)
		check(pointer.size()==1 and pointer[0].readings[2]==(0. if title=="Apply all repairs" else -4.),"Repair controls "+title)
	desk.release_dialog.hide()
	desk.release_dialog.queue_free()
	for ms in [53,69,96]:
		var sample = desk.release_sample(ms)
		var hit = machine.rub_return(ms,.49,1,-4.,30.)
		var glyph = desk.offset_contact_face(sample.face,0,hit.delta)
		print("Pulley rub ",ms," ms -> ",glyph," travel ",hit.travel," recovery ms ",hit.eta*1000.)
		check(hit.seated and glyph=={53:"X",69:"k",96:"u"}[ms],"Rub capture")
		check(hit.eta<=.03 and hit.after==-4.,"Rapid return after rub")
		check(machine.rub_return(ms,.49,1,-4.,30.,0.).tooth==-4,"Remove rough arc")
		check(machine.rub_return(ms,.49,3,-4.,5000.).after==7.,"Detached spring")
	check(machine.rub_return(5000,.496,1,-4.,5000.).after==7.,"Static friction persists")
	check(machine.rub_return(53,.48,1,-4.,30.).tooth==-4,"Lower resistance clears sooner")
	check(machine.rub_return(53,.49,1,-4.,30.,1.).travel<1.,"Wider rub still engaged")
	var torque_windows := {}
	for step in range(4800,5001):
		var hit = machine.rub_return(53,step*.0001,1,-4.,30.)
		if hit.seated and hit.after==-4. and hit.tooth==6:
			torque_windows[step] = true
	print("Rapid X at 53 ms, sliding torque in basis points ",torque_windows.keys())
	check(torque_windows.has(4900) and torque_windows.size()<10,"Rub is sensitive to torque")
	for ms in [0,30,46,50,53,69,96]:
		var hit = machine.rub_return(ms,.49,1,-4.,0.)
		check(hit.after==hit.end_angle and hit.eta>=0.,"Cycle end is continuous")
		check(absf(machine.rub_return(ms,.49,1,-4.,hit.eta*1000.+.01).after+4.)<.0001,"Arrival time")
	var windows := {}
	for step in 1501:
		var hit = machine.delayed_return(step*.1,100,1,-4.,30.)
		if not hit.seated or hit.after!=-4.: continue
		if not windows.has(hit.tooth): windows[hit.tooth] = [step,step]
		windows[hit.tooth][1] = step
	print("Fast capture intervals in tenths of ms by tooth ",windows)
	check(windows.has(6) and windows.has(3) and windows.has(-4),"Fast return sweep")
	for ms in [80,93,120]:
		var sample = desk.release_sample(ms)
		var hit = machine.delayed_return(ms,100,1,-4.,30.)
		var glyph = desk.offset_contact_face(sample.face,0,hit.delta)
		print("Delayed release ",ms," ms -> ",glyph," recovery ms ",hit.eta*1000.)
		check(hit.seated and glyph=={80:"X",93:"k",120:"u"}[ms],"Delayed capture")
		check(hit.after==-4. and hit.eta<=.03,"Fast return to biased home")
		check(machine.delayed_return(ms,0,1,-4.,30.).tooth==-4,"No hold control")
		check(machine.delayed_return(ms,100,3,-4.,5000.).after==7.,"No torque control")
		check(machine.delayed_return(ms+20,120,1,-4.,30.).entry==hit.entry,"Depends on relative time")
		if ms<120:
			check(hit.end_angle>-4. and machine.delayed_return(ms,100,1,-4.,hit.eta*1000.-.1).after>-4.,"Finite return")
	check(machine.delayed_return(0,200,1,-4.,100.).after==7.,"Still bound after withdrawal")
	check(not machine.delayed_return(83,100,1,-4.,30.).seated,"Between notches")
	var dial = desk.IndexDial
	check(dial.clock_text(0.)=="12:00" and dial.clock_text(11.)=="6:00","Normal case indices")
	check(dial.clock_text(-4.)=="2:11" and dial.clock_text(7.)=="8:11","Biased case indices")
	var marker = view.parts.TypeElement.get_node("ElementIndexTriangle")
	for n in [0,-4,7]:
		view.rotate_part("Rotate",Vector3.UP,n*360./22.)
		var tip = marker.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX][0]
		var local = view.parts.Tilt.to_local(marker.to_global(tip))-view.parts.Tilt.to_local(marker.global_position)
		check(absf(wrapf(rad_to_deg(atan2(local.x,-local.z))-dial.degrees(n),-180.,180.))<.01,"3D marker matches clock")
	for ms in [75,620,2000]:
		var trial = desk.release_sample(ms)
		var r = machine.capture_result(trial,5,-4.)
		var mark = desk.offset_contact_face(trial.face,0,r.delta)
		check(r.seated and mark=={75:"X",620:"k",2000:"u"}[ms],"Joint strike example")
		var end = machine.index_after(trial,5,-4.,0.)
		var settled = machine.index_after(trial,5,-4.,2.)
		var eta = (end+4.)*.065/(.01*36.)
		print("T -> U, t -> ",mark," at ",ms," ms, end ",dial.clock_text(end)," settled ",dial.clock_text(settled)," after ",roundi(eta*1000.)," ms")
		check(is_equal_approx(settled,-4.) and machine.index_after(trial,5,-4.,5.)==settled,"Stable after two seconds")
		check(machine.index_after(trial,5,-4.,.1)>-4. if ms<2000 else is_equal_approx(end,-4.),"Slow recovery or already home")
		check(machine.index_after(trial,3,-4.,10.)==7.,"Detached cannot wind back")
		check(is_equal_approx(machine.index_after(trial.upper_sample,5,-4.,2.),7.),"Uppercase remains opposite")
	check(machine.impressions==saved_marks,"Bench isolated from the live sheet")
	choose_view(0)
	check(view.camera.cull_mask == 1, "Free camera restored")
	if failures == 0: print("SERENA_DETENT_VIEW_OK")
	quit(1 if failures else 0)

func check_slow_takeup(key: String):
	var contact: float = machine.timing("contact")
	var cycle: Dictionary = machine.last
	var nominal: Dictionary = machine.pose(cycle, contact)
	var preview: float = desk.slow_takeup_angle(cycle, contact)
	if key == "m":
		check(preview > nominal.rotate, "Spring-driven negative selection lags the tape at contact")
	else:
		check(is_equal_approx(preview, nominal.rotate), "Tape-driven positive selection reaches its target")
		check(desk.slow_takeup_angle(cycle, 1.0) > 0.0, "Spring-driven restoration still lags at cycle end")
	var head: Node3D = view.parts["Rotate"]
	desk.slow_takeup_preview.button_pressed = true
	check(desk.spring_plot.visible and desk.spring_setting.visible,"Spring comparison controls available")
	check(not desk.impressions_panel.visible,"Inspection uses reader space")
	check(desk.selector_trace(cycle,0.,true).contains("slack_teeth,tape_tension_relative"),"Spring CSV header")
	for setting in machine.Selector.PRELOAD.size():
		desk.spring_setting.select(setting)
		desk.refresh_display()
		check(desk.selector_readout.text.contains("Slack") and desk.selector_readout.text.contains("Tension"),"Replay load display")
	desk.spring_setting.select(2)
	desk.refresh_display()
	var contact_pose := head.basis
	check(desk.selector_readout.text.contains("Preview at contact:") or desk.selector_readout.text.contains("Blocked at"), "Spring preview reports capture")
	check(desk.selector_trace(cycle, 0.0, true).contains("illustrative_slow_takeup"), "The trace identifies the qualitative preview")
	desk.seek(0.0)
	desk.refresh_display()
	check(is_zero_approx(desk.slow_takeup_angle(cycle, 0.0)), "Slow take-up starts at the nominal home")
	desk.seek(contact)
	desk.refresh_display()
	check(head.basis.is_equal_approx(contact_pose), "The head pose does not depend on scrub direction")
	desk.slow_takeup_preview.button_pressed = false

func check_fastest_return():
	const Capture = preload("res://machines/serena/SerenaCapture.gd")
	var spec: Dictionary = machine.specification
	var timing: Dictionary = spec.timing
	var entry := Capture.entry_time(timing)
	var release := lerpf(timing.rotate_detent_clear,timing.rotate_detent_release,
		inverse_lerp(timing.rotate_detent_start,timing.detent_end,entry))
	# X at +6 with a -4 bias requires +10 teeth remaining within skirt play.
	# No pause after Shift gives the fastest possible constant return rate.
	var elapsed: float = spec.shift_seconds + entry*spec.cycle_seconds
	var remaining := 10.0-Capture.PLAY
	var rate := (11.0-remaining)/elapsed
	var bound: float = remaining/rate-(1.0-release)*spec.cycle_seconds
	var fastest := INF
	for i in range(1,30001):
		var speed := i/1000.0
		var residual := maxf(0.,11.-speed*elapsed)
		var hit := Capture.decide(residual-4.,0)
		if hit.seated and hit.tooth==6:
			fastest = minf(fastest,residual/speed-(1.-release)*spec.cycle_seconds)
	check(bound>.1 and absf(fastest-bound)<.001,"X recovery bound agrees with rate sweep")
	print("Earliest full recovery after X (ms) ",bound," sweep ",fastest)
