extends "res://tests/test_suite.gd"

const TEST_SETTINGS_DB: String = "user://test_integ_settings.db"
const TEST_MAPS_DB: String = "user://test_integ_maps.db"

var _map_creator_scene: PackedScene = preload("res://Map_creator/map_creator.tscn")
var _menu_scene: PackedScene = preload("res://Menu/Menu.tscn")

var _orig_db_path: String = ""
var _orig_maps_db_path: String = ""


func before_each() -> void:
	reset_game_state()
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
	reset_game_state()


func _delete_if_exists(user_path: String) -> void:
	for path: String in [user_path, user_path + ".bak", user_path + ".corrupt"]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


func _paint_cell(creator: Node2D, cell: Vector2i, tile_type: MapData.TileType) -> void:
	creator.map_data.set_tile(cell, tile_type)
	creator._push_undo_snapshot()
	creator._redraw_all()
	creator._update_validation()


func test_map_creator_painting_validation_path_preview_and_undo_redo() -> void:
	var creator: Node2D = add_child_autofree(_map_creator_scene.instantiate()) as Node2D
	await wait_frames(2)

	var ui: Control = creator.get_node("CanvasLayer/UI") as Control
	var enemy_path: Path2D = creator.get_node("Enemy_path") as Path2D
	var path_preview: Line2D = creator.get_node("Path_preview") as Line2D

	# Initially invalid map -> Save & Test disabled, Undo & Redo disabled
	assert_true(ui.save_button.disabled, "Save button should start disabled on empty map")
	assert_true(ui.test_button.disabled, "Test button should start disabled on empty map")
	assert_true(ui.undo_button.disabled, "Undo button should start disabled")
	assert_true(ui.redo_button.disabled, "Redo button should start disabled")

	# Paint SPAWN -> PATH0 -> PATH0 -> BASE
	_paint_cell(creator, Vector2i(1, 2), MapData.TileType.SPAWN)
	_paint_cell(creator, Vector2i(2, 2), MapData.TileType.PATH0)
	_paint_cell(creator, Vector2i(3, 2), MapData.TileType.PATH0)
	_paint_cell(creator, Vector2i(4, 2), MapData.TileType.BASE)

	assert_false(ui.save_button.disabled, "Save button should enable once map is valid")
	assert_false(ui.test_button.disabled, "Test button should enable once map is valid")
	assert_eq(enemy_path.curve.point_count, 4, "Path2D curve should match 4-tile computed path")
	assert_eq(path_preview.get_point_count(), 4, "Path_preview Line2D should have 4 points")
	assert_eq(ui.val_spawner.texture, ui.approved_text, "Spawner checkmark should be approved")
	assert_eq(ui.val_furnace.texture, ui.approved_text, "Blast Furnace checkmark should be approved")
	assert_eq(ui.val_path.texture, ui.approved_text, "Path checkmark should be approved")
	assert_false(ui.undo_button.disabled, "Undo button should enable after edits")

	# Undo removes BASE -> map becomes invalid again
	ui.undo_button.pressed.emit()
	assert_true(ui.save_button.disabled, "Undo of BASE should invalidate map and disable Save")
	assert_eq(ui.val_furnace.texture, ui.disapp_text, "Furnace checkmark should revert to disapproved")
	assert_eq(enemy_path.curve.point_count, 0, "Path2D curve should clear when invalid")
	assert_false(ui.redo_button.disabled, "Redo button should enable after Undo")

	# Redo restores BASE -> map valid again
	ui.redo_button.pressed.emit()
	assert_false(ui.save_button.disabled, "Redo should restore valid map and enable Save")
	assert_eq(enemy_path.curve.point_count, 4, "Redo should rebuild 4-point Path2D curve")
	assert_true(ui.redo_button.disabled, "Redo button should disable at top of redo stack")


