class_name SettingsOverlay
extends Control

## Style C (Stylized Dark-Comedy Speakeasy Poker) PC Settings Overlay (`设置`) for Crook's Bar.
## Centered ~720px riveted poker card (`make_poker_velvet_style` + `attach_poker_frame`) usable from both
## TitleScreen and PauseOverlay. Exchanges plain Dictionaries strictly matching the 11-key settings contract.
##
## Tabs (keys preserved: "audio" | "display" | "controls"):
##   1. 音频与语音 (Master / SFX / Voice sliders, SFX toggle, Mic device, Voice mode, VAD slider + 18-seg live RMS meter)
##   2. 显示与画面 (Window mode segmented, V-Sync toggle)
##   3. 操作与社交 (Mouse look sensitivity 0.3x-2.5x, Streamer mode toggle)

signal settings_changed(cfg: Dictionary)
signal closed()
signal ui_sfx(key: String)

const DEFAULT_CFG := {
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

const VAD_MIN := 0.005
const VAD_MAX := 0.150
const SENS_MIN := 0.30
const SENS_MAX := 2.50
const INK_OUTLINE := Color(0.055, 0.028, 0.022, 0.98)
const CRIMSON_BADGE := Color(0.68, 0.14, 0.18, 1.0)

## 18-segment real-time RMS voice level meter with visual VAD threshold marker
class _SettingsMicMeter extends Control:
	var rms := 0.0:
		set(v):
			rms = clampf(v, 0.0, 1.0)
			queue_redraw()
	var threshold := 0.045:
		set(v):
			threshold = clampf(v, 0.0, 0.30)
			queue_redraw()
	var muted := false:
		set(v):
			muted = v
			queue_redraw()
	var show_threshold := true:
		set(v):
			show_threshold = v
			queue_redraw()

	func _init() -> void:
		custom_minimum_size = Vector2(260, 20)
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		size_flags_vertical = Control.SIZE_SHRINK_CENTER
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var segs := 18
		var gap := 3.0
		var seg_w := (size.x - gap * float(segs - 1)) / float(segs)
		var norm_level := clampf(sqrt(rms * 3.8), 0.0, 1.0)
		var lit := 0 if muted else int(round(norm_level * float(segs)))
		for i in range(segs):
			var x := float(i) * (seg_w + gap)
			var rect := Rect2(Vector2(x, 3.0), Vector2(seg_w, size.y - 6.0))
			if i < lit:
				var col := CrooksTheme.FELT_SAFE
				if i >= 14:
					col = CrooksTheme.BLOOD_DANGER
				elif i >= 10:
					col = CrooksTheme.BRASS_HOT
				draw_rect(rect, col, true)
			else:
				draw_rect(rect, Color(0.055, 0.038, 0.042, 0.92), true)
				draw_rect(rect, Color(CrooksTheme.BRASS_DIM.r, CrooksTheme.BRASS_DIM.g, CrooksTheme.BRASS_DIM.b, 0.28), false, 1.0)

		if show_threshold and not muted:
			var thr_norm := clampf(sqrt(threshold * 3.8), 0.04, 0.96)
			var tx := thr_norm * size.x
			draw_line(Vector2(tx, 0.0), Vector2(tx, size.y), CrooksTheme.BRASS_HOT, 2.2, true)

var _panel: PanelContainer
var _tab_btns: Dictionary = {}    # key -> Button
var _tab_pages: Dictionary = {}   # key -> Control
var _active_tab := "audio"
var _tab_tw: Tween = null

# Audio & Voice widgets
var _master_slider: HSlider
var _master_val_lbl: Label
var _sfx_slider: HSlider
var _sfx_val_lbl: Label
var _sfx_toggle_btn: Button
var _voice_slider: HSlider
var _voice_val_lbl: Label
var _mic_device_opt: OptionButton
var _voice_mode_btns: Dictionary = {}  # "ptt"|"vad"|"muted" -> Button
var _vad_row: Control
var _vad_slider: HSlider
var _vad_val_lbl: Label
var _mic_meter: _SettingsMicMeter
var _mic_state_lbl: Label

# Display & Language widgets
var _title_lbl: Label
var _lang_btns: Dictionary = {}        # "zh"|"en" -> Button
var _window_mode_btns: Dictionary = {} # "windowed"|"borderless"|"fullscreen" -> Button
var _vsync_on_btn: Button
var _vsync_off_btn: Button
var _i18n_refs: Dictionary = {}        # key -> Label / Control for live locale refresh

# Controls & Social widgets
var _sens_slider: HSlider
var _sens_val_lbl: Label
var _streamer_on_btn: Button
var _streamer_off_btn: Button

# Footer
var _reset_btn: Button
var _close_btn: Button

# State
var _cfg: Dictionary = DEFAULT_CFG.duplicate(true)
var _device_values: Array[String] = [""]
var _open := false
var _suppress_emit := false

var _grabber_normal_tex: Texture2D = null
var _grabber_hot_tex: Texture2D = null

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	theme = CrooksTheme.get_theme()
	_build_ui()
	L10n.on_change(Callable(self, "refresh_locale"))

func _make_comic_title(text: String, font_size: int, col: Color = CrooksTheme.BRASS_HOT, outline_px := 4) -> Label:
	var l := Label.new()
	l.text = text
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.add_theme_font_override("font", CrooksTheme.zh_black())
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", col)
	l.add_theme_color_override("font_outline_color", INK_OUTLINE)
	l.add_theme_constant_override("outline_size", outline_px)
	l.add_theme_color_override("font_shadow_color", Color(0.03, 0.015, 0.012, 0.96))
	l.add_theme_constant_override("shadow_offset_x", 2)
	l.add_theme_constant_override("shadow_offset_y", 3)
	return l

func _get_grabber_tex(hot: bool) -> Texture2D:
	if hot and _grabber_hot_tex != null:
		return _grabber_hot_tex
	if not hot and _grabber_normal_tex != null:
		return _grabber_normal_tex
	var sz := 18
	var img := Image.create(sz, sz, false, Image.FORMAT_RGBA8)
	var center := Vector2(sz * 0.5 - 0.5, sz * 0.5 - 0.5)
	var fill_col := CrooksTheme.BRASS_HOT if hot else CrooksTheme.BRASS_GOLD
	var rim_col := Color(0.055, 0.028, 0.025, 1.0)
	for y in range(sz):
		for x in range(sz):
			var d := Vector2(x, y).distance_to(center)
			if d <= 5.8:
				img.set_pixel(x, y, fill_col)
			elif d <= 7.8:
				img.set_pixel(x, y, rim_col)
			elif d <= 8.6 and hot:
				img.set_pixel(x, y, Color(CrooksTheme.BRASS_HOT.r, CrooksTheme.BRASS_HOT.g, CrooksTheme.BRASS_HOT.b, 0.55))
			else:
				img.set_pixel(x, y, Color(0, 0, 0, 0))
	var tex := ImageTexture.create_from_image(img)
	if hot:
		_grabber_hot_tex = tex
	else:
		_grabber_normal_tex = tex
	return tex

func _make_slider(min_v: float, max_v: float, step_v: float) -> HSlider:
	var s := HSlider.new()
	s.min_value = min_v
	s.max_value = max_v
	s.step = step_v
	s.custom_minimum_size = Vector2(260, 24)
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	s.focus_mode = Control.FOCUS_ALL

	var track := StyleBoxFlat.new()
	track.bg_color = Color(0.075, 0.052, 0.060, 0.96)
	track.border_color = Color(0.045, 0.025, 0.028, 1.0)
	track.set_border_width_all(2)
	track.set_corner_radius_all(4)
	track.content_margin_top = 4.0
	track.content_margin_bottom = 4.0

	var fill := StyleBoxFlat.new()
	fill.bg_color = Color(0.84, 0.62, 0.22, 1.0)
	fill.set_corner_radius_all(3)
	fill.content_margin_top = 4.0
	fill.content_margin_bottom = 4.0

	var fill_hi := StyleBoxFlat.new()
	fill_hi.bg_color = CrooksTheme.BRASS_HOT
	fill_hi.set_corner_radius_all(3)
	fill_hi.content_margin_top = 4.0
	fill_hi.content_margin_bottom = 4.0

	s.add_theme_stylebox_override("slider", track)
	s.add_theme_stylebox_override("grabber_area", fill)
	s.add_theme_stylebox_override("grabber_area_highlight", fill_hi)
	s.add_theme_icon_override("grabber", _get_grabber_tex(false))
	s.add_theme_icon_override("grabber_highlight", _get_grabber_tex(true))
	s.add_theme_icon_override("grabber_disabled", _get_grabber_tex(false))
	return s

func _make_option_button() -> OptionButton:
	var opt := OptionButton.new()
	opt.custom_minimum_size = Vector2(310, 36)
	opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	opt.focus_mode = Control.FOCUS_ALL
	opt.clip_text = true
	opt.add_theme_font_override("font", CrooksTheme.zh_bold())
	opt.add_theme_font_size_override("font_size", 14)
	opt.add_theme_color_override("font_color", CrooksTheme.PARCHMENT)
	opt.add_theme_color_override("font_hover_color", CrooksTheme.BRASS_HOT)
	opt.add_theme_color_override("font_focus_color", CrooksTheme.BRASS_HOT)
	opt.add_theme_stylebox_override("normal", _make_pill_box(false, false, CrooksTheme.BRASS_GOLD, 12.0, 5.0))
	opt.add_theme_stylebox_override("hover", _make_pill_box(false, true, CrooksTheme.BRASS_GOLD, 12.0, 5.0))
	opt.add_theme_stylebox_override("focus", _make_pill_box(false, true, CrooksTheme.BRASS_GOLD, 12.0, 5.0))
	opt.add_theme_stylebox_override("pressed", _make_pill_box(false, true, CrooksTheme.BRASS_GOLD, 12.0, 5.0))
	var pop := opt.get_popup()
	if pop != null:
		pop.add_theme_font_override("font", CrooksTheme.zh_regular())
		pop.add_theme_font_size_override("font_size", 14)
		pop.add_theme_color_override("font_color", CrooksTheme.PARCHMENT)
		pop.add_theme_color_override("font_hover_color", CrooksTheme.BRASS_HOT)
		pop.add_theme_stylebox_override("panel", CrooksTheme.make_poker_velvet_style(8.0, 8.0, false))
		var hsb := StyleBoxFlat.new()
		hsb.bg_color = Color(0.28, 0.09, 0.12, 0.96)
		hsb.set_corner_radius_all(4)
		pop.add_theme_stylebox_override("hover", hsb)
	return opt

func _make_row_label(title: String, subtitle := "") -> VBoxContainer:
	var box := VBoxContainer.new()
	box.custom_minimum_size = Vector2(182, 0)
	box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	box.add_theme_constant_override("separation", 1)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(CrooksTheme.make_label(title, 15, CrooksTheme.PARCHMENT, false, true))
	if not subtitle.is_empty():
		var sub := CrooksTheme.make_label(subtitle, 11, CrooksTheme.ASH_MUTED, false, false)
		sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		box.add_child(sub)
	return box

func _make_pill_box(selected: bool, hover: bool, accent: Color, pad_h := 12.0, pad_v := 5.0) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.set_corner_radius_all(6)
	sb.border_width_left = 2
	sb.border_width_right = 2
	sb.border_width_top = 2
	sb.border_width_bottom = 3
	sb.content_margin_left = pad_h
	sb.content_margin_right = pad_h
	sb.content_margin_top = pad_v
	sb.content_margin_bottom = pad_v
	if selected:
		if accent == CrooksTheme.BRASS_GOLD:
			sb.bg_color = Color(0.92, 0.70, 0.28, 1.0) if hover else Color(0.84, 0.62, 0.22, 1.0)
			sb.border_color = Color(0.08, 0.04, 0.03, 1.0)
		else:
			sb.bg_color = Color(accent.r * 0.72, accent.g * 0.72, accent.b * 0.72, 0.98)
			sb.border_color = Color(0.06, 0.03, 0.03, 1.0)
		sb.shadow_color = Color(0.03, 0.015, 0.015, 0.58)
		sb.shadow_size = 4
		sb.shadow_offset = Vector2(0, 2)
	elif hover:
		sb.bg_color = Color(0.22, 0.16, 0.18, 0.98)
		sb.border_color = CrooksTheme.BRASS_GOLD
	else:
		sb.bg_color = Color(0.145, 0.112, 0.125, 0.95)
		sb.border_color = Color(0.055, 0.032, 0.038, 1.0)
	return sb

func _make_subtle_strip_style(pad_h := 14.0, pad_v := 9.0) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.20, 0.068, 0.098, 0.88)
	sb.border_color = Color(CrooksTheme.BRASS_GOLD.r, CrooksTheme.BRASS_GOLD.g, CrooksTheme.BRASS_GOLD.b, 0.52)
	sb.border_width_left = 2
	sb.border_width_right = 2
	sb.border_width_top = 1
	sb.border_width_bottom = 3
	sb.set_corner_radius_all(6)
	sb.content_margin_left = pad_h
	sb.content_margin_right = pad_h
	sb.content_margin_top = pad_v
	sb.content_margin_bottom = pad_v
	return sb

