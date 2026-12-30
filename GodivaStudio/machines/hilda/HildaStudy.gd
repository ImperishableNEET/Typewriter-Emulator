extends Window

const Transfer = preload("res://machines/hilda/HildaTransfer.gd")
var rig
var phase := HSlider.new()
var lift := HSlider.new()
var delay := HSlider.new()
var spring := HSlider.new()
var play_gap := HSlider.new()
var highlight := ShaderMaterial.new()
var tooth_rate := HSlider.new()
var zoom := OptionButton.new()
var legend: Label
var time_label: Label
var mass := HSlider.new()
var pull := HSlider.new()
var drive := OptionButton.new()
var shifted := CheckButton.new()
var band := OptionButton.new()
var keys := ["H","Space"]
var angle := OptionButton.new()
var result := Label.new()
var parts_title: Label
var parts: Label
var detail: String
var report := Label.new()
var chart := Control.new()
var play := Button.new()
var running := false
var clearance := preload("res://machines/hilda/HildaClearance.gd").new()
var inspect := CheckButton.new()
var readings := VBoxContainer.new()
var margins: Array[Label] = []
var overlays: Array[StandardMaterial3D] = []

func caption(parent, text: String, points := 15) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size",points)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	parent.add_child(label)
	return label

func scale_row(parent, name_text, control, low, high, initial, suffix := "%"):
	var row := HBoxContainer.new()
	parent.add_child(row)
	var label := caption(row,name_text)
	label.custom_minimum_size.x = 123
	row.add_child(control)
	control.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	control.min_value = low
	control.max_value = high
	control.step = 1
	control.value = initial
	var number := Label.new()
	number.custom_minimum_size.x = 85 if control == phase else 52
	number.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.add_child(number)
	number.text = str(initial)+suffix
	control.value_changed.connect(func(v):
		number.text = ("%.3f" % v if control == phase and inspect.button_pressed else str(int(v)))+suffix
		refresh())

