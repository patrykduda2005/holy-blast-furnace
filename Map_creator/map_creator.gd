extends Node2D

const SafeSceneLoader = preload("res://utils/safe_scene_loader.gd")
const ErrorDialog = preload("res://utils/error_dialog.gd")

const TILE_ATLAS_COORDS: Dictionary[MapData.TileType, Vector2i] = {
	MapData.TileType.BUILDABLE: Vector2i(1, 0),
	MapData.TileType.EMPTY: Vector2i(0, 0),
	MapData.TileType.OBSTACLE: Vector2i(2, 0),
	MapData.TileType.PATH0: Vector2i(0, 2),
	MapData.TileType.PATH1: Vector2i(1, 2),
	MapData.TileType.PATH2: Vector2i(2, 2),
	MapData.TileType.PATH3: Vector2i(3, 2),
	MapData.TileType.PATH4: Vector2i(0, 3),
	MapData.TileType.PATH5: Vector2i(1, 3),
	MapData.TileType.SPAWN: Vector2i(2, 3),
	MapData.TileType.BASE: Vector2i(3, 0),
}

var ROAD_LAYER_TILES: Array[MapData.TileType] = [
	MapData.TileType.PATH0,
	MapData.TileType.PATH1,
	MapData.TileType.PATH2,
	MapData.TileType.PATH3,
	MapData.TileType.PATH4,
	MapData.TileType.PATH5,
]

@export var initial_width: int = 16
@export var initial_height: int = 10

@onready var map_layer: TileMapLayer = $MapLayer
@onready var road_layer: TileMapLayer = $RoadLayer
@onready var enemy_path: Path2D = $Enemy_path
@onready var path_preview: Line2D = $Path_preview

@onready var camera: Camera2D = $Camera2D
@onready var ui: Control = $CanvasLayer/UI

@export var pan_speed: float = 750.0
var _is_panning: bool = false

var map_data: MapData = MapData.new()
var current_tool: MapData.TileType = MapData.TileType.EMPTY
var is_painting: bool = false
var stroke_changed: bool = false

#@onready var undo_btn: Button = ui.
var undo_stack: Array[Dictionary] = []
var redo_stack: Array[Dictionary] = []

const TILE_NAMES: Dictionary = {
	MapData.TileType.EMPTY: "Podłoga / Gumka",
	MapData.TileType.PATH0: "Ścieżka0",
	MapData.TileType.PATH1: "Ścieżka1",
	MapData.TileType.PATH2: "Ścieżka2",
	MapData.TileType.PATH3: "Ścieżka3",
	MapData.TileType.PATH4: "Ścieżka4",
	MapData.TileType.PATH5: "Ścieżka5",
	MapData.TileType.SPAWN: "Spawner",
	MapData.TileType.BASE: "Wielki Piec",
	MapData.TileType.OBSTACLE: "Przeszkoda",
}

#var sqlite_manager := preload("res://Database/SQLite_manager.gd").new()

func _ready() -> void:
	if Globals.current_custom_map_name.is_empty():
		resize_map(initial_width, initial_height)
	else:
		load_existing_map(Globals.current_custom_map_name)
	
	ui.zoom_changed.connect(_on_zoom_changed)
	ui.set_map_size_values(map_data.size.x, map_data.size.y)
	ui.map_size_applied.connect(_on_map_size_applied)
	ui.setup_tile_palette(map_layer.tile_set, TILE_ATLAS_COORDS, TILE_NAMES)
	ui.tile_selected.connect(_on_tile_selected)
	ui.set_selected_tile(current_tool)
	ui.undo_pressed.connect(undo)
	ui.redo_pressed.connect(redo)
	ui.save_pressed.connect(_on_save_pressed)
	ui.test_pressed.connect(_on_test_pressed)
	_update_history_buttons()

func _on_zoom_changed(new_zoom: float) -> void:
	camera.zoom = Vector2(new_zoom, new_zoom)

func resize_map(width: int, height: int) -> void:
	map_data.init_empty(width, height)
	undo_stack.clear()
	redo_stack.clear()
	_push_undo_snapshot()
	_redraw_all()
	_update_validation()
	_update_history_buttons()

func load_existing_map(map_name: String) -> void:
	var loaded_data: MapData = SqLiteManager.load_map(map_name)
	
	if loaded_data == null:
		GameLogger.warn("MapCreator", "Could not load map, starting an empty one: " + map_name)
		resize_map(initial_width, initial_height)
		return
	
	map_data = loaded_data
	map_data.map_name = map_name
	undo_stack.clear()
	redo_stack.clear()
	_push_undo_snapshot()
	_redraw_all()
	_update_validation()
	_update_history_buttons()
	
	if ui != null and ui.project_name_input != null:
		ui.project_name_input.text = map_name

func _on_tile_selected(tile_type: MapData.TileType) -> void:
	current_tool = tile_type
	ui.set_selected_tile(tile_type)

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT:
		_is_panning = event.pressed
		return

	if event is InputEventMouseMotion and _is_panning:
		camera.position -= event.relative / camera.zoom
		return
	
	# Malowanie myszą
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			is_painting = true
			stroke_changed = false
			_paint_under_mouse()
		else:
			is_painting = false
			if stroke_changed:
				_push_undo_snapshot()
	elif event is InputEventMouseMotion and is_painting:
		_paint_under_mouse()

func _paint_under_mouse() -> void:
	var local_pos := map_layer.to_local(get_global_mouse_position())
	var cell := map_layer.local_to_map(local_pos)

	if map_data.set_tile(cell, current_tool):
		stroke_changed = true
		_redraw_all()
		_update_validation()

