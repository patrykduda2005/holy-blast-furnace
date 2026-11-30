extends Control

signal zoom_changed(new_zoom: float)

@onready var zoom_slider: VSlider = $VSlider


func _ready() -> void:
	zoom_slider.value_changed.connect(_on_zoom_slider_changed)

func _on_zoom_slider_changed(value: float) -> void:
	zoom_changed.emit(value)

func set_zoom_value(value: float) -> void:
	zoom_slider.set_value_no_signal(clampf(value, zoom_slider.min_value, zoom_slider.max_value))
