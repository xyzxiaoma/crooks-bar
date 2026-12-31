class_name AutoUpdater
extends Node

## Two-tier self-updater for Crook's Bar (Godot 4.x):
## 1. Hot `.pck` resource patch: downloads a compact diff `.pck` into `user://updates/`,
##    verifies SHA256, writes `active_patch.json`, and loads it on next boot via
##    `ProjectSettings.load_resource_pack(path, true)` (no re-download of 200+ MB binary!).
## 2. Full binary update: when engine_compat changes or no compatible patch exists,
##    opens the platform download URL (GitHub Releases / itch.io / direct server zip).
##
## Works identically with zero-CDN self-hosted `/updates/manifest.json` on your game server,
## Cloudflare R2 custom domains, or GitHub Releases raw URLs (with multi-source fallback).

const APP_VERSION := "0.3.0"
const ENGINE_COMPAT := "4.7"
const UPDATES_DIR := "user://updates"
const ACTIVE_PATCH_META := "user://updates/active_patch.json"
const TEMP_DOWNLOAD_PATH := "user://updates/downloading.pck.tmp"
const MANIFEST_TIMEOUT_SEC := 10.0
const DOWNLOAD_TIMEOUT_SEC := 300.0

signal check_started()
signal check_finished(result: Dictionary)
signal download_started(version: String, total_bytes: int)
signal download_progress(downloaded_bytes: int, total_bytes: int, ratio: float)
signal download_finished(ok: bool, message: String)

static var _boot_patch_loaded: bool = false
static var _active_version: String = APP_VERSION
static var _active_patch_path: String = ""

var _checking: bool = false
var _downloading: bool = false
var _download_req: HTTPRequest = null
var _download_urls: Array[String] = []
var _download_url_idx: int = 0
var _download_expected_sha256: String = ""
var _download_expected_size: int = 0
var _download_target_version: String = ""
var _last_check_result: Dictionary = {}


static func get_current_version() -> String:
	return _active_version


static func is_patch_active() -> bool:
	return _boot_patch_loaded and not _active_patch_path.is_empty()


static func load_pending_patch(meta_path: String = ACTIVE_PATCH_META) -> Dictionary:
	## Call once at startup before mounting updated scenes/scripts if a hot `.pck` patch is staged.
	var res := {
		"loaded": false,
		"version": APP_VERSION,
		"pck_path": "",
		"reason": "no_patch",
	}
	if not FileAccess.file_exists(meta_path):
		_active_version = APP_VERSION
		return res

	var raw := FileAccess.get_file_as_string(meta_path)
	var json := JSON.new()
	if json.parse(raw) != OK or not (json.data is Dictionary):
		res["reason"] = "invalid_meta"
		return res

	var meta: Dictionary = json.data as Dictionary
	var base_ver: String = str(meta.get("base_version", "")).strip_edges()
	var patch_ver: String = str(meta.get("version", "")).strip_edges()
	var pck_path: String = str(meta.get("pck_path", "")).strip_edges()
	var expected_sha: String = str(meta.get("sha256", "")).strip_edges().to_lower()

	# Ignore stale patch if player installed a newer full binary.
	if base_ver != APP_VERSION or compare_versions(patch_ver, APP_VERSION) <= 0:
		res["reason"] = "stale_base"
		return res

	if pck_path.is_empty() or not FileAccess.file_exists(pck_path):
		res["reason"] = "missing_pck"
		return res

	if not expected_sha.is_empty():
		var actual_sha: String = FileAccess.get_sha256(pck_path).strip_edges().to_lower()
		if actual_sha != expected_sha:
			res["reason"] = "sha256_mismatch"
			push_warning("AutoUpdater: staged patch SHA256 mismatch, ignoring %s" % pck_path)
			return res

	var ok: bool = ProjectSettings.load_resource_pack(pck_path, true)
	if not ok:
		res["reason"] = "load_failed"
		push_warning("AutoUpdater: ProjectSettings.load_resource_pack failed for %s" % pck_path)
		return res

	_boot_patch_loaded = true
	_active_version = patch_ver
	_active_patch_path = pck_path
	res["loaded"] = true
	res["version"] = patch_ver
	res["pck_path"] = pck_path
	res["reason"] = "ok"
	return res


