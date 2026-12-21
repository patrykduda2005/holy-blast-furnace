extends "res://tests/test_suite.gd"

var _lvl1_scene: PackedScene = preload("res://lvl_singleplayer/lvl_1/lvl_1.tscn")
var _escape_menu_scene: PackedScene = preload("res://Menu/escape_menu.tscn")


func before_each() -> void:
	reset_game_state()
	globals().timer.paused = true


func after_each() -> void:
	globals().timer.paused = false
	reset_game_state()


func _spawn_and_clear_active_wave(wave_manager: Node) -> void:
	var ef: Node = enemy_factory()
	# Stop real timer and drive deterministic spawn ticks
	wave_manager.spawn_timer.stop()
	while wave_manager.enemies_left_to_spawn > 0:
		wave_manager._on_spawn_timer_timeout()
	# One final timeout stops spawning and runs completion check
	wave_manager._on_spawn_timer_timeout()
	await wait_frames(2)

	# Eliminate all enemies in the wave
	var active_enemies: Array = ef.enemies.duplicate()
	for enemy: Variant in active_enemies:
		if is_instance_valid(enemy):
			enemy.die()
	await wait_frames(2)


func test_wave_start_progression_and_ui_button_states() -> void:
	var lvl: Node2D = add_child_autofree(_lvl1_scene.instantiate()) as Node2D
	await wait_frames(2)

	var wave_manager: Node = lvl.get_node("WaveManager")
	var ui: Control = lvl.get_node("HUD/Game_UI") as Control
	var wave_label: Label = ui.get_node("VBoxContainer/WaveLabel") as Label
	var start_btn: Button = ui.get_node("StartWaveButton") as Button
	var victory_screen: Control = ui.get_node("VictoryScreen") as Control

	assert_eq(wave_label.text, "Wave: 0 / 3", "initial wave label should be 0 / 3")
	assert_false(start_btn.disabled, "start wave button should be enabled before wave 1")

	# Start Wave 1 via HUD button
	start_btn.pressed.emit()
	assert_true(wave_manager.wave_active, "wave 1 should become active")
	assert_eq(wave_manager.current_wave, 1, "current_wave should be 1")
	assert_eq(wave_label.text, "Wave: 1 / 3", "wave label should update to 1 / 3")
	assert_true(start_btn.disabled, "start button must disable while wave is active")
	assert_eq(start_btn.text, "Wave in progress...", "start button text should indicate active wave")

	# Duplicate start while active must be ignored
	wave_manager.start_next_wave()
	assert_eq(wave_manager.current_wave, 1, "duplicate start_next_wave while active must be ignored")

	# Complete Wave 1 -> break phase
	await _spawn_and_clear_active_wave(wave_manager)
	assert_false(wave_manager.wave_active, "wave 1 should finish once all enemies are cleared")
	assert_false(start_btn.disabled, "start button should re-enable between waves")
	assert_eq(start_btn.text, "Next wave", "start button should prompt Next wave")
	assert_false(victory_screen.visible, "victory screen must stay hidden after wave 1")


