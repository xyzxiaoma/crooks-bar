class_name SessionStore
extends RefCounted

## Persistent local account & server session store for Crook's Bar (Godot 4.3).
## Mirrors UserSettings' ConfigFile pattern at `user://session.cfg` with optional
## path override for isolated unit tests.

const DEFAULT_PATH := "user://session.cfg"
const SECTION_NAME := "session"
const DEFAULT_SERVER_URL := "https://ziyuanzhan.xyz"
const DEFAULT_CHAR_ID := "deadpan-shiba"

const DEFAULTS := {
	"server_url": DEFAULT_SERVER_URL,
	"access_token": "",
	"remember_me": true,
	"user_id": "",
	"username": "",
	"nickname": "",
	"tag": "",
	"preferred_char_id": DEFAULT_CHAR_ID,
}


static func get_defaults() -> Dictionary:
	return DEFAULTS.duplicate(true)


static func load_session(path: String = DEFAULT_PATH) -> Dictionary:
	var target_path: String = path.strip_edges() if not path.strip_edges().is_empty() else DEFAULT_PATH
	var merged: Dictionary = DEFAULTS.duplicate(true)
	var cf := ConfigFile.new()
	var err: int = cf.load(target_path)
	if err == OK:
		for key_var in DEFAULTS.keys():
			var key: String = str(key_var)
			if cf.has_section_key(SECTION_NAME, key):
				merged[key] = cf.get_value(SECTION_NAME, key, DEFAULTS[key])
	if target_path == DEFAULT_PATH:
		var env_url: String = OS.get_environment("CROOKS_SERVER_URL").strip_edges()
		var cur_saved_url: String = str(merged.get("server_url", "")).strip_edges().to_lower()
		if not env_url.is_empty():
			merged["server_url"] = env_url
		elif cur_saved_url.begins_with("http://127.0.0.1") or cur_saved_url.contains(".instabox.tech"):
			merged["server_url"] = DEFAULT_SERVER_URL
	return sanitize(merged)


static func save_session(data: Dictionary, path: String = DEFAULT_PATH) -> int:
	var target_path: String = path.strip_edges() if not path.strip_edges().is_empty() else DEFAULT_PATH
	var base: Dictionary = load_session(target_path)
	for key_var in data.keys():
		var key: String = str(key_var)
		if DEFAULTS.has(key):
			base[key] = data[key_var]
	var clean: Dictionary = sanitize(base)

	var cf := ConfigFile.new()
	for key_var in clean.keys():
		var key: String = str(key_var)
		cf.set_value(SECTION_NAME, key, clean[key])
	var err: int = cf.save(target_path)
	if err != OK:
		push_warning("SessionStore: failed to save %s (err=%d)" % [target_path, err])
	return err


static func clear_auth(path: String = DEFAULT_PATH) -> Dictionary:
	var target_path: String = path.strip_edges() if not path.strip_edges().is_empty() else DEFAULT_PATH
	var current: Dictionary = load_session(target_path)
	var cleared: Dictionary = {
		"server_url": str(current.get("server_url", DEFAULT_SERVER_URL)),
		"access_token": "",
		"remember_me": bool(current.get("remember_me", true)),
		"user_id": "",
		"username": "",
		"nickname": "",
		"tag": "",
		"preferred_char_id": str(current.get("preferred_char_id", DEFAULT_CHAR_ID)),
	}
	save_session(cleared, target_path)
	return sanitize(cleared)


static func normalize_server_url(url: String) -> String:
	var out: String = url.strip_edges()
	if out.is_empty():
		return DEFAULT_SERVER_URL

	var lower: String = out.to_lower()
	if lower.begins_with("https://"):
		out = "https://" + out.substr(8)
	elif lower.begins_with("http://"):
		out = "http://" + out.substr(7)
	elif lower.begins_with("wss://"):
		out = "https://" + out.substr(6)
	elif lower.begins_with("ws://"):
		out = "http://" + out.substr(5)
	else:
		out = "http://" + out

	while out.ends_with("/"):
		out = out.left(out.length() - 1)

	if out == "http:" or out == "https:" or out == "http://" or out == "https://":
		return DEFAULT_SERVER_URL
	return out


static func http_to_ws_url(base_url: String, ws_path: String) -> String:
	var clean_path: String = ws_path.strip_edges()
	var lower_path: String = clean_path.to_lower()
	if lower_path.begins_with("wss://"):
		return "wss://" + clean_path.substr(6)
	if lower_path.begins_with("ws://"):
		return "ws://" + clean_path.substr(5)
	if lower_path.begins_with("https://"):
		return "wss://" + clean_path.substr(8)
	if lower_path.begins_with("http://"):
		return "ws://" + clean_path.substr(7)

	var norm_base: String = normalize_server_url(base_url)
	var ws_base: String = norm_base
	if norm_base.begins_with("https://"):
		ws_base = "wss://" + norm_base.substr(8)
	elif norm_base.begins_with("http://"):
		ws_base = "ws://" + norm_base.substr(7)

	if clean_path.is_empty():
		return ws_base
	if not clean_path.begins_with("/"):
		clean_path = "/" + clean_path
	return ws_base + clean_path


static func sanitize(data: Dictionary) -> Dictionary:
	var out: Dictionary = DEFAULTS.duplicate(true)
	for key_var in DEFAULTS.keys():
		var key: String = str(key_var)
		if data.has(key):
			out[key] = _sanitize_value(key, data[key])
	return out


static func _sanitize_value(key: String, val: Variant) -> Variant:
	match key:
		"server_url":
			return normalize_server_url(str(val))
		"access_token", "user_id", "username", "nickname", "tag":
			return str(val).strip_edges()
		"remember_me":
			return bool(val)
		"preferred_char_id":
			var cid: String = str(val).strip_edges()
			if GameCore.CHARACTERS.has(cid):
				return cid
			return DEFAULT_CHAR_ID
		_:
			return val