static func compare_versions(a: String, b: String) -> int:
	## Semver comparison: returns -1 if a < b, 0 if a == b, 1 if a > b.
	var pa := _parse_version_parts(a)
	var pb := _parse_version_parts(b)
	var n := maxi(pa.size(), pb.size())
	for i in range(n):
		var va := pa[i] if i < pa.size() else 0
		var vb := pb[i] if i < pb.size() else 0
		if va < vb:
			return -1
		if va > vb:
			return 1
	return 0


static func _parse_version_parts(raw: String) -> Array[int]:
	var clean := raw.strip_edges().to_lower()
	if clean.begins_with("v"):
		clean = clean.substr(1)
	var dash_idx := clean.find("-")
	if dash_idx >= 0:
		clean = clean.left(dash_idx)
	var out: Array[int] = []
	for seg in clean.split(".", false):
		var digits := ""
		for i in range(seg.length()):
			var ch := seg.substr(i, 1)
			if ch >= "0" and ch <= "9":
				digits += ch
			else:
				break
		out.append(int(digits) if not digits.is_empty() else 0)
	while out.size() < 3:
		out.append(0)
	return out


static func get_platform_key() -> String:
	var os_name := OS.get_name().to_lower()
	if os_name.contains("macos") or os_name.contains("osx"):
		return "macos"
	if os_name.contains("windows"):
		return "windows"
	if os_name.contains("linux"):
		return "linux"
	return os_name


static func evaluate_manifest(
	manifest: Dictionary,
	current_version: String = _active_version,
	base_version: String = APP_VERSION,
	engine_compat: String = ENGINE_COMPAT,
	platform_key: String = ""
) -> Dictionary:
	var plat := platform_key if not platform_key.is_empty() else get_platform_key()
	var latest := str(manifest.get("version", "")).strip_edges()
	var min_req := str(manifest.get("min_required_version", "0.0.0")).strip_edges()
	var target_engine := str(manifest.get("engine_compat", engine_compat)).strip_edges()
	var notes := str(manifest.get("notes", "")).strip_edges()
	var release_date := str(manifest.get("release_date", "")).strip_edges()

	if latest.is_empty():
		return {
			"ok": false,
			"has_update": false,
			"mandatory": false,
			"mode": "none",
			"current_version": current_version,
			"latest_version": current_version,
			"notes": "",
			"release_date": "",
			"patch_urls": [],
			"patch_sha256": "",
			"patch_size_bytes": 0,
			"download_url": "",
			"error": "INVALID_MANIFEST",
			"message": L10n.pick("更新清单缺少版本号", "Update manifest is missing a version."),
		}

	var has_update := compare_versions(latest, current_version) > 0
	var mandatory := has_update and compare_versions(current_version, min_req) < 0

	var download_url := ""
	var downloads_raw: Variant = manifest.get("downloads", {})
	if downloads_raw is Dictionary:
		var downloads: Dictionary = downloads_raw as Dictionary
		var plat_entry: Variant = downloads.get(plat, {})
		if plat_entry is Dictionary:
			download_url = str((plat_entry as Dictionary).get("url", "")).strip_edges()
			if download_url.is_empty():
				var fb_arr: Variant = (plat_entry as Dictionary).get("fallback_urls", [])
				if fb_arr is Array and not (fb_arr as Array).is_empty():
					download_url = str((fb_arr as Array)[0]).strip_edges()
		elif plat_entry is String:
			download_url = str(plat_entry).strip_edges()

	var patch_urls: Array[String] = []
	var patch_sha256 := ""
	var patch_size := 0
	var can_hot_patch := false

	if has_update and (target_engine.is_empty() or target_engine == engine_compat):
		var patch_raw: Variant = manifest.get("patch", {})
		if patch_raw is Dictionary:
			var patch: Dictionary = patch_raw as Dictionary
			var min_base := str(patch.get("min_base_version", base_version)).strip_edges()
			var base_ok := min_base.is_empty() or compare_versions(base_version, min_base) >= 0
			var primary_patch := str(patch.get("url", "")).strip_edges()
			if not primary_patch.is_empty():
				patch_urls.append(primary_patch)
			var fb_list: Variant = patch.get("fallback_urls", [])
			if fb_list is Array:
				for u in fb_list:
					var su := str(u).strip_edges()
					if not su.is_empty() and not patch_urls.has(su):
						patch_urls.append(su)
			patch_sha256 = str(patch.get("sha256", "")).strip_edges().to_lower()
			patch_size = int(patch.get("size_bytes", 0))
			if base_ok and not patch_urls.is_empty():
				can_hot_patch = true

	var mode := "none"
	if has_update:
		mode = "patch" if can_hot_patch else "full"

	return {
		"ok": true,
		"has_update": has_update,
		"mandatory": mandatory,
		"mode": mode,
		"current_version": current_version,
		"latest_version": latest,
		"notes": notes,
		"release_date": release_date,
		"patch_urls": patch_urls,
		"patch_sha256": patch_sha256,
		"patch_size_bytes": patch_size,
		"download_url": download_url,
		"error": "",
		"message": "",
	}


