extends RefCounted
## Zmiana sceny z kontrolą błędów. Gdy się nie uda, gra wraca do menu i pokazuje
## komunikat zamiast zostawać z pustym ekranem.

const ErrorDialog = preload("res://utils/error_dialog.gd")
const MENU_PATH: String = "res://Menu/Menu.tscn"


static func change_scene(tree: SceneTree, path: String, fallback_path: String = MENU_PATH) -> Error:
	var error: Error = _try_change(tree, path)
	if error == OK:
		return OK

	_report("Could not load \"%s\".\n\nError code %d: %s" % [path.get_file(), error, error_string(error)])
	_return_to_fallback(tree, fallback_path)
	return error


static func _try_change(tree: SceneTree, path: String) -> Error:
	if not ResourceLoader.exists(path):
		return ERR_FILE_NOT_FOUND
	return tree.change_scene_to_file(path)


static func _return_to_fallback(tree: SceneTree, fallback_path: String) -> void:
	tree.paused = false
	Engine.time_scale = 1.0
	Globals.menu_on = true

	# Przeładowanie menu, na którym już jesteśmy, cofnęłoby gracza do logowania.
	var current: Node = tree.current_scene
	if current != null and current.scene_file_path == fallback_path:
		return

	EnemyFactory.reset()
	var error: Error = _try_change(tree, fallback_path)
	if error != OK:
		_report("Could not return to the main menu.\n\nError code %d: %s" % [error, error_string(error)])


static func _report(message: String) -> void:
	GameLogger.error("SceneLoader", message.replace("\n\n", " "))
	ErrorDialog.show(message)
