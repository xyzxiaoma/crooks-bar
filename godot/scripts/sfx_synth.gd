class_name SfxSynth
extends Node

## Rich multi-layered procedural AudioStreamWAV synthesizer for Crook's Bar.
## Full-presence mixing (0 dB) with realistic mechanical revolver clicks,
## thunderous layered gunshots, wooden chest creaks, coin cascades, bomb hiss,
## card snaps, and roulette heartbeat thumps.

const SAMPLE_RATE := 22050
var muted: bool = false
var _master_volume: float = 1.0
var _sfx_volume: float = 1.0
var _streams: Dictionary = {}
var _players: Array[AudioStreamPlayer] = []
var _next_player: int = 0

func _ready() -> void:
	for i in range(14):
		var p := AudioStreamPlayer.new()
		p.volume_db = 0.0
		add_child(p)
		_players.append(p)

	_streams["slam"] = _make_slam()
	_streams["slide"] = _make_slide()
	_streams["box_slide"] = _make_box_slide()
	_streams["box_latch"] = _make_box_latch()
	_streams["box_open"] = _make_box_open()
	_streams["gold"] = _make_gold()
	_streams["bomb"] = _make_bomb()
	_streams["snipe"] = _make_snipe()
	_streams["robin"] = _make_robin()
	_streams["cock"] = _make_cock()
	_streams["spin"] = _make_spin()
	_streams["click"] = _make_click()
	_streams["bang"] = _make_bang()
	_streams["bell"] = _make_bell()
	_streams["peek"] = _make_peek()
	_streams["swap"] = _make_swap()
	_streams["cheat"] = _make_peek()
	_streams["card_flick"] = _make_card_flick()
	_streams["card_deal"] = _make_card_deal()
	_streams["card_whoosh"] = _make_card_whoosh()
	_streams["tension_drone"] = _make_tension_drone()
	_streams["relief"] = _make_relief()
	_streams["relief_exhale"] = _make_relief_exhale()
	_streams["victory"] = _make_victory()
	_streams["heartbeat"] = _make_heartbeat()
	_streams["tick"] = _make_tick()
	_streams["drink"] = _make_drink()
	_streams["smoke"] = _make_smoke()
	_streams["table_slam"] = _make_table_slam()
	_streams["emote_laugh"] = _make_emote_laugh()
	_streams["coin_flip"] = _make_coin_flip()
	_streams["cigar_crackle"] = _make_cigar_crackle()

func set_master_volume(linear: float) -> void:
	_master_volume = clampf(linear if is_finite(linear) else 1.0, 0.0, 1.0)

func get_master_volume() -> float:
	return _master_volume

func set_sfx_volume(linear: float) -> void:
	_sfx_volume = clampf(linear if is_finite(linear) else 1.0, 0.0, 1.0)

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

func _make_tick() -> AudioStreamWAV:
	var n := int(SAMPLE_RATE * 0.055)
	var arr := PackedFloat32Array()
	arr.resize(n)
	for i in range(n):
		var t := float(i) / SAMPLE_RATE
		var f := lerpf(1650.0, 620.0, minf(1.0, t / 0.025))
		arr[i] = sin(TAU * f * t) * exp(-t * 95.0) * 0.55
	return _pack_wav(arr)

func _make_slam() -> AudioStreamWAV:
	var n := int(SAMPLE_RATE * 0.30)
	var arr := PackedFloat32Array()
	arr.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = 42
	var lp := 0.0
	for i in range(n):
		var t := float(i) / SAMPLE_RATE
		var thud := sin(TAU * lerpf(155.0, 38.0, minf(1.0, t / 0.14)) * t) * exp(-t * 14.0) * 0.85
		lp = lerpf(lp, rng.randf_range(-1.0, 1.0), 0.25)
		var slap := lp * exp(-t * 38.0) * 0.45
		arr[i] = clampf(thud + slap, -0.98, 0.98)
	return _pack_wav(arr)

func _make_slide() -> AudioStreamWAV:
	var n := int(SAMPLE_RATE * 0.32)
	var arr := PackedFloat32Array()
	arr.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var lp := 0.0
	for i in range(n):
		var u := float(i) / n
		var env := sin(u * PI) * 0.55
		lp = lerpf(lp, rng.randf_range(-1.0, 1.0), 0.16)
		arr[i] = clampf(lp * env, -0.95, 0.95)
	return _pack_wav(arr)

func _make_box_latch() -> AudioStreamWAV:
	# Sharp vintage brass clasp click & spring-pin pop right before lid bursts open
	var n := int(SAMPLE_RATE * 0.14)
	var arr := PackedFloat32Array()
	arr.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = 149
	var prev := 0.0
	for i in range(n):
		var t := float(i) / SAMPLE_RATE
		var wn := rng.randf_range(-1.0, 1.0)
		var hp := wn - prev * 0.80
		prev = wn
		# Stage 1: Brass clasp lip unhook metallic "tink" at t=0.0
		var tink := (
			sin(TAU * 3150.0 * t) * 0.52
			+ sin(TAU * 4820.0 * t) * 0.30
		) * exp(-t * 110.0) * 0.62 + hp * exp(-t * 185.0) * 0.38
		# Stage 2: Crisp spring latch release clack + tiny wood box pop at t=0.028s
		var clack := 0.0
		if t >= 0.028:
			var dt := t - 0.028
			var metal := sin(TAU * lerpf(2680.0, 960.0, minf(1.0, dt / 0.018)) * dt) * exp(-dt * 95.0) * 0.66
			var pin := hp * exp(-dt * 165.0) * 0.42
			var wood := sin(TAU * 185.0 * dt) * exp(-dt * 42.0) * 0.24
			clack = metal + pin + wood
		arr[i] = clampf(tanh((tink + clack) * 1.12), -0.96, 0.96)
	return _pack_wav(arr)