func _make_seg_button(label_txt: String, font_size: int, min_size: Vector2) -> Button:
	var b := Button.new()
	b.text = label_txt
	b.focus_mode = Control.FOCUS_ALL
	b.custom_minimum_size = min_size
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.add_theme_font_override("font", CrooksTheme.zh_bold())
	b.add_theme_font_size_override("font_size", font_size)
	_style_seg_button(b, false)
	return b

func _style_seg_button(btn: Button, selected: bool, accent: Color = CrooksTheme.BRASS_GOLD) -> void:
	if btn == null:
		return
	btn.add_theme_stylebox_override("normal", _make_pill_box(selected, false, accent))
	btn.add_theme_stylebox_override("hover", _make_pill_box(selected, true, accent))
	btn.add_theme_stylebox_override("focus", _make_pill_box(selected, true, accent))
	btn.add_theme_stylebox_override("pressed", _make_pill_box(true, true, accent))
	var dark_ink := Color(0.09, 0.045, 0.025)
	var sel_col := dark_ink if accent == CrooksTheme.BRASS_GOLD else CrooksTheme.PARCHMENT
	btn.add_theme_color_override("font_color", sel_col if selected else CrooksTheme.PARCHMENT)
	btn.add_theme_color_override("font_hover_color", sel_col if selected else CrooksTheme.BRASS_HOT)
	btn.add_theme_color_override("font_focus_color", sel_col if selected else CrooksTheme.BRASS_HOT)

