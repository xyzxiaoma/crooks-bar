class_name NetManager
extends Node

## Host-authoritative LAN / Direct-IP room & match network manager for Crook's Bar (Godot 4.3).
## Built on Godot 4's native ENetMultiplayerPeer (zero external dependencies; works on LAN,
## Tailscale/ZeroTier, and Direct-IP/port-forward).
##
## Architecture:
## - Star topology: Host is peer_id 1 (always seat 0 / "p0"); Clients join seats 1..3 ("p1".."p3").
## - Open seats automatically fill with AI when Host calls start_network_match().
## - Host owns the authoritative GameCore, validates peer ownership of every action, and sends
##   each peer ONLY its own anti-cheat masked snapshot + masked delta events.
## - Fast unreliable channels carry head-look (~15 Hz), social emotes, and mu-law voice packets
##   (with optional dead-spectator voice isolation).

const PROTOCOL_VERSION := "0.5.0"
const DEFAULT_PORT := 24567
const MAX_SEATS := 4
const MAX_CLIENTS := 3
const LOOK_SEND_INTERVAL_MS := 66  # ~15 Hz throttle
const VOICE_MAX_BYTES := 2048
const CONNECT_TIMEOUT_SEC := 8.0
const START_COUNTDOWN_SEC := 3

const VALID_EMOTES := ["drink", "smoke", "slam_point", "laugh", "coin_flip"]
const CORE_RULE_KEYS := ["starting_chips", "base_rent", "rounds_per_night", "turn_timeout_sec", "cheat_cards_enabled"]

const RULE_PRESETS := {
	"standard": {
		"starting_chips": 1000,
		"base_rent": 1000,
		"rounds_per_night": 3,
		"turn_timeout_sec": 60,
		"cheat_cards_enabled": true,
		"spectator_voice_isolation": false,
	},
	"blitz": {
		"starting_chips": 800,
		"base_rent": 800,
		"rounds_per_night": 2,
		"turn_timeout_sec": 30,
		"cheat_cards_enabled": true,
		"spectator_voice_isolation": false,
	},
	"chaos": {
		"starting_chips": 1500,
		"base_rent": 1200,
		"rounds_per_night": 3,
		"turn_timeout_sec": 60,
		"cheat_cards_enabled": true,
		"spectator_voice_isolation": false,
	},
}

signal lobby_updated(seats: Array)
signal room_state_changed(snapshot: Dictionary)
signal connection_state_changed(state: String, detail: String)
signal countdown_changed(seconds_left: int)
signal room_notice(level: String, text: String)
signal returned_to_lobby()
signal match_started(init_payload: Dictionary)
signal state_snapshot_received(masked_state: Dictionary, events: Array)
signal turn_timer_updated(remaining_sec: float, phase: int)
signal ai_cue_received(kind: String, pid: int, payload: String)
signal remote_emote_received(pid: String, emote_id: String, target_yaw: float)
signal remote_look_received(pid: String, yaw: float, pitch: float)
signal voice_packet_received(sender_pid: String, encoded_pcm: PackedByteArray, rms: float)
signal action_rejected(reason: String)

var host_core: GameCore = null
var spectator_voice_isolation: bool = false
var room_port: int = DEFAULT_PORT
var room_host_ip: String = ""
var connection_state: String = "offline"

var _seats: Array[Dictionary] = []
var _is_host: bool = false
var _is_online: bool = false
var _match_active: bool = false
var _local_pid: String = "p0"
var _local_seat: int = 0
var _pending_name: String = ""
var _pending_char_id: String = "deadpan-shiba"
var _peer_to_seat: Dictionary = {}   # int peer_id -> int seat_idx
var _last_broadcast_event_id: int = 0
var _last_look_sent_ms: int = -1000
var _mp_signals_bound: bool = false
var _bound_mp: MultiplayerAPI = null
var _peer: ENetMultiplayerPeer = null

var _room_rules: Dictionary = {}
var _rule_preset: String = "standard"
var _countdown_seconds: int = 0
var _countdown_accum: float = 0.0
var _connect_timeout_remaining: float = 0.0
var _remote_can_start: Dictionary = {"ok": false, "reason": ""}
var _pending_disconnects: Dictionary = {}  # int peer_id -> float delay_sec
var _protocol_version_override: String = ""

# Relay transport & online room metadata (ENet remains default when _transport_mode == "enet")
var _transport_mode: String = "enet"  # "enet" | "relay"
var _relay: RelayTransport = null
var _room_code: String = ""
var _room_name: String = ""
var _room_is_public: bool = false
var _local_user_id: String = ""
var _uid_to_peer_id: Dictionary = {}  # String user_id -> int synthetic peer_id (host=1, clients=2..N)
var _peer_id_to_uid: Dictionary = {}  # int synthetic peer_id -> String user_id
var _next_relay_peer_id: int = 2
var _relay_registered: bool = false
var _last_relay_alive_mask: int = -1


func _ready() -> void:
	_reset_default_rules()
	_reset_default_seats()
	_ensure_relay()


func _process(delta: float) -> void:
	if _is_host and _peer != null and not _pending_disconnects.is_empty():
		var to_drop: Array[int] = []
		for pid_var in _pending_disconnects.keys():
			var pid_i: int = int(pid_var)
			var rem_t: float = float(_pending_disconnects[pid_var]) - delta
			if rem_t <= 0.0:
				to_drop.append(pid_i)
			else:
				_pending_disconnects[pid_var] = rem_t
		if not to_drop.is_empty():
			var connected_peers: PackedInt32Array = multiplayer.get_peers() if (is_inside_tree() and multiplayer != null) else PackedInt32Array()
			for pid_i in to_drop:
				_pending_disconnects.erase(pid_i)
				if _peer != null and connected_peers.has(pid_i):
					_peer.disconnect_peer(pid_i, false)
	if _connect_timeout_remaining > 0.0:
		if _is_online and not _is_host and (connection_state == "connecting" or (connection_state == "connected" and _local_seat < 0)):
			_connect_timeout_remaining = maxf(0.0, _connect_timeout_remaining - delta)
			if _connect_timeout_remaining <= 0.0:
				var msg: String = ""
				if _transport_mode == "relay":
					var disp_code: String = get_room_display_code()
					msg = L10n.pick("加入房间超时 (%s)，房主可能已离开或网络不稳定", "Timed out joining room (%s). Host may have left or network is unstable.", [disp_code])
				else:
					var target: String = "%s:%d" % [room_host_ip, room_port]
					msg = L10n.pick("连接超时 (%s)，请检查地址、端口或防火墙", "Connection timed out (%s). Check IP, port, or firewall.", [target])
				_cleanup_peer_only()
				_set_connection_state("error", msg)
				room_notice.emit("danger", msg)
				_emit_room_state_changed()
		else:
			_connect_timeout_remaining = 0.0

	if _is_host and _is_online and not _match_active and _countdown_seconds > 0:
		_countdown_accum += delta
		while _countdown_accum >= 1.0 and _countdown_seconds > 0:
			_countdown_accum -= 1.0
			_countdown_seconds -= 1
			if _countdown_seconds > 0:
				_broadcast_countdown(_countdown_seconds)
				_broadcast_lobby()
			else:
				_broadcast_countdown(0)
				var check: Dictionary = can_start_match()
				if bool(check.get("ok", false)):
					start_network_match()
				else:
					var reason: String = str(check.get("reason", L10n.pick("开局条件未满足", "Start requirements not met.")))
					_broadcast_room_notice("warn", reason)
					_broadcast_lobby()
				break


func _exit_tree() -> void:
	_cleanup_room(false)


# --- Public Room & Connection API ---

func get_local_ip() -> String:
	var addrs: PackedStringArray = IP.get_local_addresses()
	var preferred_lan: String = ""
	var preferred_vpn: String = ""
	var fallback_ipv4: String = ""

	for raw in addrs:
		var addr: String = str(raw).strip_edges()
		if addr.is_empty() or addr.contains(":"):
			continue
		if addr.begins_with("127.") or addr.begins_with("169.254.") or addr == "0.0.0.0":
			continue
		if addr.begins_with("192.168.") or addr.begins_with("10.") or _is_rfc1918_172(addr):
			if preferred_lan.is_empty():
				preferred_lan = addr
		elif _is_cgnat_100(addr):
			if preferred_vpn.is_empty():
				preferred_vpn = addr
		elif fallback_ipv4.is_empty():
			fallback_ipv4 = addr

	if not preferred_lan.is_empty():
		return preferred_lan
	if not preferred_vpn.is_empty():
		return preferred_vpn
	if not fallback_ipv4.is_empty():
		return fallback_ipv4
	return "127.0.0.1"


func host_room(player_name: String, char_id: String, port: int = DEFAULT_PORT) -> int:
	if not is_inside_tree():
		push_error("NetManager.host_room called before entering SceneTree")
		return ERR_UNCONFIGURED
	if port < 1 or port > 65535:
		return ERR_INVALID_PARAMETER

	leave_room()

	var clean_char: String = _sanitize_char_id(char_id)
	var clean_name: String = _sanitize_player_name(player_name, clean_char)

	var enet := ENetMultiplayerPeer.new()
	var err: int = enet.create_server(port, MAX_CLIENTS)
	if err != OK:
		_set_connection_state("error", L10n.pick("无法创建房间 (端口 %d, 错误 %d)", "Failed to create room (port %d, err %d)", [port, err]))
		return err

	_peer = enet
	multiplayer.multiplayer_peer = enet
	_bind_mp_signals()

	_is_host = true
	_is_online = true
	_match_active = false
	_local_seat = 0
	_local_pid = "p0"
	room_port = port
	room_host_ip = get_local_ip()
	_last_broadcast_event_id = 0
	_countdown_seconds = 0
	_countdown_accum = 0.0
	_connect_timeout_remaining = 0.0
	if _room_rules.is_empty():
		_reset_default_rules()
	_room_rules["spectator_voice_isolation"] = spectator_voice_isolation

	_init_host_seats(clean_name, clean_char)
	_set_connection_state("hosting", "%s:%d" % [room_host_ip, room_port])
	lobby_updated.emit(get_lobby_seats())
	_emit_room_state_changed()
	return OK


func join_room(host_ip: String, port: int, player_name: String, char_id: String) -> int:
	if not is_inside_tree():
		push_error("NetManager.join_room called before entering SceneTree")
		return ERR_UNCONFIGURED

	var ip_clean: String = host_ip.strip_edges()
	if ip_clean.is_empty() or port < 1 or port > 65535:
		return ERR_INVALID_PARAMETER

	leave_room()

	var clean_char: String = _sanitize_char_id(char_id)
	var clean_name: String = _sanitize_player_name(player_name, clean_char)

	var enet := ENetMultiplayerPeer.new()
	var err: int = enet.create_client(ip_clean, port)
	if err != OK:
		_set_connection_state("error", L10n.pick("连接失败 (%s:%d, 错误 %d)", "Connection failed (%s:%d, err %d)", [ip_clean, port, err]))
		return err

	_peer = enet
	multiplayer.multiplayer_peer = enet
	_bind_mp_signals()

	_is_host = false
	_is_online = true
	_match_active = false
	_local_seat = -1
	_local_pid = ""
	room_port = port
	room_host_ip = ip_clean
	_pending_name = clean_name
	_pending_char_id = clean_char
	_countdown_seconds = 0
	_countdown_accum = 0.0
	_connect_timeout_remaining = CONNECT_TIMEOUT_SEC
	_reset_default_seats()

	_set_connection_state("connecting", "%s:%d" % [ip_clean, port])
	_emit_room_state_changed()
	return OK