func _make_box_open() -> AudioStreamWAV:
	# Crisp brass latch snap + resonant wooden hinge creak & lid-open thump
	var n := int(SAMPLE_RATE * 0.42)
	var arr := PackedFloat32Array()
	arr.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = 157
	var prev := 0.0
	for i in range(n):
		var t := float(i) / SAMPLE_RATE
		var wn := rng.randf_range(-1.0, 1.0)
		var hp := wn - prev * 0.78
		prev = wn
		var latch := sin(TAU * lerpf(2550.0, 920.0, minf(1.0, t / 0.028)) * t) * exp(-t * 92.0) * 0.60 + hp * exp(-t * 150.0) * 0.34
		var creak := 0.0
		if t > 0.036:
			var ct := t - 0.036
			var cf := 185.0 + sin(ct * 28.0) * 35.0 + ct * 145.0
			creak = (sin(TAU * cf * ct) + 0.45 * sin(TAU * cf * 2.02 * ct)) * exp(-ct * 6.2) * 0.38
		var stop_thump := 0.0
		if t > 0.16:
			var st := t - 0.16
			stop_thump = sin(TAU * lerpf(155.0, 62.0, minf(1.0, st / 0.05)) * st) * exp(-st * 34.0) * 0.34
		arr[i] = clampf(latch + creak + stop_thump, -0.95, 0.95)
	return _pack_wav(arr)

func _make_gold() -> AudioStreamWAV:
	# Shimmering multi-coin metallic cascade + warm brass chord
	var n := int(SAMPLE_RATE * 0.72)
	var arr := PackedFloat32Array()
	arr.resize(n)
	var freqs := [1046.5, 1318.5, 1568.0, 2093.0, 2637.0]
	for i in range(n):
		var t := float(i) / SAMPLE_RATE
		var val := 0.0
		for k in range(freqs.size()):
			var dt := t - k * 0.055
			if dt >= 0.0:
				var f: float = freqs[k]
				val += (sin(TAU * f * dt) + 0.35 * sin(TAU * f * 2.41 * dt)) * exp(-dt * 7.5) * 0.25
		arr[i] = clampf(val, -0.96, 0.96)
	return _pack_wav(arr)

func _make_bomb() -> AudioStreamWAV:
	# Sizzling fuse hiss + ominous brass bass drop
	var n := int(SAMPLE_RATE * 0.70)
	var arr := PackedFloat32Array()
	arr.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = 66
	for i in range(n):
		var t := float(i) / SAMPLE_RATE
		var f := lerpf(190.0, 52.0, minf(1.0, t / 0.55))
		var horn := (sin(TAU * f * t) + 0.45 * sin(TAU * f * 2.0 * t)) * exp(-t * 3.8) * 0.58
		var hiss := rng.randf_range(-1.0, 1.0) * exp(-t * 3.2) * 0.22
		arr[i] = clampf(horn + hiss, -0.96, 0.96)
	return _pack_wav(arr)

func _make_snipe() -> AudioStreamWAV:
	# Cold metallic slide-lock + tense high sting
	var n := int(SAMPLE_RATE * 0.45)
	var arr := PackedFloat32Array()
	arr.resize(n)
	for i in range(n):
		var t := float(i) / SAMPLE_RATE
		var clack := sin(TAU * lerpf(2800.0, 750.0, minf(1.0, t / 0.04)) * t) * exp(-t * 60.0) * 0.60
		var sting := (sin(TAU * 440.0 * t) * 0.22 + sin(TAU * 466.16 * t) * 0.22) * exp(-t * 5.2)
		arr[i] = clampf(clack + sting, -0.96, 0.96)
	return _pack_wav(arr)

func _make_robin() -> AudioStreamWAV:
	# Lush emerald balance chime arpeggio
	var n := int(SAMPLE_RATE * 0.62)
	var arr := PackedFloat32Array()
	arr.resize(n)
	var notes := [523.25, 659.25, 783.99, 987.77, 1318.5]
	for i in range(n):
		var t := float(i) / SAMPLE_RATE
		var v := 0.0
		for k in range(notes.size()):
			var dt := t - k * 0.06
			if dt >= 0.0:
				v += sin(TAU * notes[k] * dt) * exp(-dt * 6.0) * 0.24
		arr[i] = clampf(v, -0.96, 0.96)
	return _pack_wav(arr)

func _make_cock() -> AudioStreamWAV:
	# Authentic two-stage metallic revolver hammer cock ("chk-clack!")
	var n := int(SAMPLE_RATE * 0.18)
	var arr := PackedFloat32Array()
	arr.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = 31
	for i in range(n):
		var t := float(i) / SAMPLE_RATE
		var v := 0.0
		for hit_t in [0.0, 0.068]:
			var dt: float = t - hit_t
			if dt >= 0.0:
				var ring := sin(TAU * (2400.0 if hit_t > 0.0 else 1850.0) * dt) * exp(-dt * 110.0) * 0.68
				var snap := rng.randf_range(-1.0, 1.0) * exp(-dt * 180.0) * 0.45
				v += ring + snap
		arr[i] = clampf(v, -0.96, 0.96)
	return _pack_wav(arr)

func _make_spin() -> AudioStreamWAV:
	# Decelerating 8-tooth metallic revolver cylinder spin ratchet
	var n := int(SAMPLE_RATE * 0.52)
	var arr := PackedFloat32Array()
	arr.resize(n)
	var hits := [0.0, 0.042, 0.088, 0.140, 0.198, 0.264, 0.340, 0.425]
	for i in range(n):
		var t := float(i) / SAMPLE_RATE
		var val := 0.0
		for k in range(hits.size()):
			var dt: float = t - float(hits[k])
			if dt >= 0.0 and dt < 0.036:
				var f := 1600.0 + float(k) * 85.0
				val += (sin(TAU * f * dt) + 0.4 * sin(TAU * f * 2.7 * dt)) * exp(-dt * 115.0) * 0.55
		arr[i] = clampf(val, -0.96, 0.96)
	return _pack_wav(arr)

func _make_click() -> AudioStreamWAV:
	# Loud unmistakable metallic dry-fire hammer strike on empty chamber
	var n := int(SAMPLE_RATE * 0.24)
	var arr := PackedFloat32Array()
	arr.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = 77
	for i in range(n):
		var t := float(i) / SAMPLE_RATE
		var metal := sin(TAU * lerpf(3200.0, 640.0, minf(1.0, t / 0.025)) * t) * exp(-t * 55.0) * 0.85
		var body := sin(TAU * 420.0 * t) * exp(-t * 32.0) * 0.38
		var transient := rng.randf_range(-1.0, 1.0) * exp(-t * 140.0) * 0.55
		arr[i] = clampf(metal + body + transient, -0.98, 0.98)
	return _pack_wav(arr)

