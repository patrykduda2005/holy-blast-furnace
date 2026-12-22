extends SceneTree
## Automatyczny test odporności: obsługa błędów i odtwarzanie po awarii.
##
## Uruchomienie (z katalogu projektu, po jednorazowym imporcie zasobów):
##   godot --headless --path . -s tests/test_error_recovery.gd
## Kod wyjścia: 0 = wszystkie asercje zaliczone, 1 = co najmniej jedna nie przeszła.
##
## Test pracuje wyłącznie w user://test_error_recovery/ - katalog jest ustawiany w _init(),
## zanim autoload SqLiteManager otworzy jakąkolwiek bazę. Komunikaty ERROR w konsoli są
## oczekiwane: test celowo psuje pliki i sprawdza reakcję gry.

const DIR: String = "user://test_error_recovery"
const SETTINGS_DB: String = DIR + "/settings.db"
const MAPS_DB: String = DIR + "/general_database.db"
const REAL_FILES: Array[String] = [
	"user://settings.db", "user://settings.db.bak", "user://settings.db.corrupt",
	"user://general_database.db", "user://general_database.db.bak", "user://general_database.db.corrupt",
]
const MENU_PATH: String = "res://Menu/Menu.tscn"
const CREATOR_PATH: String = "res://Map_creator/map_creator.tscn"
const BROKEN_SCENE: String = DIR + "/broken_level.tscn"
const TIMEOUT_SEC: float = 90.0
const MAX_WAIT_FRAMES: int = 600

var _passed: int = 0
var _failed: int = 0
var _db: Node
var _dialog: GDScript
var _loader: GDScript
var _real_before: Dictionary = {}


func _init() -> void:
	DirAccess.make_dir_recursive_absolute(DIR)
	_wipe_dir()
	_real_before = _fingerprint_real_files()
	Engine.set_meta(&"hbf_database_dir", DIR)


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	# Skrypt przerwany błędem nie wywoła quit() - bez tego test zawisłby na zawsze.
	create_timer(TIMEOUT_SEC).timeout.connect(func() -> void:
		printerr("TIMEOUT: test nie zakonczyl sie w %d s" % int(TIMEOUT_SEC))
		quit(1))
	await process_frame

	_db = root.get_node("SqLiteManager")
	_dialog = load("res://utils/error_dialog.gd")
	_loader = load("res://utils/safe_scene_loader.gd")

	_test_isolation()
	await _test_empty_map_name()
	_test_missing_keys()
	_test_corrupted_json()
	_test_corrupted_map_row()
	_test_backup_and_restore_maps()
	_test_backup_and_restore_settings()
	_test_open_failures()
	await _test_safe_scene_loading()

	_section("Prawdziwe bazy uzytkownika")
	_check(_fingerprint_real_files() == _real_before, "pliki user://settings.db i general_database.db (+.bak) nietkniete")

	_dialog.close()
	await process_frame
	_wipe_dir()
	DirAccess.remove_absolute(DIR)
	print("\nWYNIK ODPORNOSCI: %d zaliczonych, %d niezaliczonych" % [_passed, _failed])
	quit(0 if _failed == 0 and _passed > 0 else 1)


# --- Scenariusze -------------------------------------------------------------

func _test_isolation() -> void:
	_section("Izolacja testu")
	_check(_db.db_path == SETTINGS_DB and _db.maps_db_path == MAPS_DB and _db.users_db_path == MAPS_DB,
			"SqLiteManager uzywa tylko plikow w %s" % DIR)
	_check(FileAccess.file_exists(SETTINGS_DB) and FileAccess.file_exists(MAPS_DB), "bazy testowe utworzone przy starcie")


