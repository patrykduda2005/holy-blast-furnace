extends Node

# --- KONFIGURACJA TESTU 1 (STRESS: WROGOWIE + WIEŻE) ---
@export_group("Test 1 - Stress")
@export var stress_tower_count: int = 15
@export var stress_spawn_interval: float = 1.0
@export var stress_enemies_per_batch: int = 10
@export var stress_max_enemies: int = 500
@export var stress_stop_below_fps: float = 15.0

# --- KONFIGURACJA TESTU 2 (SKALOWALNOŚĆ: BFS + JSON + TILEMAP) ---
@export_group("Test 2 - Skalowalność")
@export var scalability_iterations: int = 20

# --- KONFIGURACJA TESTU 3 (SQLITE: WOLUMEN I PRZEPUSTOWOŚĆ) ---
@export_group("Test 3 - SQLite")
@export var sqlite_batch_counts: Array[int] = [10, 50, 100]
@export var sqlite_map_size: Vector2i = Vector2i(50, 50)
@export var cleanup_test_maps_after_sqlite: bool = true

# --- KONFIGURACJA TESTU 4 (SOAK: WYTRZYMAŁOŚCIOWY / WYCIEKI) ---
@export_group("Test 4 - Soak")
@export var soak_duration_sec: float = 120.0
@export var soak_tower_count: int = 12
@export var soak_spawn_interval: float = 0.25
@export var soak_log_interval: float = 2.0

const MAPS_DB_PATH: String = "user://maps.db"
const SCALABILITY_SIZES: Array[Vector2i] = [
	Vector2i(16, 10),
	Vector2i(32, 32),
	Vector2i(50, 50),
	Vector2i(100, 100),
]

enum ActiveTest { NONE, STRESS_1, SCALABILITY_2, SQLITE_3, SOAK_4 }

var _active_test: ActiveTest = ActiveTest.NONE
var _sqlite_manager: Variant = null
var _csv_file: FileAccess = null
var _active_csv_path: String = ""

var _elapsed: float = 0.0
var _tick_timer: float = 0.0
var _log_timer: float = 0.0
var _spawned_total: int = 0

var _enemy_path: Path2D = null
var _towers_node: Node2D = null
var _wave_manager: Node = null
var _base_node: Node = null
var _map_tilemap: TileMapLayer = null
var _initial_towers: Array[Node] = []

var _hud_layer: CanvasLayer = null
var _hud_label: Label = null


func _ready() -> void:
	var parent_node: Node = get_parent()
	_enemy_path = parent_node.get_node_or_null("EnemyPath") as Path2D
	_towers_node = parent_node.get_node_or_null("Towers") as Node2D
	_wave_manager = parent_node.get_node_or_null("WaveManager")
	_map_tilemap = parent_node.get_node_or_null("TileMapLayer") as TileMapLayer
	_base_node = _find_base_node(parent_node)

	# Zapamiętaj oryginalne wieżyczki z lvl_1, żeby przy resecie usuwać tylko testowe
	if _towers_node != null:
		for child: Node in _towers_node.get_children():
			_initial_towers.append(child)

	# Wycisz domyślny WaveManager (włącznie z jego 3-sekundowym await w _ready)
	_disable_default_wave_manager()

	# Upewnij się, że fabryki mają referencje przy starcie z F6
	Globals.menu_on = false
	if _enemy_path != null:
		EnemyFactory.enemyPath = _enemy_path
	if _towers_node != null:
		TowerFactory.towersNode = _towers_node

	# Jedna instancja SQLite_manager podpięta do drzewa (0 osieroconych węzłów)
	var sqlite_script: Script = preload("res://Database/SQLite_manager.gd") as Script
	_sqlite_manager = sqlite_script.new()
	if _sqlite_manager is Node:
		add_child(_sqlite_manager as Node)

	_build_hud()
	_update_hud("Gotowy. Wciśnij klawisz 1–4, aby rozpocząć test.")
	print("[PERF] Suite gotowy. Klawisze: [1] Stress, [2] Skalowalność, [3] SQLite, [4] Soak, [0] Stop/Reset")


