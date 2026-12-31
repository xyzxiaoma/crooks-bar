class_name VoiceChat
extends Node

## Real-time spatial microphone voice chat for Crook's Bar (Godot 4.3).
## - Dynamically provisions a muted "MicCapture" bus with AudioEffectCapture (no .tres edits).
## - Resamples microphone capture cleanly to 16000 Hz mono in 30 ms frames (480 samples).
## - Compresses frames using fast LUT-accelerated 8-bit ITU-T G.711 mu-law (~16 KB/s per speaker).
## - Defaults to Continuous Open Mic ("open" / "vad") with VAD + smooth hangover (toggled ON/OFF via [M]),
##   and optionally supports Push-to-Talk ("ptt", [V]).
## - Plays each remote player's voice spatially from their 3D seat head Node3D via AudioStreamPlayer3D
##   + AudioStreamGenerator (falling back to 2D AudioStreamPlayer while in the Lobby!).
## - Emits speaker_rms_changed(pid, rms) with smooth decay to 0.0 for real-time jaw lip-sync & HUD glow.
## - Degrades gracefully on headless / Dummy audio drivers or systems without a microphone.

const SAMPLE_RATE := 16000.0
const FRAME_SAMPLES := 480           # 30 ms @ 16000 Hz (~33.3 pkt/s, ~16 KB/s)
const GENERATOR_BUFFER_SEC := 0.25
const MIC_BUS_NAME := "MicCapture"
const VAD_HANGOVER_SEC := 0.24
const PTT_HANGOVER_SEC := 0.12
const RMS_DECAY_RATE := 11.0
const RMS_SILENCE_EPS := 0.004
const MAX_PENDING_PCM := 9600        # 600 ms ring cap to avoid runaway latency

signal voice_frame_encoded(encoded_pcm: PackedByteArray, rms: float)
signal speaker_rms_changed(pid: String, rms: float)
signal local_rms_changed(rms: float)
signal speaking_state_changed(speaking: bool)

static var _mulaw_enc_mag_lut: PackedByteArray = PackedByteArray()
static var _mulaw_dec_lut: PackedFloat32Array = PackedFloat32Array()

var vad_threshold: float = 0.018

var _mic_mode: String = "open"       # "open" (continuous VAD) | "ptt"
var _ptt_active: bool = false
var _muted: bool = false
var _lobby_mic_test: bool = false
var _speaking: bool = false
var _local_rms: float = 0.0
var _raw_mic_rms: float = 0.0
var _vad_hangover: float = 0.0
var _ptt_hangover: float = 0.0

var _capture_available: bool = false
var _capture_effect: AudioEffectCapture = null
var _mic_player: AudioStreamPlayer = null
var _pcm_accum: PackedFloat32Array = PackedFloat32Array()
var _resample_phase: float = 0.0
var _last_mono_sample: float = 0.0

var _bound_net: NetManager = null
var _seat_head_nodes: Dictionary = {}   # pid -> Node3D
var _remote_players: Dictionary = {}    # pid -> AudioStreamPlayer3D | AudioStreamPlayer
var _remote_playbacks: Dictionary = {}  # pid -> AudioStreamGeneratorPlayback
var _remote_rms: Dictionary = {}        # pid -> float

var _peer_muted: Dictionary = {}        # int seat_pid -> bool
var _peer_volumes: Dictionary = {}      # int seat_pid -> float (linear 0.0..2.0)
var _voice_master_volume: float = 1.0
var _selected_input_device: String = ""


func _ready() -> void:
	_ensure_mulaw_luts()
	_setup_mic_capture()


func _exit_tree() -> void:
	if _mic_player != null:
		_mic_player.stop()
	unbind_remote_speakers()
	_unbind_network()


func _process(delta: float) -> void:
	_process_mic_capture(delta)
	_decay_remote_rms(delta)


# --- Public Configuration & State API ---

func bind_network(net: NetManager) -> void:
	_unbind_network()
	if net == null:
		return
	_bound_net = net
	if not voice_frame_encoded.is_connected(_bound_net.send_voice_packet):
		voice_frame_encoded.connect(_bound_net.send_voice_packet)
	if not _bound_net.voice_packet_received.is_connected(receive_voice_packet):
		_bound_net.voice_packet_received.connect(receive_voice_packet)


