extends SceneTree

## Headless Godot 4.3 automated verification suite for NetManager + VoiceChat + UserSettings:
## 1. Mu-law 8-bit codec roundtrip fidelity, extreme clamping & silence RMS gate.
## 2. VoiceChat headless safety, 3D spatial AudioStreamPlayer3D binding, RMS decay,
##    per-peer mute & independent volume, voice master volume, VAD threshold & device API.
## 3. UserSettings sanitization & logarithmic dB mapping.
## 4. Real ENet 127.0.0.1 loopback Host <-> Client connection:
##    - Protocol version mismatch rejection
##    - Seat assignment & lobby sync (2 humans + 2 AI)
##    - Character change sync & uniqueness guarantee + Ready validation + 3s cancellable countdown
##    - Room rule presets (`blitz`/`standard`), custom rules & `spectator_voice_isolation` sync
##    - Host-authoritative match start & anti-cheat masked snapshot validation
##    - Illegal out-of-turn action rejection & valid turn progression (set_price -> pass)
##    - Lightweight `turn_timer_updated` & `ai_cue_received` RPC delivery
##    - Emote broadcast & head-look relay over unreliable_ordered channel
##    - Live mu-law voice packet delivery + dead spectator voice isolation
##    - Post-match `mark_match_ended()` + `return_to_lobby()` keeping connection & voice alive
##    - Host `kick_peer()` kicking remote peer and reverting seat to AI

var _failed: int = 0
var _assertions: int = 0


func _fail(msg: String) -> void:
	_failed += 1
	push_error("TEST_NET_VOICE FAIL: " + msg)
	printerr("FAIL: " + msg)


func _expect(cond: bool, msg: String) -> void:
	_assertions += 1
	if not cond:
		_fail(msg)


func _pump(frames: int) -> void:
	for _i in range(frames):
		await process_frame


func _pump_ms(duration_ms: int) -> void:
	var deadline: int = Time.get_ticks_msec() + duration_ms
	while Time.get_ticks_msec() < deadline:
		OS.delay_msec(4)
		await process_frame


func _wait_until(pred: Callable, timeout_ms: int = 4000) -> bool:
	var deadline: int = Time.get_ticks_msec() + timeout_ms
	while Time.get_ticks_msec() < deadline:
		if bool(pred.call()):
			return true
		OS.delay_msec(4)
		await process_frame
	return bool(pred.call())


func _initialize() -> void:
	await process_frame
	_test_mulaw_and_rms()
	_test_user_settings_and_log_db()
	_test_session_store()
	_test_relay_binary_framing()
	await _test_voice_chat_headless_and_3d()
	await _test_enet_loopback()

	if _assertions < 115:
		_fail("Too few assertions executed (%d < 115); test aborted early" % _assertions)

	if _failed > 0:
		printerr("GODOT_NET_VOICE_TESTS_FAILED failures=%d assertions=%d" % [_failed, _assertions])
		quit(1)
	else:
		print("GODOT_NET_VOICE_TESTS_PASSED assertions=%d" % _assertions)
		quit(0)


# --- 1. Mu-Law Codec Fidelity & Silence RMS Gate ---

func _test_mulaw_and_rms() -> void:
	# Silence check
	var silence := PackedFloat32Array()
	silence.resize(VoiceChat.FRAME_SAMPLES)
	silence.fill(0.0)
	_expect(is_equal_approx(VoiceChat.compute_rms(silence), 0.0), "Silence RMS must be 0.0")

	var enc_sil: PackedByteArray = VoiceChat.encode_mulaw(silence)
	_expect(enc_sil.size() == VoiceChat.FRAME_SAMPLES, "Encoded silence must be 480 bytes (1 byte/sample)")
	var dec_sil: PackedFloat32Array = VoiceChat.decode_mulaw(enc_sil)
	_expect(dec_sil.size() == VoiceChat.FRAME_SAMPLES, "Decoded silence must be 480 samples")
	var max_sil_err: float = 0.0
	for s in dec_sil:
		max_sil_err = maxf(max_sil_err, absf(s))
	_expect(max_sil_err == 0.0, "Silence mu-law roundtrip must remain exact 0.0, got %.6f" % max_sil_err)

	# 440 Hz sine wave roundtrip fidelity
	var sine := PackedFloat32Array()
	sine.resize(VoiceChat.FRAME_SAMPLES)
	for i in range(VoiceChat.FRAME_SAMPLES):
		sine[i] = 0.5 * sin(TAU * 440.0 * float(i) / VoiceChat.SAMPLE_RATE)

	var in_rms: float = VoiceChat.compute_rms(sine)
	_expect(absf(in_rms - (0.5 / sqrt(2.0))) < 0.015, "Sine RMS expected ~0.3535, got %.4f" % in_rms)

	var enc_sine: PackedByteArray = VoiceChat.encode_mulaw(sine)
	_expect(enc_sine.size() == VoiceChat.FRAME_SAMPLES, "Encoded sine must be 480 bytes")
	var dec_sine: PackedFloat32Array = VoiceChat.decode_mulaw(enc_sine)
	_expect(dec_sine.size() == VoiceChat.FRAME_SAMPLES, "Decoded sine must be 480 floats")

	var max_err: float = 0.0
	var sq_err: float = 0.0
	for i in range(VoiceChat.FRAME_SAMPLES):
		var d: float = absf(sine[i] - dec_sine[i])
		max_err = maxf(max_err, d)
		sq_err += d * d
	var rms_err: float = sqrt(sq_err / float(VoiceChat.FRAME_SAMPLES))
	var out_rms: float = VoiceChat.compute_rms(dec_sine)
	_expect(max_err < 0.03, "Mu-law max sample error too high: %.5f" % max_err)
	_expect(rms_err < 0.015, "Mu-law RMS error too high: %.5f" % rms_err)
	_expect(absf(out_rms - in_rms) < 0.02, "Decoded sine RMS drifted: in=%.4f out=%.4f" % [in_rms, out_rms])

	# Extreme bounds & clamping check
	var extremes := PackedFloat32Array([-1.5, -1.0, -0.05, 0.0, 0.05, 1.0, 1.5])
	var dec_ext: PackedFloat32Array = VoiceChat.decode_mulaw(VoiceChat.encode_mulaw(extremes))
	_expect(absf(dec_ext[0] + 1.0) < 0.01 and absf(dec_ext[1] + 1.0) < 0.01, "Negative extreme clamping failed")
	_expect(dec_ext[3] == 0.0, "Zero extreme failed")
	_expect(absf(dec_ext[5] - 1.0) < 0.01 and absf(dec_ext[6] - 1.0) < 0.01, "Positive extreme clamping failed")


