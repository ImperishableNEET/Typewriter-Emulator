extends RefCounted
## IBM service manual pp. 40, 57, 62. Quasi-static replay, not a calibrated
## impact solver. Scene dimensions in cm from SerenaDetentHardware.
const PITCH := TAU*1.12/22.
const TIP := .008/PITCH
# Mid-range of IBM's .050–.060 inch total skirt play. Assume centered
# free play for this comparison. The real split depends on homing and load.
const PLAY := .055*2.54/(2.*PITCH)
const DEPTH := .17

# Rise needed to clear a flank at angular error x in teeth.
static func clearance(x: float) -> float:
	var u := minf(.5,absf(x)+TIP)
	return .30*u if u<.25 else .075+.38*(u-.25)

static func travel_for_gap(gap: float) -> float:
	# Nose at (y,z)=(.36,1.42) from the lever pivot, with 10° throw.
	var theta := asin((.36-gap)/sqrt(.36*.36+1.42*1.42))
	return clampf(1.-(atan2(.36,1.42)-theta)/deg_to_rad(10.),0.,1.)

static func entry_time(timing: Dictionary) -> float:
	var travel := travel_for_gap(DEPTH)
	var u := .5-sin(asin(1.-2.*travel)/3.)
	return lerpf(timing.rotate_detent_start,timing.detent_end,u)

static func decide(head: float, target: int) -> Dictionary:
	var tooth := roundi(head)
	var error := head-tooth
	var seated := absf(error)<=PLAY
	return {"entry":head,"tooth":tooth,"delta":tooth-target,"seated":seated,
		"outcome":("correct" if tooth==target else "wrong notch") if seated else "blocked",
		"limit":1. if seated else travel_for_gap(clearance(error))}

static func pose(result: Dictionary, free: float, travel: float) -> Dictionary:
	var start := travel_for_gap(DEPTH)
	var lift := minf(travel,result.limit)
	var head := free
	if lift>start:
		# Clamp the nose against the shrinking V opening. Once entry is
		# missed, hold the approach position until the cam withdraws.
		var angle := deg_to_rad(10.*(1.-lift))
		var gap := .36*(1.-cos(angle))+1.42*sin(angle)
		var room := maxf(0.,(gap/.30 if gap<.075 else .25+(gap-.075)/.38)-TIP)
		var tooth: float = result.tooth
		var guided := clampf(result.entry,tooth-room,tooth+room) if result.seated else float(result.entry)
		head = guided
	return {"angle":head,"travel":lift}
