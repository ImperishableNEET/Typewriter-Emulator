extends SceneTree
const Transfer = preload("res://machines/hilda/HildaTransfer.gd")
const Contact = Transfer.Contact
var failures := 0
func check(ok: bool, message: String):
	if not ok:
		failures += 1
		if failures < 6: push_error(message)

func _initialize(): call_deferred("run")

func run():
	if OS.get_environment("HILDA_QA") != "isolated":
		quit(2)
		return
	change_scene_to_file("res://machines/hilda/HildaDesk.tscn")
	await process_frame
	await process_frame
	var rig = current_scene.machine
	rig.set_process(false)
	var original: PackedVector3Array = rig.star_rest.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	for col in 20:
		for receiver in [true,false]:
			var final := Transfer.sample(.68 if receiver else 1.,1.,0.,1.,1.,0.,1.,.03,col)
			var index := (col+10)%20
			check(final.tooth == index and final.mode == "Seated","Tooth address")
			var energy: float = final.effective_mass*final.incoming*final.incoming*.5
			var stored: float = final.stiffness*final.peak*final.peak*.5
			check(stored>0. and stored<energy,"Passive compression")
			check(is_equal_approx(stored,final.effective_mass*final.outgoing*final.outgoing*.5),"Recovery energy")
			var peak := Transfer.sample(final.hit+final.peak_time,1.,0.,1.,1.,0.,1.,.03,col)
			check(is_equal_approx(peak.tooth_flex+peak.dog_flex,final.peak),"Series deflection")
			check(peak.reaction>final.reaction,"Impact reaction")
			rig._pose_dogs(peak.release,peak.receive,peak.reset,peak.lock)
			rig._place_column(col+peak.travel,0.,peak)
			var bent: PackedVector3Array = rig.star.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
			var changed := 0
			for i in original.size():
				if original[i].distance_to(bent[i])<.000001: continue
				changed+=1
				var v := original[i]
				check(posmod(floori(atan2(v.x,v.y)/Contact.STEP),20)==index,"Adjacent tooth bent")
			check(changed>0,"Tooth failed to bend")
			check(rig.pallets[int(receiver)].mesh!=rig.pallet_rest[int(receiver)] and rig.pallets[int(not receiver)].mesh==rig.pallet_rest[int(not receiver)],"Wrong pallet")
			var rebound := Transfer.sample(final.hit+final.release_time+final.flight*.5,1.,0.,1.,1.,0.,1.,.03,col)
			check(rebound.gap>0. and rebound.lock=="" and rebound.reaction==0.,"No traction across gap")
			rig._place_column(col+rebound.travel,0.,rebound)
			check(rig.star.mesh==rig.star_rest and rig.pallets[int(receiver)].mesh==rig.pallet_rest[int(receiver)],"Elastic recovery")
	var soft := Transfer.sample(1.,1.,0.,1.,1.,0.,1.,.03,30.,0,.5)
	var skip := Transfer.sample(1.,1.,.21,1.,1.,0.,1.,.03,30.,0,.5)
	check(soft.tooth==0 and skip.tooth==1 and soft.stiffness<skip.stiffness,"Individual stiffness and skip")
	check(Transfer.sample(1.,.7).hit<0.,"Pile created impact")
	if failures==0: print("HILDA_CONTACT_OK")
	quit(int(failures>0))
