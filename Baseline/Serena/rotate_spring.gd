extends SceneTree
const Cycle = preload("res://machines/serena/SelectricCycle.gd")
var failed := false

func check(ok: bool, explanation: String):
	if not ok:
		failed = true
		push_error(explanation)

func sequence(pause: float, frames: int):
	var m = Cycle.new()
	m.set_power(true)
	m.tick(1.)
	var duration: float = m.specification.cycle_seconds
	check(m.strike("w"),"Start positive five")
	m.tick(.5*duration)
	if pause==0.: check(m.strike("t"),"Store t")
	for i in frames: m.tick(.5*duration/frames)
	if pause>0.:
		m.tick(pause)
		check(m.strike("t"),"Type t after pause")
	m.tick(duration*1.1)
	check(m.last.key=="t","Complete t")
	return m

func _initialize():
	var m = sequence(0.,1)
	var fine = sequence(0.,60)
	var rested = sequence(.1,4)
	var t: Dictionary = m.last
	var start: Dictionary = m.spring_preview(t,0.,2)
	print("w -> t initial residual ",start.initial)
	check(start.initial>2. and start.initial<5. and start.tension==0.,"Payout leaves slack")
	check(is_equal_approx(start.initial,fine.spring_preview(fine.last,0.,2).initial),"Frame independence")
	check(is_zero_approx(rested.spring_preview(rested.last,0.,2).initial),"Pause recovers weak spring")
	check(is_equal_approx(rested.spring_preview(rested.last,0.,3).initial,5.),"Detached spring cannot recover")
	check(is_zero_approx(m.spring_preview(t,0.,0).initial),"Reference tracks restoration")
	check(is_equal_approx(m.spring_preview(t,.59,2).tension,.25),"Tension resumes after slack")
	m.tick(1.)
	check(m.spring_preview(t,0.,2)==start,"Idle cannot rewrite replay")
	m.set_shift(true)
	m.tick(.2)
	m.set_shift(false)
	m.tick(.075)
	m.strike("t")
	m.tick(.1)
	check(m.spring_preview(m.last,0.,2).initial>0.,"Shift release shares the same tape")
	check(is_equal_approx(m.spring_preview(m.last,0.,3).initial,11.),"Detached after case change")
	# Compare the closed form to a fine forward unilateral take-up sweep.
	for setting in Cycle.Selector.PRELOAD.size():
		for step in range(-5,6):
			var head := 0.
			for i in range(1,1001):
				var at := i*.001
				var timing: Dictionary = m.specification.timing
				var command := step*Cycle.Selector.positive_bail_at(at,timing)
				head = maxf(command,head-.001*Cycle.Selector.RATE*Cycle.Selector.PRELOAD[setting])
				if i%10: continue
				var r = Cycle.Selector.spring_state(step,at,timing,0.,setting)
				check(absf(head-r.head)<.0004,"Envelope disagreement")
				check(r.slack>=0. and r.tension>=0. and is_zero_approx(r.slack*r.tension),"Unilateral tape")
	var cap = Cycle.Capture
	for signum in [-1.,1.]:
		for error in [.0,.10,.20,.25,.4,.5]:
			var sample = cap.decide(signum*error,0)
			var seated = cap.pose(sample,signum*error,1.)
			if error<=.20:
				check(seated.angle==0. and seated.travel==1.,"Flank centers within assumed play")
			else:
				check(seated.travel<1. and not sample.seated,"Nose stops short")
			var clear = cap.pose(sample,signum*error,0.)
			check(clear.travel==0. and clear.angle==signum*error,"Withdrawal clears the head")
	var control = Cycle.new()
	control.set_power(true)
	control.tick(1.)
	for i in 5:
		control.strike("t")
		control.tick(.08)
		for setting in Cycle.Selector.PRELOAD.size():
			check(control.capture_result(control.last,setting).delta==0,"Repeated t from home")
	if not failed: print("SERENA_SPRING_OK")
	quit(int(failed))
