class_name SfxSynth
extends Node

## Procedural AudioStreamWAV synthesizer for Crook's Bar (Godot 4).
## Zero external audio files needed — works identically on macOS, Windows, and Linux.

const SAMPLE_RATE := 22050
var muted: bool = false
var _streams: Dictionary = {}
var _players: Array[AudioStreamPlayer] = []
var _next_player: int = 0

func _ready() -> void:
	for i in range(6):
		var p := AudioStreamPlayer.new()
		p.volume_db = -4.0
		add_child(p)
		_players.append(p)

	_streams["slam"] = _make_slam()
	_streams["slide"] = _make_slide()
	_streams["gold"] = _make_gold()
	_streams["bomb"] = _make_bomb()
	_streams["spin"] = _make_spin()
	_streams["click"] = _make_click()
	_streams["bang"] = _make_bang()
	_streams["bell"] = _make_bell()
	_streams["cheat"] = _make_cheat()
	_streams["chirp_don-porky"] = _make_chirp(110.0, 82.0, 0.14)
	_streams["chirp_clucky"] = _make_chirp(660.0, 920.0, 0.12)
	_streams["chirp_madame-foxy"] = _make_chirp(410.0, 560.0, 0.14)
	_streams["chirp_deadpan-shiba"] = _make_chirp(195.0, 162.0, 0.12)

func play(key: String) -> void:
	if muted or not _streams.has(key) or _players.is_empty():
		return
	var p: AudioStreamPlayer = _players[_next_player]
	_next_player = (_next_player + 1) % _players.size()
	p.stream = _streams[key]
	p.play()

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

func _make_slam() -> AudioStreamWAV:
	var n := int(SAMPLE_RATE * 0.22)
	var arr := PackedFloat32Array()
	arr.resize(n)
	for i in range(n):
		var t := float(i) / SAMPLE_RATE
		var env := exp(-t * 18.0)
		var f := lerpf(150.0, 42.0, minf(1.0, t / 0.16))
		arr[i] = sin(TAU * f * t) * env * 0.72
	return _pack_wav(arr)

func _make_slide() -> AudioStreamWAV:
	var n := int(SAMPLE_RATE * 0.26)
	var arr := PackedFloat32Array()
	arr.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var lp := 0.0
	for i in range(n):
		var u := float(i) / n
		var env := sin(u * PI) * 0.35
		lp = lerpf(lp, rng.randf_range(-1.0, 1.0), 0.18)
		arr[i] = lp * env
	return _pack_wav(arr)

func _make_gold() -> AudioStreamWAV:
	var n := int(SAMPLE_RATE * 0.48)
	var arr := PackedFloat32Array()
	arr.resize(n)
	var freqs := [880.0, 1174.6, 1396.9, 1760.0]
	for i in range(n):
		var t := float(i) / SAMPLE_RATE
		var val := 0.0
		for k in range(freqs.size()):
			var dt := t - k * 0.065
			if dt >= 0.0:
				val += sin(TAU * freqs[k] * dt) * exp(-dt * 9.0) * 0.22
		arr[i] = clampf(val, -0.95, 0.95)
	return _pack_wav(arr)

func _make_bomb() -> AudioStreamWAV:
	var n := int(SAMPLE_RATE * 0.5)
	var arr := PackedFloat32Array()
	arr.resize(n)
	for i in range(n):
		var t := float(i) / SAMPLE_RATE
		var f := lerpf(210.0, 68.0, t / 0.5)
		var env := exp(-t * 4.5)
		arr[i] = clampf(sin(TAU * f * t) + 0.3 * sin(TAU * f * 2.0 * t), -1.0, 1.0) * env * 0.45
	return _pack_wav(arr)

func _make_spin() -> AudioStreamWAV:
	var n := int(SAMPLE_RATE * 0.36)
	var arr := PackedFloat32Array()
	arr.resize(n)
	for i in range(n):
		var t := float(i) / SAMPLE_RATE
		var val := 0.0
		for k in range(6):
			var dt := t - k * 0.055
			if dt >= 0.0 and dt < 0.028:
				val += sin(TAU * (1250.0 + k * 75.0) * dt) * exp(-dt * 120.0) * 0.32
		arr[i] = clampf(val, -0.9, 0.9)
	return _pack_wav(arr)

func _make_click() -> AudioStreamWAV:
	var n := int(SAMPLE_RATE * 0.08)
	var arr := PackedFloat32Array()
	arr.resize(n)
	for i in range(n):
		var t := float(i) / SAMPLE_RATE
		var f := lerpf(1900.0, 340.0, minf(1.0, t / 0.045))
		arr[i] = sin(TAU * f * t) * exp(-t * 85.0) * 0.65
	return _pack_wav(arr)

func _make_bang() -> AudioStreamWAV:
	var n := int(SAMPLE_RATE * 0.46)
	var arr := PackedFloat32Array()
	arr.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = 99
	var lp := 0.0
	for i in range(n):
		var t := float(i) / SAMPLE_RATE
		var boom := sin(TAU * lerpf(170.0, 30.0, minf(1.0, t / 0.28)) * t) * exp(-t * 10.0) * 0.72
		lp = lerpf(lp, rng.randf_range(-1.0, 1.0), 0.35)
		var crack := lp * exp(-t * 14.0) * 0.65
		arr[i] = clampf(boom + crack, -0.98, 0.98)
	return _pack_wav(arr)

func _make_bell() -> AudioStreamWAV:
	var n := int(SAMPLE_RATE * 0.75)
	var arr := PackedFloat32Array()
	arr.resize(n)
	var notes := [523.25, 659.25, 392.0]
	for i in range(n):
		var t := float(i) / SAMPLE_RATE
		var v := 0.0
		for k in range(notes.size()):
			var dt := t - k * 0.15
			if dt >= 0.0:
				v += sin(TAU * notes[k] * dt) * exp(-dt * 5.0) * 0.28
		arr[i] = clampf(v, -0.95, 0.95)
	return _pack_wav(arr)

func _make_cheat() -> AudioStreamWAV:
	var n := int(SAMPLE_RATE * 0.2)
	var arr := PackedFloat32Array()
	arr.resize(n)
	for i in range(n):
		var t := float(i) / SAMPLE_RATE
		var f := lerpf(500.0, 960.0, t / 0.2)
		arr[i] = sin(TAU * f * t) * exp(-t * 12.0) * 0.3
	return _pack_wav(arr)

func _make_chirp(f0: float, f1: float, dur: float) -> AudioStreamWAV:
	var n := int(SAMPLE_RATE * dur)
	var arr := PackedFloat32Array()
	arr.resize(n)
	for i in range(n):
		var t := float(i) / SAMPLE_RATE
		var f := lerpf(f0, f1, t / dur)
		arr[i] = sin(TAU * f * t) * sin((t / dur) * PI) * 0.22
	return _pack_wav(arr)