func _build_ui() -> void:
	var scrim := ColorRect.new()
	scrim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	scrim.color = Color(0.045, 0.022, 0.022, 0.82)
	scrim.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(scrim)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)

	# Outer stack: Docked Style C Folder Tabs sitting atop the riveted poker card!
	var wrap := VBoxContainer.new()
	wrap.add_theme_constant_override("separation", 0)
	wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center.add_child(wrap)

	# Top Title + Docked Folder Tabs
	var header_bar := HBoxContainer.new()
	header_bar.add_theme_constant_override("separation", 12)
	header_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	wrap.add_child(header_bar)

	var tab_pad := MarginContainer.new()
	tab_pad.add_theme_constant_override("margin_left", 16)
	tab_pad.mouse_filter = Control.MOUSE_FILTER_IGNORE
	header_bar.add_child(tab_pad)

	var tab_row := HBoxContainer.new()
	tab_row.add_theme_constant_override("separation", 6)
	tab_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tab_pad.add_child(tab_row)

	var tab_defs := [
		["audio", L10n.pick("音频与语音", "Audio & Voice")],
		["display", L10n.pick("显示与语言", "Display & Lang")],
		["controls", L10n.pick("操作与社交", "Controls & Social")],
	]
	for td in tab_defs:
		var key: String = td[0]
		var label_txt: String = td[1]
		var tb := CrooksTheme.make_underline_tab(label_txt, key == "audio", 15)
		tb.focus_mode = Control.FOCUS_ALL
		var this_key: String = key
		tb.pressed.connect(func() -> void: _switch_tab(this_key, true))
		tab_row.add_child(tb)
		_tab_btns[key] = tb

	# Main Riveted Poker Card
	_panel = PanelContainer.new()
	_panel.custom_minimum_size = Vector2(724, 518)
	_panel.add_theme_stylebox_override("panel", CrooksTheme.make_poker_velvet_style(24.0, 18.0, false))
	CrooksTheme.attach_poker_frame(_panel, CrooksTheme.BRASS_GOLD)
	wrap.add_child(_panel)

	var root_v := VBoxContainer.new()
	root_v.add_theme_constant_override("separation", 12)
	root_v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.add_child(root_v)

	# 1. Header inside card
	var head := HBoxContainer.new()
	head.alignment = BoxContainer.ALIGNMENT_CENTER
	head.add_theme_constant_override("separation", 12)
	head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root_v.add_child(head)

	var crest_tex := CrooksTheme.load_tex(CrooksTheme.TEX_LOGO_CREST)
	if crest_tex != null:
		var seal := TextureRect.new()
		seal.texture = crest_tex
		seal.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		seal.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		seal.custom_minimum_size = Vector2(38, 38)
		seal.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		seal.mouse_filter = Control.MOUSE_FILTER_IGNORE
		head.add_child(seal)

	_title_lbl = _make_comic_title(L10n.pick("酒馆设置", "TAVERN SETTINGS"), 24, Color(0.988, 0.878, 0.545), 4)
	head.add_child(_title_lbl)

	var head_sp := Control.new()
	head_sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head_sp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	head.add_child(head_sp)

	var pref_badge := CrooksTheme.make_gold_pill_badge("TAVERN PREFERENCES", CRIMSON_BADGE, true)
	pref_badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(pref_badge)

	var top_rule := ColorRect.new()
	top_rule.color = Color(CrooksTheme.BRASS_GOLD.r, CrooksTheme.BRASS_GOLD.g, CrooksTheme.BRASS_GOLD.b, 0.28)
	top_rule.custom_minimum_size = Vector2(0, 2)
	top_rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root_v.add_child(top_rule)

	# 2. Tab Page Container (fixed comfortable height so panel never jumps when switching tabs)
	var stage := Control.new()
	stage.custom_minimum_size = Vector2(656, 338)
	stage.size_flags_vertical = Control.SIZE_EXPAND_FILL
	stage.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root_v.add_child(stage)

	_tab_pages["audio"] = _build_audio_page()
	_tab_pages["display"] = _build_display_page()
	_tab_pages["controls"] = _build_controls_page()
	for k in _tab_pages.keys():
		var page: Control = _tab_pages[k]
		page.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		stage.add_child(page)

	var bot_rule := ColorRect.new()
	bot_rule.color = Color(CrooksTheme.BRASS_GOLD.r, CrooksTheme.BRASS_GOLD.g, CrooksTheme.BRASS_GOLD.b, 0.24)
	bot_rule.custom_minimum_size = Vector2(0, 2)
	bot_rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root_v.add_child(bot_rule)

	# 3. Footer Actions (Chunky Beveled Reset + Iconic Crimson-Gold 3D Primary CTA)
	var foot := HBoxContainer.new()
	foot.add_theme_constant_override("separation", 12)
	foot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root_v.add_child(foot)

	_reset_btn = CrooksTheme.make_ghost_button(L10n.pick("恢复默认", "Reset"), 14, Vector2(120, 42), CrooksTheme.BRASS_GOLD)
	_reset_btn.pressed.connect(_on_reset_defaults)
	foot.add_child(_reset_btn)

	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	foot.add_child(spacer)

	_close_btn = CrooksTheme.make_primary_brass_cta(L10n.pick("保存并关闭", "Save & Close"), Vector2(176, 44))
	_close_btn.pressed.connect(func() -> void:
		ui_sfx.emit("click")
		close_settings()
	)
	foot.add_child(_close_btn)

	_switch_tab("audio", false)