func _test_empty_map_name() -> void:
	_section("Pusta nazwa mapy")
	_fresh_databases()
	var map: MapData = _build_map(6, 4)

	_check(map.validate_for_save("")["error"] == ERR_INVALID_PARAMETER, "validate_for_save('') -> ERR_INVALID_PARAMETER")
	_check(not _db.save_map("", map), "save_map('') zwraca false")
	_check(_db.last_error == ERR_INVALID_PARAMETER, "last_error = ERR_INVALID_PARAMETER")
	_check(_dialog.current_text().contains("Map name cannot be empty"), "uzytkownik dostaje komunikat w AcceptDialog")
	_check(not _db.save_map("   ", map), "nazwa z samych spacji odrzucona")
	_check(_db.get_all_map_names().is_empty(), "nic nie zostalo zapisane")

	var broken := MapData.new()
	broken.size = Vector2i(5, 5)
	_check(not _db.save_map("bez_siatki", broken) and _db.last_error == ERR_INVALID_DATA,
			"niekompletna siatka odrzucona przed zapisem (ERR_INVALID_DATA)")

	# Przycisk "Zapisz" w edytorze: bezpieczna nazwa zastepcza, bez nadpisywania.
	var creator: Node = (load(CREATOR_PATH) as PackedScene).instantiate()
	root.add_child(creator)
	await process_frame
	creator.map_data = _build_map(6, 4)
	_dialog.close()
	creator._on_save_pressed("")
	_check(_db.get_all_map_names().has("Nowa_mapa"), "edytor: pusta nazwa -> zapis jako 'Nowa_mapa'")
	_check(creator.ui.project_name_input.text == "Nowa_mapa", "edytor: nazwa wpisana w pole projektu")
	_check(_dialog.current_text().contains("Nowa_mapa"), "edytor: komunikat o nazwie zastepczej")
	creator.map_data = _build_map(8, 5)
	creator._on_save_pressed("   ")
	_check(_db.load_map("Nowa_mapa").size == Vector2i(6, 4), "edytor: istniejaca 'Nowa_mapa' nie zostala nadpisana")
	_check(_db.load_map("Nowa_mapa_2").size == Vector2i(8, 5), "edytor: druga bezimienna mapa -> 'Nowa_mapa_2'")
	creator.queue_free()
	await process_frame


func _test_missing_keys() -> void:
	_section("Brakujace klucze")
	var full: Dictionary = JSON.parse_string(_build_map(6, 4).to_json_string())

	for key: String in ["width", "height", "tiles"]:
		var result: Dictionary = MapData.parse_json(_without(full, key))
		_check(result["data"] == null and result["error"] == ERR_INVALID_DATA and result["message"].contains(key),
				"brak '%s' -> null, ERR_INVALID_DATA, komunikat wskazuje klucz" % key)

	var no_name: Dictionary = MapData.parse_json(_without(full, "name"))
	_check(no_name["data"] != null and no_name["data"].map_name == MapData.DEFAULT_NAME, "brak 'name' -> nazwa domyslna")
	_check(not no_name["warnings"].is_empty(), "brak 'name' -> ostrzezenie")

	var no_markers: Dictionary = full.duplicate()
	no_markers.erase("spawn")
	no_markers.erase("base")
	no_markers.erase("path")
	var restored: MapData = MapData.from_json_string(JSON.stringify(no_markers))
	_check(restored != null and restored.spawn_pos == Vector2i(0, 1) and restored.base_pos == Vector2i(2, 1),
			"brak 'spawn'/'base' -> pozycje odtworzone z kafelkow")
	_check(restored != null and restored.computed_path.size() == 3, "brak 'path' -> sciezka przeliczona")

	_check(MapData.from_json_string("{}") == null, "pusty obiekt {} -> null")


func _test_corrupted_json() -> void:
	_section("Uszkodzony JSON w from_json_string()")
	var good: String = _build_map(6, 4).to_json_string()
	var full: Dictionary = JSON.parse_string(good)

	var broken_texts: Dictionary = {
		"pusty tekst": "",
		"smieci": "to nie jest json {{{",
		"uciety plik": good.substr(0, good.length() >> 1),
		"tablica zamiast obiektu": "[1, 2, 3]",
		"liczba zamiast obiektu": "42",
		"width jako tekst": _with(full, "width", "szesc"),
		"width ulamkowe": _with(full, "width", 6.5),
		"width = 1e9": _with(full, "width", 1e9),
		"height ujemne": _with(full, "height", -4),
		"tiles nie jest tablica": _with(full, "tiles", "xx"),
		"za krotka lista tiles": _with(full, "tiles", [0, 1, 2]),
	}
	for label: String in broken_texts:
		_check(MapData.from_json_string(broken_texts[label]) == null, "%s -> null bez crasha" % label)
	_check(MapData.parse_json("{{{")["error"] == ERR_PARSE_ERROR, "bledna skladnia -> ERR_PARSE_ERROR")

	var tiles: Array = full["tiles"].duplicate()
	tiles[0] = 999
	tiles[1] = "x"
	tiles[2] = null
	var repaired: Dictionary = MapData.parse_json(_with(full, "tiles", tiles))
	_check(repaired["data"] != null and repaired["data"].grid[Vector2i(0, 0)] == MapData.TileType.EMPTY,
			"nieznane kafelki -> EMPTY, reszta mapy ocalona")
	_check(not repaired["warnings"].is_empty(), "nieznane kafelki -> ostrzezenie")

	var bad_spawn: MapData = MapData.from_json_string(_with(full, "spawn", "tutaj"))
	_check(bad_spawn != null and bad_spawn.spawn_pos == Vector2i(0, 1), "bledny 'spawn' -> pozycja z kafelkow")


