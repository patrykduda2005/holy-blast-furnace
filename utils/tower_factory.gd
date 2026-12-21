extends Node

var touretNode: PackedScene = preload("res://Towers/touret.tscn")
var towersNode: Node2D

enum towerType {
	dzialko,
	grabber,
	walec,
	fister,
}

const TOWER_COST: Dictionary ={
	towerType.dzialko: 50,
	towerType.grabber: 75,
	towerType.walec: 100,
	towerType.fister: 120,
}

var selected_tower_type: towerType = towerType.grabber

func _ready() -> void:
	GameLogger.info("TowerFactory", "TowerFactory loaded")
	Globals.selected_tower.connect(_on_selected_tower)

func get_tower_cost(type: towerType) -> int:
	return int(TOWER_COST.get(type, 0))

func spawnTower(spawnPoint: Vector2) -> void:
	if not is_instance_valid(towersNode):
		towersNode = null
		return
	if Globals.menu_on:
		return
	
	var cost: int = get_tower_cost(selected_tower_type)
	if not Globals.spend_money(cost):
		GameLogger.warn("TowerFactory", "Not enough money! Need: %d, Have: %d" % [cost, Globals.money])
		return
	
	var touretInstance: Variant = touretNode.instantiate()
	touretInstance.type = selected_tower_type
	towersNode.add_child.call_deferred(touretInstance)
	touretInstance.set_position(spawnPoint)
	var tower_name: String = towerType.keys()[selected_tower_type]
	GameLogger.info("TowerFactory", "Placed tower: %s at %s (cost: %d)" % [tower_name, str(spawnPoint), cost])

# Called every frame. 'delta' is the elapsed time since the previous frame.
func _process(delta: float) -> void:
	pass


func _on_selected_tower(type: int) ->void:
	selected_tower_type = type as towerType
	pass