func _build_audio_page() -> VBoxContainer:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE

	# Master Volume
	var r_master := HBoxContainer.new()
	r_master.add_theme_constant_override("separation", 12)
	var lbl_master := _make_row_label(L10n.pick("总音量", "Master Volume"))
	_i18n_refs["master"] = lbl_master
	r_master.add_child(lbl_master)
	_master_slider = _make_slider(0.0, 1.0, 0.01)
	_master_slider.value_changed.connect(func(val: float) -> void:
		_master_val_lbl.text = "%d%%" % int(round(val * 100.0))
		_set_cfg_value("master_vol", val)
	)
	r_master.add_child(_master_slider)
	_master_val_lbl = CrooksTheme.make_label("85%", 15, CrooksTheme.BRASS_HOT, true, true)
	_master_val_lbl.custom_minimum_size = Vector2(54, 24)
	_master_val_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_master_val_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	r_master.add_child(_master_val_lbl)
	v.add_child(r_master)

	# SFX Volume + quick enable toggle
	var r_sfx := HBoxContainer.new()
	r_sfx.add_theme_constant_override("separation", 12)
	var lbl_sfx := _make_row_label(L10n.pick("音效音量", "SFX Volume"))
	_i18n_refs["sfx"] = lbl_sfx
	r_sfx.add_child(lbl_sfx)
	_sfx_slider = _make_slider(0.0, 1.0, 0.01)
	_sfx_slider.value_changed.connect(func(val: float) -> void:
		_sfx_val_lbl.text = "%d%%" % int(round(val * 100.0))
		_set_cfg_value("sfx_vol", val)
	)
	r_sfx.add_child(_sfx_slider)
	_sfx_val_lbl = CrooksTheme.make_label("85%", 15, CrooksTheme.BRASS_HOT, true, true)
	_sfx_val_lbl.custom_minimum_size = Vector2(54, 24)
	_sfx_val_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_sfx_val_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	r_sfx.add_child(_sfx_val_lbl)
	_sfx_toggle_btn = _make_seg_button(L10n.t("common.on"), 12, Vector2(68, 30))
	_sfx_toggle_btn.pressed.connect(func() -> void:
		ui_sfx.emit("click")
		var next_en := not bool(_cfg.get("sfx_enabled", true))
		_cfg["sfx_enabled"] = next_en
		_refresh_sfx_toggle_visual()
		_emit_changed()
	)
	r_sfx.add_child(_sfx_toggle_btn)
	v.add_child(r_sfx)

	# Voice Volume
	var r_voice := HBoxContainer.new()
	r_voice.add_theme_constant_override("separation", 12)
	var lbl_voice := _make_row_label(L10n.pick("语聊音量", "Voice Volume"))
	_i18n_refs["voice"] = lbl_voice
	r_voice.add_child(lbl_voice)
	_voice_slider = _make_slider(0.0, 1.0, 0.01)
	_voice_slider.value_changed.connect(func(val: float) -> void:
		_voice_val_lbl.text = "%d%%" % int(round(val * 100.0))
		_set_cfg_value("voice_vol", val)
	)
	r_voice.add_child(_voice_slider)
	_voice_val_lbl = CrooksTheme.make_label("90%", 15, CrooksTheme.BRASS_HOT, true, true)
	_voice_val_lbl.custom_minimum_size = Vector2(54, 24)
	_voice_val_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_voice_val_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	r_voice.add_child(_voice_val_lbl)
	v.add_child(r_voice)

	var mid_rule := ColorRect.new()
	mid_rule.color = Color(CrooksTheme.BRASS_GOLD.r, CrooksTheme.BRASS_GOLD.g, CrooksTheme.BRASS_GOLD.b, 0.22)
	mid_rule.custom_minimum_size = Vector2(0, 1)
	mid_rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(mid_rule)

	# Mic Input Device
	var r_dev := HBoxContainer.new()
	r_dev.add_theme_constant_override("separation", 12)
	var lbl_dev := _make_row_label(L10n.pick("麦克风设备", "Microphone"))
	_i18n_refs["mic_dev"] = lbl_dev
	r_dev.add_child(lbl_dev)
	_mic_device_opt = _make_option_button()
	_mic_device_opt.item_selected.connect(func(idx: int) -> void:
		ui_sfx.emit("click")
		var dev := _device_values[idx] if idx >= 0 and idx < _device_values.size() else ""
		_set_cfg_value("mic_device", dev)
	)
	r_dev.add_child(_mic_device_opt)
	v.add_child(r_dev)

	# Voice Mode Segmented Control (continuous open mic primary default, PTT optional)
	var r_mode := HBoxContainer.new()
	r_mode.add_theme_constant_override("separation", 12)
	var lbl_mode := _make_row_label(L10n.pick("语音模式", "Voice Mode"))
	_i18n_refs["voice_mode"] = lbl_mode
	r_mode.add_child(lbl_mode)
	var mode_col := VBoxContainer.new()
	mode_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mode_col.add_theme_constant_override("separation", 4)
	mode_col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	r_mode.add_child(mode_col)

	var mode_seg := HBoxContainer.new()
	mode_seg.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mode_seg.add_theme_constant_override("separation", 6)
	mode_col.add_child(mode_seg)

	var vm_defs := [
		["vad", L10n.pick("持续开麦（自由麦，按 M 开关）", "Open Mic (Toggle [M])"), 2.15, Vector2(204, 34)],
		["ptt", L10n.pick("按键说话 [V]", "Push-to-Talk [V]"), 1.05, Vector2(106, 34)],
		["muted", L10n.t("common.muted"), 0.65, Vector2(64, 34)],
	]
	for d in vm_defs:
		var m_key: String = d[0]
		var m_lbl: String = d[1]
		var stretch: float = float(d[2])
		var min_sz: Vector2 = d[3]
		var b := _make_seg_button(m_lbl, 12, min_sz)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.size_flags_stretch_ratio = stretch
		var this_mode: String = m_key
		b.pressed.connect(func() -> void:
			ui_sfx.emit("click")
			_cfg["voice_mode"] = this_mode
			_refresh_voice_mode_visuals()
			_emit_changed()
		)
		mode_seg.add_child(b)
		_voice_mode_btns[m_key] = b

	var mode_hint := CrooksTheme.make_label(L10n.pick("默认持续开麦，对局与候场中按 [M] 一键开/关麦克风", "Open mic by default. Press [M] anytime in lobby or match to mute/unmute."), 11, CrooksTheme.ASH_MUTED, false, false)
	mode_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_i18n_refs["mode_hint"] = mode_hint
	mode_col.add_child(mode_hint)
	v.add_child(r_mode)

	# VAD Sensitivity Slider
	_vad_row = HBoxContainer.new()
	(_vad_row as HBoxContainer).add_theme_constant_override("separation", 12)
	var lbl_vad := _make_row_label(L10n.pick("持续开麦灵敏度", "Mic Sensitivity"), L10n.pick("越低越易触发拾音", "Lower = picks up softer speech"))
	_i18n_refs["vad"] = lbl_vad
	_vad_row.add_child(lbl_vad)
	_vad_slider = _make_slider(VAD_MIN, VAD_MAX, 0.002)
	_vad_slider.value_changed.connect(func(val: float) -> void:
		_vad_val_lbl.text = "%.3f" % val
		if _mic_meter != null:
			_mic_meter.threshold = val
		_set_cfg_value("vad_threshold", val)
	)
	_vad_row.add_child(_vad_slider)
	_vad_val_lbl = CrooksTheme.make_label("0.045", 14, CrooksTheme.BRASS_GOLD, true, true)
	_vad_val_lbl.custom_minimum_size = Vector2(58, 24)
	_vad_val_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_vad_val_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_vad_row.add_child(_vad_val_lbl)
	v.add_child(_vad_row)

	# Live 18-Segment Mic Level Bar
	var meter_panel := PanelContainer.new()
	meter_panel.add_theme_stylebox_override("panel", _make_subtle_strip_style(14.0, 8.0))
	var meter_row := HBoxContainer.new()
	meter_row.add_theme_constant_override("separation", 12)
	meter_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	meter_panel.add_child(meter_row)

	var m_cap := CrooksTheme.make_label(L10n.pick("实时试麦电平", "Live Mic Test"), 13, CrooksTheme.BRASS_HOT, false, true)
	m_cap.custom_minimum_size = Vector2(96, 20)
	m_cap.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_i18n_refs["mic_test"] = m_cap
	meter_row.add_child(m_cap)

	_mic_meter = _SettingsMicMeter.new()
	meter_row.add_child(_mic_meter)

	_mic_state_lbl = CrooksTheme.make_label(L10n.pick("持续开麦 [M]", "Open Mic [M]"), 12, CrooksTheme.FELT_SAFE, false, true)
	_mic_state_lbl.custom_minimum_size = Vector2(96, 20)
	_mic_state_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_mic_state_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	meter_row.add_child(_mic_state_lbl)
	v.add_child(meter_panel)

	return v

