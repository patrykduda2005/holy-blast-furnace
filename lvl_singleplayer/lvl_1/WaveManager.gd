extends Node

@export var starting_money: int = 200

var waves_config: Dictionary = {
	1: {"count": 5, "delay": 1.0},
	2: {"count": 10, "delay": 0.8},
	3: {"count": 15, "delay": 0.5}
}

var current_wave: int = 0
var enemies_left_to_spawn: int = 0
var spawn_timer: Timer
var wave_active: bool = false

func _ready() -> void:
	spawn_timer = Timer.new()
	spawn_timer.one_shot = false
	spawn_timer.timeout.connect(_on_spawn_timer_timeout)
	add_child(spawn_timer)
	
	Globals.set_money(starting_money)
	Globals.start_wave.connect(start_next_wave)
	EnemyFactory.enemy_removed.connect(_on_enemy_removed)
	
	Globals.wave_changed.emit(0, waves_config.size())
	Globals.wave_state_changed.emit(false)
	
	#await get_tree().create_timer(3.0).timeout
	#start_next_wave()

func start_next_wave() -> void:
	if wave_active:
		return
	
	var next_wave: int = current_wave + 1
	if not waves_config.has(next_wave):
		GameLogger.info("WaveManager", "All waves have already been beaten")
		return
	
	current_wave = next_wave
	wave_active = true
	var wave_data = waves_config[current_wave]
	enemies_left_to_spawn = wave_data["count"]
	spawn_timer.wait_time = wave_data["delay"]
	
	Globals.wave_changed.emit(current_wave, waves_config.size())
	Globals.wave_state_changed.emit(true)
	spawn_timer.start()
	GameLogger.info("WaveManager", "Wave %d / %d started (%d enemies)" % [current_wave, waves_config.size(), enemies_left_to_spawn])

func _on_spawn_timer_timeout() -> void:
	if enemies_left_to_spawn > 0:
		EnemyFactory.spawnBasicEnemy()
		enemies_left_to_spawn -= 1
	else:
		spawn_timer.stop()
		#await get_tree().create_timer(10.0).timeout
		#start_next_wave()
		_check_wave_cleared()

func _on_enemy_removed(_remaining_count: int) -> void:
	if wave_active and enemies_left_to_spawn == 0:
		_check_wave_cleared()

func _check_wave_cleared() -> void:
	if not wave_active or enemies_left_to_spawn > 0:
		return
	if not EnemyFactory.enemies.is_empty():
		return
	
	wave_active = false
	Globals.wave_state_changed.emit(false)
	GameLogger.info("WaveManager", "Wave %d ended - BREAK!" % current_wave)
	if Globals.player_hp <= 0.0:
		return
	if current_wave >= waves_config.size():
		GameLogger.info("WaveManager", "All waves cleared - VICTORY!")
		Globals.all_waves_cleared.emit()