func host_online_room(
	room_info: Dictionary,
	ws_full_url: String,
	local_user: Dictionary,
	char_id: String = "deadpan-shiba"
) -> Error:
	if not is_inside_tree():
		push_error("NetManager.host_online_room called before entering SceneTree")
		return ERR_UNCONFIGURED

	var clean_ws_url: String = ws_full_url.strip_edges()
	if clean_ws_url.is_empty():
		return ERR_INVALID_PARAMETER

	leave_room()
	_ensure_relay()

	var clean_char: String = _sanitize_char_id(char_id)
	var raw_name: String = str(local_user.get("nickname", local_user.get("username", "")))
	var clean_name: String = _sanitize_player_name(raw_name, clean_char)

	var err: Error = _relay.connect_to_room(clean_ws_url)
	if err != OK:
		_set_connection_state("error", L10n.pick("无法连接房间服务器 (错误 %d)", "Cannot reach room server (err %d)", [err]))
		return err

	_transport_mode = "relay"
	_room_code = _normalize_room_code(str(room_info.get("code", "")))
	_room_name = str(room_info.get("name", "")).strip_edges()
	_room_is_public = bool(room_info.get("is_public", true))
	_local_user_id = str(local_user.get("id", local_user.get("user_id", ""))).strip_edges()

	_is_host = true
	_is_online = true
	_match_active = false
	_local_seat = 0
	_local_pid = "p0"
	room_host_ip = ""
	_last_broadcast_event_id = 0
	_countdown_seconds = 0
	_countdown_accum = 0.0
	_connect_timeout_remaining = 0.0
	_next_relay_peer_id = 2
	_relay_registered = true
	_last_relay_alive_mask = -1
	_uid_to_peer_id.clear()
	_peer_id_to_uid.clear()
	if not _local_user_id.is_empty():
		_uid_to_peer_id[_local_user_id] = 1
		_peer_id_to_uid[1] = _local_user_id

	if _room_rules.is_empty():
		_reset_default_rules()
	var preset_in: String = str(room_info.get("preset", "")).strip_edges().to_lower()
	if RULE_PRESETS.has(preset_in):
		_room_rules = (RULE_PRESETS[preset_in] as Dictionary).duplicate(true)
		_rule_preset = preset_in
	if room_info.has("rules") and room_info["rules"] is Dictionary:
		var sanitized_in: Dictionary = GameCore.sanitize_rules(room_info["rules"] as Dictionary, _room_rules)
		for k in CORE_RULE_KEYS:
			_room_rules[k] = sanitized_in[k]
		if (room_info["rules"] as Dictionary).has("spectator_voice_isolation"):
			spectator_voice_isolation = bool((room_info["rules"] as Dictionary)["spectator_voice_isolation"])
		_rule_preset = _detect_rule_preset(_room_rules)
	_room_rules["spectator_voice_isolation"] = spectator_voice_isolation

	_init_host_seats(clean_name, clean_char)
	if not _seats.is_empty():
		_seats[0]["user_id"] = _local_user_id

	_set_connection_state("hosting", get_room_display_code())
	lobby_updated.emit(get_lobby_seats())
	_emit_room_state_changed()
	return OK


func join_online_room(
	room_info: Dictionary,
	ws_full_url: String,
	local_user: Dictionary,
	char_id: String = "deadpan-shiba"
) -> Error:
	if not is_inside_tree():
		push_error("NetManager.join_online_room called before entering SceneTree")
		return ERR_UNCONFIGURED

	var clean_ws_url: String = ws_full_url.strip_edges()
	if clean_ws_url.is_empty():
		return ERR_INVALID_PARAMETER

	leave_room()
	_ensure_relay()

	var clean_char: String = _sanitize_char_id(char_id)
	var raw_name: String = str(local_user.get("nickname", local_user.get("username", "")))
	var clean_name: String = _sanitize_player_name(raw_name, clean_char)

	var err: Error = _relay.connect_to_room(clean_ws_url)
	if err != OK:
		_set_connection_state("error", L10n.pick("无法连接房间服务器 (错误 %d)", "Cannot reach room server (err %d)", [err]))
		return err

	_transport_mode = "relay"
	_room_code = _normalize_room_code(str(room_info.get("code", "")))
	_room_name = str(room_info.get("name", "")).strip_edges()
	_room_is_public = bool(room_info.get("is_public", true))
	_local_user_id = str(local_user.get("id", local_user.get("user_id", ""))).strip_edges()

	var preset_in: String = str(room_info.get("preset", "")).strip_edges().to_lower()
	if RULE_PRESETS.has(preset_in):
		_rule_preset = preset_in

	_is_host = false
	_is_online = true
	_match_active = false
	_local_seat = -1
	_local_pid = ""
	room_host_ip = ""
	_pending_name = clean_name
	_pending_char_id = clean_char
	_countdown_seconds = 0
	_countdown_accum = 0.0
	_connect_timeout_remaining = CONNECT_TIMEOUT_SEC
	_relay_registered = false
	_last_relay_alive_mask = -1
	_uid_to_peer_id.clear()
	_peer_id_to_uid.clear()
	_reset_default_seats()

	_set_connection_state("connecting", get_room_display_code())
	_emit_room_state_changed()
	return OK


func cancel_connect() -> void:
	if _is_host:
		return
	var is_attempting: bool = (
		connection_state == "connecting"
		or _connect_timeout_remaining > 0.0
		or (_is_online and _local_seat < 0)
	)
	if not is_attempting:
		return
	_connect_timeout_remaining = 0.0
	_cleanup_peer_only()
	_reset_default_seats()
	_set_connection_state("offline", L10n.pick("已取消连接", "Connection canceled"))
	room_notice.emit("info", L10n.pick("已取消连接", "Connection canceled"))
	lobby_updated.emit(get_lobby_seats())
	_emit_room_state_changed()


func leave_room() -> void:
	_cleanup_room(true)


func _cleanup_room(emit_signals: bool) -> void:
	var relay_active: bool = _relay != null and _relay.get_ready_state() != WebSocketPeer.STATE_CLOSED
	var was_online: bool = _is_online or _peer != null or relay_active or connection_state != "offline"
	var had_countdown: bool = _countdown_seconds > 0
	_unbind_mp_signals()

	if _relay != null:
		_relay.disconnect_from_room(1000, "leave_room")
	if _peer != null:
		_peer.close()
		_peer = null
	if is_inside_tree() and multiplayer != null and multiplayer.multiplayer_peer != null:
		multiplayer.multiplayer_peer = null

	_transport_mode = "enet"
	_room_code = ""
	_room_name = ""
	_room_is_public = false
	_local_user_id = ""
	_uid_to_peer_id.clear()
	_peer_id_to_uid.clear()
	_next_relay_peer_id = 2
	_relay_registered = false
	_last_relay_alive_mask = -1

	_is_host = false
	_is_online = false
	_match_active = false
	_local_pid = "p0"
	_local_seat = 0
	_peer_to_seat.clear()
	_pending_disconnects.clear()
	_last_broadcast_event_id = 0
	_last_look_sent_ms = -1000
	_countdown_seconds = 0
	_countdown_accum = 0.0
	_connect_timeout_remaining = 0.0
	_remote_can_start = {"ok": false, "reason": ""}
	host_core = null
	room_host_ip = ""
	_reset_default_seats()

	if was_online:
		_reset_default_rules()
		connection_state = "offline"
		if emit_signals:
			if had_countdown:
				countdown_changed.emit(0)
			connection_state_changed.emit("offline", "")
			lobby_updated.emit(get_lobby_seats())
			_emit_room_state_changed()


# --- Public Query Helpers ---

func is_online() -> bool:
	return _is_online


func is_room_host() -> bool:
	return _is_online and _is_host


func is_match_active() -> bool:
	return _is_online and _match_active


func get_local_pid() -> String:
	return _local_pid


func get_local_seat() -> int:
	return _local_seat


func get_lobby_seats() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for s in _seats:
		out.append(s.duplicate(true))
	return out


func get_pid_for_peer(peer_id: int) -> String:
	if not _peer_to_seat.has(peer_id):
		return ""
	var seat_idx: int = int(_peer_to_seat[peer_id])
	if seat_idx < 0 or seat_idx >= _seats.size():
		return ""
	return str(_seats[seat_idx]["pid"])


func get_peer_for_pid(pid: String) -> int:
	for s in _seats:
		if str(s["pid"]) == pid:
			return int(s["peer_id"])
	return 0


func get_protocol_version() -> String:
	return PROTOCOL_VERSION


func get_room_code() -> String:
	return _room_code


func get_room_name() -> String:
	return _room_name


func is_room_public() -> bool:
	return _room_is_public


func is_relay_mode() -> bool:
	return _transport_mode == "relay"


func get_room_display_code() -> String:
	return format_room_code(_room_code)


static func format_room_code(code: String) -> String:
	var clean: String = _normalize_room_code(code)
	if clean.length() == 6:
		return "%s-%s" % [clean.substr(0, 3), clean.substr(3, 3)]
	return clean


static func _normalize_room_code(code: String) -> String:
	return code.strip_edges().replace("-", "").replace(" ", "").to_upper()


func set_spectator_voice_isolation(enabled: bool) -> void:
	spectator_voice_isolation = enabled
	if _room_rules.is_empty():
		_reset_default_rules()
	_room_rules["spectator_voice_isolation"] = enabled
	if is_room_host():
		if not _match_active:
			_broadcast_lobby()
		elif _transport_mode == "relay":
			_push_relay_room_meta()


# --- Room Rules, Presets, Countdown & Lobby Snapshot API ---

static func get_rule_presets() -> Dictionary:
	return RULE_PRESETS.duplicate(true)


func get_room_rules() -> Dictionary:
	if _room_rules.is_empty():
		_reset_default_rules()
	var out: Dictionary = _room_rules.duplicate(true)
	out["spectator_voice_isolation"] = spectator_voice_isolation
	return out


func get_rule_preset() -> String:
	return _rule_preset


func set_room_rules(rules: Dictionary) -> void:
	if _is_online and not _is_host:
		return
	if _match_active:
		return
	if _room_rules.is_empty():
		_reset_default_rules()

	var prev: Dictionary = _room_rules.duplicate(true)
	var sanitized_core: Dictionary = GameCore.sanitize_rules(rules, _room_rules)
	for k in CORE_RULE_KEYS:
		_room_rules[k] = sanitized_core[k]

	if rules.has("spectator_voice_isolation"):
		spectator_voice_isolation = bool(rules["spectator_voice_isolation"])
	_room_rules["spectator_voice_isolation"] = spectator_voice_isolation

	var core_changed: bool = false
	for k in CORE_RULE_KEYS:
		if prev.get(k) != _room_rules.get(k):
			core_changed = true
			break

	var any_changed: bool = core_changed or (bool(prev.get("spectator_voice_isolation", false)) != spectator_voice_isolation)
	_rule_preset = _detect_rule_preset(_room_rules)

	if not any_changed:
		if is_room_host():
			_broadcast_lobby()
		return

	if core_changed:
		_reset_non_host_ready()
		var cancelled_cd: bool = _countdown_seconds > 0
		if cancelled_cd:
			_countdown_seconds = 0
			_countdown_accum = 0.0
			_broadcast_countdown(0)
		var notice_text: String = L10n.pick("房主调整了赌桌规则，倒计时已中止，请重新准备", "Host updated table rules — countdown canceled, please re-ready") if cancelled_cd else L10n.pick("房主调整了赌桌规则，请确认并重新准备", "Host updated table rules — please review & ready up")
		if is_room_host():
			_broadcast_room_notice("info", notice_text)
		else:
			room_notice.emit("info", L10n.pick("已更新赌桌规则", "Table rules updated"))

	if is_room_host():
		_broadcast_lobby()
	else:
		_emit_room_state_changed()


func apply_rule_preset(preset_id: String) -> void:
	var clean_id: String = preset_id.strip_edges().to_lower()
	if not RULE_PRESETS.has(clean_id):
		return
	var preset_rules: Dictionary = (RULE_PRESETS[clean_id] as Dictionary).duplicate(true)
	preset_rules["spectator_voice_isolation"] = spectator_voice_isolation
	set_room_rules(preset_rules)


func can_start_match() -> Dictionary:
	if not _is_online:
		return {"ok": false, "reason": L10n.pick("尚未创建联机房间", "No online room active")}
	if not _is_host:
		return {"ok": false, "reason": L10n.pick("仅房主可以开始牌局", "Only the host can start the match")}
	if _match_active and (host_core == null or host_core.phase != "GAME_OVER"):
		return {"ok": false, "reason": L10n.pick("牌局正在进行中", "Match already in progress")}

	var unready_names: PackedStringArray = PackedStringArray()
	for i in range(1, _seats.size()):
		var s: Dictionary = _seats[i]
		if bool(s.get("is_human", false)) and not bool(s.get("ready", false)):
			unready_names.append(str(s.get("name", "P%d" % (i + 1))))

	if not unready_names.is_empty():
		var sep := ", " if L10n.is_en() else "、"
		return {"ok": false, "reason": L10n.pick("等待玩家准备：%s", "Waiting for ready: %s", [sep.join(unready_names)])}
	return {"ok": true, "reason": ""}