func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey):
		return
	var key_event: InputEventKey = event as InputEventKey
	if not key_event.pressed or key_event.echo:
		return

	match key_event.keycode:
		KEY_1, KEY_KP_1:
			_start_test_1_stress()
		KEY_2, KEY_KP_2:
			_start_test_2_scalability()
		KEY_3, KEY_KP_3:
			_start_test_3_sqlite()
		KEY_4, KEY_KP_4:
			_start_test_4_soak()
		KEY_0, KEY_KP_0:
			_stop_active_test("Zatrzymano ręcznie [0].")
			_cleanup_gameplay()


func _process(delta: float) -> void:
	if _active_test == ActiveTest.STRESS_1:
		#_keep_base_alive()
		_step_test_1_stress(delta)
	elif _active_test == ActiveTest.SOAK_4:
		#_keep_base_alive()
		_step_test_4_soak(delta)


# ==============================================================================
# TEST 1: FALA WROGÓW I OSTRZAŁ WIEŻYCZEK (LOAD / STRESS)
# ==============================================================================
func _start_test_1_stress() -> void:
	_stop_active_test("")
	_cleanup_gameplay()
	
	if _base_node != null:
		_base_node.set("invincible", true)

	if _enemy_path == null:
		_update_hud("BŁĄD: Nie znaleziono węzła EnemyPath w scenie!")
		return

	_active_test = ActiveTest.STRESS_1
	_elapsed = 0.0
	_tick_timer = 0.0
	_spawned_total = 0

	_spawn_towers_along_path(stress_tower_count)

	_active_csv_path = "user://perf_test1_stress.csv"
	if not _open_csv(_active_csv_path, "time_sec,spawned_total,active_enemies,towers,fps,process_ms,physics_ms,ram_mb,nodes,orphan_nodes,physics_bodies,collision_pairs"):
		_active_test = ActiveTest.NONE
		return

	print("[TEST 1] Start (wieże=%d, +%d wrogów co %.1fs) -> %s" % [
		stress_tower_count, stress_enemies_per_batch, stress_spawn_interval, ProjectSettings.globalize_path(_active_csv_path)
	])
	_update_hud("TEST 1 (Stress) w toku...")


func _step_test_1_stress(delta: float) -> void:
	_elapsed += delta
	_tick_timer += delta
	if _tick_timer < stress_spawn_interval:
		return
	_tick_timer = 0.0

	for i: int in range(stress_enemies_per_batch):
		if _spawned_total >= stress_max_enemies:
			break
		EnemyFactory.spawnBasicEnemy()
		_spawned_total += 1

	var active_enemies: int = EnemyFactory.enemies.size()
	var tower_count: int = _towers_node.get_child_count() if _towers_node != null else 0
	var fps: float = Performance.get_monitor(Performance.TIME_FPS)
	var process_ms: float = Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
	var physics_ms: float = Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0
	var ram_mb: float = Performance.get_monitor(Performance.MEMORY_STATIC) / (1024.0 * 1024.0)
	var nodes: int = int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))
	var orphans: int = int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	var bodies: int = int(Performance.get_monitor(Performance.PHYSICS_2D_ACTIVE_OBJECTS))
	var pairs: int = int(Performance.get_monitor(Performance.PHYSICS_2D_COLLISION_PAIRS))

	var row: String = "%.1f,%d,%d,%d,%.1f,%.2f,%.2f,%.2f,%d,%d,%d,%d" % [
		_elapsed, _spawned_total, active_enemies, tower_count,
		fps, process_ms, physics_ms, ram_mb, nodes, orphans, bodies, pairs
	]
	_write_csv_row(row)
	_update_hud("TEST 1 | t=%.0fs | wrogowie=%d (aktywni=%d) | FPS=%.1f | proc=%.2fms | RAM=%.1fMB | orphans=%d" % [
		_elapsed, _spawned_total, active_enemies, fps, process_ms, ram_mb, orphans
	])

	if _spawned_total >= stress_max_enemies or (_elapsed > 3.0 and fps < stress_stop_below_fps):
		_stop_active_test("TEST 1 zakończony! CSV: " + ProjectSettings.globalize_path(_active_csv_path))


