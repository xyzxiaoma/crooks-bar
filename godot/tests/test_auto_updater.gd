extends SceneTree

## Headless unit & layout verification suite for AutoUpdater and UpdateDialog.

var _failed := 0

func _fail(msg: String) -> void:
	_failed += 1
	push_error(msg)
	printerr("FAIL: " + msg)

func _assert(cond: bool, msg: String) -> void:
	if not cond:
		_fail(msg)

func _initialize() -> void:
	# 1. Semver comparison tests
	_assert(AutoUpdater.compare_versions("0.2.0", "0.2.0") == 0, "equal versions should return 0")
	_assert(AutoUpdater.compare_versions("0.2.1", "0.2.0") > 0, "0.2.1 > 0.2.0")
	_assert(AutoUpdater.compare_versions("0.2.0", "0.2.1") < 0, "0.2.0 < 0.2.1")
	_assert(AutoUpdater.compare_versions("0.10.0", "0.2.9") > 0, "0.10.0 > 0.2.9")
	_assert(AutoUpdater.compare_versions("v1.0.0", "0.9.9") > 0, "v1.0.0 > 0.9.9")
	_assert(AutoUpdater.compare_versions("0.2.1-rc1", "0.2.0") > 0, "0.2.1-rc1 > 0.2.0")

	# 2. Manifest evaluation: hot .pck patch update
	var patch_manifest := {
		"version": "0.2.1",
		"min_required_version": "0.2.0",
		"engine_compat": "4.7",
		"release_date": "2026-12-31",
		"notes": "修复联机同步与音效细节",
		"patch": {
			"url": "https://play.example.com/updates/patch-0.2.1.pck",
			"fallback_urls": ["https://github.com/example/releases/download/v0.2.1/patch-0.2.1.pck"],
			"sha256": "deadbeef",
			"size_bytes": 1500000,
			"min_base_version": "0.2.0",
		},
		"downloads": {
			"windows": {"url": "https://github.com/example/CrooksBar-Windows.zip"},
			"macos": {"url": "https://github.com/example/CrooksBar-macOS.zip"},
		},
	}
	var res_patch := AutoUpdater.evaluate_manifest(patch_manifest, "0.2.0", "0.2.0", "4.7", "windows")
	_assert(bool(res_patch["ok"]), "patch manifest should parse ok")
	_assert(bool(res_patch["has_update"]), "0.2.1 should be detected as update over 0.2.0")
	_assert(not bool(res_patch["mandatory"]), "0.2.0 meets min_required 0.2.0 -> optional")
	_assert(str(res_patch["mode"]) == "patch", "compatible engine + base should pick patch mode")
	_assert((res_patch["patch_urls"] as Array).size() == 2, "primary + fallback patch URLs preserved")

	# 3. Manifest evaluation: mandatory full update when engine_compat changes
	var full_manifest := {
		"version": "0.3.0",
		"min_required_version": "0.3.0",
		"engine_compat": "4.8",
		"notes": "大版本引擎升级",
		"patch": {
			"url": "https://play.example.com/updates/patch-0.3.0.pck",
			"min_base_version": "0.2.0",
		},
		"downloads": {
			"macos": {"url": "https://itch.io/crooks-bar"},
		},
	}
	var res_full := AutoUpdater.evaluate_manifest(full_manifest, "0.2.0", "0.2.0", "4.7", "macos")
	_assert(bool(res_full["has_update"]) and bool(res_full["mandatory"]), "0.3.0 should be mandatory")
	_assert(str(res_full["mode"]) == "full", "mismatched engine_compat must force full download mode")
	_assert(str(res_full["download_url"]) == "https://itch.io/crooks-bar", "macos download URL picked")

	# 4. Up-to-date check
	var res_same := AutoUpdater.evaluate_manifest(patch_manifest, "0.2.1", "0.2.0", "4.7", "windows")
	_assert(not bool(res_same["has_update"]) and str(res_same["mode"]) == "none", "already on 0.2.1 -> no update")

	# 5. Manifest URL builder (zero-CDN server default + fallback)
	var urls := AutoUpdater.build_manifest_urls("https://play.example.com/", ["https://r2.example.com/manifest.json"])
	_assert(urls.has("https://play.example.com/updates/manifest.json"), "includes server /updates/manifest.json")
	_assert(urls.has("https://r2.example.com/manifest.json"), "includes fallback manifest URL")

	# 6. UpdateDialog layout & bounds verification across 1280x720, 1600x900, 1920x1080
	for size in [Vector2i(1280, 720), Vector2i(1600, 900), Vector2i(1920, 1080)]:
		var vp := SubViewport.new()
		vp.size = size
		root.add_child(vp)
		var dlg := UpdateDialog.new()
		vp.add_child(dlg)
		await process_frame
		dlg.apply_check_result(res_patch)
		dlg.open_dialog(false)
		await process_frame
		await process_frame
		# Release notes must start collapsed by default!
		_assert(not dlg.is_notes_expanded(), "UpdateDialog notes must be collapsed by default")
		_assert(not dlg._notes_panel.visible, "UpdateDialog _notes_panel must be hidden by default")
		_assert(dlg._details_btn.visible, "UpdateDialog _details_btn must be visible when notes exist")
		var screen := Rect2(Vector2.ZERO, Vector2(size)).grow(2.0)
		for node in dlg.find_children("*", "Control", true, false):
			var c := node as Control
			if not c.is_visible_in_tree():
				continue
			var r := c.get_global_rect()
			if r.size.x > 0.0 and r.size.y > 0.0 and not screen.encloses(r):
				_fail("UpdateDialog[collapsed]: %s out of bounds at %s: %s" % [dlg.get_path_to(c), size, r])
		# Expanding notes must reveal panel cleanly within bounds
		dlg.set_notes_expanded(true, false)
		await process_frame
		await process_frame
		_assert(dlg.is_notes_expanded() and dlg._notes_panel.visible, "UpdateDialog notes must expand on demand")
		for node in dlg.find_children("*", "Control", true, false):
			var c := node as Control
			if not c.is_visible_in_tree():
				continue
			var r := c.get_global_rect()
			if r.size.x > 0.0 and r.size.y > 0.0 and not screen.encloses(r):
				_fail("UpdateDialog[expanded]: %s out of bounds at %s: %s" % [dlg.get_path_to(c), size, r])
		# Up-to-date state must NOT display glaring hero CTA; uses calm "知道了" + secondary "重新检查"
		dlg.apply_check_result(res_same)
		await process_frame
		_assert(not dlg._hero_primary_btn.visible and dlg._calm_primary_btn.visible, "up_to_date must use calm primary button")
		_assert(not dlg.is_notes_expanded(), "up_to_date notes start collapsed")
		for node in dlg.find_children("*", "Control", true, false):
			var c := node as Control
			if not c.is_visible_in_tree():
				continue
			var r := c.get_global_rect()
			if r.size.x > 0.0 and r.size.y > 0.0 and not screen.encloses(r):
				_fail("UpdateDialog[up_to_date]: %s out of bounds at %s: %s" % [dlg.get_path_to(c), size, r])
		dlg.apply_check_result(res_patch)
		await process_frame
		_assert(dlg._hero_primary_btn.visible and not dlg._calm_primary_btn.visible, "available_patch must display hero CTA")
		dlg.set_downloading("0.2.1", 1500000)
		dlg.set_download_progress(750000, 1500000, 0.5)
		await process_frame
		dlg.set_download_finished(true, "v0.2.1 补丁已就绪")
		await process_frame
		vp.free()

	if _failed > 0:
		printerr("AUTO_UPDATER_TESTS_FAILED=%d" % _failed)
		quit(1)
	else:
		print("AUTO_UPDATER_TESTS_OK")
		quit(0)
