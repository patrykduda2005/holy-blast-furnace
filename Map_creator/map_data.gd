class_name MapData
extends RefCounted

enum TileType {
	EMPTY = 0,     # Puste / nie do zabudowy
	BUILDABLE = 1, # Pole pod wieżyczki
	PATH0 = 2,      # Tory przeciwników
	PATH1 = 3,
	PATH2 = 4,
	PATH3 = 5,
	PATH4 = 6,
	PATH5 = 7,
	SPAWN = 8,     # Punkt startowy
	BASE = 9,      # Wielki Piec
	OBSTACLE = 10   # Przeszkody / dekoracje
}

const MIN_SIZE: int = 3
const MAX_SIZE: int = 100
const DEFAULT_NAME: String = "Untitled Map"

var map_name: String = DEFAULT_NAME
var size: Vector2i = Vector2i(16, 10)
var grid: Dictionary[Vector2i, TileType] = {}

var spawn_pos: Vector2i = Vector2i(-1, -1)
var base_pos: Vector2i = Vector2i(-1, -1)
var computed_path: Array[Vector2i] = []


func init_empty(width: int, height: int) -> void:
	size = Vector2i(maxi(width, 3), maxi(height, 3))
	grid.clear()
	spawn_pos = Vector2i(-1, -1)
	base_pos = Vector2i(-1, -1)
	computed_path.clear()

	for y in range(size.y):
		for x in range(size.x):
			grid[Vector2i(x, y)] = TileType.EMPTY


func is_inside(pos: Vector2i) -> bool:
	return pos.x >= 0 and pos.x < size.x and pos.y >= 0 and pos.y < size.y


func set_tile(pos: Vector2i, type: TileType) -> bool:
	if not is_inside(pos):
		return false
	if grid.get(pos) == type:
		return false

	# Jeśli nadpisujemy stary SPAWN lub BASE, wyzeruj ich współrzędne
	if pos == spawn_pos:
		spawn_pos = Vector2i(-1, -1)
	if pos == base_pos:
		base_pos = Vector2i(-1, -1)

	# Pilnujemy, żeby na mapie był tylko jeden SPAWN i jedna BAZA
	if type == TileType.SPAWN:
		if is_inside(spawn_pos):
			grid[spawn_pos] = TileType.BUILDABLE
		spawn_pos = pos
	elif type == TileType.BASE:
		if is_inside(base_pos):
			grid[base_pos] = TileType.BUILDABLE
		base_pos = pos

	grid[pos] = type
	return true


## Sprawdza warunki i wylicza najkrótszą ścieżkę po kafelkach PATH (BFS)
func validate() -> Dictionary:
	computed_path.clear()

	var has_spawn := is_inside(spawn_pos)
	var has_base := is_inside(base_pos)
	var has_path := false

	if has_spawn and has_base:
		computed_path = _find_path_bfs(spawn_pos, base_pos)
		# >= 3 oznacza: spawn + co najmniej 1 kafelek toru + baza
		has_path = computed_path.size() >= 3

	return {
		"has_spawn": has_spawn,
		"has_base": has_base,
		"has_path": has_path,
		"is_valid": has_spawn and has_base and has_path
	}


func _find_path_bfs(start: Vector2i, goal: Vector2i) -> Array[Vector2i]:
	var queue: Array[Vector2i] = [start]
	var came_from: Dictionary[Vector2i, Vector2i] = {start: start}
	var dirs: Array[Vector2i] = [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]

	while not queue.is_empty():
		var current: Vector2i = queue.pop_front()
		if current == goal:
			return _reconstruct_path(came_from, start, goal)

		for dir in dirs:
			var next := current + dir
			if not is_inside(next) or came_from.has(next):
				continue

			var tile := grid[next]
			if tile == TileType.PATH0 or tile == TileType.PATH1 or tile == TileType.PATH2 or tile == TileType.PATH3 or tile == TileType.PATH4 or tile == TileType.PATH5 or next == goal:
				came_from[next] = current
				queue.append(next)

	return []


func _reconstruct_path(came_from: Dictionary[Vector2i, Vector2i], start: Vector2i, goal: Vector2i) -> Array[Vector2i]:
	var path: Array[Vector2i] = []
	var curr := goal
	while curr != start:
		path.append(curr)
		curr = came_from[curr]
	path.append(start)
	path.reverse()
	return path


## Walidacja przed zapisem. Zwraca {"error": Error, "message": String}.
func validate_for_save(save_name: String) -> Dictionary:
	if save_name.strip_edges().is_empty():
		return {"error": ERR_INVALID_PARAMETER, "message": "Map name cannot be empty."}
	if size.x < MIN_SIZE or size.y < MIN_SIZE or size.x > MAX_SIZE or size.y > MAX_SIZE:
		return {"error": ERR_INVALID_DATA, "message": "Map size %dx%d is out of range." % [size.x, size.y]}
	for y in range(size.y):
		for x in range(size.x):
			if not grid.has(Vector2i(x, y)):
				return {"error": ERR_INVALID_DATA, "message": "Map grid is incomplete."}
	return {"error": OK, "message": ""}


