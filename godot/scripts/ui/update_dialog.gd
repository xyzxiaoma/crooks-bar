class_name UpdateDialog
extends Control

## Style C Speakeasy Poker Auto-Update Modal Dialog for Crook's Bar.
## - Displays current vs latest version, mandatory/optional status, scrollable changelog,
##   live `.pck` download progress bar, one-click hot-patch install + restart, or browser
##   download link for full engine updates.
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
var _ver_pill: Label
var _badge_lbl: Label
var _notes_lbl: RichTextLabel
var _status_lbl: Label
var _progress_wrap: VBoxContainer
var _progress_bar: ProgressBar
var _progress_lbl: Label
var _primary_btn: Button
var _secondary_btn: Button

var _open := false
var _mandatory := false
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
	scrim.color = Color(0.032, 0.014, 0.018, 0.78)
	scrim.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(scrim)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)

	_panel = PanelContainer.new()
	_panel.custom_minimum_size = Vector2(540, 0)
	_panel.add_theme_stylebox_override("panel", CrooksTheme.make_poker_velvet_style(26.0, 22.0, true))
	CrooksTheme.attach_poker_frame(_panel, CrooksTheme.BRASS_GOLD)
	center.add_child(_panel)

	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", 14)
	body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.add_child(body)

	# Header Row
	var header := HBoxContainer.new()
	header.alignment = BoxContainer.ALIGNMENT_BEGIN
	header.add_theme_constant_override("separation", 12)
	header.mouse_filter = Control.MOUSE_FILTER_IGNORE
	body.add_child(header)

	_title_lbl = Label.new()
	_title_lbl.text = "酒馆版本更新"
	_title_lbl.add_theme_font_override("font", CrooksTheme.zh_bold())
	_title_lbl.add_theme_font_size_override("font_size", 24)
	_title_lbl.add_theme_color_override("font_color", CrooksTheme.BRASS_HOT)
	_title_lbl.add_theme_color_override("font_shadow_color", Color(0.04, 0.02, 0.015, 0.9))
	_title_lbl.add_theme_constant_override("shadow_offset_x", 1)
	_title_lbl.add_theme_constant_override("shadow_offset_y", 2)
	_title_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(_title_lbl)

	_badge_lbl = CrooksTheme.make_label("检查中", 12, CrooksTheme.BRASS_GOLD, false, true)
	_badge_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	header.add_child(_badge_lbl)

	_ver_pill = CrooksTheme.make_label("v%s" % AutoUpdater.get_current_version(), 13, CrooksTheme.PARCHMENT, true, true)
	_ver_pill.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	body.add_child(_ver_pill)

	var divider := CrooksTheme.ArtDecoDivider.new()
	body.add_child(divider)

	# Changelog Box
	var notes_panel := PanelContainer.new()
	var nsb := StyleBoxFlat.new()
	nsb.bg_color = Color(0.075, 0.048, 0.052, 0.92)
	nsb.border_color = Color(CrooksTheme.BRASS_DIM.r, CrooksTheme.BRASS_DIM.g, CrooksTheme.BRASS_DIM.b, 0.55)
	nsb.set_border_width_all(1)
	nsb.set_corner_radius_all(6)
	nsb.content_margin_left = 14.0
	nsb.content_margin_right = 14.0
	nsb.content_margin_top = 12.0
	nsb.content_margin_bottom = 12.0
	notes_panel.add_theme_stylebox_override("panel", nsb)
	body.add_child(notes_panel)

	_notes_lbl = RichTextLabel.new()
	_notes_lbl.custom_minimum_size = Vector2(460, 140)
	_notes_lbl.fit_content = false
	_notes_lbl.scroll_active = true
	_notes_lbl.bbcode_enabled = false
	_notes_lbl.add_theme_font_override("normal_font", CrooksTheme.zh_regular())
	_notes_lbl.add_theme_font_size_override("normal_font_size", 14)
	_notes_lbl.add_theme_color_override("default_color", CrooksTheme.PARCHMENT)
	_notes_lbl.text = "正在向酒馆服务器核对最新版本信息…"
	notes_panel.add_child(_notes_lbl)

	# Progress Bar (visible during patch download)
	_progress_wrap = VBoxContainer.new()
	_progress_wrap.add_theme_constant_override("separation", 6)
	_progress_wrap.visible = false
	body.add_child(_progress_wrap)

	_progress_bar = ProgressBar.new()
	_progress_bar.custom_minimum_size = Vector2(0, 14)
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

	_status_lbl = CrooksTheme.make_label("", 13, CrooksTheme.ASH_MUTED, false, true)
	_status_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status_lbl.visible = false
	body.add_child(_status_lbl)

	# Action Row
	var btn_row := HBoxContainer.new()
	btn_row.alignment = BoxContainer.ALIGNMENT_END
	btn_row.add_theme_constant_override("separation", 12)
	body.add_child(btn_row)

	_secondary_btn = CrooksTheme.make_ghost_button("关闭", 14, Vector2(128, 42), CrooksTheme.ASH_MUTED)
	_secondary_btn.pressed.connect(_on_secondary_pressed)
	btn_row.add_child(_secondary_btn)

	_primary_btn = CrooksTheme.make_primary_brass_cta("检查更新", Vector2(200, 44))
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