func setup(profile):
	title = "Hilda   /   SM9 escapement study"
	exclusive = true
	transient = true
	close_requested.connect(queue_free)
	window_input.connect(func(event):
		if event.is_action_pressed("ui_cancel"): queue_free())
	var panel := PanelContainer.new()
	add_child(panel)
	panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var padding := MarginContainer.new()
	panel.add_child(padding)
	for edge in ["top","bottom","left","right"]: padding.add_theme_constant_override("margin_"+edge,16)
	var body := HBoxContainer.new()
	body.add_theme_constant_override("separation",18)
	padding.add_child(body)
	var left := VBoxContainer.new()
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_child(left)
	var choices := HBoxContainer.new()
	left.add_child(choices)
	for item in ["Starwheel","Oblique","Pinion side","Key linkage","Assembled","Rocker"]: angle.add_item(item)
	for label in profile.load_manifest().bars:
		if label != "H": keys.append(label)
	for key in keys:
		if key == "Space":
			drive.add_item("Spacebar")
		else:
			var faces: Array = profile.keyboard.faces_for(key)
			drive.add_item(str(faces[0])+"   "+str(faces[1]) if faces.size() == 2 else str(key))
	drive.fit_to_longest_item = false
	drive.custom_minimum_size.x = 95
	for menu in [angle,drive]: choices.add_child(menu)
	rig = profile.rig_script.new()
	left.add_child(rig)
	rig.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var scratch = preload("res://Writer.gd").new(profile.load_manifest(),profile)
	scratch.reset()
	rig.setup(scratch)
	# Use the wheel's own coordinates so the highlight follows the
	# deformed tip without creating a second, offset wheel.
	highlight.shader = Shader.new()
	highlight.shader.code = """
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never;
uniform float tooth;
uniform bool seated;
varying vec2 local_xy;
void vertex() { local_xy = VERTEX.xy; }
void fragment() {
	if (length(local_xy) < .102 || tooth < 0.) discard;
	float pitch = mod(atan(local_xy.x,local_xy.y)*20./TAU,20.);
	if (floor(pitch) != tooth) discard;
	ALBEDO = seated ? vec3(1.,.52,.12) : vec3(.2,.75,.8);
	ALPHA = .72;
}
"""
	rig.star.material_overlay = highlight
	rig.set_process(false)
	rig.set_process_input(false)
	rig.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var controls := HBoxContainer.new()
	left.add_child(controls)
	controls.add_child(play)
	shifted.text = "Shift"
	controls.add_child(shifted)
	shifted.toggled.connect(func(_active): refresh())
	for color in ["Black","Red","Stencil"]: band.add_item(color)
	controls.add_child(band)
	band.item_selected.connect(func(_index): refresh())
	for item in ["Full stroke","Receiver impact","Holding impact"]: zoom.add_item(item)
	controls.add_child(zoom)
	zoom.item_selected.connect(func(_index): stop(); phase.value = 0; refresh())
	legend = caption(controls,"Pitches",14)
	legend.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	legend.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	chart.custom_minimum_size.y = 60
	left.add_child(chart)
	chart.draw.connect(plot)
	play.text = "Play"
	play.pressed.connect(func():
		if phase.value >= 100: phase.value = 0
		running = not running
		play.text = "Pause" if running else "Play")
	phase.drag_started.connect(stop)
	scale_row(left,"Stroke",phase,0,100,0)
	time_label = left.get_child(-1).get_child(0)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size.x = 350
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	body.add_child(scroll)
	var fields := VBoxContainer.new()
	scroll.add_child(fields)
	fields.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	fields.add_theme_constant_override("separation",10)
	caption(fields,"OLYMPIA    /    SM 9",14).modulate = Color("#9ae3cc")
	fields.add_child(result)
	result.add_theme_font_size_override("font_size",21)
	fields.add_child(report)
	clearance_panel(fields)
	materials_panel(fields)
	report.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var row := HBoxContainer.new()
	fields.add_child(row)
	for mode in ["Normal","Pile","Skip"]:
		var button := Button.new()
		button.text = mode
		row.add_child(button)
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.pressed.connect(preset.bind(mode))
	scale_row(fields,"Trip lift",lift,65,100,100)
	scale_row(fields,"Return delay",delay,0,24,0)
	scale_row(fields,"Relative pull",pull,65,150,100)
	scale_row(fields,"Carriage mass",mass,75,125,100)
	scale_row(fields,"Spring rates",spring,75,125,100)
	scale_row(fields,"Trip play",play_gap,0,12,3)
	scale_row(fields,"Selected rate",tooth_rate,50,150,100)
	caption(fields,"Amber marks contact and blue marks separation. Impact views slow the selected catch. The trace shows flex above zero and separation below, in thousandths of a pitch. Tooth 01 is the normal catch at column 30.")
	caption(fields,"Delay is a fraction of the stroke. Trip play consumes lift. Forces are relative estimates. Scrub or play to compare catches without changing your sheet.")
	fields.add_child(HSeparator.new())
	parts_title = caption(fields,"Parts guide   ·   plates 18–19",18)
	parts = caption(fields,"04   Starwheel and pinion\n06   Release lever     11   Silencer spring\n26   Loose dog           27   Compression spring\n28   Rocker                  29   Spring")
	detail = parts.text
	caption(fields,"The loose dog resets on its bearing screw as the rocker tips. Pivot travel, tooth count and spring rates are estimates.").modulate = Color("#c4d0ce")
	var done := Button.new()
	done.text = "Back to desk"
	choices.add_child(done)
	done.pressed.connect(queue_free)
	angle.item_selected.connect(view_changed)
	drive.item_selected.connect(func(_index): refresh())
	popup_centered_clamped(Vector2i(1080,660),.94)
	view_changed(0)