## Serializacja do JSON (gotowe do wrzucenia do SQLite)
func to_json_string() -> String:
	var flat_tiles: Array[int] = []
	for y in range(size.y):
		for x in range(size.x):
			flat_tiles.append(grid.get(Vector2i(x, y), TileType.EMPTY))

	var path_serialized: Array = []
	for p in computed_path:
		path_serialized.append([p.x, p.y])

	var saved_name: String = map_name.strip_edges()
	var payload := {
		"name": saved_name if not saved_name.is_empty() else DEFAULT_NAME,
		"width": size.x,
		"height": size.y,
		"spawn": [spawn_pos.x, spawn_pos.y],
		"base": [base_pos.x, base_pos.y],
		"tiles": flat_tiles,
		"path": path_serialized
	}
	return JSON.stringify(payload)


## Zwraca null, gdy danych nie da się bezpiecznie odtworzyć. Przyczynę podaje parse_json().
static func from_json_string(json_str: String) -> MapData:
	return parse_json(json_str)["data"]


## Zwraca {"error": Error, "message": String, "data": MapData | null, "warnings": PackedStringArray}.
## Brak width/height/tiles to błąd; pozostałe braki są naprawiane i opisane w "warnings".
static func parse_json(json_str: String) -> Dictionary:
	var json := JSON.new()
	if json.parse(json_str) != OK:
		return _parse_failure(ERR_PARSE_ERROR, "Invalid JSON (line %d: %s)." % [json.get_error_line(), json.get_error_message()])
	if typeof(json.data) != TYPE_DICTIONARY:
		return _parse_failure(ERR_INVALID_DATA, "Map data is not a JSON object.")
	var parsed: Dictionary = json.data

	var missing := PackedStringArray()
	for key: String in ["width", "height", "tiles"]:
		if not parsed.has(key):
			missing.append(key)
	if not missing.is_empty():
		return _parse_failure(ERR_INVALID_DATA, "Missing keys: %s." % ", ".join(missing))

	for key: String in ["width", "height"]:
		var value: Variant = parsed[key]
		if not _is_integer(value) or value < MIN_SIZE or value > MAX_SIZE:
			return _parse_failure(ERR_INVALID_DATA, "Invalid map %s: %s." % [key, str(value)])
	var width: int = int(parsed["width"])
	var height: int = int(parsed["height"])

	if not parsed["tiles"] is Array or parsed["tiles"].size() != width * height:
		return _parse_failure(ERR_INVALID_DATA, "Tile list does not match the %dx%d map size." % [width, height])
	var flat_tiles: Array = parsed["tiles"]

	var warnings := PackedStringArray()
	var data := MapData.new()
	data.init_empty(width, height)

	var stored_name: Variant = parsed.get("name")
	if stored_name is String and not stored_name.strip_edges().is_empty():
		data.map_name = stored_name
	else:
		warnings.append("missing map name")

	var bad_tiles: int = 0
	for y in range(height):
		for x in range(width):
			var tile: Variant = flat_tiles[y * width + x]
			if _is_integer(tile) and int(tile) in TileType.values():
				data.grid[Vector2i(x, y)] = int(tile) as TileType
			else:
				bad_tiles += 1
	if bad_tiles > 0:
		warnings.append("%d invalid tiles replaced with empty ones" % bad_tiles)

	data.spawn_pos = _read_marker(parsed, "spawn", data, TileType.SPAWN, warnings)
	data.base_pos = _read_marker(parsed, "base", data, TileType.BASE, warnings)
	data.validate()
	return {"error": OK, "message": "", "data": data, "warnings": warnings}


static func _parse_failure(error: Error, message: String) -> Dictionary:
	return {"error": error, "message": message, "data": null, "warnings": PackedStringArray()}


static func _is_integer(value: Variant) -> bool:
	if value is int:
		return true
	return value is float and is_finite(value) and value == floorf(value)


## Kafelki są źródłem prawdy: brakującą lub sprzeczną pozycję odtwarzamy z siatki.
static func _read_marker(parsed: Dictionary, key: String, data: MapData, type: TileType, warnings: PackedStringArray) -> Vector2i:
	var none := Vector2i(-1, -1)
	var stored: Vector2i = none
	var raw: Variant = parsed.get(key)
	var well_formed: bool = raw is Array and raw.size() == 2 and _is_integer(raw[0]) and _is_integer(raw[1])
	if well_formed:
		stored = Vector2i(int(raw[0]), int(raw[1]))
		if data.is_inside(stored) and data.grid[stored] == type:
			return stored

	var found: Vector2i = none
	for pos: Vector2i in data.grid:
		if data.grid[pos] == type:
			found = pos
			break

	if not well_formed or stored != found:
		warnings.append("'%s' position restored from tiles" % key)
	return found


func resize(new_width: int, new_height: int) -> void:
	size = Vector2i(clampi(new_width, MIN_SIZE, MAX_SIZE), clampi(new_height, MIN_SIZE, MAX_SIZE))
	var to_remove: Array[Vector2i] = []
	for pos: Vector2i in grid:
		if pos.x >= size.x or pos.y >= size.y:
			to_remove.append(pos)
	
	for pos: Vector2i in to_remove:
		grid.erase(pos)
	
	for x: int in range(size.x):
		for y: int in range(size.y):
			var pos := Vector2i(x, y)
			if not grid.has(pos):
				grid[pos] = TileType.EMPTY
	
	if spawn_pos.x >= size.x or spawn_pos.y >= size.y:
		spawn_pos = Vector2i(-1, -1)
	if base_pos.x >= size.x or base_pos.y >= size.y:
		base_pos = Vector2i(-1, -1)
