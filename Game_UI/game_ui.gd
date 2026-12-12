extends Control

@onready var dzialko: TextureButton = $"Tower choice/MarginContainer/HBoxContainer/Działko"
@onready var fister: TextureButton = $"Tower choice/MarginContainer/HBoxContainer/Fister"
@onready var grabber: TextureButton = $"Tower choice/MarginContainer/HBoxContainer/Grabber"
@onready var walec: TextureButton = $"Tower choice/MarginContainer/HBoxContainer/Walec"

# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	dzialko.pressed.connect(_on_dzialko_pressed)
	fister.pressed.connect(_on_fister_pressed)
	grabber.pressed.connect(_on_grabber_pressed)
	walec.pressed.connect(_on_walec_pressed)
	pass # Replace with function body.


# Called every frame. 'delta' is the elapsed time since the previous frame.
func _process(delta: float) -> void:
	pass

	#dzialko,
	#grabber,
	#walec,
	#fister,

func _on_dzialko_pressed() -> void:
	Globals.selected_tower.emit(0)
	print("Turret choice: dzialko")


func _on_fister_pressed() -> void:
	Globals.selected_tower.emit(3)
	print("Turret choice: fister")


func _on_grabber_pressed() -> void:
	Globals.selected_tower.emit(1)
	print("Turret choice: grabber")


func _on_walec_pressed() -> void:
	Globals.selected_tower.emit(2)
	print("Turret choice: walec")