func _unbind_network() -> void:
	if _bound_net == null or not is_instance_valid(_bound_net):
		_bound_net = null
		return
	if voice_frame_encoded.is_connected(_bound_net.send_voice_packet):
		voice_frame_encoded.disconnect(_bound_net.send_voice_packet)
	if _bound_net.voice_packet_received.is_connected(receive_voice_packet):
		_bound_net.voice_packet_received.disconnect(receive_voice_packet)
	_bound_net = null


func set_mic_mode(mode: String) -> void:
	var clean: String = mode.strip_edges().to_lower()
	if clean == "muted":
		set_muted(true)
		return
	_mic_mode = "open" if (clean == "open" or clean == "vad") else "ptt"
	if _mic_mode == "ptt" and not _ptt_active:
		_vad_hangover = 0.0
		_set_speaking(false)


func set_mode(mode: String) -> void:
	set_mic_mode(mode)


func get_mic_mode() -> String:
	return _mic_mode


func set_ptt_active(active: bool) -> void:
	if _ptt_active == active:
		return
	_ptt_active = active
	if _ptt_active and not _muted:
		_ptt_hangover = PTT_HANGOVER_SEC
	elif not _ptt_active and _mic_mode == "ptt":
		_ptt_hangover = minf(_ptt_hangover, PTT_HANGOVER_SEC)


func set_ptt_held(active: bool) -> void:
	set_ptt_active(active)


func is_ptt_active() -> bool:
	return _ptt_active


func set_muted(muted: bool) -> void:
	_muted = muted
	if _muted:
		_vad_hangover = 0.0
		_ptt_hangover = 0.0
		_set_speaking(false)
		_update_local_rms(0.0)


func toggle_mute() -> bool:
	set_muted(not _muted)
	return _muted


func is_muted() -> bool:
	return _muted


func set_lobby_mic_test(enabled: bool) -> void:
	_lobby_mic_test = enabled


func set_vad_threshold(threshold: float) -> void:
	vad_threshold = clampf(threshold, 0.002, 0.5)


func get_vad_threshold() -> float:
	return vad_threshold


func set_voice_master_volume(linear: float) -> void:
	var val: float = linear if is_finite(linear) else 1.0
	_voice_master_volume = clampf(val, 0.0, 2.0)
	_refresh_all_remote_volumes()


func get_voice_master_volume() -> float:
	return _voice_master_volume


func set_peer_muted(pid: int, muted: bool) -> void:
	if muted:
		_peer_muted[pid] = true
	else:
		_peer_muted.erase(pid)
	var key: String = _pid_int_to_str(pid)
	_apply_remote_player_volume(key)
	if muted and float(_remote_rms.get(key, 0.0)) > 0.0:
		_remote_rms[key] = 0.0
		speaker_rms_changed.emit(key, 0.0)


func is_peer_muted(pid: int) -> bool:
	return bool(_peer_muted.get(pid, false))


func get_muted_peers() -> Dictionary:
	return _peer_muted.duplicate()


func set_peer_volume(pid: int, linear: float) -> void:
	var val: float = linear if is_finite(linear) else 1.0
	_peer_volumes[pid] = clampf(val, 0.0, 2.0)
	_apply_remote_player_volume(_pid_int_to_str(pid))


func get_peer_volume(pid: int) -> float:
	return float(_peer_volumes.get(pid, 1.0))


func get_input_devices() -> PackedStringArray:
	if _is_headless_or_dummy_audio():
		return PackedStringArray()
	return AudioServer.get_input_device_list()


func set_input_device(device_name: String) -> void:
	var clean: String = device_name.strip_edges()
	_selected_input_device = clean
	if _is_headless_or_dummy_audio():
		return
	var devices: PackedStringArray = AudioServer.get_input_device_list()
	if devices.is_empty():
		return
	if clean.is_empty():
		if devices.has("Default"):
			AudioServer.input_device = "Default"
		else:
			AudioServer.input_device = str(devices[0])
	elif devices.has(clean):
		AudioServer.input_device = clean


func get_input_device() -> String:
	if _is_headless_or_dummy_audio():
		return _selected_input_device
	return AudioServer.input_device


func is_speaking() -> bool:
	return _speaking and not _muted


func is_capture_available() -> bool:
	return _capture_available


func get_local_rms() -> float:
	return 0.0 if _muted else _local_rms