func _make_bang() -> AudioStreamWAV:
	# Thunderous 1.45s layered revolver gunshot + sub-bass punch + wooden hall slapback + ear-ring
	var n := int(SAMPLE_RATE * 1.45)
	var arr := PackedFloat32Array()
	arr.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = 99
	var lp1 := 0.0
	var lp2 := 0.0
	var lp3 := 0.0
	for i in range(n):
		var t := float(i) / SAMPLE_RATE
		var wn := rng.randf_range(-1.0, 1.0)
		lp1 = lerpf(lp1, wn, 0.42)
		lp2 = lerpf(lp2, wn, 0.09)
		lp3 = lerpf(lp3, wn, 0.035)
		# Supersonic muzzle crack (first 40ms)
		var crack := wn * exp(-t * 48.0) * 0.96
		# Heavy sub-bass chest punch
		var boom := sin(TAU * lerpf(175.0, 30.0, minf(1.0, t / 0.24)) * t) * exp(-t * 6.2) * 0.92
		# Gunpowder roar + dark wooden hall early reflections & smoky reverb tail
		var roar := lp1 * exp(-t * 8.2) * 0.72 + lp2 * exp(-t * 2.4) * 0.46 + lp3 * exp(-t * 1.65) * 0.28
		var echo := 0.0
		if t > 0.095:
			var et1 := t - 0.095
			echo += lp2 * exp(-et1 * 6.0) * 0.22
		if t > 0.21:
			var et2 := t - 0.21
			echo += lp3 * exp(-et2 * 3.2) * 0.18
		# Atmospheric metallic gunshot ear-ring aftershock (3100 Hz beating shimmer)
		var ring_env := smoothstep(0.02, 0.08, t) * exp(-t * 1.85)
		var ring := (sin(TAU * 3100.0 * t) * 0.65 + sin(TAU * 3185.0 * t) * 0.35) * ring_env * 0.065
		arr[i] = clampf(tanh((crack + boom + roar + echo) * 1.16) + ring, -0.99, 0.99)
	return _pack_wav(arr)

func _make_bell() -> AudioStreamWAV:
	var n := int(SAMPLE_RATE * 0.85)
	var arr := PackedFloat32Array()
	arr.resize(n)
	var notes := [523.25, 659.25, 392.0]
	for i in range(n):
		var t := float(i) / SAMPLE_RATE
		var v := 0.0
		for k in range(notes.size()):
			var dt := t - k * 0.14
			if dt >= 0.0:
				v += (sin(TAU * notes[k] * dt) + 0.3 * sin(TAU * notes[k] * 2.0 * dt)) * exp(-dt * 4.5) * 0.36
		arr[i] = clampf(v, -0.96, 0.96)
	return _pack_wav(arr)

func _make_peek() -> AudioStreamWAV:
	# Mystical spyglass shimmer + brass click
	var n := int(SAMPLE_RATE * 0.34)
	var arr := PackedFloat32Array()
	arr.resize(n)
	for i in range(n):
		var t := float(i) / SAMPLE_RATE
		var f := lerpf(580.0, 1280.0, minf(1.0, t / 0.24))
		var chime := (sin(TAU * f * t) + 0.4 * sin(TAU * f * 1.5 * t)) * exp(-t * 9.0) * 0.48
		arr[i] = clampf(chime, -0.95, 0.95)
	return _pack_wav(arr)

func _make_swap() -> AudioStreamWAV:
	# Slick card-flick whoosh + mischievous dark slide
	var n := int(SAMPLE_RATE * 0.32)
	var arr := PackedFloat32Array()
	arr.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = 27
	var lp := 0.0
	for i in range(n):
		var t := float(i) / SAMPLE_RATE
		lp = lerpf(lp, rng.randf_range(-1.0, 1.0), 0.32)
		var flick := lp * exp(-t * 16.0) * 0.55
		var drop := sin(TAU * lerpf(720.0, 260.0, minf(1.0, t / 0.25)) * t) * exp(-t * 10.0) * 0.38
		arr[i] = clampf(flick + drop, -0.95, 0.95)
	return _pack_wav(arr)

func _make_heartbeat() -> AudioStreamWAV:
	# Deep suspenseful lub-dub heartbeat thump for Roulette
	var n := int(SAMPLE_RATE * 0.46)
	var arr := PackedFloat32Array()
	arr.resize(n)
	for i in range(n):
		var t := float(i) / SAMPLE_RATE
		var v := 0.0
		# Lub
		var f1 := lerpf(78.0, 40.0, minf(1.0, t / 0.11))
		v += sin(TAU * f1 * t) * exp(-t * 22.0) * 0.68
		# Dub
		if t > 0.14:
			var t2 := t - 0.14
			var f2 := lerpf(68.0, 36.0, minf(1.0, t2 / 0.10))
			v += sin(TAU * f2 * t2) * exp(-t2 * 26.0) * 0.52
		arr[i] = clampf(v, -0.95, 0.95)
	return _pack_wav(arr)

func _make_box_slide() -> AudioStreamWAV:
	# Weighted wooden mystery chest scraping across emerald felt + soft tactile landing settle
	var n := int(SAMPLE_RATE * 0.44)
	var arr := PackedFloat32Array()
	arr.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = 53
	var lp_low := 0.0
	var lp_mid := 0.0
	for i in range(n):
		var t := float(i) / SAMPLE_RATE
		var u := float(i) / float(n)
		var wn := rng.randf_range(-1.0, 1.0)
		lp_low = lerpf(lp_low, wn, 0.07)
		lp_mid = lerpf(lp_mid, wn, 0.22)
		var scrape_env := sin(minf(1.0, u / 0.86) * PI)
		var wood_rub := (lp_low * 0.65 + (lp_mid - lp_low) * 0.45) * scrape_env * 0.62
		var grain := sin(TAU * (108.0 + sin(t * 24.0) * 18.0) * t) * scrape_env * 0.14
		var settle := 0.0
		if t > 0.34:
			var st := t - 0.34
			settle = sin(TAU * lerpf(135.0, 48.0, minf(1.0, st / 0.08)) * st) * exp(-st * 34.0) * 0.42
		arr[i] = clampf(wood_rub + grain + settle, -0.95, 0.95)
	return _pack_wav(arr)