# --- 2. UserSettings & Logarithmic Volume Mapping ---

func _test_user_settings_and_log_db() -> void:
	var defs: Dictionary = UserSettings.get_defaults()
	_expect(defs.size() == 12, "UserSettings.DEFAULTS must have 12 keys, found %d" % defs.size())
	_expect(str(defs.get("voice_mode", "")) == "vad", "UserSettings default voice_mode must be 'vad'")
	_expect(str(defs.get("language", "x")) == "", "UserSettings default language must be '' (auto)")
	var clean: Dictionary = UserSettings.sanitize({
		"master_vol": 9.0,
		"sfx_vol": -2.0,
		"mouse_sensitivity": 5.0,
		"voice_mode": "open",
		"window_mode": "invalid",
		"language": "fr",
	})
	_expect(str(clean.get("language", "x")) == "", "invalid language must fall back to '' (auto)")
	_expect(str(UserSettings.sanitize({"language": "en"}).get("language", "")) == "en", "language 'en' must be preserved")
	_expect(str(UserSettings.sanitize({"language": "zh"}).get("language", "")) == "zh", "language 'zh' must be preserved")
	_expect(is_equal_approx(float(clean["master_vol"]), 1.0), "master_vol must clamp to 1.0")
	_expect(is_equal_approx(float(clean["sfx_vol"]), 0.0), "sfx_vol must clamp to 0.0")
	_expect(is_equal_approx(float(clean["mouse_sensitivity"]), 2.5), "mouse_sensitivity must clamp to 2.5")
	_expect(str(clean["voice_mode"]) == "vad", "voice_mode 'open' must normalize to 'vad'")
	_expect(str(clean["window_mode"]) == "windowed", "invalid window_mode must fall back to 'windowed'")
	_expect(is_equal_approx(UserSettings.linear_to_log_db(0.0), -80.0), "linear_to_log_db(0.0) must be -80 dB")
	_expect(is_equal_approx(UserSettings.linear_to_log_db(1.0), 0.0), "linear_to_log_db(1.0) must be 0 dB")
	_expect(UserSettings.linear_to_log_db(0.5) < -5.5 and UserSettings.linear_to_log_db(0.5) > -6.5, "linear_to_log_db(0.5) must be ~-6.02 dB")


# --- 2B. SessionStore Persistence, URL Normalization & WS Conversion ---

func _test_session_store() -> void:
	var test_path: String = "user://test_session_store_unit.cfg"
	var abs_path: String = ProjectSettings.globalize_path(test_path)
	if FileAccess.file_exists(test_path):
		DirAccess.remove_absolute(abs_path)

	# URL normalization
	_expect(SessionStore.normalize_server_url("127.0.0.1:8080/") == "http://127.0.0.1:8080", "normalize_server_url must prepend http:// and trim trailing slash")
	_expect(SessionStore.normalize_server_url("HTTPS://bar.example.com///") == "https://bar.example.com", "normalize_server_url must preserve https:// and strip slashes")
	_expect(SessionStore.normalize_server_url("wss://relay.example.com/") == "https://relay.example.com", "normalize_server_url must normalize wss:// to https://")
	_expect(SessionStore.normalize_server_url("") == SessionStore.DEFAULT_SERVER_URL, "normalize_server_url empty input must fall back to default")

	# http_to_ws_url conversion
	_expect(
		SessionStore.http_to_ws_url("http://127.0.0.1:8080/", "/ws/rooms/A7K9P2?token=abc") == "ws://127.0.0.1:8080/ws/rooms/A7K9P2?token=abc",
		"http_to_ws_url http->ws failed"
	)
	_expect(
		SessionStore.http_to_ws_url("https://bar.example.com/", "ws/rooms/B3M8Q5?token=xyz") == "wss://bar.example.com/ws/rooms/B3M8Q5?token=xyz",
		"http_to_ws_url https->wss failed"
	)
	_expect(
		SessionStore.http_to_ws_url("http://127.0.0.1:8080", "wss://custom.host/ws/rooms/X") == "wss://custom.host/ws/rooms/X",
		"http_to_ws_url absolute wss passthrough failed"
	)

	# Save & load roundtrip
	var save_err: int = SessionStore.save_session({
		"server_url": "https://tavern.example.com/",
		"access_token": "tok_secret_123",
		"remember_me": true,
		"user_id": "u_42",
		"username": "shiba_boss",
		"nickname": "柴探长",
		"tag": "4821",
		"preferred_char_id": "madame-foxy",
	}, test_path)
	_expect(save_err == OK, "SessionStore.save_session must return OK")

	var loaded: Dictionary = SessionStore.load_session(test_path)
	_expect(str(loaded["server_url"]) == "https://tavern.example.com", "SessionStore loaded server_url mismatch")
	_expect(str(loaded["access_token"]) == "tok_secret_123", "SessionStore loaded access_token mismatch")
	_expect(bool(loaded["remember_me"]) == true, "SessionStore loaded remember_me mismatch")
	_expect(str(loaded["username"]) == "shiba_boss" and str(loaded["nickname"]) == "柴探长" and str(loaded["tag"]) == "4821", "SessionStore loaded user fields mismatch")
	_expect(str(loaded["preferred_char_id"]) == "madame-foxy", "SessionStore loaded preferred_char_id mismatch")

	# clear_auth must wipe credentials while preserving server_url & preferred_char_id
	var cleared: Dictionary = SessionStore.clear_auth(test_path)
	_expect(str(cleared["access_token"]).is_empty() and str(cleared["user_id"]).is_empty() and str(cleared["username"]).is_empty(), "SessionStore.clear_auth must wipe auth fields")
	_expect(str(cleared["server_url"]) == "https://tavern.example.com", "SessionStore.clear_auth must preserve server_url")
	_expect(str(cleared["preferred_char_id"]) == "madame-foxy", "SessionStore.clear_auth must preserve preferred_char_id")

	# Invalid char_id sanitization
	var sanitized: Dictionary = SessionStore.sanitize({"preferred_char_id": "nonexistent-char"})
	_expect(str(sanitized["preferred_char_id"]) == SessionStore.DEFAULT_CHAR_ID, "SessionStore.sanitize must fall back invalid preferred_char_id to default")

	if FileAccess.file_exists(test_path):
		DirAccess.remove_absolute(abs_path)


