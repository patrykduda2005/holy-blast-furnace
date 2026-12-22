extends Control

const SafeSceneLoader = preload("res://utils/safe_scene_loader.gd")

@export var next_level_override: String = ""

@onready var summary_label: Label = $CenterContainer/PanelContainer/MarginContainer/VBoxContainer/SummaryLabel
@onready var next_level_button: Button = $CenterContainer/PanelContainer/MarginContainer/VBoxContainer/ButtonsBox/NextLevelButton
@onready var retry_button: Button = $CenterContainer/PanelContainer/MarginContainer/VBoxContainer/ButtonsBox/RetryButton
@onready var exit_menu_button: Button = $CenterContainer/PanelContainer/MarginContainer/VBoxContainer/ButtonsBox/ExitMenuButton


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	next_level_button.pressed.connect(_on_next_level_pressed)
	retry_button.pressed.connect(_on_retry_pressed)
	exit_menu_button.pressed.connect(_on_exit_menu_pressed)


func show_screen(remaining_hp: float, max_hp: float, remaining_money: int) -> void:
	summary_label.text = "All waves defeated!\nFurnace HP: %d / %d  |  Money: %d" % [
		int(remaining_hp),
		int(max_hp),
		remaining_money,
	]

	Globals.menu_on = true
	show()
	get_tree().paused = true


func _get_next_level_path() -> String:
	if not next_level_override.is_empty():
		return next_level_override

	var current_scene: Node = get_tree().current_scene
	if current_scene == null:
		return ""

	var current_path: String = current_scene.scene_file_path
	var file_base: String = current_path.get_file().get_basename()
	if file_base.begins_with("lvl_"):
		var num_str: String = file_base.trim_prefix("lvl_")
		if num_str.is_valid_int():
			var next_num: int = int(num_str) + 1
			return "res://lvl_singleplayer/lvl_%d/lvl_%d.tscn" % [next_num, next_num]

	return ""


func _on_next_level_pressed() -> void:
	var next_path: String = _get_next_level_path()
	if not next_path.is_empty() and ResourceLoader.exists(next_path):
		get_tree().paused = false
		Engine.time_scale = 1.0
		EnemyFactory.reset()
		Globals.player_hp = Globals.max_player_hp
		Globals.current_custom_map_name = ""
		Globals.menu_on = false
		SafeSceneLoader.change_scene(get_tree(), next_path)
	else:
		summary_label.text = "Next level is not available yet!"
		GameLogger.warn("VictoryScreen", "Next level scene does not exist yet: " + next_path)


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
