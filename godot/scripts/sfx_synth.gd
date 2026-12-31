class_name SfxSynth
extends Node

## High-presence 44.1kHz Stereo Audio Manager for Crook's Bar.
## Loads studio-mastered CC0 recorded Foley (cards, casino chips, whiskey glass,
## brass lighter, wood slams, revolver mechanics), expressive comedic Chinese character
## voice lines for all 4 playable characters + Landlord Owl, and seamless 30s Noir Jazz lounge loop
## from res://assets/audio/*.ogg. Zero robotic formant synth buzzers!

const SAMPLE_RATE := 22050
const AUDIO_DIR := "res://assets/audio"

const OGG_KEYS := [
	"slam", "slide", "box_slide", "box_latch", "box_open",
	"gold", "bomb", "snipe", "robin", "cock", "spin", "click", "bang", "bell",
	"peek", "swap", "card_flick", "card_deal", "card_whoosh",
	"relief", "victory", "heartbeat", "tick",
	"drink", "smoke", "table_slam", "emote_laugh", "coin_flip",
	"ui_hover", "ui_click", "ui_confirm", "ui_back", "ui_error",
	"ready_stamp", "chip_clink", "owl_hoot", "tavern_ambience",
	"bark_porky_laugh", "bark_porky_grunt", "bark_porky_shock", "bark_porky_sigh",
	"bark_clucky_laugh", "bark_clucky_cluck", "bark_clucky_shock", "bark_clucky_sigh",
	"bark_foxy_laugh", "bark_foxy_purr", "bark_foxy_shock", "bark_foxy_sigh",
	"bark_shiba_laugh", "bark_shiba_sigh", "bark_shiba_shock", "bark_shiba_grunt",
	"prop_lighter", "prop_card_hide", "prop_glass_clink", "prop_revolver_check",
]

var muted: bool = false:
	set(value):
		muted = value
		_sync_ambient_playback()

var _master_volume: float = 1.0
var _sfx_volume: float = 1.0
var _streams: Dictionary = {}
var _players: Array[AudioStreamPlayer] = []
var _next_player: int = 0
var _ambient_player: AudioStreamPlayer = null
var _ambient_mode: String = "menu"
var _ambient_gain_cur_db: float = -18.0
var _ambient_pitch_cur: float = 1.0
var _delayed_cues: Array[Dictionary] = []
var _last_bark_ms: Dictionary = {}
var _last_laugh_ms: Dictionary = {}
var _rng := RandomNumberGenerator.new()

func _ready() -> void:
	_rng.randomize()
	for i in range(16):
		var p := AudioStreamPlayer.new()
		p.volume_db = 0.0
		add_child(p)
		_players.append(p)

	# 1. Load all 44.1kHz stereo OGG assets (works both in exported PCK and direct/headless runs!)
	for key in OGG_KEYS:
		var stream := _load_ogg_stream("%s/%s.ogg" % [AUDIO_DIR, key], key == "tavern_ambience")
		if stream != null:
			_streams[key] = stream

	# 2. Aliases for UI & gameplay convenience
	_alias_if_present("cheat", "peek")
	_alias_if_present("hover", "ui_hover")
	_alias_if_present("confirm", "ui_confirm")
	_alias_if_present("back", "ui_back")
	_alias_if_present("error", "ui_error")
	_alias_if_present("tab", "ui_hover")

	# 3. Lightweight warm procedural beds for tension drone, relief exhale, and cigar ember crackle
	_streams["tension_drone"] = _make_tension_drone()
	_streams["relief_exhale"] = _make_relief_exhale()
	_streams["cigar_crackle"] = _make_cigar_crackle()

	# 4. Seamless Looping 30s Speakeasy Noir Jazz Lounge Player
	_ambient_player = AudioStreamPlayer.new()
	_ambient_player.name = "TavernAmbiencePlayer"
	if _streams.has("tavern_ambience"):
		_ambient_player.stream = _streams["tavern_ambience"]
	_ambient_player.volume_db = -80.0
	add_child(_ambient_player)
	_sync_ambient_playback()

func _alias_if_present(alias_key: String, target_key: String) -> void:
	if _streams.has(target_key):
		_streams[alias_key] = _streams[target_key]