func _test_corrupted_map_row() -> void:
	_section("Uszkodzony rekord mapy w bazie")
	_fresh_databases()
	_db.save_map("Huta", _build_map(6, 4))
	_db.save_map("Inna", _build_map(5, 5)) # backup zawiera juz "Huta"
	_corrupt_row("Huta")

	var recovered: MapData = _db.load_map("Huta")
	_check(recovered != null and recovered.size == Vector2i(6, 4), "load_map odtwarza rekord z .bak")
	_check(_db.last_error == OK and _dialog.current_text().contains("restored"), "uzytkownik dowiaduje sie o odtworzeniu")
	_check(MapData.from_json_string(_raw_json(MAPS_DB, "Huta")) != null, "rekord w glownej bazie naprawiony")

	_corrupt_row("Huta")
	_db.save_map("Trzecia", _build_map(5, 5)) # zapis rotuje backup bez wczytywania "Huta"
	_check(MapData.from_json_string(_raw_json(MAPS_DB + ".bak", "Huta")) != null,
			"rotacja .bak nie zastepuje dobrej kopii uszkodzona")

	_fresh_databases()
	_db.save_map("Samotna", _build_map(6, 4)) # .bak sprzed zapisu nie zawiera tej mapy
	_corrupt_row("Samotna")
	_check(_db.load_map("Samotna") == null and _db.last_error == ERR_PARSE_ERROR,
			"brak dobrej kopii -> null + ERR_PARSE_ERROR (bez crasha)")
	_check(_dialog.current_text().contains("damaged"), "uzytkownik dostaje komunikat o uszkodzonej mapie")
	_check(_db.load_map("Nie istnieje") == null and _db.last_error == ERR_DOES_NOT_EXIST, "brak mapy -> ERR_DOES_NOT_EXIST")


func _test_backup_and_restore_maps() -> void:
	_section("Backup i odtwarzanie bazy map (general_database.db.bak)")
	var backup: String = MAPS_DB + ".bak"

	_prepare_maps_with_backup()
	_check(FileAccess.file_exists(backup), "przed zapisem powstal plik .bak")
	_check(_raw_json(backup, "Druga").is_empty() and not _raw_json(backup, "Pierwsza").is_empty(),
			".bak to stan sprzed ostatniego zapisu")

	_write_garbage(MAPS_DB)
	var loaded: MapData = _db.load_map("Pierwsza")
	_check(loaded != null and loaded.size == Vector2i(6, 4), "nadpisana smieciami -> przywrocona z .bak przy odczycie")
	_check(FileAccess.file_exists(MAPS_DB + ".corrupt"), "uszkodzony plik zachowany jako .corrupt")
	_check(_dialog.current_text().contains("restored"), "komunikat o przywroceniu")

	_prepare_maps_with_backup()
	_truncate(MAPS_DB, 0.4)
	_check(_db.load_map("Pierwsza") != null, "plik uciety (40%) -> przywrocony")

	_prepare_maps_with_backup()
	_truncate(MAPS_DB, 0.0)
	_check(_db.load_map("Pierwsza") != null, "plik o rozmiarze 0 -> przywrocony")

	_prepare_maps_with_backup()
	DirAccess.remove_absolute(MAPS_DB)
	_check(_db.load_map("Pierwsza") != null, "plik usuniety -> przywrocony")

	_prepare_maps_with_backup()
	_write_garbage(MAPS_DB)
	_check(_db.save_map("Po awarii", _build_map(5, 5)), "zapis na uszkodzonej bazie: odtworzenie i zapis sie udaje")
	_check(_db.load_map("Pierwsza") != null and _db.load_map("Po awarii") != null, "stare i nowe dane sa dostepne")

	_prepare_maps_with_backup()
	_write_garbage(MAPS_DB)
	_write_garbage(backup)
	_dialog.close()
	_check(_db.get_all_map_names().is_empty(), "uszkodzone baza i .bak -> pusta nowa baza, bez crasha")
	_check(_dialog.current_text().contains("no usable backup"), "komunikat o braku kopii")
	_check(FileAccess.file_exists(MAPS_DB + ".corrupt"), "uszkodzone dane nadal dostepne w .corrupt")
	_check(_db.save_map("Od nowa", _build_map(5, 5)), "po awarii krytycznej gra dalej zapisuje")


