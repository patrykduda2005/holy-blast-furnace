extends Control

var single_menu: Control
var singleplayer_btn: Button
var single_label: Label
var mapcreator_btn: Button
var mapcreator_menu: Control
var mapcreator_label: Label
var mapcreator_new: Button
var settings_menu: Control
var settings_btn: Button
var exit_btn: Button
var save_btn: Button
#var database: SQLite
var mapcreator_vbox: VBoxContainer
var map_names: Array[String]

func _ready() -> void:
	#zmienne
	single_menu = $"Singleplayer layout"
	singleplayer_btn = $"Main menu layout/VBoxContainer/Singleplayer"
	single_menu.visible = false
	single_label = $"Singleplayer Label"
	single_label.visible = false
	mapcreator_menu = $"Map Creator Layout"
	mapcreator_label = $"Map Creator Label"
	mapcreator_btn = $"Main menu layout/VBoxContainer/Map Creator"
	mapcreator_menu.visible = false
	mapcreator_label.visible = false
	mapcreator_new = $"Map Creator Layout/VBoxContainer/New map"
	settings_menu = $"Settings layout"
	settings_btn = $"Main menu layout/VBoxContainer/Settings"
	settings_menu.visible = false
	exit_btn = $"Main menu layout/VBoxContainer/Exit"
	save_btn = $"SaveSettingsButton"
	save_btn.visible = false
	mapcreator_vbox = $"Map Creator Layout/VBoxContainer"
	
	map_names = SqLiteManager.get_all_map_names()
	
	#akcja	
	singleplayer_btn.pressed.connect(_on_singleplayer_pressed)
	mapcreator_btn.pressed.connect(_on_map_creator_pressed)
	settings_btn.pressed.connect(_on_settings_button_pressed)
	exit_btn.pressed.connect(_on_exit_pressed)
	mapcreator_new.pressed.connect(_on_new_map_pressed)
	
	
	for button: Button in $"Singleplayer layout/GridContainer".get_children():
		button.pressed.connect(_on_level_button_pressed.bind(button.name))

#Singleplayer
func _on_singleplayer_pressed() -> void:
	if(settings_menu.visible):
		settings_menu.visible = !settings_menu.visible
		save_btn.visible = !save_btn.visible
	elif mapcreator_menu.visible:
		mapcreator_menu.visible = !mapcreator_menu.visible
		mapcreator_label.visible = !mapcreator_label.visible
	
	single_menu.visible = !single_menu.visible
	single_label.visible = !single_label.visible
	GameLogger.info("Menu", "Selected singleplayer")
	# print("Singleplayer button pressed\n")

#Wybór poziomu singleplayer
func _on_level_button_pressed(level_name: String) -> void:
	var scene_path: String = "res://lvl_singleplayer/%s/%s.tscn" % [level_name, level_name]
	if ResourceLoader.exists(scene_path):
		Globals.menu_on = false
		get_tree().change_scene_to_file(scene_path)
		
	else:
		GameLogger.error("Menu", "Scene doesn't exist yet")
		# print("Scena jeszcze nie istnieje: ", scene_path)

#Kreator mapy
func _on_map_creator_pressed() -> void:
	if(settings_menu.visible):
		settings_menu.visible = !settings_menu.visible
		save_btn.visible = !save_btn.visible
	elif(single_menu.visible):
		single_menu.visible = !single_menu.visible
		single_label.visible = !single_label.visible
	
	
	mapcreator_menu.visible = !mapcreator_menu.visible
	mapcreator_label.visible = !mapcreator_label.visible
	# print("Map Creator button pressed")
	GameLogger.info("Menu", "Selected Map Creator")
	
	if mapcreator_menu.visible:
		_refresh_saved_maps()

func _on_new_map_pressed() -> void:
	Globals.current_custom_map_name = ""
	var map_creator: String = "res://Map_creator/map_creator.tscn"
	if ResourceLoader.exists(map_creator):
		get_tree().change_scene_to_file(map_creator)
		Globals.menu_on = false
	else:
		GameLogger.error("Menu", "Couldn't open new map")
		# print("Błąd :O")

func _on_saved_map_pressed(map_name: String) -> void:
	Globals.current_custom_map_name = map_name
	Globals.menu_on = false
	get_tree().change_scene_to_file("res://Map_creator/map_creator.tscn")

func _refresh_saved_maps() -> void:
	for child: Node in mapcreator_vbox.get_children():
		if child == mapcreator_new:
			continue
		mapcreator_vbox.remove_child(child)
		child.queue_free()
	
	for map_name: String in SqLiteManager.map_names:
		var btn := Button.new()
		btn.text = map_name
		btn.pressed.connect(_on_saved_map_pressed.bind(map_name))
		mapcreator_vbox.add_child(btn)
	
	mapcreator_vbox.move_child(mapcreator_new, -1)

#Ustawienia
func _on_settings_button_pressed() -> void:
	if(single_menu.visible):
		single_menu.visible = !single_menu.visible
		single_label.visible = !single_label.visible
	elif mapcreator_menu.visible:
		mapcreator_menu.visible = !mapcreator_menu.visible
		mapcreator_label.visible = !mapcreator_label.visible
	
	settings_menu.visible = !settings_menu.visible
	save_btn.visible = !save_btn.visible
	GameLogger.info("Menu", "Selected Settings")
	# print("Settings button pressed\n")

#Wyjście z gry
func _on_exit_pressed() -> void:
	GameLogger.info("Menu", "Left the game")
	# print("Exit button pressed\n")
	get_tree().quit()
