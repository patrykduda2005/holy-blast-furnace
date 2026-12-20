extends Node2D

@onready var escape_menu: Control = $Camera2D/EscapeMenu
#@onready var hp_label: Label = $HUD/HpLabel
var paused: bool = false

func _ready() -> void:
	pass



#func _exit_tree() -> void:
	#if TowerFactory.towerNode == self:
		#TowerFactory.towerNode = null