func _test_backup_and_restore_settings() -> void:
	_section("Backup i odtwarzanie ustawien (settings.db.bak)")
	_fresh_databases()
	_check(_db.save_settings("Windowed", "1600x900") == OK, "save_settings zwraca OK")
	_check(_db.save_settings("Windowed", "1280x720") == OK, "drugi zapis tworzy backup poprzedniego stanu")
	_check(FileAccess.file_exists(SETTINGS_DB + ".bak"), "istnieje settings.db.bak")
	_check(_db.load_settings()["resolution"] == "1280x720", "ustawienia sa trwale")

	_write_garbage(SETTINGS_DB)
	_check(_db.load_settings()["resolution"] == "1600x900", "uszkodzony plik -> ustawienia z .bak")

	_check(_db.save_settings("Kiosk", "duzo") == ERR_INVALID_PARAMETER, "bledne wartosci -> ERR_INVALID_PARAMETER")
	_check(_db.load_settings()["resolution"] == "1600x900", "bledne wartosci nie zostaly zapisane")


func _test_open_failures() -> void:
	_section("Nie da sie otworzyc bazy")
	_fresh_databases()
	var original_maps: String = _db.maps_db_path
	var original_settings: String = _db.db_path

	_db.maps_db_path = DIR + "/nie_ma_folderu/maps.db"
	_db.users_db_path = _db.maps_db_path
	_check(not _db.save_map("X", _build_map(5, 5)) and _db.last_error == ERR_CANT_OPEN, "zapis -> false + ERR_CANT_OPEN")
	_check(_db.load_map("X") == null and _db.last_error == ERR_CANT_OPEN, "odczyt -> null + ERR_CANT_OPEN")
	_check(_db.get_all_map_names().is_empty(), "lista map -> pusta")
	_check(not _db.does_user_exist("ktos") and _db.last_error == ERR_CANT_OPEN,
			"logowanie odroznia blad bazy od braku uzytkownika")
	_check(not _db.validate_user("ktos", "haslo"), "validate_user -> false")
	_check(_dialog.current_text().contains("Cannot open"), "komunikat o bledzie otwarcia")

	DirAccess.make_dir_recursive_absolute(DIR + "/settings_to_katalog.db")
	_db.db_path = DIR + "/settings_to_katalog.db"
	_check(_db.load_settings() == _db.DEFAULT_SETTINGS, "ustawienia -> wartosci domyslne")
	_check(_db.save_settings("Windowed", "1280x720") != OK, "zapis ustawien -> kod bledu")

	_db.maps_db_path = original_maps
	_db.users_db_path = original_maps
	_db.db_path = original_settings


