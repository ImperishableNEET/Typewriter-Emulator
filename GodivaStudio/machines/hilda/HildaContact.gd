extends RefCounted
## Local elastic mode of a single starwheel tooth against a pallet.
## Pitch coordinates, reference stroke time and normalized drive load.
## Johnson ch. 11 motivates the energy split, not these assumed rates.
const Drive = preload("res://machines/hilda/HildaDrive.gd")
const COUNT := 20
const TOOTH_K := 4200.
const FIXED_K := 6000.
const LOOSE_K := 3200.
const DAMPING := 2.5
const STEP := TAU/COUNT

# The imported wheel has its first flank at local +Y. At column zero
# tooth 9 faces the loose dog. The receiver intercepts the next tooth.
static func index(column: float, receiving: bool) -> int:
	return posmod(roundi(column+(.5 if receiving else 0.))+9,COUNT)

static func resolve(age: float, speed: float, load: float, mass: float, receiving: bool, stiffness := 1.) -> Dictionary:
	var tooth_k := TOOTH_K*stiffness
	var dog_k := FIXED_K if receiving else LOOSE_K
	var k := tooth_k*dog_k/(tooth_k+dog_k)
	var carriage := Drive.MASS*mass
	var reduced := carriage*Drive.REFLECTED/(carriage+Drive.REFLECTED)
	var w := sqrt(k/reduced)
	# Compression-only viscous loss. No dashpot traction on separation.
	var a := w*(DAMPING-sqrt(DAMPING*DAMPING-1.))
	var b := w*(DAMPING+sqrt(DAMPING*DAMPING-1.))
	var peak_time := log(b/a)/(b-a)
	var peak := speed*(exp(-a*peak_time)-exp(-b*peak_time))/(b-a)
	var release := peak_time+PI/(2.*w)
	var rebound := peak*w
	var acceleration := load/reduced
	var flight := 2.*rebound/acceleration
	var displacement := 0.
	var gap := 0.
	var force := 0.
	var state := "Seated"
	var velocity := 0.
	var incoming := speed
	# Superpose the short impact on a preloaded seat. Flight is ballistic
	# under drum pull. After each return solve a fresh, lower energy hit.
	for hit in 6:
		if speed <= 0. or age < 0.: break
		if age < peak_time:
			state = "Compressing"
			displacement = speed*(exp(-a*age)-exp(-b*age))/(b-a)
			velocity = speed*(b*exp(-b*age)-a*exp(-a*age))/(b-a)
			force = k*displacement+reduced*(a+b)*velocity
			break
		var amplitude := peak*speed/incoming
		if age < release:
			state = "Recovering"
			displacement = amplitude*cos(w*(age-peak_time))
			velocity = -w*amplitude*sin(w*(age-peak_time))
			force = k*displacement
			break
		age -= release
		speed = amplitude*w
		var duration := 2.*speed/acceleration
		if speed*duration*.25 < .000001: break
		if age < duration:
			state = "Rebounding"
			gap = age*(speed-.5*acceleration*age)
			velocity = acceleration*age-speed
			break
		age -= duration
	return {"mode":state,"gap":gap,"velocity":velocity,"reaction":0. if gap>0. else load+force,
		"tooth_flex":displacement*k/tooth_k,"dog_flex":displacement*k/dog_k,
		"peak":peak,"incoming":incoming,"outgoing":rebound,"release_time":release,
		"peak_time":peak_time,"flight":flight,"effective_mass":reduced,"stiffness":k}
