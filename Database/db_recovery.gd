extends RefCounted
## Operacje na plikach baz SQLite: diagnoza, backup (.bak), kwarantanna i przywracanie.
## Nie wyświetla komunikatów - o tym decyduje SQLite_manager.gd.

const BACKUP_SUFFIX: String = ".bak"
const CORRUPT_SUFFIX: String = ".corrupt"
const _SIDE_FILES: Array[String] = ["-journal", "-wal", "-shm"]


static func backup_path(path: String) -> String:
	return path + BACKUP_SUFFIX


static func corrupt_path(path: String) -> String:
	return path + CORRUPT_SUFFIX


static func file_size(path: String) -> int:
	var file: FileAccess = FileAccess.open(path, FileAccess.READ)
	if file == null:
		return -1
	return file.get_length()


## OK, ERR_FILE_NOT_FOUND, ERR_FILE_CORRUPT, ERR_BUSY albo ERR_CANT_OPEN.
## Tylko ERR_FILE_CORRUPT uprawnia do podmiany pliku - zablokowana albo niedostępna
## baza (np. druga instancja gry, brak uprawnień) nie może zostać nadpisana.
static func check_database(path: String) -> Error:
	if DirAccess.dir_exists_absolute(path):
		return ERR_CANT_OPEN
	if not FileAccess.file_exists(path):
		return ERR_FILE_NOT_FOUND
	var size: int = file_size(path)
	if size < 0:
		return ERR_CANT_OPEN
	if size == 0:
		# Pusty plik to dla SQLite poprawna pusta baza; jeśli mamy backup, to znaczy,
		# że dane zostały ucięte.
		return ERR_FILE_CORRUPT if FileAccess.file_exists(backup_path(path)) else OK

	var db: SQLite = SQLite.new()
	db.path = path
	db.verbosity_level = SQLite.QUIET
	if not db.open_db():
		return ERR_CANT_OPEN

	var result: Error = OK
	if db.query("PRAGMA quick_check;"):
		var rows: Array = db.query_result
		if rows.size() != 1 or str(rows[0].get("quick_check", "")) != "ok":
			result = ERR_FILE_CORRUPT
	else:
		result = _classify(db.error_message)
	db.close_db()
	return result


## Wywołujący musi wcześniej potwierdzić, że plik źródłowy jest zdrowy.
## Zapis przez plik .tmp sprawia, że przerwane kopiowanie nie niszczy starego backupu.
static func create_backup(path: String) -> Error:
	if file_size(path) <= 0:
		return ERR_FILE_NOT_FOUND
	var temp_path: String = backup_path(path) + ".tmp"
	var error: Error = DirAccess.copy_absolute(path, temp_path)
	if error != OK:
		return error
	return DirAccess.rename_absolute(temp_path, backup_path(path))


static func has_usable_backup(path: String) -> bool:
	var backup: String = backup_path(path)
	return file_size(backup) > 0 and check_database(backup) == OK


## Odkłada uszkodzony plik jako .corrupt, żeby nic nie zostało bezpowrotnie usunięte.
static func quarantine(path: String) -> Error:
	if not FileAccess.file_exists(path):
		return OK
	var target: String = corrupt_path(path)
	if FileAccess.file_exists(target):
		DirAccess.remove_absolute(target)
	var error: Error = DirAccess.rename_absolute(path, target)
	if error == OK:
		_remove_side_files(path)
	return error


static func restore_backup(path: String) -> Error:
	if not FileAccess.file_exists(backup_path(path)):
		return ERR_FILE_NOT_FOUND
	if not has_usable_backup(path):
		return ERR_FILE_CORRUPT
	# Stary dziennik należący do uszkodzonego pliku mógłby zepsuć przywróconą kopię.
	_remove_side_files(path)
	return DirAccess.copy_absolute(backup_path(path), path)


static func _remove_side_files(path: String) -> void:
	for suffix: String in _SIDE_FILES:
		if FileAccess.file_exists(path + suffix):
			DirAccess.remove_absolute(path + suffix)


static func _classify(message: String) -> Error:
	var text: String = message.to_lower()
	if text.contains("locked") or text.contains("busy"):
		return ERR_BUSY
	for marker: String in ["not a database", "malformed", "corrupt", "unsupported file format"]:
		if text.contains(marker):
			return ERR_FILE_CORRUPT
	return ERR_CANT_OPEN
