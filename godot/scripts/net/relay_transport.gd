class_name RelayTransport
extends Node

## WebSocket relay transport for Crook's Bar online rooms (Godot 4.3).
## Multiplexes reliable JSON control/game messages with zero-overhead binary frames:
##   - 0x01 Voice: [0x01][seat_u8][rms_u16_le][mulaw...]
##   - 0x02 Look:  [0x02][seat_u8][yaw_f32_le][pitch_f32_le] (10 bytes)

const INBOUND_BUFFER_SIZE := 262144
const OUTBOUND_BUFFER_SIZE := 262144
const PING_INTERVAL_SEC := 10.0

const FRAME_VOICE := 0x01
const FRAME_LOOK := 0x02
const VOICE_HEADER_SIZE := 4
const LOOK_FRAME_SIZE := 10

signal connected()
signal disconnected(reason: String)
signal json_received(msg: Dictionary)
signal voice_binary_received(seat_idx: int, rms: float, mulaw: PackedByteArray)
signal look_binary_received(seat_idx: int, yaw: float, pitch: float)

var _ws: WebSocketPeer = null
var _was_open: bool = false
var _intentional_close: bool = false
var _ping_accum: float = 0.0
var _seq_out: int = 0
var _last_url: String = ""


func _exit_tree() -> void:
	disconnect_from_room(1000, "client_exit")


func _process(delta: float) -> void:
	if _ws == null:
		return

	_ws.poll()
	var state: int = _ws.get_ready_state()

	if state == WebSocketPeer.STATE_OPEN:
		if not _was_open:
			_was_open = true
			_ping_accum = 0.0
			connected.emit()

		while _ws != null and _ws.get_ready_state() == WebSocketPeer.STATE_OPEN and _ws.get_available_packet_count() > 0:
			var pkt: PackedByteArray = _ws.get_packet()
			var is_text: bool = _ws.was_string_packet()
			_dispatch_packet(pkt, is_text)

		if _ws != null and _ws.get_ready_state() == WebSocketPeer.STATE_OPEN:
			_ping_accum += delta
			if _ping_accum >= PING_INTERVAL_SEC:
				_ping_accum = 0.0
				send_json("sys.ping", "", {"ts": int(Time.get_unix_time_from_system() * 1000.0)})
	elif state == WebSocketPeer.STATE_CLOSED:
		var close_code: int = _ws.get_close_code()
		var close_reason: String = _ws.get_close_reason().strip_edges()
		var had_opened: bool = _was_open
		var intentional: bool = _intentional_close

		_ws = null
		_was_open = false
		_intentional_close = false
		_ping_accum = 0.0

		if not intentional:
			var reason_text: String = L10n.translate_room_reason(close_reason)
			if reason_text.is_empty():
				if not had_opened:
					reason_text = L10n.pick("无法建立实时房间连接，请检查网络连接后重试", "Failed to connect to the live room. Check your network and retry.")
				elif close_code != -1 and close_code != 1000:
					reason_text = L10n.pick("实时房间连接已断开 (code=%d)", "Room connection closed (code=%d)", [close_code])
				else:
					reason_text = L10n.pick("与房间服务器的连接已断开", "Disconnected from the room server.")
			disconnected.emit(reason_text)


# --- Connection Lifecycle ---

func connect_to_room(ws_url: String) -> Error:
	var clean_url: String = ws_url.strip_edges()
	var lower_url: String = clean_url.to_lower()
	if clean_url.is_empty() or (not lower_url.begins_with("ws://") and not lower_url.begins_with("wss://")):
		return ERR_INVALID_PARAMETER

	disconnect_from_room(1000, "reconnect")

	var peer := WebSocketPeer.new()
	peer.inbound_buffer_size = INBOUND_BUFFER_SIZE
	peer.outbound_buffer_size = OUTBOUND_BUFFER_SIZE

	var err: Error = peer.connect_to_url(clean_url)
	if err != OK:
		return err

	_ws = peer
	_was_open = false
	_intentional_close = false
	_ping_accum = 0.0
	_seq_out = 0
	_last_url = clean_url
	return OK


func disconnect_from_room(code: int = 1000, reason: String = "") -> void:
	_intentional_close = true
	if _ws != null:
		var state: int = _ws.get_ready_state()
		if state == WebSocketPeer.STATE_OPEN or state == WebSocketPeer.STATE_CONNECTING:
			_ws.close(code, reason)
		_ws = null
	_was_open = false
	_ping_accum = 0.0


func is_ws_open() -> bool:
	return _ws != null and _ws.get_ready_state() == WebSocketPeer.STATE_OPEN


func get_ready_state() -> int:
	if _ws == null:
		return WebSocketPeer.STATE_CLOSED
	return _ws.get_ready_state()