func _make_card_flick() -> AudioStreamWAV:
	# Crisp stiff tarot card snap + subtle papery air-whip
	var n := int(SAMPLE_RATE * 0.19)
	var arr := PackedFloat32Array()
	arr.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = 83
	var prev := 0.0
	for i in range(n):
		var t := float(i) / SAMPLE_RATE
		var wn := rng.randf_range(-1.0, 1.0)
		var hp := wn - prev * 0.72
		prev = wn
		var snap := hp * exp(-t * 95.0) * 0.82
		var body := sin(TAU * lerpf(980.0, 340.0, minf(1.0, t / 0.035)) * t) * exp(-t * 58.0) * 0.46
		var flutter := 0.0
		if t > 0.042:
			var ft := t - 0.042
			flutter = hp * exp(-ft * 42.0) * 0.34
		arr[i] = clampf(snap + body + flutter, -0.96, 0.96)
	return _pack_wav(arr)

func _make_card_deal() -> AudioStreamWAV:
	# Crisp tactile tarot card slide off the deck + dry paper snap + soft baize felt whisper
	var n := int(SAMPLE_RATE * 0.18)
	var arr := PackedFloat32Array()
	arr.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = 137
	var prev := 0.0
	var lp := 0.0
	for i in range(n):
		var t := float(i) / SAMPLE_RATE
		var u := float(i) / float(n)
		var wn := rng.randf_range(-1.0, 1.0)
		var hp := wn - prev * 0.78
		prev = wn
		lp = lerpf(lp, wn, 0.24)
		# Crisp thumb-flick snap off deck top (first 25ms)
		var snap := hp * exp(-t * 110.0) * 0.74
		var click_body := sin(TAU * lerpf(1240.0, 460.0, minf(1.0, t / 0.022)) * t) * exp(-t * 78.0) * 0.36
		# Dry linen-stock brush sliding smoothly over green felt
		var slide_env := smoothstep(0.015, 0.045, t) * exp(-maxf(0.0, t - 0.045) * 18.0)
		var brush := (lp * 0.55 + hp * 0.45) * slide_env * 0.52
		# Subtle soft landing pat near end
		var pat := 0.0
		if u > 0.72:
			var pt := t - 0.13
			pat = sin(TAU * 220.0 * pt) * exp(-pt * 72.0) * 0.22
		arr[i] = clampf(tanh((snap + click_body + brush + pat) * 1.12), -0.96, 0.96)
	return _pack_wav(arr)

func _make_card_whoosh() -> AudioStreamWAV:
	# Swift spinning tarot card sailing in an arc across the felt + crisp felt landing tap
	var n := int(SAMPLE_RATE * 0.28)
	var arr := PackedFloat32Array()
	arr.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = 211
	var prev := 0.0
	var lp_hi := 0.0
	var lp_lo := 0.0
	for i in range(n):
		var t := float(i) / SAMPLE_RATE
		var u := float(i) / float(n)
		var wn := rng.randf_range(-1.0, 1.0)
		var hp := wn - prev * 0.74
		prev = wn
		# Band-pass air sweep tracking spinning card velocity
		var cut_hi := lerpf(0.38, 0.14, u)
		var cut_lo := lerpf(0.09, 0.03, u)
		lp_hi = lerpf(lp_hi, wn, cut_hi)
		lp_lo = lerpf(lp_lo, wn, cut_lo)
		var band := lp_hi - lp_lo
		var whoosh_env := sin(minf(1.0, u / 0.85) * PI)
		var spin_mod := 0.78 + 0.22 * sin(TAU * 18.0 * t)
		var air := band * whoosh_env * spin_mod * 0.82
		# Initial crisp wrist flick
		var flick := hp * exp(-t * 90.0) * 0.42
		# Soft felt landing settle around 0.21s
		var land := 0.0
		if t >= 0.205:
			var lt := t - 0.205
			land = (sin(TAU * lerpf(260.0, 95.0, minf(1.0, lt / 0.04)) * lt) * 0.34 + lp_hi * 0.26) * exp(-lt * 46.0)
		arr[i] = clampf(tanh((air + flick + land) * 1.15), -0.96, 0.96)
	return _pack_wav(arr)

func _make_tension_drone() -> AudioStreamWAV:
	# Eerie low noir brass & sub-bass tension swell for Snipe lock / Landlord Owl Rent Night
	var n := int(SAMPLE_RATE * 0.95)
	var arr := PackedFloat32Array()
	arr.resize(n)
	for i in range(n):
		var t := float(i) / SAMPLE_RATE
		var env := smoothstep(0.0, 0.12, t) * exp(-maxf(0.0, t - 0.12) * 2.5)
		var sub := sin(TAU * 65.41 * t) * 0.42 + sin(TAU * 69.30 * t) * 0.24
		var brass := sin(TAU * 130.81 * t) * 0.22 + sin(TAU * 185.0 * t) * 0.20 + sin(TAU * 261.63 * t) * 0.09
		var shimmer := sin(TAU * 369.99 * t) * exp(-t * 4.0) * 0.08
		arr[i] = clampf(tanh((sub + brass + shimmer) * env * 1.15), -0.95, 0.95)
	return _pack_wav(arr)

func _make_relief() -> AudioStreamWAV:
	# Warm exhaling relief resonance after surviving a blank chamber click
	var n := int(SAMPLE_RATE * 0.58)
	var arr := PackedFloat32Array()
	arr.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = 19
	var lp := 0.0
	var chord := [261.63, 329.63, 392.0, 587.33]
	for i in range(n):
		var t := float(i) / SAMPLE_RATE
		var wn := rng.randf_range(-1.0, 1.0)
		lp = lerpf(lp, wn, 0.10)
		var breath := lp * smoothstep(0.0, 0.08, t) * exp(-t * 5.2) * 0.28
		var pad := 0.0
		var pad_env := smoothstep(0.04, 0.14, t) * exp(-maxf(0.0, t - 0.10) * 4.5)
		for f in chord:
			pad += sin(TAU * float(f) * t) * 0.13
		arr[i] = clampf(breath + pad * pad_env, -0.94, 0.94)
	return _pack_wav(arr)