# ==============================================================================
# TEST 2: SKALOWALNOŚĆ KREATORA MAP I BFS (VOLUME / SCALABILITY)
# ==============================================================================
func _start_test_2_scalability() -> void:
	_stop_active_test("")
	_cleanup_gameplay()
	_active_test = ActiveTest.SCALABILITY_2

	_active_csv_path = "user://perf_test2_scalability.csv"
	if not _open_csv(_active_csv_path, "size,tiles,path_len,is_valid,bfs_avg_ms,redraw_avg_ms,json_save_avg_ms,json_load_avg_ms,json_bytes"):
		_active_test = ActiveTest.NONE
		return

	# Tymczasowa ukryta warstwa do benchmarku przerysowywania bez niszczenia mapy lvl_1
	var temp_layer: TileMapLayer = null
	if _map_tilemap != null and _map_tilemap.tile_set != null:
		temp_layer = TileMapLayer.new()
		temp_layer.visible = false
		temp_layer.tile_set = _map_tilemap.tile_set
		add_child(temp_layer)

	print("[TEST 2] Start skalowalności MapData + BFS + JSON + TileMapLayer...")

	for sz: Vector2i in SCALABILITY_SIZES:
		if _active_test != ActiveTest.SCALABILITY_2:
			break

		_update_hud("TEST 2 | Mierzenie mapy %dx%d (%d pól)..." % [sz.x, sz.y, sz.x * sz.y])
		await get_tree().process_frame

		var data: MapData = _build_zigzag_map(sz.x, sz.y)

		var last_status: Dictionary = {}
		var t0: int = Time.get_ticks_usec()
		for i: int in range(scalability_iterations):
			last_status = data.validate()
		var bfs_ms: float = (Time.get_ticks_usec() - t0) / 1000.0 / float(scalability_iterations)

		var redraw_ms: float = 0.0
		if temp_layer != null:
			var redraw_iters: int = mini(scalability_iterations, 10)
			t0 = Time.get_ticks_usec()
			for i: int in range(redraw_iters):
				_benchmark_redraw(temp_layer, data)
			redraw_ms = (Time.get_ticks_usec() - t0) / 1000.0 / float(redraw_iters)

		var json_str: String = ""
		t0 = Time.get_ticks_usec()
		for i: int in range(scalability_iterations):
			json_str = data.to_json_string()
		var json_save_ms: float = (Time.get_ticks_usec() - t0) / 1000.0 / float(scalability_iterations)

		t0 = Time.get_ticks_usec()
		for i: int in range(scalability_iterations):
			MapData.from_json_string(json_str)
		var json_load_ms: float = (Time.get_ticks_usec() - t0) / 1000.0 / float(scalability_iterations)

		var row: String = "%dx%d,%d,%d,%s,%.3f,%.3f,%.3f,%.3f,%d" % [
			sz.x, sz.y, sz.x * sz.y, data.computed_path.size(),
			str(last_status.get("is_valid", false)),
			bfs_ms, redraw_ms, json_save_ms, json_load_ms,
			json_str.to_utf8_buffer().size()
		]
		_write_csv_row(row)

	if temp_layer != null:
		temp_layer.queue_free()

	if _active_test == ActiveTest.SCALABILITY_2:
		_stop_active_test("TEST 2 zakończony! CSV: " + ProjectSettings.globalize_path(_active_csv_path))


