class_name UpdateDialog
extends Control

## Minimal Style C Speakeasy Update Prompt for Crook's Bar.
## - Clean single-row summary with inline frameless "查看日志 / 收起日志" text link (collapsed by default).
## - Balanced visual hierarchy: crimson-gold Hero CTA ONLY for active update actions
##   ("立即更新" / "前往下载" / "立即重启"); calm brass-trimmed "知道了" when already up to date.
## - Generous padding so button glow never touches corner rivets; zero emojis.

signal check_again_requested
signal start_patch_requested
signal cancel_download_requested
signal open_download_requested
signal restart_requested
signal closed
signal ui_sfx(key: String)

var _panel: PanelContainer
var _title_lbl: Label
var _badge_lbl: Label
var _summary_lbl: Label
var _details_btn: Button
var _notes_panel: PanelContainer
var _notes_lbl: RichTextLabel
var _progress_wrap: VBoxContainer
var _progress_bar: ProgressBar
var _progress_lbl: Label
var _secondary_btn: Button
var _calm_primary_btn: Button
var _hero_primary_btn: Button

var _open := false
var _mandatory := false
var _notes_expanded := false
var _has_notes := false
var _notes_tw: Tween = null
var _state := "idle"  # "checking" | "up_to_date" | "available_patch" | "available_full" | "downloading" | "ready_restart" | "error"
var _last_check_res: Dictionary = {}


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	theme = CrooksTheme.get_theme()
	_build_ui()
	L10n.on_change(Callable(self, "refresh_locale"))


