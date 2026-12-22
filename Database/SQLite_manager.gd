extends Node

## Błąd operacji na bazie albo informacja o odzyskaniu danych.
signal database_error(code: Error, message: String)

const DbRecovery = preload("res://Database/db_recovery.gd")
const ErrorDialog = preload("res://utils/error_dialog.gd")

## Testy ustawiają Engine.set_meta(DATA_DIR_META, "user://...") w _init(), czyli zanim
## wystartują autoloady, dzięki czemu prawdziwe bazy gracza nie są nawet otwierane.
const DATA_DIR_META: StringName = &"hbf_database_dir"

const DEFAULT_SETTINGS: Dictionary = {"window_mode": "Windowed", "resolution": "1920x1080"}
const WINDOW_MODES: Array[String] = ["Windowed", "Fullscreen"]

const SCHEMA: Dictionary = {
	"settings": [
		"""
		CREATE TABLE IF NOT EXISTS settings (
			id INTEGER PRIMARY KEY CHECK (id = 1),
			window_mode TEXT NOT NULL,
			resolution TEXT NOT NULL
		);
		""",
		"INSERT OR IGNORE INTO settings (id, window_mode, resolution) VALUES (1, 'Windowed', '1920x1080');",
	],
	"users": [
		"""
		CREATE TABLE IF NOT EXISTS users (
			id INTEGER PRIMARY KEY AUTOINCREMENT,
			username VARCHAR NOT NULL,
			password VARCHAR NOT NULL
		);
		""",
	],
	"maps": [
		"""
		CREATE TABLE IF NOT EXISTS maps (
			id INTEGER PRIMARY KEY AUTOINCREMENT,
			name TEXT UNIQUE NOT NULL,
			width INTEGER NOT NULL,
			height INTEGER NOT NULL,
			map_json TEXT NOT NULL,
			updated_at TEXT NOT NULL,
			username VARCHAR
		);
		""",
	],
}

# user:// działa zarówno w edytorze, jak i po wyeksportowaniu gry do .exe
var db_path: String = "user://settings.db"
var maps_db_path: String = "user://general_database.db"
var users_db_path: String = "user://general_database.db"

## Wynik ostatniej publicznej operacji (OK, gdy się udała, także po odzyskaniu danych).
var last_error: Error = OK
var last_error_message: String = ""

@export var custom_maps_container: VBoxContainer # Przeciągnij CustomMapsList w Inspektorze
# (albo użyj @onready var custom_maps_container: VBoxContainer = $Sciezka/Do/CustomMapsList)

@onready var map_names: Array[String]

func _ready() -> void:
	if Engine.has_meta(DATA_DIR_META):
		var dir: String = str(Engine.get_meta(DATA_DIR_META))
		db_path = dir.path_join("settings.db")
		maps_db_path = dir.path_join("general_database.db")
		users_db_path = maps_db_path
	init_db()
	apply_saved_settings()
	#map_names = get_all_map_names()


## Sprawdza pliki baz (w razie potrzeby je odzyskuje) i tworzy brakujące tabele.
func init_db() -> Error:
	_clear_error()
	var checked: Array[String] = []
	for path: String in [db_path, users_db_path, maps_db_path]:
		if path in checked:
			continue
		checked.append(path)
		var db: SQLite = _open_db(path)
		if db != null:
			db.close_db()
	return last_error


func save_settings(window_mode: String, resolution: String) -> Error:
	_clear_error()
	if not _is_valid_window_mode(window_mode) or not _is_valid_resolution(resolution):
		_fail(ERR_INVALID_PARAMETER, "Settings were not saved: unsupported value \"%s\" / \"%s\"." % [window_mode, resolution])
		return last_error

	# Ustawienia działają w tej sesji nawet wtedy, gdy nie da się ich zapisać.
	apply_video_settings(window_mode, resolution)

	var db: SQLite = _open_db(db_path, true)
	if db == null:
		return last_error
	var ok: bool = db.query_with_bindings("""
		INSERT INTO settings (id, window_mode, resolution) VALUES (1, ?, ?)
		ON CONFLICT(id) DO UPDATE SET
			window_mode = excluded.window_mode,
			resolution = excluded.resolution;
	""", [window_mode, resolution])
	db.close_db()

	if not ok:
		_fail(ERR_FILE_CANT_WRITE, "Settings could not be saved.")
		return last_error
	GameLogger.info("SQLite", "Settings saved: %s | %s" % [window_mode, resolution])
	return OK


