extends RefCounted
## Komunikat o błędzie dla gracza: jeden AcceptDialog tworzony w kodzie, pod rootem
## drzewa, więc przetrwa zmianę sceny. Kolejne błędy są dopisywane do tego samego okna.

static var _dialog: AcceptDialog


static func show(message: String, title: String = "Error") -> void:
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	if tree == null:
		return

	if is_instance_valid(_dialog) and not _dialog.is_queued_for_deletion():
		if not _dialog.dialog_text.contains(message):
			_dialog.dialog_text += "\n\n" + message
		return

	_dialog = AcceptDialog.new()
	_dialog.title = title
	_dialog.dialog_text = message
	_dialog.dialog_autowrap = true
	_dialog.min_size = Vector2i(520, 180)
	_dialog.process_mode = Node.PROCESS_MODE_ALWAYS
	_dialog.confirmed.connect(_dialog.queue_free)
	_dialog.canceled.connect(_dialog.queue_free)
	# Motyw projektu daje każdemu Label ozdobną ramkę, która zasłania treść komunikatu.
	_dialog.get_label().add_theme_stylebox_override("normal", StyleBoxEmpty.new())
	# Deferred: błąd może wystąpić w _ready(), gdy root jest zajęty dodawaniem węzłów.
	tree.root.add_child.call_deferred(_dialog)
	_dialog.popup_centered.call_deferred()


static func current_text() -> String:
	if is_instance_valid(_dialog) and not _dialog.is_queued_for_deletion():
		return _dialog.dialog_text
	return ""


static func close() -> void:
	if is_instance_valid(_dialog):
		_dialog.queue_free()
	_dialog = null
