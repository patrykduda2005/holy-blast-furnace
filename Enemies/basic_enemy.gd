extends PathFollow2D

@export var run_speed: int = 50
var kolizja

# Wlasciwosci przeciwnika, od tych zmiennych zalezy dzialanie wiezyczek
var durability: float = -1
var hardness: float = -1
var plasticity: float = -1

var isStunned: bool = false

#var hp = 100

@export var reward: int = 25
var reached_base: bool = false
var is_dead: bool = false

signal healthChanged(current_hp: float, max_hp: float)
@export var max_hp: float = 100.0
var hp: float = 100.0:
	set(new_value):
		hp = clamp(new_value, 0.0, max_hp)
		healthChanged.emit(hp, max_hp)

@onready var health_bar: TextureProgressBar = $Area2D/Enemy_health_bar/TextureProgressBar


func _ready() -> void:
	kolizja = $"./Area2D"
	# Wyłącza zapętlanie ścieżki, aby wróg nie wracał na start po dotarciu do pieca
	loop = false
	healthChanged.connect(health_bar.set_health_bar)
	health_bar.set_health_bar(hp, max_hp)


func _process(delta: float) -> void:
	if kolizja.has_overlapping_bodies():
		for body in kolizja.get_overlapping_bodies():
			if body.has_method("take_damage"):
				body.take_damage(100)
				reached_base = true
				hp = 0
				break
			elif "hp" in body:
				body.hp -= 100
				reached_base = true
				hp = 0
				break

	progress += run_speed * delta
	if hp <= 0:
		die()
	
func die() -> void:
	if is_dead:
		return
	is_dead = true
	if not reached_base:
		Globals.add_money(reward)
	# miejsce na animacje czy cos
	EnemyFactory.plsKill(self)

func setProperties(durability, hardness, plasticity):
	assert(durability >= 0)
	assert(hardness >= 0)
	assert(plasticity >= 0)
	self.durability = durability
	self.hardness = hardness
	self.plasticity = plasticity
	
func damage(damage: int, tower_type: TowerFactory.towerType):

	match tower_type:
		TowerFactory.towerType.grabber:
			self.hp -= 10/(10 + self.durability) * damage
			var temp_speed = self.run_speed
			self.run_speed = 0
			self.isStunned = true
			await get_tree().create_timer(clamp(5/(5 + self.durability) * 1, 0.01, 0.99)).timeout
			self.run_speed = temp_speed
			self.isStunned = false
		TowerFactory.towerType.walec:
			self.hp -= 10/(10 + self.plasticity) * damage
			self.run_speed -= 5/(5 + self.plasticity) * 20
			if self.run_speed <= Globals.minimal_enemy_speed:
				self.run_speed = Globals.minimal_enemy_speed
			# Zamiast -5, ustawiamy minimalnie 0 (stoisz w miejscu, a nie jedziesz w tył)
			if self.run_speed < 0: 
				self.run_speed = 0.0
		TowerFactory.towerType.fister:
			self.hp -= 10/(10 + self.hardness) * damage
		_:
			return
	pass




#	if progress_ratio >= 1.0:
#		# Tutaj dodajcie zadanie obrażeń bazie, np. GameManager.damage_base(10)
#		queue_free()


func _on_area_2d_body_entered(body: Node2D) -> void:
	if body.is_in_group("Base"):
		reached_base = true
		die()