## Zawsze zwraca oba klucze z poprawnymi wartościami (w najgorszym razie domyślne).
func load_settings() -> Dictionary:
	_clear_error()
	var settings: Dictionary = DEFAULT_SETTINGS.duplicate()
	var db: SQLite = _open_db(db_path)
	if db == null:
		return settings
	var ok: bool = db.query("SELECT window_mode, resolution FROM settings WHERE id = 1;")
	var result: Array = db.query_result.duplicate()
	db.close_db()

	if not ok:
		_fail(ERR_FILE_CANT_READ, "Settings could not be read. Default settings are used.")
		return settings
	if result.is_empty():
		return settings

	var row: Dictionary = result[0]
	if _is_valid_window_mode(str(row.get("window_mode"))):
		settings["window_mode"] = str(row["window_mode"])
	else:
		GameLogger.warn("SQLite", "Invalid stored window_mode, using default")
	if _is_valid_resolution(str(row.get("resolution"))):
		settings["resolution"] = str(row["resolution"])
	else:
		GameLogger.warn("SQLite", "Invalid stored resolution, using default")
	return settings


func apply_saved_settings() -> void:
	var data: Dictionary = load_settings()
	apply_video_settings(data["window_mode"], data["resolution"])


func apply_video_settings(window_mode: String, resolution: String) -> void:
	# 1. Tryb okna
	if window_mode == "Fullscreen":
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
	else:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)

	# 2. Rozdzielczość (np. "1920x1080" -> [1920, 1080])
	if _is_valid_resolution(resolution):
		var parts: PackedStringArray = resolution.split("x")
		DisplayServer.window_set_size(Vector2i(int(parts[0]), int(parts[1])))


func save_map(map_name: String, map_data: MapData) -> bool:
	_clear_error()
	var clean_name: String = map_name.strip_edges()
	if map_data == null:
		_fail(ERR_INVALID_PARAMETER, "There is no map to save.")
		return false
	var check: Dictionary = map_data.validate_for_save(clean_name)
	if check["error"] != OK:
		_fail(check["error"], "Map was not saved. " + check["message"])
		return false

	var db: SQLite = _open_db(maps_db_path, true)
	if db == null:
		return false

	var now: String = Time.get_datetime_string_from_system()
	var sql: String = """
		INSERT INTO maps (name, width, height, map_json, updated_at, username)
		VALUES (?, ?, ?, ?, ?, ?)
		ON CONFLICT(name) DO UPDATE SET
			width = excluded.width,
			height = excluded.height,
			map_json = excluded.map_json,
			updated_at = excluded.updated_at;
	"""
	var ok: bool = db.query_with_bindings(sql, [
		clean_name,
		map_data.size.x,
		map_data.size.y,
		map_data.to_json_string(),
		now,
		Globals.loginned_user,
	])
	db.close_db()
	if ok:
		GameLogger.info("SQLite", "Saved map: " + clean_name)
	else:
		_fail(ERR_FILE_CANT_WRITE, "Map \"%s\" could not be saved." % clean_name)
	return ok