func open_dialog(animate := true) -> void:
	_open = true
	if animate and is_inside_tree():
		CrooksTheme.animate_overlay(self, true, _panel, 14.0)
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
	_badge_lbl.text = "核对中"
	_badge_lbl.add_theme_color_override("font_color", CrooksTheme.BRASS_GOLD)
	_ver_pill.text = "CURRENT v%s" % AutoUpdater.get_current_version()
	_notes_lbl.text = "正在连接更新服务器检查最新版本…"
	_progress_wrap.visible = false
	_status_lbl.visible = false
	_primary_btn.text = "正在检查…"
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
		_badge_lbl.text = "暂不可用"
		_badge_lbl.add_theme_color_override("font_color", CrooksTheme.ASH_MUTED)
		_ver_pill.text = "CURRENT v%s" % cur
		_notes_lbl.text = "暂未获取到远端更新清单。\n若当前服务器未部署更新文件，属于正常现象，不影响联机游玩。"
		_set_status(str(res.get("message", "无法连接更新源")), CrooksTheme.ASH_MUTED)
		_primary_btn.text = "重新检查"
		_primary_btn.disabled = false
		_secondary_btn.text = "关闭"
		_secondary_btn.visible = true
		return

	if not has_update:
		_state = "up_to_date"
		_badge_lbl.text = "已是最新"
		_badge_lbl.add_theme_color_override("font_color", CrooksTheme.FELT_SAFE)
		_ver_pill.text = "CURRENT v%s  |  LATEST v%s" % [cur, latest]
		var notes_cur := str(res.get("notes", "")).strip_edges()
		_notes_lbl.text = notes_cur if not notes_cur.is_empty() else "当前已是酒馆最新版本，无需更新。"
		_status_lbl.visible = false
		_primary_btn.text = "重新检查"
		_primary_btn.disabled = false
		_secondary_btn.text = "关闭"
		_secondary_btn.visible = true
		return

	var notes := str(res.get("notes", "")).strip_edges()
	if notes.is_empty():
		notes = "包含联机稳定性优化与若干体验修复。"
	var release_date := str(res.get("release_date", "")).strip_edges()
	_notes_lbl.text = ("发布日期: %s\n\n%s" % [release_date, notes]) if not release_date.is_empty() else notes
	_ver_pill.text = "v%s  ->  v%s" % [cur, latest]

	if _mandatory:
		_badge_lbl.text = "必需更新"
		_badge_lbl.add_theme_color_override("font_color", CrooksTheme.BLOOD_DANGER)
	else:
		_badge_lbl.text = "发现新版本"
		_badge_lbl.add_theme_color_override("font_color", CrooksTheme.BRASS_HOT)

	if mode == "patch":
		_state = "available_patch"
		var sz := int(res.get("patch_size_bytes", 0))
		var sz_hint := _format_size(sz) if sz > 0 else "轻量补丁"
		_set_status("支持热更新补丁（%s），下载校验后重启即可生效。" % sz_hint, CrooksTheme.BRASS_GOLD)
		_primary_btn.text = "一键更新"
		_primary_btn.disabled = false
	else:
		_state = "available_full"
		_set_status("此版本包含引擎或程序本体更新，请前往下载新版安装包。", CrooksTheme.BRASS_GOLD)
		_primary_btn.text = "前往下载新版"
		_primary_btn.disabled = str(res.get("download_url", "")).strip_edges().is_empty()

	_secondary_btn.text = "稍后再说"
	_secondary_btn.visible = not _mandatory
	_secondary_btn.disabled = false


func set_downloading(version: String, total_bytes: int) -> void:
	_state = "downloading"
	_badge_lbl.text = "下载中"
	_badge_lbl.add_theme_color_override("font_color", CrooksTheme.BRASS_HOT)
	_progress_wrap.visible = true
	_progress_bar.value = 0.0
	var total_txt := _format_size(total_bytes) if total_bytes > 0 else "计算中…"
	_progress_lbl.text = "0%%  (0 MB / %s)" % total_txt
	_set_status("正在下载 v%s 更新补丁，请勿关闭游戏…" % version, CrooksTheme.PARCHMENT)
	_primary_btn.text = "下载中…"
	_primary_btn.disabled = true
	_secondary_btn.text = "取消下载"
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
		_badge_lbl.text = "准备就绪"
		_badge_lbl.add_theme_color_override("font_color", CrooksTheme.FELT_SAFE)
		_progress_wrap.visible = true
		_progress_bar.value = 100.0
		_progress_lbl.text = "100%  SHA256 OK"
		_set_status(message, CrooksTheme.FELT_SAFE)
		_primary_btn.text = "立即重启生效"
		_primary_btn.disabled = false
		_secondary_btn.text = "稍后手动重启"
		_secondary_btn.visible = not _mandatory
		_secondary_btn.disabled = false
	else:
		_state = "available_patch"
		_badge_lbl.text = "下载中断"
		_badge_lbl.add_theme_color_override("font_color", CrooksTheme.BLOOD_DANGER)
		_progress_wrap.visible = false
		_set_status(message, CrooksTheme.BLOOD_DANGER)
		_primary_btn.text = "重试更新"
		_primary_btn.disabled = false
		_secondary_btn.text = "关闭"
		_secondary_btn.visible = not _mandatory
		_secondary_btn.disabled = false


func _set_status(text: String, color: Color) -> void:
	_status_lbl.text = text
	_status_lbl.add_theme_color_override("font_color", color)
	_status_lbl.visible = not text.is_empty()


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