func _build_ui() -> void:
	var scrim := ColorRect.new()
	scrim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	scrim.color = Color(0.032, 0.014, 0.018, 0.76)
	scrim.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(scrim)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)

	_panel = PanelContainer.new()
	_panel.custom_minimum_size = Vector2(468, 0)
	_panel.add_theme_stylebox_override("panel", CrooksTheme.make_poker_velvet_style(28.0, 24.0, true))
	CrooksTheme.attach_poker_frame(_panel, CrooksTheme.BRASS_GOLD)
	center.add_child(_panel)

	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", 14)
	body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.add_child(body)

	# 1. Header Row
	var header := HBoxContainer.new()
	header.alignment = BoxContainer.ALIGNMENT_BEGIN
	header.add_theme_constant_override("separation", 10)
	header.mouse_filter = Control.MOUSE_FILTER_IGNORE
	body.add_child(header)

	_title_lbl = Label.new()
	_title_lbl.text = L10n.pick("版本更新", "Updates")
	_title_lbl.add_theme_font_override("font", CrooksTheme.zh_bold())
	_title_lbl.add_theme_font_size_override("font_size", 22)
	_title_lbl.add_theme_color_override("font_color", CrooksTheme.BRASS_HOT)
	_title_lbl.add_theme_color_override("font_shadow_color", Color(0.04, 0.02, 0.015, 0.9))
	_title_lbl.add_theme_constant_override("shadow_offset_x", 1)
	_title_lbl.add_theme_constant_override("shadow_offset_y", 2)
	_title_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(_title_lbl)

	_badge_lbl = CrooksTheme.make_label(L10n.pick("核对中", "Checking"), 13, CrooksTheme.BRASS_GOLD, false, true)
	_badge_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	header.add_child(_badge_lbl)

	# Subtle Art-Deco brass divider between title and body
	var divider := CrooksTheme.ArtDecoDivider.new()
	body.add_child(divider)

	# 2. Inline Summary + Frameless Collapsible Log Link Row
	var summary_row := HBoxContainer.new()
	summary_row.alignment = BoxContainer.ALIGNMENT_BEGIN
	summary_row.add_theme_constant_override("separation", 12)
	summary_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	body.add_child(summary_row)

	_summary_lbl = CrooksTheme.make_label(L10n.pick("正在检查更新…", "Checking for updates…"), 14, CrooksTheme.PARCHMENT, false, true)
	_summary_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_summary_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_summary_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	summary_row.add_child(_summary_lbl)

	_details_btn = _make_inline_link_button(L10n.pick("查看日志", "Changelog"))
	_details_btn.size_flags_horizontal = Control.SIZE_SHRINK_END
	_details_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_details_btn.visible = false
	_details_btn.pressed.connect(func() -> void:
		ui_sfx.emit("click")
		set_notes_expanded(not _notes_expanded, true)
	)
	summary_row.add_child(_details_btn)

	# 3. Collapsible Changelog Box (hidden by default)
	_notes_panel = PanelContainer.new()
	_notes_panel.visible = false
	var nsb := StyleBoxFlat.new()
	nsb.bg_color = Color(0.075, 0.048, 0.052, 0.92)
	nsb.border_color = Color(CrooksTheme.BRASS_DIM.r, CrooksTheme.BRASS_DIM.g, CrooksTheme.BRASS_DIM.b, 0.48)
	nsb.set_border_width_all(1)
	nsb.set_corner_radius_all(6)
	nsb.content_margin_left = 14.0
	nsb.content_margin_right = 14.0
	nsb.content_margin_top = 10.0
	nsb.content_margin_bottom = 10.0
	_notes_panel.add_theme_stylebox_override("panel", nsb)
	body.add_child(_notes_panel)

	_notes_lbl = RichTextLabel.new()
	_notes_lbl.custom_minimum_size = Vector2(380, 108)
	_notes_lbl.fit_content = false
	_notes_lbl.scroll_active = true
	_notes_lbl.bbcode_enabled = false
	_notes_lbl.add_theme_font_override("normal_font", CrooksTheme.zh_regular())
	_notes_lbl.add_theme_font_size_override("normal_font_size", 13)
	_notes_lbl.add_theme_color_override("default_color", CrooksTheme.PARCHMENT)
	_notes_panel.add_child(_notes_lbl)

	# 4. Progress Bar (visible only during/after download)
	_progress_wrap = VBoxContainer.new()
	_progress_wrap.add_theme_constant_override("separation", 5)
	_progress_wrap.visible = false
	body.add_child(_progress_wrap)

	_progress_bar = ProgressBar.new()
	_progress_bar.custom_minimum_size = Vector2(0, 10)
	_progress_bar.min_value = 0.0
	_progress_bar.max_value = 100.0
	_progress_bar.value = 0.0
	_progress_bar.show_percentage = false
	var bg_sb := StyleBoxFlat.new()
	bg_sb.bg_color = Color(0.08, 0.055, 0.06, 0.96)
	bg_sb.border_color = CrooksTheme.BRASS_DIM
	bg_sb.set_border_width_all(1)
	bg_sb.set_corner_radius_all(4)
	var fill_sb := StyleBoxFlat.new()
	fill_sb.bg_color = CrooksTheme.BRASS_GOLD
	fill_sb.set_corner_radius_all(3)
	_progress_bar.add_theme_stylebox_override("background", bg_sb)
	_progress_bar.add_theme_stylebox_override("fill", fill_sb)
	_progress_wrap.add_child(_progress_bar)

	_progress_lbl = CrooksTheme.make_label("0%", 12, CrooksTheme.ASH_MUTED, true, true)
	_progress_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_progress_wrap.add_child(_progress_lbl)

	# Breathing spacer above footer actions
	var footer_gap := Control.new()
	footer_gap.custom_minimum_size = Vector2(1, 6)
	footer_gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	body.add_child(footer_gap)

	# 5. Balanced Action Row
	var btn_row := HBoxContainer.new()
	btn_row.alignment = BoxContainer.ALIGNMENT_END
	btn_row.add_theme_constant_override("separation", 12)
	btn_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	body.add_child(btn_row)

	_secondary_btn = CrooksTheme.make_ghost_button(L10n.pick("重新检查", "Recheck"), 14, Vector2(120, 40), CrooksTheme.ASH_MUTED)
	_secondary_btn.pressed.connect(_on_secondary_pressed)
	btn_row.add_child(_secondary_btn)

	_calm_primary_btn = CrooksTheme.make_ghost_button(L10n.pick("知道了", "Got It"), 14, Vector2(124, 40), CrooksTheme.BRASS_GOLD)
	_calm_primary_btn.pressed.connect(_on_primary_pressed)
	btn_row.add_child(_calm_primary_btn)

	_hero_primary_btn = CrooksTheme.make_primary_brass_cta(L10n.pick("立即更新", "Update Now"), Vector2(168, 42))
	_hero_primary_btn.visible = false
	_hero_primary_btn.pressed.connect(_on_primary_pressed)
	btn_row.add_child(_hero_primary_btn)


