class_name BackendClient
extends Node

## Async HTTP REST client for Crook's Bar self-hosted multiplayer server (Godot 4.3).
## Spawns a fresh built-in HTTPRequest per call with a 10.0s timeout and frees it
## cleanly on completion. All methods return a uniform result Dictionary:
##   { "ok": bool, "status": int, "data": Dictionary, "error": String, "message": String }

const REQUEST_TIMEOUT_SEC := 10.0
const NETWORK_UNREACHABLE_MSG := "无法连接至酒馆服务器，请检查网络或服务器地址"
const NETWORK_TIMEOUT_MSG := "无法连接至酒馆服务器（请求超时），请检查网络或服务器地址"

signal auth_changed(authenticated: bool, user: Dictionary)

var server_url: String = SessionStore.DEFAULT_SERVER_URL
var access_token: String = ""
var current_user: Dictionary = {}


func is_authenticated() -> bool:
	return not access_token.is_empty()


func configure(url: String, token: String = "", user: Dictionary = {}) -> void:
	server_url = SessionStore.normalize_server_url(url)
	access_token = token.strip_edges()
	current_user = user.duplicate(true)


func set_server_url(url: String) -> void:
	server_url = SessionStore.normalize_server_url(url)


func clear_auth() -> void:
	access_token = ""
	current_user = {}
	auth_changed.emit(false, {})


func build_ws_url(ws_path: String) -> String:
	return SessionStore.http_to_ws_url(server_url, ws_path)


# --- Health & Account API ---

func check_health() -> Dictionary:
	return await _request_json(HTTPClient.METHOD_GET, "/healthz", {}, false, false)


func register_account(username: String, password: String, nickname: String = "") -> Dictionary:
	var body: Dictionary = {
		"username": username.strip_edges(),
		"password": password,
	}
	var clean_nick: String = nickname.strip_edges()
	if not clean_nick.is_empty():
		body["nickname"] = clean_nick

	var res: Dictionary = await _request_json(HTTPClient.METHOD_POST, "/api/auth/register", body, true, false)
	if bool(res["ok"]):
		_apply_auth_payload(res["data"] as Dictionary)
	return res


func login_account(username: String, password: String) -> Dictionary:
	var body: Dictionary = {
		"username": username.strip_edges(),
		"password": password,
	}
	var res: Dictionary = await _request_json(HTTPClient.METHOD_POST, "/api/auth/login", body, true, false)
	if bool(res["ok"]):
		_apply_auth_payload(res["data"] as Dictionary)
	return res


func fetch_me() -> Dictionary:
	var res: Dictionary = await _request_json(HTTPClient.METHOD_GET, "/api/auth/me", {}, false, true)
	if bool(res["ok"]):
		var data: Dictionary = res["data"] as Dictionary
		if data.has("user") and data["user"] is Dictionary:
			current_user = (data["user"] as Dictionary).duplicate(true)
			auth_changed.emit(true, current_user.duplicate(true))
	elif int(res["status"]) == 401:
		clear_auth()
	return res


func update_profile(nickname: String, preferred_char_id: String = "") -> Dictionary:
	var body: Dictionary = {}
	var clean_nick: String = nickname.strip_edges()
	var clean_char: String = preferred_char_id.strip_edges()
	if not clean_nick.is_empty():
		body["nickname"] = clean_nick
	if not clean_char.is_empty():
		body["preferred_char_id"] = clean_char

	var res: Dictionary = await _request_json(HTTPClient.METHOD_PATCH, "/api/auth/me", body, true, true)
	if bool(res["ok"]):
		var data: Dictionary = res["data"] as Dictionary
		if data.has("user") and data["user"] is Dictionary:
			current_user = (data["user"] as Dictionary).duplicate(true)
			auth_changed.emit(true, current_user.duplicate(true))
	elif int(res["status"]) == 401:
		clear_auth()
	return res


func logout() -> Dictionary:
	if access_token.is_empty():
		clear_auth()
		return {
			"ok": true,
			"status": 200,
			"data": {"ok": true},
			"error": "",
			"message": "",
		}
	var res: Dictionary = await _request_json(HTTPClient.METHOD_POST, "/api/auth/logout", {}, false, true)
	clear_auth()
	return res


# --- Room Directory & Lifecycle API ---

func create_room(opts: Dictionary) -> Dictionary:
	var body: Dictionary = opts.duplicate(true)
	if not body.has("protocol_version") or str(body.get("protocol_version", "")).strip_edges().is_empty():
		body["protocol_version"] = NetManager.PROTOCOL_VERSION
	var res: Dictionary = await _request_json(HTTPClient.METHOD_POST, "/api/rooms", body, true, true)
	if bool(res["ok"]):
		_enrich_ws_full_url(res["data"] as Dictionary)
	return res


func list_rooms(filters: Dictionary = {}) -> Dictionary:
	var query_parts: PackedStringArray = PackedStringArray()
	var allowed_keys: Array[String] = ["status", "preset", "q", "limit"]
	for key in allowed_keys:
		if filters.has(key):
			var raw_val: String = str(filters[key]).strip_edges()
			if not raw_val.is_empty():
				query_parts.append("%s=%s" % [key, raw_val.uri_encode()])
	var path: String = "/api/rooms"
	if not query_parts.is_empty():
		path += "?" + "&".join(query_parts)
	return await _request_json(HTTPClient.METHOD_GET, path, {}, false, true)


