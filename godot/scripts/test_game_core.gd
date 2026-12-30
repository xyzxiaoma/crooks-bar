extends SceneTree

## Headless Godot 4 test suite verifying GameCore rules, rebalanced economy,
## Wave 5 real-human multiplayer anti-cheat masking, stealth buyer SWAP,
## bankruptcy anti-soft-lock, AFK timeout auto-actions, and full 4-player completion.

func _init() -> void:
	_test_core_basics_and_scheme_a()
	_test_four_ai_completion()
	_test_tavern_drink_smoke()
	_test_cards_dealt_and_spectator_ff()
	_test_anti_cheat_masked_snapshots()
	_test_buyer_swap_stealth_and_bounceback()
	_test_bankruptcy_recovery()
	_test_turn_timeouts_and_afk_fallback()
	_test_multiplayer_init_and_multi_seed_completion()
	_test_apply_rules_and_custom_presets()

	print("GODOT_CORE_TESTS_PASSED all_suites=10")
	quit(0)

func _test_core_basics_and_scheme_a() -> void:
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

	# Verify price floor (MIN_PASSED_PRICE = 50)
	var floor_core := GameCore.new()
	floor_core.start_game("don-porky", 1234)
	floor_core.box["actual_item"] = "GOLD"
	floor_core.box["gold_value"] = 900
	assert(floor_core.act_set_price("p0", 50, false), "Price below min should clamp to MIN_ASKING_PRICE")
	assert(floor_core.asking_price == GameCore.MIN_ASKING_PRICE, "Asking price must clamp to MIN_ASKING_PRICE (150)")
	assert(floor_core.act_pass_box("p1"))
	assert(floor_core.asking_price == 100)
	assert(floor_core.act_pass_box("p2"))
	assert(floor_core.asking_price == GameCore.MIN_PASSED_PRICE, "Passed price must floor at MIN_PASSED_PRICE (50)")

	# Verify calibrated Scheme A blank-shot survival reward (anti-duplicate up to cap 2, or +$150 if full)
	var p0 := core.get_player("p0")
	p0["bullet_slot"] = 5
	p0["shots_fired"] = 0
	p0["cheat_cards"] = ["PEEK"]
	var res := core.act_pull_trigger("p0")
	assert(not bool(res["live"]), "First chamber should be blank when bullet_slot=5")
	assert(p0["cheat_cards"].size() == 2 and p0["cheat_cards"].has("SWAP"), "Blank survival should grant missing card type (SWAP)")

func _test_four_ai_completion() -> void:
	var sim := GameCore.new()
	sim.start_game("don-porky", 777)
	for p in sim.players:
		p["is_human"] = false

	var steps := 0
	var max_night := 1
	while sim.phase != "GAME_OVER" and steps < 500:
		steps += 1
		max_night = maxi(max_night, sim.night)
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
	print("4AI_SIM_OK steps=%d max_night=%d winner=%s" % [steps, max_night, sim.winner_id])

