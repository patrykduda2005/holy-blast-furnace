extends Node2D

# Mapowanie TileType -> współrzędne kafelka w Twoim TileSet Atlasie (source_id = 0)
# Podmień Vector2i(x, y) na realne koordynaty kafelków z Twojego Tilesheet.jpg!
const TILE_ATLAS_COORDS: Dictionary[MapData.TileType, Vector2i] = {
	MapData.TileType.EMPTY: Vector2i(0, 0),
	MapData.TileType.BUILDABLE: Vector2i(0, 0),
	MapData.TileType.PATH: Vector2i(1, 0),
	MapData.TileType.SPAWN: Vector2i(2, 0),
	MapData.TileType.BASE: Vector2i(3, 0),
	MapData.TileType.OBSTACLE: Vector2i(4, 0),
}

@export var initial_width: int = 16
@export var initial_height: int = 10

@onready var map_layer: TileMapLayer = $TileMapLayer
@onready var enemy_path: Path2D = $Enemy_path
@onready var path_preview: Line2D = $Path_preview

@onready var camera: Camera2D = $Camera2D
@onready var ui: Control = $CanvasLayer/UI

@export var pan_speed: float = 750.0
var _is_panning: bool = false

var map_data: MapData = MapData.new()
var current_tool: MapData.TileType = MapData.TileType.PATH
var is_painting: bool = false
var stroke_changed: bool = false

var undo_stack: Array[Dictionary] = []
var redo_stack: Array[Dictionary] = []



func _ready() -> void:
	resize_map(initial_width, initial_height)
	ui.zoom_changed.connect(_on_zoom_changed)
	ui.set_map_size_values(map_data.size.x, map_data.size.y)
	ui.map_size_applied.connect(_on_map_size_applied)

func _on_zoom_changed(new_zoom: float) -> void:
	camera.zoom = Vector2(new_zoom, new_zoom)

func resize_map(width: int, height: int) -> void:
	map_data.init_empty(width, height)
	undo_stack.clear()
	redo_stack.clear()
	_push_undo_snapshot()
	_redraw_all()
	_update_validation()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT:
		_is_panning = event.pressed
		return

	if event is InputEventMouseMotion and _is_panning:
		camera.position -= event.relative / camera.zoom
		return
	
	# Wybór narzędzia klawiszami 1-5 (tymczasowo zamiast UI)
	if event is InputEventKey and event.pressed and not event.echo:
		if event.ctrl_pressed and event.keycode == KEY_Z:
			undo()
			return
		if event.ctrl_pressed and event.keycode == KEY_Y:
			redo()
			return

		match event.keycode:
			KEY_1: current_tool = MapData.TileType.BUILDABLE
			KEY_2: current_tool = MapData.TileType.PATH
			KEY_3: current_tool = MapData.TileType.SPAWN
			KEY_4: current_tool = MapData.TileType.BASE
			KEY_5: current_tool = MapData.TileType.OBSTACLE
			KEY_S: _debug_save()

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
	for pos: Vector2i in map_data.grid:
		var tile_type := map_data.grid[pos]
		var atlas_coord: Vector2i = TILE_ATLAS_COORDS.get(tile_type, Vector2i(0, 0))
		map_layer.set_cell(pos, 0, atlas_coord)


func _update_validation() -> void:
	var status := map_data.validate()
	_rebuild_path2d()
	print("Walidacja: ", status)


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


func undo() -> void:
	if undo_stack.size() <= 1:
		return
	redo_stack.append(undo_stack.pop_back())
	_apply_snapshot(undo_stack.back())


func redo() -> void:
	if redo_stack.is_empty():
		return
	var snap: Dictionary = redo_stack.pop_back()
	undo_stack.append(snap)
	_apply_snapshot(snap)


func _apply_snapshot(snap: Dictionary) -> void:
	map_data.grid = snap["grid"].duplicate()
	map_data.spawn_pos = snap["spawn"]
	map_data.base_pos = snap["base"]
	_redraw_all()
	_update_validation()


func _debug_save() -> void:
	var status := map_data.validate()
	if not status["is_valid"]:
		print("Nie można zapisać — brakuje elementów: ", status)
		return
	print("JSON gotowy do SQLite:\n", map_data.to_json_string())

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
			print("focus=", get_viewport().gui_get_focus_owner(), " zoom=", camera.zoom, " pos=", camera.position, " panning=", _is_panning)

	var move_dir: Vector2 = Input.get_vector("ui_left", "ui_right", "ui_up", "ui_down")
	if move_dir != Vector2.ZERO:
		camera.position += move_dir * (pan_speed / camera.zoom.x) * delta
