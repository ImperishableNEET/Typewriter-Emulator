extends SceneTree
const Documents = preload("res://machines/hilda/HildaDocuments.gd")
var failed:bool=false
func _initialize():
	call_deferred("run")
func check(condition:bool, message:String):
	if not condition:
		failed=true
		push_error(message)
func run():
	if OS.get_environment("HILDA_QA") != "isolated":
		quit(2)
		return
	change_scene_to_file("res://machines/hilda/HildaDesk.tscn")
	await process_frame
	await process_frame
	var desk=current_scene
	desk.writer.reset()
	desk.browse(-1)
	var documents: Node = desk.documents
	var actions=Documents.Action
	documents.run(actions.INSERT_CARBON)
	desk.type_character("h")
	desk.machine.flush()
	check(desk.writer.data.events.size()==1 and desk.writer.data.events[0].carbon,"Carbon records a stroke")
	var file="user://regression.hilda"
	documents.write_session(file)
	check(FileAccess.file_exists(file),"Session saved")
	documents.load_stock("Postcard")
	check(desk.writer.data.paper=="Postcard" and desk.writer.data.finished_pages.size()==1,"Postcard mounted after initial sheet archived")
	desk.browse(0)
	documents.run(actions.VIEW_CARBON)
	check(desk.paper.carbon and desk.paper.archived!=null,"Archived carbon display enabled")
	documents.file_action=actions.PNG
	documents.file_chosen("user://regression")
	var image=Image.load_from_file("user://regression.png")
	check(image and image.get_size()==Vector2i(1110,1436),"Exported original archived stock dimensions")
	documents.file_action=actions.PDF
	documents.file_chosen("user://regression")
	check(FileAccess.get_file_as_bytes("user://regression.pdf").slice(0,4).get_string_from_ascii()=="%PDF","Exported PDF")
	documents.open_session(file)
	check(desk.writer.data.paper=="Letter" and desk.writer.data.events.size()==1,"Session reopened")
	check(desk.writer.data.events[0].carbon,"Saved carbon strike retained")
	var panel:Control=desk.paper.get_parent()
	var dock:Node=panel.get_parent()
	documents.toggle_window()
	check(panel.get_parent()!=dock,"Detached the live sheet")
	documents.toggle_window()
	check(panel.get_parent()==dock,"Docked the live sheet")
	if not failed: print("HILDA_DOCUMENTS_OK")
	quit(int(failed))