func test_clearing_final_wave_triggers_victory_screen_and_pauses_game() -> void:
	var lvl: Node2D = add_child_autofree(_lvl1_scene.instantiate()) as Node2D
	await wait_frames(2)

	var g: Node = globals()
	var wave_manager: Node = lvl.get_node("WaveManager")
	var ui: Control = lvl.get_node("HUD/Game_UI") as Control
	var start_btn: Button = ui.get_node("StartWaveButton") as Button
	var victory_screen: Control = ui.get_node("VictoryScreen") as Control
	var victory_summary: Label = victory_screen.get_node("CenterContainer/PanelContainer/MarginContainer/VBoxContainer/SummaryLabel") as Label
	var all_cleared_sig: Dictionary = watch_signal(g, "all_waves_cleared")

	# Simplify wave counts to speed up full 3-wave progression
	wave_manager.waves_config = {
		1: {"count": 1, "delay": 1.0},
		2: {"count": 1, "delay": 1.0},
		3: {"count": 1, "delay": 1.0},
	}

	for wave_num: int in [1, 2, 3]:
		start_btn.pressed.emit()
		assert_eq(wave_manager.current_wave, wave_num, "should advance to wave %d" % wave_num)
		await _spawn_and_clear_active_wave(wave_manager)

	assert_eq(all_cleared_sig["count"], 1, "all_waves_cleared should emit after final wave")
	assert_true(victory_screen.visible, "VictoryScreen should become visible")
	assert_true(get_tree().paused, "game tree should pause on victory")
	assert_true(g.menu_on, "Globals.menu_on should be true on victory")
	assert_true(start_btn.disabled, "start wave button must remain disabled after victory")
	assert_eq(start_btn.text, "You've won!", "start wave button text should show victory")
	assert_true(victory_summary.text.contains("Furnace HP: 500 / 500"), "victory summary should include remaining HP")
	assert_true(victory_summary.text.contains("Money: 275"), "victory summary should include earned money (200 + 3*25)")


func test_destroying_base_triggers_defeat_screen_and_blocks_victory() -> void:
	var lvl: Node2D = add_child_autofree(_lvl1_scene.instantiate()) as Node2D
	await wait_frames(2)

	var g: Node = globals()
	var base_body: StaticBody2D = lvl.get_node("Node2D/StaticBody2D") as StaticBody2D
	var ui: Control = lvl.get_node("HUD/Game_UI") as Control
	var hp_label: Label = ui.get_node("HPLabel") as Label
	var start_btn: Button = ui.get_node("StartWaveButton") as Button
	var defeat_screen: Control = ui.get_node("DefeatScreen") as Control
	var victory_screen: Control = ui.get_node("VictoryScreen") as Control
	var defeat_summary: Label = defeat_screen.get_node("CenterContainer/PanelContainer/MarginContainer/VBoxContainer/SummaryLabel") as Label

	# Start Wave 1 so wave reached is 1 / 3
	start_btn.pressed.emit()
	lvl.get_node("WaveManager").spawn_timer.stop()

	# Destroy the Blast Furnace
	base_body.take_damage(500.0)
	await wait_frames(1)

	assert_eq(hp_label.text, "Furnace HP: 0 / 500 - DESTROYED!", "HUD should show destroyed message")
	assert_true(defeat_screen.visible, "DefeatScreen should become visible")
	assert_true(get_tree().paused, "game tree should pause on defeat")
	assert_true(g.menu_on, "Globals.menu_on should be true on defeat")
	assert_true(defeat_summary.text.contains("Wave reached: 1 / 3"), "defeat summary should report wave reached")

	# Emitting all_waves_cleared after defeat must NOT open VictoryScreen
	g.all_waves_cleared.emit()
	assert_false(victory_screen.visible, "VictoryScreen must not show after defeat")


func test_escape_menu_pause_and_resume_flow() -> void:
	var g: Node = globals()
	var esc_menu: Control = add_child_autofree(_escape_menu_scene.instantiate()) as Control
	esc_menu.hide()
	g.menu_on = false
	Engine.time_scale = 1.0

	var resume_btn: Button = esc_menu.get_node("MarginContainer/VBoxContainer/Resume") as Button

	# Open pause menu
	esc_menu._escapeMenu()
	assert_true(esc_menu.visible, "EscapeMenu should show when paused")
	assert_true(g.menu_on, "Globals.menu_on should become true on pause")
	assert_almost_eq(Engine.time_scale, 0.0, 0.001, "Engine.time_scale should drop to 0 on pause")

	# Resume via button
	resume_btn.pressed.emit()
	assert_false(esc_menu.visible, "EscapeMenu should hide on Resume")
	assert_false(g.menu_on, "Globals.menu_on should return to false on Resume")
	assert_almost_eq(Engine.time_scale, 1.0, 0.001, "Engine.time_scale should return to 1 on Resume")
