extends Node

# Progi z Konstytucji (REQ-NF1)
const MIN_FPS_THRESHOLD: float = 60.0
const LOW_FPS_SECONDS_TO_ALERT: int = 3
const MAX_MEMORY_MB_THRESHOLD: float = 512.0
const ALERT_COOLDOWN_SECONDS: float = 10.0

signal metrics_updated(metrics: Dictionary)
signal alert_raised(severity: String, title: String, message: String)

var last_metrics: Dictionary = {}
var _sample_timer: Timer
var _low_fps_streak: int = 0
var _last_fps_alert_msec: int = -999999
var _last_mem_alert_msec: int = -999999


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	GameLogger.alert_triggered.connect(_on_logger_alert)

	_sample_timer = Timer.new()
	_sample_timer.wait_time = 1.0
	_sample_timer.one_shot = false
	_sample_timer.autostart = true
	_sample_timer.timeout.connect(_collect_metrics)
	add_child(_sample_timer)


func _collect_metrics() -> void:
	var fps: float = Performance.get_monitor(Performance.TIME_FPS)
	var frame_ms: float = Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
	var mem_mb: float = Performance.get_monitor(Performance.MEMORY_STATIC) / (1024.0 * 1024.0)
	var enemies_count: int = EnemyFactory.enemies.size()
	var towers_count: int = 0
	if is_instance_valid(TowerFactory.towersNode):
		towers_count = TowerFactory.towersNode.get_child_count()

	last_metrics = {
		"fps": fps,
		"frame_ms": frame_ms,
		"memory_mb": mem_mb,
		"enemies": enemies_count,
		"towers": towers_count,
		"nodes": int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)),
	}
	metrics_updated.emit(last_metrics)

	_evaluate_alerts(fps, mem_mb)


func _evaluate_alerts(fps: float, mem_mb: float) -> void:
	var now_msec: int = Time.get_ticks_msec()

	# Alert 1: Spadek FPS poniżej SLA z REQ-NF1 (60 FPS)
	if fps > 0.0 and fps < MIN_FPS_THRESHOLD:
		_low_fps_streak += 1
		if _low_fps_streak >= LOW_FPS_SECONDS_TO_ALERT and (now_msec - _last_fps_alert_msec) > int(ALERT_COOLDOWN_SECONDS * 1000):
			_last_fps_alert_msec = now_msec
			var msg: String = "FPS dropped to %.0f (threshold: %.0f FPS)" % [fps, MIN_FPS_THRESHOLD]
			GameLogger.warn("Monitor", msg)
			alert_raised.emit("WARN", "Performance Alert", msg)
	else:
		_low_fps_streak = 0

	# Alert 2: Wysokie zużycie pamięci
	if mem_mb > MAX_MEMORY_MB_THRESHOLD and (now_msec - _last_mem_alert_msec) > int(ALERT_COOLDOWN_SECONDS * 1000):
		_last_mem_alert_msec = now_msec
		var msg: String = "High static memory usage: %.1f MB" % mem_mb
		GameLogger.warn("Monitor", msg)
		alert_raised.emit("WARN", "Memory Alert", msg)


func _on_logger_alert(level_name: String, module: String, message: String) -> void:
	alert_raised.emit(level_name, "%s (%s)" % [level_name, module], message)
