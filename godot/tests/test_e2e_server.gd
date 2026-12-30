extends SceneTree

## Headless Godot 4.3 <-> apps/server End-to-End Integration Test for Crook's Bar.
## Exercises the complete standalone online flow over real HTTP + WebSocket Relay:
## 1. Health check (`GET /healthz`)
## 2. Register 2 unique accounts + `/api/auth/me` verification + bad password `401` rejection
## 3. Host creates public room (`POST /api/rooms`) -> 6-char room code + `ws_full_url` -> `host_net.host_online_room(...)`
## 4. Client lists public rooms (`GET /api/rooms`) -> finds Host's room -> joins by code -> `client_net.join_online_room(...)`
## 5. Both WS connected & lobby synced (2 humans + 2 AI, 4 unique characters)
## 6. Client toggles ready -> Host starts match -> `match_started` + anti-cheat masked snapshots on both
## 7. Valid turn progression over WS relay (`set_price` -> `pass`)
## 8. Binary voice frame delivery over WS relay (`send_voice_frame` -> `voice_packet_received`)
## 9. Host calls `mark_match_ended()` + `return_to_lobby()` -> Client receives `returned_to_lobby` while staying connected
## 10. Host calls `delete_room(code)` & `leave_room()`

var _failed: int = 0
var _assertions: int = 0


func _fail(msg: String) -> void:
	_failed += 1
	push_error("TEST_E2E_SERVER FAIL: " + msg)
	printerr("FAIL: " + msg)


func _expect(cond: bool, msg: String) -> void:
	_assertions += 1
	if not cond:
		_fail(msg)


func _wait_until(pred: Callable, timeout_ms: int = 6000) -> bool:
	var deadline: int = Time.get_ticks_msec() + timeout_ms
	while Time.get_ticks_msec() < deadline:
		if bool(pred.call()):
			return true
		OS.delay_msec(8)
		await process_frame
	return bool(pred.call())


func _pump(frames: int) -> void:
	for _i in range(frames):
		await process_frame