func _make_relief_exhale() -> AudioStreamWAV:
	# Subtle organic tense breath sigh on surviving a blank chamber click (pure breath, zero chord)
	var dur := 0.62
	var n := int(SAMPLE_RATE * dur)
	var arr := PackedFloat32Array()
	arr.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = 313
	var lp_hi := 0.0
	var lp_lo := 0.0
	for i in range(n):
		var t := float(i) / SAMPLE_RATE
		var wn := rng.randf_range(-1.0, 1.0)
		var u := clampf((t - 0.04) / 0.56, 0.0, 1.0)
		# Descending airy mouth formant sweep (820 Hz -> 420 Hz)
		var cut_hi := lerpf(0.24, 0.085, u)
		var cut_lo := lerpf(0.055, 0.022, u)
		lp_hi = lerpf(lp_hi, wn, cut_hi)
		lp_lo = lerpf(lp_lo, wn, cut_lo)
		var band := (lp_hi - lp_lo * 0.68) * 1.18
		var v := 0.0
		# Tiny stunned breath catch at 0.00..0.05s
		if t < 0.055:
			var catch_env := sin((t / 0.055) * PI)
			v += band * catch_env * 0.16
		# Main warm relieved sigh exhale (0.045..0.60s)
		if t >= 0.045:
			var dt := t - 0.045
			var ex_env := smoothstep(0.0, 0.08, dt) * exp(-maxf(0.0, dt - 0.08) * 4.4)
			var throat_f := lerpf(168.0, 118.0, u)
			var throat := sin(TAU * throat_f * dt) * 0.055
			v += (band * 0.72 + throat) * ex_env
		arr[i] = clampf(tanh(v * 1.15), -0.92, 0.92)
	return _pack_wav(arr)

func _make_victory() -> AudioStreamWAV:
	# Warm speakeasy jazz-brass triumph arpeggio & velvet chord sustain
	var n := int(SAMPLE_RATE * 1.25)
	var arr := PackedFloat32Array()
	arr.resize(n)
	var notes := [261.63, 329.63, 392.0, 493.88, 587.33, 783.99]
	for i in range(n):
		var t := float(i) / SAMPLE_RATE
		var v := 0.0
		for k in range(notes.size()):
			var dt := t - float(k) * 0.072
			if dt >= 0.0:
				var f: float = notes[k]
				var env := smoothstep(0.0, 0.02, dt) * exp(-dt * 2.6)
				v += (sin(TAU * f * dt) + 0.34 * sin(TAU * f * 2.0 * dt) + 0.14 * sin(TAU * f * 3.0 * dt)) * env * 0.17
		arr[i] = clampf(tanh(v * 1.08), -0.96, 0.96)
	return _pack_wav(arr)

func _make_drink() -> AudioStreamWAV:
	# Tactile 0 dB whiskey tavern drink:
	# 1) Crystal ice-cube clinks -> 2) Two warm resonant liquid gulps
	# -> 3) Breathy satisfied exhale -> 4) Soft glass-on-wooden-coaster set-down thud
	var dur := 2.42
	var n := int(SAMPLE_RATE * dur)
	var arr := PackedFloat32Array()
	arr.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = 407
	var lp_low := 0.0
	var lp_mid := 0.0
	var lp_breath := 0.0
	var prev_wn := 0.0
	var clinks := [
		{"t": 0.00, "f": 2740.0, "amp": 0.50},
		{"t": 0.105, "f": 3180.0, "amp": 0.36},
		{"t": 0.205, "f": 2520.0, "amp": 0.22},
	]
	for i in range(n):
		var t := float(i) / SAMPLE_RATE
		var wn := rng.randf_range(-1.0, 1.0)
		var hp := wn - prev_wn * 0.78
		prev_wn = wn
		lp_low = lerpf(lp_low, wn, 0.055)
		lp_mid = lerpf(lp_mid, wn, 0.24)
		lp_breath = lerpf(lp_breath, wn, 0.16)
		var v := 0.0

		# Stage 1: Crystal ice-cube clinks against cut rocks glass
		for cl in clinks:
			var dt := t - float(cl["t"])
			if dt >= 0.0 and dt < 0.26:
				var f: float = float(cl["f"])
				var ring := (
					sin(TAU * f * dt) * 0.58
					+ sin(TAU * f * 1.54 * dt) * 0.28
					+ sin(TAU * f * 2.27 * dt) * 0.14
				) * exp(-dt * 26.0)
				var ping := hp * exp(-dt * 125.0) * 0.35
				v += (ring + ping) * float(cl["amp"])

		# Stage 2: Two warm resonant liquid gulps (0.42..0.78s and 0.84..1.20s)
		for g_idx in range(2):
			var gt0 := 0.42 if g_idx == 0 else 0.84
			var g_dur := 0.35
			var dt := t - gt0
			if dt >= 0.0 and dt < g_dur:
				var u := dt / g_dur
				var env := pow(maxf(0.0, sin(u * PI)), 1.35)
				# Warm upward-dipping liquid glug formant
				var pitch_base := 165.0 if g_idx == 0 else 152.0
				var f_glug := pitch_base + sin(u * PI) * 155.0 - u * 35.0
				var glug := (
					sin(TAU * f_glug * dt) * 0.55
					+ sin(TAU * f_glug * 2.12 * dt) * 0.25
					+ sin(TAU * f_glug * 3.05 * dt) * 0.10
				) * env * 0.62
				var swirl := (lp_mid - lp_low) * env * 0.36
				var bubble := sin(TAU * (560.0 + u * 440.0) * dt) * exp(-absf(u - 0.58) * 16.0) * 0.14
				v += glug + swirl + bubble

		# Stage 3: Breathy satisfied "ahh" exhale (1.30..1.90s)
		if t >= 1.30 and t < 1.92:
			var dt := t - 1.30
			var env := smoothstep(0.0, 0.09, dt) * exp(-maxf(0.0, dt - 0.09) * 4.4)
			var air := (lp_breath - lp_low * 0.65) * 0.68
			var warm_f := lerpf(192.0, 142.0, minf(1.0, dt / 0.45))
			var throat := (sin(TAU * warm_f * dt) * 0.55 + sin(TAU * (warm_f * 2.15) * dt) * 0.25) * 0.13
			v += (air + throat) * env * 0.88

		# Stage 4: Heavy dramatic glass slam onto felt/wood + lively ice-cube rattle (1.96..2.42s)
		if t >= 1.96:
			var dt := t - 1.96
			var thud_f := lerpf(168.0, 40.0, minf(1.0, dt / 0.11))
			var wood_thud := sin(TAU * thud_f * dt) * exp(-dt * 18.0) * 0.84
			var wood_tap := lp_mid * exp(-dt * 42.0) * 0.48
			var settle_ice := 0.0
			for ice_t in [0.020, 0.078, 0.145]:
				var it := dt - float(ice_t)
				if it >= 0.0:
					var ic_f := 2640.0 + float(ice_t) * 2800.0
					settle_ice += (sin(TAU * ic_f * it) * 0.6 + sin(TAU * (ic_f * 1.54) * it) * 0.4) * exp(-it * 32.0) * 0.24
			v += wood_thud + wood_tap + settle_ice

		arr[i] = clampf(tanh(v * 1.15), -0.98, 0.98)
	return _pack_wav(arr)