func request_start_countdown() -> void:
	if not is_room_host():
		return
	var check: Dictionary = can_start_match()
	if not bool(check.get("ok", false)):
		var reason: String = str(check.get("reason", L10n.pick("尚无法开始牌局", "Cannot start match yet")))
		room_notice.emit("warn", reason)
		action_rejected.emit(reason)
		return
	if _countdown_seconds > 0:
		return

	_countdown_seconds = START_COUNTDOWN_SEC
	_countdown_accum = 0.0
	_broadcast_countdown(_countdown_seconds)
	_broadcast_room_notice("info", L10n.pick("全员就绪，%d 秒后发牌开局…", "All ready! Dealing in %ds…", [_countdown_seconds]))
	_broadcast_lobby()


func cancel_start_countdown(reason: String = "") -> void:
	if _is_online and not _is_host:
		return
	if _countdown_seconds <= 0:
		return
	_countdown_seconds = 0
	_countdown_accum = 0.0
	_broadcast_countdown(0)
	if not reason.is_empty():
		if is_room_host():
			_broadcast_room_notice("warn", reason)
		else:
			room_notice.emit("warn", reason)
	if is_room_host():
		_broadcast_lobby()
	else:
		_emit_room_state_changed()


func mark_match_ended() -> void:
	_match_active = false
	_countdown_seconds = 0
	_countdown_accum = 0.0
	if _is_online:
		if _is_host:
			connection_state = "hosting"
			if _transport_mode == "relay":
				_push_relay_room_meta()
		elif _local_seat >= 0:
			connection_state = "connected"
	_emit_room_state_changed()


func return_to_lobby() -> void:
	if not is_room_host():
		return
	var had_countdown: bool = _countdown_seconds > 0
	_match_active = false
	_countdown_seconds = 0
	_countdown_accum = 0.0
	_reset_non_host_ready()
	if had_countdown:
		_broadcast_countdown(0)

	var detail_str: String = get_room_display_code() if _transport_mode == "relay" else ("%s:%d" % [room_host_ip, room_port])
	_set_connection_state("hosting", detail_str)
	var snap: Dictionary = get_room_snapshot()
	var wire_seats: Array = _to_wire_seats(get_lobby_seats())
	var meta: Dictionary = _build_room_meta()

	if _transport_mode == "relay":
		_send_relay_all("lobby.return", {"seats": wire_seats, "meta": meta})
		_push_relay_room_meta()
	else:
		for peer_id_var in _peer_to_seat.keys():
			var peer_id: int = int(peer_id_var)
			if peer_id > 1:
				_rpc_return_to_lobby.rpc_id(peer_id, wire_seats, meta)

	returned_to_lobby.emit()
	lobby_updated.emit(get_lobby_seats())
	room_state_changed.emit(snap)
	room_notice.emit("info", L10n.pick("已返回房间候场，语聊保持连通", "Returned to room lobby — voice chat stays live"))


func kick_peer(peer_id: int, reason: String = "") -> void:
	if not is_room_host():
		return
	if peer_id <= 1 or not _peer_to_seat.has(peer_id):
		return

	var seat_idx: int = int(_peer_to_seat[peer_id])
	var clean_reason: String = reason.strip_edges()
	if clean_reason.is_empty():
		clean_reason = L10n.pick("你已被房主移出房间", "You were removed from the room by the host.")
	var kicked_name: String = L10n.pick("玩家", "Player")
	if seat_idx >= 0 and seat_idx < _seats.size():
		kicked_name = str(_seats[seat_idx].get("name", kicked_name))

	if _countdown_seconds > 0:
		cancel_start_countdown(L10n.pick("%s 已被移出房间，倒计时已中止", "%s was removed — countdown canceled", [kicked_name]))

	if _transport_mode == "relay":
		_send_relay_to_peer(peer_id, "lobby.kicked", {"reason": clean_reason})
		_remove_peer_from_seat(peer_id, true, kicked_name)
		_drop_relay_peer_mapping(peer_id)
	else:
		_rpc_kicked.rpc_id(peer_id, clean_reason)
		_remove_peer_from_seat(peer_id, true, kicked_name)
		_schedule_peer_disconnect(peer_id, 0.25)


func _schedule_peer_disconnect(peer_id: int, delay_sec: float = 0.25) -> void:
	if not _is_host or peer_id <= 1:
		return
	_pending_disconnects[peer_id] = maxf(0.05, delay_sec)


func get_room_snapshot() -> Dictionary:
	var can_start_info: Dictionary = can_start_match() if _is_host else _remote_can_start.duplicate(true)
	if not _is_host and can_start_info.is_empty():
		can_start_info = {"ok": false, "reason": L10n.pick("等待房主开始", "Waiting for host to start")}
	return {
		"online": _is_online,
		"in_room": _is_online and (_is_host or _local_seat >= 0),
		"is_host": is_room_host(),
		"match_active": is_match_active(),
		"connection_state": connection_state,
		"host_ip": room_host_ip,
		"port": room_port,
		"address": ("%s:%d" % [room_host_ip, room_port]) if not room_host_ip.is_empty() else "",
		"room_code": _room_code,
		"room_display_code": get_room_display_code(),
		"room_name": _room_name,
		"is_public": _room_is_public,
		"is_relay": is_relay_mode(),
		"local_pid": _local_pid,
		"local_seat": _local_seat,
		"protocol_version": PROTOCOL_VERSION,
		"seats": get_lobby_seats(),
		"rules": get_room_rules(),
		"preset": _rule_preset,
		"countdown": _countdown_seconds,
		"can_start": can_start_info,
		"spectator_voice_isolation": spectator_voice_isolation,
	}


func get_lobby_snapshot() -> Dictionary:
	return get_room_snapshot()


# --- Lobby Seat Actions ---

func request_change_character(char_id: String) -> void:
	if not _is_online or _match_active:
		return
	var clean_char: String = _sanitize_char_id(char_id)
	if _is_host:
		_host_change_character(1, clean_char)
	elif _transport_mode == "relay":
		_send_relay_to_host("lobby.change_char", {"char_id": clean_char})
	else:
		_rpc_request_change_character.rpc_id(1, clean_char)


func request_toggle_ready() -> void:
	if not _is_online or _match_active:
		return
	if _is_host:
		_host_toggle_ready(1)
	elif _transport_mode == "relay":
		_send_relay_to_host("lobby.toggle_ready", {})
	else:
		_rpc_request_toggle_ready.rpc_id(1)


# --- Host Match Start & Snapshot Sync ---

func bind_host_core(core: GameCore) -> void:
	host_core = core


func start_network_match(seed_val: int = -1) -> bool:
	if not is_room_host():
		return false

	if host_core == null:
		host_core = GameCore.new()

	var had_countdown: bool = _countdown_seconds > 0
	_countdown_seconds = 0
	_countdown_accum = 0.0
	if had_countdown:
		_broadcast_countdown(0)

	var actual_seed: int = seed_val if seed_val >= 0 else int(Time.get_unix_time_from_system()) ^ randi()
	_configure_core_from_seats(host_core, actual_seed)

	_match_active = true
	_last_broadcast_event_id = 0
	var initial_events: Array = _collect_new_events()

	_set_connection_state("in_match", L10n.pick("牌局已开始", "Match started"))

	var seats_wire: Array = _to_wire_seats(get_lobby_seats())
	var active_rules: Dictionary = get_room_rules()
	for s in _seats:
		if not bool(s["is_human"]):
			continue
		var peer_id: int = int(s["peer_id"])
		var pid: String = str(s["pid"])
		var seat_idx: int = int(s["seat"])
		var masked_state: Dictionary = _build_masked_state_for_viewer(pid)
		var masked_events: Array = _mask_events_for_viewer(initial_events, pid)
		var payload: Dictionary = {
			"seats": seats_wire,
			"local_pid": pid,
			"local_seat": seat_idx,
			"snapshot": masked_state,
			"events": masked_events,
			"seed": actual_seed,
			"spectator_voice_isolation": spectator_voice_isolation,
			"rules": active_rules.duplicate(true),
			"preset": _rule_preset,
		}
		if peer_id == 1:
			match_started.emit(payload)
			state_snapshot_received.emit(masked_state, masked_events)
		elif peer_id > 1:
			if _transport_mode == "relay":
				_send_relay_to_peer(peer_id, "match.started", payload)
				_send_relay_to_peer(peer_id, "match.snapshot", {
					"masked_state": masked_state,
					"events": masked_events,
				})
			else:
				_rpc_match_started.rpc_id(peer_id, payload)
				_rpc_state_snapshot.rpc_id(peer_id, masked_state, masked_events)

	if _transport_mode == "relay":
		_push_relay_room_meta()
	_emit_room_state_changed()
	return true


func broadcast_turn_timer(remaining_sec: float, phase: int) -> void:
	if not is_room_host() or not _match_active:
		return
	var rem: float = maxf(0.0, remaining_sec if is_finite(remaining_sec) else 0.0)
	if _transport_mode == "relay":
		_send_relay_all("match.turn_timer", {"remaining_sec": rem, "phase": phase})
		return
	for peer_id_var in _peer_to_seat.keys():
		var peer_id: int = int(peer_id_var)
		if peer_id > 1:
			_rpc_turn_timer.rpc_id(peer_id, rem, phase)


func broadcast_ai_cue(kind: String, pid: int, payload: String) -> void:
	if not is_room_host() or not _match_active:
		return
	var clean_kind: String = kind.strip_edges()
	if clean_kind.is_empty():
		return
	if _transport_mode == "relay":
		_send_relay_all("match.ai_cue", {"kind": clean_kind, "pid": pid, "payload": payload})
		return
	for peer_id_var in _peer_to_seat.keys():
		var peer_id: int = int(peer_id_var)
		if peer_id > 1:
			_rpc_ai_cue.rpc_id(peer_id, clean_kind, pid, payload)


func broadcast_state_snapshot(extra_turn_timer: Dictionary = {}) -> void:
	if not is_room_host() or host_core == null:
		return

	var new_events: Array = _collect_new_events()
	for s in _seats:
		if not bool(s["is_human"]):
			continue
		var peer_id: int = int(s["peer_id"])
		var pid: String = str(s["pid"])
		var masked_state: Dictionary = _build_masked_state_for_viewer(pid, extra_turn_timer)
		var masked_events: Array = _mask_events_for_viewer(new_events, pid)
		if peer_id == 1:
			state_snapshot_received.emit(masked_state, masked_events)
		elif peer_id > 1:
			if _transport_mode == "relay":
				_send_relay_to_peer(peer_id, "match.snapshot", {
					"masked_state": masked_state,
					"events": masked_events,
				})
			else:
				_rpc_state_snapshot.rpc_id(peer_id, masked_state, masked_events)

	if _transport_mode == "relay":
		_sync_relay_alive_mask_if_changed()


# --- Gameplay Action Submission (Host-Authoritative) ---

func submit_player_action(action_type: String, payload: Dictionary = {}) -> void:
	if not _is_online or not _match_active:
		return
	var act: String = action_type.strip_edges().to_lower()
	if _is_host:
		_host_process_action(1, act, payload)
	elif _transport_mode == "relay":
		_send_relay_to_host("match.action", {"action_type": act, "payload": payload})
	else:
		_rpc_submit_player_action.rpc_id(1, act, payload)


# --- Unreliable Fast Channels (Head-Look, Emotes, Voice) ---

