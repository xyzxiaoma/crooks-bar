extends SceneTree

## Headless Godot 4 test suite verifying GameCore rules, rebalanced economy, and 4-AI completion.

func _init() -> void:
	var core := GameCore.new()
	core.start_game("deadpan-shiba", 2026)

	assert(core.players.size() == 4, "Should have 4 players")
	assert(core.phase == "MERCHANT_PEEK_AND_PRICE", "Starts in merchant pricing")
	assert(core.rent_amount == 600, "Night 1 rent should be 600")

	# Test price decay and unsold bomb self-roulette
	core.box["actual_item"] = "BOMB"
	core.box["gold_value"] = 0
	assert(core.act_set_price("p0", 400, false))
	assert(core.act_pass_box("p1"))
	assert(core.asking_price == 350, "Price should drop by 50")
	assert(core.act_pass_box("p2"))
	assert(core.act_pass_box("p3"))
	assert(core.phase == "BOX_REVEAL")
	assert(core.act_continue_reveal())
	assert(core.phase == "ROULETTE" and core.roulette_target_id == "p0", "Unsold bomb returns to merchant")

	# Simulate full 4-AI match to verify smooth progression & healthy chip economy
	var sim := GameCore.new()
	sim.start_game("don-porky", 777)
	for p in sim.players:
		p["is_human"] = false

	var steps := 0
	var max_night := 1
	while sim.phase != "GAME_OVER" and steps < 500:
		steps += 1
		max_night = max(max_night, sim.night)
		if sim.phase == "BOX_REVEAL":
			sim.act_continue_reveal()
		elif sim.phase == "RENT_COLLECTION":
			sim.act_advance_rent()
		else:
			var act := sim.decide_ai_action()
			assert(not act.is_empty(), "AI must return an action in phase " + sim.phase)
			match act["type"]:
				"SET_PRICE": sim.act_set_price(act["player_id"], int(act["price"]), bool(act["use_swap"]))
				"USE_PEEK": sim.act_use_peek(act["player_id"])
				"USE_SWAP": sim.act_use_swap(act["player_id"])
				"BUY_BOX": sim.act_buy_box(act["player_id"])
				"PASS_BOX": sim.act_pass_box(act["player_id"])
				"CHOOSE_SNIPE": sim.act_choose_snipe(act["player_id"], act["target_id"])
				"PULL_TRIGGER": sim.act_pull_trigger(act["player_id"])

	assert(sim.phase == "GAME_OVER", "Full 4-AI match must reach GAME_OVER")
	assert(sim.get_alive_players().size() <= 1, "At most 1 survivor remains")
	print("GODOT_CORE_TESTS_PASSED steps=%d max_night=%d winner=%s" % [steps, max_night, sim.winner_id])
	quit(0)
