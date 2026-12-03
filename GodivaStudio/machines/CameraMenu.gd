extends RefCounted
## OptionButton and PopupMenu both accept labeled items with explicit mode IDs.

static func populate(menu, free_mode: int, overview_mode: int, presets: Dictionary = {}):
	menu.add_item("Free camera", free_mode)
	menu.add_item("Internal overview", overview_mode)
	for mode in presets:
		menu.add_item(presets[mode], mode)