func _make_smoke() -> AudioStreamWAV:
	# Tactile 0 dB brass Zippo + cigar puff:
	# 1) Crisp brass Zippo lid ping & flint spark -> 2) Warm crackling cigar ember inhale
	# -> 3) Lush slow airy smoke exhale whoosh
	var dur := 2.75
	var n := int(SAMPLE_RATE * dur)
	var arr := PackedFloat32Array()
	arr.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = 808
	var prev_wn := 0.0
	var lp_flame := 0.0
	var lp_draw := 0.0
	var lp_exhale_a := 0.0
	var lp_exhale_b := 0.0
	var crackle_env := 0.0
	var crackle_freq := 2600.0
	for i in range(n):
		var t := float(i) / SAMPLE_RATE
		var wn := rng.randf_range(-1.0, 1.0)
		var hp := wn - prev_wn * 0.82
		prev_wn = wn
		lp_flame = lerpf(lp_flame, wn, 0.085)
		lp_draw = lerpf(lp_draw, wn, 0.28)
		var v := 0.0

		# Stage 1A: Brass Zippo flip-open metallic ping (0.00..0.14s)
		if t < 0.22:
			var ping := (
				sin(TAU * 1980.0 * t) * 0.50
				+ sin(TAU * 3410.0 * t) * 0.34
				+ sin(TAU * 5260.0 * t) * 0.16
			) * exp(-t * 28.0) * 0.72
			var hinge := hp * exp(-t * 140.0) * 0.45
			v += ping + hinge

		# Stage 1B: Flint wheel spark crunch (0.13..0.22s) + warm flame puff (0.17..0.44s)
		if t >= 0.13 and t < 0.24:
			var dt := t - 0.13
			var wheel := hp * exp(-dt * 42.0) * 0.78
			var spark_ring := sin(TAU * lerpf(3200.0, 1450.0, minf(1.0, dt / 0.045)) * dt) * exp(-dt * 85.0) * 0.42
			v += wheel + spark_ring
		if t >= 0.17 and t < 0.48:
			var dt := t - 0.17
			var f_env := smoothstep(0.0, 0.035, dt) * exp(-maxf(0.0, dt - 0.035) * 11.0)
			var fwoomp := (lp_flame * 0.82 + sin(TAU * lerpf(165.0, 92.0, minf(1.0, dt / 0.18)) * dt) * 0.18) * f_env * 0.62
			v += fwoomp

		# Stage 2: Warm crackling cigar inhale ember (0.50..1.48s)
		if t >= 0.50 and t < 1.50:
			var dt := t - 0.50
			var u := dt / 1.00
			var draw_env := sin(u * PI)
			# Soft dry draw air + warm ember glow sizzle
			var draw_air := (lp_draw - lp_flame * 0.45) * draw_env * 0.42
			var sizzle := hp * draw_env * 0.16
			# Sparse crisp tobacco crackle pops
			if rng.randf() < (0.008 + 0.014 * draw_env):
				crackle_env = rng.randf_range(0.32, 0.85) * draw_env
				crackle_freq = rng.randf_range(1900.0, 4600.0)
			crackle_env *= 0.965
			var crackle := (hp * 0.65 + sin(TAU * crackle_freq * t) * 0.35) * crackle_env * 0.62
			v += draw_air + sizzle + crackle
		else:
			crackle_env *= 0.90

		# Stage 3: Slow airy smoke exhale whoosh (1.62..2.72s)
		if t >= 1.62:
			var dt := t - 1.62
			var ex_u := clampf(dt / 1.10, 0.0, 1.0)
			var cutoff_a := lerpf(0.24, 0.065, ex_u)
			var cutoff_b := lerpf(0.055, 0.022, ex_u)
			lp_exhale_a = lerpf(lp_exhale_a, wn, cutoff_a)
			lp_exhale_b = lerpf(lp_exhale_b, wn, cutoff_b)
			var ex_env := smoothstep(0.0, 0.14, dt) * exp(-maxf(0.0, dt - 0.14) * 2.55)
			var band_air := (lp_exhale_a - lp_exhale_b * 0.60) * 1.15
			var soft_warmth := sin(TAU * lerpf(150.0, 108.0, ex_u) * dt) * 0.06
			v += (band_air + soft_warmth) * ex_env * 0.92

		arr[i] = clampf(tanh(v * 1.16), -0.98, 0.98)
	return _pack_wav(arr)