func _test_tavern_drink_smoke() -> void:
	var tavern := GameCore.new()
	tavern.start_game("madame-foxy", 9001)
	assert(GameCore.DRINK_COST == 20 and GameCore.SMOKE_COST == 20, "Drink and smoke should cost $20")

	var tp0 := tavern.get_player("p0")
	var tp1 := tavern.get_player("p1")
	var start_chips_p0 := int(tp0["chips"])
	var start_chips_p1 := int(tp1["chips"])
	var phase_before := tavern.phase

	assert(tavern.act_drink("p0"), "Alive player with chips should be able to drink")
	assert(int(tp0["chips"]) == start_chips_p0 - 20, "act_drink must deduct exactly $20")
	assert(tavern.phase == phase_before, "act_drink must preserve current phase")
	var drink_ev: Dictionary = tavern.event_log[tavern.event_log.size() - 1]
	assert(drink_ev["type"] == "PLAYER_DRANK" and drink_ev["actor_id"] == "p0" and int(drink_ev["cost"]) == 20, "act_drink must emit PLAYER_DRANK")

	assert(tavern.act_smoke("p1"), "Alive AI player with chips should be able to smoke")
	assert(int(tp1["chips"]) == start_chips_p1 - 20, "act_smoke must deduct exactly $20")
	assert(tavern.phase == phase_before, "act_smoke must preserve current phase")
	var smoke_ev: Dictionary = tavern.event_log[tavern.event_log.size() - 1]
	assert(smoke_ev["type"] == "PLAYER_SMOKED" and smoke_ev["actor_id"] == "p1" and int(smoke_ev["cost"]) == 20, "act_smoke must emit PLAYER_SMOKED")

	tp0["chips"] = 19
	var ev_count := tavern.event_log.size()
	assert(not tavern.act_drink("p0"), "act_drink must reject when chips < 20")
	assert(not tavern.act_smoke("p0"), "act_smoke must reject when chips < 20")
	assert(int(tp0["chips"]) == 19 and tavern.event_log.size() == ev_count, "Rejected drink/smoke must not mutate state")

	tp0["chips"] = 20
	assert(tavern.act_smoke("p0") and int(tp0["chips"]) == 0, "act_smoke should succeed at exact $20 boundary")
	assert(not tavern.act_drink("p0"), "act_drink must reject when chips == 0")

	tp1["alive"] = false
	tp1["chips"] = 500
	assert(not tavern.act_drink("p1"), "act_drink must reject dead player")
	assert(not tavern.act_smoke("p1"), "act_smoke must reject dead player")
	assert(int(tp1["chips"]) == 500, "Dead player chips must stay untouched")

	assert(not tavern.act_drink("p99") and not tavern.act_smoke("p99"), "Unknown player must be rejected")

	var tp2 := tavern.get_player("p2")
	tp2["chips"] = 500
	tavern.phase = "GAME_OVER"
	assert(not tavern.act_drink("p2"), "act_drink must reject during GAME_OVER")
	assert(not tavern.act_smoke("p2"), "act_smoke must reject during GAME_OVER")
	assert(int(tp2["chips"]) == 500, "GAME_OVER must not deduct chips")

func _test_cards_dealt_and_spectator_ff() -> void:
	var spec := GameCore.new()
	spec.start_game("deadpan-shiba", 4242)
	var saw_deal := false
	for ev in spec.event_log:
		if ev["type"] == "CARDS_DEALT" and ev.get("deals", []).size() == 4:
			saw_deal = true
	assert(saw_deal, "start_game must emit CARDS_DEALT with 4 deals")
	assert(not spec.fast_forward_to_game_over(), "fast_forward must refuse while human p0 is alive")
	var sp0 := spec.get_player("p0")
	sp0["alive"] = false
	spec.phase = "MERCHANT_PEEK_AND_PRICE"
	spec.merchant_id = "p1"
	assert(spec.fast_forward_to_game_over(), "fast_forward must resolve remaining AI match to GAME_OVER")
	assert(spec.phase == "GAME_OVER" and spec.get_alive_players().size() <= 1, "fast_forward must finish with <= 1 survivor")

