class_name UpdateDialog
extends Control

## Minimal Style C Speakeasy Update Prompt for Crook's Bar.
## - By default shows ONLY whether an update is available + version & primary CTA.
## - Release notes are collapsed by default behind a subtle "展开更新内容 / 收起更新内容" toggle.
## - Zero emojis, strict Victorian Speakeasy × Noir Casino palette, smooth Tween transitions.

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
var _primary_btn: Button
var _secondary_btn: Button

var _open := false
var _mandatory := false
var _notes_expanded := false
var _has_notes := false
var _notes_tw: Tween = null
var _state := "idle"  # "checking" | "up_to_date" | "available_patch" | "available_full" | "downloading" | "ready_restart" | "error"


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	theme = CrooksTheme.get_theme()
	_build_ui()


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
	_panel.custom_minimum_size = Vector2(440, 0)
	_panel.add_theme_stylebox_override("panel", CrooksTheme.make_poker_velvet_style(24.0, 20.0, true))
	CrooksTheme.attach_poker_frame(_panel, CrooksTheme.BRASS_GOLD)
	center.add_child(_panel)

	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", 12)
	body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.add_child(body)

	# Compact Header Row
	var header := HBoxContainer.new()
	header.alignment = BoxContainer.ALIGNMENT_BEGIN
	header.add_theme_constant_override("separation", 10)
	header.mouse_filter = Control.MOUSE_FILTER_IGNORE
	body.add_child(header)

	_title_lbl = Label.new()
	_title_lbl.text = "版本更新"
	_title_lbl.add_theme_font_override("font", CrooksTheme.zh_bold())
	_title_lbl.add_theme_font_size_override("font_size", 22)
	_title_lbl.add_theme_color_override("font_color", CrooksTheme.BRASS_HOT)
	_title_lbl.add_theme_color_override("font_shadow_color", Color(0.04, 0.02, 0.015, 0.9))
	_title_lbl.add_theme_constant_override("shadow_offset_x", 1)
	_title_lbl.add_theme_constant_override("shadow_offset_y", 2)
	_title_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(_title_lbl)

	_badge_lbl = CrooksTheme.make_label("核对中", 12, CrooksTheme.BRASS_GOLD, false, true)
	_badge_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	header.add_child(_badge_lbl)

	# Single-line Summary
	_summary_lbl = CrooksTheme.make_label("正在检查更新…", 14, CrooksTheme.PARCHMENT, false, true)
	_summary_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_child(_summary_lbl)

	# Collapsible Changelog Toggle (hidden when no notes, collapsed by default!)
	_details_btn = CrooksTheme.make_ghost_button("展开更新内容", 12, Vector2(124, 28), CrooksTheme.ASH_MUTED)
	_details_btn.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_details_btn.visible = false
	_details_btn.pressed.connect(func() -> void:
		ui_sfx.emit("click")
		set_notes_expanded(not _notes_expanded, true)
	)
	body.add_child(_details_btn)

	# Collapsible Changelog Box (hidden by default)
	_notes_panel = PanelContainer.new()
	_notes_panel.visible = false
	var nsb := StyleBoxFlat.new()
	nsb.bg_color = Color(0.075, 0.048, 0.052, 0.92)
	nsb.border_color = Color(CrooksTheme.BRASS_DIM.r, CrooksTheme.BRASS_DIM.g, CrooksTheme.BRASS_DIM.b, 0.50)
	nsb.set_border_width_all(1)
	nsb.set_corner_radius_all(6)
	nsb.content_margin_left = 12.0
	nsb.content_margin_right = 12.0
	nsb.content_margin_top = 10.0
	nsb.content_margin_bottom = 10.0
	_notes_panel.add_theme_stylebox_override("panel", nsb)
	body.add_child(_notes_panel)

	_notes_lbl = RichTextLabel.new()
	_notes_lbl.custom_minimum_size = Vector2(368, 110)
	_notes_lbl.fit_content = false
	_notes_lbl.scroll_active = true
	_notes_lbl.bbcode_enabled = false
	_notes_lbl.add_theme_font_override("normal_font", CrooksTheme.zh_regular())
	_notes_lbl.add_theme_font_size_override("normal_font_size", 13)
	_notes_lbl.add_theme_color_override("default_color", CrooksTheme.PARCHMENT)
	_notes_panel.add_child(_notes_lbl)

	# Progress Bar (visible only during/after download)
	_progress_wrap = VBoxContainer.new()
	_progress_wrap.add_theme_constant_override("separation", 4)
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

	# Action Row
	var btn_row := HBoxContainer.new()
	btn_row.alignment = BoxContainer.ALIGNMENT_END
	btn_row.add_theme_constant_override("separation", 10)
	body.add_child(btn_row)

	_secondary_btn = CrooksTheme.make_ghost_button("关闭", 14, Vector2(108, 40), CrooksTheme.ASH_MUTED)
	_secondary_btn.pressed.connect(_on_secondary_pressed)
	btn_row.add_child(_secondary_btn)

	_primary_btn = CrooksTheme.make_primary_brass_cta("检查更新", Vector2(168, 42))
	_primary_btn.pressed.connect(_on_primary_pressed)
	btn_row.add_child(_primary_btn)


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
	_details_btn.text = "收起更新内容" if next else "展开更新内容"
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
		_primary_btn.grab_focus()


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
	_set_badge("核对中", CrooksTheme.BRASS_GOLD)
	_set_summary("正在检查更新 (v%s)…" % AutoUpdater.get_current_version(), CrooksTheme.PARCHMENT)
	_set_notes("")
	_progress_wrap.visible = false
	_primary_btn.text = "检查中…"
	_primary_btn.disabled = true
	_secondary_btn.text = "关闭"
	_secondary_btn.visible = true
	_secondary_btn.disabled = false


