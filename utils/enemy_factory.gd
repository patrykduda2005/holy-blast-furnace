extends Node2D

signal enemy_removed(remaining_count: int)

var basicEnemy: PackedScene = preload("res://Enemies/basic_enemy.tscn")
var enemies: Array[Variant]

var enemyPath: Path2D # EnemyPath przy zaladowaniu poziomu musi sie tutaj wczytac

func _ready() -> void:
	GameLogger.info("EnemyFactory", "EnemyFactory loaded")


func spawnBasicEnemy() -> void:
	if !enemyPath: #no path? just return
		return
	var enemyInstance: Variant = basicEnemy.instantiate()
	#							dur, har, plast
	enemyInstance.setProperties(15, 100, 20)
	enemies.push_back(enemyInstance)
	enemyPath.add_child.call_deferred(enemyInstance)
	
func getFistEnemyInRange(origin: Vector2, range: float) -> Variant:
	for enemy in enemies:
		var distance = origin.distance_to(enemy.global_position)
		if distance < 300:
			return enemy
	return null

# Stare plsKill()
#func plsKill(victim: Variant) -> void:
	#for enemyIndex in range(enemies.size()):
		#if enemyIndex >= enemies.size():
			#return
		#if enemies.get(enemyIndex) == victim:
			#enemies.remove_at(enemyIndex)
			#victim.call_deferred("free")

# Nowe plsKill()
func plsKill(victim: Variant) -> void:
	var index: int = enemies.find(victim)
	if index != -1:
		enemies.remove_at(index)
		victim.call_deferred("free")
		enemy_removed.emit(enemies.size())

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("spawn_enemy"):
		spawnBasicEnemy()
	if event.is_action_pressed("towered"):
		TowerFactory.spawnTower(get_global_mouse_position())

func reset() -> void:
	for enemy in enemies:
		if is_instance_valid(enemy):
			enemy.free()
	enemies.clear()
	enemyPath = null
