extends "res://tests/test_suite.gd"

var _basic_enemy_scene: PackedScene = preload("res://Enemies/basic_enemy.tscn")
var _base_scene: PackedScene = preload("res://Baza/baza-wielki_piec.tscn")


func before_each() -> void:
	reset_game_state()


func after_each() -> void:
	reset_game_state()


func test_enemy_set_properties_assigns_resistances() -> void:
	var enemy: PathFollow2D = add_child_autofree(_basic_enemy_scene.instantiate()) as PathFollow2D
	enemy.setProperties(15.0, 100.0, 20.0)

	assert_almost_eq(enemy.durability, 15.0, 0.001, "durability should be set")
	assert_almost_eq(enemy.hardness, 100.0, 0.001, "hardness should be set")
	assert_almost_eq(enemy.plasticity, 20.0, 0.001, "plasticity should be set")


func test_enemy_fister_damage_formula_with_hardness() -> void:
	var tf: Node = tower_factory()
	var enemy: PathFollow2D = add_child_autofree(_basic_enemy_scene.instantiate()) as PathFollow2D
	enemy.setProperties(10.0, 10.0, 10.0)
	enemy.hp = 100.0

	# Formula: 10 / (10 + hardness) * damage => 10 / 20 * 20 = 10
	enemy.damage(20, tf.towerType.fister)
	assert_almost_eq(enemy.hp, 90.0, 0.01, "fister should deal 10 damage at hardness=10")

	# High hardness reduces damage further: 10 / (10 + 90) * 50 = 5
	enemy.setProperties(0.0, 90.0, 0.0)
	enemy.damage(50, tf.towerType.fister)
	assert_almost_eq(enemy.hp, 85.0, 0.01, "fister should deal 5 damage at hardness=90")


func test_enemy_walec_damage_and_slow_clamps_speed_non_negative() -> void:
	var tf: Node = tower_factory()
	var enemy: PathFollow2D = add_child_autofree(_basic_enemy_scene.instantiate()) as PathFollow2D
	enemy.setProperties(0.0, 0.0, 0.0)
	enemy.run_speed = 50
	enemy.hp = 100.0

	# At plasticity=0: dmg = (10/10)*10 = 10; slow = (5/5)*20 = 20 -> speed = 30
	enemy.damage(10, tf.towerType.walec)
	assert_almost_eq(enemy.hp, 90.0, 0.01, "walec should deal full damage at plasticity=0")
	assert_eq(enemy.run_speed, 30, "walec should reduce speed from 50 to 30")

	# Repeated hits should clamp run_speed to 0 (never negative)
	enemy.damage(10, tf.towerType.walec)
	enemy.damage(10, tf.towerType.walec)
	assert_eq(enemy.run_speed, 0, "walec slow must clamp run_speed to 0 instead of negative")


func test_enemy_grabber_damages_stuns_and_restores_speed() -> void:
	var tf: Node = tower_factory()
	var enemy: PathFollow2D = add_child_autofree(_basic_enemy_scene.instantiate()) as PathFollow2D
	# durability=500 => stun duration = clamp(5 / 505, 0.01, 0.99) = 0.01s
	enemy.setProperties(500.0, 0.0, 0.0)
	enemy.run_speed = 50
	enemy.hp = 100.0

	enemy.damage(51, tf.towerType.grabber)
	# Immediately after hit: HP reduced by (10/510)*51 = 1.0, stunned and speed=0
	assert_almost_eq(enemy.hp, 99.0, 0.01, "grabber should apply durability-scaled damage")
	assert_true(enemy.isStunned, "enemy should be stunned immediately after grabber hit")
	assert_eq(enemy.run_speed, 0, "stunned enemy run_speed should drop to 0")

	await get_tree().create_timer(0.06).timeout
	assert_false(enemy.isStunned, "stun should wear off after timer")
	assert_eq(enemy.run_speed, 50, "run_speed should be restored after stun ends")


