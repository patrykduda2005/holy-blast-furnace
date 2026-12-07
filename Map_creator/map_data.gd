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

var map_name: String = "Untitled Map"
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


## Serializacja do JSON (gotowe do wrzucenia do SQLite)
func to_json_string() -> String:
	var flat_tiles: Array[int] = []
	for y in range(size.y):
		for x in range(size.x):
			flat_tiles.append(grid[Vector2i(x, y)])

	var path_serialized: Array = []
	for p in computed_path:
		path_serialized.append([p.x, p.y])

	var payload := {
		"name": map_name,
		"width": size.x,
		"height": size.y,
		"spawn": [spawn_pos.x, spawn_pos.y],
		"base": [base_pos.x, base_pos.y],
		"tiles": flat_tiles,
		"path": path_serialized
	}
	return JSON.stringify(payload)


static func from_json_string(json_str: String) -> MapData:
	var parsed = JSON.parse_string(json_str)
	if typeof(parsed) != TYPE_DICTIONARY:
		return null

	var data := MapData.new()
	data.map_name = parsed.get("name", "Untitled")
	data.init_empty(int(parsed["width"]), int(parsed["height"]))

	var flat_tiles: Array = parsed["tiles"]
	for y in range(data.size.y):
		for x in range(data.size.x):
			var idx := y * data.size.x + x
			data.grid[Vector2i(x, y)] = int(flat_tiles[idx]) as TileType

	data.spawn_pos = Vector2i(int(parsed["spawn"][0]), int(parsed["spawn"][1]))
	data.base_pos = Vector2i(int(parsed["base"][0]), int(parsed["base"][1]))
	data.validate()
	return data
	
	
func resize(new_width: int, new_height: int) -> void:
	size = Vector2i(clampi(new_width, 3, 100), clampi(new_height, 3, 100))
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