## Zwraca null, gdy mapy nie da się wczytać; przyczyna jest w last_error.
func load_map(map_name: String) -> MapData:
	_clear_error()
	var clean_name: String = map_name.strip_edges()
	if clean_name.is_empty():
		_fail(ERR_INVALID_PARAMETER, "Map name cannot be empty.")
		return null

	var db: SQLite = _open_db(maps_db_path)
	if db == null:
		return null
	var ok: bool = db.query_with_bindings("SELECT map_json FROM maps WHERE name = ? LIMIT 1;", [clean_name])
	var result: Array = db.query_result.duplicate()
	db.close_db()

	if not ok:
		_fail(ERR_FILE_CANT_READ, "Map \"%s\" could not be read." % clean_name)
		return null
	if result.is_empty():
		_fail(ERR_DOES_NOT_EXIST, "Map \"%s\" was not found." % clean_name)
		return null

	var parsed: Dictionary = MapData.parse_json(str(result[0].get("map_json", "")))
	if parsed["error"] != OK:
		var recovered: MapData = _restore_map_from_backup(clean_name)
		if recovered == null:
			_fail(parsed["error"], "Map \"%s\" is damaged and cannot be loaded. %s" % [clean_name, parsed["message"]])
			return null
		_notify(parsed["error"], "Map \"%s\" was damaged and has been restored from the last backup." % clean_name)
		return recovered

	if not parsed["warnings"].is_empty():
		_notify(ERR_INVALID_DATA, "Map \"%s\" was loaded with repairs: %s." % [clean_name, ", ".join(parsed["warnings"])])
	return parsed["data"]


func get_all_map_names() -> Array[String]:
	_clear_error()
	var names: Array[String] = []
	var db: SQLite = _open_db(maps_db_path)
	if db == null:
		return names

	if db.query_with_bindings("SELECT name FROM maps WHERE maps.username == ? ORDER BY updated_at DESC;", [Globals.loginned_user]):
		for item: Variant in db.query_result:
			var row: Dictionary = item as Dictionary
			names.append(str(row.get("name", "")))
		db.close_db()
	else:
		db.close_db()
		_fail(ERR_FILE_CANT_READ, "The list of saved maps could not be read.")

	return names


## Pierwsza wolna nazwa w rodzaju "base", "base_2"... wśród map wszystkich użytkowników,
## bo nazwa jest unikalna globalnie i zapis pod zajętą nadpisałby cudzą mapę.
func unique_map_name(base: String) -> String:
	_clear_error()
	var taken: Dictionary = {}
	var db: SQLite = _open_db(maps_db_path)
	if db != null:
		if db.query("SELECT name FROM maps;"):
			for row: Dictionary in db.query_result:
				taken[str(row.get("name", ""))] = true
		db.close_db()

	var candidate: String = base
	var index: int = 2
	while taken.has(candidate):
		candidate = "%s_%d" % [base, index]
		index += 1
	return candidate


func create_new_user(username: String, password: String) -> Error:
	_clear_error()
	if username.strip_edges().is_empty() or password.is_empty():
		_fail(ERR_INVALID_PARAMETER, "Username and password cannot be empty.")
		return last_error

	var hashed_password = password.sha256_text()
	var db: SQLite = _open_db(users_db_path, true)
	if db == null:
		return last_error
	var query: String = "INSERT INTO users (username, password) VALUES (?, ?)"
	var ok: bool = db.query_with_bindings(query, [username, hashed_password])
	db.close_db()
	if not ok:
		_fail(ERR_FILE_CANT_WRITE, "The account could not be created.")
		return last_error
	GameLogger.info("SQLite", "New user: %s !" % [username])
	print("He used this password: " + password + ". Isn't it a lame password ?! Haha")
	return OK


func get_all_users_names() -> Array[String]:
	_clear_error()
	var names: Array[String] = []
	var db: SQLite = _open_db(users_db_path)
	if db == null:
		return names

	if db.query("SELECT DISTINCT username FROM users;"):
		for item: Variant in db.query_result:
			var row: Dictionary = item as Dictionary
			names.append(str(row.get("username", "")))
		db.close_db()
	else:
		db.close_db()
		_fail(ERR_FILE_CANT_READ, "The user list could not be read.")

	return names


## Przy false sprawdź last_error - "nie ma użytkownika" to co innego niż błąd bazy.
func does_user_exist(user: String) -> bool:
	_clear_error()
	var db: SQLite = _open_db(users_db_path)
	if db == null:
		return false

	var exists: bool = false
	var ok: bool = db.query_with_bindings("SELECT username FROM users WHERE username == ?;", [user])
	if ok:
		exists = !db.query_result.is_empty()
	db.close_db()
	if not ok:
		_fail(ERR_FILE_CANT_READ, "User data could not be read.")
	return exists


