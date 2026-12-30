extends SceneTree
## Fixed 60 Hz simulation, graphical wall time through frame_post_draw.
## Use only with a new disposable APPDATA and a separate output directory.
const Session = preload("res://machines/serena/SerenaSession.gd")
const Page = preload("res://machines/serena/SerenaPage.gd")
const Desks = {"Godiva":"res://Desk.tscn","Hilda":"res://machines/hilda/HildaDesk.tscn","Serena":"res://machines/serena/SerenaDesk.tscn"}
var desk
var rig
var machine
var name: String
var output: String
var frame_times := []
var key_times := []
var correction_times := []
var returns := []
var expected := []
var pending := []
var count := 0
var errors := 0
var frames := 0
var worst_action := ""
var last_action := ""
var slowest := 0
var phase := ""
var phase_times := {}
var trace := []
var return_updates := []

func _initialize():
	call_deferred("run")

func check(ok: bool, message: String):
	if not ok:
		if errors < 6: push_error(name+" "+message)
		errors+=1

func stats(label: String, values: Array):
	if values.is_empty(): return
	values.sort()
	var late := 0
	for n in values:
		if n > 16667: late+=1
	print(name," ",label," n=",values.size()," median_us=",values[values.size()/2]," p95_us=",values[ceili(values.size()*.95)-1]," max_us=",values[-1]," over16ms=",late)

func run():
	output=OS.get_environment("SHOTS")
	if OS.get_environment("HILDA_QA")!="isolated" or OS.get_environment("SERENA_TEST_PROFILE")!="isolated" or not DirAccess.dir_exists_absolute(output):
		quit(2)
		return
	root.size=Vector2i(1440,900)
	for id in Desks:
		if OS.get_environment("HILDA_ONLY")=="1" and id!="Hilda": continue
		name=id
		change_scene_to_file(Desks[id])
		for i in 8: await process_frame
		desk=current_scene
		desk.set_process(false)
		rig=desk.view if name=="Serena" else desk.machine
		if name=="Serena":
			machine=desk.mechanism
			desk.set_motor_power(true)
			machine.pitch=10
			machine.tick(1.)
			# A long mounted sheet exercises the normal compositor and reader.
			for row in 38:
				for col in 72:
					machine.impressions.append({"face":"a","position":-480+col*12,"line":row})
			machine.line=38.
			desk.refresh_display()
		else:
			rig.set_process(false)
			desk.writer.reset("Letter")
			desk.writer.data.seed=21719
			if name=="Godiva": desk.mechanism_audio.rng.seed=21719
			else: desk.strike_audio.rng.seed=21719
			desk.writer.data.touch=0.
			desk.writer.data.mechanical=false
			desk.sync() if name=="Godiva" else desk.refresh()
		for i in 10: await process_frame
		await exercise()
		desk.queue_free()
		for i in 10: await process_frame
	quit(int(errors!=0))

func exercise():
	return_updates.clear()
	frame_times.clear()
	key_times.clear()
	correction_times.clear()
	returns.clear()
	pending.clear()
	expected.clear()
	phase_times.clear()
	trace.clear()
	frames=0
	slowest=0
	count=machine.impressions.size() if name=="Serena" else 0
	var initial:=count
	var text := "the quick brown fox jumps over the lazy dog"
	for period in [10,6,5,6,8]:
		phase="typing"+str(period)
		for key in text:
			await advance(key,period)
		phase="correction"
		await advance("correct" if name=="Serena" else "\b",10)
		if name=="Serena": await advance("g",8,true)
		await advance("s",8)
		phase="return"
		await advance("\n",36)
	phase="drain"
	await advance("",24)
	check(pending.is_empty(),"Missing contact(s) "+str(pending.size()))
	check(count==initial+expected.size(),"Expected %d marks, got %d" % [expected.size(),count-initial])
	var marks: Array=machine.impressions if name=="Serena" else desk.writer.data.events
	for i in mini(expected.size(),marks.size()-initial):
		var mark: Dictionary=marks[i+initial]
		var face: String=mark.face if name=="Serena" else mark.input
		check(face==expected[i][0] and (mark.get("kind","")=="lift")==expected[i][1],"Impression order at "+str(i))
	stats("all",frame_times)
	stats("key_to_ink",key_times)
	stats("correction_to_ink",correction_times)
	stats("return_dispatch",returns)
	stats("return_update",return_updates)
	for key in phase_times: stats(key,phase_times[key])
	print(name," marks=",count-initial," expected=",expected.size()," peak=",worst_action)
	var log:=FileAccess.open(output+"/"+name+".csv",FileAccess.WRITE)
	log.store_line("frame,phase,action,frame_us,contact_us")
	for record in trace: log.store_line(record)
	log.close()
	save_results()
	if name=="Serena":desk.machine_audio.silence()
	elif name=="Godiva":desk.mechanism_audio.stop_all()
	else:desk.strike_audio.stop_all()
	var until:=Time.get_ticks_msec()+200
	while Time.get_ticks_msec()<until: await process_frame