func test_map_creator_resize_save_and_reload_from_sqlite() -> void:
	var creator: Node2D = add_child_autofree(_map_creator_scene.instantiate()) as Node2D
	await wait_frames(2)

	var ui: Control = creator.get_node("CanvasLayer/UI") as Control

	# Resize map via UI controls
	ui.x_input.text = "8"
	ui.y_input.text = "6"
	ui.apply_button.pressed.emit()
	assert_eq(creator.map_data.size, Vector2i(8, 6), "Apply button should resize map_data to 8x6")

	# Build a valid map and save via UI Save button
	_paint_cell(creator, Vector2i(0, 0), MapData.TileType.SPAWN)
	_paint_cell(creator, Vector2i(1, 0), MapData.TileType.PATH0)
	_paint_cell(creator, Vector2i(2, 0), MapData.TileType.BASE)
	ui.project_name_input.text = "IntegrationMap"
	ui.save_button.pressed.emit()

	var names: Array[String] = sqlite_manager().get_all_map_names()
	assert_true(names.has("IntegrationMap"), "saved map name should exist in SQLite DB")

	# Reload saved map into a fresh MapCreator instance via Globals.current_custom_map_name
	globals().current_custom_map_name = "IntegrationMap"
	var creator2: Node2D = add_child_autofree(_map_creator_scene.instantiate()) as Node2D
	await wait_frames(2)

	var ui2: Control = creator2.get_node("CanvasLayer/UI") as Control
	assert_eq(creator2.map_data.size, Vector2i(8, 6), "reloaded map should preserve dimensions")
	assert_eq(creator2.map_data.spawn_pos, Vector2i(0, 0), "reloaded map should preserve spawn_pos")
	assert_eq(creator2.map_data.base_pos, Vector2i(2, 0), "reloaded map should preserve base_pos")
	assert_eq(creator2.map_data.computed_path.size(), 3, "reloaded map should have 3-tile path")
	assert_eq(ui2.project_name_input.text, "IntegrationMap", "reloaded map should populate project_name_input")


func test_main_menu_navigation_and_settings_sqlite_persistence() -> void:
	var menu: Control = add_child_autofree(_menu_scene.instantiate()) as Control
	await wait_frames(2)

	var singleplayer_btn: Button = menu.get_node("Main menu layout/VBoxContainer/Singleplayer") as Button
	var map_creator_btn: Button = menu.get_node("Main menu layout/VBoxContainer/Map Creator") as Button
	var settings_btn: Button = menu.get_node("Main menu layout/VBoxContainer/Settings") as Button

	var single_layout: Control = menu.get_node("Singleplayer layout") as Control
	var map_layout: Control = menu.get_node("Map Creator Layout") as Control
	var settings_layout: Control = menu.get_node("Settings layout") as Control
	var save_btn: Button = menu.get_node("SaveSettingsButton") as Button

	# 1. Singleplayer panel opens exclusively
	singleplayer_btn.pressed.emit()
	assert_true(single_layout.visible, "Singleplayer layout should show")
	assert_false(settings_layout.visible, "Settings layout should stay hidden")
	assert_false(map_layout.visible, "Map Creator layout should stay hidden")

	# 2. Switching to Map Creator hides Singleplayer
	map_creator_btn.pressed.emit()
	assert_false(single_layout.visible, "Singleplayer layout should hide when switching to Map Creator")
	assert_true(map_layout.visible, "Map Creator layout should show")

	# 3. Switching to Settings hides Map Creator and shows Save button
	settings_btn.pressed.emit()
	assert_false(map_layout.visible, "Map Creator layout should hide when switching to Settings")
	assert_true(settings_layout.visible, "Settings layout should show")
	assert_true(save_btn.visible, "SaveSettingsButton should show with Settings")

	# 4. Change window mode & resolution and save -> persists in SQLite
	var win_btn: MenuButton = settings_layout.get_node("VBoxContainer/Window") as MenuButton
	var res_btn: MenuButton = settings_layout.get_node("VBoxContainer/Resolution") as MenuButton

	win_btn.get_popup().id_pressed.emit(1) # "Fullscreen"
	res_btn.get_popup().id_pressed.emit(0) # "1280x720"
	assert_eq(win_btn.text, "Screen: Fullscreen", "window button text should update")
	assert_eq(res_btn.text, "Resolution: 1280x720", "resolution button text should update")

	save_btn.pressed.emit()
	var saved: Dictionary = sqlite_manager().load_settings()
	assert_eq(saved["window_mode"], "Fullscreen", "Fullscreen mode should persist to SQLite")
	assert_eq(saved["resolution"], "1280x720", "1280x720 resolution should persist to SQLite")