func _build_display_page() -> VBoxContainer:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 14)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var top_pad := Control.new()
	top_pad.custom_minimum_size = Vector2(0, 2)
	v.add_child(top_pad)

	# Language Switcher (Instant Hot-Switch)
	var r_lang := HBoxContainer.new()
	r_lang.add_theme_constant_override("separation", 14)
	var lbl_lang := _make_row_label(L10n.pick("界面语言 / Language", "Language / 语言"), L10n.pick("实时生效，无需重启", "Applies immediately, no restart"))
	_i18n_refs["lang"] = lbl_lang
	r_lang.add_child(lbl_lang)
	var lang_seg := HBoxContainer.new()
	lang_seg.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lang_seg.add_theme_constant_override("separation", 10)
	r_lang.add_child(lang_seg)

	for ld in [["zh", "简体中文"], ["en", "English"]]:
		var l_key: String = ld[0]
		var l_txt: String = ld[1]
		var lb := _make_seg_button(l_txt, 14, Vector2(140, 36))
		lb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var this_l: String = l_key
		lb.pressed.connect(func() -> void:
			ui_sfx.emit("click")
			_cfg["language"] = this_l
			L10n.set_lang(this_l, true)
			_refresh_lang_visuals()
			_emit_changed()
		)
		lang_seg.add_child(lb)
		_lang_btns[l_key] = lb
	v.add_child(r_lang)

	var lang_rule := ColorRect.new()
	lang_rule.color = Color(CrooksTheme.BRASS_GOLD.r, CrooksTheme.BRASS_GOLD.g, CrooksTheme.BRASS_GOLD.b, 0.22)
	lang_rule.custom_minimum_size = Vector2(0, 1)
	lang_rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(lang_rule)

	# Window Mode
	var r_win := HBoxContainer.new()
	r_win.add_theme_constant_override("separation", 14)
	var lbl_win := _make_row_label(L10n.pick("窗口模式", "Window Mode"), L10n.pick("切换后立即生效", "Applies immediately"))
	_i18n_refs["win"] = lbl_win
	r_win.add_child(lbl_win)
	var win_seg := HBoxContainer.new()
	win_seg.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	win_seg.add_theme_constant_override("separation", 10)
	r_win.add_child(win_seg)

	var win_defs := [
		["windowed", L10n.pick("窗口", "Windowed")],
		["borderless", L10n.pick("无边框", "Borderless")],
		["fullscreen", L10n.pick("全屏", "Fullscreen")],
	]
	for d in win_defs:
		var w_key: String = d[0]
		var w_lbl: String = d[1]
		var b := _make_seg_button(w_lbl, 14, Vector2(118, 36))
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var this_w: String = w_key
		b.pressed.connect(func() -> void:
			ui_sfx.emit("click")
			_cfg["window_mode"] = this_w
			_refresh_window_mode_visuals()
			_emit_changed()
		)
		win_seg.add_child(b)
		_window_mode_btns[w_key] = b
	v.add_child(r_win)

	var mid_rule := ColorRect.new()
	mid_rule.color = Color(CrooksTheme.BRASS_GOLD.r, CrooksTheme.BRASS_GOLD.g, CrooksTheme.BRASS_GOLD.b, 0.22)
	mid_rule.custom_minimum_size = Vector2(0, 1)
	mid_rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(mid_rule)

	# V-Sync
	var r_vsync := HBoxContainer.new()
	r_vsync.add_theme_constant_override("separation", 14)
	var lbl_vs := _make_row_label(L10n.pick("垂直同步 (V-Sync)", "V-Sync"), L10n.pick("减少画面撕裂，稳定帧率", "Reduces tearing & stabilizes FPS"))
	_i18n_refs["vsync"] = lbl_vs
	r_vsync.add_child(lbl_vs)
	var vs_seg := HBoxContainer.new()
	vs_seg.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vs_seg.add_theme_constant_override("separation", 10)
	r_vsync.add_child(vs_seg)

	_vsync_on_btn = _make_seg_button(L10n.t("common.on"), 14, Vector2(140, 36))
	_vsync_on_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_vsync_on_btn.pressed.connect(func() -> void:
		ui_sfx.emit("click")
		_cfg["vsync"] = true
		_refresh_vsync_visuals()
		_emit_changed()
	)
	vs_seg.add_child(_vsync_on_btn)

	_vsync_off_btn = _make_seg_button(L10n.t("common.off"), 14, Vector2(140, 36))
	_vsync_off_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_vsync_off_btn.pressed.connect(func() -> void:
		ui_sfx.emit("click")
		_cfg["vsync"] = false
		_refresh_vsync_visuals()
		_emit_changed()
	)
	vs_seg.add_child(_vsync_off_btn)
	v.add_child(r_vsync)

	var note_panel := PanelContainer.new()
	note_panel.add_theme_stylebox_override("panel", _make_subtle_strip_style(14.0, 9.0))
	var note_lbl := CrooksTheme.make_label(L10n.pick("酒馆画面自动适配 16:9 与宽屏视野，无边框模式支持多屏快速切出。", "Adapts automatically to 16:9 and ultrawide screens. Borderless lets you alt-tab smoothly."), 13, CrooksTheme.PARCHMENT, false, false)
	note_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_i18n_refs["disp_note"] = note_lbl
	note_panel.add_child(note_lbl)
	v.add_child(note_panel)

	return v