func test_enemy_hp_clamps_bounds_and_emits_health_changed() -> void:
	var enemy: PathFollow2D = add_child_autofree(_basic_enemy_scene.instantiate()) as PathFollow2D
	var sig: Dictionary = watch_signal(enemy, "healthChanged")

	enemy.hp = 999.0
	assert_almost_eq(enemy.hp, 100.0, 0.001, "enemy HP must clamp to max_hp")
	assert_eq(sig["count"], 1, "healthChanged should emit on overflow clamp")
	assert_eq(sig["calls"][0], [100.0, 100.0], "signal should pass clamped max_hp")

	# Prevent _process from triggering die() before assertion by testing setter directly
	enemy.set_process(false)
	enemy.hp = -50.0
	assert_almost_eq(enemy.hp, 0.0, 0.001, "enemy HP must clamp to 0.0")
	assert_eq(sig["count"], 2, "healthChanged should emit on underflow clamp")
	assert_eq(sig["calls"][1], [0.0, 100.0], "signal should pass [0.0, 100.0]")


func test_enemy_die_awards_money_once_unless_reached_base() -> void:
	var g: Node = globals()
	g.set_money(100)

	var enemy_killed: PathFollow2D = add_child_autofree(_basic_enemy_scene.instantiate()) as PathFollow2D
	enemy_killed.set_process(false)
	enemy_killed.reward = 25
	enemy_killed.reached_base = false

	enemy_killed.die()
	enemy_killed.die() # second call must be ignored via is_dead guard
	assert_eq(g.money, 125, "killing enemy should award reward exactly once")
	assert_true(enemy_killed.is_dead, "is_dead flag should be true after die()")

	var enemy_reached: PathFollow2D = add_child_autofree(_basic_enemy_scene.instantiate()) as PathFollow2D
	enemy_reached.set_process(false)
	enemy_reached.reward = 25
	enemy_reached.reached_base = true

	enemy_reached.die()
	assert_eq(g.money, 125, "enemy reaching base must NOT grant kill reward")


func test_base_take_damage_updates_hp_bar_and_globals() -> void:
	var g: Node = globals()
	var base_root: Node2D = add_child_autofree(_base_scene.instantiate()) as Node2D
	var base_body: StaticBody2D = base_root.get_node("StaticBody2D") as StaticBody2D
	var bar: TextureProgressBar = base_body.get_node("HealthBar/tower_health_bar") as TextureProgressBar
	var died_sig: Dictionary = watch_signal(g, "player_died")

	assert_almost_eq(base_body.hp, 500.0, 0.001, "base starts at 500 HP")
	assert_almost_eq(bar.value, 500.0, 0.001, "health bar starts at 500")

	base_body.take_damage(150.0)
	assert_almost_eq(base_body.hp, 350.0, 0.001, "base HP should decrease to 350")
	assert_almost_eq(g.player_hp, 350.0, 0.001, "Globals.player_hp should mirror base HP")
	assert_almost_eq(bar.value, 350.0, 0.001, "health bar should update to 350")
	assert_eq(died_sig["count"], 0, "player_died should not emit while base survives")

	base_body.take_damage(999.0)
	assert_almost_eq(base_body.hp, 0.0, 0.001, "base HP must clamp at 0")
	assert_almost_eq(g.player_hp, 0.0, 0.001, "Globals.player_hp must clamp at 0")
	assert_almost_eq(bar.value, 0.0, 0.001, "health bar must update to 0")
	assert_eq(died_sig["count"], 1, "player_died must emit when base reaches 0 HP")


func test_tower_factory_costs_and_selection_signal() -> void:
	var tf: Node = tower_factory()
	var g: Node = globals()

	assert_eq(tf.get_tower_cost(tf.towerType.dzialko), 50, "dzialko cost should be 50")
	assert_eq(tf.get_tower_cost(tf.towerType.grabber), 75, "grabber cost should be 75")
	assert_eq(tf.get_tower_cost(tf.towerType.walec), 100, "walec cost should be 100")
	assert_eq(tf.get_tower_cost(tf.towerType.fister), 120, "fister cost should be 120")

	g.selected_tower.emit(tf.towerType.fister)
	assert_eq(tf.selected_tower_type, tf.towerType.fister, "selected_tower signal should update selected_tower_type")

	g.selected_tower.emit(tf.towerType.dzialko)
	assert_eq(tf.selected_tower_type, tf.towerType.dzialko, "selected_tower signal should switch to dzialko")
