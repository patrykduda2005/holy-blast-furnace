extends SceneTree
## Automatyczny test akceptacyjny (UAT) interfejsu:
## logowanie -> start poziomu -> akcja w grze i HUD -> ekran porażki -> restart -> menu.
##
## Uruchomienie (z katalogu projektu, po jednorazowym imporcie zasobów):
##   godot --headless --path . -s tests/test_uat_ui.gd
## Kod wyjścia: 0 = wszystkie asercje zaliczone, 1 = co najmniej jedna nie przeszła.
##
## Konto testowe powstaje w user://test_uat_ui/, nie w prawdziwej bazie gracza.
## Autoloady pobieramy przez get_node(), bo skrypt uruchamiany przez -s jest
## kompilowany zanim silnik zarejestruje ich nazwy.

const DIR: String = "user://test_uat_ui"
const MENU_PATH: String = "res://Menu/Menu.tscn"
const LEVEL_PATH: String = "res://lvl_singleplayer/lvl_1/lvl_1.tscn"
const DEFEAT_BUTTONS: String = "CenterContainer/PanelContainer/MarginContainer/VBoxContainer/ButtonsBox/"
const MAX_WAIT_FRAMES: int = 600
const TIMEOUT_SEC: float = 60.0

var _passed: int = 0
var _failed: int = 0


func _init() -> void:
	DirAccess.make_dir_recursive_absolute(DIR)
	_wipe_dir()
	Engine.set_meta(&"hbf_database_dir", DIR)


func _initialize() -> void:
	_run_uat.call_deferred()


func _run_uat() -> void:
	create_timer(TIMEOUT_SEC).timeout.connect(func() -> void:
		printerr("TIMEOUT: test nie zakonczyl sie w %d s" % int(TIMEOUT_SEC))
		quit(1))
	await process_frame

	var globals: Node = root.get_node("Globals")
	var tower_factory: Node = root.get_node("TowerFactory")

	_section("Menu glowne i logowanie")
	var menu: Control = (load(MENU_PATH) as PackedScene).instantiate()
	root.add_child(menu)
	current_scene = menu
	await process_frame

	var login_page: Control = menu.get_node("LoginPage")
	login_page.username_input.text = "uat_user"
	login_page.password_input.text = "uat_password"
	login_page.login_button.pressed.emit() # pierwsze klikniecie zaklada konto
	login_page.login_button.pressed.emit()
	_check(globals.loginned_user == "uat_user", "nowe konto pozwala sie zalogowac")
	_check(not login_page.visible, "ekran logowania znika po zalogowaniu")

	_section("US1: start gry z menu glownego")
	var singleplayer_btn: Button = menu.get_node("Main menu layout/VBoxContainer/Singleplayer")
	var level_btn: Button = menu.get_node("Singleplayer layout/GridContainer/lvl_1")
	var level_list: Control = menu.get_node("Singleplayer layout")
	_check(not level_list.visible, "lista poziomow jest ukryta przed kliknieciem 'Singleplayer'")
	singleplayer_btn.pressed.emit()
	_check(level_list.visible, "klik 'Singleplayer' pokazuje liste poziomow")

	level_btn.pressed.emit()
	var level_loaded: bool = await _wait_for_scene(LEVEL_PATH)
	_check(level_loaded, "klik przycisku lvl_1 laduje scene %s" % LEVEL_PATH)
	if not level_loaded:
		_finish()
		return

	var level: Node = current_scene
	var game_ui: Control = level.get_node("HUD/Game_UI")
	var hp_label: Label = game_ui.get_node("HPLabel")
	_check(globals.menu_on == false, "po starcie poziomu Globals.menu_on == false")

	_section("US1: akcja w grze i aktualizacja HUD")
	_check(hp_label.text == "Furnace HP: 500 / 500", "HUD startowo: '%s'" % hp_label.text)

	var towers: Node = level.get_node("Towers")
	var towers_before: int = towers.get_child_count()
	var money_before: int = globals.money
	tower_factory.spawnTower(Vector2(300, 200))
	await process_frame
	await process_frame
	_check(towers.get_child_count() == towers_before + 1, "postawienie wiezyczki zwieksza liczbe wiezyczek")
	_check(globals.money < money_before, "wiezyczka kosztuje (%d -> %d)" % [money_before, globals.money])

	var base: Node = level.get_node("Node2D/StaticBody2D")
	base.take_damage(100.0)
	await process_frame
	_check(hp_label.text == "Furnace HP: 400 / 500", "po 100 obrazen etykieta HUD: '%s'" % hp_label.text)
	_check(is_equal_approx(globals.player_hp, 400.0), "Globals.player_hp == 400")

	_section("US1: ekran porazki po zniszczeniu pieca")
	base.take_damage(1000.0) # HP jest przycinane do 0
	await process_frame
	var defeat: Control = game_ui.get_node("DefeatScreen")
	_check(defeat.visible and paused, "HP = 0 pokazuje ekran porazki i pauzuje gre")
	_check(defeat.summary_label.text.contains("destroyed"), "komunikat porazki: '%s'" % defeat.summary_label.text)

	defeat.get_node(DEFEAT_BUTTONS + "RetryButton").pressed.emit()
	var restarted: bool = await _wait_for_new_scene(LEVEL_PATH, level)
	_check(restarted and not paused, "przycisk restartu laduje poziom od nowa")
	if not restarted:
		_finish()
		return

	var new_label: Label = current_scene.get_node("HUD/Game_UI/HPLabel")
	_check(new_label.text == "Furnace HP: 500 / 500", "po restarcie HUD: '%s'" % new_label.text)

	current_scene.get_node("Node2D/StaticBody2D").take_damage(1000.0)
	await process_frame
	current_scene.get_node("HUD/Game_UI/DefeatScreen/" + DEFEAT_BUTTONS + "ExitMenuButton").pressed.emit()
	_check(await _wait_for_scene(MENU_PATH), "przycisk wyjscia wraca do menu glownego")

	_finish()


func _wait_for_scene(path: String) -> bool:
	for i in MAX_WAIT_FRAMES:
		await process_frame
		if current_scene != null and current_scene.scene_file_path == path:
			await process_frame # pozwol wezlom wykonac _ready()
			return true
	return false


func _wait_for_new_scene(path: String, old_scene: Node) -> bool:
	var old_id: int = old_scene.get_instance_id()
	for i in MAX_WAIT_FRAMES:
		await process_frame
		if current_scene != null and current_scene.get_instance_id() != old_id and current_scene.scene_file_path == path:
			await process_frame
			return true
	return false


func _wipe_dir() -> void:
	for file_name: String in DirAccess.get_files_at(DIR):
		DirAccess.remove_absolute(DIR.path_join(file_name))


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
	_wipe_dir()
	DirAccess.remove_absolute(DIR)
	print("\nWYNIK UAT UI: %d zaliczonych, %d niezaliczonych" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)
