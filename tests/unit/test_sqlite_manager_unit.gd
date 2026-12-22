extends "res://tests/test_suite.gd"

const TEST_SETTINGS_DB: String = "user://test_unit_settings.db"
const TEST_MAPS_DB: String = "user://test_unit_maps.db"

var _orig_db_path: String = ""
var _orig_maps_db_path: String = ""


func before_each() -> void:
	var mgr: Node = sqlite_manager()
	_orig_db_path = mgr.db_path
	_orig_maps_db_path = mgr.maps_db_path

	_delete_if_exists(TEST_SETTINGS_DB)
	_delete_if_exists(TEST_MAPS_DB)

	mgr.db_path = TEST_SETTINGS_DB
	mgr.maps_db_path = TEST_MAPS_DB
	mgr.init_db()


func after_each() -> void:
	var mgr: Node = sqlite_manager()
	mgr.db_path = _orig_db_path
	mgr.maps_db_path = _orig_maps_db_path
	mgr.init_db()

	_delete_if_exists(TEST_SETTINGS_DB)
	_delete_if_exists(TEST_MAPS_DB)


func _delete_if_exists(user_path: String) -> void:
	for path: String in [user_path, user_path + ".bak", user_path + ".corrupt"]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


func _build_valid_map(name: String, width: int, height: int) -> MapData:
	var map := MapData.new()
	map.map_name = name
	map.init_empty(width, height)
	map.set_tile(Vector2i(0, 1), MapData.TileType.SPAWN)
	map.set_tile(Vector2i(1, 1), MapData.TileType.PATH0)
	map.set_tile(Vector2i(2, 1), MapData.TileType.BASE)
	map.validate()
	return map


func test_init_db_inserts_default_settings() -> void:
	var mgr: Node = sqlite_manager()
	var settings: Dictionary = mgr.load_settings()

	assert_eq(settings["window_mode"], "Windowed", "default window_mode should be Windowed")
	assert_eq(settings["resolution"], "1920x1080", "default resolution should be 1920x1080")


func test_save_and_load_settings_roundtrip() -> void:
	var mgr: Node = sqlite_manager()
	mgr.save_settings("Fullscreen", "1280x720")
	var loaded: Dictionary = mgr.load_settings()

	assert_eq(loaded["window_mode"], "Fullscreen", "saved window_mode should persist")
	assert_eq(loaded["resolution"], "1280x720", "saved resolution should persist")

	# Overwrite existing row (id = 1 constraint)
	mgr.save_settings("Windowed", "1600x900")
	var updated: Dictionary = mgr.load_settings()
	assert_eq(updated["window_mode"], "Windowed", "updated window_mode should persist")
	assert_eq(updated["resolution"], "1600x900", "updated resolution should persist")


func test_save_map_rejects_empty_and_persists_valid_map() -> void:
	var mgr: Node = sqlite_manager()
	var map: MapData = _build_valid_map("Furnace_1", 5, 4)

	assert_false(mgr.save_map("", map), "empty map name must be rejected")
	assert_false(mgr.save_map("   ", map), "whitespace-only map name must be rejected")

	assert_true(mgr.save_map("  Furnace_1  ", map), "valid map save should return true")

	var loaded: MapData = mgr.load_map("Furnace_1")
	assert_not_null(loaded, "saved map should be loadable by trimmed name")
	assert_eq(loaded.size, Vector2i(5, 4), "loaded map dimensions should match")
	assert_eq(loaded.spawn_pos, Vector2i(0, 1), "loaded spawn_pos should match")
	assert_eq(loaded.base_pos, Vector2i(2, 1), "loaded base_pos should match")
	assert_eq(loaded.computed_path.size(), 3, "loaded map should have valid path")


func test_save_map_upserts_existing_and_lists_all_names() -> void:
	var mgr: Node = sqlite_manager()
	var map_v1: MapData = _build_valid_map("Arena", 4, 4)
	var map_v2: MapData = _build_valid_map("Arena", 7, 6)
	var map_other: MapData = _build_valid_map("Foundry", 5, 5)

	assert_true(mgr.save_map("Arena", map_v1), "initial save should succeed")
	assert_true(mgr.save_map("Arena", map_v2), "upsert on conflict should succeed")
	assert_true(mgr.save_map("Foundry", map_other), "second distinct map save should succeed")

	var loaded_arena: MapData = mgr.load_map("Arena")
	assert_not_null(loaded_arena, "upserted map should exist")
	assert_eq(loaded_arena.size, Vector2i(7, 6), "upserted map should have updated dimensions")

	var names: Array[String] = mgr.get_all_map_names()
	assert_eq(names.size(), 2, "there should be exactly 2 unique maps in DB")
	assert_true(names.has("Arena"), "map names should include Arena")
	assert_true(names.has("Foundry"), "map names should include Foundry")

	assert_null(mgr.load_map("NonExistentMap"), "missing map must return null")