# --- 2C. RelayTransport Static Binary Wire Codecs (Voice 0x01 & Look 0x02) ---

func _test_relay_binary_framing() -> void:
	# Voice 0x01 framing roundtrip
	var payload := PackedByteArray([0x10, 0x22, 0x7F, 0x80, 0xFE, 0x01])
	var vframe: PackedByteArray = RelayTransport.encode_voice_frame(2, 0.75, payload)
	_expect(vframe.size() == RelayTransport.VOICE_HEADER_SIZE + payload.size(), "RelayTransport voice frame byte length mismatch")
	_expect(int(vframe[0]) == RelayTransport.FRAME_VOICE and int(vframe[1]) == 2, "RelayTransport voice frame header bytes mismatch")

	var vdec: Dictionary = RelayTransport.decode_voice_frame(vframe)
	_expect(bool(vdec.get("ok", false)), "RelayTransport.decode_voice_frame must decode valid frame")
	_expect(int(vdec.get("seat_idx", -1)) == 2, "RelayTransport decoded voice seat_idx mismatch")
	_expect(absf(float(vdec.get("rms", 0.0)) - 0.75) < 0.0002, "RelayTransport decoded voice rms drifted: %.5f" % float(vdec.get("rms", 0.0)))
	_expect((vdec.get("mulaw", PackedByteArray()) as PackedByteArray) == payload, "RelayTransport decoded voice mulaw payload mismatch")

	# Reject truncated & wrong-type voice frames
	_expect(RelayTransport.decode_voice_frame(PackedByteArray([0x01, 0x00, 0x00])).is_empty(), "Truncated voice frame must be rejected")
	_expect(RelayTransport.decode_voice_frame(PackedByteArray([0x02, 0x00, 0x00, 0x00, 0xAA])).is_empty(), "Wrong-type voice frame must be rejected")

	# Head-look 0x02 framing roundtrip (10 bytes exact)
	var lframe: PackedByteArray = RelayTransport.encode_look_frame(3, -0.45, 0.22)
	_expect(lframe.size() == RelayTransport.LOOK_FRAME_SIZE, "RelayTransport look frame must be exactly 10 bytes")
	_expect(int(lframe[0]) == RelayTransport.FRAME_LOOK and int(lframe[1]) == 3, "RelayTransport look frame header mismatch")

	var ldec: Dictionary = RelayTransport.decode_look_frame(lframe)
	_expect(bool(ldec.get("ok", false)), "RelayTransport.decode_look_frame must decode valid frame")
	_expect(int(ldec.get("seat_idx", -1)) == 3, "RelayTransport decoded look seat_idx mismatch")
	_expect(absf(float(ldec.get("yaw", 0.0)) + 0.45) < 0.0002, "RelayTransport decoded look yaw mismatch")
	_expect(absf(float(ldec.get("pitch", 0.0)) - 0.22) < 0.0002, "RelayTransport decoded look pitch mismatch")

	# Reject wrong-length & wrong-type look frames
	_expect(RelayTransport.decode_look_frame(PackedByteArray([0x02, 0x00, 0x00, 0x00])).is_empty(), "Short look frame must be rejected")
	_expect(RelayTransport.decode_look_frame(vframe).is_empty(), "Voice frame must be rejected by decode_look_frame")


# --- 3. VoiceChat Headless Safety, Spatial Binding, Per-Peer Mute/Volume & RMS Decay ---