func _test_anti_cheat_masked_snapshots() -> void:
	var core := GameCore.new()
	core.start_game("madame-foxy", 5555)
	core.box["actual_item"] = "GOLD"
	core.box["gold_value"] = 1200
	core.get_player("p0")["cheat_cards"] = ["SWAP"]
	core.get_player("p1")["cheat_cards"] = ["PEEK", "PEEK"]
	core.get_player("p2")["cheat_cards"] = ["SWAP"]
	core.get_player("p3")["cheat_cards"] = ["PEEK"]

	# Merchant p0 sees GOLD; unpeeked buyer p1 sees HIDDEN
	var snap_p0 := core.get_state_for_player("p0")
	var snap_p1 := core.get_state_for_player("p1")
	assert(snap_p0["box_content"] == "GOLD" and int(snap_p0["box"]["gold_value"]) == 1200, "Merchant must see box content")
	assert(snap_p1["box_content"] == "HIDDEN" and snap_p1["box"]["actual_item"] == "HIDDEN" and int(snap_p1["box"]["gold_value"]) == 0, "Buyer must NOT see box content before peek")

	# Card masking & bullet_slot zero-leak invariant
	for p in snap_p1["players"]:
		assert(int(p["bullet_slot"]) == -1, "bullet_slot must NEVER leak to any client (not even self)")
		if p["id"] == "p1":
			assert(p["cheat_cards"] == ["PEEK", "PEEK"], "Viewer must see own real cheat cards")
		else:
			for c in p["cheat_cards"]:
				assert(c == "HIDDEN", "Other players' cheat cards must be masked as HIDDEN")
			assert(p["cheat_cards"].size() == int(p["cheat_card_count"]), "Masked card array length must match cheat_card_count")

	# CARDS_DEALT event sanitization
	for ev in snap_p1["event_log"]:
		if ev["type"] == "CARDS_DEALT":
			for d in ev.get("deals", []):
				if d["pid"] != "p1":
					assert(d["card_type"] == "HIDDEN", "CARDS_DEALT must hide other players' drawn card types")

	# Merchant prices box -> pitch quip must NOT leak to p1
	assert(core.act_set_price("p0", 500, false))
	snap_p1 = core.get_state_for_player("p1")
	assert(snap_p1["box_content"] == "HIDDEN", "Buyer p1 must still see HIDDEN after pricing")
	for ev in snap_p1["event_log"]:
		assert(str(ev.get("private_to", "")) == "" or str(ev.get("private_to", "")) == "p1", "Private events must never leak")

	# p1 uses PEEK -> p1 sees GOLD, p2 still sees HIDDEN; duplicate PEEK is rejected!
	assert(core.act_use_peek("p1"))
	assert(not core.act_use_peek("p1"), "Duplicate PEEK on same box must be rejected to prevent wasting cards")
	assert(core.get_player("p1")["cheat_cards"].size() == 1, "Rejected duplicate PEEK must keep 2nd card")

	snap_p1 = core.get_state_for_player("p1")
	var snap_p2 := core.get_state_for_player("p2")
	assert(snap_p1["box_content"] == "GOLD" and int(snap_p1["box"]["gold_value"]) == 1200, "Peeking buyer must see GOLD")
	assert(snap_p2["box_content"] == "HIDDEN", "Other buyers must still see HIDDEN after p1 peeks")

	# Spectator spoilers off by default, enabled when flag=true
	core.get_player("p3")["alive"] = false
	var snap_p3_default := core.get_state_for_player("p3", false)
	var snap_p3_spoiler := core.get_state_for_player("p3", true)
	assert(snap_p3_default["box_content"] == "HIDDEN", "Dead spectator must see HIDDEN by default (anti-ghosting)")
	assert(snap_p3_spoiler["box_content"] == "GOLD", "Dead spectator sees true box only when spectator_spoilers=true")

	# Client hydration roundtrip via apply_network_snapshot
	var client_core := GameCore.new()
	assert(client_core.apply_network_snapshot(snap_p2), "apply_network_snapshot must succeed on valid snapshot")
	assert(client_core.phase == "BUYER_DECISION" and client_core.asking_price == 500, "Client mirror must match phase & price")
	assert(client_core.box["actual_item"] == "HIDDEN", "Client mirror must only hold masked box content")
	assert(not client_core.apply_network_snapshot({}), "apply_network_snapshot must reject empty dict")