func _build_controls_page() -> VBoxContainer:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 18)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var top_pad := Control.new()
	top_pad.custom_minimum_size = Vector2(0, 6)
	v.add_child(top_pad)

	# Mouse Look Sensitivity (0.3x - 2.5x)
	var r_sens := HBoxContainer.new()
	r_sens.add_theme_constant_override("separation", 14)
	var lbl_sens := _make_row_label(L10n.pick("鼠标转头灵敏度", "Mouse Sensitivity"), L10n.pick("牌桌第一人称环视倍率", "First-person look-around multiplier"))
	_i18n_refs["sens"] = lbl_sens
	r_sens.add_child(lbl_sens)
	_sens_slider = _make_slider(SENS_MIN, SENS_MAX, 0.05)
	_sens_slider.value_changed.connect(func(val: float) -> void:
		_sens_val_lbl.text = "%.2fx" % val
		_set_cfg_value("mouse_sensitivity", val)
	)
	r_sens.add_child(_sens_slider)
	_sens_val_lbl = CrooksTheme.make_label("1.00x", 15, CrooksTheme.BRASS_HOT, true, true)
	_sens_val_lbl.custom_minimum_size = Vector2(64, 24)
	_sens_val_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_sens_val_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	r_sens.add_child(_sens_val_lbl)
	v.add_child(r_sens)

	var mid_rule := ColorRect.new()
	mid_rule.color = Color(CrooksTheme.BRASS_GOLD.r, CrooksTheme.BRASS_GOLD.g, CrooksTheme.BRASS_GOLD.b, 0.22)
	mid_rule.custom_minimum_size = Vector2(0, 1)
	mid_rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(mid_rule)

	# Streamer Mode
	var r_stream := HBoxContainer.new()
	r_stream.add_theme_constant_override("separation", 14)
	var lbl_stream := _make_row_label(L10n.pick("主播模式", "Streamer Mode"), L10n.pick("默认隐藏房间码与本机 IP", "Masks room code & local IP"))
	_i18n_refs["streamer"] = lbl_stream
	r_stream.add_child(lbl_stream)
	var st_seg := HBoxContainer.new()
	st_seg.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	st_seg.add_theme_constant_override("separation", 10)
	r_stream.add_child(st_seg)

	_streamer_on_btn = _make_seg_button(L10n.pick("开启遮罩", "Mask On"), 14, Vector2(140, 38))
	_streamer_on_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_streamer_on_btn.pressed.connect(func() -> void:
		ui_sfx.emit("click")
		_cfg["streamer_mode"] = true
		_refresh_streamer_visuals()
		_emit_changed()
	)
	st_seg.add_child(_streamer_on_btn)

	_streamer_off_btn = _make_seg_button(L10n.t("common.off"), 14, Vector2(140, 38))
	_streamer_off_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_streamer_off_btn.pressed.connect(func() -> void:
		ui_sfx.emit("click")
		_cfg["streamer_mode"] = false
		_refresh_streamer_visuals()
		_emit_changed()
	)
	st_seg.add_child(_streamer_off_btn)
	v.add_child(r_stream)

	var hint_panel := PanelContainer.new()
	hint_panel.add_theme_stylebox_override("panel", _make_subtle_strip_style(14.0, 10.0))
	var hint_lbl := CrooksTheme.make_label(L10n.pick("开启主播模式后，联机大厅与局内菜单中的房间码及 IP 将自动隐藏为遮罩，仍可一键复制给好友。", "Masks room codes and IP addresses on screen while still letting you copy them in one click."), 13, CrooksTheme.PARCHMENT, false, false)
	hint_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_i18n_refs["stream_hint"] = hint_lbl
	hint_panel.add_child(hint_lbl)
	v.add_child(hint_panel)

	return v

func _switch_tab(tab_key: String, animate: bool) -> void:
	if not _tab_pages.has(tab_key):
		return
	var changed := (_active_tab != tab_key)
	_active_tab = tab_key
	if animate and changed:
		ui_sfx.emit("click")
	for k in _tab_btns.keys():
		var is_sel: bool = str(k) == tab_key
		CrooksTheme.set_underline_tab_active(_tab_btns[k], is_sel)
	for k in _tab_pages.keys():
		var page: Control = _tab_pages[k]
		page.visible = str(k) == tab_key
	if animate and is_inside_tree():
		var active_page: Control = _tab_pages[tab_key]
		if _tab_tw != null and _tab_tw.is_valid():
			_tab_tw.kill()
		active_page.modulate.a = 0.0
		_tab_tw = create_tween()
		_tab_tw.tween_property(active_page, "modulate:a", 1.0, 0.14).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)

func _set_cfg_value(key: String, val: Variant) -> void:
	_cfg[key] = val
	if not _suppress_emit:
		_emit_changed()

func _emit_changed() -> void:
	if _suppress_emit:
		return
	settings_changed.emit(_cfg.duplicate(true))

func _refresh_sfx_toggle_visual() -> void:
	var en := bool(_cfg.get("sfx_enabled", true))
	_sfx_toggle_btn.text = L10n.t("common.on") if en else L10n.t("common.muted")
	_style_seg_button(_sfx_toggle_btn, en, CrooksTheme.FELT_SAFE if en else CrooksTheme.BLOOD_DANGER)
	_sfx_slider.modulate.a = 1.0 if en else 0.48

