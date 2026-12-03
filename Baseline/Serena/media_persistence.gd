extends "pointer.gd"

const Session := preload("res://machines/serena/SerenaSession.gd")
const MANUAL := "user://media-service.serena"

func capture_desk():
	desk = current_scene
	machine = desk.mechanism
	view = desk.view
	grab = view.pointer
	desk.set_process(false)

func route_pull(kind: String, index: int):
	var entry: Dictionary = view.media_grab.spans["%s_span_%d" % [kind,index]]
	var node: MeshInstance3D = entry.node
	var world := node.global_position
	view.media_grab.begin(view.media_grab.id_for(kind,index),world)
	view.media_grab.drag(grab.screen_point(world+Vector3.UP))
	view.media_grab.finish(false)

func run():
	if OS.get_environment("SERENA_TEST_PROFILE") != "isolated" or FileAccess.file_exists(Session.AUTOSAVE_PATH):
		push_error("Use an empty isolated Serena test profile")
		quit(2)
		return
	change_scene_to_packed(Desk)
	await scene_changed_or_ready()
	capture_desk()
	desk.locate(0)
	desk.set_motor_power(true)
	machine.tick(1.)
	desk.strike_key("m")
	machine.tick(1.)
	desk.set_motor_power(false)
	machine.tick(1.)
	view.advance_service(1.,0.)
	desk.refresh_display()
	route_pull("ribbon",1)
	route_pull("ribbon",2)
	route_pull("tape",3)
	var lengths: Dictionary = view.media_grab.snapshot()
	check(lengths.get("ribbon",{}).size()==2 and lengths.get("tape",{}).size()==1,"Three distinct runs acquired slack")
	await create_timer(.8).timeout
	var automatic := Session.read_document(Session.AUTOSAVE_PATH)
	check(automatic.get("state",{}).get("media",{}).get("slack",{}).get("ribbon",{}).size()==2,"Pulling and releasing alone triggers autosave")
	desk.document_action = "save"
	desk.document_file_selected(MANUAL)
	var saved := Session.read_document(MANUAL)
	check(saved.state.media.slack.ribbon.size()==2 and saved.state.media.slack.tape.size()==1,"Save As records both media")
	desk.on_loading_menu(7)
	check(desk.media_dialog.visible and desk.media_dialog.dialog_text.contains("mm slack") and desk.media_dialog.dialog_text.contains("last contact at step 0, track 1"),"The operator can inspect supply, take-up, local slack and the last contact from the loading menu")
	desk.media_dialog.hide()
	var inventory: Dictionary = machine.media_inventory.snapshot()
	desk.on_loading_menu(8)
	check(machine.media_inventory.snapshot()==inventory,"Fresh media cannot be fitted while the old cassette is still seated")
	desk.switch_machine("hilda")
	await scene_changed_or_ready()
	check(current_scene.scene_file_path.ends_with("HildaDesk.tscn"),"The desk switched away")
	current_scene.switch_machine("serena")
	await scene_changed_or_ready()
	capture_desk()
	var restored: Dictionary = view.media_grab.snapshot()
	check(is_equal_approx(restored.ribbon["1"][2],lengths.ribbon["1"][2]) and is_equal_approx(restored.ribbon["2"][2],lengths.ribbon["2"][2]) and is_equal_approx(restored.tape["3"][2],lengths.tape["3"][2]),"Both media retain per-span lengths across a machine switch")
	check(machine.media_inventory.snapshot()==inventory,"Media wear and feed addresses survive reopening")
	# Leave the actual service mechanism in a recoverable mid-thread state.
	desk.locate(0)
	check(desk.request_load("tape"),"Opened tape load lever")
	view.advance_service(1.,0.)
	check(desk.service_request("supply"),"Lifted supply")
	view.advance_service(1.,0.)
	check(desk.service_request("takeup"),"Lifted take-up")
	view.advance_service(1.,0.)
	check(desk.service_request("supply"),"Reseated supply")
	view.advance_service(1.,0.)
	check(desk.thread_consumable() and desk.thread_consumable(),"Threaded the first two guides")
	desk.refresh_display()
	desk.document_action = "save"
	desk.document_file_selected("user://partial.serena")
	desk.document_action = "open"
	desk.document_file_selected(MANUAL)
	check(view.service.load_mode.is_empty() and view.service.threaded.tape==5 and not view.service.away.has("takeup") and view.media_grab.snapshot().has("tape"),"Explicit load restores the previous fully threaded tape and slack")
	desk.document_file_selected("user://partial.serena")
	check(view.service.load_mode=="tape" and view.service.threaded.tape==2 and view.service.away.has("takeup") and view.service.amount.takeup==1. and view.service.lever_progress.tape==1.,"Explicit load restores removed take-up, service lever and exact threading stage")
	check(view.media_grab.snapshot().has("ribbon") and not view.media_grab.snapshot().has("tape"),"Service removal clears only the affected material")
	check(desk.thread_consumable() and desk.thread_consumable(),"Restored operator can thread the remaining two guides")
	check(desk.service_request("takeup"),"Restored operator can seat the take-up")
	view.advance_service(1.,0.)
	check(desk.thread_consumable() and desk.request_load("tape"),"Restored loading procedure can finish")
	# Reject malformed media without partially changing the running desk.
	var invalid: Dictionary = saved.duplicate(true)
	invalid.state.media.service.load_mode="ribbon"
	invalid.state.media.service.cover_open=false
	var file := FileAccess.open("user://invalid-media.serena",FileAccess.WRITE)
	file.store_string(JSON.stringify(invalid))
	file.close()
	check(not Session.load_file("user://invalid-media.serena",machine,desk.archive) and machine.impressions.size()==1,"Invalid media state is rejected before applying the document")
	view.advance_service(1.,0.)
	check(desk.request_load("ribbon"),"Opened the cassette lever")
	view.advance_service(1.,0.)
	check(desk.service_request("cassette"),"Parked the prior cassette")
	view.advance_service(1.,0.)
	desk.on_loading_menu(8)
	check(not view.service.away.has("cassette") and view.service.threaded.ribbon==0 and machine.media_inventory.material_step("ribbon")==0 and machine.media_inventory.last_contact("ribbon").is_empty(),
		"An explicitly fresh cassette resets its wear after seating and still needs threading")
	desk.refresh_display()
	var rig = view.ribbon_hardware
	var test_pose := {"ribbon_material_step":2500./machine.media_inventory.RIBBON_STEP_CM,"ribbon_position":12000.,
		"tape_material_step":3.,"tape_position":17.}
	rig.apply(view,test_pose)
	check(rig.film_packs[-1].scale.x<.99 and rig.film_packs[1].scale.x>1.01,
		"Film stock area moves from the supply pack to the take-up without resizing its hubs")
	check(is_equal_approx(rig.film_surfaces.tape[2].get_shader_parameter("travel"),3.*machine.media_inventory.TAPE_STEP_CM),
		"Tape surface follows actual capped material travel rather than the mechanical ratchet count")
	if failures == 0: print("SERENA_MEDIA_PERSISTENCE_OK")
	quit(1 if failures else 0)

func scene_changed_or_ready():
	await process_frame
	await process_frame