func _make_inline_link_button(label_text: String) -> Button:
	var b := Button.new()
	b.text = label_text
	b.flat = true
	b.focus_mode = Control.FOCUS_ALL
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var empty := StyleBoxEmpty.new()
	empty.content_margin_left = 4.0
	empty.content_margin_right = 4.0
	empty.content_margin_top = 2.0
	empty.content_margin_bottom = 2.0
	for st in ["normal", "hover", "focus", "pressed", "disabled"]:
		b.add_theme_stylebox_override(st, empty)
	b.add_theme_font_override("font", CrooksTheme.zh_regular())
	b.add_theme_font_size_override("font_size", 13)
	b.add_theme_color_override("font_color", CrooksTheme.BRASS_GOLD)
	b.add_theme_color_override("font_hover_color", CrooksTheme.BRASS_HOT)
	b.add_theme_color_override("font_pressed_color", CrooksTheme.BRASS_HOT)
	b.add_theme_color_override("font_focus_color", CrooksTheme.BRASS_HOT)
	return b


func _set_primary_button(label_text: String, use_hero: bool, is_disabled := false) -> void:
	_hero_primary_btn.visible = use_hero
	_calm_primary_btn.visible = not use_hero
	if use_hero:
		_hero_primary_btn.text = label_text
		_hero_primary_btn.disabled = is_disabled
	else:
		_calm_primary_btn.text = label_text
		_calm_primary_btn.disabled = is_disabled


func _active_primary_button() -> Button:
	return _hero_primary_btn if _hero_primary_btn.visible else _calm_primary_btn


func _unhandled_input(event: InputEvent) -> void:
	if not _open or not visible:
		return
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE:
		if not _mandatory and _state != "downloading":
			get_viewport().set_input_as_handled()
			ui_sfx.emit("back")
			close_dialog()


func is_open() -> bool:
	return _open


func is_notes_expanded() -> bool:
	return _notes_expanded


func set_notes_expanded(expanded: bool, animate := true) -> void:
	var next := expanded and _has_notes
	_notes_expanded = next
	_details_btn.text = L10n.pick("收起日志", "Hide Log") if next else L10n.pick("查看日志", "Changelog")
	if _notes_tw != null and _notes_tw.is_valid():
		_notes_tw.kill()
	if next:
		_notes_panel.visible = true
		if animate and is_inside_tree():
			_notes_panel.modulate.a = 0.0
			_notes_tw = _notes_panel.create_tween()
			_notes_tw.tween_property(_notes_panel, "modulate:a", 1.0, 0.16).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		else:
			_notes_panel.modulate.a = 1.0
	else:
		_notes_panel.visible = false
		_notes_panel.modulate.a = 1.0


func open_dialog(animate := true) -> void:
	_open = true
	if animate and is_inside_tree():
		CrooksTheme.animate_overlay(self, true, _panel, 12.0)
	else:
		visible = true
		modulate.a = 1.0
	if is_inside_tree():
		_active_primary_button().grab_focus()


func close_dialog(animate := true) -> void:
	if not _open:
		return
	_open = false
	if animate and is_inside_tree():
		CrooksTheme.animate_overlay(self, false, _panel, 10.0)
	else:
		visible = false
	closed.emit()


func set_checking() -> void:
	_state = "checking"
	_mandatory = false
	_set_badge(L10n.pick("核对中", "Checking"), CrooksTheme.BRASS_GOLD)
	_set_summary(L10n.pick("正在检查更新 (v%s)…", "Checking for updates (v%s)…", [AutoUpdater.get_current_version()]), CrooksTheme.PARCHMENT)
	_set_notes("")
	_progress_wrap.visible = false
	_secondary_btn.visible = false
	_set_primary_button(L10n.t("common.close"), false, false)


