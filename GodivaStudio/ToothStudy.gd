extends RefCounted
const Escape=preload("res://Escapement.gd")

static func open(desk,m):
	var dialog=AcceptDialog.new()
	desk.settings.add_child(dialog)
	dialog.title="Godiva  •  One tooth of the escapement"
	dialog.confirmed.connect(dialog.queue_free)
	dialog.canceled.connect(dialog.queue_free)
	var box=VBoxContainer.new()
	dialog.add_child(box)
	var stage=SubViewportContainer.new()
	stage.custom_minimum_size=Vector2(570,226)
	stage.stretch=true
	box.add_child(stage)
	var view=SubViewport.new()
	view.own_world_3d=true
	view.msaa_3d=Viewport.MSAA_4X
	stage.add_child(view)
	var camera=Camera3D.new()
	view.add_child(camera)
	camera.projection=Camera3D.PROJECTION_ORTHOGONAL
	camera.size=.355
	camera.position=Vector3(.087,.936,0.)
	camera.current=true
	var environment=Environment.new()
	environment.background_mode=Environment.BG_COLOR
	environment.background_color=Color("#1b302a")
	environment.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color=Color.WHITE
	environment.ambient_light_energy=.7
	camera.environment=environment
	var light=DirectionalLight3D.new()
	view.add_child(light)
	light.light_energy=.52
	light.rotation_degrees=Vector3(-24,-32,0)
	var names=[Escape.WHEEL,"escape:fixed",m.escapement.loose_id]
	var pieces=[]
	for i in 3:
		var item=MeshInstance3D.new()
		item.mesh=m.parts[names[i]]
		var material=StandardMaterial3D.new()
		material.albedo_color=Color(["#9da7ac","#f5b452","#66c8dc"][i])
		item.material_override=material
		view.add_child(item)
		pieces.append(item)
	# A display-only witness on one tooth makes a complete pitch visible.
	var marker=MeshInstance3D.new()
	var dot=SphereMesh.new()
	dot.radius=.005
	dot.height=.010
	marker.mesh=dot
	var paint=StandardMaterial3D.new()
	paint.albedo_color=Color("#ca3830")
	marker.material_override=paint
	pieces[0].add_child(marker)
	marker.position=Vector3(.11,.85,-.999)
	var material_flex=ShaderMaterial.new()
	material_flex.shader=Shader.new()
	material_flex.shader.code="""shader_type spatial;
	uniform vec2 tip;
	uniform vec2 damage[18];
	varying vec2 scar;
	uniform float displacement;
	varying float bend;
	void vertex(){
		vec2 r=VERTEX.xy-vec2(0.11,0.944);
		float radius=length(r);
		float near_tip=smoothstep(0.988,0.999,dot(r/max(radius,0.00001),tip));
		bend=near_tip*smoothstep(0.103,0.130,radius);
		float pitch=6.28318530718/18.;
		float index=floor(-atan(r.x,-r.y)/pitch+0.5);
		vec2 axis=vec2(-sin(index*pitch),-cos(index*pitch));
		float local=smoothstep(0.988,0.999,dot(r/max(radius,0.00001),axis));
		vec2 loss=damage[int(mod(index+18.,18.))];
		scar=loss*local*smoothstep(0.103,0.130,radius);
		float a=(displacement*bend+scar.x+scar.y)/0.130;
		VERTEX.xy+=mat2(vec2(cos(a),-sin(a)),vec2(sin(a),cos(a)))*r-r;
	}
	void fragment(){
		ALBEDO=mix(vec3(0.338,0.386,0.414),vec3(1.0,0.19,0.025),bend*clamp(displacement*1800.0,0.,1.));
		ALBEDO=mix(ALBEDO,vec3(0.80,0.18,0.38),clamp(scar.y*350000.,0.,0.85));
		ALBEDO=mix(ALBEDO,vec3(0.32,0.10,0.04),clamp(scar.x*65000.,0.,0.75));
		ROUGHNESS=0.48;
	}"""
	pieces[0].material_override=material_flex
	var detail=HBoxContainer.new()
	box.add_child(detail)
	var mode=OptionButton.new()
	for title in ["Whole stroke","Fixed impact","Movable impact"]:mode.add_item(title)
	detail.add_child(mode)
	var number=SpinBox.new()
	number.min_value=1
	number.max_value=18
	number.prefix="Tooth"
	number.custom_minimum_size.x=122
	detail.add_child(number)
	var amplify=CheckButton.new()
	amplify.text="Flex ×12"
	detail.add_child(amplify)
	var info=Label.new()
	box.add_child(info)
	var slider=HSlider.new()
	slider.max_value=100
	box.add_child(slider)
	var controls=HBoxContainer.new()
	box.add_child(controls)
	for pair in [["Rest",0],["Transfer",50],["Next tooth",100]]:
		desk.btn(controls,pair[0],func():
			mode.select(0)
			slider.value=pair[1]
			slider.value_changed.emit(slider.value))
	var reverse=CheckButton.new()
	reverse.text="Rear view"
	controls.add_child(reverse)
	reverse.toggled.connect(func(back):
		camera.position.z=-2.02 if back else 0.
		camera.rotation.y=PI if back else 0.)
	var gauge=Control.new()
	gauge.custom_minimum_size.y=24
	gauge.mouse_filter=Control.MOUSE_FILTER_IGNORE
	box.add_child(gauge)
	var gauge_state={"values":Vector2.ZERO}
	gauge.draw.connect(func():
		var v:Vector2=gauge_state.values
		var unit=(gauge.size.x-20.)/2.8
		var zero=10.+unit*.3
		for line in [0.,.4,2.5]:
			var x=zero+line*unit
			gauge.draw_line(Vector2(x,0),Vector2(x,24),Color.GRAY)
		gauge.draw_line(Vector2(zero,7),Vector2(zero+v.x*unit,7),Color("#e5b557"),3.)
		gauge.draw_circle(Vector2(zero+v.x*unit,7),4.,Color("#e5b557"))
		gauge.draw_line(Vector2(zero,18),Vector2(zero+v.y*unit,18),Color("#84d9e4"),3.)
		gauge.draw_circle(Vector2(zero+v.y*unit,18),4.,Color("#84d9e4")))
	var loads=HBoxContainer.new()
	box.add_child(loads)
	var tension=SpinBox.new()
	tension.custom_minimum_size.x=130
	tension.min_value=0.
	tension.max_value=8.
	tension.step=.1
	tension.value=m.escapement.settings[3]
	tension.prefix="Pull"
	tension.suffix="N"
	loads.add_child(tension)
	var spring=SpinBox.new()
	spring.custom_minimum_size.x=181
	spring.max_value=200
	spring.step=5
	spring.value=100
	spring.prefix="Dog spring"
	spring.suffix="%"
	loads.add_child(spring)
	var push=Button.new()
	push.text="Hold to push back"
	loads.add_child(push)
	var history=m.escapement.material_study
	var test=HBoxContainer.new()
	box.add_child(test)
	var grade=OptionButton.new()
	for preset in ["600 MPa yield","420 MPa yield","300 MPa yield"]:
		grade.add_item(preset)
	grade.select([600.,420.,300.].find(history.strength))
	test.add_child(grade)
	var slip=SpinBox.new()
	slip.prefix="Slip"
	slip.suffix="%"
	slip.value=history.slip*100.
	slip.custom_minimum_size.x=130
	slip.tooltip_text="Assumed sliding fraction of projected wheel motion under load. Zero isolates bending."
	test.add_child(slip)
	slip.value_changed.connect(func(v):history.slip=v*.01)
	grade.tooltip_text="Assumed yield strength. Peak stress is an elastic trial at the tooth root. Reset before comparing materials."
	var summary=Label.new()
	summary.add_theme_font_size_override("font_size",14)
	summary.tooltip_text="Face is peak normal force over maximum projected area. Above hardness, local yielding is unresolved. Brown shows worst track wear, pink shows residual root bend."
	var note=Label.new()
	note.text="* Outside model range (>3 GPa). Wear and set are experimental.\nFace uses elastic load at max flex. Hover for energy and area."
	note.add_theme_font_size_override("font_size",13)
	box.add_child(summary)
	box.add_child(note)
	var profile=CheckBox.new()
	# The baseline drive remains available for comparison.
	profile.tooltip_text="Elastic half-space comparison only. Assumes two steel surfaces and the same damping ratio. Reset before comparing wear."
	var rate_row=HBoxContainer.new()
	box.add_child(rate_row)
	rate_row.add_child(profile)
	profile.text="Profile stiffness"
	var rates=Label.new()
	rates.add_theme_font_size_override("font_size",14)
	rate_row.add_child(rates)
	var panel=AcceptDialog.new()
	panel.title="Godiva   ·   Escapement materials"
	dialog.add_child(panel)
	var reading=Label.new()
	panel.add_child(reading)
	desk.btn(rate_row,"Materials",func():panel.popup_centered())
	var curves=history.profile_curves()
	var specimen=func():
		var d=Escape.Drive.new()
		if profile.button_pressed:d.curves=curves
		history.configure(d,int(number.value)-1)
		d.pull=tension.value
		d.return_scale=spring.value*.01
		return d
	var wheel=m.carriage_rig.spec.rollers[Escape.WHEEL]
	var pivot=m.vec(wheel[1])
	var state={"push":false,"play":null}
	var draw=func(value):
		var drive=specimen.call()
		var damage=PackedVector2Array()
		for n in 18:damage.append(Vector2(history.wear[n],history.set_mm[n])*.01)
		material_flex.set_shader_parameter("damage",damage)
		var time=value*.0004 if value<=50. else .020+(value-50.)*.0016
		var impact=-1.
		if mode.selected>0:
			var probe=specimen.call()
			probe.cycle(.100)
			impact=probe.impact_time[mode.selected-1]
			time=impact-.00020+value*.00002 if impact>=0. else .100
		drive.cycle(time)
		push.disabled=not drive.seated
		if state.push:
			drive.speed=0.
			drive.tick(.045,10.)
		gauge_state.values=Vector2(drive.rack,drive.wheel)
		gauge.queue_redraw()
		var t=drive.pose()
		var index_angle=wheel[3]*drive.tooth
		# Magnify the hub deflection too so the contact tip stays seated.
		var display_travel=drive.wheel+drive.compression*(11. if amplify.button_pressed else 0.)
		var spin=Basis(m.vec(wheel[2]).normalized(),index_angle+wheel[3]*display_travel/2.5)
		marker.position=pivot+Basis(Vector3.BACK,-index_angle-wheel[3])*Vector3(0,-.094,.011)
		var tip_angle=-index_angle-wheel[3]
		material_flex.set_shader_parameter("tip",Vector2.DOWN.rotated(tip_angle)*-1.)
		material_flex.set_shader_parameter("displacement",drive.compression*.130*wheel[3]/2.5*(12. if amplify.button_pressed else 1.))
		pieces[0].transform=Transform3D(spin,pivot-spin*pivot)
		pieces[1].transform=Escape.dog(t,true)
		pieces[2].transform=Escape.dog(t,false)
		var phase="In motion"
		if drive.compression>0.:phase="Contact"
		if drive.wheel==0.:phase="Rest" if value==0 else "Insufficient pull"
		elif drive.seated and drive.second:phase="Movable dog holds"
		elif drive.seated and not drive.second:phase="Fixed dog holds"
		info.text="%s    •    %.2f tooth    •    Stop load %.2f N\nRack (top) %.2f mm     Wheel %.2f mm     Play %.2f mm" % [phase,drive.wheel/2.5,drive.lock_force,drive.rack,drive.wheel,drive.wheel-drive.rack]
		var i=drive.contact_index
		var status="%.2f ms" % (drive.elapsed*1000.)
		if mode.selected>0 and impact<0.:status="No impact"
		elif drive.speed<-.01:status+=" recoil"
		info.text+="\n%s   •   Flex %.1f µm   •   Peak %.1f µm   •   Rebound %.1f µm" % [status,drive.compression*1000.,drive.peak[i]*1000.,drive.rebound[i]*1000.]
		var rows=PackedStringArray()
		var details=PackedStringArray()
		var values=PackedStringArray()
		for k in 2:
			var n=(drive.tooth+1)%18
			var label="Fixed" if k==0 else "Movable"
			var stress=history.stress(drive.max_load[k],n)
			var result="Wear %.2f µm   Set %.3f µm" % [history.tracks[k][n]*1000.,history.set_mm[n]*1000.]
			if history.beyond[n]==1:result="Plastic limit exceeded"
			if history.beyond[n]==2:result="Profile limit exceeded"
			var x=drive.peak[k]
			values.append("%.2f" % (drive.elastic(k,x)/x*.001) if x>0. else "—")
			var p=history.pressure(drive,k)
			var bearing="—" if p==0. else "%.2f GPa" % (p*.001)
			if p>history.hardness:bearing="%.1f GPa*" % (p*.001)
			if drive.peak[k]>history.TRAVEL.back():bearing="Out of fit"
			if drive.incident[k]>0.:
				details.append("%s   %.2f mJ in   •   rack peak %.0f N" % [label,drive.impact_mj(k),drive.max_load[k]])
			if p>0.:
				var force=history.elastic_normal(drive,k)
				details.append("Rack stiffness at peak flex   %.2f kN/mm" % (drive.elastic(k,drive.peak[k])/drive.peak[k]*.001))
				details.append("Elastic trial %.1f GPa   •   %.0f N normal over %.4f mm²" % [p*.001,force,history.footprint(k,drive.peak[k])])
				details.append("Area needed at 3 GPa   %.3f mm²" % (force/history.hardness))
			rows.append("%s #%d   Root %.0f MPa   Face %s   %d cycles   %s" % [label,n+1,stress,bearing,history.hits[n],result])
		rates.text="Fixed / movable   %s kN/mm" % " / ".join(values)
		summary.text="\n".join(rows)
		reading.text="Trial at the stroke cursor   ·   %.0f MPa yield   ·   %.0f MPa hardness\n\n%s\n\n%s\n\n%s\n\nSession experiment. Change yield, slip and cycles in the tooth view." % [history.strength,history.hardness,summary.text,"\n".join(details) if details.size() else "Advance the stroke to inspect impact loads.",note.text.get_slice("\n",0)]
		summary.tooltip_text="\n".join(details)+"\nBrown shows worst track wear, pink shows residual bend."
	profile.toggled.connect(func(_on):draw.call(slider.value))
	slider.value_changed.connect(draw)
	for batch in [1,10000]:
		desk.btn(test,"Apply 1" if batch==1 else "Apply 10,000",func():
			var sample=specimen.call()
			sample.cycle(.1)
			history.apply(sample,batch)
			draw.call(slider.value))
	desk.btn(test,"Reset wheel",func():
		history.reset()
		draw.call(slider.value))
	grade.item_selected.connect(func(index):
		history.strength=[600.,420.,300.][index]
		draw.call(slider.value))
	mode.item_selected.connect(func(_i):draw.call(slider.value))
	number.value_changed.connect(func(_i):draw.call(slider.value))
	amplify.toggled.connect(func(_on):draw.call(slider.value))
	for control in [tension,spring]:
		control.value_changed.connect(func(_value):draw.call(slider.value))
	push.button_down.connect(func():
		if is_instance_valid(state.play):state.play.kill()
		state.push=true
		draw.call(slider.value))
	push.button_up.connect(func():
		state.push=false
		draw.call(slider.value))
	desk.btn(controls,"Play",func():
		if is_instance_valid(state.play):state.play.kill()
		slider.value=0.
		state.play=dialog.create_tween()
		state.play.tween_property(slider,"value",100.,3.))
	draw.call(0.)
	dialog.popup_centered()
