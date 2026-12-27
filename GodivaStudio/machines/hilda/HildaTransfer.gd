extends RefCounted
## Normalized travel study. Time is a fraction of one stroke and distance is
## measured in rack pitches. The catalogue supplies no rates or clearances.
const Drive = preload("res://machines/hilda/HildaDrive.gd")
const Contact = preload("res://machines/hilda/HildaContact.gd")
const TRIP := 0.46
const RETURN := 0.72
const SEAT := 0.5

# Reduced coordinates: one full rocker swing and one loose-dog reset.
# Equivalent rates at the rocker and reflected to the rack, respectively.
const NEUTRAL := 5./7.
const PLAY := .03
const TRIP_STROKE := .92
const PRELOAD := .35
const DOG_PRELOAD := .018
const DOG_RATE := .045
const RACK_PLAY := .025

# Reverse motion starts on the loaded flank. The rack crosses the gap
# before the pinion follows. The drum then seats it on the forward flank.
static func reverse_offset(distance: float, settle: float) -> float:
	return minf(maxf(distance,0.),RACK_PLAY)*(1.-clampf(settle,0.,1.))

# Once the loose dog bears on a tooth, the drive also stretches spring
# 29. Preserve incoming speed if a previous tooth has escaped.
static func push(time: float, start: float, extension: float, pull: float, mass: float, spring: float) -> float:
	var m := Drive.MASS*mass+Drive.REFLECTED
	var net := Drive.tension(extension-start,pull)-Drive.DRAG
	var work := (start-SEAT)*(net+.5*Drive.RATE*pull*(start-SEAT))
	var speed := sqrt(2.*work/m)
	var k := Drive.RATE*pull+spring*DOG_RATE/SEAT
	var omega := sqrt(k/m)
	var resistance := spring*(DOG_PRELOAD+DOG_RATE*fposmod(start-SEAT,1.)/SEAT)
	return (net-resistance)/k*(1.-cos(omega*time))+speed*sin(omega*time)/omega

# I q'' = -k(q + preload). Stop at the first seat, without bounce.
static func relax(start: float, finish: float, elapsed: float, omega: float) -> float:
	var angle := clampf(elapsed*omega,0.,acos((finish+PRELOAD)/(start+PRELOAD)))
	return maxf(finish,(start+PRELOAD)*cos(angle)-PRELOAD)

static func sample(t: float, lift := 1.0, delay := 0.0, pull := 1.0, mass := 1., extension := 0., spring := 1., play := PLAY, column := 0., test_tooth := -1, stiffness := 1.) -> Dictionary:
	# The modeled trip takes up clearance before lifting the rocker. The
	# spring keeps the driven face loaded until the trip is withdrawn.
	var available := maxf(0.,lift-play)
	var trips := available >= TRIP_STROKE
	var tripped := trips and t >= TRIP
	var q := clampf((lift*smoothstep(.30,TRIP,t)-play)/maxf(available,TRIP_STROKE),0.,1.)
	var travel := 0.
	var reset := 0.
	var lock := "Holding"
	var state := "Held"
	var rate := sqrt(spring)
	var stop := 1.
	var hit := -1.
	var speed := 0.
	if not trips:
		# Below breakover the holding face remains in the tooth path.
		q = minf(q,.4)*(1.-smoothstep(.62,.76,t))
		if t >= TRIP: state = "Pile · no release"
	elif not tripped:
		if q > 0.: state = "Preparing catch"
	else:
		lock = ""
		var first_hit := TRIP + Drive.arrival(SEAT,extension,pull,mass)
		var open_time := .62 + (RETURN-.62)/rate
		var dog_ready := TRIP + acos(PRELOAD/(1.+PRELOAD))/(10.*rate)
		var reset_free := 1.-relax(1.,0.,t-TRIP,10.*rate)
		reset = reset_free
		q = relax(1.,NEUTRAL,t-.62,acos((NEUTRAL+PRELOAD)/(1.+PRELOAD))*rate/(RETURN-.62))
		if t < open_time:
			if t >= first_hit:
				hit = first_hit
				var work := SEAT*(Drive.tension(extension-SEAT*.5,pull)-Drive.DRAG)
				speed = sqrt(2.*work/(Drive.MASS*mass+Drive.REFLECTED))
				lock = "Receiving"
				travel = SEAT
				state = "Receiving stop"
			else:
				travel = Drive.advance(t-TRIP,extension,pull,mass)
				state = "First advance"
		else:
			# The fixed pallet has cleared. A tooth can only be stopped
			# if the loose dog has reset and returned into its path.
			var run := t-open_time
			var entry := maxf(dog_ready,.66+delay+(play-PLAY)*.4)
			var omega := 50.*rate
			var entry_time := acos((.4+PRELOAD)/(NEUTRAL+PRELOAD))/omega
			# Each half-pitch gap has a finite time window. Test the
			# spring-driven entry against the unloaded leading edge.
			var gap := open_time
			var free := SEAT+Drive.advance(run,extension-SEAT,pull,mass)
			var engaged := false
			while gap <= t:
				var edge := open_time+Drive.arrival(stop-SEAT,extension-SEAT,pull,mass)
				if maxf(entry,gap)+entry_time <= edge:
					engaged = true
					break
				stop += 1.
				gap = open_time+Drive.arrival(stop-1.,extension-SEAT,pull,mass)
			q = relax(NEUTRAL,0.,t-maxf(gap,entry),omega) if engaged else NEUTRAL
			travel = free
			if engaged:
				var start := stop-SEAT
				travel = minf(stop,start+push(t-gap,start,extension,pull,mass,spring))
				reset = reset_free*clampf((stop-travel)/SEAT,0.,1.)
			state = "Returning to lock"
			if stop > 1. and travel >= 1.: state = "Missed tooth"
			if engaged and travel >= stop:
				# First crossing of the seat, independent of display frame rate.
				var lo := gap
				var hi := open_time+Drive.arrival(stop-SEAT,extension-SEAT,pull,mass)*1.2
				var origin := stop-SEAT
				for i in 30:
					var mid := (lo+hi)*.5
					if origin+push(mid-gap,origin,extension,pull,mass,spring)<stop: lo = mid
					else: hi = mid
				hit = hi
				var h := .000001
				speed = (push(hit-gap+h,origin,extension,pull,mass,spring)-push(hit-gap-h,origin,extension,pull,mass,spring))/(2.*h)
				lock = "Holding"
				state = "Skip · %d pitches" % int(stop) if stop > 1. else "Caught · one pitch"
	var receive := minf(1.,q/.4)
	var release := maxf(0.,(q-.4)/.6)
	var load := Drive.tension(extension-travel,pull)
	var receiving := lock == "Receiving"
	var tooth := Contact.index(column+travel,receiving) if lock != "" else -1
	var result := Contact.resolve(t-hit,speed,load,mass,receiving,stiffness if tooth == test_tooth else 1.)
	if lock == "":
		result.mode = "Free"
		result.reaction = 0.
	elif result.mode == "Rebounding":
		lock = ""
	result.merge({"load":load,"reset":reset,"travel":travel,"release":release,"receive":receive,"state":state,
		"lock":lock,"hit":hit,"tooth":tooth,"receiving":receiving,
		"compression":spring*(PRELOAD+q),"tension":spring*(DOG_PRELOAD+DOG_RATE*(1.-reset))})
	return result