# --- Outbound Framing ---

func send_json(msg_type: String, to: String, payload: Dictionary = {}) -> void:
	if not is_ws_open():
		return
	var clean_type: String = msg_type.strip_edges()
	if clean_type.is_empty():
		return

	_seq_out += 1
	var envelope: Dictionary = {
		"t": clean_type,
		"seq": _seq_out,
		"p": payload,
	}
	var clean_to: String = to.strip_edges()
	if not clean_to.is_empty():
		envelope["to"] = clean_to

	_ws.send_text(JSON.stringify(envelope))


func send_voice_binary(seat_idx: int, rms: float, mulaw: PackedByteArray) -> void:
	if not is_ws_open() or mulaw.is_empty():
		return
	var frame: PackedByteArray = encode_voice_frame(seat_idx, rms, mulaw)
	_ws.send(frame, WebSocketPeer.WRITE_MODE_BINARY)


func send_look_binary(seat_idx: int, yaw: float, pitch: float) -> void:
	if not is_ws_open():
		return
	var frame: PackedByteArray = encode_look_frame(seat_idx, yaw, pitch)
	_ws.send(frame, WebSocketPeer.WRITE_MODE_BINARY)


# --- Static Binary Wire Codecs (Directly Unit-Testable) ---

static func encode_voice_frame(seat_idx: int, rms: float, mulaw: PackedByteArray) -> PackedByteArray:
	var clamped_rms: float = clampf(rms if is_finite(rms) else 0.0, 0.0, 1.0)
	var rms_u16: int = clampi(int(roundf(clamped_rms * 65535.0)), 0, 65535)
	var frame := PackedByteArray()
	frame.resize(VOICE_HEADER_SIZE)
	frame[0] = FRAME_VOICE
	frame[1] = clampi(seat_idx, 0, 255)
	frame[2] = rms_u16 & 0xFF
	frame[3] = (rms_u16 >> 8) & 0xFF
	if not mulaw.is_empty():
		frame.append_array(mulaw)
	return frame


static func decode_voice_frame(packet: PackedByteArray) -> Dictionary:
	if packet.size() < VOICE_HEADER_SIZE or int(packet[0]) != FRAME_VOICE:
		return {}
	var seat_idx: int = int(packet[1])
	var rms_u16: int = int(packet[2]) | (int(packet[3]) << 8)
	var rms: float = float(rms_u16) / 65535.0
	var mulaw: PackedByteArray = packet.slice(VOICE_HEADER_SIZE)
	return {
		"ok": true,
		"seat_idx": seat_idx,
		"rms": rms,
		"mulaw": mulaw,
	}


static func encode_look_frame(seat_idx: int, yaw: float, pitch: float) -> PackedByteArray:
	var syaw: float = yaw if is_finite(yaw) else 0.0
	var spitch: float = pitch if is_finite(pitch) else 0.0
	var spb := StreamPeerBuffer.new()
	spb.big_endian = false
	spb.put_u8(FRAME_LOOK)
	spb.put_u8(clampi(seat_idx, 0, 255))
	spb.put_float(syaw)
	spb.put_float(spitch)
	return spb.data_array


static func decode_look_frame(packet: PackedByteArray) -> Dictionary:
	if packet.size() != LOOK_FRAME_SIZE or int(packet[0]) != FRAME_LOOK:
		return {}
	var spb := StreamPeerBuffer.new()
	spb.big_endian = false
	spb.data_array = packet
	spb.seek(0)
	var _frame_type: int = spb.get_u8()
	var seat_idx: int = spb.get_u8()
	var yaw: float = spb.get_float()
	var pitch: float = spb.get_float()
	return {
		"ok": true,
		"seat_idx": seat_idx,
		"yaw": yaw if is_finite(yaw) else 0.0,
		"pitch": pitch if is_finite(pitch) else 0.0,
	}


# --- Inbound Dispatch ---

func _dispatch_packet(pkt: PackedByteArray, is_text: bool) -> void:
	if pkt.is_empty():
		return

	if is_text:
		var text: String = pkt.get_string_from_utf8()
		var json := JSON.new()
		if json.parse(text) == OK and json.data is Dictionary:
			json_received.emit(json.data as Dictionary)
		return

	var frame_type: int = int(pkt[0])
	if frame_type == FRAME_VOICE:
		var v: Dictionary = decode_voice_frame(pkt)
		if not v.is_empty():
			voice_binary_received.emit(int(v["seat_idx"]), float(v["rms"]), v["mulaw"] as PackedByteArray)
	elif frame_type == FRAME_LOOK:
		var l: Dictionary = decode_look_frame(pkt)
		if not l.is_empty():
			look_binary_received.emit(int(l["seat_idx"]), float(l["yaw"]), float(l["pitch"]))