func send_look(yaw: float, pitch: float) -> void:
	if not _is_online or _local_pid.is_empty():
		return
	var now_ms: int = Time.get_ticks_msec()
	if now_ms - _last_look_sent_ms < LOOK_SEND_INTERVAL_MS:
		return
	_last_look_sent_ms = now_ms

	var syaw: float = clampf(yaw if is_finite(yaw) else 0.0, -PI, PI)
	var spitch: float = clampf(pitch if is_finite(pitch) else 0.0, -1.4, 1.4)

	if _transport_mode == "relay":
		if _local_seat >= 0 and _relay != null and _relay.is_ws_open():
			_relay.send_look_binary(_local_seat, syaw, spitch)
		return

	if _is_host:
		_host_relay_look(1, syaw, spitch)
	else:
		_rpc_client_look.rpc_id(1, syaw, spitch)


func send_emote(emote_id: String, target_yaw: float = 0.0) -> void:
	if not _is_online or _local_pid.is_empty():
		return
	var eid: String = emote_id.strip_edges().to_lower()
	if not VALID_EMOTES.has(eid):
		return
	var syaw: float = clampf(target_yaw if is_finite(target_yaw) else 0.0, -PI, PI)

	if _is_host:
		_host_relay_emote(1, eid, syaw)
	elif _transport_mode == "relay":
		_send_relay_to_host("social.emote", {"emote_id": eid, "target_yaw": syaw})
	else:
		_rpc_client_emote.rpc_id(1, eid, syaw)


func send_voice_packet(encoded_pcm: PackedByteArray, rms: float) -> void:
	if not _is_online or _local_pid.is_empty():
		return
	if encoded_pcm.is_empty() or encoded_pcm.size() > VOICE_MAX_BYTES:
		return
	var srms: float = clampf(rms if is_finite(rms) else 0.0, 0.0, 1.0)

	if _transport_mode == "relay":
		if _local_seat >= 0 and _relay != null and _relay.is_ws_open():
			_relay.send_voice_binary(_local_seat, srms, encoded_pcm)
		return

	if _is_host:
		_host_relay_voice(1, encoded_pcm, srms)
	else:
		_rpc_client_voice.rpc_id(1, encoded_pcm, srms)


func send_voice_frame(encoded_pcm: PackedByteArray, rms: float) -> void:
	send_voice_packet(encoded_pcm, rms)


# --- Multiplayer Signal Handlers ---

func _bind_mp_signals() -> void:
	_unbind_mp_signals()
	var mp: MultiplayerAPI = multiplayer
	if mp == null:
		return
	_bound_mp = mp
	mp.peer_connected.connect(_on_peer_connected)
	mp.peer_disconnected.connect(_on_peer_disconnected)
	mp.connected_to_server.connect(_on_connected_to_server)
	mp.connection_failed.connect(_on_connection_failed)
	mp.server_disconnected.connect(_on_server_disconnected)
	_mp_signals_bound = true


func _unbind_mp_signals() -> void:
	if not _mp_signals_bound or _bound_mp == null:
		_mp_signals_bound = false
		_bound_mp = null
		return
	if _bound_mp.peer_connected.is_connected(_on_peer_connected):
		_bound_mp.peer_connected.disconnect(_on_peer_connected)
	if _bound_mp.peer_disconnected.is_connected(_on_peer_disconnected):
		_bound_mp.peer_disconnected.disconnect(_on_peer_disconnected)
	if _bound_mp.connected_to_server.is_connected(_on_connected_to_server):
		_bound_mp.connected_to_server.disconnect(_on_connected_to_server)
	if _bound_mp.connection_failed.is_connected(_on_connection_failed):
		_bound_mp.connection_failed.disconnect(_on_connection_failed)
	if _bound_mp.server_disconnected.is_connected(_on_server_disconnected):
		_bound_mp.server_disconnected.disconnect(_on_server_disconnected)
	_mp_signals_bound = false
	_bound_mp = null


func _on_peer_connected(peer_id: int) -> void:
	if not _is_host:
		return
	if _match_active:
		_rpc_join_rejected.rpc_id(peer_id, L10n.pick("牌局已开始，暂不支持中途加入", "Match in progress — mid-game joining is not supported."))
		_schedule_peer_disconnect(peer_id, 0.25)


func _on_peer_disconnected(peer_id: int) -> void:
	_pending_disconnects.erase(peer_id)
	if not _is_host:
		return
	if not _peer_to_seat.has(peer_id):
		return

	var seat_idx: int = int(_peer_to_seat[peer_id])
	var leaving_name: String = L10n.pick("玩家", "Player")
	if seat_idx >= 0 and seat_idx < _seats.size():
		leaving_name = str(_seats[seat_idx].get("name", leaving_name))

	if not _match_active and _countdown_seconds > 0:
		cancel_start_countdown(L10n.pick("%s 离开了房间，倒计时已中止", "%s left the room — countdown canceled", [leaving_name]))

	_remove_peer_from_seat(peer_id, false, leaving_name)


func _remove_peer_from_seat(peer_id: int, was_kicked: bool, display_name: String) -> void:
	if not _peer_to_seat.has(peer_id):
		return

	var seat_idx: int = int(_peer_to_seat[peer_id])
	_peer_to_seat.erase(peer_id)
	if seat_idx < 0 or seat_idx >= _seats.size():
		return

	var seat: Dictionary = _seats[seat_idx]
	var pid: String = str(seat["pid"])
	var cid: String = str(seat["char_id"])
	var ai_name: String = "%s (AI)" % L10n.char_name(cid)

	seat["peer_id"] = 0
	seat["is_human"] = false
	seat["ready"] = false
	seat["is_host"] = false
	seat["name"] = ai_name
	if seat.has("user_id"):
		seat["user_id"] = ""

	if _match_active and host_core != null:
		if host_core.has_method("set_player_human"):
			host_core.set_player_human(pid, false)
		var p: Dictionary = host_core.get_player(pid)
		if not p.is_empty():
			p["is_human"] = false
			p["name"] = ai_name
		var detail_msg: String = L10n.pick("%s 已被移出，由 AI 接管", "%s was kicked — AI took over", [display_name]) if was_kicked else L10n.pick("%s 已断线，由 AI 接管", "%s disconnected — AI took over", [display_name])
		_set_connection_state("peer_left", detail_msg)
		_broadcast_room_notice("warn", detail_msg)
		broadcast_state_snapshot()
		if _transport_mode == "relay":
			_push_relay_room_meta()
		_emit_room_state_changed()
	else:
		if was_kicked:
			_broadcast_room_notice("info", L10n.pick("已将 %s 移出房间", "Removed %s from room", [display_name]))
		else:
			_broadcast_room_notice("info", L10n.pick("%s 离开了房间", "%s left the room", [display_name]))
		_broadcast_lobby()


func _on_connected_to_server() -> void:
	if _is_host:
		return
	_set_connection_state("connected", L10n.pick("已连接房主，正在入座…", "Connected to host, taking a seat…"))
	var ver: String = _protocol_version_override if not _protocol_version_override.is_empty() else PROTOCOL_VERSION
	_rpc_register_player.rpc_id(1, _pending_name, _pending_char_id, ver)


func _on_connection_failed() -> void:
	var target: String = "%s:%d" % [room_host_ip, room_port]
	_cleanup_peer_only()
	var err_t := L10n.pick("无法连接到房主 %s", "Unable to reach host %s", [target])
	_set_connection_state("error", err_t)
	room_notice.emit("danger", err_t)
	_emit_room_state_changed()


func _on_server_disconnected() -> void:
	_cleanup_peer_only()
	var disc_t := L10n.pick("房主已关闭房间或连接断开", "Host closed the room or connection lost.")
	_set_connection_state("disconnected", disc_t)
	room_notice.emit("danger", disc_t)
	_emit_room_state_changed()


func _cleanup_peer_only() -> void:
	var had_countdown: bool = _countdown_seconds > 0
	_unbind_mp_signals()
	if _relay != null:
		_relay.disconnect_from_room(1000, "cleanup")
	if _peer != null:
		_peer.close()
		_peer = null
	if is_inside_tree() and multiplayer != null and multiplayer.multiplayer_peer != null:
		multiplayer.multiplayer_peer = null
	_transport_mode = "enet"
	_room_code = ""
	_room_name = ""
	_room_is_public = false
	_local_user_id = ""
	_uid_to_peer_id.clear()
	_peer_id_to_uid.clear()
	_next_relay_peer_id = 2
	_relay_registered = false
	_last_relay_alive_mask = -1
	_is_host = false
	_is_online = false
	_match_active = false
	_local_seat = -1
	_local_pid = ""
	_countdown_seconds = 0
	_countdown_accum = 0.0
	_connect_timeout_remaining = 0.0
	_remote_can_start = {"ok": false, "reason": ""}
	_peer_to_seat.clear()
	_pending_disconnects.clear()
	_reset_default_rules()
	if had_countdown:
		countdown_changed.emit(0)


# --- Host Seat Management Internals ---

func _reset_default_seats() -> void:
	_seats.clear()
	for i in range(MAX_SEATS):
		var cid: String = str(GameCore.CHARACTER_ORDER[i])
		var cname: String = L10n.char_name(cid)
		_seats.append({
			"seat": i,
			"pid": "p%d" % i,
			"peer_id": 0,
			"name": "%s (AI)" % cname,
			"char_id": cid,
			"is_human": false,
			"ready": false,
			"is_host": false,
		})


func _init_host_seats(host_name: String, host_char_id: String) -> void:
	_seats.clear()
	_peer_to_seat.clear()
	var order: Array[String] = [host_char_id]
	for cid in GameCore.CHARACTER_ORDER:
		if str(cid) != host_char_id:
			order.append(str(cid))

	for i in range(MAX_SEATS):
		var cid: String = order[i]
		var cname: String = L10n.char_name(cid)
		var is_h: bool = (i == 0)
		_seats.append({
			"seat": i,
			"pid": "p%d" % i,
			"peer_id": 1 if is_h else 0,
			"name": host_name if is_h else ("%s (AI)" % cname),
			"char_id": cid,
			"is_human": is_h,
			"ready": is_h,
			"is_host": is_h,
		})
	_peer_to_seat[1] = 0


func _host_assign_client_seat(peer_id: int, player_name: String, requested_char: String) -> void:
	if _match_active:
		var rej_started := L10n.pick("牌局已开始", "Match has already started.")
		if _transport_mode == "relay":
			_send_relay_to_peer(peer_id, "lobby.join_rejected", {"reason": rej_started})
			_drop_relay_peer_mapping(peer_id)
		else:
			_rpc_join_rejected.rpc_id(peer_id, rej_started)
			_schedule_peer_disconnect(peer_id, 0.25)
		return

	# Check if already registered
	if _peer_to_seat.has(peer_id):
		_broadcast_lobby()
		return

	var free_idx: int = -1
	for i in range(1, MAX_SEATS):
		if not bool(_seats[i]["is_human"]):
			free_idx = i
			break

	if free_idx == -1:
		var rej_full := L10n.pick("房间已满 (4/4)", "Room is full (4/4).")
		if _transport_mode == "relay":
			_send_relay_to_peer(peer_id, "lobby.join_rejected", {"reason": rej_full})
			_drop_relay_peer_mapping(peer_id)
		else:
			_rpc_join_rejected.rpc_id(peer_id, rej_full)
			_schedule_peer_disconnect(peer_id, 0.25)
		return

	var clean_char: String = _sanitize_char_id(requested_char)
	var clean_name: String = _sanitize_player_name(player_name, clean_char)

	# Keep all 4 seat characters unique: swap with an AI seat if an AI holds clean_char
	var seat: Dictionary = _seats[free_idx]
	if str(seat["char_id"]) != clean_char:
		var holder_idx: int = _find_seat_by_char(clean_char)
		if holder_idx != -1 and not bool(_seats[holder_idx]["is_human"]):
			var old_char: String = str(seat["char_id"])
			_seats[holder_idx]["char_id"] = old_char
			_seats[holder_idx]["name"] = "%s (AI)" % L10n.char_name(old_char)
			seat["char_id"] = clean_char
		# Otherwise another human already holds clean_char -> keep free_idx's unique char_id

	seat["peer_id"] = peer_id
	seat["name"] = clean_name
	seat["is_human"] = true
	seat["ready"] = false
	seat["is_host"] = false
	if _transport_mode == "relay" and _peer_id_to_uid.has(peer_id):
		seat["user_id"] = str(_peer_id_to_uid[peer_id])
	_peer_to_seat[peer_id] = free_idx

	if _transport_mode == "relay":
		_send_relay_to_peer(peer_id, "lobby.seat_assigned", {
			"seat_idx": free_idx,
			"pid": str(seat["pid"]),
		})
	else:
		_rpc_seat_assigned.rpc_id(peer_id, free_idx, str(seat["pid"]))
	if _countdown_seconds > 0:
		_countdown_seconds = 0
		_countdown_accum = 0.0
		_broadcast_countdown(0)
		_broadcast_room_notice("warn", L10n.pick("%s 加入了房间，倒计时已中止，请等待其准备", "%s joined — countdown canceled, waiting for ready", [clean_name]))
	else:
		_broadcast_room_notice("info", L10n.pick("%s 加入了房间", "%s joined the room", [clean_name]))
	_broadcast_lobby()


