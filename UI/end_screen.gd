extends Control
## Ekran konca gry (porazka) - pokazywany, gdy HP Wielkiego Pieca spadnie do 0.

const MENU_PATH: String = "res://Menu/Menu.tscn"

@onready var message_label: Label = $CenterContainer/VBoxContainer/MessageLabel
@onready var restart_btn: Button = $CenterContainer/VBoxContainer/RestartButton
@onready var menu_btn: Button = $CenterContainer/VBoxContainer/BackToMenuButton


func _ready() -> void:
	# Poprzedni poziom mogl zostawic zatrzymany czas / stan fabryk.
	Engine.time_scale = 1.0
	get_tree().paused = false
	Globals.menu_on = true # blokuje stawianie wiezyczek klikiem na ekranie koncowym
	EnemyFactory.reset()

	message_label.text = "PRZEGRANA - Wielki Piec zniszczony!"
	restart_btn.pressed.connect(_on_restart_pressed)
	menu_btn.pressed.connect(_on_menu_pressed)


func _on_restart_pressed() -> void:
	Globals.menu_on = false
	get_tree().change_scene_to_file(Globals.last_level_path)


func _on_menu_pressed() -> void:
	get_tree().change_scene_to_file(MENU_PATH)
