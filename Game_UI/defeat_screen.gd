extends Control

const SafeSceneLoader = preload("res://utils/safe_scene_loader.gd")

@onready var summary_label: Label = $CenterContainer/PanelContainer/MarginContainer/VBoxContainer/SummaryLabel
@onready var retry_button: Button = $CenterContainer/PanelContainer/MarginContainer/VBoxContainer/ButtonsBox/RetryButton
@onready var exit_menu_button: Button = $CenterContainer/PanelContainer/MarginContainer/VBoxContainer/ButtonsBox/ExitMenuButton


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	retry_button.pressed.connect(_on_retry_pressed)
	exit_menu_button.pressed.connect(_on_exit_menu_pressed)


func show_screen(current_wave: int, total_waves: int) -> void:
	if total_waves > 0:
		summary_label.text = "The Blast Furnace has been destroyed!\nWave reached: %d / %d" % [current_wave, total_waves]
	else:
		summary_label.text = "The Blast Furnace has been destroyed!"

	Globals.menu_on = true
	show()
	get_tree().paused = true


func _on_retry_pressed() -> void:
	get_tree().paused = false
	Engine.time_scale = 1.0
	EnemyFactory.reset()
	Globals.player_hp = Globals.max_player_hp
	Globals.menu_on = false
	SafeSceneLoader.change_scene(get_tree(), get_tree().current_scene.scene_file_path)


func _on_exit_menu_pressed() -> void:
	get_tree().paused = false
	Engine.time_scale = 1.0
	EnemyFactory.reset()
	Globals.player_hp = Globals.max_player_hp
	Globals.menu_on = true
	SafeSceneLoader.change_scene(get_tree(), SafeSceneLoader.MENU_PATH)
