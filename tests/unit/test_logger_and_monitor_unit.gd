extends "res://tests/test_suite.gd"

var _saved_recent_logs: Array[Dictionary] = []
var _saved_low_fps_streak: int = 0
var _saved_last_fps_alert: int = -999999
var _saved_last_mem_alert: int = -999999


func before_each() -> void:
	var logger: Node = game_logger()
	var mon: Node = monitor_manager()
	_saved_recent_logs = logger.recent_logs.duplicate()
	_saved_low_fps_streak = mon._low_fps_streak
	_saved_last_fps_alert = mon._last_fps_alert_msec
	_saved_last_mem_alert = mon._last_mem_alert_msec

	mon._low_fps_streak = 0
	mon._last_fps_alert_msec = -999999
	mon._last_mem_alert_msec = -999999


func after_each() -> void:
	var logger: Node = game_logger()
	var mon: Node = monitor_manager()
	logger.recent_logs = _saved_recent_logs
	mon._low_fps_streak = _saved_low_fps_streak
	mon._last_fps_alert_msec = _saved_last_fps_alert
	mon._last_mem_alert_msec = _saved_last_mem_alert


func test_game_logger_records_entries_and_caps_buffer_size() -> void:
	var logger: Node = game_logger()
	logger.recent_logs.clear()
	var log_sig: Dictionary = watch_signal(logger, "log_added")
	var alert_sig: Dictionary = watch_signal(logger, "alert_triggered")

	logger.info("UnitTest", "hello world")
	assert_eq(log_sig["count"], 1, "info should emit log_added")
	assert_eq(alert_sig["count"], 0, "info must NOT trigger alert_triggered")
	assert_eq(logger.recent_logs.size(), 1, "recent_logs should hold 1 entry")
	assert_eq(logger.recent_logs[0]["level_name"], "INFO", "entry level_name should be INFO")
	assert_eq(logger.recent_logs[0]["module"], "UnitTest", "entry module should match")
	assert_eq(logger.recent_logs[0]["message"], "hello world", "entry message should match")

	# Exceed MAX_RECENT_ENTRIES (50)
	for i: int in range(60):
		logger.debug("UnitTest", "msg_%d" % i)

	assert_eq(logger.recent_logs.size(), logger.MAX_RECENT_ENTRIES, "recent_logs must cap at MAX_RECENT_ENTRIES")
	assert_eq(logger.recent_logs.back()["message"], "msg_59", "newest entry should remain at end of ring buffer")


func test_game_logger_triggers_alert_only_for_error_and_critical() -> void:
	var logger: Node = game_logger()
	var alert_sig: Dictionary = watch_signal(logger, "alert_triggered")

	logger.debug("UnitTest", "debug msg")
	logger.info("UnitTest", "info msg")
	assert_eq(alert_sig["count"], 0, "debug and info must not trigger alert")

	logger.error("UnitTest", "err msg")
	assert_eq(alert_sig["count"], 1, "error must trigger alert_triggered")
	assert_eq(alert_sig["calls"][0], ["ERROR", "UnitTest", "err msg"], "error alert payload should match")

	logger.critical("UnitTest", "crit msg")
	assert_eq(alert_sig["count"], 2, "critical must trigger alert_triggered")
	assert_eq(alert_sig["calls"][1], ["CRITICAL", "UnitTest", "crit msg"], "critical alert payload should match")


func test_monitor_manager_low_fps_streak_cooldown_and_reset() -> void:
	var mon: Node = monitor_manager()
	var alert_sig: Dictionary = watch_signal(mon, "alert_raised")

	# Two low-FPS ticks below threshold (3 required) -> no alert yet
	mon._evaluate_alerts(30.0, 100.0)
	mon._evaluate_alerts(45.0, 100.0)
	assert_eq(alert_sig["count"], 0, "should not alert before LOW_FPS_SECONDS_TO_ALERT streak")

	# Healthy FPS resets streak
	mon._evaluate_alerts(60.0, 100.0)
	assert_eq(mon._low_fps_streak, 0, "FPS >= 60 must reset low-FPS streak")

	# Three consecutive low-FPS samples raise Performance Alert
	mon._evaluate_alerts(40.0, 100.0)
	mon._evaluate_alerts(40.0, 100.0)
	mon._evaluate_alerts(40.0, 100.0)
	assert_eq(alert_sig["count"], 1, "3 consecutive low-FPS ticks should raise alert")
	assert_eq(alert_sig["calls"][0][0], "WARN", "FPS alert severity should be WARN")
	assert_eq(alert_sig["calls"][0][1], "Performance Alert", "FPS alert title should match")

	# Immediate 4th low-FPS tick suppressed by cooldown
	mon._evaluate_alerts(40.0, 100.0)
	assert_eq(alert_sig["count"], 1, "cooldown must suppress duplicate FPS alert")


func test_monitor_manager_memory_alert_and_logger_forwarding() -> void:
	var mon: Node = monitor_manager()
	var logger: Node = game_logger()
	var alert_sig: Dictionary = watch_signal(mon, "alert_raised")

	# Memory below threshold -> no alert
	mon._evaluate_alerts(60.0, 256.0)
	assert_eq(alert_sig["count"], 0, "memory under threshold must not alert")

	# Memory above 512 MB -> Memory Alert
	mon._evaluate_alerts(60.0, 600.0)
	assert_eq(alert_sig["count"], 1, "memory above threshold should raise Memory Alert")
	assert_eq(alert_sig["calls"][0][1], "Memory Alert", "alert title should be Memory Alert")

	# Cooldown prevents duplicate memory alert
	mon._evaluate_alerts(60.0, 650.0)
	assert_eq(alert_sig["count"], 1, "cooldown must suppress duplicate memory alert")

	# GameLogger ERROR forwards through MonitorManager.alert_raised
	logger.error("MonitorUnit", "forwarded failure")
	assert_eq(alert_sig["count"], 2, "MonitorManager should forward GameLogger error alerts")
	assert_eq(alert_sig["calls"][1], ["ERROR", "ERROR (MonitorUnit)", "forwarded failure"], "forwarded alert payload should match")
