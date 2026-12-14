extends RefCounted

# An external test script can observe save boundaries in its own process.
static var write_checkpoint: Callable

static func write_with_backup(path: String, contents: String, preserve_backup := false) -> bool:
	var target := ProjectSettings.globalize_path(path)
	var pending := target + ".tmp"
	var backup := target + ".bak"
	var file := FileAccess.open(pending, FileAccess.WRITE)
	if file == null:
		return false
	if write_checkpoint.is_valid():
		write_checkpoint.call("pending_opened")
	file.store_string(contents)
	file.flush()
	var write_error := file.get_error()
	file.close()
	if write_error != OK:
		DirAccess.remove_absolute(pending)
		return false
	# Stage the previous primary, then publish the replacement before rotating
	# the recovery copy. An interruption leaves a primary or recovery file.
	var backup_pending := backup + ".tmp"
	var has_primary := not preserve_backup and FileAccess.file_exists(target)
	if has_primary and DirAccess.copy_absolute(target, backup_pending) != OK:
		DirAccess.remove_absolute(backup_pending)
		DirAccess.remove_absolute(pending)
		return false
	if write_checkpoint.is_valid():
		write_checkpoint.call("before_publish")
	if DirAccess.rename_absolute(pending, target) != OK:
		DirAccess.remove_absolute(pending)
		if has_primary:
			DirAccess.remove_absolute(backup_pending)
		return false
	if write_checkpoint.is_valid():
		write_checkpoint.call("after_publish")
	if has_primary and DirAccess.rename_absolute(backup_pending, backup) != OK:
		DirAccess.remove_absolute(backup_pending)
	return true