static func build_manifest_urls(server_url: String, extra_fallbacks: Array[String] = []) -> Array[String]:
	var urls: Array[String] = []
	var env_url := OS.get_environment("CROOKS_UPDATE_URL").strip_edges()
	if not env_url.is_empty():
		urls.append(env_url)
	var clean_srv := SessionStore.normalize_server_url(server_url)
	if not clean_srv.is_empty():
		var srv_manifest := clean_srv + "/updates/manifest.json"
		if not urls.has(srv_manifest):
			urls.append(srv_manifest)
	for fb in extra_fallbacks:
		var clean_fb := fb.strip_edges()
		if not clean_fb.is_empty() and not urls.has(clean_fb):
			urls.append(clean_fb)
	return urls


func is_checking() -> bool:
	return _checking


func is_downloading() -> bool:
	return _downloading


func get_last_result() -> Dictionary:
	return _last_check_result.duplicate(true)


func _process(_delta: float) -> void:
	if _downloading and _download_req != null and is_instance_valid(_download_req):
		var downloaded := _download_req.get_downloaded_bytes()
		var body_size := _download_req.get_body_size()
		var total := body_size if body_size > 0 else _download_expected_size
		var ratio := clampf(float(downloaded) / float(total), 0.0, 1.0) if total > 0 else 0.0
		download_progress.emit(downloaded, total, ratio)


func check_for_updates(server_url: String, extra_fallbacks: Array[String] = []) -> Dictionary:
	if _checking:
		return _last_check_result.duplicate(true)
	if not is_inside_tree():
		return {
			"ok": false,
			"has_update": false,
			"mode": "none",
			"current_version": _active_version,
			"latest_version": _active_version,
			"error": "NOT_READY",
			"message": L10n.pick("更新模块尚未初始化", "Updater is not initialized yet."),
		}

	_checking = true
	check_started.emit()

	var urls := build_manifest_urls(server_url, extra_fallbacks)
	var final_res: Dictionary = {
		"ok": false,
		"has_update": false,
		"mandatory": false,
		"mode": "none",
		"current_version": _active_version,
		"latest_version": _active_version,
		"notes": "",
		"patch_urls": [],
		"patch_sha256": "",
		"patch_size_bytes": 0,
		"download_url": "",
		"error": "NO_MANIFEST",
		"message": L10n.pick("暂未检测到可用的更新清单", "No update manifest available right now."),
	}

	for url in urls:
		var fetched := await _fetch_json(url)
		if bool(fetched.get("ok", false)):
			var manifest: Dictionary = fetched["data"] as Dictionary
			final_res = evaluate_manifest(manifest, _active_version, APP_VERSION, ENGINE_COMPAT)
			if bool(final_res.get("ok", false)):
				final_res["manifest_url"] = url
				break
		else:
			final_res["error"] = str(fetched.get("error", "NETWORK_ERROR"))
			final_res["message"] = str(fetched.get("message", L10n.pick("检查更新失败", "Failed to check for updates.")))

	_checking = false
	_last_check_result = final_res.duplicate(true)
	check_finished.emit(final_res.duplicate(true))
	return final_res


