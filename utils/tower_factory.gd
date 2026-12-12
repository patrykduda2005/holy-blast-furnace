extends Node

var touretNode: PackedScene = preload("res://Towers/touret.tscn")
var towersNode: Node2D

enum towerType {
	dzialko,
	grabber,
	walec,
	fister,
}

var selected_tower_type: towerType = towerType.grabber

func _ready() -> void:
	print("[INFO] TowerFactory loaded")
	Globals.selected_tower.connect(_on_selected_tower)

func spawnTower(spawnPoint: Vector2) -> void:
	if not is_instance_valid(towersNode):
		towersNode = null
		return
	if Globals.menu_on:
		return
	var touretInstance: Variant = touretNode.instantiate()
	touretInstance.type = selected_tower_type
	towersNode.add_child.call_deferred(touretInstance)
	touretInstance.set_position(spawnPoint)

# Called every frame. 'delta' is the elapsed time since the previous frame.
func _process(delta: float) -> void:
	pass


func _on_selected_tower(type: int) ->void:
	selected_tower_type = type as towerType
	pass