# ==============================================================================
# TEST 3: PRZEPUSTOWOŚĆ ZAPISU I ODCZYTU SQLITE (LOAD / VOLUME)
# ==============================================================================
func _start_test_3_sqlite() -> void:
	_stop_active_test("")
	_cleanup_gameplay()
	_active_test = ActiveTest.SQLITE_3

	_active_csv_path = "user://perf_test3_sqlite.csv"
	if not _open_csv(_active_csv_path, "batch_maps,map_size,save_total_ms,save_avg_ms,load_total_ms,load_avg_ms,list_names_ms,db_size_kb"):
		_active_test = ActiveTest.NONE
		return

	print("[TEST 3] Start benchmarku SQLite (mapa %dx%d)..." % [sqlite_map_size.x, sqlite_map_size.y])
	var sample_map: MapData = _build_zigzag_map(sqlite_map_size.x, sqlite_map_size.y)
	sample_map.validate()

	for batch_count: int in sqlite_batch_counts:
		if _active_test != ActiveTest.SQLITE_3:
			break

		_update_hud("TEST 3 | SQLite: zapis/odczyt serii %d map..." % batch_count)
		await get_tree().process_frame

		var names: Array[String] = []
		for i: int in range(batch_count):
			names.append("_perf_sql_%d_%d" % [batch_count, i])

		var t0: int = Time.get_ticks_usec()
		for map_name: String in names:
			_sqlite_manager.save_map(map_name, sample_map)
		var save_total_ms: float = (Time.get_ticks_usec() - t0) / 1000.0

		t0 = Time.get_ticks_usec()
		for map_name: String in names:
			_sqlite_manager.load_map(map_name)
		var load_total_ms: float = (Time.get_ticks_usec() - t0) / 1000.0

		t0 = Time.get_ticks_usec()
		_sqlite_manager.get_all_map_names()
		var list_ms: float = (Time.get_ticks_usec() - t0) / 1000.0

		var db_kb: float = _get_file_size_kb(MAPS_DB_PATH)
		var row: String = "%d,%dx%d,%.2f,%.3f,%.2f,%.3f,%.3f,%.2f" % [
			batch_count, sqlite_map_size.x, sqlite_map_size.y,
			save_total_ms, save_total_ms / float(batch_count),
			load_total_ms, load_total_ms / float(batch_count),
			list_ms, db_kb
		]
		_write_csv_row(row)

	if cleanup_test_maps_after_sqlite:
		_cleanup_perf_maps_in_db()

	if _active_test == ActiveTest.SQLITE_3:
		_stop_active_test("TEST 3 zakończony! CSV: " + ProjectSettings.globalize_path(_active_csv_path))


# ==============================================================================
# TEST 4: TEST WYTRZYMAŁOŚCIOWY — WYCIEKI PAMIĘCI (SOAK / ENDURANCE)
# ==============================================================================
func _start_test_4_soak() -> void:
	_stop_active_test("")
	_cleanup_gameplay()

	if _base_node != null:
		_base_node.set("invincible", true)

	if _enemy_path == null:
		_update_hud("BŁĄD: Nie znaleziono węzła EnemyPath w scenie!")
		return

	_active_test = ActiveTest.SOAK_4
	_elapsed = 0.0
	_tick_timer = 0.0
	_log_timer = 0.0
	_spawned_total = 0

	_spawn_towers_along_path(soak_tower_count)

	_active_csv_path = "user://perf_test4_soak.csv"
	if not _open_csv(_active_csv_path, "time_sec,spawned_total,active_enemies,fps,ram_mb,objects,nodes,orphan_nodes"):
		_active_test = ActiveTest.NONE
		return

	print("[TEST 4] Start testu wytrzymałościowego (czas=%.0fs, co %.2fs wróg) -> %s" % [
		soak_duration_sec, soak_spawn_interval, ProjectSettings.globalize_path(_active_csv_path)
	])
	_update_hud("TEST 4 (Soak) w toku...")


