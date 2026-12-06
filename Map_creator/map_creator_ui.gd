extends Control

signal zoom_changed(new_zoom: float)
signal map_size_applied(new_width: int, new_height: int)

@onready var zoom_slider: VSlider = $VSlider
@onready var exit: Button = $"Main menu 1/VBoxContainer/Back to menu"
@onready var x_input: LineEdit = $"Set size/MarginContainer/GridContainer/X"
@onready var y_input: LineEdit = $"Set size/MarginContainer/GridContainer/Y"
@onready var apply_button: Button = $"Set size/MarginContainer/GridContainer/Button"

const MIN_MAP_SIZE: int = 3
const MAX_MAP_SIZE: int = 100


func _ready() -> void:
	zoom_slider.value_changed.connect(_on_zoom_slider_changed)
	exit.pressed.connect(_on_back_button_pressed)
	x_input.text_submitted.connect(_on_size_text_submitted)
	y_input.text_submitted.connect(_on_size_text_submitted)
	apply_button.pressed.connect(_on_apply_pressed)
	
	for node: Node in find_children("*", "", true, false):
		if node is BaseButton or node is Slider:
			(node as Control).focus_mode = Control.FOCUS_NONE
	

func _on_back_button_pressed() ->void:
	var scene_path: String = "res://Menu/Menu.tscn"
	if ResourceLoader.exists(scene_path):
		get_tree().change_scene_to_file(scene_path)
		Globals.menu_on = true
	else:
		print("Sorry gregory")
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
