extends Node

var db: SQLite
# user:// działa zarówno w edytorze, jak i po wyeksportowaniu gry do .exe
var db_path: String = "user://settings.db"
var maps_db_path: String = "user://general_database.db"
var users_db_path: String = "user://general_database.db"

const SQLiteManagerScript = preload("res://Database/SQLite_manager.gd")
@export var custom_maps_container: VBoxContainer # Przeciągnij CustomMapsList w Inspektorze
# (albo użyj @onready var custom_maps_container: VBoxContainer = $Sciezka/Do/CustomMapsList)

@onready var map_names: Array[String]

func _ready() -> void:
	init_db_settings()
	init_db_users()
	apply_saved_settings()
	#map_names = get_all_map_names()

func init_db_users() -> void:
	db = SQLite.new()
	db.path = users_db_path
	db.open_db()
	
	var create_query: String = """
	CREATE TABLE IF NOT EXISTS users (
		id INTEGER PRIMARY KEY AUTOINCREMENT,
		username VARCHAR NOT NULL,
		password VARCHAR NOT NULL
	);
	"""
	db.query(create_query)

	db.close_db()

func init_db_settings() -> void:
	db = SQLite.new()
	db.path = db_path
	db.open_db()

	# Tworzymy tabelę (id = 1 gwarantuje, że zawsze mamy tylko jeden wiersz z ustawieniami)
	var create_query: String = """
	CREATE TABLE IF NOT EXISTS settings (
		id INTEGER PRIMARY KEY CHECK (id = 1),
		window_mode TEXT NOT NULL,
		resolution TEXT NOT NULL
	);
	"""
	db.query(create_query)

	# Wstawiamy domyślne ustawienia przy pierwszym uruchomieniu gry
	var default_query: String = """
	INSERT OR IGNORE INTO settings (id, window_mode, resolution)
	VALUES (1, 'Windowed', '1920x1080');
	"""
	db.query(default_query)
	db.close_db()


func save_settings(window_mode: String, resolution: String) -> void:
	db.open_db()
	var query: String = "UPDATE settings SET window_mode = ?, resolution = ? WHERE id = 1;"
	db.query_with_bindings(query, [window_mode, resolution])
	db.close_db()
	GameLogger.info("SQLite", "Settings saved: %s | %s" % [window_mode, resolution])
	apply_video_settings(window_mode, resolution)


func load_settings() -> Dictionary:
	db.open_db()
	db.query("SELECT window_mode, resolution FROM settings WHERE id = 1;")
	var result: Array = db.query_result
	db.close_db()

	if result.size() > 0:
		return result[0]
	return {"window_mode": "Windowed", "resolution": "1920x1080"}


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
	var parts: PackedStringArray = resolution.split("x")
	if parts.size() == 2:
		var size := Vector2i(int(parts[0]), int(parts[1]))
		DisplayServer.window_set_size(size)

func _open_maps_db() -> SQLite:
	var db := SQLite.new()
	db.path = maps_db_path
	if not db.open_db():
		GameLogger.error("SQLite", "Failed to open maps DB: " + maps_db_path)
		return null
	
	db.query("""
		CREATE TABLE IF NOT EXISTS maps (
			id INTEGER PRIMARY KEY AUTOINCREMENT,
			name TEXT UNIQUE NOT NULL,
			width INTEGER NOT NULL,
			height INTEGER NOT NULL,
			map_json TEXT NOT NULL,
			updated_at TEXT NOT NULL,
			username VARCHAR
		);
		
	""")
	return db


func save_map(map_name: String, map_data: MapData) -> bool:
	var clean_name: String = map_name.strip_edges()
	if clean_name.is_empty():
		return false

	var db: SQLite = _open_maps_db()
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
		GameLogger.error("SQLite", "Failed to save map: " + clean_name)
	return ok


func load_map(map_name: String) -> MapData:
	var db: SQLite = _open_maps_db()
	if db == null:
		return null

	var ok: bool = db.query_with_bindings(
		"SELECT map_json FROM maps WHERE name = ? LIMIT 1;",
		[map_name.strip_edges()]
	)
	var result: Array = db.query_result.duplicate()
	db.close_db()

	if not ok or result.is_empty():
		GameLogger.warn("SQLite", "Map not found in DB: " + map_name.strip_edges())
		return null

	var row: Dictionary = result[0] as Dictionary
	var json_str: String = str(row.get("map_json", ""))
	return MapData.from_json_string(json_str)


func get_all_map_names() -> Array[String]:
	var names: Array[String] = []
	var db: SQLite = _open_maps_db()
	if db == null:
		return names

	if db.query_with_bindings("SELECT name FROM maps WHERE maps.username == ? ORDER BY updated_at DESC;", [Globals.loginned_user]):
		for item: Variant in db.query_result:
			var row: Dictionary = item as Dictionary
			names.append(str(row.get("name", "")))

	db.close_db()
	return names

func create_new_user(username: String, password: String) -> void:
	var hashed_password = password.sha256_text()
	db.open_db()
	var query: String = "INSERT INTO users (username, password) VALUES (?, ?)"
	db.query_with_bindings(query, [username, hashed_password])
	db.close_db()
	GameLogger.info("SQLite", "New user: %s !" % [username])
	print("He used this password: " + password + ". Isn't it a lame password ?! Haha")
	
func get_all_users_names() -> Array[String]:
	var names: Array[String] = []
	var db: SQLite = SQLite.new()
	db.path = users_db_path
	if db == null:
		return names

	if db.query("SELECT username FROM users DISTINCT;"):
		for item: Variant in db.query_result:
			var row: Dictionary = item as Dictionary
			names.append(str(row.get("name", "")))

	db.close_db()
	return names

	
func does_user_exist(user: String) -> bool:
	var is_there_question_bang = false
	var db: SQLite = SQLite.new()
	db.path = users_db_path
	db.open_db()

	if db.query_with_bindings("SELECT username FROM users WHERE username == ?;", [user]):
		print('valid query')
		is_there_question_bang = !db.query_result.is_empty()
	db.close_db()
	return is_there_question_bang

func validate_user(username: String, password: String) -> bool:
	var hashed_password = password.sha256_text()
	var is_user_valid = false
	var db: SQLite = SQLite.new()
	db.path = users_db_path
	db.open_db()
	
	if db.query_with_bindings(
		"SELECT username, password FROM users WHERE username == ? AND password == ?;",
		 [username, hashed_password]):
		is_user_valid = !db.query_result.is_empty()

	db.close_db()
	return is_user_valid
	