func _test_buyer_swap_stealth_and_bounceback() -> void:
	# Case 1: Mid-queue Buyer SWAP turns GOLD -> BOMB and stealth-passes to next buyer!
	var core := GameCore.new()
	core.start_game("don-porky", 6001)
	core.box["actual_item"] = "GOLD"
	core.box["gold_value"] = 1200
	core.get_player("p1")["cheat_cards"] = ["SWAP"]
	assert(core.act_set_price("p0", 500, false))
	assert(core.current_buyer_id == "p1")

	assert(core.act_use_swap("p1"), "Buyer p1 must be able to SWAP during BUYER_DECISION")
	assert(core.box["actual_item"] == "BOMB", "Box must become BOMB after Buyer SWAP")
	assert(core.box["swapped_by"] == "p1", "swapped_by must track swapper p1")
	assert(core.phase == "BUYER_DECISION" and core.current_buyer_id == "p2", "Buyer SWAP must auto-pass to next buyer p2 (never blowing up swapper!)")
	assert(core.asking_price == 450, "Auto-passed swapped box must apply -50 pass discount")

	# Stealth check: Merchant p0 STILL thinks it's GOLD $1200; p2 sees HIDDEN and no CHEAT_SWAP event!
	var snap_p0 := core.get_state_for_player("p0")
	var snap_p1 := core.get_state_for_player("p1")
	var snap_p2 := core.get_state_for_player("p2")
	assert(snap_p0["box_content"] == "GOLD" and int(snap_p0["box"]["gold_value"]) == 1200, "Merchant must remain blissfully unaware of buyer's stealth SWAP!")
	assert(snap_p0["box"]["swapped_by"] == "", "Merchant must not see swapped_by before reveal")
	assert(snap_p1["box_content"] == "BOMB" and snap_p1["box"]["swapped_by"] == "p1", "Swapper p1 knows it is BOMB")
	assert(snap_p2["box_content"] == "HIDDEN", "Next buyer p2 must see HIDDEN")
	for ev in snap_p2["event_log"]:
		assert(ev["type"] != "CHEAT_SWAP", "CHEAT_SWAP must never leak into other players' event_log before reveal")

	# Stealth PEEK check: p2 peeks privately; p0 and p1 must NEVER see CHEAT_PEEK in their event_log!
	core.get_player("p2")["cheat_cards"] = ["PEEK"]
	assert(core.act_use_peek("p2"), "Buyer p2 must be able to PEEK privately")
	var snap_p2_peek := core.get_state_for_player("p2")
	var snap_p0_after_peek := core.get_state_for_player("p0")
	var p2_saw_peek := false
	for ev in snap_p2_peek["event_log"]:
		if ev["type"] == "CHEAT_PEEK":
			p2_saw_peek = true
	assert(p2_saw_peek, "Peeking player p2 should see their own CHEAT_PEEK event")
	for ev in snap_p0_after_peek["event_log"]:
		assert(ev["type"] != "CHEAT_PEEK", "CHEAT_PEEK must NEVER leak into other players' event_log")

	# p2 buys the swapped bomb -> reveal exposes p1's sabotage!
	assert(core.act_buy_box("p2"))
	assert(core.phase == "BOX_REVEAL")
	assert(core.last_resolution["item"] == "BOMB" and bool(core.last_resolution["swapped"]) and core.last_resolution["swapped_by"] == "p1")
	var snap_p2_reveal := core.get_state_for_player("p2")
	assert(snap_p2_reveal["box_content"] == "BOMB" and snap_p2_reveal["box"]["swapped_by"] == "p1", "BOX_REVEAL must expose BOMB and swapper")

	# Case 2: Last-buyer SWAP bounces Bomb back to Merchant!
	var core2 := GameCore.new()
	core2.start_game("clucky", 6002)
	core2.box["actual_item"] = "GOLD"
	core2.box["gold_value"] = 900
	core2.get_player("p3")["cheat_cards"] = ["SWAP"]
	assert(core2.act_set_price("p0", 400, false))
	assert(core2.act_pass_box("p1"))
	assert(core2.act_pass_box("p2"))
	assert(core2.current_buyer_id == "p3" and core2.buyer_queue.size() == 1)
	assert(core2.act_use_swap("p3"), "Last buyer p3 can SWAP and bounce bomb back to merchant")
	assert(core2.phase == "BOX_REVEAL" and core2.last_resolution["kind"] == "UNSOLD" and core2.last_resolution["item"] == "BOMB")
	assert(core2.act_continue_reveal())
	assert(core2.phase == "ROULETTE" and core2.roulette_target_id == "p0", "Bounced swapped bomb must force merchant p0 into ROULETTE")

