extends "res://tests/test_suite.gd"

var _lvl1_scene: PackedScene = preload("res://lvl_singleplayer/lvl_1/lvl_1.tscn")


func before_each() -> void:
	reset_game_state()
	globals().timer.paused = true


func after_each() -> void:
	globals().timer.paused = false
	reset_game_state()


func test_lvl1_registers_factories_and_spawns_enemy_on_path() -> void:
	var lvl: Node2D = add_child_autofree(_lvl1_scene.instantiate()) as Node2D
	await wait_frames(2)

	var ef: Node = enemy_factory()
	var tf: Node = tower_factory()
	var enemy_path: Path2D = lvl.get_node("EnemyPath") as Path2D
	var towers_node: Node2D = lvl.get_node("Towers") as Node2D

	assert_eq(ef.enemyPath, enemy_path, "lvl_1 should register EnemyPath in EnemyFactory")
	assert_eq(tf.towersNode, towers_node, "lvl_1 should register Towers node in TowerFactory")

	ef.spawnBasicEnemy()
	await wait_frames(2)

	assert_eq(ef.enemies.size(), 1, "EnemyFactory should track 1 spawned enemy")
	var enemy: PathFollow2D = ef.enemies[0] as PathFollow2D
	assert_eq(enemy.get_parent(), enemy_path, "spawned enemy should be child of EnemyPath")
	assert_almost_eq(enemy.durability, 15.0, 0.001, "spawned enemy durability initialized")
	assert_almost_eq(enemy.hardness, 100.0, 0.001, "spawned enemy hardness initialized")
	assert_almost_eq(enemy.plasticity, 20.0, 0.001, "spawned enemy plasticity initialized")


func test_tower_placement_economy_menu_guard_and_ui_sync() -> void:
	var lvl: Node2D = add_child_autofree(_lvl1_scene.instantiate()) as Node2D
	await wait_frames(2)

	var g: Node = globals()
	var tf: Node = tower_factory()
	var towers: Node2D = lvl.get_node("Towers") as Node2D
	var ui: Control = lvl.get_node("HUD/Game_UI") as Control
	var money_label: Label = ui.get_node("VBoxContainer/MoneyLabel") as Label
	var fister_btn: TextureButton = ui.get_node("Tower choice/MarginContainer/HBoxContainer/Fister") as TextureButton
	var dzialko_btn: TextureButton = ui.get_node("Tower choice/MarginContainer/HBoxContainer/Działko") as TextureButton

	var initial_towers: int = towers.get_child_count()
	assert_eq(money_label.text, "Money: 200", "HUD should show starting money of 200")

	# Menu open blocks placement and preserves money
	g.menu_on = true
	tf.spawnTower(Vector2(200, 200))
	await wait_frames(2)
	assert_eq(towers.get_child_count(), initial_towers, "cannot place tower while menu_on is true")
	assert_eq(g.money, 200, "money must not change when placement is blocked by menu")

	# Select Fister via UI button (cost 120) and place with menu closed
	g.menu_on = false
	fister_btn.pressed.emit()
	assert_eq(tf.selected_tower_type, tf.towerType.fister, "clicking Fister button selects fister")

	tf.spawnTower(Vector2(300, 300))
	await wait_frames(2)
	assert_eq(towers.get_child_count(), initial_towers + 1, "tower should be added to Towers node")
	assert_eq(g.money, 80, "placing Fister (120) from 200 should leave 80 money")
	assert_eq(money_label.text, "Money: 80", "HUD MoneyLabel should reflect remaining balance")
	assert_true(fister_btn.disabled, "Fister button (120) should disable at 80 money")
	assert_false(dzialko_btn.disabled, "Dzialko button (50) should remain enabled at 80 money")

	var placed_tower: Node2D = towers.get_child(towers.get_child_count() - 1) as Node2D
	assert_eq(placed_tower.type, tf.towerType.fister, "placed tower should have selected type")

	# Trying to place another Fister at 80 money must fail
	tf.spawnTower(Vector2(350, 350))
	await wait_frames(2)
	assert_eq(towers.get_child_count(), initial_towers + 1, "cannot place unaffordable tower")
	assert_eq(g.money, 80, "money remains 80 after rejected placement")