func validate_user(username: String, password: String) -> bool:
	_clear_error()
	var hashed_password = password.sha256_text()
	var db: SQLite = _open_db(users_db_path)
	if db == null:
		return false

	var is_user_valid: bool = false
	var ok: bool = db.query_with_bindings(
		"SELECT username, password FROM users WHERE username == ? AND password == ?;",
		[username, hashed_password])
	if ok:
		is_user_valid = !db.query_result.is_empty()
	db.close_db()
	if not ok:
		_fail(ERR_FILE_CANT_READ, "User data could not be read.")
	return is_user_valid


# --- Otwieranie, backup i odzyskiwanie ---

## Jedyne miejsce otwierające bazę: kontrola zdrowia, odzyskanie, backup przed zapisem
## i uzupełnienie schematu. Zwraca null po zgłoszeniu błędu.
func _open_db(path: String, for_write: bool = false) -> SQLite:
	if _ensure_healthy(path) != OK:
		return null

	var missing: Array[String] = _missing_tables(path)
	# Gdy brakuje tabel, istniejący backup może być pełniejszy niż obecny plik.
	var keep_old_backup: bool = not missing.is_empty() and FileAccess.file_exists(DbRecovery.backup_path(path))
	if (for_write or not missing.is_empty()) and not keep_old_backup:
		_backup(path)

	var db: SQLite = _connect(path)
	if db == null:
		_fail(ERR_CANT_OPEN, "Cannot open the database \"%s\"." % path.get_file())
		return null

	for table: String in missing:
		for statement: String in SCHEMA[table]:
			if not db.query(statement):
				db.close_db()
				_fail(ERR_CANT_CREATE, "Cannot prepare the database \"%s\"." % path.get_file())
				return null
	return db


func _connect(path: String) -> SQLite:
	var db: SQLite = SQLite.new()
	db.path = path
	if not db.open_db():
		return null
	return db


func _missing_tables(path: String) -> Array[String]:
	var expected: Array[String] = []
	if path == db_path:
		expected.append("settings")
	if path == users_db_path:
		expected.append("users")
	if path == maps_db_path:
		expected.append("maps")

	if DbRecovery.file_size(path) <= 0:
		return expected
	var db: SQLite = _connect(path)
	if db == null:
		return expected
	var missing: Array[String] = []
	for table: String in expected:
		if not db.query_with_bindings("SELECT name FROM sqlite_master WHERE type = 'table' AND name = ?;", [table]) or db.query_result.is_empty():
			missing.append(table)
	db.close_db()
	return missing


func _ensure_healthy(path: String) -> Error:
	var file_name: String = path.get_file()
	var status: Error = DbRecovery.check_database(path)
	match status:
		OK:
			return OK
		ERR_FILE_NOT_FOUND:
			# Brak pliku i backupu to po prostu pierwsze uruchomienie.
			if not FileAccess.file_exists(DbRecovery.backup_path(path)):
				return OK
			if DbRecovery.restore_backup(path) == OK:
				_notify(status, "The database \"%s\" was missing and has been restored from the last backup." % file_name)
			else:
				_notify(status, "The database \"%s\" was missing and its backup is unusable. A new one is created." % file_name)
			return OK
		ERR_FILE_CORRUPT:
			return _recover_corrupted(path)
		ERR_BUSY:
			_fail(status, "The database \"%s\" is in use by another program. Close it and try again." % file_name)
			return status
		_:
			_fail(status, "Cannot open the database \"%s\"." % file_name)
			return status


func _recover_corrupted(path: String) -> Error:
	var file_name: String = path.get_file()
	var error: Error = DbRecovery.quarantine(path)
	if error != OK:
		_fail(ERR_FILE_CORRUPT, "The database \"%s\" is damaged and could not be moved aside." % file_name)
		return ERR_FILE_CORRUPT

	if DbRecovery.restore_backup(path) == OK:
		_notify(ERR_FILE_CORRUPT, "The database \"%s\" was damaged and has been restored from the last backup. The most recent change may be lost." % file_name)
	else:
		_notify(ERR_FILE_CORRUPT, "The database \"%s\" was damaged and there is no usable backup. A new empty one is created; the damaged file is kept as \"%s\"." % [file_name, DbRecovery.corrupt_path(path).get_file()])
	return OK