func view_changed(index):
	parts_title.text = "Parts guide   ·   plates 18–19" if index in [0,1,2,5] else "Key train   ·   plates 6, 22–23"
	parts.text = detail if index in [0,1,2,5] else "06 / 28   Spacebar and its separate input\n22 / 08   Segment     09   Fulcrum wire\n22 / 20   Connecting wire     21   Typebar\n22 / 25   Typebar universal"
	rig.sheet.visible = index == 4
	rig.escape_labels.captions = [
		["HildaEscapeWheel","04   Starwheel",Vector2(40,-70)],
		["HildaHoldingDog","26   Loose dog",Vector2(-152,-20)],
		["HildaReceivingDog","28   Fixed pallet",Vector2(62,-26)],
	]
	if index in [0,1,2,5]:
		rig.set_escapement_view()
		rig.yaw = .04 if index == 0 else -.82
		rig.elevation = .03 if index == 0 else .32
		if index == 2:
			rig.yaw = PI-.36
			rig.escape_labels.captions.append(["HildaShoulderScrew","05   Shoulder screw",Vector2(-148,-34)])
		rig.distance = .81 if index == 0 else .85
		if index == 5:
			rig.yaw = -.62
			rig.elevation = .16
			rig.distance = .39
			rig.camera_pan = Vector3(0,-.13,.065)
			rig.escape_labels.captions = [
				["HildaHoldingDog","26   Loose dog",Vector2(55,-42)],
				["HildaRocker","28   Rocker",Vector2(80,30)],
				["HildaDogSpring","29   Spring",Vector2(-132,20)],
				["HildaRockerSpring","27   Compression",Vector2(-150,62)]]
		rig._frame()
	elif index == 3: rig.set_linkage_view()
	else: rig.set_rear_view(false)
	refresh()

func stop():
	running = false
	remainder = 0.
	play.text = "Play"

func preset(mode):
	stop()
	lift.value = 78 if mode == "Pile" else 100
	delay.value = 21 if mode == "Skip" else 0
	zoom.select(0)
	tooth_rate.value = 100
	spring.value = 100
	play_gap.value = 3
	mass.value = 100
	pull.value = 100
	phase.value = 0
	play.text = "Pause"
	running = true

var remainder := 0.0
func _process(delta):
	if not running: return
	remainder += delta * 25.
	phase.value += floor(remainder)
	remainder = fmod(remainder,1.)
	if phase.value >= 100: stop()

func sample_at(t: float) -> Dictionary:
	return Transfer.sample(t,lift.value/100.,delay.value/100.,pull.value/100.,mass.value/100.,
		rig.band_extension(column()),spring.value/100.,play_gap.value/100.,column(),int(selected.value)-1,tooth_rate.value/100.)

func window_start() -> float:
	if zoom.selected == 0: return -1.
	var target := sample_at(.69 if zoom.selected == 1 else 1.)
	return target.hit if target.hit >= 0. and target.receiving == (zoom.selected == 1) else -1.

func at_cursor(fraction: float, start: float) -> Dictionary:
	var t := fraction if start<0. else start+minf(.007,1.-start)*fraction
	var pose := sample_at(t)
	pose.time = t
	return pose