func start_patch_download(check_result: Dictionary = {}) -> bool:
	if _downloading or not is_inside_tree():
		return false
	var info := check_result if not check_result.is_empty() else _last_check_result
	if str(info.get("mode", "")) != "patch":
		return false

	var raw_urls: Variant = info.get("patch_urls", [])
	var urls: Array[String] = []
	if raw_urls is Array:
		for u in raw_urls:
			var su := str(u).strip_edges()
			if not su.is_empty():
				urls.append(su)
	if urls.is_empty():
		download_finished.emit(false, L10n.pick("更新清单中未包含有效的补丁下载地址", "Update manifest has no valid patch download URL."))
		return false

	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(UPDATES_DIR))
	_download_urls = urls
	_download_url_idx = 0
	_download_expected_sha256 = str(info.get("patch_sha256", "")).strip_edges().to_lower()
	_download_expected_size = int(info.get("patch_size_bytes", 0))
	_download_target_version = str(info.get("latest_version", "")).strip_edges()
	_downloading = true
	download_started.emit(_download_target_version, _download_expected_size)
	_begin_download_attempt()
	return true


func cancel_download() -> void:
	if not _downloading:
		return
	_downloading = false
	if _download_req != null and is_instance_valid(_download_req):
		_download_req.cancel_request()
		_download_req.queue_free()
	_download_req = null
	_remove_file_if_exists(TEMP_DOWNLOAD_PATH)
	download_finished.emit(false, L10n.pick("已取消更新下载", "Update download canceled."))


func open_full_download(check_result: Dictionary = {}) -> bool:
	var info := check_result if not check_result.is_empty() else _last_check_result
	var url := str(info.get("download_url", "")).strip_edges()
	if url.is_empty():
		return false
	return OS.shell_open(url) == OK


func restart_to_apply_update() -> void:
	OS.set_restart_on_exit(true)
	if is_inside_tree():
		get_tree().quit()


func _begin_download_attempt() -> void:
	if not _downloading or _download_url_idx >= _download_urls.size():
		_downloading = false
		download_finished.emit(false, L10n.pick("所有更新源均下载失败，请稍后重试或前往发布页手动下载", "All update mirrors failed. Retry later or download manually from Releases."))
		return

	_remove_file_if_exists(TEMP_DOWNLOAD_PATH)
	var url := _download_urls[_download_url_idx]

	var req := HTTPRequest.new()
	req.timeout = DOWNLOAD_TIMEOUT_SEC
	req.download_file = TEMP_DOWNLOAD_PATH
	req.use_threads = true
	add_child(req)
	_download_req = req
	req.request_completed.connect(_on_patch_download_completed.bind(req))

	var err := req.request(url, PackedStringArray(["Accept: application/octet-stream"]))
	if err != OK:
		req.queue_free()
		_download_req = null
		_download_url_idx += 1
		_begin_download_attempt()