func get_speaker_rms(pid: String) -> float:
	return float(_remote_rms.get(pid, 0.0))


# --- Per-Seat 3D Spatial Playback Binding ---

func bind_remote_speakers(seat_head_nodes: Dictionary) -> void:
	unbind_remote_speakers()
	for pid_var in seat_head_nodes.keys():
		var pid: String = str(pid_var)
		var head_node: Variant = seat_head_nodes[pid_var]
		if head_node is Node3D and is_instance_valid(head_node):
			_seat_head_nodes[pid] = head_node
			_ensure_speaker_player(pid)


func unbind_remote_speakers() -> void:
	for pid_var in _remote_players.keys():
		var pl: Variant = _remote_players[pid_var]
		if pl is Node and is_instance_valid(pl):
			(pl as Node).queue_free()
	_remote_players.clear()
	_remote_playbacks.clear()
	_seat_head_nodes.clear()
	for pid_var in _remote_rms.keys():
		var pid: String = str(pid_var)
		if float(_remote_rms[pid]) > 0.0:
			_remote_rms[pid] = 0.0
			speaker_rms_changed.emit(pid, 0.0)
	_remote_rms.clear()


func receive_voice_packet(sender_pid: String, encoded_pcm: PackedByteArray, rms: float) -> void:
	if sender_pid.is_empty() or encoded_pcm.is_empty():
		return

	var pid_idx: int = _pid_str_to_int(sender_pid)
	if pid_idx >= 0 and is_peer_muted(pid_idx):
		if float(_remote_rms.get(sender_pid, 0.0)) > 0.0:
			_remote_rms[sender_pid] = 0.0
			speaker_rms_changed.emit(sender_pid, 0.0)
		return

	var decoded: PackedFloat32Array = decode_mulaw(encoded_pcm)
	var computed_rms: float = compute_rms(decoded)
	var eff_rms: float = clampf(maxf(rms, computed_rms * 2.2), 0.0, 1.0)

	var prev_rms: float = float(_remote_rms.get(sender_pid, 0.0))
	var next_rms: float = maxf(eff_rms, prev_rms * 0.65)
	_remote_rms[sender_pid] = next_rms
	speaker_rms_changed.emit(sender_pid, next_rms)

	var playback: AudioStreamGeneratorPlayback = _ensure_speaker_playback(sender_pid)
	if playback == null:
		return

	var avail: int = playback.get_frames_available()
	if avail <= 0:
		return

	var count: int = mini(avail, decoded.size())
	var frames := PackedVector2Array()
	frames.resize(count)
	for i in range(count):
		var s: float = decoded[i]
		frames[i] = Vector2(s, s)
	playback.push_buffer(frames)


# --- Static Mu-Law Codec & RMS Math (Unit-Testable Headlessly!) ---

static func _ensure_mulaw_luts() -> void:
	if _mulaw_enc_mag_lut.size() == 4096 and _mulaw_dec_lut.size() == 256:
		return

	var inv_ln_256: float = 1.0 / log(256.0)
	_mulaw_enc_mag_lut.resize(4096)
	for i in range(4096):
		var mag: float = float(i) / 4095.0
		var y: float = log(1.0 + 255.0 * mag) * inv_ln_256
		_mulaw_enc_mag_lut[i] = clampi(int(round(y * 127.0)), 0, 127)

	_mulaw_dec_lut.resize(256)
	for b in range(256):
		var raw: int = b ^ 0xFF
		var neg: bool = (raw & 0x80) != 0
		var q: int = raw & 0x7F
		if q == 0:
			_mulaw_dec_lut[b] = 0.0
		else:
			var mag: float = (pow(256.0, float(q) / 127.0) - 1.0) / 255.0
			_mulaw_dec_lut[b] = -mag if neg else mag


static func encode_mulaw(samples: PackedFloat32Array) -> PackedByteArray:
	_ensure_mulaw_luts()
	var n: int = samples.size()
	var out := PackedByteArray()
	out.resize(n)
	for i in range(n):
		var s: float = clampf(samples[i], -1.0, 1.0)
		var sign_bit: int = 0x80 if s < 0.0 else 0x00
		var idx: int = clampi(int(round(absf(s) * 4095.0)), 0, 4095)
		var q: int = int(_mulaw_enc_mag_lut[idx])
		out[i] = (sign_bit | q) ^ 0xFF
	return out