func _host_change_character(peer_id: int, char_id: String) -> void:
	if not _peer_to_seat.has(peer_id):
		return
	var seat_idx: int = int(_peer_to_seat[peer_id])
	var seat: Dictionary = _seats[seat_idx]
	if str(seat["char_id"]) == char_id:
		return

	var holder_idx: int = _find_seat_by_char(char_id)
	if holder_idx != -1 and bool(_seats[holder_idx]["is_human"]):
		_send_action_rejected(peer_id, L10n.pick("该角色已被其他玩家占用", "That character is already taken."))
		return

	var old_char: String = str(seat["char_id"])
	seat["char_id"] = char_id
	if holder_idx != -1:
		_seats[holder_idx]["char_id"] = old_char
		_seats[holder_idx]["name"] = "%s (AI)" % L10n.char_name(old_char)

	_broadcast_lobby()


func _host_toggle_ready(peer_id: int) -> void:
	if not _peer_to_seat.has(peer_id):
		return
	var seat_idx: int = int(_peer_to_seat[peer_id])
	if seat_idx == 0:
		_seats[0]["ready"] = true
	else:
		var next_ready: bool = not bool(_seats[seat_idx]["ready"])
		_seats[seat_idx]["ready"] = next_ready
		if not next_ready and _countdown_seconds > 0:
			cancel_start_countdown(L10n.pick("%s 取消了准备，倒计时已中止", "%s unreadied — countdown canceled", [str(_seats[seat_idx]["name"])]))
			return
	_broadcast_lobby()


func _broadcast_lobby() -> void:
	var copy: Array[Dictionary] = get_lobby_seats()
	var wire: Array = _to_wire_seats(copy)
	var meta: Dictionary = _build_room_meta()
	lobby_updated.emit(copy)
	_emit_room_state_changed()
	if _transport_mode == "relay":
		_send_relay_all("lobby.sync", {"seats": wire, "meta": meta})
		_push_relay_room_meta()
		return
	for peer_id in _peer_to_seat.keys():
		var pid_int: int = int(peer_id)
		if pid_int > 1:
			_rpc_sync_lobby.rpc_id(pid_int, wire, meta)


func _build_room_meta() -> Dictionary:
	return {
		"rules": get_room_rules(),
		"preset": _rule_preset,
		"countdown": _countdown_seconds,
		"can_start": can_start_match(),
		"spectator_voice_isolation": spectator_voice_isolation,
		"room_code": _room_code,
		"room_name": _room_name,
		"is_public": _room_is_public,
	}


func _emit_room_state_changed() -> void:
	room_state_changed.emit(get_room_snapshot())


func _broadcast_countdown(seconds_left: int) -> void:
	countdown_changed.emit(seconds_left)
	if _transport_mode == "relay":
		_send_relay_all("lobby.countdown", {"seconds_left": seconds_left})
		return
	for peer_id_var in _peer_to_seat.keys():
		var peer_id: int = int(peer_id_var)
		if peer_id > 1:
			_rpc_countdown_changed.rpc_id(peer_id, seconds_left)


func _broadcast_room_notice(level: String, text: String) -> void:
	room_notice.emit(level, text)
	if _transport_mode == "relay":
		_send_relay_all("lobby.notice", {"level": level, "text": text})
		return
	for peer_id_var in _peer_to_seat.keys():
		var peer_id: int = int(peer_id_var)
		if peer_id > 1:
			_rpc_room_notice.rpc_id(peer_id, level, text)


func _reset_default_rules() -> void:
	_room_rules = (RULE_PRESETS["standard"] as Dictionary).duplicate(true)
	_room_rules["spectator_voice_isolation"] = spectator_voice_isolation
	_rule_preset = "standard"


func _reset_non_host_ready() -> void:
	for i in range(1, _seats.size()):
		if bool(_seats[i].get("is_human", false)):
			_seats[i]["ready"] = false


func _detect_rule_preset(rules: Dictionary) -> String:
	for preset_key_var in RULE_PRESETS.keys():
		var preset_key: String = str(preset_key_var)
		var preset_dict: Dictionary = RULE_PRESETS[preset_key]
		var matched: bool = true
		for k in CORE_RULE_KEYS:
			if rules.get(k) != preset_dict.get(k):
				matched = false
				break
		if matched:
			return preset_key
	return "custom"


func _to_wire_seats(typed_seats: Array[Dictionary]) -> Array:
	var out: Array = []
	for s in typed_seats:
		out.append(s.duplicate(true))
	return out


func _find_seat_by_char(char_id: String) -> int:
	for i in range(_seats.size()):
		if str(_seats[i]["char_id"]) == char_id:
			return i
	return -1


# --- Host Authoritative Gameplay Processing ---

func _configure_core_from_seats(core: GameCore, seed_val: int) -> void:
	if core.has_method("apply_rules"):
		core.apply_rules(get_room_rules())

	var seat0_char: String = str(_seats[0]["char_id"])
	if core.has_method("start_multiplayer_game"):
		core.start_multiplayer_game(_to_wire_seats(get_lobby_seats()), seed_val)
		return

	core.start_game(seat0_char, seed_val)
	for i in range(mini(MAX_SEATS, core.players.size())):
		var s: Dictionary = _seats[i]
		var p: Dictionary = core.players[i]
		p["id"] = str(s["pid"])
		p["seat"] = i
		p["character_id"] = str(s["char_id"])
		p["name"] = str(s["name"])
		p["is_human"] = bool(s["is_human"])

	# Keep opening round event text consistent with seat 0's chosen multiplayer display name
	if not core.event_log.is_empty():
		var last_ev: Dictionary = core.event_log[core.event_log.size() - 1]
		if str(last_ev.get("type", "")) == "ROUND_STARTED" and str(last_ev.get("actor_id", "")) == "p0":
			last_ev["text"] = L10n.pick("第 %d 夜 · %d/%d 轮：%s 坐庄", "Night %d · Round %d/%d: %s deals", [core.night, core.round_in_night, core.rounds_per_night, str(_seats[0]["name"])])


func _host_process_action(sender_peer_id: int, action_type: String, payload: Dictionary) -> void:
	if host_core == null or not _match_active:
		_send_action_rejected(sender_peer_id, L10n.pick("当前没有进行中的牌局", "No active match in progress."))
		return

	var pid: String = get_pid_for_peer(sender_peer_id)
	if pid.is_empty():
		_send_action_rejected(sender_peer_id, L10n.pick("未找到你的座位身份", "Could not verify your seat."))
		return

	var ok: bool = false
	var reject_reason: String = L10n.pick("非法操作或未轮到你的回合", "Invalid action or not your turn.")

	match action_type:
		"set_price":
			if host_core.phase == "MERCHANT_PEEK_AND_PRICE" and host_core.merchant_id == pid:
				var price: int = int(payload.get("price", host_core.asking_price))
				var use_swap: bool = bool(payload.get("use_swap", false))
				ok = host_core.act_set_price(pid, price, use_swap)
			else:
				reject_reason = L10n.pick("现在不是你的坐庄报价阶段", "Not your dealer pricing turn.")
		"buy":
			if host_core.phase == "BUYER_DECISION" and host_core.current_buyer_id == pid:
				ok = host_core.act_buy_box(pid)
				if not ok:
					reject_reason = L10n.pick("筹码不足，无法接盘", "Not enough chips to buy.")
			else:
				reject_reason = L10n.pick("现在不是你的买家决策回合", "Not your buyer decision turn.")
		"pass":
			if host_core.phase == "BUYER_DECISION" and host_core.current_buyer_id == pid:
				ok = host_core.act_pass_box(pid)
			else:
				reject_reason = L10n.pick("现在不是你的买家决策回合", "Not your buyer decision turn.")
		"use_cheat":
			var card_type: String = str(payload.get("card_type", "")).to_upper()
			if card_type == "PEEK":
				ok = host_core.act_use_peek(pid)
			elif card_type == "SWAP":
				ok = host_core.act_use_swap(pid)
			else:
				# Auto-pick PEEK first when buyer hasn't peeked yet, else SWAP
				var p: Dictionary = host_core.get_player(pid)
				var cards: Array = p.get("cheat_cards", [])
				var known_by: Array = host_core.box.get("known_by", [])
				if host_core.phase == "BUYER_DECISION" and host_core.current_buyer_id == pid and cards.has("PEEK") and not known_by.has(pid):
					ok = host_core.act_use_peek(pid)
				elif cards.has("SWAP"):
					ok = host_core.act_use_swap(pid)
			if not ok:
				reject_reason = L10n.pick("当前无法使用该老千牌", "Cannot play that cheat card right now.")
		"use_peek":
			ok = host_core.act_use_peek(pid)
			if not ok:
				reject_reason = L10n.pick("无法使用偷窥镜", "Cannot use Peek Glass right now.")
		"use_swap":
			ok = host_core.act_use_swap(pid)
			if not ok:
				reject_reason = L10n.pick("无法使用掉包计", "Cannot use Sleight Swap right now.")
		"snipe":
			if host_core.phase == "SNIPE_TARGET" and host_core.snipe_shooter_id == pid:
				var target_id: String = str(payload.get("target_id", ""))
				ok = host_core.act_choose_snipe(pid, target_id)
				if not ok:
					reject_reason = L10n.pick("无效的借刀杀人目标", "Invalid Hired Gun target.")
			else:
				reject_reason = L10n.pick("现在不是你的指枪回合", "Not your snipe target turn.")
		"pull_trigger":
			if host_core.phase == "ROULETTE" and host_core.roulette_target_id == pid:
				var res: Dictionary = host_core.act_pull_trigger(pid)
				ok = not res.is_empty()
			else:
				reject_reason = L10n.pick("现在不是你的轮盘扣扳机回合", "Not your roulette turn.")
		"drink":
			ok = host_core.act_drink(pid)
			if not ok:
				reject_reason = L10n.pick("筹码不足或已出局，无法豪饮", "Not enough chips or eliminated — cannot drink.")
			else:
				_host_relay_emote(sender_peer_id, "drink", float(payload.get("target_yaw", 0.0)))
		"smoke":
			ok = host_core.act_smoke(pid)
			if not ok:
				reject_reason = L10n.pick("筹码不足或已出局，无法抽雪茄", "Not enough chips or eliminated — cannot smoke.")
			else:
				_host_relay_emote(sender_peer_id, "smoke", float(payload.get("target_yaw", 0.0)))
		"next_night", "advance_rent":
			if host_core.phase == "RENT_COLLECTION" and sender_peer_id == 1:
				ok = host_core.act_advance_rent()
			else:
				reject_reason = L10n.pick("仅房主可在房租结算阶段推进下一夜", "Only the host can advance past rent collection.")
		"continue_reveal":
			if host_core.phase == "BOX_REVEAL" and sender_peer_id == 1:
				ok = host_core.act_continue_reveal()
			else:
				reject_reason = L10n.pick("仅房主可推进开箱结算", "Only the host can advance past box reveal.")
		_:
			reject_reason = L10n.pick("未知操作类型: %s", "Unknown action: %s", [action_type])

	if ok:
		broadcast_state_snapshot()
	else:
		_send_action_rejected(sender_peer_id, reject_reason)


func _send_action_rejected(peer_id: int, reason: String) -> void:
	if peer_id == 1:
		action_rejected.emit(reason)
	elif peer_id > 1:
		if _transport_mode == "relay":
			_send_relay_to_peer(peer_id, "match.action_rejected", {"reason": reason})
		else:
			_rpc_action_rejected.rpc_id(peer_id, reason)