func _test_bankruptcy_recovery() -> void:
	# Case 1: Night 1 Rent Default -> $0 -> survive Roulette -> Night 2 Black-Market Bailout (+$200) + Stipend (+$200) = $400
	var core := GameCore.new()
	core.start_game("deadpan-shiba", 7001)
	core.round_in_night = GameCore.ROUNDS_PER_NIGHT
	core.get_player("p0")["chips"] = 1000
	core.get_player("p1")["chips"] = 100   # Cannot pay Night 1 Rent ($600) -> seized to $0
	core.get_player("p1")["bullet_slot"] = 5
	core.get_player("p1")["shots_fired"] = 0
	core.get_player("p2")["chips"] = 1000
	core.get_player("p3")["chips"] = 1000

	# Trigger round 3 end -> RENT_COLLECTION
	core.box["actual_item"] = "GOLD"
	core.box["gold_value"] = 900
	assert(core.act_set_price("p0", 450, false))
	assert(core.act_pass_box("p1"))
	assert(core.act_pass_box("p2"))
	assert(core.act_pass_box("p3"))
	assert(core.act_continue_reveal())
	assert(core.phase == "RENT_COLLECTION", "End of round 3 must enter RENT_COLLECTION")
	assert(int(core.get_player("p1")["chips"]) == 0, "Defaulted p1 must be seized to $0")

	assert(core.act_advance_rent())
	assert(core.phase == "ROULETTE" and core.roulette_target_id == "p1")
	var r := core.act_pull_trigger("p1")
	assert(not bool(r["live"]), "p1 must survive blank shot")
	assert(core.night == 2, "Should advance to Night 2 after last rent defaulter")
	assert(int(core.get_player("p1")["chips"]) == GameCore.BAILOUT_CHIPS + GameCore.NIGHT_STIPEND, "Broke Rent survivor must receive Bailout ($200) + Stipend ($200) = $400")
	assert(int(core.get_player("p1")["chips"]) >= GameCore.MIN_ASKING_PRICE, "Recovered player must afford at least MIN_ASKING_PRICE")
	assert(int(core.get_player("p1")["chips"]) < core.rent_amount, "Recovered player must still need wins to pay Night 2 Rent ($900)")

	var saw_bailout := false
	for ev in core.event_log:
		if ev["type"] == "BLACK_MARKET_BAILOUT" and ev["actor_id"] == "p1":
			saw_bailout = true
	assert(saw_bailout, "Must emit BLACK_MARKET_BAILOUT event for broke survivor")

	# Case 2: Mid-night Roulette survivor with $0 chips also gets emergency survival bonus
	var mid := GameCore.new()
	mid.start_game("don-porky", 7002)
	mid.box["actual_item"] = "BOMB"
	mid.box["gold_value"] = 0
	var mp1 := mid.get_player("p1")
	mp1["chips"] = 450
	mp1["bullet_slot"] = 5
	mp1["shots_fired"] = 0
	mp1["cheat_cards"] = ["PEEK"]
	assert(mid.act_set_price("p0", 450, false))
	assert(mid.act_buy_box("p1"))
	assert(int(mp1["chips"]) == 0, "p1 spent all $450 on bomb")
	assert(mid.act_continue_reveal())
	assert(mid.phase == "ROULETTE" and mid.roulette_target_id == "p1")
	var mr := mid.act_pull_trigger("p1")
	assert(not bool(mr["live"]))
	assert(int(mp1["chips"]) >= GameCore.MIN_ASKING_PRICE, "Mid-night $0 bomb survivor must receive emergency recovery chips")

func _test_turn_timeouts_and_afk_fallback() -> void:
	assert(GameCore.get_turn_timeout_for_phase("MERCHANT_PEEK_AND_PRICE") == 60.0)
	assert(GameCore.get_turn_timeout_for_phase("BUYER_DECISION") == 45.0)
	assert(GameCore.get_turn_timeout_for_phase("SNIPE_TARGET") == 36.0)
	assert(GameCore.get_turn_timeout_for_phase("ROULETTE") == 30.0)

	var core := GameCore.new()
	core.start_game("madame-foxy", 8001)
	core.box["actual_item"] = "SNIPE"
	core.box["gold_value"] = 0
	assert(core.get_active_actor_id() == "p0")

	# 1) Merchant timeout -> auto sets $450
	var t1 := core.auto_act_timeout()
	assert(bool(t1["handled"]) and t1["action"] == "SET_PRICE" and int(t1["price"]) == 450)
	assert(core.phase == "BUYER_DECISION" and core.current_buyer_id == "p1")

	# 2) Buyer timeout -> auto passes to p2
	var t2 := core.auto_act_timeout()
	assert(bool(t2["handled"]) and t2["action"] == "PASS_BOX" and t2["actor_id"] == "p1")
	assert(core.current_buyer_id == "p2" and core.asking_price == 400)

	# p2 buys SNIPE -> BOX_REVEAL timeout -> SNIPE_TARGET timeout -> ROULETTE timeout
	core.get_player("p3")["chips"] = 2500
	core.get_player("p3")["bullet_slot"] = 5
	core.get_player("p3")["shots_fired"] = 0
	assert(core.act_buy_box("p2"))
	assert(core.phase == "BOX_REVEAL")

	var t3 := core.auto_act_timeout()
	assert(bool(t3["handled"]) and t3["action"] == "CONTINUE_REVEAL")
	assert(core.phase == "SNIPE_TARGET" and core.snipe_shooter_id == "p2")

	var t4 := core.auto_act_timeout()
	assert(bool(t4["handled"]) and t4["action"] == "CHOOSE_SNIPE" and t4["target_id"] == "p3", "AFK snipe must auto-target richest alive opponent p3")
	assert(core.phase == "ROULETTE" and core.roulette_target_id == "p3")

	var t5 := core.auto_act_timeout()
	assert(bool(t5["handled"]) and t5["action"] == "PULL_TRIGGER" and t5["actor_id"] == "p3" and not bool(t5["live"]))
	assert(core.phase == "MERCHANT_PEEK_AND_PRICE", "After blank snipe timeout, match must continue cleanly")