func join_room_by_code(code: String, password: String = "", char_id: String = "", protocol_version: String = "") -> Dictionary:
	var clean_code: String = _sanitize_room_code(code)
	if clean_code.is_empty():
		return {
			"ok": false,
			"status": 400,
			"data": {},
			"error": "INVALID_CODE",
			"message": "请输入有效的房间码",
		}
	var ver: String = protocol_version.strip_edges()
	if ver.is_empty():
		ver = NetManager.PROTOCOL_VERSION
	var body: Dictionary = {
		"password": password,
		"char_id": char_id.strip_edges(),
		"protocol_version": ver,
	}
	var path: String = "/api/rooms/%s/join" % clean_code.uri_encode()
	var res: Dictionary = await _request_json(HTTPClient.METHOD_POST, path, body, true, true)
	if bool(res["ok"]):
		_enrich_ws_full_url(res["data"] as Dictionary)
	return res


func delete_room(code: String) -> Dictionary:
	var clean_code: String = _sanitize_room_code(code)
	if clean_code.is_empty():
		return {
			"ok": false,
			"status": 400,
			"data": {},
			"error": "INVALID_CODE",
			"message": "无效的房间码",
		}
	var path: String = "/api/rooms/%s" % clean_code.uri_encode()
	return await _request_json(HTTPClient.METHOD_DELETE, path, {}, false, true)


# --- Internal HTTP Engine ---

func _request_json(
	method: int,
	path: String,
	body_dict: Dictionary = {},
	send_body: bool = false,
	auth_required: bool = false
) -> Dictionary:
	if not is_inside_tree():
		return {
			"ok": false,
			"status": 0,
			"data": {},
			"error": "CLIENT_NOT_READY",
			"message": "网络模块尚未初始化",
		}

	if auth_required and access_token.is_empty():
		return {
			"ok": false,
			"status": 401,
			"data": {},
			"error": "UNAUTHORIZED",
			"message": "登录状态已失效，请重新登录",
		}

	var base: String = SessionStore.normalize_server_url(server_url)
	server_url = base
	var clean_path: String = path if path.begins_with("/") else ("/" + path)
	var full_url: String = base + clean_path

	var headers: PackedStringArray = PackedStringArray()
	headers.append("Accept: application/json")
	var payload_str: String = ""
	if send_body:
		headers.append("Content-Type: application/json")
		payload_str = JSON.stringify(body_dict)
	if not access_token.is_empty():
		headers.append("Authorization: Bearer %s" % access_token)

	var req := HTTPRequest.new()
	req.timeout = REQUEST_TIMEOUT_SEC
	add_child(req)

	var start_err: int = req.request(full_url, headers, method, payload_str)
	if start_err != OK:
		req.queue_free()
		return {
			"ok": false,
			"status": 0,
			"data": {},
			"error": "NETWORK_UNREACHABLE",
			"message": NETWORK_UNREACHABLE_MSG,
		}

	var completed_args: Array = await req.request_completed
	if is_instance_valid(req):
		req.queue_free()

	var result_code: int = int(completed_args[0]) if completed_args.size() > 0 else HTTPRequest.RESULT_CONNECTION_ERROR
	var http_status: int = int(completed_args[1]) if completed_args.size() > 1 else 0
	var raw_body: PackedByteArray = completed_args[3] if (completed_args.size() > 3 and completed_args[3] is PackedByteArray) else PackedByteArray()

	if result_code != HTTPRequest.RESULT_SUCCESS:
		var is_timeout: bool = (result_code == HTTPRequest.RESULT_TIMEOUT)
		return {
			"ok": false,
			"status": http_status,
			"data": {},
			"error": "NETWORK_TIMEOUT" if is_timeout else "NETWORK_UNREACHABLE",
			"message": NETWORK_TIMEOUT_MSG if is_timeout else NETWORK_UNREACHABLE_MSG,
		}

	var parsed_data: Dictionary = {}
	if not raw_body.is_empty():
		var body_text: String = raw_body.get_string_from_utf8()
		var json := JSON.new()
		if json.parse(body_text) == OK and json.data is Dictionary:
			parsed_data = json.data as Dictionary

	var ok: bool = (http_status >= 200 and http_status < 300)
	if ok:
		return {
			"ok": true,
			"status": http_status,
			"data": parsed_data,
			"error": "",
			"message": str(parsed_data.get("message", "")),
		}

	var err_code: String = str(parsed_data.get("error", "HTTP_%d" % http_status))
	var err_msg: String = str(parsed_data.get("message", "")).strip_edges()
	if err_msg.is_empty():
		err_msg = _default_http_error_message(http_status)

	return {
		"ok": false,
		"status": http_status,
		"data": parsed_data,
		"error": err_code,
		"message": err_msg,
	}


func _apply_auth_payload(data: Dictionary) -> void:
	var tok: String = str(data.get("token", "")).strip_edges()
	if not tok.is_empty():
		access_token = tok
	if data.has("user") and data["user"] is Dictionary:
		current_user = (data["user"] as Dictionary).duplicate(true)
	auth_changed.emit(is_authenticated(), current_user.duplicate(true))


func _enrich_ws_full_url(data: Dictionary) -> void:
	if data.has("ws_url") and not data.has("ws_full_url"):
		var raw_ws: String = str(data.get("ws_url", "")).strip_edges()
		if not raw_ws.is_empty():
			data["ws_full_url"] = SessionStore.http_to_ws_url(server_url, raw_ws)


static func _sanitize_room_code(raw_code: String) -> String:
	return raw_code.strip_edges().replace("-", "").replace(" ", "").to_upper()


static func _default_http_error_message(status: int) -> String:
	match status:
		400:
			return "请求参数有误，请检查输入内容"
		401:
			return "登录状态已失效，请重新登录"
		403:
			return "无权执行此操作或密码错误"
		404:
			return "未找到对应房间或资源"
		409:
			return "操作冲突，请刷新状态后重试"
		429:
			return "操作过于频繁，请稍后再试"
		_:
			if status >= 500:
				return "酒馆服务器暂时开小差，请稍后重试"
			return "请求失败 (HTTP %d)" % status