func _test_voice_chat_headless_and_3d() -> void:
	var holder := Node3D.new()
	holder.name = "VoiceTestHolder"
	root.add_child(holder)

	var head_p1 := Node3D.new()
	head_p1.name = "HeadP1"
	head_p1.position = Vector3(-1.5, 1.4, 0.0)
	holder.add_child(head_p1)

	var vc := VoiceChat.new()
	vc.name = "VoiceChatUnit"
	holder.add_child(vc)
	await _pump(2)

	_expect(vc.get_mic_mode() == "open", "VoiceChat default mic mode must be 'open' (continuous VAD)")
	vc.set_mic_mode("ptt")
	_expect(vc.get_mic_mode() == "ptt", "Mic mode should be ptt")
	vc.set_ptt_active(true)
	_expect(vc.is_ptt_active(), "PTT active flag should be true")
	vc.set_muted(true)
	_expect(vc.is_muted() and not vc.is_speaking(), "Muted VoiceChat must report not speaking")
	vc.set_muted(false)
	vc.set_mic_mode("vad")
	_expect(vc.get_mic_mode() == "open", "Mic mode 'vad' should normalize to open")
	vc.set_vad_threshold(0.075)
	_expect(is_equal_approx(vc.get_vad_threshold(), 0.075), "VAD threshold getter/setter mismatch")

	# Headless safe input device query/selection
	var _devs: PackedStringArray = vc.get_input_devices()
	vc.set_input_device("")

	vc.bind_remote_speakers({"p1": head_p1})
	var found_p3d: AudioStreamPlayer3D = null
	for ch in head_p1.get_children():
		if ch is AudioStreamPlayer3D:
			found_p3d = ch as AudioStreamPlayer3D
	_expect(found_p3d != null, "bind_remote_speakers must attach an AudioStreamPlayer3D to seat head Node3D")

	# Voice master & per-peer volume controls
	vc.set_voice_master_volume(0.8)
	_expect(is_equal_approx(vc.get_voice_master_volume(), 0.8), "voice_master_volume getter/setter mismatch")
	vc.set_peer_volume(1, 0.5)
	_expect(is_equal_approx(vc.get_peer_volume(1), 0.5), "peer_volume getter/setter mismatch")
	if found_p3d != null:
		_expect(found_p3d.volume_db < -6.0 and found_p3d.volume_db > -10.0, "Effective 3D speaker dB should reflect 0.8*0.5=0.4 (~-7.96 dB), got %.2f" % found_p3d.volume_db)

	var rms_events: Array = []
	vc.speaker_rms_changed.connect(func(pid: String, rms: float) -> void:
		rms_events.append({"pid": pid, "rms": rms})
	)

	var tone := PackedFloat32Array()
	tone.resize(VoiceChat.FRAME_SAMPLES)
	for i in range(VoiceChat.FRAME_SAMPLES):
		tone[i] = 0.6 * sin(TAU * 320.0 * float(i) / VoiceChat.SAMPLE_RATE)
	var pkt: PackedByteArray = VoiceChat.encode_mulaw(tone)

	# Per-peer mute must suppress RMS & playback
	vc.set_peer_muted(1, true)
	_expect(vc.is_peer_muted(1) and bool(vc.get_muted_peers().get(1, false)), "Peer 1 must be marked muted")
	vc.receive_voice_packet("p1", pkt, 0.65)
	_expect(vc.get_speaker_rms("p1") == 0.0, "Muted peer p1 must not raise speaker RMS")

	# Unmute peer 1 -> packet raises RMS normally
	vc.set_peer_muted(1, false)
	_expect(not vc.is_peer_muted(1), "Peer 1 must be unmuted")
	vc.receive_voice_packet("p1", pkt, 0.42)
	_expect(vc.get_speaker_rms("p1") >= 0.4, "receive_voice_packet must raise speaker RMS")
	_expect(not rms_events.is_empty() and str(rms_events[rms_events.size() - 1]["pid"]) == "p1", "speaker_rms_changed must fire for p1")

	# Step decay manually so headless test doesn't depend on wall-clock delta jitter
	for _i in range(45):
		vc._decay_remote_rms(0.05)
	_expect(vc.get_speaker_rms("p1") == 0.0, "Remote speaker RMS must decay smoothly to 0.0")

	vc.unbind_remote_speakers()
	await _pump(2)
	holder.free()


# --- 4. Real ENet 127.0.0.1 Loopback Host <-> Client Verification ---