func _load_ogg_stream(res_path: String, looping: bool = false) -> AudioStream:
	var stream: AudioStream = null
	if ResourceLoader.exists(res_path):
		var loaded := ResourceLoader.load(res_path)
		if loaded is AudioStream:
			stream = loaded as AudioStream
	if stream == null:
		var abs_path := ProjectSettings.globalize_path(res_path)
		if FileAccess.file_exists(abs_path):
			stream = AudioStreamOggVorbis.load_from_file(abs_path)
		elif FileAccess.file_exists(res_path):
			stream = AudioStreamOggVorbis.load_from_file(res_path)
	if stream is AudioStreamOggVorbis:
		(stream as AudioStreamOggVorbis).loop = looping
	return stream

func _process(dt: float) -> void:
	if not _delayed_cues.is_empty():
		var i := _delayed_cues.size() - 1
		while i >= 0:
			var cue: Dictionary = _delayed_cues[i]
			cue["t"] = float(cue["t"]) - dt
			if float(cue["t"]) <= 0.0:
				_delayed_cues.remove_at(i)
				play_char_bark(str(cue["cid"]), str(cue["kind"]), float(cue["vol"]))
			i -= 1
	if _ambient_player == null or _ambient_player.stream == null:
		return
	var audible := (not muted) and _master_volume > 0.001 and _sfx_volume > 0.001
	if not audible:
		if _ambient_player.playing:
			_ambient_player.stop()
		return
	if not _ambient_player.playing:
		_ambient_player.play()
	var tgt_db := _ambient_target_db(_ambient_mode)
	var tgt_pitch := _ambient_target_pitch(_ambient_mode)
	if absf(_ambient_gain_cur_db - tgt_db) > 0.02 or absf(_ambient_pitch_cur - tgt_pitch) > 0.002:
		var k := 1.0 - exp(-dt * 2.4)
		_ambient_gain_cur_db = lerpf(_ambient_gain_cur_db, tgt_db, k)
		_ambient_pitch_cur = lerpf(_ambient_pitch_cur, tgt_pitch, k)
		_ambient_player.volume_db = clampf(_ambient_gain_cur_db + _effective_gain_db(), -80.0, 0.0)
		_ambient_player.pitch_scale = clampf(_ambient_pitch_cur, 0.80, 1.12)

func _ambient_target_db(mode: String) -> float:
	match mode:
		"menu":
			return -14.5
		"match":
			return -20.5
		"tension":
			return -28.0
		"rent":
			return -23.5
		"gameover":
			return -17.5
		_:
			return -20.5

func _ambient_target_pitch(mode: String) -> float:
	match mode:
		"menu":
			return 1.00
		"match":
			return 0.99
		"tension":
			return 0.93
		"rent":
			return 0.90
		"gameover":
			return 0.98
		_:
			return 1.00

func _sync_ambient_playback() -> void:
	if _ambient_player == null or _ambient_player.stream == null:
		return
	var audible := (not muted) and _master_volume > 0.001 and _sfx_volume > 0.001
	if not audible:
		if _ambient_player.playing:
			_ambient_player.stop()
		return
	_ambient_player.volume_db = clampf(_ambient_gain_cur_db + _effective_gain_db(), -80.0, 0.0)
	_ambient_player.pitch_scale = clampf(_ambient_pitch_cur, 0.80, 1.12)
	if not _ambient_player.playing and is_inside_tree():
		_ambient_player.play()

func set_ambient_mode(mode: String) -> void:
	var norm := mode.strip_edges().to_lower()
	if norm.is_empty():
		norm = "menu"
	_ambient_mode = norm
	_sync_ambient_playback()

func get_ambient_mode() -> String:
	return _ambient_mode

func set_master_volume(linear: float) -> void:
	_master_volume = clampf(linear if is_finite(linear) else 1.0, 0.0, 1.0)
	_sync_ambient_playback()

func get_master_volume() -> float:
	return _master_volume

func set_sfx_volume(linear: float) -> void:
	_sfx_volume = clampf(linear if is_finite(linear) else 1.0, 0.0, 1.0)
	_sync_ambient_playback()

func get_sfx_volume() -> float:
	return _sfx_volume

func _effective_gain_db() -> float:
	return UserSettings.linear_to_log_db(_master_volume * _sfx_volume)