func _test_safe_scene_loading() -> void:
	_section("Bezpieczne ladowanie sceny")
	var globals: Node = root.get_node("Globals")
	var menu: Node = (load(MENU_PATH) as PackedScene).instantiate()
	root.add_child(menu)
	current_scene = menu
	await process_frame

	_dialog.close()
	var missing: String = "res://lvl_singleplayer/lvl_99/lvl_99.tscn"
	_check(_loader.change_scene(self, missing) == ERR_FILE_NOT_FOUND, "brak pliku -> ERR_FILE_NOT_FOUND")
	_check(current_scene == menu, "bedac w menu zostajemy w menu (bez przeladowania)")
	_check(_dialog.current_text().contains("lvl_99.tscn"), "komunikat o niewczytanym poziomie")

	_dialog.close()
	var level_button: Button = menu.get_node("Singleplayer layout/GridContainer/lvl_2")
	level_button.pressed.emit()
	await process_frame
	_check(current_scene == menu and _dialog.current_text().contains("lvl_2.tscn"),
			"przycisk nieistniejacego poziomu -> komunikat, menu dziala")

	_check(_loader.change_scene(self, CREATOR_PATH) == OK, "poprawna sciezka -> OK")
	_check(await _wait_for_scene(CREATOR_PATH), "scena zaladowana")
	paused = true
	globals.menu_on = false
	_check(_loader.change_scene(self, missing) != OK, "brak sceny poza menu -> blad")
	_check(await _wait_for_scene(MENU_PATH), "bezpieczny powrot do Menu/Menu.tscn")
	_check(not paused and globals.menu_on, "gra odpauzowana, Globals.menu_on == true")

	var file: FileAccess = FileAccess.open(BROKEN_SCENE, FileAccess.WRITE)
	file.store_string("[gd_scene format=3]\n\n[node name=")
	file.close()
	_loader.change_scene(self, CREATOR_PATH)
	await _wait_for_scene(CREATOR_PATH)
	_dialog.close()
	_check(ResourceLoader.exists(BROKEN_SCENE), "uszkodzona scena 'istnieje' dla ResourceLoader")
	_check(_loader.change_scene(self, BROKEN_SCENE) != OK, "change_scene_to_file() zwraca blad i jest to wykryte")
	_check(await _wait_for_scene(MENU_PATH), "uszkodzona scena -> powrot do menu")
	_check(_dialog.current_text().contains("broken_level.tscn"), "komunikat o uszkodzonej scenie")


# --- Narzedzia ---------------------------------------------------------------

func _build_map(width: int, height: int) -> MapData:
	var map := MapData.new()
	map.map_name = "Test"
	map.init_empty(width, height)
	map.set_tile(Vector2i(0, 1), MapData.TileType.SPAWN)
	map.set_tile(Vector2i(1, 1), MapData.TileType.PATH0)
	map.set_tile(Vector2i(2, 1), MapData.TileType.BASE)
	map.validate()
	return map


func _without(source: Dictionary, key: String) -> String:
	var copy: Dictionary = source.duplicate()
	copy.erase(key)
	return JSON.stringify(copy)


func _with(source: Dictionary, key: String, value: Variant) -> String:
	var copy: Dictionary = source.duplicate()
	copy[key] = value
	return JSON.stringify(copy)


func _fresh_databases() -> void:
	_dialog.close()
	_wipe_dir()
	_db.init_db()


func _prepare_maps_with_backup() -> void:
	_fresh_databases()
	_db.save_map("Pierwsza", _build_map(6, 4))
	_db.save_map("Druga", _build_map(5, 5))


func _corrupt_row(map_name: String) -> void:
	var db := SQLite.new()
	db.path = MAPS_DB
	db.open_db()
	db.query_with_bindings("UPDATE maps SET map_json = ? WHERE name = ?;", ["{\"width\": 6, \"ti", map_name])
	db.close_db()


func _raw_json(path: String, map_name: String) -> String:
	var db := SQLite.new()
	db.path = path
	db.read_only = true
	db.open_db()
	db.query_with_bindings("SELECT map_json FROM maps WHERE name = ?;", [map_name])
	var rows: Array = db.query_result.duplicate()
	db.close_db()
	return "" if rows.is_empty() else str(rows[0]["map_json"])


func _write_garbage(path: String) -> void:
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	file.store_string("TO NIE JEST BAZA SQLITE ".repeat(400))
	file.close()


func _truncate(path: String, keep: float) -> void:
	var bytes: PackedByteArray = FileAccess.get_file_as_bytes(path)
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	file.store_buffer(bytes.slice(0, int(bytes.size() * keep)))
	file.close()


func _wipe_dir() -> void:
	for sub: String in DirAccess.get_directories_at(DIR):
		DirAccess.remove_absolute(DIR.path_join(sub))
	for file_name: String in DirAccess.get_files_at(DIR):
		DirAccess.remove_absolute(DIR.path_join(file_name))


func _fingerprint_real_files() -> Dictionary:
	var result: Dictionary = {}
	for path: String in REAL_FILES:
		if FileAccess.file_exists(path):
			result[path] = "%s@%d" % [FileAccess.get_md5(path), FileAccess.get_modified_time(path)]
	return result


func _wait_for_scene(path: String) -> bool:
	for i in MAX_WAIT_FRAMES:
		await process_frame
		if current_scene != null and current_scene.scene_file_path == path:
			await process_frame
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