func _step_test_4_soak(delta: float) -> void:
	_elapsed += delta
	_tick_timer += delta
	_log_timer += delta

	if _tick_timer >= soak_spawn_interval:
		_tick_timer = 0.0
		EnemyFactory.spawnBasicEnemy()
		_spawned_total += 1

	if _log_timer >= soak_log_interval:
		_log_timer = 0.0
		var active_enemies: int = EnemyFactory.enemies.size()
		var fps: float = Performance.get_monitor(Performance.TIME_FPS)
		var ram_mb: float = Performance.get_monitor(Performance.MEMORY_STATIC) / (1024.0 * 1024.0)
		var objects: int = int(Performance.get_monitor(Performance.OBJECT_COUNT))
		var nodes: int = int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))
		var orphans: int = int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))

		var row: String = "%.1f,%d,%d,%.1f,%.2f,%d,%d,%d" % [
			_elapsed, _spawned_total, active_enemies, fps, ram_mb, objects, nodes, orphans
		]
		_write_csv_row(row)
		_update_hud("TEST 4 (Soak) | %.0f/%.0fs | spawn=%d (akt=%d) | RAM=%.1fMB | nodes=%d | orphans=%d" % [
			_elapsed, soak_duration_sec, _spawned_total, active_enemies, ram_mb, nodes, orphans
		])

	if _elapsed >= soak_duration_sec:
		_cleanup_gameplay()
		var final_ram: float = Performance.get_monitor(Performance.MEMORY_STATIC) / (1024.0 * 1024.0)
		var final_objects: int = int(Performance.get_monitor(Performance.OBJECT_COUNT))
		var final_nodes: int = int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))
		var final_orphans: int = int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
		_write_csv_row("AFTER_CLEANUP,%d,0,%.1f,%.2f,%d,%d,%d" % [
			_spawned_total, Performance.get_monitor(Performance.TIME_FPS),
			final_ram, final_objects, final_nodes, final_orphans
		])
		_stop_active_test("TEST 4 zakończony! Po czyszczeniu: RAM=%.1fMB, orphans=%d" % [final_ram, final_orphans])


# ==============================================================================
# POMOCNICZE
# ==============================================================================
func _spawn_towers_along_path(count: int) -> void:
	if _enemy_path == null or _enemy_path.curve == null or _towers_node == null:
		return
	var curve: Curve2D = _enemy_path.curve
	var length: float = curve.get_baked_length()
	if length <= 0.0:
		return

	for i: int in range(count):
		var t: float = lerpf(0.12, 0.88, float(i) / float(maxi(count - 1, 1)))
		var local_pt: Vector2 = curve.sample_baked(t * length)
		var global_pt: Vector2 = _enemy_path.to_global(local_pt)
		var offset_y: float = -72.0 if i % 2 == 0 else 72.0
		var tower_local_pos: Vector2 = _towers_node.to_local(global_pt + Vector2(0.0, offset_y))
		TowerFactory.spawnTower(tower_local_pos)


func _cleanup_gameplay() -> void:
	# Usuń najpierw testowe wieżyczki, żeby nie szukały usuwanych wrogów
	if _towers_node != null:
		for child: Node in _towers_node.get_children():
			if not (child in _initial_towers):
				child.free()

	# Zresetuj wrogów i od razu przywróć EnemyFactory.enemyPath (reset() je zeruje!)
	var saved_path: Path2D = _enemy_path
	EnemyFactory.reset()
	EnemyFactory.enemyPath = saved_path

	if _base_node != null:
		_base_node.set("invincible", false)
		_base_node.set("hp", _base_node.get("max_hp"))


func _disable_default_wave_manager() -> void:
	if _wave_manager == null:
		return
	var cfg: Variant = _wave_manager.get("waves_config")
	if cfg is Dictionary:
		(cfg as Dictionary).clear()
	_wave_manager.set("enemies_left_to_spawn", 0)
	var timer_node: Variant = _wave_manager.get("spawn_timer")
	if timer_node is Timer:
		(timer_node as Timer).stop()


