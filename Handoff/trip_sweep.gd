extends SceneTree
var m
func _initialize(): call_deferred("run")
func cap(n, yaw, tilt, zoom, off):
	m.yaw=yaw; m.tilt=tilt; m.zoom=zoom; m.inspection.offset=off
	m.update_camera()
	for i in 3: await process_frame
	m.view.get_texture().get_image().save_png(OS.get_environment("SHOTS")+"/g-"+n+".png")
func run():
	root.size=Vector2i(1600,1000)
	var desk=load("res://Desk.tscn").instantiate(); root.add_child(desk)
	for i in 3: await process_frame
	m=desk.machine
	m.set_process(false)
	var check=preload("res://ActionGrabChecks.gd")
	var esc=preload("res://Escapement.gd")
	var w=desk.writer
	w.reset()
	m.set_cut(true)
	desk.sync()
	m._process(.5)
	for key in w.meta.bars:
		var bar=w.meta.bars[key]
		var back=esc.return_depth(bar)
		assert(back>0 and back<bar.trip_fraction)
		assert(absf(esc.bar_throw(bar,bar.trip_fraction))<.0001)
		assert(absf(esc.bar_throw(bar,1.)-1.)<.0001)
		assert(absf(2.*esc.radius_mm(bar)*sin(absf(bar.angle)*(bar.trip_fraction-back)/2.)-13.5)<.001)
	var origin=m.travel
	var col=w.data.col
	assert(check.grab(m,"Typebar L"))
	var back=esc.return_depth(w.meta.bars.L)
	for d in [0.,.96,1.,back+.04,.97,back-.04,.45]:
		check.pull(m,d)
		print(d," actual ",m.action_grabs.depth," mm ",(origin-m.travel)*100.)
		if d>back:assert(absf(origin-m.travel-.004)<.0001)
		if d==back-.04:assert(.004<origin-m.travel and origin-m.travel<.025)
		if d==.45:assert(absf(origin-m.travel-.025)<.0001)
		m.update_camera()
		for i in 3:await process_frame
		m.view.get_texture().get_image().save_png(OS.get_environment("SHOTS")+"/trip"+str(d)+".png")
	check.release(m)
	assert(w.data.col==col+1 and w.data.events.size()==1)
	m.set_cut(false)
	m._process(.5)
	for i in 3:await process_frame
	m.view.get_texture().get_image().save_png(OS.get_environment("SHOTS")+"/tripcase.png")
	print("TRIP_OK ",w.meta.bars.size())
	quit()