func refresh():
	chart.queue_redraw()
	update_material()
	var start := window_start()
	var pose := at_cursor(phase.value/100.,start)
	var t: float = pose.time
	time_label.text = "Impact" if start>=0. else "Stroke"
	legend.text = "Flex / gap" if start >= 0. else "Pitches"
	t = minf(t,1.)
	var depth := smoothstep(0.,Transfer.TRIP,t) if t < Transfer.TRIP else 1.-smoothstep(Transfer.TRIP,.93,t)
	rig._shift(shifted.button_pressed,1.)
	var ink := band.get_item_text(band.selected)
	if rig.writer.data.ribbon != ink:
		rig.writer.data.ribbon = ink
		rig._sync_ribbon()
	rig._pose(keys[drive.selected],depth,pow(depth,1.5 if t < Transfer.TRIP else 2.),ink)
	rig._pose_dogs(pose.release,pose.receive,pose.reset,pose.lock)
	if angle.selected in [0,1,2,5]:
		rig.escape_labels.active_parts = {"HildaHoldingDog":pose.lock == "Holding", "HildaReceivingDog":pose.lock == "Receiving"}
		rig.escape_labels.queue_redraw()
	rig._place_column(column()+pose.travel,0.,pose)
	highlight.set_shader_parameter("tooth",float(pose.tooth) if angle.selected in [0,1,2,5] else -1.)
	highlight.set_shader_parameter("seated",pose.lock != "")
	result.text = pose.state if start<0. else "Tooth %02d · %s" % [pose.tooth+1,pose.mode]
	report.text = "%.2f pitches   ·   %.1f° wheel travel\n%s   ·   %.2f reaction\n27 compression %.2f   ·   29 pull %.3f" % [
		pose.travel,18.*pose.travel,"Free" if pose.lock == "" else pose.lock+" lock",
		pose.reaction,pose.compression,pose.tension]
	if zoom.selected != 0 and start<0.:
		report.text = "No such catch in this stroke. Showing full travel."
	elif start>=0.:
		report.text = "%s · %.3f%% stroke\nTooth %.2f    Pallet %.2f    Gap %.2f\nReaction %.2f   ·   Relative units" % [
			"Receiver" if pose.receiving else "Holding",100.*t,pose.tooth_flex*1000.,
			pose.dog_flex*1000.,pose.gap*1000.,pose.reaction]

	if inspect.button_pressed:
		update_clearance()

func clearance_panel(parent):
	inspect.name = "InspectClearance"
	inspect.text = "Inspect tooth clearance"
	parent.add_child(inspect)
	parent.add_child(readings)
	readings.hide()
	for i in 2:
		margins.append(caption(readings,"",15))
		var overlay := StandardMaterial3D.new()
		overlay.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		overlay.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		overlays.append(overlay)
	caption(readings,"Face margin in thousandths of rack pitch. Positive opens a gap. Negative indicates overlap. Geometry and scale are estimates.",14)
	inspect.toggled.connect(func(on):
		stop()
		readings.visible = on
		phase.step = .001 if on else 1.
		if not on: phase.value = round(phase.value)
		if not on:
			for dog in rig.pallets: dog.material_overlay = null
		phase.value_changed.emit(phase.value))

func update_clearance():
	for i in 2:
		var dog = rig.pallets[i]
		var reading = clearance.measure(rig.star,dog)
		if reading.is_empty():
			margins[i].text = "Unsupported wheel profile"
			dog.material_overlay = null
			continue
		var gap: float = reading.margin
		var near := absf(gap) <= 2.*clearance.EPS
		var state := "Near" if near else ("Overlap" if gap < 0. else "Clear")
		var color := Color("#f4c473") if near else (Color("#ff8878") if gap < 0. else Color("#91dfce"))
		var label := "Loose dog" if i == 0 else "Fixed pallet"
		margins[i].text = "%s · %02d    %+.2f   %s" % [label,reading.tooth+1,1000.*gap/rig.COLUMN_PITCH,state]
		margins[i].modulate = color
		overlays[i].albedo_color = Color(color,.58)
		dog.material_overlay = overlays[i] if gap <= 2.*clearance.EPS else null

# Only the graph depends on this cache. The live pose, contact and
# material readings continue to use the exact, unsampled stroke time.
var curve_inputs := PackedFloat64Array()
var curve_points := PackedVector2Array()
var curve_guides := PackedFloat64Array()

func ensure_curve():
	var inputs := PackedFloat64Array([lift.value, delay.value, pull.value, mass.value,
		spring.value, play_gap.value, selected.value, tooth_rate.value,
		rig.band_extension(column()), zoom.selected, chart.size.x])
	if inputs == curve_inputs: return
	curve_inputs = inputs
	var span := chart.size.x
	var start := window_start()
	var scale := 50./maxf(2.,ceilf(sample_at(1.).travel))
	curve_guides = PackedFloat64Array([5,30,55] if start>=0. else [5,55.-scale,55])
	var points := PackedVector2Array()
	for i in 101:
		var pose := at_cursor(i*.01,start)
		var y: float = 55.-scale*pose.travel if start<0. else (pose.gap-pose.tooth_flex-pose.dog_flex)*1000.
		points.append(Vector2(span*i*.01,y))
	if start>=0.:
		var peak := 1.
		for pt in points: peak = maxf(peak,absf(pt.y))
		for i in points.size(): points[i].y = 30.+25.*points[i].y/peak
	curve_points = points

