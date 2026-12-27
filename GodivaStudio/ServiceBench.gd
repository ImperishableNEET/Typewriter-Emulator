extends RefCounted
const Drive=preload("res://EscapementDrive.gd")
const GF=.00980665

static func checks(v:Array)->PackedStringArray:
	var errors=PackedStringArray()
	if minf(v[0],v[1])<2. or maxf(v[0],v[1])>5.:errors.append("Trip outside 2–5 mm")
	if absf(v[0]-v[1])>1.50001:errors.append("Spread exceeds 1.5 mm")
	if v[2]<11. or v[2]>16.:errors.append("Return outside 11–16 mm")
	if v[3]-Drive.DRAG<400.*GF:errors.append("Low pull")
	if v[3]+Drive.DRAG>800.*GF:errors.append("High pull")
	return errors

static func open(desk,m):
	var esc=m.escapement
	var dialog=AcceptDialog.new()
	desk.settings.add_child(dialog)
	dialog.title="Godiva  •  Service settings"
	dialog.get_ok_button().text="Apply for session"
	dialog.add_cancel_button("Cancel")
	dialog.canceled.connect(dialog.queue_free)
	var box=VBoxContainer.new()
	box.add_theme_constant_override("separation",9)
	dialog.add_child(box)
	desk.lbl(box,"Escapement and universal bar",21,desk.FG,true)
	desk.lbl(box,"Preview readings here. Apply to try them on the machine or cancel to keep your setup.",14,desk.SOFT)
	var fields=[]
	for i in 4:
		var line=desk.row(box)
		var label=desk.lbl(line,["Left trip","Right trip","Return interval","Carriage pull"][i],16,desk.FG)
		label.custom_minimum_size.x=150
		var field=SpinBox.new()
		field.min_value=[1.,1.,8.,3.][i]
		field.max_value=[6.,6.,19.,8.][i]
		field.step=.1
		field.value=esc.settings[i]
		field.suffix="N" if i==3 else "mm"
		field.custom_minimum_size.x=132
		line.add_child(field)
		fields.append(field)
		desk.lbl(line,["C sets common trip. Aim for 4 mm.","D balances the ends. Spread ≤ 1.5 mm.","Wheel forward increases X. Aim for 11–16 mm.","Check both directions with the carriage free."][i],14,desk.SOFT)
	box.add_child(HSeparator.new())
	var readings=desk.lbl(box,"",15,desk.FG)
	var response=desk.lbl(box,"",15,desk.FG)
	var status=desk.lbl(box,"",14,desk.SOFT)
	status.custom_minimum_size=Vector2(640,44)
	status.size.x=640
	status.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	var actions=desk.row(box)
	var values=func():return fields.map(func(field):return field.value)
	var redraw=func():
		var v=values.call()
		var errors=checks(v)
		var d=Drive.new()
		d.pull=v[3]
		d.cycle(.15)
		readings.text="Spread %.1f mm     •     Pull right %.0f gf (≤800)     •     Restrain left %.0f gf (≥400)" % [absf(v[0]-v[1]),(v[3]+Drive.DRAG)/GF,(v[3]-Drive.DRAG)/GF]
		var positions=PackedStringArray()
		for key in ["Q","H","L"]:
			var bar=m.writer.meta.bars[key]
			var gap=esc.gap_for(bar,v)
			positions.append("%s  %.1f / %.1f" % [key,100.*esc.pickup_depth(bar,gap),100.*esc.return_depth(bar,gap,v[2])])
		response.text="Typebar travel at first / return trigger (%)     "+"     ".join(positions)+"\nFirst catch %.1f ms     •     Second catch %.1f ms     •     Initial advance 0.4 mm" % [1000.*d.impact_time[0],1000.*d.impact_time[1]]
		dialog.get_ok_button().disabled=not errors.is_empty()
		status.text="Within service ranges. Test a slow typebar stroke in the cutaway after applying." if errors.is_empty() else "Preview only   •   "+"   •   ".join(errors)
		status.modulate=Color.WHITE if errors.is_empty() else Color(1.7,1.,.7)
	for preset in [["Uneven bar",[2.,5.,13.5,5.2]],["Weak pull",[4.,4.,13.5,3.8]],["Restore defaults",esc.STANDARD]]:
		desk.btn(actions,preset[0],func():
			for i in 4:fields[i].set_value_no_signal(preset[1][i])
			redraw.call())
	for field in fields:field.value_changed.connect(func(_v):redraw.call())
	desk.lbl(box,"Hermes HP-2/66 pp. 60–65, 71   •   Later service references for this 1962 reconstruction.\nTravel and timing are estimates. These controls represent readings, not screw turns.",14,desk.SOFT)
	dialog.confirmed.connect(func():
		var v=values.call()
		if checks(v).is_empty():esc.settings=v
		dialog.queue_free())
	redraw.call()
	dialog.popup_centered(Vector2i(710,510))
