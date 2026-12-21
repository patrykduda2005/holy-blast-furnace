extends Control

@onready var dzialko: TextureButton = $"Tower choice/MarginContainer/HBoxContainer/Działko"
@onready var fister: TextureButton = $"Tower choice/MarginContainer/HBoxContainer/Fister"
@onready var grabber: TextureButton = $"Tower choice/MarginContainer/HBoxContainer/Grabber"
@onready var walec: TextureButton = $"Tower choice/MarginContainer/HBoxContainer/Walec"

@onready var hp_label: Label = $HPLabel
@onready var money_label: Label = $VBoxContainer/MoneyLabel
@onready var wave_label: Label = $VBoxContainer/WaveLabel
@onready var start_wave_button: Button = $StartWaveButton
@onready var defeat_screen: Control = $DefeatScreen
@onready var victory_screen: Control = $VictoryScreen

var _current_wave: int = 0
var _total_waves: int = 0
var _game_ended: bool = false

# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	dzialko.pressed.connect(_on_dzialko_pressed)
	fister.pressed.connect(_on_fister_pressed)
	grabber.pressed.connect(_on_grabber_pressed)
	walec.pressed.connect(_on_walec_pressed)
	
	dzialko.tooltip_text = "Cannon (%d)" % TowerFactory.get_tower_cost(TowerFactory.towerType.dzialko)
	grabber.tooltip_text = "Grabber (%d)" % TowerFactory.get_tower_cost(TowerFactory.towerType.grabber)
	walec.tooltip_text = "Roller (%d)" % TowerFactory.get_tower_cost(TowerFactory.towerType.walec)
	fister.tooltip_text = "Fister (%d)" % TowerFactory.get_tower_cost(TowerFactory.towerType.fister)
	
	if start_wave_button != null:
		start_wave_button.pressed.connect(_on_start_wave_pressed)
	
	Globals.money_changed.connect(_on_money_changed)
	Globals.wave_changed.connect(_on_wave_changed)
	Globals.wave_state_changed.connect(_on_wave_state_changed)
	Globals.all_waves_cleared.connect(_on_all_waves_cleared)
	
	Globals.player_hp_changed.connect(_on_player_hp_changed)
	Globals.player_died.connect(_on_player_died)
	_on_player_hp_changed(Globals.player_hp, Globals.max_player_hp)
	
	_on_money_changed(Globals.money)

func _on_money_changed(new_amount: int) -> void:
	if money_label != null:
		money_label.text = "Money: %d" % new_amount

	dzialko.disabled = not Globals.can_afford(TowerFactory.get_tower_cost(TowerFactory.towerType.dzialko))
	grabber.disabled = not Globals.can_afford(TowerFactory.get_tower_cost(TowerFactory.towerType.grabber))
	walec.disabled = not Globals.can_afford(TowerFactory.get_tower_cost(TowerFactory.towerType.walec))
	fister.disabled = not Globals.can_afford(TowerFactory.get_tower_cost(TowerFactory.towerType.fister))	

func _on_wave_changed(current_wave: int, total_waves: int) -> void:
	_current_wave = current_wave
	_total_waves = total_waves
	if wave_label != null:
		wave_label.text = "Wave: %d / %d" % [current_wave, total_waves]

func _on_wave_state_changed(is_wave_active: bool) -> void:
	if start_wave_button == null or _game_ended:
		return
	start_wave_button.disabled = is_wave_active
	
	if is_wave_active:
		start_wave_button.text = "Wave in progress..."
	else:
		start_wave_button.text = "Next wave"

func _on_all_waves_cleared() -> void:
	if _game_ended or Globals.player_hp <= 0.0:
		return
	_game_ended = true
	if start_wave_button != null:
		start_wave_button.disabled = true
		start_wave_button.text = "You've won!"
	if victory_screen != null:
		victory_screen.show_screen(Globals.player_hp, Globals.max_player_hp, Globals.money)

func _on_start_wave_pressed() -> void:
	if _game_ended:
		return
	Globals.start_wave.emit()

func _on_player_hp_changed(current_hp: float, max_hp: float) -> void:
	if hp_label != null:
		hp_label.text = "Furnace HP: %d / %d" % [int(current_hp), int(max_hp)]

func _on_player_died() -> void:
	if hp_label != null:
		hp_label.text = "Furnace HP: 0 / %d - DESTROYED!" % int(Globals.max_player_hp)
	if _game_ended:
		return
	_game_ended = true
	if defeat_screen != null:
		defeat_screen.show_screen(_current_wave, _total_waves)

func _on_dzialko_pressed() -> void:
	Globals.selected_tower.emit(0)
	GameLogger.info("GameUI", "Turret choice: dzialko")
	# print("Turret choice: dzialko")

func _on_fister_pressed() -> void:
	Globals.selected_tower.emit(3)
	GameLogger.info("GameUI", "Turret choice: fister")
	# print("Turret choice: fister")

func _on_grabber_pressed() -> void:
	Globals.selected_tower.emit(1)
	GameLogger.info("GameUI", "Turret choice: grabber")
	# print("Turret choice: grabber")

func _on_walec_pressed() -> void:
	Globals.selected_tower.emit(2)
	GameLogger.info("GameUI", "Turret choice: walec")
	# print("Turret choice: walec")
