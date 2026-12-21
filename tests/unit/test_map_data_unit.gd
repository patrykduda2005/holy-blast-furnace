extends "res://tests/test_suite.gd"


func test_init_empty_enforces_minimum_size_and_fills_empty() -> void:
	var map := MapData.new()
	map.init_empty(1, 2)

	assert_eq(map.size, Vector2i(3, 3), "minimum map size should be clamped to 3x3")
	assert_eq(map.grid.size(), 9, "3x3 grid should contain 9 tiles")
	assert_eq(map.spawn_pos, Vector2i(-1, -1), "spawn_pos should reset to (-1, -1)")
	assert_eq(map.base_pos, Vector2i(-1, -1), "base_pos should reset to (-1, -1)")
	assert_true(map.computed_path.is_empty(), "computed_path should be empty")

	for y: int in range(3):
		for x: int in range(3):
			assert_eq(map.grid[Vector2i(x, y)], MapData.TileType.EMPTY, "every cell should start EMPTY")


func test_is_inside_boundaries() -> void:
	var map := MapData.new()
	map.init_empty(5, 4)

	assert_true(map.is_inside(Vector2i(0, 0)), "(0, 0) is inside")
	assert_true(map.is_inside(Vector2i(4, 3)), "(4, 3) is inside")
	assert_false(map.is_inside(Vector2i(-1, 0)), "negative x is outside")
	assert_false(map.is_inside(Vector2i(0, -1)), "negative y is outside")
	assert_false(map.is_inside(Vector2i(5, 0)), "x == width is outside")
	assert_false(map.is_inside(Vector2i(0, 4)), "y == height is outside")


func test_set_tile_enforces_unique_spawn_and_base_and_rejects_invalid() -> void:
	var map := MapData.new()
	map.init_empty(5, 5)

	assert_false(map.set_tile(Vector2i(-1, 0), MapData.TileType.PATH0), "out-of-bounds set_tile must return false")
	assert_false(map.set_tile(Vector2i(0, 0), MapData.TileType.EMPTY), "setting identical tile must return false")

	assert_true(map.set_tile(Vector2i(0, 0), MapData.TileType.SPAWN), "placing first SPAWN returns true")
	assert_eq(map.spawn_pos, Vector2i(0, 0), "spawn_pos tracks first SPAWN")

	# Relocating SPAWN converts previous spawn cell to BUILDABLE
	assert_true(map.set_tile(Vector2i(1, 0), MapData.TileType.SPAWN), "placing second SPAWN returns true")
	assert_eq(map.spawn_pos, Vector2i(1, 0), "spawn_pos updates to new SPAWN")
	assert_eq(map.grid[Vector2i(0, 0)], MapData.TileType.BUILDABLE, "old SPAWN cell becomes BUILDABLE")

	# Same uniqueness for BASE
	assert_true(map.set_tile(Vector2i(4, 4), MapData.TileType.BASE), "placing first BASE returns true")
	assert_true(map.set_tile(Vector2i(3, 4), MapData.TileType.BASE), "relocating BASE returns true")
	assert_eq(map.base_pos, Vector2i(3, 4), "base_pos updates to new BASE")
	assert_eq(map.grid[Vector2i(4, 4)], MapData.TileType.BUILDABLE, "old BASE cell becomes BUILDABLE")

	# Overwriting SPAWN with EMPTY clears spawn_pos
	assert_true(map.set_tile(Vector2i(1, 0), MapData.TileType.EMPTY), "overwriting SPAWN returns true")
	assert_eq(map.spawn_pos, Vector2i(-1, -1), "overwriting SPAWN clears spawn_pos")


func test_validate_requires_spawn_base_and_at_least_one_path_tile() -> void:
	var map := MapData.new()
	map.init_empty(5, 5)

	var empty_status: Dictionary = map.validate()
	assert_false(empty_status["has_spawn"], "empty map has no spawn")
	assert_false(empty_status["has_base"], "empty map has no base")
	assert_false(empty_status["has_path"], "empty map has no path")
	assert_false(empty_status["is_valid"], "empty map is invalid")

	# Adjacent SPAWN and BASE have path length 2 (< 3), so still invalid
	map.set_tile(Vector2i(0, 0), MapData.TileType.SPAWN)
	map.set_tile(Vector2i(1, 0), MapData.TileType.BASE)
	var adj_status: Dictionary = map.validate()
	assert_true(adj_status["has_spawn"], "spawn detected")
	assert_true(adj_status["has_base"], "base detected")
	assert_false(adj_status["has_path"], "adjacent spawn+base without PATH tile must fail has_path")
	assert_false(adj_status["is_valid"], "adjacent spawn+base without PATH tile must be invalid")