func _test_multiplayer_init_and_multi_seed_completion() -> void:
	var seats := [
		{"seat": 0, "pid": "p0", "name": "Alice", "char_id": "madame-foxy", "is_human": true},
		{"seat": 1, "pid": "p1", "name": "Bob", "char_id": "don-porky", "is_human": true},
		{"seat": 2, "pid": "p2", "name": "Carol", "char_id": "clucky", "is_human": true},
		{"seat": 3, "pid": "p3", "name": "Dave", "char_id": "deadpan-shiba", "is_human": true},
	]
	var mp := GameCore.new()
	mp.start_multiplayer_game(seats, 9100)
	assert(mp.players.size() == 4)
	assert(mp.get_player("p0")["name"] == "Alice" and bool(mp.get_player("p0")["is_human"]))
	assert(mp.get_player("p3")["name"] == "Dave" and mp.get_player("p3")["character_id"] == "deadpan-shiba")
	assert(mp.decide_ai_action().is_empty(), "Human merchant must not receive AI decision")

	# Disconnect takeover test: convert all 4 seats to AI and finish across 3 seeds
	for seed_v in [9101, 9102, 9103]:
		var m := GameCore.new()
		m.start_multiplayer_game(seats, seed_v)
		for p in m.players:
			assert(m.set_player_human(str(p["id"]), false))
		var steps := 0
		var saw_two_player_endgame := false
		while m.phase != "GAME_OVER" and steps < 600:
			steps += 1
			if m.get_alive_players().size() == 2:
				saw_two_player_endgame = true
			if m.phase == "BOX_REVEAL":
				m.act_continue_reveal()
			elif m.phase == "RENT_COLLECTION":
				m.act_advance_rent()
			else:
				var act := m.decide_ai_action()
				assert(not act.is_empty(), "AI must act on seed %d phase %s" % [seed_v, m.phase])
				match act["type"]:
					"SET_PRICE": m.act_set_price(act["player_id"], int(act["price"]), bool(act["use_swap"]))
					"USE_PEEK": m.act_use_peek(act["player_id"])
					"USE_SWAP": m.act_use_swap(act["player_id"])
					"BUY_BOX": m.act_buy_box(act["player_id"])
					"PASS_BOX": m.act_pass_box(act["player_id"])
					"CHOOSE_SNIPE": m.act_choose_snipe(act["player_id"], act["target_id"])
					"PULL_TRIGGER": m.act_pull_trigger(act["player_id"])
		assert(m.phase == "GAME_OVER", "Seed %d must finish cleanly within 600 steps" % seed_v)
		assert(m.get_alive_players().size() <= 1, "Seed %d must end with <= 1 survivor" % seed_v)
		print("MP_SEED_OK seed=%d steps=%d night=%d two_player=%s winner=%s" % [seed_v, steps, m.night, str(saw_two_player_endgame), m.winner_id])