## Nieudany backup nie blokuje zapisu: poprzedni plik .bak zostaje nietknięty.
func _backup(path: String) -> void:
	if DbRecovery.file_size(path) <= 0:
		return
	if path == maps_db_path:
		_repair_damaged_maps(path)
	var error: Error = DbRecovery.create_backup(path)
	if error != OK:
		GameLogger.warn("SQLite", "Backup of %s failed: %s" % [path.get_file(), error_string(error)])


## Przed nadpisaniem .bak naprawia uszkodzone wiersze map, dla których stary backup
## ma jeszcze dobrą wersję - inaczej jedyna poprawna kopia zostałaby utracona.
func _repair_damaged_maps(path: String) -> void:
	if not DbRecovery.has_usable_backup(path):
		return
	var db: SQLite = _connect(path)
	if db == null:
		return
	var damaged: Array[String] = []
	if db.query_with_bindings("SELECT name FROM sqlite_master WHERE type = 'table' AND name = ?;", ["maps"]) and not db.query_result.is_empty():
		if db.query("SELECT name, map_json FROM maps;"):
			for row: Dictionary in db.query_result:
				if MapData.parse_json(str(row.get("map_json", "")))["error"] != OK:
					damaged.append(str(row.get("name", "")))
	db.close_db()

	for name: String in damaged:
		if _restore_map_from_backup(name) != null:
			GameLogger.warn("SQLite", "Repaired damaged map from backup: " + name)


## Przywraca pojedynczy wiersz mapy z .bak, nie cofając reszty bazy.
## Celowo nie robi backupu: nadpisałby dobrą kopię uszkodzoną.
func _restore_map_from_backup(map_name: String) -> MapData:
	if not DbRecovery.has_usable_backup(maps_db_path):
		return null
	var backup: SQLite = SQLite.new()
	backup.path = DbRecovery.backup_path(maps_db_path)
	backup.read_only = true
	backup.verbosity_level = SQLite.QUIET
	if not backup.open_db():
		return null
	var rows: Array = []
	if backup.query_with_bindings("SELECT width, height, map_json FROM maps WHERE name = ?;", [map_name]):
		rows = backup.query_result.duplicate()
	backup.close_db()
	if rows.is_empty():
		return null

	var data: MapData = MapData.from_json_string(str(rows[0].get("map_json", "")))
	if data == null:
		return null

	var db: SQLite = _connect(maps_db_path)
	if db != null:
		if not db.query_with_bindings("UPDATE maps SET width = ?, height = ?, map_json = ? WHERE name = ?;",
				[rows[0]["width"], rows[0]["height"], rows[0]["map_json"], map_name]):
			GameLogger.warn("SQLite", "Could not write the repaired map back: " + map_name)
		db.close_db()
	return data


# --- Zgłaszanie błędów ---

func _clear_error() -> void:
	last_error = OK
	last_error_message = ""


## Operacja się nie powiodła.
func _fail(code: Error, message: String) -> void:
	last_error = code
	last_error_message = message
	_notify(code, message)


## Komunikat bez oznaczania operacji jako nieudanej (np. po odzyskaniu danych).
func _notify(code: Error, message: String) -> void:
	GameLogger.error("SQLite", "%s [%d: %s]" % [message, code, error_string(code)])
	database_error.emit(code, message)
	ErrorDialog.show("%s\n\nError code %d: %s" % [message, code, error_string(code)], "Database")


func _is_valid_window_mode(window_mode: String) -> bool:
	return window_mode in WINDOW_MODES


func _is_valid_resolution(resolution: String) -> bool:
	var parts: PackedStringArray = resolution.split("x")
	return (parts.size() == 2 and parts[0].is_valid_int() and parts[1].is_valid_int()
			and int(parts[0]) > 0 and int(parts[1]) > 0)
