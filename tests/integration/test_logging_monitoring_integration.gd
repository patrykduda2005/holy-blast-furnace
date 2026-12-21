extends "res://tests/test_suite.gd"

var _lvl1_scene: PackedScene = preload("res://lvl_singleplayer/lvl_1/lvl_1.tscn")


func before_each() -> void:
	reset_game_state()
	globals().timer.paused = true
	var overlay: CanvasLayer = monitor_overlay()
	overlay.alert_banner.visible = false
	overlay.debug_panel.visible = false


func after_each() -> void:
	globals().timer.paused = false
	var overlay: CanvasLayer = monitor_overlay()
	overlay.alert_banner.visible = false
	overlay.debug_panel.visible = false
	reset_game_state()


func test_error_log_propagates_through_monitor_manager_to_overlay_banner() -> void:
	var logger: Node = game_logger()
	var overlay: CanvasLayer = monitor_overlay()

	assert_false(overlay.alert_banner.visible, "alert banner should start hidden")

	logger.error("CombatIntegration", "Simulated turret malfunction")
	await wait_frames(1)

	assert_true(overlay.alert_banner.visible, "GameLogger.error should display MonitorOverlay alert banner")
	assert_true(overlay.alert_label.text.contains("CombatIntegration"), "alert banner should include module name")
	assert_true(overlay.alert_label.text.contains("Simulated turret malfunction"), "alert banner should include error message")


func test_monitor_manager_collects_live_level_entity_metrics_into_overlay() -> void:
	var lvl: Node2D = add_child_autofree(_lvl1_scene.instantiate()) as Node2D
	await wait_frames(2)

	var ef: Node = enemy_factory()
	var tf: Node = tower_factory()
	var mon: Node = monitor_manager()
	var overlay: CanvasLayer = monitor_overlay()

	var initial_towers: int = lvl.get_node("Towers").get_child_count()
	ef.spawnBasicEnemy()
	ef.spawnBasicEnemy()
	tf.spawnTower(Vector2(260, 260))
	await wait_frames(2)

	mon._collect_metrics()
	await wait_frames(1)

	assert_eq(mon.last_metrics["enemies"], 2, "MonitorManager should report 2 active enemies")
	assert_eq(mon.last_metrics["towers"], initial_towers + 1, "MonitorManager should report updated tower count")
	assert_true(overlay.metrics_label.text.contains("Active Enemies: 2"), "overlay label should display active enemy count")
	assert_true(overlay.metrics_label.text.contains("Towers: %d" % (initial_towers + 1)), "overlay label should display tower count")