func test_validate_bfs_finds_shortest_path_and_detects_blocked_path() -> void:
	var map := MapData.new()
	map.init_empty(5, 5)
	map.set_tile(Vector2i(0, 0), MapData.TileType.SPAWN)
	map.set_tile(Vector2i(3, 0), MapData.TileType.BASE)

	# Direct route of length 4: (0,0) -> (1,0) -> (2,0) -> (3,0)
	map.set_tile(Vector2i(1, 0), MapData.TileType.PATH0)
	map.set_tile(Vector2i(2, 0), MapData.TileType.PATH3)

	# Longer detour route through row 1
	map.set_tile(Vector2i(0, 1), MapData.TileType.PATH1)
	map.set_tile(Vector2i(1, 1), MapData.TileType.PATH2)
	map.set_tile(Vector2i(2, 1), MapData.TileType.PATH4)
	map.set_tile(Vector2i(3, 1), MapData.TileType.PATH5)

	var status: Dictionary = map.validate()
	assert_true(status["is_valid"], "connected map should be valid")
	assert_eq(map.computed_path.size(), 4, "BFS should pick shortest path of 4 tiles")
	assert_eq(map.computed_path[0], Vector2i(0, 0), "path starts at spawn_pos")
	assert_eq(map.computed_path[3], Vector2i(3, 0), "path ends at base_pos")

	# Block both paths with obstacles
	map.set_tile(Vector2i(2, 0), MapData.TileType.OBSTACLE)
	map.set_tile(Vector2i(2, 1), MapData.TileType.OBSTACLE)
	var blocked_status: Dictionary = map.validate()
	assert_false(blocked_status["has_path"], "blocked routes must fail has_path")
	assert_false(blocked_status["is_valid"], "blocked map must be invalid")
	assert_true(map.computed_path.is_empty(), "computed_path should be empty when blocked")


func test_json_serialization_roundtrip_and_invalid_json() -> void:
	var map := MapData.new()
	map.map_name = "Steel Foundry"
	map.init_empty(4, 3)
	map.set_tile(Vector2i(0, 1), MapData.TileType.SPAWN)
	map.set_tile(Vector2i(1, 1), MapData.TileType.PATH0)
	map.set_tile(Vector2i(2, 1), MapData.TileType.PATH2)
	map.set_tile(Vector2i(3, 1), MapData.TileType.BASE)
	map.set_tile(Vector2i(1, 0), MapData.TileType.OBSTACLE)
	map.validate()

	var json_str: String = map.to_json_string()
	var restored: MapData = MapData.from_json_string(json_str)

	assert_not_null(restored, "valid JSON should deserialize to MapData")
	assert_eq(restored.map_name, "Steel Foundry", "map_name should roundtrip")
	assert_eq(restored.size, Vector2i(4, 3), "map size should roundtrip")
	assert_eq(restored.spawn_pos, Vector2i(0, 1), "spawn_pos should roundtrip")
	assert_eq(restored.base_pos, Vector2i(3, 1), "base_pos should roundtrip")
	assert_eq(restored.grid[Vector2i(1, 0)], MapData.TileType.OBSTACLE, "obstacle tile should roundtrip")
	assert_eq(restored.computed_path.size(), 4, "restored map should recompute valid path")

	assert_null(MapData.from_json_string("not valid json {{{"), "invalid JSON must return null")
	assert_null(MapData.from_json_string("[1, 2, 3]"), "non-dictionary JSON must return null")


func test_resize_preserves_in_bounds_and_clears_clipped_markers() -> void:
	var map := MapData.new()
	map.init_empty(6, 6)
	map.set_tile(Vector2i(1, 1), MapData.TileType.SPAWN)
	map.set_tile(Vector2i(5, 5), MapData.TileType.BASE)
	map.set_tile(Vector2i(2, 2), MapData.TileType.OBSTACLE)

	# Shrink to 4x4 -> (5,5) base gets clipped, (1,1) spawn and (2,2) obstacle remain
	map.resize(4, 4)
	assert_eq(map.size, Vector2i(4, 4), "size should shrink to 4x4")
	assert_eq(map.grid.size(), 16, "grid should contain exactly 16 cells")
	assert_eq(map.spawn_pos, Vector2i(1, 1), "in-bounds spawn_pos should remain")
	assert_eq(map.base_pos, Vector2i(-1, -1), "out-of-bounds base_pos should clear")
	assert_eq(map.grid[Vector2i(2, 2)], MapData.TileType.OBSTACLE, "in-bounds obstacle should remain")

	# Grow to 5x5 -> new cells filled with EMPTY, clamps upper/lower bounds
	map.resize(5, 5)
	assert_eq(map.grid[Vector2i(4, 4)], MapData.TileType.EMPTY, "new expanded cells should be EMPTY")
	map.resize(1, 999)
	assert_eq(map.size, Vector2i(3, 100), "resize should clamp to [3, 100]")