func apply_check_result(res: Dictionary) -> void:
	var cur := str(res.get("current_version", AutoUpdater.get_current_version()))
	var latest := str(res.get("latest_version", cur))
	var ok := bool(res.get("ok", false))
	var has_update := bool(res.get("has_update", false))
	var mode := str(res.get("mode", "none"))
	_mandatory = bool(res.get("mandatory", false))
	_progress_wrap.visible = false

	if not ok:
		_state = "error"
		_set_badge("连接失败", CrooksTheme.ASH_MUTED)
		_set_summary("暂时无法检查更新，不影响正常游玩。", CrooksTheme.ASH_MUTED)
		_set_notes("")
		_primary_btn.text = "重新检查"
		_primary_btn.disabled = false
		_secondary_btn.text = "关闭"
		_secondary_btn.visible = true
		return

	var notes := str(res.get("notes", "")).strip_edges()
	var release_date := str(res.get("release_date", "")).strip_edges()
	var full_notes := ""
	if not notes.is_empty():
		full_notes = ("发布日期: %s\n\n%s" % [release_date, notes]) if not release_date.is_empty() else notes

	if not has_update:
		_state = "up_to_date"
		_set_badge("已是最新", CrooksTheme.FELT_SAFE)
		_set_summary("当前已是最新版本 v%s。" % cur, CrooksTheme.PARCHMENT)
		_set_notes(full_notes)
		_primary_btn.text = "重新检查"
		_primary_btn.disabled = false
		_secondary_btn.text = "关闭"
		_secondary_btn.visible = true
		return

	if _mandatory:
		_set_badge("必需更新", CrooksTheme.BLOOD_DANGER)
	else:
		_set_badge("发现新版", CrooksTheme.BRASS_HOT)

	if mode == "patch":
		_state = "available_patch"
		var sz := int(res.get("patch_size_bytes", 0))
		var sz_hint := ("（%s）" % _format_size(sz)) if sz > 0 else ""
		_set_summary("发现新版本 v%s%s，是否立即更新？" % [latest, sz_hint], CrooksTheme.PARCHMENT)
		_primary_btn.text = "立即更新"
		_primary_btn.disabled = false
	else:
		_state = "available_full"
		_set_summary("发现新版本 v%s，需前往下载新版安装包。" % latest, CrooksTheme.PARCHMENT)
		_primary_btn.text = "前往下载"
		_primary_btn.disabled = str(res.get("download_url", "")).strip_edges().is_empty()

	# Keep release notes collapsed by default; player clicks to expand!
	_set_notes(full_notes)

	_secondary_btn.text = "稍后再说"
	_secondary_btn.visible = not _mandatory
	_secondary_btn.disabled = false


func set_downloading(version: String, total_bytes: int) -> void:
	_state = "downloading"
	_set_badge("下载中", CrooksTheme.BRASS_HOT)
	_set_summary("正在下载 v%s 更新…" % version, CrooksTheme.PARCHMENT)
	_progress_wrap.visible = true
	_progress_bar.value = 0.0
	var total_txt := _format_size(total_bytes) if total_bytes > 0 else "计算中…"
	_progress_lbl.text = "0%%  (0 MB / %s)" % total_txt
	_primary_btn.text = "下载中…"
	_primary_btn.disabled = true
	_secondary_btn.text = "取消"
	_secondary_btn.visible = true
	_secondary_btn.disabled = false


func set_download_progress(downloaded: int, total: int, ratio: float) -> void:
	if _state != "downloading":
		return
	var pct := clampf(ratio * 100.0, 0.0, 100.0)
	_progress_bar.value = pct
	if total > 0:
		_progress_lbl.text = "%d%%  (%s / %s)" % [int(roundf(pct)), _format_size(downloaded), _format_size(total)]
	else:
		_progress_lbl.text = "已下载 %s" % _format_size(downloaded)


func set_download_finished(ok: bool, message: String) -> void:
	if ok:
		_state = "ready_restart"
		_set_badge("更新就绪", CrooksTheme.FELT_SAFE)
		_set_summary("更新已完成，重启游戏即可生效。", CrooksTheme.FELT_SAFE)
		_progress_wrap.visible = true
		_progress_bar.value = 100.0
		_progress_lbl.text = "100%"
		_primary_btn.text = "立即重启"
		_primary_btn.disabled = false
		_secondary_btn.text = "稍后重启"
		_secondary_btn.visible = not _mandatory
		_secondary_btn.disabled = false
	else:
		_state = "available_patch"
		_set_badge("下载中断", CrooksTheme.BLOOD_DANGER)
		_set_summary(message if not message.is_empty() else "下载中断，请重试。", CrooksTheme.BLOOD_DANGER)
		_progress_wrap.visible = false
		_primary_btn.text = "重试更新"
		_primary_btn.disabled = false
		_secondary_btn.text = "关闭"
		_secondary_btn.visible = not _mandatory
		_secondary_btn.disabled = false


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
	ui_sfx.emit("confirm")
	match _state:
		"available_patch":
			start_patch_requested.emit()
		"available_full":
			open_download_requested.emit()
		"ready_restart":
			restart_requested.emit()
		_:
			check_again_requested.emit()


func _on_secondary_pressed() -> void:
	ui_sfx.emit("back")
	if _state == "downloading":
		cancel_download_requested.emit()
	else:
		close_dialog()


static func _format_size(bytes: int) -> String:
	if bytes <= 0:
		return "0 KB"
	if bytes < 1024 * 1024:
		return "%.0f KB" % maxf(1.0, float(bytes) / 1024.0)
	return "%.2f MB" % (float(bytes) / (1024.0 * 1024.0))
