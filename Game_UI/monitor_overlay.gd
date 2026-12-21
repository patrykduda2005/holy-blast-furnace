extends CanvasLayer

@onready var alert_banner: PanelContainer = $AlertBanner
@onready var alert_label: Label = $AlertBanner/MarginContainer/AlertLabel

@onready var debug_panel: PanelContainer = $DebugPanel
@onready var metrics_label: Label = $DebugPanel/MarginContainer/VBoxContainer/MetricsLabel
@onready var logs_text: RichTextLabel = $DebugPanel/MarginContainer/VBoxContainer/LogsText
@onready var open_logs_button: Button = $DebugPanel/MarginContainer/VBoxContainer/ButtonsRow/OpenLogsButton
@onready var test_alert_button: Button = $DebugPanel/MarginContainer/VBoxContainer/ButtonsRow/TestAlertButton

var _alert_timer: Timer


func _ready() -> void:
	layer = 100
	process_mode = Node.PROCESS_MODE_ALWAYS
	_apply_clean_style()

	alert_banner.visible = false
	debug_panel.visible = false

	_alert_timer = Timer.new()
	_alert_timer.wait_time = 4.0
	_alert_timer.one_shot = true
	_alert_timer.timeout.connect(_on_alert_timeout)
	add_child(_alert_timer)

	open_logs_button.pressed.connect(_on_open_logs_pressed)
	test_alert_button.pressed.connect(_on_test_alert_pressed)

	MonitorManager.metrics_updated.connect(_on_metrics_updated)
	MonitorManager.alert_raised.connect(_on_alert_raised)
	GameLogger.log_added.connect(_on_log_added)

	if not MonitorManager.last_metrics.is_empty():
		_on_metrics_updated(MonitorManager.last_metrics)
	_refresh_logs()


func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_F3:
		debug_panel.visible = not debug_panel.visible
		if debug_panel.visible:
			_refresh_logs()


func _on_metrics_updated(metrics: Dictionary) -> void:
	var fps: float = float(metrics.get("fps", 0.0))
	var frame_ms: float = float(metrics.get("frame_ms", 0.0))
	var mem_mb: float = float(metrics.get("memory_mb", 0.0))
	var enemies: int = int(metrics.get("enemies", 0))
	var towers: int = int(metrics.get("towers", 0))
	var nodes: int = int(metrics.get("nodes", 0))

	var sla_status: String = "OK" if fps >= MonitorManager.MIN_FPS_THRESHOLD else "LOW!"
	metrics_label.text = (
		"FPS: %.0f (%s)  |  Frame: %.2f ms\n"
		+ "Static RAM: %.1f MB  |  Nodes: %d\n"
		+ "Active Enemies: %d  |  Towers: %d"
	) % [fps, sla_status, frame_ms, mem_mb, nodes, enemies, towers]


func _on_log_added(_entry: Dictionary) -> void:
	if debug_panel.visible:
		_refresh_logs()


func _refresh_logs() -> void:
	logs_text.clear()
	var total: int = GameLogger.recent_logs.size()
	var start_idx: int = maxi(0, total - 15)
	for i: int in range(start_idx, total):
		var entry: Dictionary = GameLogger.recent_logs[i]
		var level_name: String = str(entry.get("level_name", "INFO"))
		var line: String = str(entry.get("formatted", ""))

		var color: Color = Color.WHITE
		match level_name:
			"DEBUG":
				color = Color(0.7, 0.7, 0.7)
			"WARN":
				color = Color(1.0, 0.85, 0.3)
			"ERROR", "CRITICAL":
				color = Color(1.0, 0.4, 0.4)

		logs_text.push_color(color)
		logs_text.add_text(line + "\n")
		logs_text.pop()


func _on_alert_raised(severity: String, title: String, message: String) -> void:
	alert_label.text = "%s: %s" % [title, message]

	var style := StyleBoxFlat.new()
	style.set_corner_radius_all(8)
	style.set_border_width_all(2)
	if severity == "ERROR" or severity == "CRITICAL":
		style.bg_color = Color(0.28, 0.06, 0.06, 0.94)
		style.border_color = Color(0.95, 0.3, 0.3, 1.0)
	else:
		style.bg_color = Color(0.26, 0.2, 0.04, 0.94)
		style.border_color = Color(0.95, 0.78, 0.2, 1.0)

	alert_banner.add_theme_stylebox_override("panel", style)
	alert_banner.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP, Control.PRESET_MODE_MINSIZE, 16)
	alert_banner.visible = true
	_alert_timer.start()


func _apply_clean_style() -> void:
	var clean_theme := Theme.new()
	debug_panel.theme = clean_theme
	alert_banner.theme = clean_theme

	var panel_style := StyleBoxFlat.new()
	panel_style.bg_color = Color(0.08, 0.09, 0.11, 0.9)
	panel_style.border_color = Color(0.35, 0.4, 0.48, 0.9)
	panel_style.set_border_width_all(1)
	panel_style.set_corner_radius_all(6)
	debug_panel.add_theme_stylebox_override("panel", panel_style)

	alert_banner.custom_minimum_size = Vector2(560, 0)
	alert_banner.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP, Control.PRESET_MODE_MINSIZE, 16)
	alert_label.add_theme_font_size_override("font_size", 16)
	metrics_label.add_theme_font_size_override("font_size", 14)
	logs_text.add_theme_font_size_override("normal_font_size", 13)


func _on_alert_timeout() -> void:
	alert_banner.visible = false


func _on_open_logs_pressed() -> void:
	OS.shell_open(ProjectSettings.globalize_path(GameLogger.LOG_DIR))


func _on_test_alert_pressed() -> void:
	GameLogger.error("Test", "Simulated error to verify alerting system")