func play(key: String, vol_offset_db: float = 0.0, pitch_scale: float = 1.0) -> void:
	if muted or _master_volume <= 0.001 or _sfx_volume <= 0.001:
		return
	if not _streams.has(key) or _players.is_empty():
		return
	var p: AudioStreamPlayer = _players[_next_player]
	_next_player = (_next_player + 1) % _players.size()
	p.volume_db = clampf(vol_offset_db + _effective_gain_db(), -80.0, 6.0)
	p.pitch_scale = clampf(pitch_scale if is_finite(pitch_scale) else 1.0, 0.25, 4.0)
	p.stream = _streams[key]
	p.play()

func play_varied(key: String, vol_offset_db: float = 0.0, pitch_spread: float = 0.04) -> void:
	var spread := clampf(pitch_spread, 0.0, 0.20)
	var pitch := 1.0 + _rng.randf_range(-spread, spread)
	play(key, vol_offset_db, pitch)

func get_char_bark_key(char_id: String, kind: String) -> String:
	var cid := char_id.strip_edges().to_lower()
	var k := kind.strip_edges().to_lower()
	var is_sigh := k in ["sigh", "relief", "pass", "drink", "smoke"]
	var is_angry := k in ["angry", "slam", "threat", "grunt"]
	var is_shock := k in ["shock", "panic", "snipe", "bomb"]
	match cid:
		"don-porky":
			if k == "laugh":
				return "bark_porky_laugh"
			if is_shock:
				return "bark_porky_shock"
			if is_sigh:
				return "bark_porky_sigh"
			return "bark_porky_grunt"
		"clucky":
			if k == "laugh":
				return "bark_clucky_laugh"
			if is_shock or is_angry:
				return "bark_clucky_shock"
			if is_sigh:
				return "bark_clucky_sigh"
			return "bark_clucky_cluck"
		"madame-foxy":
			if k == "laugh":
				return "bark_foxy_laugh"
			if is_shock or is_angry:
				return "bark_foxy_shock"
			if is_sigh:
				return "bark_foxy_sigh"
			return "bark_foxy_purr"
		"deadpan-shiba":
			if k == "laugh":
				return "bark_shiba_laugh"
			if is_shock:
				return "bark_shiba_shock"
			if is_angry or k in ["smug", "ready", "coin"]:
				return "bark_shiba_grunt"
			return "bark_shiba_sigh"
		_:
			return "emote_laugh" if k == "laugh" else "bark_porky_grunt"

func play_char_bark(char_id: String, kind: String, vol_offset_db: float = -4.5) -> void:
	var cid := char_id.strip_edges().to_lower()
	var k := kind.strip_edges().to_lower()
	var now_ms := Time.get_ticks_msec()
	if k == "laugh":
		# Never let a preceding non-laugh card bark swallow [4] 狂笑; guard only against rapid double-trigger spam
		if not cid.is_empty():
			var prev_laugh_ms := int(_last_laugh_ms.get(cid, -99999))
			if (now_ms - prev_laugh_ms) < 350:
				return
			_last_laugh_ms[cid] = now_ms
			_last_bark_ms[cid] = now_ms
		var laugh_key := get_char_bark_key(char_id, k)
		# Give signature laughs clear front-and-center presence (local [4] plays near -1 dB, remote/AI stays spatial)
		var laugh_db := clampf(vol_offset_db + 2.5, -24.0, 2.0)
		play_varied(laugh_key, laugh_db, 0.02)
		return
	if not cid.is_empty() and k != "pick":
		var prev_ms := int(_last_bark_ms.get(cid, -99999))
		if (now_ms - prev_ms) < 950:
			return
	if not cid.is_empty():
		_last_bark_ms[cid] = now_ms
	var key := get_char_bark_key(char_id, kind)
	play_varied(key, vol_offset_db, 0.03)

func play_emote(emote_id: String, char_id: String = "", vol_offset_db: float = 0.0) -> void:
	var eid := emote_id.strip_edges().to_lower()
	match eid:
		"laugh":
			if not char_id.strip_edges().is_empty():
				play_char_bark(char_id, "laugh", vol_offset_db - 2.5)
			else:
				play_varied("emote_laugh", vol_offset_db, 0.03)
		"drink":
			play_varied("drink", vol_offset_db, 0.04)
		"smoke":
			play_varied("smoke", vol_offset_db, 0.04)
		"slam_point":
			play_varied("table_slam", vol_offset_db, 0.05)
		"coin_flip":
			play_varied("coin_flip", vol_offset_db, 0.04)

