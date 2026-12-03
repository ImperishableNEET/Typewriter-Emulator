extends SceneTree

const Scene := preload("res://machines/serena/SerenaDesk.tscn")
var errors := 0

func _initialize():
	call_deferred("run")

func check(ok: bool, message: String):
	if not ok:
		push_error(message)
		errors += 1

func run():
	var desk = Scene.instantiate()
	root.add_child(desk)
	desk.set_process(false)
	var machine = desk.mechanism
	var view = desk.view
	machine.powered = true
	for pitch in [10,12]:
		machine.pitch = pitch
		machine.tab_stops.clear()
		var target := 24 if pitch == 10 else 30
		desk.locate(target)
		check(machine.strike("tab_set"),"Set key accepted")
		machine.tick(1.0)
		check(machine.tab_stops == ([20,30] if pitch == 10 else [30]),"Correct physical blades set")
		desk.locate(-120)
		check(machine.strike("tab"),"Tab key accepted")
		var event: Dictionary = machine.active.duplicate(true)
		var contact: Dictionary = machine.pose(event,0.72)
		var drop: Dictionary = machine.pose(event,0.85)
		view.set_pose(contact)
		var pawl_x: float = view.parts.TabLeverPawl.global_position.x
		var stud_x: float = view.parts.TabMountStud.global_position.x
		view.set_pose(drop)
		check(is_equal_approx(drop.position-contact.position,2.4),"Pawl release follows .020 inch of overrun")
		check(is_equal_approx(pawl_x,view.parts.TabLeverPawl.global_position.x),"Lever stays banked")
		check(view.parts.TabMountStud.global_position.x > stud_x,"Carrier stud travels through slot")
		check(machine.pose(event,0.88).escape_pawl < 0.001 and machine.pose(event,0.88).tab_latch > 0.99,"Pawl enters before tab latch releases")
		var almost: Dictionary = machine.pose(event,0.94)
		var seated: Dictionary = machine.pose(event,0.96)
		check(almost.position < seated.position and is_equal_approx(almost.position+almost.escape_slide,seated.position),"Pawl banks while carrier takes up remaining slot travel")
		machine.tick(1.0)
		check(machine.position == target,"Carrier seated at selected pitch tooth")
		check(machine.strike("m"),"m key accepted after tab")
		machine.tick(1.0)
		check(machine.impressions[-1].position == target and machine.position == target + machine.column_step(),"m printed at target and escaped one tooth")
		desk.locate(target)
		machine.strike("tab_clear")
		machine.tick(1.0)
		check(machine.tab_stops.is_empty(),"Clear withdrew selected blades")
	if errors == 0:
		print("SERENA_TABULATOR_OK")
	quit(1 if errors else 0)