func _refresh_voice_mode_visuals() -> void:
	var vm := str(_cfg.get("voice_mode", "vad")).strip_edges().to_lower()
	if vm == "open":
		vm = "vad"
	if vm != "ptt" and vm != "vad" and vm != "muted":
		vm = "vad"
	_cfg["voice_mode"] = vm

	for k in _voice_mode_btns.keys():
		var k_str: String = str(k)
		var sel: bool = k_str == vm
		var acc := CrooksTheme.BRASS_GOLD
		if k_str == "vad":
			acc = CrooksTheme.FELT_SAFE
		elif k_str == "muted":
			acc = CrooksTheme.BLOOD_DANGER
		_style_seg_button(_voice_mode_btns[k], sel, acc)

	var is_vad := (vm == "vad")
	var is_muted := (vm == "muted")
	_vad_row.modulate.a = 1.0 if is_vad else 0.48
	_vad_slider.editable = is_vad
	_mic_meter.muted = is_muted
	_mic_meter.show_threshold = is_vad
	if is_muted:
		_mic_state_lbl.text = L10n.pick("麦克风：关", "Mic: Off")
		_mic_state_lbl.add_theme_color_override("font_color", CrooksTheme.BLOOD_DANGER)
	elif is_vad:
		_mic_state_lbl.text = L10n.pick("持续开麦 [M]", "Open Mic [M]")
		_mic_state_lbl.add_theme_color_override("font_color", CrooksTheme.FELT_SAFE)
	else:
		_mic_state_lbl.text = L10n.pick("按键说话 [V]", "PTT [V]")
		_mic_state_lbl.add_theme_color_override("font_color", CrooksTheme.BRASS_HOT)

func _refresh_lang_visuals() -> void:
	var cur := L10n.get_lang()
	for k in _lang_btns.keys():
		_style_seg_button(_lang_btns[k], str(k) == cur, CrooksTheme.BRASS_GOLD)

func _refresh_window_mode_visuals() -> void:
	var wm := str(_cfg.get("window_mode", "windowed")).strip_edges().to_lower()
	if wm != "windowed" and wm != "borderless" and wm != "fullscreen":
		wm = "windowed"
	_cfg["window_mode"] = wm
	for k in _window_mode_btns.keys():
		_style_seg_button(_window_mode_btns[k], str(k) == wm, CrooksTheme.BRASS_GOLD)

func _refresh_vsync_visuals() -> void:
	var on := bool(_cfg.get("vsync", true))
	_style_seg_button(_vsync_on_btn, on, CrooksTheme.FELT_SAFE)
	_style_seg_button(_vsync_off_btn, not on, CrooksTheme.BRASS_GOLD)

func _refresh_streamer_visuals() -> void:
	var on := bool(_cfg.get("streamer_mode", false))
	_style_seg_button(_streamer_on_btn, on, CrooksTheme.BRASS_GOLD)
	_style_seg_button(_streamer_off_btn, not on, CrooksTheme.BRASS_GOLD)

func _populate_input_devices(input_devices: PackedStringArray, selected_dev: String) -> void:
	_mic_device_opt.clear()
	_device_values.clear()
	_mic_device_opt.add_item(L10n.pick("系统默认麦克风", "System Default Mic"))
	_device_values.append("")

	var sel_idx := 0
	for raw in input_devices:
		var d := str(raw).strip_edges()
		if d.is_empty() or d == "Default":
			continue
		if _device_values.has(d):
			continue
		_mic_device_opt.add_item(d)
		_device_values.append(d)
		if d == selected_dev:
			sel_idx = _device_values.size() - 1

	if not selected_dev.is_empty() and sel_idx == 0:
		_mic_device_opt.add_item(L10n.pick("%s (当前)", "%s (Current)", [selected_dev]))
		_device_values.append(selected_dev)
		sel_idx = _device_values.size() - 1

	_mic_device_opt.select(sel_idx)

func _apply_cfg_to_widgets(input_devices: PackedStringArray, refresh_devices: bool) -> void:
	_suppress_emit = true

	var master_v := clampf(float(_cfg.get("master_vol", 0.85)), 0.0, 1.0)
	_master_slider.value = master_v
	_master_val_lbl.text = "%d%%" % int(round(master_v * 100.0))

	var sfx_v := clampf(float(_cfg.get("sfx_vol", 0.85)), 0.0, 1.0)
	_sfx_slider.value = sfx_v
	_sfx_val_lbl.text = "%d%%" % int(round(sfx_v * 100.0))
	_refresh_sfx_toggle_visual()

	var voice_v := clampf(float(_cfg.get("voice_vol", 0.90)), 0.0, 1.0)
	_voice_slider.value = voice_v
	_voice_val_lbl.text = "%d%%" % int(round(voice_v * 100.0))

	var dev_str := str(_cfg.get("mic_device", ""))
	if refresh_devices:
		_populate_input_devices(input_devices, dev_str)
	else:
		var idx := _device_values.find(dev_str)
		_mic_device_opt.select(idx if idx >= 0 else 0)

	var vad_v := clampf(float(_cfg.get("vad_threshold", 0.045)), VAD_MIN, VAD_MAX)
	_vad_slider.value = vad_v
	_vad_val_lbl.text = "%.3f" % vad_v
	_mic_meter.threshold = vad_v
	_refresh_voice_mode_visuals()

	_refresh_lang_visuals()
	_refresh_window_mode_visuals()
	_refresh_vsync_visuals()

	var sens_v := clampf(float(_cfg.get("mouse_sensitivity", 1.0)), SENS_MIN, SENS_MAX)
	_sens_slider.value = sens_v
	_sens_val_lbl.text = "%.2fx" % sens_v
	_refresh_streamer_visuals()

	_suppress_emit = false

func _on_reset_defaults() -> void:
	ui_sfx.emit("click")
	_cfg = DEFAULT_CFG.duplicate(true)
	_apply_cfg_to_widgets(PackedStringArray(), false)
	_emit_changed()

func _shortcut_input(event: InputEvent) -> void:
	if not _open or not visible:
		return
	if not (event is InputEventKey):
		return
	var ke := event as InputEventKey
	if not ke.pressed or ke.echo:
		return
	if ke.keycode == KEY_ESCAPE:
		ui_sfx.emit("click")
		close_settings()
		get_viewport().set_input_as_handled()

# --- Public API ---

