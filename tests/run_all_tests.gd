extends SceneTree
## Headless test runner for unit and integration tests (no external plugins required).
##
## Usage (from project root):
##   godot --headless --path . -s tests/run_all_tests.gd
##   godot --headless --path . -s tests/run_all_tests.gd -- --unit
##   godot --headless --path . -s tests/run_all_tests.gd -- --integration
##   godot --headless --path . -s tests/run_all_tests.gd -- --filter=map_data

const UNIT_DIR: String = "res://tests/unit"
const INTEGRATION_DIR: String = "res://tests/integration"


func _initialize() -> void:
	_run_all.call_deferred()


func _run_all() -> void:
	await process_frame

	var user_args: PackedStringArray = OS.get_cmdline_user_args()
	var run_unit: bool = true
	var run_integration: bool = true
	var filter_text: String = ""

	if user_args.has("--unit") and not user_args.has("--integration"):
		run_integration = false
	elif user_args.has("--integration") and not user_args.has("--unit"):
		run_unit = false

	for arg: String in user_args:
		if arg.begins_with("--filter="):
			filter_text = arg.trim_prefix("--filter=").to_lower()

	var suite_paths: Array[String] = []
	if run_unit:
		suite_paths.append_array(_discover_tests(UNIT_DIR))
	if run_integration:
		suite_paths.append_array(_discover_tests(INTEGRATION_DIR))

	if suite_paths.is_empty():
		printerr("No test suites found.")
		quit(1)
		return

	var total_suites: int = 0
	var total_tests: int = 0
	var passed_tests: int = 0
	var failed_tests: int = 0
	var total_assertions_passed: int = 0
	var total_assertions_failed: int = 0
	var all_failures: Array[String] = []

	var start_msec: int = Time.get_ticks_msec()
	print("============================================================")
	print("  Holy Blast Furnace - Automated Test Runner")
	print("============================================================")

	for script_path: String in suite_paths:
		var script_res: Script = load(script_path) as Script
		if script_res == null:
			printerr("[ERROR] Failed to load test script: %s" % script_path)
			failed_tests += 1
			all_failures.append("Load error: %s" % script_path)
			continue

		var suite: Node = script_res.new()
		suite.suite_name = script_path.get_file().get_basename()

		var test_methods: Array[String] = _collect_test_methods(suite, filter_text)
		if test_methods.is_empty():
			suite.free()
			continue

		total_suites += 1
		root.add_child(suite)
		await process_frame

		var category: String = "UNIT" if script_path.begins_with(UNIT_DIR) else "INTEGRATION"
		print("\n[%s] %s (%d tests)" % [category, suite.suite_name, test_methods.size()])

		await suite.before_all()

		for method_name: String in test_methods:
			total_tests += 1
			suite.current_test_name = method_name
			var fails_before: int = suite.failed_assertions
			var passes_before: int = suite.passed_assertions

			await suite.before_each()
			await suite.call(method_name)
			await suite.after_each()
			suite.cleanup_after_test()
			await process_frame

			var new_fails: int = suite.failed_assertions - fails_before
			var new_passes: int = suite.passed_assertions - passes_before
			if new_fails == 0:
				passed_tests += 1
				print("  [PASS] %s (%d assertions)" % [method_name, new_passes])
			else:
				failed_tests += 1
				print("  [FAIL] %s (%d passed, %d failed)" % [method_name, new_passes, new_fails])

		await suite.after_all()
		suite.cleanup_after_test()

		total_assertions_passed += suite.passed_assertions
		total_assertions_failed += suite.failed_assertions
		all_failures.append_array(suite.failures)

		root.remove_child(suite)
		suite.free()
		await process_frame

	var elapsed_ms: int = Time.get_ticks_msec() - start_msec
	print("\n============================================================")
	print("  SUMMARY (%d ms)" % elapsed_ms)
	print("  Suites:     %d" % total_suites)
	print("  Tests:      %d passed, %d failed (total %d)" % [passed_tests, failed_tests, total_tests])
	print("  Assertions: %d passed, %d failed" % [total_assertions_passed, total_assertions_failed])
	if not all_failures.is_empty():
		print("\n  FAILURES:")
		for failure: String in all_failures:
			print("    - %s" % failure)
	print("============================================================")

	quit(0 if failed_tests == 0 and total_assertions_failed == 0 and total_tests > 0 else 1)


func _discover_tests(dir_path: String) -> Array[String]:
	var results: Array[String] = []
	var dir: DirAccess = DirAccess.open(dir_path)
	if dir == null:
		return results

	dir.list_dir_begin()
	var file_name: String = dir.get_next()
	while not file_name.is_empty():
		if not dir.current_is_dir() and file_name.begins_with("test_") and file_name.ends_with(".gd"):
			results.append(dir_path.path_join(file_name))
		file_name = dir.get_next()
	dir.list_dir_end()
	results.sort()
	return results


func _collect_test_methods(suite: Object, filter_text: String) -> Array[String]:
	var methods: Array[String] = []
	for info: Dictionary in suite.get_method_list():
		var name: String = str(info.get("name", ""))
		if not name.begins_with("test_"):
			continue
		if not filter_text.is_empty():
			var full_name: String = ("%s::%s" % [suite.suite_name, name]).to_lower()
			if not full_name.contains(filter_text):
				continue
		methods.append(name)
	return methods
