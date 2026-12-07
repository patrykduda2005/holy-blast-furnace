extends SceneTree
## Automatyczny test akceptacyjny (UAT) interfejsu - scenariusz US1 -> US2 -> US3.
##
## Uruchomienie (z katalogu projektu):
##   godot --headless --path . -s tests/test_uat_ui.gd
## Kod wyjscia: 0 = wszystkie asercje zaliczone, 1 = co najmniej jedna nie przeszla.
##
## Test nie wymaga zadnego dodatku (GUT itp.) - to samodzielny skrypt SceneTree.
## Autoloady (Globals, TowerFactory) pobieramy przez get_node(), bo skrypt
## uruchamiany przez -s jest kompilowany zanim silnik zarejestruje ich nazwy.

const MENU_PATH: String = "res://Menu/Menu.tscn"
const LEVEL_PATH: String = "res://lvl_singleplayer/lvl_1/lvl_1.tscn"
const END_SCREEN_PATH: String = "res://UI/EndScreen.tscn"
const MAX_WAIT_FRAMES: int = 600

var _passed: int = 0
var _failed: int = 0


func _initialize() -> void:
	_run_uat()


func _run_uat() -> void:
	var globals: Node = root.get_node("Globals")
	var tower_factory: Node = root.get_node("TowerFactory")

	# --- US1: start gry z menu glownego ---------------------------------------
	_section("US1: start gry z menu glownego")
	var menu: Control = (load(MENU_PATH) as PackedScene).instantiate()
	root.add_child(menu)
	current_scene = menu
	await process_frame

	var singleplayer_btn: Button = menu.get_node("Main menu layout/VBoxContainer/Singleplayer")
	var level_btn: Button = menu.get_node("Singleplayer layout/GridContainer/lvl_1")
	var level_list: Control = menu.get_node("Singleplayer layout")
	_check(not level_list.visible, "lista poziomow jest ukryta przed klikniecie 'Singleplayer'")

	singleplayer_btn.pressed.emit()
	_check(level_list.visible, "klik 'Singleplayer' pokazuje liste poziomow")

	level_btn.pressed.emit()
	var level_loaded: bool = await _wait_for_scene(LEVEL_PATH)
	_check(level_loaded, "klik przycisku lvl_1 laduje scene %s" % LEVEL_PATH)
	if not level_loaded:
		_finish()
		return

	var level: Node = current_scene
	var hud: CanvasLayer = level.get_node_or_null("HUD")
	_check(hud != null, "scena poziomu zawiera wezel HUD")
	if hud == null:
		_finish()
		return
	var hp_label: Label = hud.get_node("HpLabel")
	var hp_bar: ProgressBar = hud.get_node("HpBar")
	_check(globals.menu_on == false, "po starcie poziomu Globals.menu_on == false")

	# --- US2: akcja w grze i aktualizacja HUD ----------------------------------
	_section("US2: akcja w grze i aktualizacja HUD")
	_check(hp_label.text == "HP Pieca: 500 / 500", "HUD startowo: '%s'" % hp_label.text)
	_check(is_equal_approx(hp_bar.value, 500.0), "pasek HP startowo = 500 (jest %s)" % hp_bar.value)

	var towers: Node = level.get_node("Towers")
	var towers_before: int = towers.get_child_count()
	tower_factory.spawnTower(Vector2(300, 200))
	await process_frame
	await process_frame
	_check(towers.get_child_count() == towers_before + 1, "postawienie wiezyczki zwieksza liczbe wiezyczek (%d -> %d)" % [towers_before, towers.get_child_count()])

	var base: Node = level.get_node("Node2D/StaticBody2D")
	base.take_damage(100.0)
	await process_frame
	_check(hp_label.text == "HP Pieca: 400 / 500", "po 100 obrazen etykieta HUD: '%s'" % hp_label.text)
	_check(is_equal_approx(hp_bar.value, 400.0), "po 100 obrazen pasek HP = 400 (jest %s)" % hp_bar.value)
	_check(is_equal_approx(globals.player_hp, 400.0), "Globals.player_hp == 400")

	# --- US3: ekran koncowy po zniszczeniu pieca -----------------------------
	_section("US3: ekran koncowy po zniszczeniu pieca")
	base.take_damage(1000.0) # HP jest przycinane do 0
	_check(is_equal_approx(globals.player_hp, 0.0), "HP pieca spadlo do 0")
	var end_loaded: bool = await _wait_for_scene(END_SCREEN_PATH)
	_check(end_loaded, "HP = 0 przenosi do %s" % END_SCREEN_PATH)
	if not end_loaded:
		_finish()
		return

	var end_screen: Control = current_scene
	var message: Label = end_screen.get_node("CenterContainer/VBoxContainer/MessageLabel")
	var restart_btn: Button = end_screen.get_node("CenterContainer/VBoxContainer/RestartButton")
	var back_btn: Button = end_screen.get_node("CenterContainer/VBoxContainer/BackToMenuButton")
	_check(message.text.contains("PRZEGRANA"), "komunikat porazki: '%s'" % message.text)
	_check(restart_btn.visible and back_btn.visible, "widoczne przyciski restartu i powrotu do menu")

	# Restart: nowy poziom z pelnym HP pieca
	restart_btn.pressed.emit()
	var restarted: bool = await _wait_for_scene(LEVEL_PATH)
	_check(restarted, "przycisk restartu wraca do %s" % LEVEL_PATH)
	if restarted:
		await process_frame
		var new_label: Label = current_scene.get_node("HUD/HpLabel")
		_check(new_label.text == "HP Pieca: 500 / 500", "po restarcie HUD: '%s'" % new_label.text)

		# Powrot do menu: ponowna porazka, potem przycisk menu
		current_scene.get_node("Node2D/StaticBody2D").take_damage(1000.0)
		var end_again: bool = await _wait_for_scene(END_SCREEN_PATH)
		_check(end_again, "ponowna porazka znow pokazuje EndScreen")
		if end_again:
			current_scene.get_node("CenterContainer/VBoxContainer/BackToMenuButton").pressed.emit()
			_check(await _wait_for_scene(MENU_PATH), "przycisk powrotu wraca do menu glownego")

	_finish()


func _wait_for_scene(path: String) -> bool:
	for i in MAX_WAIT_FRAMES:
		await process_frame
		if current_scene != null and current_scene.scene_file_path == path:
			await process_frame # pozwol wezlom wykonac _ready()
			return true
	return false


func _section(title: String) -> void:
	print("\n== %s ==" % title)


func _check(condition: bool, description: String) -> void:
	if condition:
		_passed += 1
		print("  [PASS] ", description)
	else:
		_failed += 1
		print("  [FAIL] ", description)


func _finish() -> void:
	print("\nWYNIK UAT UI: %d zaliczonych, %d niezaliczonych" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)