func open_settings(cfg: Dictionary, input_devices: PackedStringArray = PackedStringArray(), current_mic_rms: float = 0.0) -> void:
	if _panel == null:
		_build_ui()
	L10n.on_change(Callable(self, "refresh_locale"))
	_cfg = DEFAULT_CFG.duplicate(true)
	for k in DEFAULT_CFG.keys():
		if cfg.has(k):
			_cfg[k] = cfg[k]
	_apply_cfg_to_widgets(input_devices, true)
	set_mic_rms(current_mic_rms)
	_open = true
	if is_inside_tree():
		CrooksTheme.animate_overlay(self, true, _panel, 14.0)
	else:
		visible = true
		modulate.a = 1.0
	var active_tab_btn: Button = _tab_btns.get(_active_tab, _close_btn)
	if active_tab_btn != null and is_inside_tree():
		active_tab_btn.grab_focus()

func close_settings() -> void:
	if not _open and not visible:
		return
	var was_open := _open
	_open = false
	if is_inside_tree() and visible:
		CrooksTheme.animate_overlay(self, false, _panel, 10.0)
	else:
		visible = false
	if was_open:
		closed.emit()

func set_mic_rms(rms: float) -> void:
	if _mic_meter != null:
		_mic_meter.rms = rms

func is_open() -> bool:
	return _open

func _update_row_label_box(key: String, title: String, sub := "") -> void:
	if not _i18n_refs.has(key):
		return
	var box: Control = _i18n_refs[key]
	if box == null:
		return
	if box.get_child_count() >= 1 and box.get_child(0) is Label:
		(box.get_child(0) as Label).text = title
	if box.get_child_count() >= 2 and box.get_child(1) is Label and not sub.is_empty():
		(box.get_child(1) as Label).text = sub

func refresh_locale() -> void:
	if _tab_btns.has("audio"):
		(_tab_btns["audio"] as Button).text = L10n.pick("音频与语音", "Audio & Voice")
	if _tab_btns.has("display"):
		(_tab_btns["display"] as Button).text = L10n.pick("显示与语言", "Display & Lang")
	if _tab_btns.has("controls"):
		(_tab_btns["controls"] as Button).text = L10n.pick("操作与社交", "Controls & Social")
	if _title_lbl != null:
		_title_lbl.text = L10n.pick("酒馆设置", "TAVERN SETTINGS")
	if _reset_btn != null:
		_reset_btn.text = L10n.pick("恢复默认", "Reset")
	if _close_btn != null:
		_close_btn.text = L10n.pick("保存并关闭", "Save & Close")
	_update_row_label_box("master", L10n.pick("总音量", "Master Volume"))
	_update_row_label_box("sfx", L10n.pick("音效音量", "SFX Volume"))
	_update_row_label_box("voice", L10n.pick("语聊音量", "Voice Volume"))
	_update_row_label_box("mic_dev", L10n.pick("麦克风设备", "Microphone"))
	_update_row_label_box("voice_mode", L10n.pick("语音模式", "Voice Mode"))
	_update_row_label_box("vad", L10n.pick("持续开麦灵敏度", "Mic Sensitivity"), L10n.pick("越低越易触发拾音", "Lower = picks up softer speech"))
	_update_row_label_box("lang", L10n.pick("界面语言 / Language", "Language / 语言"), L10n.pick("实时生效，无需重启", "Applies immediately, no restart"))
	_update_row_label_box("win", L10n.pick("窗口模式", "Window Mode"), L10n.pick("切换后立即生效", "Applies immediately"))
	_update_row_label_box("vsync", L10n.pick("垂直同步 (V-Sync)", "V-Sync"), L10n.pick("减少画面撕裂，稳定帧率", "Reduces tearing & stabilizes FPS"))
	_update_row_label_box("sens", L10n.pick("鼠标转头灵敏度", "Mouse Sensitivity"), L10n.pick("牌桌第一人称环视倍率", "First-person look-around multiplier"))
	_update_row_label_box("streamer", L10n.pick("主播模式", "Streamer Mode"), L10n.pick("默认隐藏房间码与本机 IP", "Masks room code & local IP"))
	if _i18n_refs.has("mode_hint"):
		(_i18n_refs["mode_hint"] as Label).text = L10n.pick("默认持续开麦，对局与候场中按 [M] 一键开/关麦克风", "Open mic by default. Press [M] anytime in lobby or match to mute/unmute.")
	if _i18n_refs.has("mic_test"):
		(_i18n_refs["mic_test"] as Label).text = L10n.pick("实时试麦电平", "Live Mic Test")
	if _i18n_refs.has("disp_note"):
		(_i18n_refs["disp_note"] as Label).text = L10n.pick("酒馆画面自动适配 16:9 与宽屏视野，无边框模式支持多屏快速切出。", "Adapts automatically to 16:9 and ultrawide screens. Borderless lets you alt-tab smoothly.")
	if _i18n_refs.has("stream_hint"):
		(_i18n_refs["stream_hint"] as Label).text = L10n.pick("开启主播模式后，联机大厅与局内菜单中的房间码及 IP 将自动隐藏为遮罩，仍可一键复制给好友。", "Masks room codes and IP addresses on screen while still letting you copy them in one click.")
	if _voice_mode_btns.has("vad"):
		(_voice_mode_btns["vad"] as Button).text = L10n.pick("持续开麦（自由麦，按 M 开关）", "Open Mic (Toggle [M])")
	if _voice_mode_btns.has("ptt"):
		(_voice_mode_btns["ptt"] as Button).text = L10n.pick("按键说话 [V]", "Push-to-Talk [V]")
	if _voice_mode_btns.has("muted"):
		(_voice_mode_btns["muted"] as Button).text = L10n.t("common.muted")
	if _window_mode_btns.has("windowed"):
		(_window_mode_btns["windowed"] as Button).text = L10n.pick("窗口", "Windowed")
	if _window_mode_btns.has("borderless"):
		(_window_mode_btns["borderless"] as Button).text = L10n.pick("无边框", "Borderless")
	if _window_mode_btns.has("fullscreen"):
		(_window_mode_btns["fullscreen"] as Button).text = L10n.pick("全屏", "Fullscreen")
	if _vsync_on_btn != null:
		_vsync_on_btn.text = L10n.t("common.on")
	if _vsync_off_btn != null:
		_vsync_off_btn.text = L10n.t("common.off")
	if _streamer_on_btn != null:
		_streamer_on_btn.text = L10n.pick("开启遮罩", "Mask On")
	if _streamer_off_btn != null:
		_streamer_off_btn.text = L10n.t("common.off")
	if _mic_device_opt != null and _mic_device_opt.item_count > 0:
		_mic_device_opt.set_item_text(0, L10n.pick("系统默认麦克风", "System Default Mic"))
	_refresh_sfx_toggle_visual()
	_refresh_voice_mode_visuals()
	_refresh_lang_visuals()
