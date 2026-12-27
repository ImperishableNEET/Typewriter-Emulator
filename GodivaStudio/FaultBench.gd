extends RefCounted
const Bench=preload("res://FaultWriter.gd")

static func open(desk,m):
	var bench=Bench.new(m.writer.meta)
	var dialog=AcceptDialog.new()
	desk.settings.add_child(dialog)
	dialog.title="Godiva  •  Escapement faults"
	dialog.confirmed.connect(dialog.queue_free)
	dialog.canceled.connect(dialog.queue_free)
	var box=VBoxContainer.new()
	box.add_theme_constant_override("separation",8)
	dialog.add_child(box)
	var presets=desk.row(box)
	var input=LineEdit.new()
	input.text="QH LH QH LH"
	input.max_length=11
	input.custom_minimum_size.x=190
	presets.add_child(input)
	var ends=desk.row(box)
	var gauges=[]
	for side in ["Left trip","Right trip"]:
		var gauge=SpinBox.new()
		gauge.min_value=1.
		gauge.max_value=6.
		gauge.step=.1
		gauge.value=4.
		gauge.prefix=side
		gauge.suffix="mm"
		gauge.custom_minimum_size.x=160
		ends.add_child(gauge)
		gauges.append(gauge)
	var spread=desk.lbl(ends,"",14,desk.SOFT)
	desk.lbl(box,"Hermes pp. 64–65   •   Aim for 4 mm from platen, 2–5 mm range, 1.5 mm max spread.",14,desk.SOFT)
	var controls=desk.row(box)
	var reach=SpinBox.new()
	reach.min_value=90
	reach.max_value=100
	reach.step=.1
	reach.value=100
	reach.prefix="Trip reach"
	reach.suffix="%"
	reach.custom_minimum_size.x=190
	controls.add_child(reach)
	var delay=SpinBox.new()
	delay.max_value=38
	delay.prefix="Catch delay"
	delay.suffix="ms"
	delay.custom_minimum_size.x=200
	controls.add_child(delay)
	var affected=SpinBox.new()
	affected.max_value=11
	affected.prefix="Strike"
	affected.custom_minimum_size.x=130
	controls.add_child(affected)
	desk.lbl(box,"Strike 0 tests every input. Spaces count. Type up to 11 characters.",14,desk.SOFT)
	desk.lbl(box,"Normal",16,desk.FG,true)
	var normal=TextureRect.new()
	box.add_child(normal)
	var report=desk.lbl(box,"",16,desk.FG,true)
	var paper=TextureRect.new()
	box.add_child(paper)
	var trace=desk.lbl(box,"",15,desk.FG)
	var hint=desk.lbl(box,"",15,desk.SOFT)
	hint.custom_minimum_size=Vector2(600,88)
	hint.size.x=600
	desk.lbl(box,"Ames G-27 / G-29  •  Comparative checks only. Fault settings are illustrative.\nThis test sheet never changes your draft.",14,desk.SOFT)
	var redraw=func():
		var left=gauges[0].value
		var right=gauges[1].value
		var diff=absf(left-right)
		var ok=diff<=1.50001 and minf(left,right)>=2. and maxf(left,right)<=5.
		spread.text="Spread %.1f mm   •   %s" % [diff,"In range" if ok else "Check setting"]
		spread.modulate=Color.WHITE if ok else Color(1.6,.82,.6)
		var test=bench.specimen(input.text,reach.value*.01,delay.value,int(affected.value),left,right)
		if test.has("error"):
			report.text=test.error
			normal.texture=null
			paper.texture=null
			trace.text=""
			hint.text=""
			return
		normal.texture=ImageTexture.create_from_image(bench.specimen(input.text,1.,0.,0).strip)
		paper.texture=ImageTexture.create_from_image(test.strip)
		report.text="Test sheet    •    Extra spaces %d    •    Failed advances %d" % [test.skips,test.piles]
		var entries=PackedStringArray()
		for i in test.trace.size():
			var item=test.trace[i]
			var key=input.text[i] if input.text[i]!=" " else "␣"
			entries.append(key+"·"+("D" if item.dead else str(item.advance)))
		trace.text="Pitch count    "+ "   ".join(entries)
		var notes=PackedStringArray()
		if test.piles:
			notes.append("Pile risk. A missed trip leaves the carriage in the same column.\nCompare keys with Space. Check universal-bar travel and binding.")
		if test.skips:
			notes.append("Skip. The first tooth passed at %.1f ms before the dog was ready.\nCheck rocker travel, dog spacing and rack engagement." % test.arrival)
		if notes.is_empty():
			notes.append("One pitch per ordinary strike. Dead keys (D) stay put.\nCompare the same input with a delayed catch or reduced trip reach.")
		hint.text="\n".join(notes)
	for spec in [["Normal",100,0,0],["Skip",100,36,1],["Pile",95,0,0]]:
		desk.btn(presets,spec[0],func():
			for gauge in gauges:gauge.set_value_no_signal(4.)
			reach.set_value_no_signal(spec[1])
			delay.set_value_no_signal(spec[2])
			affected.set_value_no_signal(spec[3])
			redraw.call())
	for control in [reach,delay,affected]+gauges:
		control.value_changed.connect(func(_v):redraw.call())
	input.text_changed.connect(func(_v):redraw.call())
	redraw.call()
	dialog.popup_centered(Vector2i(650,630))