func _on_patch_download_completed(
	result: int,
	response_code: int,
	_headers: PackedStringArray,
	_body: PackedByteArray,
	req: HTTPRequest
) -> void:
	if is_instance_valid(req):
		req.queue_free()
	if _download_req == req:
		_download_req = null

	if not _downloading:
		_remove_file_if_exists(TEMP_DOWNLOAD_PATH)
		return

	if result != HTTPRequest.RESULT_SUCCESS or response_code < 200 or response_code >= 300:
		_remove_file_if_exists(TEMP_DOWNLOAD_PATH)
		_download_url_idx += 1
		_begin_download_attempt()
		return

	if not FileAccess.file_exists(TEMP_DOWNLOAD_PATH):
		_download_url_idx += 1
		_begin_download_attempt()
		return

	if not _download_expected_sha256.is_empty():
		var actual_sha := FileAccess.get_sha256(TEMP_DOWNLOAD_PATH).strip_edges().to_lower()
		if actual_sha != _download_expected_sha256:
			_remove_file_if_exists(TEMP_DOWNLOAD_PATH)
			_download_url_idx += 1
			_begin_download_attempt()
			return

	var safe_ver := _download_target_version.replace("/", "_").replace("\\", "_").replace("..", "_")
	var final_pck := "%s/patch-%s.pck" % [UPDATES_DIR, safe_ver]
	_remove_file_if_exists(final_pck)

	var abs_tmp := ProjectSettings.globalize_path(TEMP_DOWNLOAD_PATH)
	var abs_final := ProjectSettings.globalize_path(final_pck)
	var rename_err := DirAccess.rename_absolute(abs_tmp, abs_final)
	if rename_err != OK:
		_downloading = false
		_remove_file_if_exists(TEMP_DOWNLOAD_PATH)
		download_finished.emit(false, L10n.pick("写入补丁文件失败 (err=%d)", "Failed to write patch file (err=%d)", [rename_err]))
		return

	var meta := {
		"version": _download_target_version,
		"base_version": APP_VERSION,
		"pck_path": final_pck,
		"sha256": FileAccess.get_sha256(final_pck).strip_edges().to_lower(),
		"installed_at": Time.get_datetime_string_from_system(true),
	}
	var f := FileAccess.open(ACTIVE_PATCH_META, FileAccess.WRITE)
	if f == null:
		_downloading = false
		download_finished.emit(false, L10n.pick("写入更新记录失败", "Failed to save update metadata."))
		return
	f.store_string(JSON.stringify(meta, "\t"))
	f.close()

	_downloading = false
	download_progress.emit(1, 1, 1.0)
	download_finished.emit(true, L10n.pick("v%s 补丁已下载并校验通过，重启后立即生效", "Patch v%s verified! Restart to apply.", [_download_target_version]))


func _fetch_json(url: String) -> Dictionary:
	var req := HTTPRequest.new()
	req.timeout = MANIFEST_TIMEOUT_SEC
	add_child(req)
	var err := req.request(url, PackedStringArray(["Accept: application/json", "Cache-Control: no-cache"]))
	if err != OK:
		req.queue_free()
		return {"ok": false, "error": "NETWORK_UNREACHABLE", "message": L10n.pick("无法连接更新服务器", "Cannot reach the update server.")}

	var args: Array = await req.request_completed
	if is_instance_valid(req):
		req.queue_free()

	var result_code: int = int(args[0]) if args.size() > 0 else HTTPRequest.RESULT_CONNECTION_ERROR
	var status: int = int(args[1]) if args.size() > 1 else 0
	var raw_body: PackedByteArray = args[3] if (args.size() > 3 and args[3] is PackedByteArray) else PackedByteArray()

	if result_code != HTTPRequest.RESULT_SUCCESS or status < 200 or status >= 300:
		return {
			"ok": false,
			"error": "HTTP_%d" % status if status > 0 else "NETWORK_UNREACHABLE",
			"message": L10n.pick("暂未获取到更新清单", "Could not fetch update manifest."),
		}

	var json := JSON.new()
	if json.parse(raw_body.get_string_from_utf8()) != OK or not (json.data is Dictionary):
		return {"ok": false, "error": "INVALID_JSON", "message": L10n.pick("更新清单格式无效", "Invalid update manifest format.")}

	return {"ok": true, "data": json.data as Dictionary}


static func _remove_file_if_exists(res_or_user_path: String) -> void:
	if FileAccess.file_exists(res_or_user_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(res_or_user_path))