func _test_enet_loopback() -> void:
	var host_branch := Node.new()
	host_branch.name = "HostBranch"
	root.add_child(host_branch)

	var client_branch := Node.new()
	client_branch.name = "ClientBranch"
	root.add_child(client_branch)

	var bad_branch := Node.new()
	bad_branch.name = "BadProtoBranch"
	root.add_child(bad_branch)
	await process_frame

	_expect(host_branch.is_inside_tree() and client_branch.is_inside_tree(), "HostBranch and ClientBranch must enter SceneTree before set_multiplayer")
	var host_path: NodePath = host_branch.get_path()
	var client_path: NodePath = client_branch.get_path()
	var bad_path: NodePath = bad_branch.get_path()

	# Give Host, Client & BadProtoClient isolated SceneMultiplayer instances on identical relative RPC paths ("NetManager")
	var host_mp := SceneMultiplayer.new()
	host_mp.root_path = host_path
	set_multiplayer(host_mp, host_path)

	var client_mp := SceneMultiplayer.new()
	client_mp.root_path = client_path
	set_multiplayer(client_mp, client_path)

	var bad_mp := SceneMultiplayer.new()
	bad_mp.root_path = bad_path
	set_multiplayer(bad_mp, bad_path)

	var host_net := NetManager.new()
	host_net.name = "NetManager"
	host_branch.add_child(host_net)

	var client_net := NetManager.new()
	client_net.name = "NetManager"
	client_branch.add_child(client_net)

	var bad_net := NetManager.new()
	bad_net.name = "NetManager"
	bad_net._protocol_version_override = "0.0.1-mismatch"
	bad_branch.add_child(bad_net)

	var host_voice := VoiceChat.new()
	host_voice.name = "HostVoice"
	host_branch.add_child(host_voice)
	host_voice.bind_network(host_net)

	var client_voice := VoiceChat.new()
	client_voice.name = "ClientVoice"
	client_branch.add_child(client_voice)
	client_voice.bind_network(client_net)

	await _pump(2)

	# Pick an available loopback port
	var test_port: int = 24589
	var host_err: int = ERR_CANT_CREATE
	for offset in range(12):
		test_port = 24589 + offset
		host_err = host_net.host_room("房主老柴", "deadpan-shiba", test_port)
		if host_err == OK:
			break
	_expect(host_err == OK, "Host failed to bind ENet loopback server, err=%d" % host_err)
	_expect(host_net.is_online() and host_net.is_room_host(), "Host state flags should be online + room_host")
	_expect(host_net.get_local_pid() == "p0" and host_net.get_local_seat() == 0, "Host must own seat 0 / p0")
	_expect(host_net.get_protocol_version() == NetManager.PROTOCOL_VERSION, "Protocol version mismatch")
	_expect(not host_net.get_local_ip().is_empty(), "get_local_ip must return non-empty address")

	# 4A. Protocol Version Mismatch Rejection Test
	var bad_state := {"rejected": ""}
	bad_net.action_rejected.connect(func(r: String) -> void: bad_state["rejected"] = r)
	var bad_join_err: int = bad_net.join_room("127.0.0.1", test_port, "旧版玩家", "don-porky")
	_expect(bad_join_err == OK, "BadProtocolClient failed to initiate join")
	var bad_rejected: bool = await _wait_until(func() -> bool:
		return not str(bad_state["rejected"]).is_empty() and not bad_net.is_online()
	, 3000)
	_expect(bad_rejected, "Host must reject and disconnect client with mismatched protocol version (online=%s, reason='%s')" % [str(bad_net.is_online()), str(bad_state["rejected"])])
	var rej_str: String = str(bad_state["rejected"])
	_expect(rej_str.contains("版本") or rej_str.to_lower().contains("version"), "Protocol rejection reason should mention version mismatch, got: %s" % rej_str)
	bad_net.leave_room()
	await _pump(4)

	# Track signals for valid Host <-> Client flow
	var state := {
		"host_lobby": [],
		"client_lobby": [],
		"client_room_snap": {},
		"host_countdown": -1,
		"client_countdown": -1,
		"host_returned": false,
		"client_returned": false,
		"client_timer": {"rem": -1.0, "phase": -1},
		"client_ai_cue": {},
		"host_started": false,
		"client_started": false,
		"host_snap": {},
		"client_snap": {},
		"client_events": [],
		"client_rejected": "",
		"host_emote": {},
		"client_emote": {},
		"host_look": {},
		"host_voice_packets": 0,
		"host_voice_bytes": 0,
		"host_voice_rms_seen": 0.0,
	}

	host_net.lobby_updated.connect(func(seats: Array) -> void: state["host_lobby"] = seats)
	client_net.lobby_updated.connect(func(seats: Array) -> void: state["client_lobby"] = seats)
	client_net.room_state_changed.connect(func(snap: Dictionary) -> void: state["client_room_snap"] = snap)
	host_net.countdown_changed.connect(func(sec: int) -> void: state["host_countdown"] = sec)
	client_net.countdown_changed.connect(func(sec: int) -> void: state["client_countdown"] = sec)
	host_net.returned_to_lobby.connect(func() -> void: state["host_returned"] = true)
	client_net.returned_to_lobby.connect(func() -> void: state["client_returned"] = true)
	client_net.turn_timer_updated.connect(func(rem: float, ph: int) -> void: state["client_timer"] = {"rem": rem, "phase": ph})
	client_net.ai_cue_received.connect(func(kind: String, pid: int, payload: String) -> void:
		state["client_ai_cue"] = {"kind": kind, "pid": pid, "payload": payload}
	)
	host_net.match_started.connect(func(_p: Dictionary) -> void: state["host_started"] = true)
	client_net.match_started.connect(func(_p: Dictionary) -> void: state["client_started"] = true)
	host_net.state_snapshot_received.connect(func(s: Dictionary, _e: Array) -> void: state["host_snap"] = s)
	client_net.state_snapshot_received.connect(func(s: Dictionary, e: Array) -> void:
		state["client_snap"] = s
		state["client_events"] = e
	)
	client_net.action_rejected.connect(func(r: String) -> void: state["client_rejected"] = r)
	host_net.remote_emote_received.connect(func(pid: String, eid: String, yaw: float) -> void:
		state["host_emote"] = {"pid": pid, "emote": eid, "yaw": yaw}
	)
	client_net.remote_emote_received.connect(func(pid: String, eid: String, yaw: float) -> void:
		state["client_emote"] = {"pid": pid, "emote": eid, "yaw": yaw}
	)
	host_net.remote_look_received.connect(func(pid: String, yaw: float, pitch: float) -> void:
		state["host_look"] = {"pid": pid, "yaw": yaw, "pitch": pitch}
	)
	host_net.voice_packet_received.connect(func(pid: String, pcm: PackedByteArray, _rms: float) -> void:
		if pid == "p1":
			state["host_voice_packets"] = int(state["host_voice_packets"]) + 1
			state["host_voice_bytes"] = pcm.size()
	)
	host_voice.speaker_rms_changed.connect(func(pid: String, rms: float) -> void:
		if pid == "p1":
			state["host_voice_rms_seen"] = maxf(float(state["host_voice_rms_seen"]), rms)
	)

	# 4B. Valid Client joins Host over 127.0.0.1
	var join_err: int = client_net.join_room("127.0.0.1", test_port, "好友狐狸", "madame-foxy")
	_expect(join_err == OK, "Client failed to initiate ENet join_room, err=%d" % join_err)

	var joined: bool = await _wait_until(func() -> bool:
		return client_net.get_local_pid() == "p1" and (state["client_lobby"] as Array).size() == 4
	, 4000)
	_expect(joined, "Client did not connect & receive seat p1 + 4-seat lobby sync over 127.0.0.1")

	if joined:
		var cseats: Array = client_net.get_lobby_seats()
		_expect(bool(cseats[0]["is_human"]) and bool(cseats[0]["is_host"]), "Seat 0 must be human host")
		_expect(bool(cseats[1]["is_human"]) and str(cseats[1]["name"]) == "好友狐狸", "Seat 1 must be human client")
		_expect(not bool(cseats[2]["is_human"]) and not bool(cseats[3]["is_human"]), "Seats 2 & 3 must auto-fill as AI")
		_expect(str(cseats[1]["char_id"]) == "madame-foxy", "Client requested char_id madame-foxy should be assigned")

		# 4C. Ready validation & 3s countdown cancellation
		var pre_check: Dictionary = host_net.can_start_match()
		_expect(not bool(pre_check["ok"]), "Host can_start_match must be false before client is ready")
		host_net.request_start_countdown()
		_expect(int(state["host_countdown"]) <= 0, "Countdown must not start while a human peer is unready")

		# Character switch sync & uniqueness check
		client_net.request_change_character("clucky")
		var char_synced: bool = await _wait_until(func() -> bool:
			var hs: Array = host_net.get_lobby_seats()
			var cs: Array = client_net.get_lobby_seats()
			return str(hs[1]["char_id"]) == "clucky" and str(cs[1]["char_id"]) == "clucky"
		, 2500)
		_expect(char_synced, "Character change to clucky did not sync between Host and Client")

		var seen_chars: Dictionary = {}
		for s in host_net.get_lobby_seats():
			seen_chars[str(s["char_id"])] = true
		_expect(seen_chars.size() == 4, "All 4 lobby seats must retain 4 distinct characters after swap")

		# Ready toggle sync -> start 3s countdown -> cancel on unready!
		client_net.request_toggle_ready()
		var ready_synced: bool = await _wait_until(func() -> bool:
			return bool(host_net.get_lobby_seats()[1]["ready"]) and bool(client_net.get_lobby_seats()[1]["ready"])
		, 2500)
		_expect(ready_synced, "Ready toggle did not sync between Host and Client")
		_expect(bool(host_net.can_start_match()["ok"]), "Host can_start_match must be true once all human peers ready")

		host_net.request_start_countdown()
		var cd_started: bool = await _wait_until(func() -> bool:
			return int(state["host_countdown"]) == 3 and int(state["client_countdown"]) == 3
		, 2500)
		_expect(cd_started, "3s start countdown did not broadcast to Host and Client")

		client_net.request_toggle_ready()  # Client unreadies -> countdown MUST auto-cancel!
		var cd_cancelled: bool = await _wait_until(func() -> bool:
			return int(state["host_countdown"]) == 0 and int(state["client_countdown"]) == 0 and not bool(host_net.get_lobby_seats()[1]["ready"])
		, 2500)
		_expect(cd_cancelled, "Client unreadying during countdown must abort countdown to 0")

		# Re-ready and test Host manual cancel_start_countdown
		client_net.request_toggle_ready()
		await _wait_until(func() -> bool: return bool(host_net.get_lobby_seats()[1]["ready"]), 2500)
		host_net.request_start_countdown()
		await _wait_until(func() -> bool: return int(state["client_countdown"]) == 3, 2500)
		host_net.cancel_start_countdown("房主临时取消")
		var cd_manual_cancel: bool = await _wait_until(func() -> bool:
			return int(state["host_countdown"]) == 0 and int(state["client_countdown"]) == 0
		, 2500)
		_expect(cd_manual_cancel, "Host cancel_start_countdown did not reset countdown to 0 on Client")

		# 4D. Room rule presets & spectator_voice_isolation sync
		host_net.apply_rule_preset("blitz")
		var blitz_synced: bool = await _wait_until(func() -> bool:
			var r: Dictionary = client_net.get_room_rules()
			return client_net.get_rule_preset() == "blitz" and int(r.get("rounds_per_night", 0)) == 2 and int(r.get("starting_chips", 0)) == 800
		, 2500)
		_expect(blitz_synced, "Blitz preset did not sync to Client")
		_expect(not bool(host_net.get_lobby_seats()[1]["ready"]), "Changing core room rules must reset client ready flag")

		host_net.set_room_rules({"cheat_cards_enabled": false, "spectator_voice_isolation": true})
		var custom_synced: bool = await _wait_until(func() -> bool:
			var r: Dictionary = client_net.get_room_rules()
			return client_net.get_rule_preset() == "custom" and not bool(r.get("cheat_cards_enabled", true)) and bool(r.get("spectator_voice_isolation", false)) and client_net.spectator_voice_isolation
		, 2500)
		_expect(custom_synced, "Custom rules + spectator_voice_isolation did not sync to Client")

		# Restore standard preset (cheat cards enabled, spectator_voice_isolation false) for full match test
		host_net.set_spectator_voice_isolation(false)
		host_net.apply_rule_preset("standard")
		await _wait_until(func() -> bool:
			return client_net.get_rule_preset() == "standard" and not client_net.spectator_voice_isolation
		, 2500)
		client_net.request_toggle_ready()
		await _wait_until(func() -> bool: return bool(host_net.get_lobby_seats()[1]["ready"]), 2500)

		# 4E. Start network match & verify anti-cheat masked snapshot!
		_expect(host_net.start_network_match(2026), "Host start_network_match must return true")
		var started: bool = await _wait_until(func() -> bool:
			return bool(state["host_started"]) and bool(state["client_started"]) and not (state["client_snap"] as Dictionary).is_empty()
		, 3000)
		_expect(started, "Match start & initial snapshots failed to reach Client")

		if started:
			var hsnap: Dictionary = state["host_snap"]
			var csnap: Dictionary = state["client_snap"]

			# Host is p0 (merchant) -> must see actual box item; Client is p1 (buyer, unpeeked) -> MUST see HIDDEN!
			var hbox: Dictionary = hsnap.get("box", {})
			var cbox: Dictionary = csnap.get("box", {})
			var h_item: String = str(hbox.get("actual_item", hsnap.get("box_content", "")))
			var c_item: String = str(cbox.get("actual_item", csnap.get("box_content", "")))
			_expect(h_item != "" and h_item != "HIDDEN", "Merchant p0 should see actual box item, got: %s" % h_item)
			_expect(c_item == "HIDDEN", "Anti-cheat violation: unpeeked client p1 saw box item: %s" % c_item)

			# Client snapshot MUST NOT expose host p0's bullet_slot or private cheat card types!
			var cplayers: Array = csnap.get("players", [])
			_expect(cplayers.size() == 4, "Client snapshot must contain 4 players")
			if cplayers.size() == 4:
				var p0_view: Dictionary = cplayers[0]
				var p1_view: Dictionary = cplayers[1]
				_expect(int(p0_view.get("bullet_slot", -1)) == -1, "Anti-cheat violation: bullet_slot leaked to client!")
				_expect(int(p1_view.get("bullet_slot", -1)) == -1, "Anti-cheat violation: own bullet_slot leaked to client!")
				var p0_cards: Array = p0_view.get("cheat_cards", [])
				for card in p0_cards:
					_expect(str(card) == "HIDDEN", "Anti-cheat violation: p0 card leaked to p1: %s" % str(card))
				var p1_cards: Array = p1_view.get("cheat_cards", [])
				_expect(p1_cards.size() >= 1 and str(p1_cards[0]) != "HIDDEN", "Client p1 must see its own cheat card")

			# Verify client-side GameCore hydration from Host masked snapshot
			var client_mirror := GameCore.new()
			_expect(client_mirror.apply_network_snapshot(csnap), "Client GameCore.apply_network_snapshot must succeed")
			_expect(client_mirror.phase == "MERCHANT_PEEK_AND_PRICE", "Hydrated client phase mismatch")
			_expect(str(client_mirror.box.get("actual_item", "")) == "HIDDEN", "Hydrated client box item must remain HIDDEN")

			# Anti-cheat event check: CARDS_DEALT must mask p0's dealt card in p1's event stream!
			for ev in state["client_events"]:
				if str(ev.get("type", "")) == "CARDS_DEALT":
					for d in ev.get("deals", []):
						if str(d.get("pid", "")) == "p0":
							_expect(str(d.get("card_type", "")) == "HIDDEN", "Anti-cheat violation: CARDS_DEALT leaked p0 card to p1")

			# Lightweight turn_timer_updated & ai_cue_received RPC delivery
			host_net.broadcast_turn_timer(11.5, 2)
			host_net.broadcast_ai_cue("roulette_stage", 2, "aim_temple")
			var timer_ok: bool = await _wait_until(func() -> bool:
				var ct: Dictionary = state["client_timer"]
				return absf(float(ct.get("rem", -1.0)) - 11.5) < 0.01 and int(ct.get("phase", -1)) == 2
			, 2500)
			_expect(timer_ok, "Lightweight broadcast_turn_timer RPC failed to reach Client (got=%s)" % str(state["client_timer"]))
			var cue_ok: bool = await _wait_until(func() -> bool:
				var cc: Dictionary = state["client_ai_cue"]
				return str(cc.get("kind", "")) == "roulette_stage" and int(cc.get("pid", -1)) == 2 and str(cc.get("payload", "")) == "aim_temple"
			, 2500)
			_expect(cue_ok, "Lightweight broadcast_ai_cue RPC failed to reach Client (got=%s)" % str(state["client_ai_cue"]))

			# Anti-cheat turn authority check: Client p1 tries illegal set_price on Host's turn
			state["client_rejected"] = ""
			client_net.submit_player_action("set_price", {"price": 200})
			var rejected: bool = await _wait_until(func() -> bool:
				return not str(state["client_rejected"]).is_empty()
			, 2500)
			_expect(rejected, "Host must reject out-of-turn set_price from non-merchant client p1")
			_expect(host_net.host_core.phase == "MERCHANT_PEEK_AND_PRICE", "Illegal action must not mutate Host phase")

			# Valid Host set_price -> Client receives BUYER_DECISION for p1 at $500
			host_net.submit_player_action("set_price", {"price": 500, "use_swap": false})
			var priced_ok: bool = await _wait_until(func() -> bool:
				var s: Dictionary = state["client_snap"]
				return str(s.get("phase", "")) == "BUYER_DECISION" and int(s.get("asking_price", 0)) == 500 and str(s.get("current_buyer_id", "")) == "p1"
			, 2500)
			_expect(priced_ok, "Host set_price(500) did not replicate BUYER_DECISION to Client p1")

			# Valid Client p1 pass -> advances buyer to p2 & drops price to $450
			client_net.submit_player_action("pass")
			var passed_ok: bool = await _wait_until(func() -> bool:
				var s: Dictionary = state["client_snap"]
				return str(s.get("current_buyer_id", "")) == "p2" and int(s.get("asking_price", 0)) == 450
			, 2500)
			_expect(passed_ok, "Client p1 pass did not advance buyer to p2 with $450 asking price")

			# Remote emote broadcast (both Client -> Host and Host -> Client)
			client_net.send_emote("slam_point", 0.75)
			host_net.send_emote("coin_flip", -0.40)
			var emotes_ok: bool = await _wait_until(func() -> bool:
				var he: Dictionary = state["host_emote"]
				var ce: Dictionary = state["client_emote"]
				return str(he.get("emote", "")) == "slam_point" and str(ce.get("emote", "")) == "coin_flip"
			, 2500)
			_expect(emotes_ok, "Emote RPC broadcast failed in loopback (he=%s ce=%s)" % [str(state["host_emote"]), str(state["client_emote"])])
			if emotes_ok:
				_expect(str(state["host_emote"]["pid"]) == "p1" and absf(float(state["host_emote"]["yaw"]) - 0.75) < 0.01, "Host received wrong emote payload")
				_expect(str(state["client_emote"]["pid"]) == "p0" and absf(float(state["client_emote"]["yaw"]) + 0.40) < 0.01, "Client received wrong emote payload")

			# Head-look relay (Client -> Host)
			client_net.send_look(0.35, -0.12)
			var look_ok: bool = await _wait_until(func() -> bool:
				return str((state["host_look"] as Dictionary).get("pid", "")) == "p1"
			, 2500)
			_expect(look_ok, "Head-look RPC relay failed in loopback")

			# Voice packet delivery (Client -> Host + VoiceChat RMS integration)
			var voice_tone := PackedFloat32Array()
			voice_tone.resize(VoiceChat.FRAME_SAMPLES)
			for i in range(VoiceChat.FRAME_SAMPLES):
				voice_tone[i] = 0.55 * sin(TAU * 440.0 * float(i) / VoiceChat.SAMPLE_RATE)
			var voice_pkt: PackedByteArray = VoiceChat.encode_mulaw(voice_tone)
			client_net.send_voice_packet(voice_pkt, 0.48)

			var voice_ok: bool = await _wait_until(func() -> bool:
				return int(state["host_voice_packets"]) >= 1 and float(state["host_voice_rms_seen"]) > 0.2
			, 2500)
			_expect(voice_ok, "Voice packet delivery or Host VoiceChat RMS trigger failed in loopback")
			_expect(int(state["host_voice_bytes"]) == VoiceChat.FRAME_SAMPLES, "Voice packet byte length mismatch")

			# Spectator voice isolation: dead p1 must NOT reach alive p0 when enabled!
			var count_before: int = int(state["host_voice_packets"])
			host_net.set_spectator_voice_isolation(true)
			host_net.host_core.get_player("p1")["alive"] = false
			client_net.send_voice_packet(voice_pkt, 0.60)
			await _pump_ms(140)
			_expect(int(state["host_voice_packets"]) == count_before, "Spectator voice isolation failed: dead p1 voice reached alive p0!")

			# 4F. Post-match mark_match_ended + return_to_lobby keeping connection & voice alive
			host_net.mark_match_ended()
			_expect(not host_net.is_match_active(), "mark_match_ended must clear Host _match_active")

			host_net.return_to_lobby()
			var returned_ok: bool = await _wait_until(func() -> bool:
				return bool(state["host_returned"]) and bool(state["client_returned"]) and not client_net.is_match_active()
			, 3000)
			_expect(returned_ok, "return_to_lobby did not transition both Host and Client back to lobby")
			_expect(host_net.is_online() and client_net.is_online(), "return_to_lobby must keep both peers online")
			_expect(not bool(client_net.get_lobby_seats()[1]["ready"]), "return_to_lobby must reset non-host ready flag")

			# Verify voice chat STILL flows after returning to lobby!
			var lobby_voice_before: int = int(state["host_voice_packets"])
			client_net.send_voice_packet(voice_pkt, 0.55)
			var lobby_voice_ok: bool = await _wait_until(func() -> bool:
				return int(state["host_voice_packets"]) > lobby_voice_before
			, 2500)
			_expect(lobby_voice_ok, "Voice chat stopped working after return_to_lobby()")

			# 4G. Host kick_peer removes Client and reverts seat 1 to AI
			var client_peer_id: int = host_net.get_peer_for_pid("p1")
			_expect(client_peer_id > 1, "Expected valid remote peer_id > 1 for p1")
			state["client_rejected"] = ""
			host_net.kick_peer(client_peer_id, "测试移出房间")
			var kicked_ok: bool = await _wait_until(func() -> bool:
				return (not client_net.is_online()) and str(state["client_rejected"]).contains("测试移出房间") and (not bool(host_net.get_lobby_seats()[1]["is_human"]))
			, 3000)
			_expect(kicked_ok, "Host kick_peer did not kick Client or revert Host seat 1 to AI (online=%s, reason='%s', seat1_human=%s)" % [str(client_net.is_online()), str(state["client_rejected"]), str(host_net.get_lobby_seats()[1]["is_human"])])

	bad_net.leave_room()
	client_net.leave_room()
	host_net.leave_room()
	_expect(not client_net.is_online() and not host_net.is_online(), "leave_room must transition both peers to offline")
	await _pump(4)
	set_multiplayer(null, bad_path)
	set_multiplayer(null, client_path)
	set_multiplayer(null, host_path)
	bad_branch.free()
	client_branch.free()
	host_branch.free()
