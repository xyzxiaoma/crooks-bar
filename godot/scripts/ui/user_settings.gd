class_name UserSettings
extends RefCounted

## Persistent local user settings store for Crook's Bar (Godot 4.3).
## Saves to `user://settings.cfg` via ConfigFile, sanitizes all fields against
## safe bounds, provides smooth logarithmic dB volume mapping, and applies
## display settings safely (no-op in headless environments).

const SETTINGS_PATH := "user://settings.cfg"
const SECTION_NAME := "settings"

const VALID_VOICE_MODES := ["vad", "ptt", "muted"]
const VALID_WINDOW_MODES := ["windowed", "borderless", "fullscreen"]
const VALID_LANGUAGES := ["", "zh", "en"]

const DEFAULTS := {
	"master_vol": 0.85,
	"sfx_vol": 0.85,
	"voice_vol": 0.90,
	"sfx_enabled": true,
	"mic_device": "",
	"voice_mode": "vad",
	"vad_threshold": 0.045,
	"mouse_sensitivity": 1.0,
	"window_mode": "windowed",
	"vsync": true,
	"streamer_mode": false,
	"language": "",
}

static var _cache: Dictionary = {}
static var _loaded: bool = false


static func get_defaults() -> Dictionary:
	return DEFAULTS.duplicate(true)


static func load_settings() -> Dictionary:
	var merged: Dictionary = DEFAULTS.duplicate(true)
	var cf := ConfigFile.new()
	var err: int = cf.load(SETTINGS_PATH)
	if err == OK:
		for key_var in DEFAULTS.keys():
			var key: String = str(key_var)
			if cf.has_section_key(SECTION_NAME, key):
				merged[key] = cf.get_value(SECTION_NAME, key, DEFAULTS[key])
	_cache = sanitize(merged)
	_loaded = true
	return _cache.duplicate(true)


static func save_settings(cfg: Dictionary) -> void:
	var base: Dictionary = _cache.duplicate(true) if _loaded else DEFAULTS.duplicate(true)
	for key_var in cfg.keys():
		var key: String = str(key_var)
		if DEFAULTS.has(key):
			base[key] = cfg[key_var]
	_cache = sanitize(base)
	_loaded = true

	var cf := ConfigFile.new()
	for key_var in _cache.keys():
		var key: String = str(key_var)
		cf.set_value(SECTION_NAME, key, _cache[key])
	var err: int = cf.save(SETTINGS_PATH)
	if err != OK:
		push_warning("UserSettings: failed to save %s (err=%d)" % [SETTINGS_PATH, err])


static func get_value(key: String, default_val: Variant = null) -> Variant:
	if not _loaded:
		load_settings()
	if _cache.has(key):
		return _cache[key]
	if default_val != null:
		return default_val
	return DEFAULTS.get(key, null)


static func set_value(key: String, val: Variant, auto_save: bool = true) -> void:
	if not _loaded:
		load_settings()
	if DEFAULTS.has(key):
		_cache[key] = _sanitize_value(key, val)
	else:
		_cache[key] = val
	if auto_save:
		save_settings(_cache)


static func reset_defaults() -> Dictionary:
	_cache = DEFAULTS.duplicate(true)
	_loaded = true
	save_settings(_cache)
	return _cache.duplicate(true)


static func linear_to_log_db(linear: float) -> float:
	if not is_finite(linear) or linear <= 0.001:
		return -80.0
	var clamped: float = clampf(linear, 0.001, 2.0)
	return maxf(-80.0, 20.0 * log(clamped) / log(10.0))


static func apply_display(cfg: Dictionary = {}) -> void:
	if _is_headless():
		return

	var base: Dictionary = _cache.duplicate(true) if _loaded else load_settings()
	if not cfg.is_empty():
		for key_var in cfg.keys():
			var key: String = str(key_var)
			if DEFAULTS.has(key):
				base[key] = cfg[key_var]
	var effective: Dictionary = sanitize(base)
	var win_mode: String = str(effective.get("window_mode", DEFAULTS["window_mode"]))
	var vsync_on: bool = bool(effective.get("vsync", DEFAULTS["vsync"]))

	match win_mode:
		"fullscreen":
			DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_BORDERLESS, false)
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN)
		"borderless":
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
		_:
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
			DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_BORDERLESS, false)

	DisplayServer.window_set_vsync_mode(
		DisplayServer.VSYNC_ENABLED if vsync_on else DisplayServer.VSYNC_DISABLED
	)


static func sanitize(cfg: Dictionary) -> Dictionary:
	var out: Dictionary = DEFAULTS.duplicate(true)
	for key_var in DEFAULTS.keys():
		var key: String = str(key_var)
		if cfg.has(key):
			out[key] = _sanitize_value(key, cfg[key])
	return out


static func _sanitize_value(key: String, val: Variant) -> Variant:
	match key:
		"master_vol", "sfx_vol", "voice_vol":
			var f: float = float(val) if (val is int or val is float) else float(DEFAULTS[key])
			if not is_finite(f):
				f = float(DEFAULTS[key])
			return clampf(f, 0.0, 1.0)
		"vad_threshold":
			var thr: float = float(val) if (val is int or val is float) else float(DEFAULTS[key])
			if not is_finite(thr):
				thr = float(DEFAULTS[key])
			return clampf(thr, 0.002, 0.5)
		"mouse_sensitivity":
			var sens: float = float(val) if (val is int or val is float) else float(DEFAULTS[key])
			if not is_finite(sens):
				sens = float(DEFAULTS[key])
			return clampf(sens, 0.3, 2.5)
		"sfx_enabled", "vsync", "streamer_mode":
			return bool(val)
		"mic_device":
			return str(val).strip_edges()
		"voice_mode":
			var vm: String = str(val).strip_edges().to_lower()
			if vm == "open":
				vm = "vad"
			return vm if VALID_VOICE_MODES.has(vm) else str(DEFAULTS["voice_mode"])
		"window_mode":
			var wm: String = str(val).strip_edges().to_lower()
			return wm if VALID_WINDOW_MODES.has(wm) else str(DEFAULTS["window_mode"])
		"language":
			var lg: String = str(val).strip_edges().to_lower()
			if lg == "auto":
				lg = ""
			elif lg.begins_with("en"):
				lg = "en"
			elif lg.begins_with("zh"):
				lg = "zh"
			return lg if VALID_LANGUAGES.has(lg) else ""
		_:
			return val


static func _is_headless() -> bool:
	if DisplayServer.get_name().to_lower() == "headless":
		return true
	var args: PackedStringArray = OS.get_cmdline_args()
	for arg in args:
		if str(arg).to_lower() == "--headless":
			return true
	return false