func _initialize() -> void:
	await process_frame

	var server_url: String = OS.get_environment("CROOKS_TEST_SERVER_URL").strip_edges()
	if server_url.is_empty():
		server_url = "http://127.0.0.1:8080"

	var host_api := BackendClient.new()
	host_api.name = "HostBackendClient"
	host_api.set_server_url(server_url)
	root.add_child(host_api)

	var client_api := BackendClient.new()
	client_api.name = "ClientBackendClient"
	client_api.set_server_url(server_url)
	root.add_child(client_api)

	var bad_api := BackendClient.new()
	bad_api.name = "BadAuthBackendClient"
	bad_api.set_server_url(server_url)
	root.add_child(bad_api)

	var host_net := NetManager.new()
	host_net.name = "HostNetManager"
	root.add_child(host_net)

	var client_net := NetManager.new()
	client_net.name = "ClientNetManager"
	root.add_child(client_net)

	await _pump(2)

	var room_code: String = ""

	# 1. Health check
	var health: Dictionary = await host_api.check_health()
	_expect(bool(health.get("ok", false)), "check_health() failed against %s: %s" % [server_url, str(health)])
	_expect(int(health.get("status", 0)) == 200, "check_health() status must be 200, got %d" % int(health.get("status", 0)))

	if bool(health.get("ok", false)):
		# 2. Register 2 unique accounts, verify /api/auth/me & bad password 401
		var rand_suffix: String = "%d_%d" % [int(Time.get_unix_time_from_system()) % 100000, randi() % 90000 + 10000]
		var host_user: String = "host_%s" % rand_suffix
		var guest_user: String = "guest_%s" % rand_suffix

		var reg_h: Dictionary = await host_api.register_account(host_user, "secret123", "房主老柴")
		_expect(bool(reg_h.get("ok", false)), "Host register_account failed: %s" % str(reg_h))
		_expect(host_api.is_authenticated(), "Host BackendClient must hold access token after register")

		var reg_c: Dictionary = await client_api.register_account(guest_user, "secret456", "好友阿狐")
		_expect(bool(reg_c.get("ok", false)), "Client register_account failed: %s" % str(reg_c))
		_expect(client_api.is_authenticated(), "Client BackendClient must hold access token after register")

		var me_h: Dictionary = await host_api.fetch_me()
		_expect(bool(me_h.get("ok", false)), "Host fetch_me failed: %s" % str(me_h))
		_expect(str(host_api.current_user.get("nickname", "")) == "房主老柴", "Host fetch_me nickname mismatch")

		var bad_login: Dictionary = await bad_api.login_account(host_user, "wrong_password_999")
		_expect(not bool(bad_login.get("ok", false)), "Bad password login must fail")
		_expect(int(bad_login.get("status", 0)) == 401, "Bad password login must return HTTP 401, got %d" % int(bad_login.get("status", 0)))

		# 3. Host creates public room -> gets 6-char room code & ws_full_url -> host_online_room
		var create_res: Dictionary = await host_api.create_room({
			"name": "E2E自动化牌桌",
			"is_public": true,
			"password": "",
			"preset": "standard",
			"host_char_id": "deadpan-shiba",
			"protocol_version": NetManager.PROTOCOL_VERSION,
		})
		_expect(bool(create_res.get("ok", false)), "Host create_room failed: %s" % str(create_res))
		var create_data: Dictionary = create_res.get("data", {}) if create_res.get("data") is Dictionary else {}
		var host_room: Dictionary = create_data.get("room", {}) if create_data.get("room") is Dictionary else {}
		room_code = str(host_room.get("code", "")).strip_edges().to_upper()
		var host_ws_url: String = str(create_data.get("ws_full_url", "")).strip_edges()

		_expect(room_code.length() == 6, "Created room code must be 6 chars, got '%s'" % room_code)
		_expect(host_ws_url.begins_with("ws://") or host_ws_url.begins_with("wss://"), "Host ws_full_url invalid: '%s'" % host_ws_url)

		var host_err: Error = host_net.host_online_room(host_room, host_ws_url, host_api.current_user, "deadpan-shiba")
		_expect(host_err == OK, "host_net.host_online_room failed: err=%d" % host_err)
		_expect(host_net.is_relay_mode() and host_net.get_room_code() == room_code, "Host NetManager must report relay mode & room code")

		var host_ws_open: bool = await _wait_until(func() -> bool:
			return host_net._relay != null and host_net._relay.is_ws_open()
		, 5000)
		_expect(host_ws_open, "Host RelayTransport WS failed to open")

		# 4. Client lists public rooms -> finds Host's room -> joins by code -> join_online_room
		var list_res: Dictionary = await client_api.list_rooms({"status": "lobby"})
		_expect(bool(list_res.get("ok", false)), "Client list_rooms failed: %s" % str(list_res))
		var list_data: Dictionary = list_res.get("data", {}) if list_res.get("data") is Dictionary else {}
		var listed_rooms: Array = list_data.get("rooms", []) if list_data.get("rooms") is Array else []
		var found_host_room: bool = false
		for raw_r in listed_rooms:
			if raw_r is Dictionary and str((raw_r as Dictionary).get("code", "")).to_upper() == room_code:
				found_host_room = true
				break
		_expect(found_host_room, "Client list_rooms did not contain Host's public room %s" % room_code)

		var join_res: Dictionary = await client_api.join_room_by_code(room_code, "", "madame-foxy", NetManager.PROTOCOL_VERSION)
		_expect(bool(join_res.get("ok", false)), "Client join_room_by_code failed: %s" % str(join_res))
		var join_data: Dictionary = join_res.get("data", {}) if join_res.get("data") is Dictionary else {}
		var join_room: Dictionary = join_data.get("room", {}) if join_data.get("room") is Dictionary else {}
		var client_ws_url: String = str(join_data.get("ws_full_url", "")).strip_edges()
		_expect(client_ws_url.begins_with("ws://") or client_ws_url.begins_with("wss://"), "Client ws_full_url invalid: '%s'" % client_ws_url)

		# Track signals for steps 5..9
		var state := {
			"host_started": false,
			"client_started": false,
			"host_snap": {},
			"client_snap": {},
			"host_voice_packets": 0,
			"host_voice_bytes": 0,
			"host_voice_sender": "",
			"host_returned": false,
			"client_returned": false,
		}
		host_net.match_started.connect(func(_p: Dictionary) -> void: state["host_started"] = true)
		client_net.match_started.connect(func(_p: Dictionary) -> void: state["client_started"] = true)
		host_net.state_snapshot_received.connect(func(s: Dictionary, _e: Array) -> void: state["host_snap"] = s)
		client_net.state_snapshot_received.connect(func(s: Dictionary, _e: Array) -> void: state["client_snap"] = s)
		host_net.voice_packet_received.connect(func(sender_pid: String, pcm: PackedByteArray, _rms: float) -> void:
			state["host_voice_packets"] = int(state["host_voice_packets"]) + 1
			state["host_voice_bytes"] = pcm.size()
			state["host_voice_sender"] = sender_pid
		)
		host_net.returned_to_lobby.connect(func() -> void: state["host_returned"] = true)
		client_net.returned_to_lobby.connect(func() -> void: state["client_returned"] = true)

		var client_err: Error = client_net.join_online_room(join_room, client_ws_url, client_api.current_user, "madame-foxy")
		_expect(client_err == OK, "client_net.join_online_room failed: err=%d" % client_err)

		# 5. Wait for both WS connected & lobby synced (2 humans + 2 AI, 4 unique characters)
		var synced: bool = await _wait_until(func() -> bool:
			var hs: Array = host_net.get_lobby_seats()
			var cs: Array = client_net.get_lobby_seats()
			return (
				client_net.get_local_pid() == "p1"
				and hs.size() == 4
				and cs.size() == 4
				and bool(hs[1].get("is_human", false))
				and bool(cs[1].get("is_human", false))
			)
		, 6000)
		_expect(synced, "Host & Client did not complete WS relay lobby sync (client_pid='%s')" % client_net.get_local_pid())

		if synced:
			var seats: Array = client_net.get_lobby_seats()
			var human_count: int = 0
			var seen_chars: Dictionary = {}
			for s in seats:
				if bool(s.get("is_human", false)):
					human_count += 1
				seen_chars[str(s.get("char_id", ""))] = true
			_expect(human_count == 2, "Expected 2 humans + 2 AI in synced lobby, got %d humans" % human_count)
			_expect(seen_chars.size() == 4, "Expected 4 unique characters across seats, got %d" % seen_chars.size())

			# 6. Client toggles ready -> Host starts match -> match_started + masked snapshots on both
			client_net.request_toggle_ready()
			var ready_ok: bool = await _wait_until(func() -> bool:
				return bool(host_net.get_lobby_seats()[1].get("ready", false)) and bool(host_net.can_start_match().get("ok", false))
			, 5000)
			_expect(ready_ok, "Client ready toggle did not sync to Host over WS relay")

			host_net.bind_host_core(GameCore.new())
			_expect(host_net.start_network_match(2026), "Host start_network_match over WS relay must return true")
			var started_ok: bool = await _wait_until(func() -> bool:
				return bool(state["host_started"]) and bool(state["client_started"]) and not (state["host_snap"] as Dictionary).is_empty() and not (state["client_snap"] as Dictionary).is_empty()
			, 6000)
			_expect(started_ok, "match_started + masked snapshots did not reach both Host and Client over WS relay")

			if started_ok:
				var hbox: Dictionary = (state["host_snap"] as Dictionary).get("box", {})
				var cbox: Dictionary = (state["client_snap"] as Dictionary).get("box", {})
				_expect(str(hbox.get("actual_item", "")) != "HIDDEN", "Host merchant must see actual box item")
				_expect(str(cbox.get("actual_item", "")) == "HIDDEN", "Client unpeeked buyer must see HIDDEN box item")

				# 7. Valid turn action over WS relay (set_price -> pass)
				host_net.submit_player_action("set_price", {"price": 500, "use_swap": false})
				var priced_ok: bool = await _wait_until(func() -> bool:
					var cs: Dictionary = state["client_snap"]
					return str(cs.get("phase", "")) == "BUYER_DECISION" and int(cs.get("asking_price", 0)) == 500 and str(cs.get("current_buyer_id", "")) == "p1"
				, 5000)
				_expect(priced_ok, "Host set_price(500) did not replicate BUYER_DECISION to Client over WS relay")

				client_net.submit_player_action("pass")
				var passed_ok: bool = await _wait_until(func() -> bool:
					var cs: Dictionary = state["client_snap"]
					return str(cs.get("current_buyer_id", "")) == "p2" and int(cs.get("asking_price", 0)) == 450
				, 5000)
				_expect(passed_ok, "Client p1 pass did not advance buyer to p2 ($450) over WS relay")

				# 8. Binary voice frame delivery over WS relay
				var tone := PackedFloat32Array()
				tone.resize(VoiceChat.FRAME_SAMPLES)
				for i in range(VoiceChat.FRAME_SAMPLES):
					tone[i] = 0.5 * sin(TAU * 440.0 * float(i) / VoiceChat.SAMPLE_RATE)
				var voice_pkt: PackedByteArray = VoiceChat.encode_mulaw(tone)
				client_net.send_voice_frame(voice_pkt, 0.52)

				var voice_ok: bool = await _wait_until(func() -> bool:
					return int(state["host_voice_packets"]) >= 1
				, 5000)
				_expect(voice_ok, "Binary voice frame over WS relay failed to reach Host")
				_expect(str(state["host_voice_sender"]) == "p1", "Voice frame sender_pid expected 'p1', got '%s'" % str(state["host_voice_sender"]))
				_expect(int(state["host_voice_bytes"]) == voice_pkt.size(), "Voice frame payload size mismatch (%d vs %d)" % [int(state["host_voice_bytes"]), voice_pkt.size()])

				# 9. Host mark_match_ended + return_to_lobby -> Client receives returned_to_lobby while staying connected!
				host_net.mark_match_ended()
				_expect(not host_net.is_match_active(), "Host mark_match_ended must clear match_active")
				host_net.return_to_lobby()

				var returned_ok: bool = await _wait_until(func() -> bool:
					return bool(state["host_returned"]) and bool(state["client_returned"]) and not client_net.is_match_active()
				, 5000)
				_expect(returned_ok, "Client did not receive returned_to_lobby over WS relay")
				_expect(client_net.is_online() and client_net._relay != null and client_net._relay.is_ws_open(), "Client must remain connected to WS relay after return_to_lobby")

		# 10. Host deletes room & both leave cleanly
		if not room_code.is_empty():
			var del_res: Dictionary = await host_api.delete_room(room_code)
			_expect(bool(del_res.get("ok", false)), "Host delete_room(%s) failed: %s" % [room_code, str(del_res)])

	host_net.leave_room()
	client_net.leave_room()
	await _pump(4)

	host_api.queue_free()
	client_api.queue_free()
	bad_api.queue_free()
	host_net.queue_free()
	client_net.queue_free()
	await _pump(2)

	if _assertions < 25:
		_fail("Too few assertions executed (%d < 25)" % _assertions)

	if _failed > 0:
		printerr("GODOT_E2E_SERVER_TESTS_FAILED failures=%d assertions=%d" % [_failed, _assertions])
		quit(1)
	else:
		print("GODOT_E2E_SERVER_TESTS_PASSED assertions=%d" % _assertions)
		quit(0)
