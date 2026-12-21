extends Node

signal bullet_timer
signal player_hp_changed(current_hp: float, max_hp: float)
signal player_died
signal selected_tower(towerType: int)
signal money_changed(new_amount: int)
signal wave_changed(current_wave: int, total_waves: int)
signal wave_state_changed(is_wave_active: bool)
signal start_wave
signal all_waves_cleared

var timer: Timer
var menu_on: bool = true
var minimal_enemy_speed: int = -20

var player_hp: float = 500.0
var max_player_hp: float = 500.0

var money: int = 200
var current_custom_map_name: String = ""

var loginned_user: String = ""

func _ready() -> void:
	timer = Timer.new()
	timer.wait_time = 1.0      
	timer.one_shot = false     
	timer.autostart = true     
	timer.timeout.connect(_on_timer_timeout)
	add_child(timer)

func _on_timer_timeout() -> void:
	bullet_timer.emit()

func update_player_hp(current_hp: float, max_hp: float) -> void:
	player_hp = current_hp
	max_player_hp = max_hp
	player_hp_changed.emit(player_hp, max_player_hp)
	if player_hp <= 0.0:
		player_died.emit()

func set_money(amount: int) -> void:
	money = maxi(amount, 0)
	money_changed.emit(money)

func add_money(amount: int) -> void:
	if amount <= 0:
		return
	money += amount
	money_changed.emit(money)

func can_afford(cost: int) -> bool:
	return money >= cost

func spend_money(cost: int) -> bool:
	if not can_afford(cost):
		return false
	money -= cost
	money_changed.emit(money)
	return true

func login(user: String):
	self.loginned_user = user
func is_logged_in() -> bool:
	return !self.loginned_user.is_empty()
func logout():
	self.loginned_user = ""