func apply_check_result(res: Dictionary) -> void:
	_last_check_res = res.duplicate(true)
	var cur := str(res.get("current_version", AutoUpdater.get_current_version()))
	var latest := str(res.get("latest_version", cur))
	var ok := bool(res.get("ok", false))
	var has_update := bool(res.get("has_update", false))
	var mode := str(res.get("mode", "none"))
	_mandatory = bool(res.get("mandatory", false))
	_progress_wrap.visible = false

	if not ok:
		_state = "error"
		_set_badge(L10n.pick("连接失败", "Offline"), CrooksTheme.ASH_MUTED)
		_set_summary(L10n.pick("暂时无法检查更新，不影响正常游玩。", "Could not check for updates right now. You can still play."), CrooksTheme.ASH_MUTED)
		_set_notes("")
		_secondary_btn.text = L10n.t("common.close")
		_secondary_btn.visible = true
		_secondary_btn.disabled = false
		_set_primary_button(L10n.pick("重新检查", "Retry"), false, false)
		return

	var notes := str(res.get("notes", "")).strip_edges()
	var release_date := str(res.get("release_date", "")).strip_edges()
	var full_notes := ""
	if not notes.is_empty():
		full_notes = (L10n.pick("发布日期: %s\n\n%s", "Released: %s\n\n%s", [release_date, notes])) if not release_date.is_empty() else notes

	if not has_update:
		_state = "up_to_date"
		_set_badge(L10n.pick("已是最新", "Up to Date"), CrooksTheme.FELT_SAFE)
		_set_summary(L10n.pick("当前已是最新版本 v%s", "You are on the latest version v%s", [cur]), CrooksTheme.PARCHMENT)
		_set_notes(full_notes)
		_secondary_btn.text = L10n.pick("重新检查", "Recheck")
		_secondary_btn.visible = true
		_secondary_btn.disabled = false
		_set_primary_button(L10n.pick("知道了", "Got It"), false, false)
		return

	if _mandatory:
		_set_badge(L10n.pick("必需更新", "Required"), CrooksTheme.BLOOD_DANGER)
	else:
		_set_badge(L10n.pick("发现新版", "New Version"), CrooksTheme.BRASS_HOT)

	if mode == "patch":
		_state = "available_patch"
		var sz := int(res.get("patch_size_bytes", 0))
		var sz_hint := (L10n.pick("（%s）", " (%s)", [_format_size(sz)])) if sz > 0 else ""
		_set_summary(L10n.pick("发现新版本 v%s%s", "New version v%s%s available", [latest, sz_hint]), CrooksTheme.PARCHMENT)
		_set_primary_button(L10n.pick("立即更新", "Update Now"), true, false)
	else:
		_state = "available_full"
		_set_summary(L10n.pick("发现新版本 v%s，需下载新版安装包", "New version v%s requires a full installer download", [latest]), CrooksTheme.PARCHMENT)
		var no_url := str(res.get("download_url", "")).strip_edges().is_empty()
		_set_primary_button(L10n.pick("前往下载", "Download"), true, no_url)

	# Keep release notes collapsed by default; player clicks Changelog to expand!
	_set_notes(full_notes)

	_secondary_btn.text = L10n.pick("稍后再说", "Later")
	_secondary_btn.visible = not _mandatory
	_secondary_btn.disabled = false


func set_downloading(version: String, total_bytes: int) -> void:
	_state = "downloading"
	_set_badge(L10n.pick("下载中", "Downloading"), CrooksTheme.BRASS_HOT)
	_set_summary(L10n.pick("正在下载 v%s 更新…", "Downloading v%s update…", [version]), CrooksTheme.PARCHMENT)
	_progress_wrap.visible = true
	_progress_bar.value = 0.0
	var total_txt := _format_size(total_bytes) if total_bytes > 0 else L10n.pick("计算中…", "Calculating…")
	_progress_lbl.text = "0%%  (0 MB / %s)" % total_txt
	_secondary_btn.text = L10n.t("common.cancel")
	_secondary_btn.visible = true
	_secondary_btn.disabled = false
	_set_primary_button(L10n.pick("下载中…", "Downloading…"), true, true)