# --- Anti-Cheat Masked Snapshot & Event Filtering ---

func _collect_new_events() -> Array:
	var out: Array = []
	if host_core == null:
		return out
	for ev in host_core.event_log:
		var ev_id: int = int(ev.get("id", 0))
		if ev_id > _last_broadcast_event_id:
			_last_broadcast_event_id = ev_id
			out.append(ev.duplicate(true))
	return out


func _mask_events_for_viewer(raw_events: Array, viewer_pid: String) -> Array:
	var out: Array = []
	for ev in raw_events:
		var priv_to: String = str(ev.get("private_to", ""))
		if not priv_to.is_empty() and priv_to != viewer_pid:
			continue
		var copy: Dictionary = ev.duplicate(true)
		if str(copy.get("type", "")) == "CARDS_DEALT" and copy.has("deals"):
			var masked_deals: Array = []
			for d in copy["deals"]:
				var dc: Dictionary = d.duplicate(true)
				if str(dc.get("pid", "")) != viewer_pid:
					dc["card_type"] = "HIDDEN"
				masked_deals.append(dc)
			copy["deals"] = masked_deals
		out.append(copy)
	return out


func _build_masked_state_for_viewer(viewer_pid: String, extra_turn_timer: Dictionary = {}) -> Dictionary:
	var snap: Dictionary = {}
	if host_core != null and host_core.has_method("get_state_for_player"):
		var raw_snap: Dictionary = host_core.get_state_for_player(viewer_pid, false)
		snap = raw_snap.duplicate(true)
	else:
		snap = _fallback_masked_state(viewer_pid)

	snap["viewer_pid"] = viewer_pid
	if not extra_turn_timer.is_empty():
		snap["turn_timer"] = extra_turn_timer.duplicate(true)
	return snap


func _fallback_masked_state(viewer_pid: String) -> Dictionary:
	if host_core == null:
		return {}

	var masked_players: Array = []
	for p in host_core.players:
		var pid: String = str(p["id"])
		var cards_raw: Array = p.get("cheat_cards", [])
		var masked_cards: Array = []
		if pid == viewer_pid:
			masked_cards = cards_raw.duplicate()
		else:
			for _i in range(cards_raw.size()):
				masked_cards.append("HIDDEN")

		masked_players.append({
			"id": pid,
			"seat": int(p["seat"]),
			"character_id": str(p["character_id"]),
			"name": str(p["name"]),
			"is_human": bool(p["is_human"]),
			"chips": int(p["chips"]),
			"alive": bool(p["alive"]),
			"shots_fired": int(p["shots_fired"]),
			"total_chambers": int(p["total_chambers"]),
			"cheat_cards": masked_cards,
			"cheat_card_count": cards_raw.size(),
			"boxes_bought": int(p["boxes_bought"]),
			"bombs_survived": int(p["bombs_survived"]),
			"swindles": int(p["swindles"]),
		})

	var known_by: Array = host_core.box.get("known_by", [])
	var can_see_box: bool = (
		host_core.phase == "BOX_REVEAL"
		or host_core.phase == "GAME_OVER"
		or viewer_pid == host_core.merchant_id
		or known_by.has(viewer_pid)
	)
	var masked_known_by: Array = []
	if can_see_box:
		if not host_core.merchant_id.is_empty():
			masked_known_by.append(host_core.merchant_id)
		if known_by.has(viewer_pid) and not masked_known_by.has(viewer_pid):
			masked_known_by.append(viewer_pid)

	var masked_box: Dictionary = {
		"actual_item": str(host_core.box.get("actual_item", "HIDDEN")) if can_see_box else "HIDDEN",
		"gold_value": int(host_core.box.get("gold_value", 0)) if can_see_box else 0,
		"swapped_by": str(host_core.box.get("swapped_by", "")) if (host_core.phase == "BOX_REVEAL" or str(host_core.box.get("swapped_by", "")) == viewer_pid) else "",
		"known_by": masked_known_by,
	}

	return {
		"phase": host_core.phase,
		"night": host_core.night,
		"round_in_night": host_core.round_in_night,
		"total_round": host_core.total_round,
		"rent_amount": host_core.rent_amount,
		"players": masked_players,
		"merchant_id": host_core.merchant_id,
		"box": masked_box,
		"asking_price": host_core.asking_price,
		"buyer_queue": host_core.buyer_queue.duplicate(),
		"current_buyer_id": host_core.current_buyer_id,
		"last_resolution": host_core.last_resolution.duplicate(true),
		"roulette_target_id": host_core.roulette_target_id,
		"roulette_reason": host_core.roulette_reason,
		"snipe_shooter_id": host_core.snipe_shooter_id,
		"rent_queue": host_core.rent_queue.duplicate(),
		"rent_outcomes": host_core.rent_outcomes.duplicate(true),
		"winner_id": host_core.winner_id,
	}


# --- Host Unreliable Relay Helpers ---

func _is_pid_alive(pid: String) -> bool:
	if not _match_active or host_core == null:
		return true
	var p: Dictionary = host_core.get_player(pid)
	if p.is_empty():
		return true
	return bool(p.get("alive", true))


func _host_relay_look(sender_peer_id: int, yaw: float, pitch: float) -> void:
	var sender_pid: String = get_pid_for_peer(sender_peer_id)
	if sender_pid.is_empty():
		return
	if sender_peer_id != 1:
		remote_look_received.emit(sender_pid, yaw, pitch)
	for peer_id_var in _peer_to_seat.keys():
		var target_peer: int = int(peer_id_var)
		if target_peer > 1 and target_peer != sender_peer_id:
			_rpc_relay_look.rpc_id(target_peer, sender_pid, yaw, pitch)


func _host_relay_emote(sender_peer_id: int, emote_id: String, target_yaw: float) -> void:
	var sender_pid: String = get_pid_for_peer(sender_peer_id)
	if sender_pid.is_empty():
		return
	if sender_peer_id != 1:
		remote_emote_received.emit(sender_pid, emote_id, target_yaw)
	if _transport_mode == "relay":
		_send_relay_all("social.emote", {
			"pid": sender_pid,
			"emote_id": emote_id,
			"target_yaw": target_yaw,
		})
		return
	for peer_id_var in _peer_to_seat.keys():
		var target_peer: int = int(peer_id_var)
		if target_peer > 1 and target_peer != sender_peer_id:
			_rpc_relay_emote.rpc_id(target_peer, sender_pid, emote_id, target_yaw)


func _host_relay_voice(sender_peer_id: int, encoded_pcm: PackedByteArray, rms: float) -> void:
	var sender_pid: String = get_pid_for_peer(sender_peer_id)
	if sender_pid.is_empty():
		return

	var sender_alive: bool = _is_pid_alive(sender_pid)
	for peer_id_var in _peer_to_seat.keys():
		var target_peer: int = int(peer_id_var)
		if target_peer == sender_peer_id:
			continue
		var target_pid: String = get_pid_for_peer(target_peer)
		if spectator_voice_isolation and not sender_alive and _is_pid_alive(target_pid):
			continue
		if target_peer == 1:
			voice_packet_received.emit(sender_pid, encoded_pcm, rms)
		elif target_peer > 1:
			_rpc_relay_voice.rpc_id(target_peer, sender_pid, encoded_pcm, rms)


# --- RPC Endpoints ---

@rpc("any_peer", "reliable")
func _rpc_register_player(player_name: String, char_id: String, protocol_version: String = "") -> void:
	if not is_room_host():
		return
	var sender: int = multiplayer.get_remote_sender_id()
	if protocol_version != PROTOCOL_VERSION:
		var got_ver: String = protocol_version if not protocol_version.is_empty() else L10n.t("common.unknown")
		var err_msg: String = L10n.pick("协议版本不匹配（房间 %s，你的版本 %s），请使用相同版本联机", "Protocol mismatch (room %s, yours %s). Please update to the same version.", [PROTOCOL_VERSION, got_ver])
		_rpc_join_rejected.rpc_id(sender, err_msg)
		_schedule_peer_disconnect(sender, 0.25)
		return
	_host_assign_client_seat(sender, player_name, char_id)


@rpc("authority", "reliable")
func _rpc_seat_assigned(seat_idx: int, pid: String) -> void:
	_connect_timeout_remaining = 0.0
	_local_seat = seat_idx
	_local_pid = pid
	_set_connection_state("connected", L10n.pick("已入座 %s", "Seated at %s", [pid.to_upper()]))
	_emit_room_state_changed()


@rpc("authority", "reliable")
func _rpc_join_rejected(reason: String) -> void:
	var localized := L10n.translate_room_reason(reason)
	_connect_timeout_remaining = 0.0
	_cleanup_peer_only()
	_set_connection_state("error", localized)
	action_rejected.emit(localized)
	room_notice.emit("danger", localized)
	_emit_room_state_changed()


@rpc("authority", "reliable")
func _rpc_kicked(reason: String) -> void:
	var localized := L10n.translate_room_reason(reason)
	_connect_timeout_remaining = 0.0
	_cleanup_peer_only()
	_set_connection_state("disconnected", localized)
	action_rejected.emit(localized)
	room_notice.emit("danger", localized)
	_emit_room_state_changed()


@rpc("authority", "reliable")
func _rpc_sync_lobby(seats: Array, room_meta: Dictionary = {}) -> void:
	_apply_wire_seats_and_meta(seats, room_meta)
	lobby_updated.emit(get_lobby_seats())
	_emit_room_state_changed()


@rpc("authority", "reliable")
func _rpc_return_to_lobby(seats: Array, room_meta: Dictionary = {}) -> void:
	_match_active = false
	_countdown_seconds = 0
	_countdown_accum = 0.0
	_apply_wire_seats_and_meta(seats, room_meta)
	_set_connection_state("connected", L10n.pick("已返回房间候场", "Returned to room lobby"))
	returned_to_lobby.emit()
	lobby_updated.emit(get_lobby_seats())
	_emit_room_state_changed()
	room_notice.emit("info", L10n.pick("房主已将全员带回房间候场", "Host brought everyone back to the room lobby."))


@rpc("authority", "reliable")
func _rpc_countdown_changed(seconds_left: int) -> void:
	_countdown_seconds = maxi(0, seconds_left)
	countdown_changed.emit(_countdown_seconds)
	_emit_room_state_changed()


@rpc("authority", "reliable")
func _rpc_room_notice(level: String, text: String) -> void:
	room_notice.emit(level, text)


func _apply_wire_seats_and_meta(seats: Array, room_meta: Dictionary) -> void:
	_seats.clear()
	for s in seats:
		if s is Dictionary:
			_seats.append(_normalize_wire_seat(s as Dictionary))
	if not room_meta.is_empty():
		if room_meta.has("rules") and room_meta["rules"] is Dictionary:
			var incoming_rules: Dictionary = (room_meta["rules"] as Dictionary).duplicate(true)
			var sanitized: Dictionary = GameCore.sanitize_rules(incoming_rules, _room_rules)
			for k in CORE_RULE_KEYS:
				_room_rules[k] = sanitized[k]
			if incoming_rules.has("spectator_voice_isolation"):
				spectator_voice_isolation = bool(incoming_rules["spectator_voice_isolation"])
			_room_rules["spectator_voice_isolation"] = spectator_voice_isolation
		if room_meta.has("spectator_voice_isolation"):
			spectator_voice_isolation = bool(room_meta["spectator_voice_isolation"])
			_room_rules["spectator_voice_isolation"] = spectator_voice_isolation
		if room_meta.has("preset"):
			_rule_preset = str(room_meta["preset"])
		if room_meta.has("countdown"):
			_countdown_seconds = maxi(0, int(room_meta["countdown"]))
		if room_meta.has("can_start") and room_meta["can_start"] is Dictionary:
			_remote_can_start = (room_meta["can_start"] as Dictionary).duplicate(true)
		if room_meta.has("room_code"):
			var rc: String = _normalize_room_code(str(room_meta["room_code"]))
			if not rc.is_empty():
				_room_code = rc
		if room_meta.has("room_name"):
			var rn: String = str(room_meta["room_name"]).strip_edges()
			if not rn.is_empty():
				_room_name = rn
		if room_meta.has("is_public"):
			_room_is_public = bool(room_meta["is_public"])


