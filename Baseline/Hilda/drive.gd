extends SceneTree
const Drive = preload("res://machines/hilda/HildaDrive.gd")
const Transfer = preload("res://machines/hilda/HildaTransfer.gd")
var failed := false

func check(ok: bool, message: String):
	if not ok:
		push_error(message)
		failed = true

func _initialize():
	for x in [-55.,0.,55.]:
		check(Drive.tension(x)>Drive.tension(x-1.),"Return winds drum")
		for m in [.75,1.,1.25]:
			for p in [.65,1.,1.5]:
				var t := Drive.arrival(.5,x,p,m)
				check(absf(Drive.advance(t,x,p,m)-.5)<.00001,"Half-pitch arrival")
				var v := (Drive.advance(t+.00001,x,p,m)-Drive.advance(t-.00001,x,p,m))/.00002
				var work := .5*(Drive.tension(x-.25,p)-Drive.DRAG)
				check(absf(work-.5*(Drive.MASS*m+Drive.REFLECTED)*v*v)<.00001,"Energy before dog impact")
				check(Transfer.sample(1.,1.,0.,p,m,x).travel==1.,"Normal catch")
			var d: float = x+56.
			var end := Drive.tab_time(d,x,m)
			check(absf(Drive.tab_distance(end,x,m)-d)<.0001,"Tab reaches selected stop")
			check(Drive.tab_distance(end*.5,x,m)<d,"Tab brake permits travel")
		check(Drive.tab_time(4.,x,1.25)>Drive.tab_time(4.,x,.75),"Mass slows tab")
		check(Drive.advance(.06,x,1.,1.25)<Drive.advance(.06,x,1.,.75),"Mass slows first advance")
	if not failed: print("HILDA_DRIVE_OK")
	quit(int(failed))
