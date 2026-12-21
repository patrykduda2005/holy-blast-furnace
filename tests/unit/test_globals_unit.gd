extends "res://tests/test_suite.gd"


func before_each() -> void:
	reset_game_state()


func after_each() -> void:
	reset_game_state()


func test_set_money_updates_value_and_emits_signal() -> void:
	var g: Node = globals()
	var sig: Dictionary = watch_signal(g, "money_changed")

	g.set_money(350)

	assert_eq(g.money, 350, "money should equal 350")
	assert_eq(sig["count"], 1, "money_changed should emit once")
	assert_eq(sig["calls"][0], [350], "money_changed should carry new amount")


func test_set_money_clamps_negative_to_zero() -> void:
	var g: Node = globals()
	var sig: Dictionary = watch_signal(g, "money_changed")

	g.set_money(-75)

	assert_eq(g.money, 0, "negative money must clamp to 0")
	assert_eq(sig["count"], 1, "money_changed should emit on clamp")
	assert_eq(sig["calls"][0], [0], "signal payload should be clamped 0")


func test_add_money_positive_and_non_positive() -> void:
	var g: Node = globals()
	g.set_money(100)
	var sig: Dictionary = watch_signal(g, "money_changed")

	g.add_money(50)
	assert_eq(g.money, 150, "positive add_money should increase balance")
	assert_eq(sig["count"], 1, "money_changed should emit once for positive add")

	g.add_money(0)
	g.add_money(-25)
	assert_eq(g.money, 150, "zero or negative add_money must be ignored")
	assert_eq(sig["count"], 1, "money_changed must not emit for non-positive add")


func test_can_afford_boundaries() -> void:
	var g: Node = globals()
	g.set_money(100)

	assert_true(g.can_afford(0), "should afford cost 0")
	assert_true(g.can_afford(99), "should afford cost below balance")
	assert_true(g.can_afford(100), "should afford exact balance")
	assert_false(g.can_afford(101), "should not afford cost above balance")


func test_spend_money_succeeds_when_affordable() -> void:
	var g: Node = globals()
	g.set_money(120)
	var sig: Dictionary = watch_signal(g, "money_changed")

	var spent: bool = g.spend_money(75)

	assert_true(spent, "spend_money should return true when affordable")
	assert_eq(g.money, 45, "balance should decrease by spent cost")
	assert_eq(sig["count"], 1, "money_changed should emit once")
	assert_eq(sig["calls"][0], [45], "money_changed payload should match remaining balance")


func test_spend_money_fails_without_changing_balance_or_emitting() -> void:
	var g: Node = globals()
	g.set_money(40)
	var sig: Dictionary = watch_signal(g, "money_changed")

	var spent: bool = g.spend_money(50)

	assert_false(spent, "spend_money should return false when unaffordable")
	assert_eq(g.money, 40, "balance must stay unchanged on failed spend")
	assert_eq(sig["count"], 0, "money_changed must not emit on failed spend")


func test_update_player_hp_emits_changed_and_died_at_zero() -> void:
	var g: Node = globals()
	var hp_sig: Dictionary = watch_signal(g, "player_hp_changed")
	var died_sig: Dictionary = watch_signal(g, "player_died")

	g.update_player_hp(250.0, 500.0)
	assert_almost_eq(g.player_hp, 250.0, 0.001, "player_hp should update to 250")
	assert_almost_eq(g.max_player_hp, 500.0, 0.001, "max_player_hp should be 500")
	assert_eq(hp_sig["count"], 1, "player_hp_changed should emit once")
	assert_eq(died_sig["count"], 0, "player_died must not emit while HP > 0")

	g.update_player_hp(0.0, 500.0)
	assert_almost_eq(g.player_hp, 0.0, 0.001, "player_hp should update to 0")
	assert_eq(hp_sig["count"], 2, "player_hp_changed should emit on lethal update")
	assert_eq(died_sig["count"], 1, "player_died should emit when HP reaches 0")