@rpc("any_peer", "reliable")
func _rpc_request_change_character(char_id: String) -> void:
	if not is_room_host() or _match_active:
		return
	var sender: int = multiplayer.get_remote_sender_id()
	_host_change_character(sender, _sanitize_char_id(char_id))


@rpc("any_peer", "reliable")
func _rpc_request_toggle_ready() -> void:
	if not is_room_host() or _match_active:
		return
	var sender: int = multiplayer.get_remote_sender_id()
	_host_toggle_ready(sender)


@rpc("authority", "reliable")
func _rpc_match_started(init_payload: Dictionary) -> void:
	_match_active = true
	_countdown_seconds = 0
	_countdown_accum = 0.0
	_connect_timeout_remaining = 0.0
	if init_payload.has("local_pid"):
		_local_pid = str(init_payload["local_pid"])
	if init_payload.has("local_seat"):
		_local_seat = int(init_payload["local_seat"])
	if init_payload.has("spectator_voice_isolation"):
		spectator_voice_isolation = bool(init_payload["spectator_voice_isolation"])
		_room_rules["spectator_voice_isolation"] = spectator_voice_isolation
	if init_payload.has("rules") and init_payload["rules"] is Dictionary:
		var incoming_rules: Dictionary = (init_payload["rules"] as Dictionary).duplicate(true)
		var sanitized: Dictionary = GameCore.sanitize_rules(incoming_rules, _room_rules)
		for k in CORE_RULE_KEYS:
			_room_rules[k] = sanitized[k]
		if incoming_rules.has("spectator_voice_isolation"):
			spectator_voice_isolation = bool(incoming_rules["spectator_voice_isolation"])
		_room_rules["spectator_voice_isolation"] = spectator_voice_isolation
	if init_payload.has("preset"):
		_rule_preset = str(init_payload["preset"])
	if init_payload.has("seats") and init_payload["seats"] is Array:
		_seats.clear()
		for s in init_payload["seats"]:
			if s is Dictionary:
				_seats.append(_normalize_wire_seat(s as Dictionary))
	_set_connection_state("in_match", L10n.pick("牌局已开始", "Match started"))
	match_started.emit(init_payload)
	_emit_room_state_changed()


@rpc("authority", "reliable")
func _rpc_state_snapshot(masked_state: Dictionary, events: Array) -> void:
	state_snapshot_received.emit(masked_state, events)


@rpc("authority", "reliable")
func _rpc_turn_timer(remaining_sec: float, phase: int) -> void:
	var rem: float = maxf(0.0, remaining_sec if is_finite(remaining_sec) else 0.0)
	turn_timer_updated.emit(rem, phase)


@rpc("authority", "reliable")
func _rpc_ai_cue(kind: String, pid: int, payload: String) -> void:
	ai_cue_received.emit(kind, pid, payload)


@rpc("any_peer", "reliable")
func _rpc_submit_player_action(action_type: String, payload: Dictionary) -> void:
	if not is_room_host():
		return
	var sender: int = multiplayer.get_remote_sender_id()
	_host_process_action(sender, action_type.strip_edges().to_lower(), payload)


@rpc("authority", "reliable")
func _rpc_action_rejected(reason: String) -> void:
	action_rejected.emit(L10n.translate_room_reason(reason))


@rpc("any_peer", "unreliable_ordered")
func _rpc_client_look(yaw: float, pitch: float) -> void:
	if not is_room_host():
		return
	var sender: int = multiplayer.get_remote_sender_id()
	var syaw: float = clampf(yaw if is_finite(yaw) else 0.0, -PI, PI)
	var spitch: float = clampf(pitch if is_finite(pitch) else 0.0, -1.4, 1.4)
	_host_relay_look(sender, syaw, spitch)


@rpc("authority", "unreliable_ordered")
func _rpc_relay_look(pid: String, yaw: float, pitch: float) -> void:
	remote_look_received.emit(pid, yaw, pitch)


@rpc("any_peer", "reliable")
func _rpc_client_emote(emote_id: String, target_yaw: float) -> void:
	if not is_room_host():
		return
	var eid: String = emote_id.strip_edges().to_lower()
	if not VALID_EMOTES.has(eid):
		return
	var sender: int = multiplayer.get_remote_sender_id()
	var syaw: float = clampf(target_yaw if is_finite(target_yaw) else 0.0, -PI, PI)
	_host_relay_emote(sender, eid, syaw)


@rpc("authority", "reliable")
func _rpc_relay_emote(pid: String, emote_id: String, target_yaw: float) -> void:
	remote_emote_received.emit(pid, emote_id, target_yaw)


@rpc("any_peer", "unreliable")
func _rpc_client_voice(encoded_pcm: PackedByteArray, rms: float) -> void:
	if not is_room_host():
		return
	if encoded_pcm.is_empty() or encoded_pcm.size() > VOICE_MAX_BYTES:
		return
	var sender: int = multiplayer.get_remote_sender_id()
	var srms: float = clampf(rms if is_finite(rms) else 0.0, 0.0, 1.0)
	_host_relay_voice(sender, encoded_pcm, srms)


@rpc("authority", "unreliable")
func _rpc_relay_voice(sender_pid: String, encoded_pcm: PackedByteArray, rms: float) -> void:
	voice_packet_received.emit(sender_pid, encoded_pcm, rms)


# --- Small Validation Utilities ---

func _set_connection_state(state: String, detail: String) -> void:
	connection_state = state
	connection_state_changed.emit(state, detail)


func _sanitize_char_id(char_id: String) -> String:
	if GameCore.CHARACTERS.has(char_id):
		return char_id
	return "deadpan-shiba"


func _sanitize_player_name(raw_name: String, fallback_char_id: String) -> String:
	var cleaned: String = raw_name.strip_edges()
	if cleaned.is_empty():
		return L10n.char_name(fallback_char_id)
	if cleaned.length() > 18:
		cleaned = cleaned.substr(0, 18)
	return cleaned


func _is_rfc1918_172(addr: String) -> bool:
	if not addr.begins_with("172."):
		return false
	var parts: PackedStringArray = addr.split(".")
	if parts.size() < 2:
		return false
	var oct2: int = int(parts[1])
	return oct2 >= 16 and oct2 <= 31


func _is_cgnat_100(addr: String) -> bool:
	if not addr.begins_with("100."):
		return false
	var parts: PackedStringArray = addr.split(".")
	if parts.size() < 2:
		return false
	var oct2: int = int(parts[1])
	return oct2 >= 64 and oct2 <= 127


# --- Relay Transport Bridge & JSON / Binary Handlers ---

func _ensure_relay() -> void:
	if _relay != null and is_instance_valid(_relay):
		return
	_relay = RelayTransport.new()
	_relay.name = "RelayTransport"
	add_child(_relay)
	_relay.connected.connect(_on_relay_connected)
	_relay.disconnected.connect(_on_relay_disconnected)
	_relay.json_received.connect(_on_relay_json)
	_relay.voice_binary_received.connect(_on_relay_voice_binary)
	_relay.look_binary_received.connect(_on_relay_look_binary)


func _send_relay_to_host(msg_type: String, payload: Dictionary = {}) -> void:
	if _transport_mode != "relay" or _relay == null or not _relay.is_ws_open():
		return
	_relay.send_json(msg_type, "host", payload)


func _send_relay_all(msg_type: String, payload: Dictionary = {}) -> void:
	if _transport_mode != "relay" or _relay == null or not _relay.is_ws_open():
		return
	_relay.send_json(msg_type, "all", payload)


func _send_relay_to_peer(peer_id: int, msg_type: String, payload: Dictionary = {}) -> void:
	if _transport_mode != "relay" or _relay == null or not _relay.is_ws_open():
		return
	if not _peer_id_to_uid.has(peer_id):
		return
	var target_uid: String = str(_peer_id_to_uid[peer_id])
	if target_uid.is_empty():
		return
	_relay.send_json(msg_type, target_uid, payload)


func _get_or_alloc_relay_peer_id(uid: String) -> int:
	var clean_uid: String = uid.strip_edges()
	if clean_uid.is_empty():
		return 0
	if _uid_to_peer_id.has(clean_uid):
		return int(_uid_to_peer_id[clean_uid])
	var assigned: int = _next_relay_peer_id
	_next_relay_peer_id += 1
	_uid_to_peer_id[clean_uid] = assigned
	_peer_id_to_uid[assigned] = clean_uid
	return assigned


func _drop_relay_peer_mapping(peer_id: int) -> void:
	if _peer_id_to_uid.has(peer_id):
		var uid: String = str(_peer_id_to_uid[peer_id])
		_peer_id_to_uid.erase(peer_id)
		_uid_to_peer_id.erase(uid)


func _compute_alive_mask() -> int:
	var mask: int = 0
	for i in range(MAX_SEATS):
		if _is_pid_alive("p%d" % i):
			mask |= (1 << i)
	return mask


func _sync_relay_alive_mask_if_changed() -> void:
	if _transport_mode != "relay" or not is_room_host():
		return
	var mask: int = _compute_alive_mask()
	if mask != _last_relay_alive_mask:
		_push_relay_room_meta()


func _push_relay_room_meta() -> void:
	if _transport_mode != "relay" or not is_room_host():
		return
	if _relay == null or not _relay.is_ws_open():
		return

	var human_count: int = 0
	var seat_uids: Array[String] = ["", "", "", ""]
	for i in range(mini(MAX_SEATS, _seats.size())):
		var s: Dictionary = _seats[i]
		if bool(s.get("is_human", false)):
			human_count += 1
			var peer_id: int = int(s.get("peer_id", 0))
			if peer_id == 1:
				seat_uids[i] = _local_user_id
			elif _peer_id_to_uid.has(peer_id):
				seat_uids[i] = str(_peer_id_to_uid[peer_id])
			elif s.has("user_id"):
				seat_uids[i] = str(s["user_id"])

	var alive_mask: int = _compute_alive_mask()
	_last_relay_alive_mask = alive_mask

	_relay.send_json("room.meta_update", "", {
		"status": "playing" if _match_active else "lobby",
		"player_count": maxi(1, human_count),
		"preset": _rule_preset,
		"alive_mask": alive_mask,
		"spectator_voice_isolation": spectator_voice_isolation,
		"seat_user_ids": seat_uids,
	})


func _on_relay_connected() -> void:
	if _transport_mode != "relay" or not _is_online:
		return
	if _is_host:
		_push_relay_room_meta()
	else:
		_set_connection_state("connected", L10n.pick("已连接服务器，正在入座…", "Connected to server, taking a seat…"))


func _on_relay_disconnected(reason: String) -> void:
	if _transport_mode != "relay" or not _is_online:
		return
	var was_host: bool = _is_host
	_cleanup_peer_only()
	var msg: String = L10n.translate_room_reason(reason.strip_edges())
	if msg.is_empty():
		msg = L10n.pick("与房间服务器的连接已断开", "Disconnected from the room server.") if was_host else L10n.pick("房主已关闭房间或连接断开", "Host closed the room or connection lost.")
	_set_connection_state("disconnected", msg)
	room_notice.emit("danger", msg)
	_emit_room_state_changed()


func _on_relay_voice_binary(seat_idx: int, rms: float, mulaw: PackedByteArray) -> void:
	if _transport_mode != "relay" or not _is_online:
		return
	if seat_idx < 0 or seat_idx >= MAX_SEATS or seat_idx == _local_seat:
		return
	if mulaw.is_empty() or mulaw.size() > VOICE_MAX_BYTES:
		return
	var sender_pid: String = "p%d" % seat_idx
	voice_packet_received.emit(sender_pid, mulaw, clampf(rms if is_finite(rms) else 0.0, 0.0, 1.0))


func _on_relay_look_binary(seat_idx: int, yaw: float, pitch: float) -> void:
	if _transport_mode != "relay" or not _is_online:
		return
	if seat_idx < 0 or seat_idx >= MAX_SEATS or seat_idx == _local_seat:
		return
	var sender_pid: String = "p%d" % seat_idx
	var syaw: float = clampf(yaw if is_finite(yaw) else 0.0, -PI, PI)
	var spitch: float = clampf(pitch if is_finite(pitch) else 0.0, -1.4, 1.4)
	remote_look_received.emit(sender_pid, syaw, spitch)