static func decode_mulaw(encoded: PackedByteArray) -> PackedFloat32Array:
	_ensure_mulaw_luts()
	var n: int = encoded.size()
	var out := PackedFloat32Array()
	out.resize(n)
	for i in range(n):
		out[i] = _mulaw_dec_lut[int(encoded[i])]
	return out


static func compute_rms(samples: PackedFloat32Array) -> float:
	var n: int = samples.size()
	if n == 0:
		return 0.0
	var acc: float = 0.0
	for i in range(n):
		var s: float = samples[i]
		acc += s * s
	return sqrt(acc / float(n))


# --- Internal Microphone Capture Pipeline ---

func _is_headless_or_dummy_audio() -> bool:
	if DisplayServer.get_name().to_lower() == "headless":
		return true
	var cmd_args: PackedStringArray = OS.get_cmdline_args()
	for i in range(cmd_args.size()):
		var arg: String = str(cmd_args[i]).to_lower()
		if arg == "--headless" or arg == "--audio-driver=dummy":
			return true
		if arg == "--audio-driver" and i + 1 < cmd_args.size() and str(cmd_args[i + 1]).to_lower() == "dummy":
			return true
	return false


func _setup_mic_capture() -> void:
	_capture_available = false
	_capture_effect = null

	if _is_headless_or_dummy_audio():
		return
	if not bool(ProjectSettings.get_setting("audio/driver/enable_input", false)):
		return
	var input_devices: PackedStringArray = AudioServer.get_input_device_list()
	if input_devices.is_empty():
		return

	var bus_idx: int = AudioServer.get_bus_index(MIC_BUS_NAME)
	if bus_idx == -1:
		AudioServer.add_bus()
		bus_idx = AudioServer.get_bus_count() - 1
		AudioServer.set_bus_name(bus_idx, MIC_BUS_NAME)

	# Keep MicCapture muted so local player never hears microphone echo!
	# In Godot 4.3, AudioEffectCapture runs before the final bus mute stage.
	AudioServer.set_bus_mute(bus_idx, true)

	for fx_i in range(AudioServer.get_bus_effect_count(bus_idx)):
		var fx: AudioEffect = AudioServer.get_bus_effect(bus_idx, fx_i)
		if fx is AudioEffectCapture:
			_capture_effect = fx as AudioEffectCapture
			break

	if _capture_effect == null:
		var cap := AudioEffectCapture.new()
		cap.buffer_length = 0.25
		AudioServer.add_bus_effect(bus_idx, cap)
		_capture_effect = cap

	if _mic_player == null:
		_mic_player = AudioStreamPlayer.new()
		_mic_player.name = "MicInputPlayer"
		_mic_player.stream = AudioStreamMicrophone.new()
		_mic_player.bus = MIC_BUS_NAME
		add_child(_mic_player)

	_mic_player.play()
	_capture_available = true