func _make_table_slam() -> AudioStreamWAV:
	# Theatrical [3] slam_point SFX synced to 2.20s choreography:
	# 0.16..0.40s crisp windup air-whoosh -> 0.42s heavy mahogany & felt fist SLAM + chip/glass rattle
	# -> 0.72s snappy leather cuff whip into accusing finger-point!
	var dur := 1.02
	var n := int(SAMPLE_RATE * dur)
	var arr := PackedFloat32Array()
	arr.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = 515
	var lp_lo := 0.0
	var lp_mid := 0.0
	var lp_whoosh := 0.0
	var prev_wn := 0.0
	for i in range(n):
		var t := float(i) / SAMPLE_RATE
		var wn := rng.randf_range(-1.0, 1.0)
		var hp := wn - prev_wn * 0.80
		prev_wn = wn
		lp_lo = lerpf(lp_lo, wn, 0.075)
		lp_mid = lerpf(lp_mid, wn, 0.28)
		lp_whoosh = lerpf(lp_whoosh, wn, 0.16)
		var v := 0.0

		# Beat 1: Subtle downward windup whoosh leading into impact (0.18..0.42s)
		if t >= 0.18 and t < 0.44:
			var wu := (t - 0.18) / 0.26
			var w_env := sin(wu * PI) * wu
			v += (lp_whoosh - lp_lo) * w_env * 0.34

		# Beat 2: Heavy fist SLAM onto emerald baize felt & solid mahogany tabletop at t = 0.42s
		var slam_t0 := 0.42
		if t >= slam_t0:
			var dt := t - slam_t0
			# Deep resonant mahogany chest-thumping drop
			var body_f := lerpf(188.0, 34.0, minf(1.0, dt / 0.14))
			var body := (
				sin(TAU * body_f * dt) * 0.90
				+ sin(TAU * (body_f * 2.08) * dt) * 0.22
			) * exp(-dt * 12.5)
			# Crisp leather-glove palm slap transient on baize felt
			var slap := (lp_mid * 0.64 + hp * 0.36) * exp(-dt * 44.0) * 0.82
			# Warm wooden tabletop box resonance (106 Hz + 194 Hz)
			var wood_ring := (sin(TAU * 106.0 * dt) * 0.26 + sin(TAU * 194.0 * dt) * 0.10) * exp(-dt * 10.5)
			# Realistic casino chip & rocks glass shockwave micro-rattle
			var rattle := 0.0
			for rt in [0.030, 0.076, 0.128, 0.190]:
				var rdt := dt - float(rt)
				if rdt >= 0.0:
					var rf := 2280.0 + float(rt) * 4800.0
					rattle += (sin(TAU * rf * rdt) * 0.65 + sin(TAU * (rf * 1.48) * rdt) * 0.35) * exp(-rdt * 58.0) * 0.11
			v += body + slap + wood_ring + rattle

		# Beat 3: Snappy upward cuff flick into accusing finger-point at t = 0.72s
		if t >= 0.72 and t < 0.94:
			var pu := (t - 0.72) / 0.22
			var p_env := sin(pu * PI) * (1.0 - pu * 0.5)
			v += (lp_mid - lp_lo) * p_env * 0.22

		arr[i] = clampf(tanh(v * 1.18), -0.98, 0.98)
	return _pack_wav(arr)

func _make_emote_laugh() -> AudioStreamWAV:
	# Warm, funny, organic multi-syllable speakeasy scoff/chuckle ("ha-ha-HA-ha-heh!")
	# Uses 3 true 2-pole vocal-tract formant resonators (F1/F2/F3) excited by breathy glottal pulses
	# (ZERO buzzy robotic oscillator beeps!) plus 2 crisp mocking table-slap accents!
	var dur := 2.25
	var n := int(SAMPLE_RATE * dur)
	var arr := PackedFloat32Array()
	arr.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = 619

	# 5 natural chuckle bursts with realistic descending pitch & slight timing swing
	var bursts := [
		{"t0": 0.22, "dur": 0.24, "f0": 172.0, "f1": 134.0, "amp": 0.78, "f1_hz": 680.0, "f2_hz": 1160.0},
		{"t0": 0.52, "dur": 0.26, "f0": 194.0, "f1": 144.0, "amp": 0.95, "f1_hz": 720.0, "f2_hz": 1220.0},
		{"t0": 0.86, "dur": 0.30, "f0": 186.0, "f1": 130.0, "amp": 1.00, "f1_hz": 700.0, "f2_hz": 1180.0},
		{"t0": 1.24, "dur": 0.26, "f0": 162.0, "f1": 118.0, "amp": 0.82, "f1_hz": 640.0, "f2_hz": 1240.0},
		{"t0": 1.58, "dur": 0.32, "f0": 144.0, "f1": 102.0, "amp": 0.58, "f1_hz": 590.0, "f2_hz": 1320.0},
	]
	# Mocking table-slap accents synced with hand slaps at Beat 2 & Beat 4
	var slaps := [0.60, 1.32]

	# Resonator states for F1 (throat/mouth), F2 (vowel), F3 (warm nasal/chest shimmer)
	var y1_a := 0.0
	var y1_b := 0.0
	var y2_a := 0.0
	var y2_b := 0.0
	var y3_a := 0.0
	var y3_b := 0.0
	var lp_noise := 0.0
	var lp_slap := 0.0
	var prev_wn := 0.0
	var g_phase := 0.0
	var drift_lfo := 0.0

	for i in range(n):
		var t := float(i) / SAMPLE_RATE
		var wn := rng.randf_range(-1.0, 1.0)
		var hp := wn - prev_wn * 0.76
		prev_wn = wn
		lp_noise = lerpf(lp_noise, wn, 0.24)
		lp_slap = lerpf(lp_slap, wn, 0.26)
		drift_lfo += TAU * 5.8 / SAMPLE_RATE

		var exc := 0.0
		var chest := 0.0
		var cur_f1 := 680.0
		var cur_f2 := 1180.0
		var active_amp := 0.0

		for b in bursts:
			var dt := t - float(b["t0"])
			var bd := float(b["dur"])
			if dt >= 0.0 and dt < bd:
				var u := dt / bd
				# Aspirated "H" puff leads cleanly into warm voiced "AH" burst
				var breath_env := smoothstep(0.0, 0.14, u) * exp(-u * 3.8)
				var voice_env := smoothstep(0.08, 0.26, u) * pow(1.0 - u, 1.25)
				var jitter := 1.0 + sin(drift_lfo) * 0.018 + wn * 0.008
				var f := lerpf(float(b["f0"]), float(b["f1"]), pow(u, 0.85)) * jitter
				g_phase = fmod(g_phase + f / SAMPLE_RATE, 1.0)
				# Soft Rosenberg-style glottal derivative pulse (warm, organic, zero harsh aliasing!)
				var glottal := 0.0
				if g_phase < 0.48:
					var gu := g_phase / 0.48
					glottal = sin(gu * PI) * (1.0 - 0.35 * gu)
				elif g_phase < 0.62:
					var gu2 := (g_phase - 0.48) / 0.14
					glottal = -0.55 * sin(gu2 * PI)
				var b_amp := float(b["amp"])
				exc += (glottal * voice_env * 0.78 + (lp_noise * 0.72 + hp * 0.22) * breath_env * 0.48) * b_amp
				chest += sin(TAU * g_phase) * voice_env * b_amp * 0.22
				cur_f1 = float(b["f1_hz"])
				cur_f2 = float(b["f2_hz"])
				active_amp = maxf(active_amp, b_amp)

		# 2-pole formant resonator F1 (bw = 115 Hz)
		var r1 := exp(-PI * 115.0 / SAMPLE_RATE)
		var a1_1 := -2.0 * r1 * cos(TAU * cur_f1 / SAMPLE_RATE)
		var y1 := exc * (1.0 - r1) * 2.4 - a1_1 * y1_a - (r1 * r1) * y1_b
		y1_b = y1_a
		y1_a = y1

		# 2-pole formant resonator F2 (bw = 155 Hz)
		var r2 := exp(-PI * 155.0 / SAMPLE_RATE)
		var a1_2 := -2.0 * r2 * cos(TAU * cur_f2 / SAMPLE_RATE)
		var y2 := exc * (1.0 - r2) * 1.8 - a1_2 * y2_a - (r2 * r2) * y2_b
		y2_b = y2_a
		y2_a = y2

		# 2-pole formant resonator F3 (warm nasal/character presence at 2380 Hz, bw = 240 Hz)
		var r3 := exp(-PI * 240.0 / SAMPLE_RATE)
		var a1_3 := -2.0 * r3 * cos(TAU * 2380.0 / SAMPLE_RATE)
		var y3 := exc * (1.0 - r3) * 0.85 - a1_3 * y3_a - (r3 * r3) * y3_b
		y3_b = y3_a
		y3_a = y3

		var vocal := y1 * 0.72 + y2 * 0.46 + y3 * 0.20 + chest

		# Subtle warm wooden table-rim slaps synced to mocking hand-slap beats
		var slap_v := 0.0
		for st0 in slaps:
			var sdt := t - float(st0)
			if sdt >= 0.0 and sdt < 0.22:
				var sf := lerpf(165.0, 48.0, minf(1.0, sdt / 0.09))
				var thud := sin(TAU * sf * sdt) * exp(-sdt * 22.0) * 0.42
				var pat := (lp_slap * 0.7 + hp * 0.3) * exp(-sdt * 54.0) * 0.36
				slap_v += thud + pat

		arr[i] = clampf(tanh((vocal * 1.25 + slap_v) * 1.05), -0.96, 0.96)
	return _pack_wav(arr)

