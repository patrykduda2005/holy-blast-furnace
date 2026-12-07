extends CanvasLayer
## HUD poziomu: pokazuje HP Wielkiego Pieca (tekst + pasek).
## Dane pobiera z autoloadu Globals, wiec dziala w kazdym poziomie.

@onready var hp_label: Label = $HpLabel
@onready var hp_bar: ProgressBar = $HpBar


func _ready() -> void:
	Globals.player_hp_changed.connect(_on_player_hp_changed)
	_on_player_hp_changed(Globals.player_hp, Globals.max_player_hp)


func _on_player_hp_changed(current_hp: float, max_hp: float) -> void:
	hp_label.text = "HP Pieca: %d / %d" % [int(current_hp), int(max_hp)]
	hp_bar.max_value = max_hp
	hp_bar.value = current_hp