func _process_mic_capture(delta: float) -> void:
	if _vad_hangover > 0.0:
		_vad_hangover = maxf(0.0, _vad_hangover - delta)
	if _ptt_hangover > 0.0 and not _ptt_active:
		_ptt_hangover = maxf(0.0, _ptt_hangover - delta)

	if not _capture_available or _capture_effect == null:
		if _local_rms > 0.0:
			_update_local_rms(0.0)
		_set_speaking(false)
		return

	var needs_capture: bool = _lobby_mic_test or (_bound_net != null and is_instance_valid(_bound_net) and _bound_net.is_online())
	if _muted or not needs_capture:
		if _capture_effect.get_frames_available() > 0:
			_capture_effect.clear_buffer()
		if not _pcm_accum.is_empty():
			_pcm_accum.clear()
		_update_local_rms(0.0)
		_set_speaking(false)
		return

	var avail_frames: int = _capture_effect.get_frames_available()
	if avail_frames <= 0:
		# Smoothly decay local RMS when no new frames arrived yet
		if _local_rms > 0.0:
			var decayed: float = _local_rms * exp(-delta * RMS_DECAY_RATE)
			_update_local_rms(0.0 if decayed < RMS_SILENCE_EPS else decayed)
		if _vad_hangover <= 0.0 and not (_mic_mode == "ptt" and (_ptt_active or _ptt_hangover > 0.0)):
			_set_speaking(false)
		return

	var stereo_buf: PackedVector2Array = _capture_effect.get_buffer(avail_frames)

	_append_resampled_mono(stereo_buf)

	if _pcm_accum.size() > MAX_PENDING_PCM:
		_pcm_accum = _pcm_accum.slice(_pcm_accum.size() - FRAME_SAMPLES)

	var transmitted_any: bool = false
	while _pcm_accum.size() >= FRAME_SAMPLES:
		var frame: PackedFloat32Array = _pcm_accum.slice(0, FRAME_SAMPLES)
		_pcm_accum = _pcm_accum.slice(FRAME_SAMPLES)

		var raw_rms: float = compute_rms(frame)
		var display_rms: float = clampf(raw_rms * 2.6, 0.0, 1.0)
		_raw_mic_rms = maxf(display_rms, _raw_mic_rms * 0.6)

		var should_send: bool = false
		if _mic_mode == "ptt":
			if _ptt_active:
				_ptt_hangover = PTT_HANGOVER_SEC
				should_send = true
			elif _ptt_hangover > 0.0:
				should_send = true
		else:
			if raw_rms >= vad_threshold:
				_vad_hangover = VAD_HANGOVER_SEC
				should_send = true
			elif _vad_hangover > 0.0:
				should_send = true

		if should_send:
			transmitted_any = true
			_set_speaking(true)
			_update_local_rms(maxf(display_rms, _local_rms * 0.55))
			var encoded: PackedByteArray = encode_mulaw(frame)
			voice_frame_encoded.emit(encoded, display_rms)
		elif _lobby_mic_test:
			_update_local_rms(maxf(display_rms, _local_rms * 0.55))

	if not transmitted_any:
		var keep_active: bool = (_mic_mode == "ptt" and (_ptt_active or _ptt_hangover > 0.0)) or (_mic_mode == "open" and _vad_hangover > 0.0)
		if not keep_active:
			_set_speaking(false)
			if not _lobby_mic_test and _local_rms > 0.0:
				var decayed_idle: float = _local_rms * exp(-delta * RMS_DECAY_RATE)
				_update_local_rms(0.0 if decayed_idle < RMS_SILENCE_EPS else decayed_idle)


func _append_resampled_mono(stereo_buf: PackedVector2Array) -> void:
	var n: int = stereo_buf.size()
	if n == 0:
		return

	var src_rate: float = maxf(8000.0, float(AudioServer.get_mix_rate()))
	var step: float = src_rate / SAMPLE_RATE
	var pos: float = _resample_phase
	var out_chunk := PackedFloat32Array()

	while pos < float(n):
		var i0: int = int(floor(pos))
		var frac: float = pos - float(i0)
		var s0: float
		if i0 < 0:
			s0 = _last_mono_sample
		else:
			var v0: Vector2 = stereo_buf[i0]
			s0 = 0.5 * (v0.x + v0.y)
		var i1: int = mini(i0 + 1, n - 1)
		var v1: Vector2 = stereo_buf[i1]
		var s1: float = 0.5 * (v1.x + v1.y)
		out_chunk.append(lerpf(s0, s1, frac))
		pos += step

	_resample_phase = pos - float(n)
	var vlast: Vector2 = stereo_buf[n - 1]
	_last_mono_sample = 0.5 * (vlast.x + vlast.y)

	if not out_chunk.is_empty():
		_pcm_accum.append_array(out_chunk)


# --- Internal Remote Spatial Audio Helpers ---

func _ensure_speaker_player(pid: String) -> Node:
	if _remote_players.has(pid) and is_instance_valid(_remote_players[pid]):
		return _remote_players[pid] as Node

	var gen := AudioStreamGenerator.new()
	gen.mix_rate = SAMPLE_RATE
	gen.buffer_length = GENERATOR_BUFFER_SEC

	var head_node: Node3D = _seat_head_nodes.get(pid, null) as Node3D
	if head_node != null and is_instance_valid(head_node):
		var p3d := AudioStreamPlayer3D.new()
		p3d.name = "VoiceSpeaker3D_%s" % pid
		p3d.stream = gen
		p3d.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
		p3d.unit_size = 2.2
		p3d.max_distance = 10.0
		p3d.max_db = 6.0
		p3d.panning_strength = 1.15
		head_node.add_child(p3d)
		p3d.play()
		_remote_players[pid] = p3d
		_remote_playbacks[pid] = p3d.get_stream_playback()
		_apply_remote_player_volume(pid)
		return p3d

	# Lobby / unbound 2D fallback so friends can talk & test mics before entering 3D seats!
	var p2d := AudioStreamPlayer.new()
	p2d.name = "VoiceSpeaker2D_%s" % pid
	p2d.stream = gen
	add_child(p2d)
	p2d.play()
	_remote_players[pid] = p2d
	_remote_playbacks[pid] = p2d.get_stream_playback()
	_apply_remote_player_volume(pid)
	return p2d


