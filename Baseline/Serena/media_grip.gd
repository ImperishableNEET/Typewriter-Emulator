extends "pointer.gd"

func pull(kind: String, run: int, cm: float) -> Vector2:
	var id: String = view.media_grab.id_for(kind,run)
	var at := key_pixel(id)
	check(at.is_finite(),"%s span %d is reachable through the open cover" % [kind,run])
	if not at.is_finite(): return at
	var point: Vector3 = grab.pick(at).point
	button(at,MOUSE_BUTTON_LEFT,true)
	check(view.media_grab.medium == kind,"Physical grip selects the visible "+kind)
	var target: Vector2 = grab.screen_point(point+Vector3.UP*cm)
	drag(target)
	return target

func slack(kind: String, run: int):
	return view.media_grab.spans[view.media_grab.id_for(kind,run)].slack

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
	grab = view.pointer
	desk.locate(0)
	# Sight past the type element to the central film run in the operator view.
	view.camera_orbit = Vector2(.25,.16)
	desk.refresh_display()
	check(view.camera_mode == 0 and view.service.cover_open,"Normal operator view with the cover open")
	var route = view.media_grab
	var film = slack("ribbon",2)
	var tape = slack("tape",2)
	for kind in ["ribbon","tape"]:
		var solver = slack(kind,2)
		var target := pull(kind,2,1.7)
		if not target.is_finite(): continue
		check(solver.held and solver.displacement.length()>.26 and solver.displacement.length() <= solver.span*.481,"Bounded deflection on "+kind)
		var cover: Vector2 = view.media_contact_coverage(kind)
		check(cover != Vector2(0.,1.),"Moving the "+kind+" changes strike coverage")
		check(solver.offset_at(0.) == Vector3.ZERO and solver.offset_at(1.) == Vector3.ZERO,"Both guides stay seated")
		button(target,MOUSE_BUTTON_RIGHT,true)
		button(target,MOUSE_BUTTON_RIGHT,false)
		check(not solver.held and solver.excess == 0. and view.media_contact_coverage(kind)==Vector2(0.,1.),"Right click cancels "+kind)
		target = pull(kind,2,1.7)
		if target.is_finite():
			button(target,MOUSE_BUTTON_LEFT,false)
			view.advance_service(.5,0.)
			desk.refresh_display()
			check(solver.excess > .01 and solver.displacement.length() > .05,kind+" retains a relaxed bow")
	if film.excess > 0. and tape.excess > 0.:
		var before := Vector2(film.excess,tape.excess)
		desk.set_motor_power(true)
		machine.tick(1.)
		desk.strike_key("m")
		machine.tick(1.)
		desk.refresh_display()
		check(film.excess < before.x and is_equal_approx(tape.excess,before.y),"Typing consumes ribbon slack and leaves correction tape stationary")
		desk.strike_key("correct")
		machine.tick(1.)
		desk.strike_key("m")
		machine.tick(1.)
		desk.refresh_display()
		check(tape.excess < before.y,"A correcting strike takes up the lift-off tape")
	# Force the cycle through contact in a single tick. An ordinary printed
	# character and a correcting strike sample different installed media.
	for pair in [[film,"ribbon",.20],[tape,"tape",.15]]:
		film.clear()
		tape.clear()
		var solver = pair[0]
		var correcting: bool = pair[1]=="tape"
		solver.begin(.5,3.56 if not correcting else 3.95)
		solver.drag(Vector3.UP*float(pair[2]))
		var expected: Vector2 = view.media_contact_coverage(pair[1])
		if correcting:
			desk.strike_key("correct")
			machine.tick(1.)
		desk.strike_key("m")
		machine.tick(1.)
		var mark: Dictionary = machine.impressions.back()
		var band := Vector2(mark.get("media_top",0.),mark.get("media_bottom",1.))
		check(band.is_equal_approx(expected) and band.y>0. and band.y<1. and (mark.get("kind","strike")=="lift")==correcting,
			"Actual contact samples the partially displaced "+str(pair[1]))
		solver.finish(true)
		desk.refresh_display()
	# At the start of a correction, this small free bow partly obscures
	# the glyph. The tape's first cam lobe recovers all of it before impact.
	desk.strike_key("correct")
	machine.tick(1.)
	desk.refresh_display()
	tape.begin(.5,3.95)
	tape.drag(Vector3.UP*.15)
	tape.finish(false)
	var before_contact: Vector2 = view.media_contact_coverage("tape")
	check(before_contact.y>0. and before_contact.y<1.,"A released tape bow initially clips the glyph")
	desk.strike_key("m")
	machine.tick(1.)
	var lifted: Dictionary = machine.impressions.back()
	check(lifted.get("kind","")=="lift" and lifted.get("media_bottom",1.)==1. and tape.excess==0.,
		"The early take-up lobe restores the full footprint before a single-frame correcting impact")
	desk.refresh_display()
	# Two loose regions share the single take-up travel.
	var upstream = slack("ribbon",1)
	for solver in [film,upstream]:
		solver.begin(.5,4.)
		solver.drag(Vector3.UP*1.2)
		solver.finish(false)
	var total_before: float = upstream.excess+film.excess
	var old_film: float = film.excess
	var simulated := {"ribbon_position":route.previous.x/route.FILM_STEP+.4,"tape_position":route.previous.y/route.TAPE_STEP}
	route.observe(simulated)
	check(is_equal_approx(total_before-upstream.excess-film.excess,.4*route.FILM_STEP) and film.excess<old_film,
		"One ratchet advance consumes one travel budget across all loose ribbon spans")
	view.service.cover_open = false
	view.service.cover_position = 0.
	desk.refresh_display()
	check(not route.available("ribbon_span_2") and not route.available("tape_span_2"),"Closed cover prevents picking an enclosed strip")
	view.service.cover_open = true
	view.service.cover_position = 1.
	view.service.away.cassette = true
	view.service.away.takeup = true
	desk.refresh_display()
	check(not route.available("ribbon_span_2") and not route.available("tape_span_2"),"Absent cassette or take-up disables its complete working path")
	check(not film.active() and not tape.active(),"Removing media clears its previous slack")
	if failures == 0: print("SERENA_MEDIA_GRIP_OK")
	quit(1 if failures else 0)
