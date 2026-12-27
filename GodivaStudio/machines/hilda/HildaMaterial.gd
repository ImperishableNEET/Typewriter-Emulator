extends RefCounted
## Isolated SM9 experiment. Units N, mm, MPa. The two differently
## bevelled dogs bear on separate axial bands of each starwheel tooth.
const Contact = preload("res://machines/hilda/HildaContact.gd")
const PITCH := 2.54
const COUNT := Contact.COUNT
const DEPTH := [.001,.005,.010,.020,.050]
# Projected areas from the imported mesh, receiver then holding dog.
const AREA := [[.00005526,.00138138,.00483285,.01280116,.04366806],
	[.04235365,.08182719,.11398983,.18138061,.33229074]]
const NORMAL := [1.33717146,1.34468871]
const TANGENT := .65363341
const ARM := [1.502776,1.563554]
const WIDTH := 3.1
const ROOT := 2.*10.2*sin(.475*Contact.STEP)
const LIMIT := .05
const MODULUS := 200000.
const WEAR_K := .0001
var force_unit := 4.
var strength := 600.
var hardness := 3000.
var slip := .10
var patch := 2
var wear := [[],[]]
var dent := [[],[]]
var cycles := [[],[]]
var bend := []
var notice := ""

func _init():
	reset()

func reset():
	for values in [wear[0],wear[1],dent[0],dent[1],cycles[0],cycles[1],bend]:
		values.resize(COUNT)
		values.fill(0.)
	notice = ""

func loss(track: int, tooth: int) -> float:
	return (wear[track][tooth]+dent[track][tooth]+bend[tooth])/(PITCH*NORMAL[track])

# Rectangular elastic-perfectly plastic cantilever unloaded elastically.
# Same curvature integral as Godiva, with SM9 profile dimensions.
func residual(stress: float, arm: float) -> float:
	var r := stress/strength
	if r <= 1. or r >= 1.5: return 0.
	var x := sqrt(3.-2.*r)
	var integral := pow(1.-x,3)*(13.+3.*x-3.*x*x-x*x*x)/(24.*r*r)
	return integral*arm*arm*2.*strength/(MODULUS*ROOT)

func evaluate(pose: Dictionary) -> Dictionary:
	if pose.hit < 0. or pose.incoming <= 0.: return {}
	var track := 0 if pose.receiving else 1
	var tooth: int = pose.tooth
	var area: float = AREA[track][patch]
	var normal: float = NORMAL[track]
	var static_force: float = pose.load
	var force: float = (static_force+pose.stiffness*pose.peak)*force_unit/normal
	var stress: float = 6.*force*ARM[track]/(WIDTH*ROOT*ROOT)
	# Trial bearing at maximum compression, excluding the entry dashpot
	# spike. Ideal slider in series with the elastic seat. Plastic work
	# consumes only stored energy above the remaining yield headroom.
	var k: float = pose.stiffness*force_unit/(PITCH*normal*normal)
	var closure: float = pose.peak*PITCH*normal
	var headroom := hardness*area-static_force*force_unit/normal
	var set_mm := 0.
	if headroom > 0. and force > hardness*area:
		set_mm = .5*k*(closure*closure-pow(headroom/k,2))/headroom
	# Integrate F |dx| over compression and recovery via kinetic energy.
	# Each later hit begins with the preceding separation speed. No
	# work accrues during flight or static lock. Slip is a scenario input.
	var speed: float = pose.incoming
	var ratio: float = pose.outgoing/speed
	var work := 0.
	var slide := 0.
	for i in 6:
		var distance: float = 2.*pose.peak*speed/pose.incoming
		var outgoing := speed*ratio
		work += .5*pose.effective_mass*(speed*speed+outgoing*outgoing)+static_force*distance
		slide += distance
		speed = outgoing
		if .5*speed*speed*pose.effective_mass/static_force < .000001: break
	var volume := WEAR_K*work*force_unit*PITCH*TANGENT*slip/(normal*hardness)
	return {"tooth":tooth,"track":track,"area":area,"force":force,"stress":stress,
		"pressure":force/area,"dent":set_mm,"bend":residual(stress,ARM[track]),
		"wear":volume/AREA[track][-1],"slide":slide*PITCH*TANGENT*slip,
		"invalid":headroom<=0. or stress>=1.5*strength}

func apply_block(receiver: Dictionary, holding: Dictionary, count: int) -> bool:
	var results := [evaluate(receiver),evaluate(holding)]
	if count<=0 or results[0].is_empty() or results[1].is_empty() or not receiver.receiving or holding.receiving:
		notice = "Two completed catches required."
		return false
	var next_bend := bend.duplicate()
	for r in results:
		if r.invalid:
			notice = "Outside preload or root limit. No change."
			return false
		next_bend[r.tooth] = maxf(next_bend[r.tooth],r.bend)
	for r in results:
		for face in 2:
			var total: float = wear[face][r.tooth]+next_bend[r.tooth]
			var impression: float = dent[face][r.tooth]
			if face==r.track:
				total += count*r.wear
				impression = maxf(impression,r.dent)
			if total+impression > LIMIT:
				notice = "Beyond 50 µm loss. Block rejected."
				return false
	bend = next_bend
	for r in results:
		cycles[r.track][r.tooth] += count
		wear[r.track][r.tooth] += count*r.wear
		dent[r.track][r.tooth] = maxf(dent[r.track][r.tooth],r.dent)
	notice = "Applied %d strokes." % count
	return true