func test_turret_targets_enemy_in_range_and_ignores_out_of_range() -> void:
	var lvl: Node2D = add_child_autofree(_lvl1_scene.instantiate()) as Node2D
	await wait_frames(2)

	var g: Node = globals()
	var ef: Node = enemy_factory()
	var turret: Node2D = lvl.get_node("Towers/Turret") as Node2D

	ef.spawnBasicEnemy()
	await wait_frames(2)
	var enemy: PathFollow2D = ef.enemies[0] as PathFollow2D
	enemy.set_process(false)
	var hp_before: float = enemy.hp

	# Place enemy outside sight_range (300)
	enemy.global_position = turret.global_position + Vector2(450, 0)
	g.bullet_timer.emit()
	assert_almost_eq(enemy.hp, hp_before, 0.001, "turret must not damage enemy outside sight range")

	# Move enemy inside sight_range (300)
	enemy.global_position = turret.global_position + Vector2(100, 0)
	g.bullet_timer.emit()
	assert_lt(enemy.hp, hp_before, "turret should damage enemy inside sight range on bullet_timer")


func test_killing_enemy_removes_it_and_awards_money_on_hud() -> void:
	var lvl: Node2D = add_child_autofree(_lvl1_scene.instantiate()) as Node2D
	await wait_frames(2)

	var g: Node = globals()
	var ef: Node = enemy_factory()
	var turret: Node2D = lvl.get_node("Towers/Turret") as Node2D
	var money_label: Label = lvl.get_node("HUD/Game_UI/VBoxContainer/MoneyLabel") as Label
	var removed_sig: Dictionary = watch_signal(ef, "enemy_removed")

	ef.spawnBasicEnemy()
	await wait_frames(2)
	var enemy: PathFollow2D = ef.enemies[0] as PathFollow2D
	enemy.run_speed = 0
	enemy.hp = 0.5
	enemy.global_position = turret.global_position + Vector2(40, 0)

	# Turret deals lethal hit -> next _process calls die() -> EnemyFactory.plsKill() + reward
	g.bullet_timer.emit()
	await wait_frames(3)

	assert_eq(ef.enemies.size(), 0, "dead enemy should be removed from EnemyFactory.enemies")
	assert_eq(removed_sig["count"], 1, "EnemyFactory.enemy_removed should emit once")
	assert_eq(removed_sig["calls"][0], [0], "remaining enemy count should be 0")
	assert_eq(g.money, 225, "killing enemy should grant +25 reward (200 -> 225)")
	assert_eq(money_label.text, "Money: 225", "HUD MoneyLabel should update with kill reward")


func test_enemy_reaching_base_damages_furnace_updates_hud_without_reward() -> void:
	var lvl: Node2D = add_child_autofree(_lvl1_scene.instantiate()) as Node2D
	await wait_frames(2)

	var g: Node = globals()
	var ef: Node = enemy_factory()
	var base_body: StaticBody2D = lvl.get_node("Node2D/StaticBody2D") as StaticBody2D
	var base_bar: TextureProgressBar = base_body.get_node("HealthBar/tower_health_bar") as TextureProgressBar
	var hp_label: Label = lvl.get_node("HUD/Game_UI/HPLabel") as Label

	assert_eq(hp_label.text, "Furnace HP: 500 / 500", "initial HUD HP label should show 500 / 500")

	ef.spawnBasicEnemy()
	await wait_frames(2)
	var enemy: PathFollow2D = ef.enemies[0] as PathFollow2D
	enemy.run_speed = 0
	# End of EnemyPath curve overlaps the Blast Furnace collision shape
	enemy.progress_ratio = 1.0

	await wait_physics_frames(3)
	await wait_frames(3)

	assert_almost_eq(base_body.hp, 400.0, 0.01, "enemy collision should deal 100 damage to base")
	assert_almost_eq(g.player_hp, 400.0, 0.01, "Globals.player_hp should update to 400")
	assert_almost_eq(base_bar.value, 400.0, 0.01, "base health bar should update to 400")
	assert_eq(hp_label.text, "Furnace HP: 400 / 500", "HUD HPLabel should update to 400 / 500")
	assert_eq(ef.enemies.size(), 0, "enemy should be removed after hitting base")
	assert_eq(g.money, 200, "enemy hitting base must NOT award kill reward")