func _test_apply_rules_and_custom_presets() -> void:
	# 1. Defaults match original constants
	var defs := GameCore.get_default_rules()
	assert(int(defs["starting_chips"]) == GameCore.INITIAL_CHIPS)
	assert(int(defs["base_rent"]) == GameCore.DEFAULT_BASE_RENT)
	assert(int(defs["rounds_per_night"]) == GameCore.ROUNDS_PER_NIGHT)
	assert(int(defs["turn_timeout_sec"]) == GameCore.DEFAULT_TURN_TIMEOUT_SEC)
	assert(bool(defs["cheat_cards_enabled"]) == true)

	# 2. Custom rules: starting_chips=1500, base_rent=1200, rounds_per_night=2, turn_timeout_sec=15, cheat_cards_enabled=false
	var c := GameCore.new()
	c.apply_rules({
		"starting_chips": 1500,
		"base_rent": 1200,
		"rounds_per_night": 2,
		"turn_timeout_sec": 15,
		"cheat_cards_enabled": false,
	})
	var active := c.get_active_rules()
	assert(int(active["starting_chips"]) == 1500)
	assert(int(active["base_rent"]) == 1200)
	assert(int(active["rounds_per_night"]) == 2)
	assert(int(active["turn_timeout_sec"]) == 15)
	assert(bool(active["cheat_cards_enabled"]) == false)

	c.start_game("deadpan-shiba", 2027)
	assert(c.rent_amount == GameCore.compute_rent_for_night(1, 1200) and c.rent_amount == 700, "Scaled Night 1 rent for base_rent=1200 must be 700")
	assert(is_equal_approx(c.get_phase_timeout("MERCHANT_PEEK_AND_PRICE"), 15.0), "Scaled merchant timeout must be 15.0s")
	assert(c.get_phase_timeout("BUYER_DECISION") >= 11.0 and c.get_phase_timeout("BUYER_DECISION") <= 11.5, "Scaled buyer timeout must be ~11.5s")

	for p in c.players:
		assert(int(p["chips"]) == 1500, "All players must start with configured starting_chips=1500")
		assert((p["cheat_cards"] as Array).is_empty(), "cheat_cards_enabled=false must not deal starting cheat cards")

	# Play 2 rounds (matching rounds_per_night=2) -> must enter RENT_COLLECTION immediately after Round 2!
	for r_i in range(2):
		c.box["actual_item"] = "GOLD"
		c.box["gold_value"] = 800
		var merch := c.merchant_id
		assert(c.act_set_price(merch, 400, false), "Merchant should set price in custom-rules round %d" % r_i)
		var buyer := c.current_buyer_id
		assert(c.act_buy_box(buyer), "Buyer should buy gold box in custom-rules round %d" % r_i)
		assert(c.phase == "BOX_REVEAL")
		assert(c.act_continue_reveal())
	assert(c.phase == "RENT_COLLECTION", "With rounds_per_night=2, Night 1 must enter RENT_COLLECTION after 2 rounds")

	# 3. Blank-shot survival with cheat_cards_enabled=false grants survival bonus chips instead of a card
	var c2 := GameCore.new()
	c2.apply_rules({"starting_chips": 1000, "cheat_cards_enabled": false})
	c2.start_game("don-porky", 2028)
	c2.box["actual_item"] = "BOMB"
	c2.box["gold_value"] = 0
	var p1 := c2.get_player("p1")
	p1["bullet_slot"] = 5
	p1["shots_fired"] = 0
	assert(c2.act_set_price("p0", 400, false))
	assert(c2.act_buy_box("p1"))
	var chips_after_buy := int(p1["chips"])
	assert(c2.act_continue_reveal())
	assert(c2.phase == "ROULETTE" and c2.roulette_target_id == "p1")
	var shot_res := c2.act_pull_trigger("p1")
	assert(not bool(shot_res["live"]), "Blank chamber should survive")
	assert((p1["cheat_cards"] as Array).is_empty(), "cheat_cards_enabled=false must never award cheat card on blank survival")
	assert(int(p1["chips"]) == chips_after_buy + GameCore.SURVIVAL_BONUS_CHIPS, "Blank survival with cheat cards off must award SURVIVAL_BONUS_CHIPS")

	# 4. reset_with_rules clamps extreme out-of-range parameters safely
	c2.reset_with_rules({"starting_chips": 50, "base_rent": 99999, "rounds_per_night": 99, "turn_timeout_sec": 1})
	assert(c2.starting_chips == GameCore.MIN_STARTING_CHIPS)
	assert(c2.base_rent == GameCore.MAX_BASE_RENT)
	assert(c2.rounds_per_night == GameCore.MAX_ROUNDS_PER_NIGHT)
	assert(c2.turn_timeout_sec == GameCore.MIN_TURN_TIMEOUT_SEC)