func play_char_bark_delayed(char_id: String, kind: String, delay_sec: float, vol_offset_db: float = -3.0) -> void:
	if char_id.strip_edges().is_empty():
		return
	if delay_sec <= 0.01:
		play_char_bark(char_id, kind, vol_offset_db)
		return
	_delayed_cues.append({
		"cid": char_id,
		"kind": kind,
		"t": clampf(delay_sec, 0.01, 2.5),
		"vol": vol_offset_db,
	})

func get_stream_keys() -> Array[String]:
	var out: Array[String] = []
	for k in _streams.keys():
		out.append(str(k))
	out.sort()
	return out

func get_stream(key: String) -> AudioStream:
	return _streams.get(key, null) as AudioStream

# --- Lightweight Warm Procedural Sub-Layers (Drone / Exhale / Ember Crackle) ---

func _pack_wav(samples: PackedFloat32Array) -> AudioStreamWAV:
	var bytes := PackedByteArray()
	bytes.resize(samples.size() * 2)
	for i in range(samples.size()):
		var s: int = clampi(int(samples[i] * 32767.0), -32767, 32767)
		bytes.encode_s16(i * 2, s)
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = SAMPLE_RATE
	wav.stereo = false
	wav.data = bytes
	return wav

func _make_tension_drone() -> AudioStreamWAV:
	var dur := 1.85
	var n := int(SAMPLE_RATE * dur)
	var arr := PackedFloat32Array()
	arr.resize(n)
	for i in range(n):
		var t := float(i) / SAMPLE_RATE
		var env := smoothstep(0.0, 0.28, t) * exp(-maxf(0.0, t - 0.30) * 1.45)
		var pulse := 0.84 + 0.16 * sin(TAU * 1.6 * t)
		var sub := sin(TAU * 55.0 * t) * 0.56 + sin(TAU * 82.41 * t) * 0.26 + sin(TAU * 116.54 * t) * 0.14
		arr[i] = clampf(tanh(sub * env * pulse * 0.85), -0.92, 0.92)
	return _pack_wav(arr)

func _make_relief_exhale() -> AudioStreamWAV:
	var dur := 0.88
	var n := int(SAMPLE_RATE * dur)
	var arr := PackedFloat32Array()
	arr.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = 313
	var lp_a := 0.0
	var lp_b := 0.0
	for i in range(n):
		var t := float(i) / SAMPLE_RATE
		var u := t / dur
		var wn := rng.randf_range(-1.0, 1.0)
		lp_a = lerpf(lp_a, wn, lerpf(0.20, 0.07, u))
		lp_b = lerpf(lp_b, wn, 0.035)
		var env := smoothstep(0.0, 0.10, t) * exp(-maxf(0.0, t - 0.10) * 3.4)
		arr[i] = clampf((lp_a - lp_b * 0.65) * env * 0.72, -0.90, 0.90)
	return _pack_wav(arr)

func _make_cigar_crackle() -> AudioStreamWAV:
	var dur := 0.95
	var n := int(SAMPLE_RATE * dur)
	var arr := PackedFloat32Array()
	arr.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = 909
	var prev_wn := 0.0
	var lp := 0.0
	var cr_env := 0.0
	var cr_f := 2600.0
	for i in range(n):
		var t := float(i) / SAMPLE_RATE
		var u := t / dur
		var wn := rng.randf_range(-1.0, 1.0)
		var hp := wn - prev_wn * 0.84
		prev_wn = wn
		lp = lerpf(lp, wn, 0.22)
		var env := sin(u * PI)
		if rng.randf() < (0.010 + 0.015 * env):
			cr_env = rng.randf_range(0.30, 0.82) * env
			cr_f = rng.randf_range(2100.0, 4400.0)
		cr_env *= 0.960
		var crackle := (hp * 0.65 + sin(TAU * cr_f * t) * 0.35) * cr_env * 0.60
		var draw := lp * env * 0.28
		arr[i] = clampf(tanh((crackle + draw) * 1.10), -0.92, 0.92)
	return _pack_wav(arr)
