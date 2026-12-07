extends Node2D

const END_SCREEN_PATH: String = "res://UI/EndScreen.tscn"

@onready var escape_menu: Control = $Camera2D/EscapeMenu
var paused: bool = false
var _game_over: bool = false

func _ready() -> void:
	Globals.player_died.connect(_on_player_died)

func _on_player_died() -> void:
	# player_died jest emitowany przy kazdej aktualizacji HP <= 0 - reagujemy raz
	if _game_over:
		return
	_game_over = true
	get_tree().change_scene_to_file(END_SCREEN_PATH)