func set_download_progress(downloaded: int, total: int, ratio: float) -> void:
	if _state != "downloading":
		return
	var pct := clampf(ratio * 100.0, 0.0, 100.0)
	_progress_bar.value = pct
	if total > 0:
		_progress_lbl.text = "%d%%  (%s / %s)" % [int(roundf(pct)), _format_size(downloaded), _format_size(total)]
	else:
		_progress_lbl.text = L10n.pick("已下载 %s", "Downloaded %s", [_format_size(downloaded)])


func set_download_finished(ok: bool, message: String) -> void:
	if ok:
		_state = "ready_restart"
		_set_badge(L10n.pick("更新就绪", "Ready"), CrooksTheme.FELT_SAFE)
		_set_summary(L10n.pick("更新已就绪，重启游戏即可生效", "Update ready! Restart to apply."), CrooksTheme.FELT_SAFE)
		_progress_wrap.visible = true
		_progress_bar.value = 100.0
		_progress_lbl.text = "100%"
		_secondary_btn.text = L10n.pick("稍后重启", "Restart Later")
		_secondary_btn.visible = not _mandatory
		_secondary_btn.disabled = false
		_set_primary_button(L10n.pick("立即重启", "Restart Now"), true, false)
	else:
		_state = "available_patch"
		_set_badge(L10n.pick("下载中断", "Failed"), CrooksTheme.BLOOD_DANGER)
		_set_summary(message if not message.is_empty() else L10n.pick("下载中断，请重试", "Download interrupted. Please retry."), CrooksTheme.BLOOD_DANGER)
		_progress_wrap.visible = false
		_secondary_btn.text = L10n.t("common.close")
		_secondary_btn.visible = not _mandatory
		_secondary_btn.disabled = false
		_set_primary_button(L10n.pick("重试更新", "Retry Update"), true, false)


func _set_badge(text: String, color: Color) -> void:
	_badge_lbl.text = text
	_badge_lbl.add_theme_color_override("font_color", color)


func _set_summary(text: String, color: Color) -> void:
	_summary_lbl.text = text
	_summary_lbl.add_theme_color_override("font_color", color)


func _set_notes(text: String) -> void:
	var clean := text.strip_edges()
	_has_notes = not clean.is_empty()
	_notes_lbl.text = clean
	_details_btn.visible = _has_notes
	set_notes_expanded(false, false)


func _on_primary_pressed() -> void:
	match _state:
		"available_patch":
			ui_sfx.emit("confirm")
			start_patch_requested.emit()
		"available_full":
			ui_sfx.emit("confirm")
			open_download_requested.emit()
		"ready_restart":
			ui_sfx.emit("confirm")
			restart_requested.emit()
		"error":
			ui_sfx.emit("click")
			check_again_requested.emit()
		_:
			# "up_to_date" or "checking": primary calm button closes dialog cleanly
			ui_sfx.emit("back")
			close_dialog()


func _on_secondary_pressed() -> void:
	match _state:
		"up_to_date":
			ui_sfx.emit("click")
			check_again_requested.emit()
		"downloading":
			ui_sfx.emit("back")
			cancel_download_requested.emit()
		_:
			ui_sfx.emit("back")
			close_dialog()


static func _format_size(bytes: int) -> String:
	if bytes <= 0:
		return "0 KB"
	if bytes < 1024 * 1024:
		return "%.0f KB" % maxf(1.0, float(bytes) / 1024.0)
	return "%.2f MB" % (float(bytes) / (1024.0 * 1024.0))


func refresh_locale() -> void:
	if _title_lbl != null:
		_title_lbl.text = L10n.pick("版本更新", "Updates")
	if _details_btn != null:
		_details_btn.text = L10n.pick("收起日志", "Hide Log") if _notes_expanded else L10n.pick("查看日志", "Changelog")
	if _state == "checking":
		set_checking()
	elif not _last_check_res.is_empty() and (_state == "up_to_date" or _state == "available_patch" or _state == "available_full" or _state == "error"):
		apply_check_result(_last_check_res)