func _redraw_all() -> void:
	map_layer.clear()
	road_layer.clear()

	var floor_coord: Vector2i = TILE_ATLAS_COORDS.get(MapData.TileType.EMPTY, Vector2i(0, 0))

	for pos: Vector2i in map_data.grid:
		var tile_type: MapData.TileType = map_data.grid[pos]
		var atlas_coord: Vector2i = TILE_ATLAS_COORDS.get(tile_type, floor_coord)

		if tile_type in ROAD_LAYER_TILES:
			map_layer.set_cell(pos, 0, floor_coord)
			road_layer.set_cell(pos, 0, atlas_coord)
		else:
			map_layer.set_cell(pos, 0, atlas_coord)

func _update_validation() -> void:
	var status := map_data.validate()
	_rebuild_path2d()
	if ui != null:
		ui.update_validation(status)
	#print("Walidacja: ", status)

func _rebuild_path2d() -> void:
	var curve := Curve2D.new()
	path_preview.clear_points()

	for cell in map_data.computed_path:
		# map_to_local automatycznie zwraca środek kafelka w pikselach!
		var point := map_layer.map_to_local(cell)
		curve.add_point(point)
		path_preview.add_point(point)

	enemy_path.curve = curve


# --- UNDO / REDO ---

func _push_undo_snapshot() -> void:
	undo_stack.append({
		"grid": map_data.grid.duplicate(),
		"spawn": map_data.spawn_pos,
		"base": map_data.base_pos
	})
	redo_stack.clear()
	_update_history_buttons()


func undo() -> void:
	if undo_stack.size() <= 1:
		return
	redo_stack.append(undo_stack.pop_back())
	_apply_snapshot(undo_stack.back())
	_update_history_buttons()


func redo() -> void:
	if redo_stack.is_empty():
		return
	var snap: Dictionary = redo_stack.pop_back()
	undo_stack.append(snap)
	_apply_snapshot(snap)
	_update_history_buttons()

func _update_history_buttons() -> void:
	if ui != null:
		ui.update_history_buttons(undo_stack.size() > 1, not redo_stack.is_empty())


func _on_save_pressed(map_name: String) -> void:
	var status: Dictionary = map_data.validate()
	if not bool(status.get("is_valid", false)):
		GameLogger.warn("MapCreator", "Incomplete map — cannot save: " + str(status))
		return

	var final_name: String = map_name.strip_edges()
	if final_name.is_empty():
		final_name = SqLiteManager.unique_map_name("Nowa_mapa")
		ui.project_name_input.text = final_name
		GameLogger.warn("MapCreator", "Empty map name, using: " + final_name)
		ErrorDialog.show("The map name was empty, so the map is saved as \"%s\"." % final_name, "Map name")
	map_data.map_name = final_name
	if SqLiteManager.save_map(final_name, map_data):
		GameLogger.info("MapCreator", "Map saved to SQLite: " + final_name)
	else:
		push_error("Błąd zapisu mapy do SQLite: " + error_string(SqLiteManager.last_error))


func _on_test_pressed(map_name: String) -> void:
	var status: Dictionary = map_data.validate()
	if not bool(status.get("is_valid", false)):
		GameLogger.warn("MapCreator", "Incomplete map — cannot test.")
		return
	
	var final_name: String = map_name if not map_name.is_empty() else "_temp_test"
	map_data.map_name = final_name
	if not SqLiteManager.save_map(final_name, map_data):
		return # zostajemy w edytorze, żeby nie stracić niezapisanej pracy
	GameLogger.info("MapCreator", "Testing map: " + final_name)
	
	Globals.current_custom_map_name = final_name
	SafeSceneLoader.change_scene(get_tree(), "res://lvl_singleplayer/lvl_1/lvl_1.tscn")

func _apply_snapshot(snap: Dictionary) -> void:
	map_data.grid = snap["grid"].duplicate()
	map_data.spawn_pos = snap["spawn"]
	map_data.base_pos = snap["base"]
	_redraw_all()
	_update_validation()


func _debug_save() -> void:
	var status := map_data.validate()
	if not status["is_valid"]:
		GameLogger.warn("MapCreator", "Cannot save — missing elements: " + str(status))
		return
	GameLogger.debug("MapCreator", "JSON ready for SQLite: " + map_data.to_json_string())

func _on_map_size_applied(new_width: int, new_height: int) -> void:
	map_data.resize(new_width, new_height)
	ui.set_map_size_values(map_data.size.x, map_data.size.y)
	_redraw_all()
	_update_validation()
	_center_camera()

func _center_camera() -> void:
	if map_layer.tile_set == null:
		return
	var tile_size: Vector2i = map_layer.tile_set.tile_size
	camera.position = Vector2(map_data.size.x * tile_size.x, map_data.size.y * tile_size.y) * 0.5

var show_f1: bool = false

func _process(delta: float) -> void:
	if get_viewport().gui_get_focus_owner() is LineEdit:
		return
	
	if Input.is_key_pressed(KEY_F1):
		show_f1 = !show_f1
	if show_f1:
			GameLogger.debug("MapCreator", "focus=%s zoom=%s pos=%s panning=%s" % [str(get_viewport().gui_get_focus_owner()), str(camera.zoom), str(camera.position), str(_is_panning)])

	var move_dir: Vector2 = Input.get_vector("ui_left", "ui_right", "ui_up", "ui_down")
	if move_dir != Vector2.ZERO:
		camera.position += move_dir * (pan_speed / camera.zoom.x) * delta
	
	if camera.position.x < 0:
		camera.position.x = 0
	if camera.position.y < 0:
		camera.position.y = 0
