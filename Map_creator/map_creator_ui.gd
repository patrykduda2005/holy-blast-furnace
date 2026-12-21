extends Control

signal zoom_changed(new_zoom: float)
signal map_size_applied(new_width: int, new_height: int)
signal tile_selected(tile_type: MapData.TileType)

@export var tile_palette_container: HBoxContainer

var _tile_group := ButtonGroup.new()
var _tile_buttons: Dictionary = {}

@onready var zoom_slider: VSlider = $VSlider
@onready var exit: Button = $"Main menu 1/VBoxContainer/Back to menu"
@onready var x_input: LineEdit = $"Set size/MarginContainer/GridContainer/X"
@onready var y_input: LineEdit = $"Set size/MarginContainer/GridContainer/Y"
@onready var apply_button: Button = $"Set size/MarginContainer/GridContainer/Button"

@export var val_spawner: TextureRect
@export var val_furnace: TextureRect
@export var val_path: TextureRect
@export var approved_text: Texture2D = preload("res://textures/check_box_aproved.png")
@export var disapp_text: Texture2D = preload("res://textures/check_box_disaproved.png")

const MIN_MAP_SIZE: int = 3
const MAX_MAP_SIZE: int = 100

signal undo_pressed
signal redo_pressed
signal save_pressed(map_name: String)
signal test_pressed(map_name: String)

@export var project_name_input: LineEdit
@export var undo_button: Button
@export var redo_button: Button
@export var save_button: Button
@export var test_button: Button

func _ready() -> void:
	zoom_slider.value_changed.connect(_on_zoom_slider_changed)
	exit.pressed.connect(_on_back_button_pressed)
	x_input.text_submitted.connect(_on_size_text_submitted)
	y_input.text_submitted.connect(_on_size_text_submitted)
	apply_button.pressed.connect(_on_apply_pressed)
	
	for node: Node in find_children("*", "", true, false):
		if node is BaseButton or node is Slider:
			(node as Control).focus_mode = Control.FOCUS_NONE
	
	if undo_button != null:
		undo_button.pressed.connect(func() -> void: undo_pressed.emit())
	if redo_button != null:
		redo_button.pressed.connect(func() -> void: redo_pressed.emit())
	if save_button != null:
		save_button.pressed.connect(_on_save_button_pressed)
	if test_button != null:
		test_button.pressed.connect(_on_test_button_pressed)

func _on_back_button_pressed() ->void:
	var scene_path: String = "res://Menu/Menu.tscn"
	if ResourceLoader.exists(scene_path):
		get_tree().change_scene_to_file(scene_path)
		Globals.menu_on = true
	else:
		GameLogger.error("MapCreatorUI", "Menu scene not found: " + scene_path)
	pass

func _on_zoom_slider_changed(value: float) -> void:
	zoom_changed.emit(value)

func set_zoom_value(value: float) -> void:
	zoom_slider.set_value_no_signal(clampf(value, zoom_slider.min_value, zoom_slider.max_value))

func set_map_size_values(w: int, h: int) -> void:
	x_input.text = str(w)
	y_input.text = str(h)

func _on_size_text_submitted(_new_text: String) -> void:
	_on_apply_pressed()

func _on_apply_pressed() -> void:
	var x_text: String = x_input.text.strip_edges()
	var y_text: String = y_input.text.strip_edges()
	
	if not x_text.is_valid_int() or not y_text.is_valid_int():
		return
	
	var new_w: int = clampi(int(x_text), MIN_MAP_SIZE, MAX_MAP_SIZE)
	var new_h: int = clampi(int(y_text), MIN_MAP_SIZE, MAX_MAP_SIZE)
	
	set_map_size_values(new_w, new_h)
	
	x_input.release_focus()
	y_input.release_focus()

	map_size_applied.emit(new_w, new_h)

func setup_tile_palette(tile_set: TileSet, tile_coords: Dictionary, tile_names: Dictionary = {}) -> void:
	if tile_palette_container == null or tile_set == null:
		return

	var source: TileSetAtlasSource = tile_set.get_source(0) as TileSetAtlasSource
	if source == null or source.texture == null:
		return

	# Wyczyść poprzednie przyciski, jeśli metoda była już wołana
	for child: Node in tile_palette_container.get_children():
		child.queue_free()
	_tile_buttons.clear()

	var normal_style := StyleBoxFlat.new()
	normal_style.bg_color = Color(0.12, 0.12, 0.12, 0.6)
	normal_style.border_color = Color(0.35, 0.35, 0.35, 0.8)
	normal_style.set_border_width_all(2)

	var selected_style := StyleBoxFlat.new()
	selected_style.bg_color = Color(0.25, 0.18, 0.08, 0.75)
	selected_style.border_color = Color(1.0, 0.55, 0.1, 1.0)
	selected_style.set_border_width_all(3)

	for raw_type: Variant in tile_coords.keys():
		var tile_type: MapData.TileType = raw_type as MapData.TileType
		var atlas_coord: Vector2i = tile_coords[raw_type] as Vector2i
	
		var atlas_tex := AtlasTexture.new()
		atlas_tex.atlas = source.texture
		atlas_tex.region = Rect2(source.get_tile_texture_region(atlas_coord))
	
		var btn := Button.new()
		btn.custom_minimum_size = Vector2(64, 64)
		btn.toggle_mode = true
		btn.button_group = _tile_group
		btn.focus_mode = Control.FOCUS_NONE
		btn.icon = atlas_tex
		btn.expand_icon = true
		btn.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		btn.tooltip_text = str(tile_names.get(tile_type, ""))
		btn.add_theme_stylebox_override("normal", normal_style)
		btn.add_theme_stylebox_override("hover", normal_style)
		btn.add_theme_stylebox_override("pressed", selected_style)
	
		btn.pressed.connect(_on_tile_button_pressed.bind(tile_type))
		tile_palette_container.add_child(btn)
		_tile_buttons[tile_type] = btn

func set_selected_tile(tile_type: MapData.TileType) -> void:
	if _tile_buttons.has(tile_type):
		var btn: Button = _tile_buttons[tile_type] as Button
		btn.set_pressed_no_signal(true)

func _on_tile_button_pressed(tile_type: MapData.TileType) -> void:
	tile_selected.emit(tile_type)

func update_validation(status: Dictionary) -> void:
	var has_spawn: bool = bool(status.get("has_spawn", false))
	var has_base: bool = bool(status.get("has_base", false))
	var has_path: bool = bool(status.get("has_path", false))
	
	if val_spawner != null:
		val_spawner.texture = approved_text if has_spawn else disapp_text
	if val_furnace != null:
		val_furnace.texture = approved_text if has_base else disapp_text
	if val_path != null:
		val_path.texture = approved_text if has_path else disapp_text
	
	var is_valid: bool = bool(status.get("is_valid", false))
	if save_button != null:
		save_button.disabled = not is_valid
	if test_button != null:
		test_button.disabled = not is_valid

func get_project_name() -> String:
	if project_name_input == null:
		return ""
	return project_name_input.text.strip_edges()

func _on_save_button_pressed() -> void:
	if project_name_input != null:
		project_name_input.release_focus()
	save_pressed.emit(get_project_name())

func _on_test_button_pressed() -> void:
	if project_name_input != null:
		project_name_input.release_focus()
	test_pressed.emit(get_project_name())

func update_history_buttons(can_undo: bool, can_redo: bool) -> void:
	if undo_button != null:
		undo_button.disabled = not can_undo
	if redo_button != null:
		redo_button.disabled = not can_redo
