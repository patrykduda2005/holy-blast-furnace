extends Node

enum Level {
	DEBUG,
	INFO,
	WARN,
	ERROR,
	CRITICAL,
}

const LEVEL_NAMES: Dictionary = {
	Level.DEBUG: "DEBUG",
	Level.INFO: "INFO",
	Level.WARN: "WARN",
	Level.ERROR: "ERROR",
	Level.CRITICAL: "CRITICAL",
}

const LOG_DIR: String = "user://logs"
const LOG_FILE_PATH: String = "user://logs/game.log"
const OLD_LOG_FILE_PATH: String = "user://logs/game.log.old"
const MAX_LOG_SIZE_BYTES: int = 512 * 1024 # 512 KB rotacja
const MAX_RECENT_ENTRIES: int = 50

signal log_added(entry: Dictionary)
signal alert_triggered(level_name: String, module: String, message: String)

var recent_logs: Array[Dictionary] = []


func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(LOG_DIR))
	_rotate_if_needed()
	info("System", "GameLogger initialized. Log file: " + ProjectSettings.globalize_path(LOG_FILE_PATH))


func debug(module: String, message: String) -> void:
	log_event(Level.DEBUG, module, message)


func info(module: String, message: String) -> void:
	log_event(Level.INFO, module, message)


func warn(module: String, message: String) -> void:
	log_event(Level.WARN, module, message)


func error(module: String, message: String) -> void:
	log_event(Level.ERROR, module, message)


func critical(module: String, message: String) -> void:
	log_event(Level.CRITICAL, module, message)


func log_event(level: Level, module: String, message: String) -> void:
	var timestamp: String = Time.get_datetime_string_from_system(false, true)
	var level_name: String = LEVEL_NAMES.get(level, "INFO")
	var formatted: String = "[%s][%s][%s] %s" % [timestamp, level_name, module, message]

	# 1. Konsola edytora
	if level == Level.ERROR or level == Level.CRITICAL:
		push_error(formatted)
	elif level == Level.WARN:
		push_warning(formatted)
	else:
		print(formatted)

	# 2. Zapis do pliku
	_append_to_file(formatted)

	# 3. Bufor w pamięci dla panelu F3
	var entry: Dictionary = {
		"timestamp": timestamp,
		"level": level,
		"level_name": level_name,
		"module": module,
		"message": message,
		"formatted": formatted,
	}
	recent_logs.append(entry)
	if recent_logs.size() > MAX_RECENT_ENTRIES:
		recent_logs.pop_front()

	log_added.emit(entry)

	# 4. Automatyczny alert dla błędów ERROR / CRITICAL
	if level == Level.ERROR or level == Level.CRITICAL:
		alert_triggered.emit(level_name, module, message)


func _append_to_file(line: String) -> void:
	_rotate_if_needed()
	var file: FileAccess
	if FileAccess.file_exists(LOG_FILE_PATH):
		file = FileAccess.open(LOG_FILE_PATH, FileAccess.READ_WRITE)
		if file != null:
			file.seek_end()
	else:
		file = FileAccess.open(LOG_FILE_PATH, FileAccess.WRITE)

	if file != null:
		file.store_line(line)
		file.close()


func _rotate_if_needed() -> void:
	if not FileAccess.file_exists(LOG_FILE_PATH):
		return
	var file: FileAccess = FileAccess.open(LOG_FILE_PATH, FileAccess.READ)
	if file == null:
		return
	var size: int = file.get_length()
	file.close()

	if size >= MAX_LOG_SIZE_BYTES:
		var abs_current: String = ProjectSettings.globalize_path(LOG_FILE_PATH)
		var abs_old: String = ProjectSettings.globalize_path(OLD_LOG_FILE_PATH)
		if FileAccess.file_exists(OLD_LOG_FILE_PATH):
			DirAccess.remove_absolute(abs_old)
		DirAccess.rename_absolute(abs_current, abs_old)
