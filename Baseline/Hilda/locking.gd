extends SceneTree
const Transfer = preload("res://machines/hilda/HildaTransfer.gd")
var failed := false

func check(ok: bool, message: String):
	if not ok and not failed:
		push_error(message)
		failed = true

func _initialize():
	check(Transfer.sample(1.,1.,0.,1.,1.,0.,1.,.09).travel == 0., "Lost lift must pile")
	check(Transfer.sample(1.,1.,0.,1.,1.,0.,1.,.07).travel == 1., "Sufficient lift must release")
	check(Transfer.sample(.56).tension < Transfer.sample(0.).tension, "Dog spring unloads")
	check(Transfer.sample(.56).compression > Transfer.sample(0.).compression, "Rocker spring loads")
	check(Transfer.sample(.73,1.,0.,1.,1.,0.,1.25).travel > Transfer.sample(.73,1.,0.,1.,1.,0.,.75).travel, "Higher rate releases receiver sooner")
	check(Transfer.reverse_offset(.01,0.) == .01 and Transfer.reverse_offset(2.,0.) == Transfer.RACK_PLAY and Transfer.reverse_offset(2.,1.) == 0.,"Opposite flanks and take-up")
	for spring in [.75,1.,1.25]:
		for mass in [.75,1.,1.25]:
			for pull in [.65,1.,1.5]:
				for delay in [0.,.14,.18,.21,.24]:
					var previous := 0.
					for i in 501:
						var pose := Transfer.sample(i*.002,1.,delay,pull,mass,20.,spring)
						check(pose.travel >= previous-.00001,"Carriage reversed during advance")
						check((pose.lock == "") == (pose.reaction == 0.),"Free flight carries no reaction")
						if pose.lock == "Receiving":
							check(pose.travel == .5,"Receiver leaked")
						if pose.lock == "Holding":
							check(pose.travel == floor(pose.travel),"Holding face between teeth")
							if pose.travel > 0.: check(pose.release < .001 and pose.reset < .001,"Locked with loose dog out")
						if i == 500 and delay == 0.: check(pose.travel == 1.,"Normal transfer failed")
						previous = pose.travel
	if not failed: print("HILDA_LOCKING_OK")
	quit(int(failed))