func advance(key: String, duration: int, lift:=false):
	for i in duration:
		var start:=Time.get_ticks_usec()
		if i==0 and not key.is_empty():
			last_action=key if key!="\n" else "return"
			if key not in [" ","\n","\b","correct"]:
				expected.append([key,lift])
				pending.append([start,phase])
			if name=="Serena":
				desk.strike_key("return" if key=="\n" else "space" if key==" " else key)
			else:
				# Keep the simulated touch identical across hosts and builds.
				desk.writer.reset_gesture_history()
				if name=="Godiva":desk.type_char(key)
				else:
					desk.type_character(key)
			if key=="\n":returns.append(Time.get_ticks_usec()-start)
		if name=="Serena":
			desk._process(1./60.)
		else:
			rig._process(1./60.)
			if phase=="return":return_updates.append(Time.get_ticks_usec()-start)
			if name=="Godiva":desk._process(1./60.)
		await process_frame
		await RenderingServer.frame_post_draw
		var end:=Time.get_ticks_usec()
		var elapsed:=end-start
		frame_times.append(elapsed)
		if not phase_times.has(phase):phase_times[phase]=[]
		phase_times[phase].append(elapsed)
		if elapsed>slowest:
			slowest=elapsed
			worst_action=phase+" "+last_action+" "+str(frames)
		var ink_count: int=machine.impressions.size() if name=="Serena" else desk.writer.data.events.size()-desk.writer.pending_ink.size()
		var latency:=0
		while count<ink_count:
			count+=1
			if pending.is_empty():
				check(false,"Unexpected impression")
				break
			var item: Array=pending.pop_front()
			latency=end-int(item[0])
			key_times.append(latency)
			if item[1]=="correction":correction_times.append(latency)
		trace.append("%d,%s,%s,%d,%d"%[frames,phase,last_action,elapsed,latency])
		frames+=1

func save_results():
	var path: String
	var page: Image
	var restored: Image
	if name=="Serena":
		path=Session.AUTOSAVE_PATH
		check(desk.save_draft(),"Save")
		page=Page.render(desk.sheet,machine.impressions)
		var other=machine.get_script().new()
		var pages: Array[String]=[]
		check(Session.load_file(path,other,pages),"Reload")
		restored=Page.render(desk.sheet,other.impressions)
	else:
		path=desk.machine_profile.autosave_path
		if name=="Hilda":
			desk.save_draft()
			check(FileAccess.get_file_as_string(path)==JSON.stringify(desk.writer.data),"Save")
		else:
			check(desk.writer.save_file(path),"Save")
		page=desk.writer.export_image(false,1)
		var other=desk.writer.get_script().new(desk.machine_profile.load_manifest(),desk.machine_profile)
		check(other.load_file(path),"Reload")
		restored=other.export_image(false,1)
		check(desk.writer.raster.get_data()==page.get_data(),"Live sheet differs from export")
	check(page.get_data()==restored.get_data(),"Reloaded page differs")
	page.save_png(output+"/"+name+".png")
	var copy:=FileAccess.open(output+"/"+name+".json",FileAccess.WRITE)
	copy.store_buffer(FileAccess.get_file_as_bytes(path))
	copy.close()
	print(name," saved ",page.get_size()," errors=",errors)