func _pid_int_to_str(pid: int) -> String:
	return "p%d" % pid


func _pid_str_to_int(pid_str: String) -> int:
	var clean: String = pid_str.strip_edges().to_lower()
	if clean.begins_with("p") and clean.length() > 1:
		var suffix: String = clean.substr(1)
		if suffix.is_valid_int():
			return int(suffix)
	if clean.is_valid_int():
		return int(clean)
	return -1


func _linear_to_db_safe(linear: float) -> float:
	if not is_finite(linear) or linear <= 0.001:
		return -80.0
	return maxf(-80.0, 20.0 * log(clampf(linear, 0.001, 4.0)) / log(10.0))


func _compute_effective_volume_db(pid_str: String) -> float:
	var pid_idx: int = _pid_str_to_int(pid_str)
	if pid_idx >= 0 and is_peer_muted(pid_idx):
		return -80.0
	var peer_vol: float = get_peer_volume(pid_idx) if pid_idx >= 0 else 1.0
	return _linear_to_db_safe(_voice_master_volume * peer_vol)


func _apply_remote_player_volume(pid_str: String) -> void:
	if not _remote_players.has(pid_str):
		return
	var pl: Variant = _remote_players[pid_str]
	if not (pl is Node) or not is_instance_valid(pl):
		return
	var db: float = _compute_effective_volume_db(pid_str)
	if pl is AudioStreamPlayer3D:
		(pl as AudioStreamPlayer3D).volume_db = db
	elif pl is AudioStreamPlayer:
		(pl as AudioStreamPlayer).volume_db = db


func _refresh_all_remote_volumes() -> void:
	for pid_var in _remote_players.keys():
		_apply_remote_player_volume(str(pid_var))


func _ensure_speaker_playback(pid: String) -> AudioStreamGeneratorPlayback:
	var pl: Node = _ensure_speaker_player(pid)
	var pb: Variant = _remote_playbacks.get(pid, null)
	if pb is AudioStreamGeneratorPlayback:
		return pb as AudioStreamGeneratorPlayback

	if pl is AudioStreamPlayer3D:
		var p3d := pl as AudioStreamPlayer3D
		if not p3d.playing:
			p3d.play()
		pb = p3d.get_stream_playback()
	elif pl is AudioStreamPlayer:
		var p2d := pl as AudioStreamPlayer
		if not p2d.playing:
			p2d.play()
		pb = p2d.get_stream_playback()

	if pb is AudioStreamGeneratorPlayback:
		_remote_playbacks[pid] = pb
		return pb as AudioStreamGeneratorPlayback
	return null


func _decay_remote_rms(delta: float) -> void:
	if _remote_rms.is_empty():
		return
	var decay: float = exp(-delta * RMS_DECAY_RATE)
	var keys: Array = _remote_rms.keys()
	for pid_var in keys:
		var pid: String = str(pid_var)
		var cur: float = float(_remote_rms[pid])
		if cur <= 0.0:
			continue
		var nxt: float = cur * decay
		if nxt < RMS_SILENCE_EPS:
			nxt = 0.0
		if absf(nxt - cur) > 0.002 or nxt == 0.0:
			_remote_rms[pid] = nxt
			speaker_rms_changed.emit(pid, nxt)


func _update_local_rms(val: float) -> void:
	var clamped: float = clampf(val, 0.0, 1.0)
	if absf(clamped - _local_rms) > 0.003 or (clamped == 0.0 and _local_rms > 0.0):
		_local_rms = clamped
		local_rms_changed.emit(_local_rms)


func _set_speaking(active: bool) -> void:
	if _speaking == active:
		return
	_speaking = active
	speaking_state_changed.emit(_speaking)