func _on_relay_json(msg: Dictionary) -> void:
	if _transport_mode != "relay" or not _is_online:
		return

	var msg_type: String = str(msg.get("t", "")).strip_edges()
	if msg_type.is_empty():
		return
	var from_uid: String = str(msg.get("from", "")).strip_edges()
	var payload_var: Variant = msg.get("p", {})
	var p: Dictionary = (payload_var as Dictionary) if (payload_var is Dictionary) else {}

	match msg_type:
		"sys.pong":
			return

		"sys.welcome":
			var welcome_uid: String = str(p.get("user_id", "")).strip_edges()
			if not welcome_uid.is_empty():
				_local_user_id = welcome_uid
			if p.has("room") and p["room"] is Dictionary:
				var rinfo: Dictionary = p["room"] as Dictionary
				var rc: String = _normalize_room_code(str(rinfo.get("code", "")))
				if not rc.is_empty():
					_room_code = rc
				var rn: String = str(rinfo.get("name", "")).strip_edges()
				if not rn.is_empty():
					_room_name = rn
				if rinfo.has("is_public"):
					_room_is_public = bool(rinfo["is_public"])

			if _is_host:
				if not _local_user_id.is_empty():
					_uid_to_peer_id[_local_user_id] = 1
					_peer_id_to_uid[1] = _local_user_id
					if not _seats.is_empty():
						_seats[0]["user_id"] = _local_user_id
				_push_relay_room_meta()
				_emit_room_state_changed()
			elif not _relay_registered:
				_relay_registered = true
				_set_connection_state("connected", L10n.pick("已连接服务器，正在入座…", "Connected to server, taking a seat…"))
				var ver: String = _protocol_version_override if not _protocol_version_override.is_empty() else PROTOCOL_VERSION
				_send_relay_to_host("lobby.register", {
					"name": _pending_name,
					"char_id": _pending_char_id,
					"protocol_version": ver,
					"user_id": _local_user_id,
				})

		"sys.peer_joined":
			if not _is_host:
				return
			var joined_uid: String = str(p.get("user_id", "")).strip_edges()
			var joined_role: String = str(p.get("role", "client")).strip_edges()
			if joined_uid.is_empty() or joined_uid == _local_user_id or joined_role == "host":
				return
			var joined_peer_id: int = _get_or_alloc_relay_peer_id(joined_uid)
			if _match_active:
				_send_relay_to_peer(joined_peer_id, "lobby.join_rejected", {
					"reason": L10n.pick("牌局已开始，暂不支持中途加入", "Match in progress — mid-game joining is not supported."),
				})
				_drop_relay_peer_mapping(joined_peer_id)

		"sys.peer_left":
			if not _is_host:
				return
			var left_uid: String = str(p.get("user_id", "")).strip_edges()
			if left_uid.is_empty() or not _uid_to_peer_id.has(left_uid):
				return
			var left_peer_id: int = int(_uid_to_peer_id[left_uid])
			_drop_relay_peer_mapping(left_peer_id)
			if left_peer_id > 1:
				_on_peer_disconnected(left_peer_id)

		"sys.host_disconnected":
			if _is_host:
				return
			var reason: String = L10n.translate_room_reason(str(p.get("reason", "")).strip_edges())
			if reason.is_empty():
				reason = L10n.pick("房主已离开房间", "The host left the room.")
			_cleanup_peer_only()
			_set_connection_state("disconnected", reason)
			room_notice.emit("danger", reason)
			_emit_room_state_changed()

		# --- Client -> Host Lobby & Gameplay ---
		"lobby.register":
			if not is_room_host():
				return
			if from_uid.is_empty() or from_uid == _local_user_id:
				return
			var sender_peer: int = _get_or_alloc_relay_peer_id(from_uid)
			var protocol_version: String = str(p.get("protocol_version", "")).strip_edges()
			if protocol_version != PROTOCOL_VERSION:
				var got_ver: String = protocol_version if not protocol_version.is_empty() else L10n.t("common.unknown")
				var err_msg: String = L10n.pick("协议版本不匹配（房间 %s，你的版本 %s），请使用相同版本联机", "Protocol mismatch (room %s, yours %s). Please update to the same version.", [PROTOCOL_VERSION, got_ver])
				_send_relay_to_peer(sender_peer, "lobby.join_rejected", {"reason": err_msg})
				_drop_relay_peer_mapping(sender_peer)
				return
			_host_assign_client_seat(
				sender_peer,
				str(p.get("name", "")),
				str(p.get("char_id", "deadpan-shiba"))
			)

		"lobby.change_char":
			if not is_room_host() or _match_active:
				return
			if not _uid_to_peer_id.has(from_uid):
				return
			var sender_peer: int = int(_uid_to_peer_id[from_uid])
			_host_change_character(sender_peer, _sanitize_char_id(str(p.get("char_id", ""))))

		"lobby.toggle_ready":
			if not is_room_host() or _match_active:
				return
			if not _uid_to_peer_id.has(from_uid):
				return
			var sender_peer: int = int(_uid_to_peer_id[from_uid])
			_host_toggle_ready(sender_peer)

		"match.action":
			if not is_room_host():
				return
			if not _uid_to_peer_id.has(from_uid):
				return
			var sender_peer: int = int(_uid_to_peer_id[from_uid])
			var act: String = str(p.get("action_type", "")).strip_edges().to_lower()
			var act_payload: Dictionary = (p["payload"] as Dictionary) if (p.has("payload") and p["payload"] is Dictionary) else {}
			_host_process_action(sender_peer, act, act_payload)

		# --- Host -> Client Lobby & Gameplay ---
		"lobby.seat_assigned":
			if _is_host:
				return
			_rpc_seat_assigned(int(p.get("seat_idx", -1)), str(p.get("pid", "")))

		"lobby.join_rejected":
			if _is_host:
				return
			_rpc_join_rejected(str(p.get("reason", L10n.pick("无法加入房间", "Unable to join room."))))

		"lobby.kicked":
			if _is_host:
				return
			_rpc_kicked(str(p.get("reason", L10n.pick("你已被房主移出房间", "You were removed from the room by the host."))))

		"lobby.sync":
			if _is_host:
				return
			var seats_arr: Array = (p["seats"] as Array) if (p.has("seats") and p["seats"] is Array) else []
			var meta_dict: Dictionary = (p["meta"] as Dictionary) if (p.has("meta") and p["meta"] is Dictionary) else {}
			_rpc_sync_lobby(seats_arr, meta_dict)

		"lobby.countdown":
			if _is_host:
				return
			_rpc_countdown_changed(int(p.get("seconds_left", 0)))

		"lobby.notice":
			if _is_host:
				return
			_rpc_room_notice(str(p.get("level", "info")), str(p.get("text", "")))

		"lobby.return":
			if _is_host:
				return
			var seats_arr: Array = (p["seats"] as Array) if (p.has("seats") and p["seats"] is Array) else []
			var meta_dict: Dictionary = (p["meta"] as Dictionary) if (p.has("meta") and p["meta"] is Dictionary) else {}
			_rpc_return_to_lobby(seats_arr, meta_dict)

		"match.started":
			if _is_host:
				return
			var norm_payload: Dictionary = _normalize_match_started_payload(p)
			_rpc_match_started(norm_payload)

		"match.snapshot":
			if _is_host:
				return
			var raw_state: Dictionary = (p["masked_state"] as Dictionary) if (p.has("masked_state") and p["masked_state"] is Dictionary) else {}
			var raw_events: Array = (p["events"] as Array) if (p.has("events") and p["events"] is Array) else []
			_rpc_state_snapshot(_normalize_json_snapshot(raw_state), _normalize_json_events(raw_events))

		"match.action_rejected":
			if _is_host:
				return
			_rpc_action_rejected(str(p.get("reason", L10n.pick("操作被拒绝", "Action rejected."))))

		"match.turn_timer":
			if _is_host:
				return
			_rpc_turn_timer(float(p.get("remaining_sec", 0.0)), int(p.get("phase", 0)))

		"match.ai_cue":
			if _is_host:
				return
			_rpc_ai_cue(str(p.get("kind", "")), int(p.get("pid", 0)), str(p.get("payload", "")))

		"social.emote":
			if _is_host:
				if not _uid_to_peer_id.has(from_uid):
					return
				var sender_peer: int = int(_uid_to_peer_id[from_uid])
				var eid: String = str(p.get("emote_id", "")).strip_edges().to_lower()
				if not VALID_EMOTES.has(eid):
					return
				var raw_yaw: float = float(p.get("target_yaw", 0.0))
				var syaw: float = clampf(raw_yaw if is_finite(raw_yaw) else 0.0, -PI, PI)
				_host_relay_emote(sender_peer, eid, syaw)
			else:
				var emote_pid: String = str(p.get("pid", "")).strip_edges()
				var eid: String = str(p.get("emote_id", "")).strip_edges().to_lower()
				var raw_yaw: float = float(p.get("target_yaw", 0.0))
				var syaw: float = clampf(raw_yaw if is_finite(raw_yaw) else 0.0, -PI, PI)
				if not emote_pid.is_empty() and emote_pid != _local_pid and VALID_EMOTES.has(eid):
					remote_emote_received.emit(emote_pid, eid, syaw)


func _normalize_wire_seat(raw: Dictionary) -> Dictionary:
	var out: Dictionary = raw.duplicate(true)
	if out.has("seat"):
		out["seat"] = int(out["seat"])
	if out.has("peer_id"):
		out["peer_id"] = int(out["peer_id"])
	if out.has("is_human"):
		out["is_human"] = bool(out["is_human"])
	if out.has("ready"):
		out["ready"] = bool(out["ready"])
	if out.has("is_host"):
		out["is_host"] = bool(out["is_host"])
	return out


func _normalize_match_started_payload(raw: Dictionary) -> Dictionary:
	var out: Dictionary = raw.duplicate(true)
	if out.has("local_seat"):
		out["local_seat"] = int(out["local_seat"])
	if out.has("seed"):
		out["seed"] = int(out["seed"])
	if out.has("seats") and out["seats"] is Array:
		var norm_seats: Array = []
		for s in out["seats"]:
			if s is Dictionary:
				norm_seats.append(_normalize_wire_seat(s as Dictionary))
		out["seats"] = norm_seats
	if out.has("snapshot") and out["snapshot"] is Dictionary:
		out["snapshot"] = _normalize_json_snapshot(out["snapshot"] as Dictionary)
	if out.has("events") and out["events"] is Array:
		out["events"] = _normalize_json_events(out["events"] as Array)
	return out


func _normalize_json_snapshot(raw: Dictionary) -> Dictionary:
	var out: Dictionary = raw.duplicate(true)
	var top_int_keys: Array[String] = [
		"night", "round_in_night", "rounds_per_night", "total_round",
		"rent_amount", "asking_price", "next_event_id",
	]
	for k in top_int_keys:
		if out.has(k):
			out[k] = int(out[k])
	if out.has("players") and out["players"] is Array:
		var p_int_keys: Array[String] = [
			"seat", "chips", "shots_fired", "total_chambers",
			"cheat_card_count", "boxes_bought", "bombs_survived", "swindles",
		]
		var players_arr: Array = out["players"]
		for i in range(players_arr.size()):
			if players_arr[i] is Dictionary:
				var pd: Dictionary = players_arr[i] as Dictionary
				for pk in p_int_keys:
					if pd.has(pk):
						pd[pk] = int(pd[pk])
	if out.has("box") and out["box"] is Dictionary:
		var bd: Dictionary = out["box"] as Dictionary
		if bd.has("gold_value"):
			bd["gold_value"] = int(bd["gold_value"])
	return out


func _normalize_json_events(raw_events: Array) -> Array:
	var out: Array = []
	for ev in raw_events:
		if ev is Dictionary:
			var copy: Dictionary = (ev as Dictionary).duplicate(true)
			if copy.has("id"):
				copy["id"] = int(copy["id"])
			out.append(copy)
	return out
