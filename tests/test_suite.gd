extends Node

var suite_name: String = ""
var current_test_name: String = ""
var passed_assertions: int = 0
var failed_assertions: int = 0
var failures: Array[String] = []

var _tracked_nodes: Array[Node] = []
var _tracked_connections: Array[Dictionary] = []


func before_all() -> void:
	pass


func after_all() -> void:
	pass


func before_each() -> void:
	pass


func after_each() -> void:
	pass


# --- Autoload helpers (safe in headless -s execution) ---

func globals() -> Node:
	return get_tree().root.get_node("Globals")


func enemy_factory() -> Node:
	return get_tree().root.get_node("EnemyFactory")


func tower_factory() -> Node:
	return get_tree().root.get_node("TowerFactory")


func bullet_factory() -> Node:
	return get_tree().root.get_node("BulletFactory")


func sqlite_manager() -> Node:
	return get_tree().root.get_node("SqLiteManager")


func game_logger() -> Node:
	return get_tree().root.get_node("GameLogger")


func monitor_manager() -> Node:
	return get_tree().root.get_node("MonitorManager")


func monitor_overlay() -> Node:
	return get_tree().root.get_node("MonitorOverlay")


# --- Lifecycle & state helpers ---

func add_child_autofree(node: Node, parent: Node = null) -> Node:
	if parent == null:
		add_child(node)
	else:
		parent.add_child(node)
	_tracked_nodes.append(node)
	return node


func watch_signal(target: Object, signal_name: String) -> Dictionary:
	var record: Dictionary = {
		"count": 0,
		"calls": [],
	}
	var callback: Callable = func(
		a: Variant = null,
		b: Variant = null,
		c: Variant = null,
		d: Variant = null
	) -> void:
		record["count"] = int(record["count"]) + 1
		var args: Array = [a, b, c, d]
		record["calls"].append(args)

	# Connect with dynamic arg count matching the signal signature
	var arg_count: int = _get_signal_arg_count(target, signal_name)
	var cb: Callable
	match arg_count:
		0:
			cb = func() -> void:
				record["count"] = int(record["count"]) + 1
				record["calls"].append([])
		1:
			cb = func(a: Variant) -> void:
				record["count"] = int(record["count"]) + 1
				record["calls"].append([a])
		2:
			cb = func(a: Variant, b: Variant) -> void:
				record["count"] = int(record["count"]) + 1
				record["calls"].append([a, b])
		3:
			cb = func(a: Variant, b: Variant, c: Variant) -> void:
				record["count"] = int(record["count"]) + 1
				record["calls"].append([a, b, c])
		_:
			cb = callback

	target.connect(signal_name, cb)
	_tracked_connections.append({
		"target": target,
		"signal_name": signal_name,
		"callable": cb,
	})
	return record


func _get_signal_arg_count(target: Object, signal_name: String) -> int:
	for sig: Dictionary in target.get_signal_list():
		if str(sig.get("name", "")) == signal_name:
			var args: Array = sig.get("args", [])
			return args.size()
	return 0


func reset_game_state() -> void:
	var ef: Node = enemy_factory()
	if ef != null and ef.has_method("reset"):
		ef.reset()

	var tf: Node = tower_factory()
	if tf != null:
		tf.towersNode = null
		tf.selected_tower_type = tf.towerType.grabber

	var g: Node = globals()
	if g != null:
		g.menu_on = false
		g.player_hp = 500.0
		g.max_player_hp = 500.0
		g.money = 200
		g.current_custom_map_name = ""

	get_tree().paused = false
	Engine.time_scale = 1.0


func cleanup_after_test() -> void:
	for conn: Dictionary in _tracked_connections:
		var target: Variant = conn["target"]
		if is_instance_valid(target):
			var sig_name: String = str(conn["signal_name"])
			var cb: Callable = conn["callable"]
			if target.is_connected(sig_name, cb):
				target.disconnect(sig_name, cb)
	_tracked_connections.clear()

	# Free tracked nodes in reverse order
	for i: int in range(_tracked_nodes.size() - 1, -1, -1):
		var node: Node = _tracked_nodes[i]
		if is_instance_valid(node):
			if node.get_parent() != null:
				node.get_parent().remove_child(node)
			node.free()
	_tracked_nodes.clear()


func wait_frames(count: int = 1) -> void:
	for _i: int in range(count):
		await get_tree().process_frame


func wait_physics_frames(count: int = 1) -> void:
	for _i: int in range(count):
		await get_tree().physics_frame


# --- Assertions ---

func _record(condition: bool, message: String) -> void:
	if condition:
		passed_assertions += 1
	else:
		failed_assertions += 1
		var detail: String = "%s::%s -> %s" % [suite_name, current_test_name, message]
		failures.append(detail)
		printerr("    [FAIL] %s" % detail)


func assert_true(condition: bool, message: String = "Expected true") -> void:
	_record(condition, "%s (got false)" % message)


func assert_false(condition: bool, message: String = "Expected false") -> void:
	_record(not condition, "%s (got true)" % message)


func assert_eq(actual: Variant, expected: Variant, message: String = "") -> void:
	var ok: bool = actual == expected
	var desc: String = message if not message.is_empty() else "Expected equality"
	_record(ok, "%s (expected=%s, actual=%s)" % [desc, str(expected), str(actual)])


func assert_ne(actual: Variant, unexpected: Variant, message: String = "") -> void:
	var ok: bool = actual != unexpected
	var desc: String = message if not message.is_empty() else "Expected inequality"
	_record(ok, "%s (did not expect %s)" % [desc, str(unexpected)])


func assert_almost_eq(actual: float, expected: float, epsilon: float = 0.001, message: String = "") -> void:
	var ok: bool = absf(actual - expected) <= epsilon
	var desc: String = message if not message.is_empty() else "Expected approximate equality"
	_record(ok, "%s (expected=%s +/- %s, actual=%s)" % [desc, str(expected), str(epsilon), str(actual)])


func assert_gt(actual: Variant, threshold: Variant, message: String = "") -> void:
	var ok: bool = actual > threshold
	var desc: String = message if not message.is_empty() else "Expected greater than"
	_record(ok, "%s (expected > %s, actual=%s)" % [desc, str(threshold), str(actual)])


func assert_lt(actual: Variant, threshold: Variant, message: String = "") -> void:
	var ok: bool = actual < threshold
	var desc: String = message if not message.is_empty() else "Expected less than"
	_record(ok, "%s (expected < %s, actual=%s)" % [desc, str(threshold), str(actual)])


func assert_null(value: Variant, message: String = "") -> void:
	var ok: bool = value == null
	var desc: String = message if not message.is_empty() else "Expected null"
	_record(ok, "%s (actual=%s)" % [desc, str(value)])


func assert_not_null(value: Variant, message: String = "") -> void:
	var ok: bool = value != null
	var desc: String = message if not message.is_empty() else "Expected non-null"
	_record(ok, "%s (got null)" % desc)
