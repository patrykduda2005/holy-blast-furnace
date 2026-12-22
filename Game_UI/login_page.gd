extends Control

@onready var username_input: LineEdit = $"./CenterContainer/VBoxContainer/UsernameInput"
@onready var password_input: LineEdit = $"./CenterContainer/VBoxContainer/PasswordInput"
@onready var login_button: Button = $"./CenterContainer/VBoxContainer/login"
@onready var login_page: Control = $"."
# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	login_button.pressed.connect(_on_login_pressed)
	pass

func _on_login_pressed() -> void:
	var username: String = username_input.text.strip_edges()
	var password: String = password_input.text.strip_edges()
	if username == "":
		GameLogger.error("LoginPage", "Login input failed")
		return;
	if password == "":
		GameLogger.error("LoginPage", "Password input failed")
		return
	
	var user_exists: bool = SqLiteManager.does_user_exist(username)
	if SqLiteManager.last_error != OK:
		return # błąd bazy, komunikat już pokazany
	if !user_exists:
		SqLiteManager.create_new_user(username, password)
		return
	
	if SqLiteManager.validate_user(username, password):
		Globals.login(username)
		login_page.visible = !login_page.visible
		SqLiteManager.map_names = SqLiteManager.get_all_map_names()
		
	elif SqLiteManager.last_error == OK:
		GameLogger.error("LoginPage", "Bad, very bad password")
	
	
	
	
	
# Called every frame. 'delta' is the elapsed time since the previous frame.
func _process(delta: float) -> void:
	pass