func _make_coin_flip() -> AudioStreamWAV:
	# Synced to 2.30s [5] coin_flip choreography:
	# 0.00..0.46s leather raise & tiny coin clink -> 0.48s crisp thumb-flick *PIIING!*
	# -> 0.48..1.70s gleaming high-Q gold spin shimmer -> 1.70s snappy leather palm-catch *THWAP!*
	var dur := 2.08
	var n := int(SAMPLE_RATE * dur)
	var arr := PackedFloat32Array()
	arr.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = 777
	var prev_wn := 0.0
	var lp := 0.0
	var flick_t0 := 0.48
	var catch_t0 := 1.70
	for i in range(n):
		var t := float(i) / SAMPLE_RATE
		var wn := rng.randf_range(-1.0, 1.0)
		var hp := wn - prev_wn * 0.84
		prev_wn = wn
		lp = lerpf(lp, wn, 0.22)
		var v := 0.0

		# Beat 1: Subtle coin-on-glove preparation click at 0.20s
		if t >= 0.20 and t < 0.34:
			var pt := t - 0.20
			v += sin(TAU * 3680.0 * pt) * exp(-pt * 52.0) * 0.14 + hp * exp(-pt * 120.0) * 0.10

		# Beat 2 & 3: Crisp upward thumb-flick *PIIING!* + spinning high-Q gold harmonic flutter
		if t >= flick_t0:
			var ft := t - flick_t0
			var flick := hp * exp(-ft * 155.0) * 0.58 + sin(TAU * 4620.0 * ft) * exp(-ft * 95.0) * 0.30
			var spin_mod := 0.78 + 0.22 * sin(TAU * 16.0 * ft)
			var air_decay := exp(-ft * 2.15)
			# Immediately damp coin ring when palm catches it at catch_t0!
			var damp := 1.0 if t < catch_t0 else exp(-(t - catch_t0) * 42.0)
			var ping := (
				sin(TAU * 3680.0 * ft) * 0.48
				+ sin(TAU * 5840.0 * ft) * 0.30
				+ sin(TAU * 8120.0 * ft) * 0.16
				+ sin(TAU * 1840.0 * ft) * 0.10
			) * air_decay * damp * spin_mod * 0.76
			v += flick + ping

		# Beat 4: Crisp cupped leather-glove palm catch *THWAP!* at t = 1.70s
		if t >= catch_t0:
			var ct := t - catch_t0
			var catch_thud := sin(TAU * lerpf(225.0, 62.0, minf(1.0, ct / 0.065)) * ct) * exp(-ct * 36.0) * 0.64
			var catch_slap := (lp * 0.65 + hp * 0.35) * exp(-ct * 62.0) * 0.58
			var catch_clink := (sin(TAU * 3680.0 * ct) * 0.6 + sin(TAU * 5840.0 * ct) * 0.4) * exp(-ct * 56.0) * 0.22
			v += catch_thud + catch_slap + catch_clink

		arr[i] = clampf(tanh(v * 1.14), -0.96, 0.96)
	return _pack_wav(arr)

func _make_cigar_crackle() -> AudioStreamWAV:
	# Standalone warm incandescent cigar ember drag crackle & soft inhale sizzle
	var dur := 1.05
	var n := int(SAMPLE_RATE * dur)
	var arr := PackedFloat32Array()
	arr.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = 909
	var prev_wn := 0.0
	var lp := 0.0
	var cr_env := 0.0
	var cr_f := 2800.0
	for i in range(n):
		var t := float(i) / SAMPLE_RATE
		var u := t / dur
		var wn := rng.randf_range(-1.0, 1.0)
		var hp := wn - prev_wn * 0.84
		prev_wn = wn
		lp = lerpf(lp, wn, 0.24)
		var env := sin(u * PI)
		if rng.randf() < (0.012 + 0.018 * env):
			cr_env = rng.randf_range(0.35, 0.95) * env
			cr_f = rng.randf_range(2100.0, 4800.0)
		cr_env *= 0.962
		var crackle := (hp * 0.65 + sin(TAU * cr_f * t) * 0.35) * cr_env * 0.72
		var draw := lp * env * 0.36
		arr[i] = clampf(tanh((crackle + draw) * 1.15), -0.96, 0.96)
	return _pack_wav(arr)