func _find_base_node(root: Node) -> Node:
	for node: Node in root.find_children("*", "", true, false):
		if node.has_method("take_damage"):
			return node
	return null

#
#func _keep_base_alive() -> void:
	#if _base_node == null:
		#return
	#var cur_hp: float = float(_base_node.get("hp"))
	#var max_hp: float = float(_base_node.get("max_hp"))
	#if cur_hp < max_hp:
		#_base_node.set("hp", max_hp)


func _build_zigzag_map(w: int, h: int) -> MapData:
	var data := MapData.new()
	data.init_empty(w, h)
	var row_index: int = 0
	for y: int in range(0, h, 2):
		for x: int in range(w):
			data.set_tile(Vector2i(x, y), MapData.TileType.PATH0)
		if y + 1 < h:
			var connector_x: int = w - 1 if row_index % 2 == 0 else 0
			data.set_tile(Vector2i(connector_x, y + 1), MapData.TileType.PATH0)
		row_index += 1
	data.set_tile(Vector2i(0, 0), MapData.TileType.SPAWN)
	var last_y: int = h - 1 if (h - 1) % 2 == 0 else h - 2
	var base_x: int = w - 1 if (row_index - 1) % 2 == 0 else 0
	data.set_tile(Vector2i(base_x, last_y), MapData.TileType.BASE)
	return data


func _benchmark_redraw(layer: TileMapLayer, data: MapData) -> void:
	layer.clear()
	for pos: Variant in data.grid:
		var cell: Vector2i = pos as Vector2i
		var tile_type: int = int(data.grid[pos])
		var atlas: Vector2i = Vector2i(0, 1) if tile_type == int(MapData.TileType.PATH0) else Vector2i(0, 0)
		layer.set_cell(cell, 0, atlas)


func _cleanup_perf_maps_in_db() -> void:
	var clean_db := SQLite.new()
	clean_db.path = MAPS_DB_PATH
	if clean_db.open_db():
		clean_db.query("DELETE FROM maps WHERE name LIKE '_perf_sql_%';")
		clean_db.close_db()


func _get_file_size_kb(path: String) -> float:
	var f: FileAccess = FileAccess.open(path, FileAccess.READ)
	if f == null:
		return 0.0
	var size_kb: float = float(f.get_length()) / 1024.0
	f.close()
	return size_kb


func _open_csv(path: String, header: String) -> bool:
	_csv_file = FileAccess.open(path, FileAccess.WRITE)
	if _csv_file == null:
		push_error("[PERF] Nie można otworzyć CSV: " + path)
		return false
	_csv_file.store_line(header)
	_csv_file.flush()
	print(header)
	return true


func _write_csv_row(row: String) -> void:
	if _csv_file != null:
		_csv_file.store_line(row)
		_csv_file.flush()
	print(row)


func _stop_active_test(msg: String) -> void:
	_active_test = ActiveTest.NONE
	if _csv_file != null:
		_csv_file.close()
		_csv_file = null
	if not msg.is_empty():
		print("[PERF] ", msg)
		_update_hud(msg)


func _build_hud() -> void:
	_hud_layer = CanvasLayer.new()
	_hud_layer.layer = 100
	add_child(_hud_layer)

	var panel := PanelContainer.new()
	panel.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	panel.offset_left = -460
	panel.offset_top = 12
	panel.offset_right = -12
	panel.offset_bottom = 135
	_hud_layer.add_child(panel)

	_hud_label = Label.new()
	_hud_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_hud_label.add_theme_font_size_override("font_size", 14)
	panel.add_child(_hud_label)


func _update_hud(status: String) -> void:
	if _hud_label == null:
		return
	_hud_label.text = "[1] Stress  [2] Skalowalność  [3] SQLite  [4] Soak  [0] Stop\n" + status


func _exit_tree() -> void:
	_stop_active_test("")