func plot():
	ensure_curve()
	var span := chart.size.x
	for y in curve_guides:
		chart.draw_line(Vector2(0,y),Vector2(span,y),Color("#40504c"))
	var points := curve_points
	chart.draw_polyline(points,Color("#9ae3cc"),2.,true)
	var cursor := points[int(phase.value)].lerp(points[mini(100,int(phase.value)+1)],fmod(phase.value,1.))
	chart.draw_line(Vector2(cursor.x,0),Vector2(cursor.x,60),Color("#ffc077"))
	chart.draw_circle(cursor,4.,Color("#ffc077"))

var specimen = preload("res://machines/hilda/HildaMaterial.gd").new()
var selected := HSlider.new()
var notes := Label.new()
var depth_choice := OptionButton.new()

func column() -> float:
	return 29.+selected.value

func materials_panel(parent):
	var toggle := CheckButton.new()
	toggle.name = "MaterialToggle"
	toggle.text = "Material experiment"
	parent.add_child(toggle)
	var panel := VBoxContainer.new()
	parent.add_child(panel)
	panel.hide()
	toggle.toggled.connect(func(on):
		panel.visible = on
		refresh())
	scale_row(panel,"Target tooth",selected,1,20,1,"")
	for item in [["N / pull unit","force_unit",1,10],["Yield MPa","strength",200,1200],["Hardness MPa","hardness",1500,6000],["Slip %","slip",0,100]]:
		var slider := HSlider.new()
		var factor := 100. if item[1]=="slip" else 1.
		slider.value_changed.connect(func(v): specimen.set(item[1],v/factor))
		var initial: float = specimen.get(item[1])*factor
		scale_row(panel,item[0],slider,item[2],item[3],int(initial),"")
	panel.add_child(depth_choice)
	for depth in specimen.DEPTH:
		depth_choice.add_item("Bearing depth   %d µm" % roundi(depth*1000.))
	depth_choice.select(specimen.patch)
	depth_choice.item_selected.connect(func(i):
		specimen.patch = i
		refresh())
	var buttons := HBoxContainer.new()
	panel.add_child(buttons)
	for n in [1,10000,0]:
		var button := Button.new()
		button.text = ["+1 stroke","+10,000","Reset"][[1,10000,0].find(n)]
		buttons.add_child(button)
		button.pressed.connect(block.bind(n))
	panel.add_child(notes)
	notes.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	caption(panel,"Estimated full stroke. Trial pressures can exceed hardness. Loss is calculated separately from motion. Reset clears all teeth. Closing the study discards the experiment.")

func block(n: int):
	if n == 0: specimen.reset()
	else: specimen.apply_block(sample_at(.69),sample_at(1.),n)
	refresh()

func update_material():
	if not notes.is_visible_in_tree(): return
	var lines := PackedStringArray()
	for t in [.69,1.]:
		var r: Dictionary = specimen.evaluate(sample_at(t))
		if r.is_empty() or (t==.69)!=(r.track==0):
			lines.append("No receiver catch" if t==.69 else "No holding catch")
			continue
		var i: int = r.tooth
		var j: int = r.track
		lines.append("%s %02d   ·   %d strokes\n%.2f N / %.6f mm²\nBearing %.0f MPa · root %.2f MPa\nWear %.4f · dent %.3f · bend %.3f µm" % [
			"Receiver" if j==0 else "Loose dog",i+1,specimen.cycles[j][i],r.force,r.area,r.pressure,r.stress,
			1000.*specimen.wear[j][i],1000.*specimen.dent[j][i],1000.*specimen.bend[i]])
		if r.invalid: lines.append("Outside model limits")
	if specimen.notice!="": lines.append(specimen.notice)
	notes.text = "\n".join(lines)
