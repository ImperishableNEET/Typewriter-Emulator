extends RefCounted
## Taut drawband. Distance in pitches, time in reference strokes, force
## relative to mid-rail preload. All dynamic coefficients are assumptions.
const RADIUS := .085
const SPAN := 2.74
const RATE := .0025
const DRAG := .06
const MASS := .011
const REFLECTED := .00066 # drum I/r²
const BRAKE := .028 # equivalent tab damping, separate from the spring
const SECONDS := .105

static func tension(extension: float, pull := 1.) -> float:
	return pull*(1.+RATE*extension)

# m x'' + k x = F. Start from rest after each inelastic dog catch.
static func advance(time: float, extension: float, pull := 1., mass := 1.) -> float:
	var k := RATE*pull
	var omega := sqrt(k/(MASS*mass+REFLECTED))
	return (tension(extension,pull)-DRAG)/k * (1.-cos(omega*time))

static func arrival(distance: float, extension: float, pull := 1., mass := 1.) -> float:
	var k := RATE*pull
	return acos(1.-distance*k/(tension(extension,pull)-DRAG))*sqrt((MASS*mass+REFLECTED)/k)

# Same equation with the tab brake engaged. Both roots are negative.
static func tab_distance(time: float, extension: float, mass := 1.) -> float:
	var m := MASS*mass+REFLECTED
	var root := sqrt(BRAKE*BRAKE-4.*m*RATE)
	var a := (-BRAKE+root)/(2.*m)
	var b := (-BRAKE-root)/(2.*m)
	return (tension(extension)-DRAG)/RATE*(1.-(b*exp(a*time)-a*exp(b*time))/(b-a))

static func tab_time(distance: float, extension: float, mass := 1.) -> float:
	var low := 0.
	var high := 10. # beyond full rail travel
	for i in 26:
		var mid := (low+high)*.5
		if tab_distance(mid,extension,mass) < distance: low = mid
		else: high = mid
	return high
