class_name GameOverOverlay
extends Control

## Minimalist 1920s Noir Cinema Victory / Defeat Overlay for Crook's Bar.
## Lightweight smoky translucent scrim, crisp NotoSerifSC + Cinzel typography,
## delicate 1px brass hairline rules, vertical-hairline stat strip, and sleek
## minimalist buttons with inline keycap hints.
## Supports Single-Player, Multiplayer Host (Rematch / Return to Lobby / Disband),
## and Multiplayer Client (Wait for Host / Leave Room) flows.

signal rematch_requested
signal return_to_lobby_requested()
signal return_title_requested

## Subtle emerald voice-connected indicator dot for multiplayer post-match screen (zero emojis!)
class _VoiceActiveDot extends Control:
	func _init() -> void:
		custom_minimum_size = Vector2(10, 10)
		size_flags_vertical = Control.SIZE_SHRINK_CENTER
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var c := size * 0.5
		draw_circle(c, 4.5, Color(CrooksTheme.FELT_SAFE.r, CrooksTheme.FELT_SAFE.g, CrooksTheme.FELT_SAFE.b, 0.28))
		draw_circle(c, 2.5, CrooksTheme.FELT_SAFE)

var _sheet: PanelContainer
var _seal_glow: TextureRect
var _seal_img: TextureRect
var _rank_pill: PanelContainer
var _rank_title_lbl: Label
var _rank_roman_lbl: Label
var _headline_lbl: Label
var _winner_lbl: Label
var _top_div: CrooksTheme.ArtDecoDivider
var _stats_row: HBoxContainer

# Network post-match hints & buttons
var _voice_hint_row: HBoxContainer
var _voice_hint_lbl: Label
var _client_wait_pill: PanelContainer
var _client_wait_diamond: CrooksTheme.ArtDecoDiamond
var _client_wait_lbl: Label
var _rematch_btn: Button
var _lobby_btn: Button
var _title_btn: Button

var _is_network := false
var _is_host := false

var _glow_tw: Tween = null
var _wait_tw: Tween = null

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	theme = CrooksTheme.get_theme()
	_build_ui()

func _build_ui() -> void:
	var scrim := ColorRect.new()
	scrim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	scrim.color = Color(CrooksTheme.INK_DEEP.r, CrooksTheme.INK_DEEP.g, CrooksTheme.INK_DEEP.b, 0.84)
	scrim.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(scrim)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)

	# Lightened translucent smoky noir plate with delicate 1px hairline border
	_sheet = PanelContainer.new()
	_sheet.custom_minimum_size = Vector2(616, 412)
	_sheet.add_theme_stylebox_override("panel", CrooksTheme.make_noir_panel_style(44.0, 30.0, CrooksTheme.BRASS_DIM, 0.78))
	center.add_child(_sheet)

	var col := VBoxContainer.new()
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	col.add_theme_constant_override("separation", 11)
	_sheet.add_child(col)

	# Compact Brass Crest Seal with soft radial aura
	var seal_wrap := Control.new()
	seal_wrap.custom_minimum_size = Vector2(96, 76)
	seal_wrap.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	seal_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(seal_wrap)

	_seal_glow = CrooksTheme.make_radial_glow(Color.WHITE, 0.50)
	_seal_glow.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	seal_wrap.add_child(_seal_glow)

	var crest_tex := CrooksTheme.load_tex(CrooksTheme.TEX_LOGO_CREST)
	if crest_tex != null:
		_seal_img = TextureRect.new()
		_seal_img.texture = crest_tex
		_seal_img.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		_seal_img.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		_seal_img.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
		_seal_img.offset_left = -34
		_seal_img.offset_right = 34
		_seal_img.offset_top = -34
		_seal_img.offset_bottom = 34
		_seal_img.mouse_filter = Control.MOUSE_FILTER_IGNORE
		seal_wrap.add_child(_seal_img)

	# Minimalist Rank Ribbon with Cinzel Roman Numeral
	var rank_row := HBoxContainer.new()
	rank_row.alignment = BoxContainer.ALIGNMENT_CENTER
	rank_row.add_theme_constant_override("separation", 12)
	rank_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(rank_row)

	var left_wing := CrooksTheme.make_fading_rule(CrooksTheme.BRASS_DIM, 74.0, 1.0, true, false, 0.65)
	left_wing.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	rank_row.add_child(left_wing)

	_rank_pill = PanelContainer.new()
	_rank_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rank_pill.add_theme_stylebox_override("panel", CrooksTheme.make_badge_pill_style(CrooksTheme.BRASS_GOLD))
	var rp_row := HBoxContainer.new()
	rp_row.alignment = BoxContainer.ALIGNMENT_CENTER
	rp_row.add_theme_constant_override("separation", 8)
	rp_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rank_title_lbl = CrooksTheme.make_label("酒馆之王", 13, CrooksTheme.BRASS_HOT, false, true)
	var dot := CrooksTheme.ArtDecoDiamond.new(CrooksTheme.BRASS_GOLD, Vector2(7, 7))
	dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_rank_roman_lbl = CrooksTheme.make_label("VII", 13, CrooksTheme.BRASS_GOLD, true, true)
	rp_row.add_child(_rank_title_lbl)
	rp_row.add_child(dot)
	rp_row.add_child(_rank_roman_lbl)
	_rank_pill.add_child(rp_row)
	rank_row.add_child(_rank_pill)

	var right_wing := CrooksTheme.make_fading_rule(CrooksTheme.BRASS_DIM, 74.0, 1.0, false, true, 0.65)
	right_wing.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	rank_row.add_child(right_wing)

	_headline_lbl = CrooksTheme.make_label("牌局终结", 38, CrooksTheme.BRASS_HOT, false, true)
	_headline_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(_headline_lbl)

	_winner_lbl = CrooksTheme.make_label("", 17, CrooksTheme.PARCHMENT, false, false)
	_winner_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(_winner_lbl)

	# Delicate 1px hairline divider
	_top_div = CrooksTheme.ArtDecoDivider.new(380.0, CrooksTheme.BRASS_GOLD, false, false)
	_top_div.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	col.add_child(_top_div)

	_stats_row = HBoxContainer.new()
	_stats_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_stats_row.add_theme_constant_override("separation", 18)
	col.add_child(_stats_row)

	var bot_rule := CrooksTheme.make_fading_rule(CrooksTheme.BRASS_DIM, 340.0, 1.0, true, true, 0.45)
	bot_rule.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	col.add_child(bot_rule)

	# Warm multiplayer voice-connected note (shown in network mode)
	_voice_hint_row = HBoxContainer.new()
	_voice_hint_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_voice_hint_row.add_theme_constant_override("separation", 8)
	_voice_hint_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_voice_hint_row.visible = false
	_voice_hint_row.add_child(_VoiceActiveDot.new())
	_voice_hint_lbl = CrooksTheme.make_label("语聊保持连通 · 可留桌复盘或返回房间换人", 13, CrooksTheme.ASH_MUTED, false, false)
	_voice_hint_row.add_child(_voice_hint_lbl)
	col.add_child(_voice_hint_row)

	# Gentle client status banner (shown for non-host clients in network mode)
	_client_wait_pill = PanelContainer.new()
	_client_wait_pill.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_client_wait_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_client_wait_pill.visible = false
	_client_wait_pill.add_theme_stylebox_override("panel", CrooksTheme.make_noir_panel_style(18.0, 8.0, CrooksTheme.BRASS_DIM, 0.72))
	var cw_row := HBoxContainer.new()
	cw_row.alignment = BoxContainer.ALIGNMENT_CENTER
	cw_row.add_theme_constant_override("separation", 9)
	cw_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_client_wait_diamond = CrooksTheme.ArtDecoDiamond.new(CrooksTheme.BRASS_GOLD, Vector2(9, 9))
	_client_wait_diamond.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_client_wait_lbl = CrooksTheme.make_label("等待房主开启下一局或返回房间…", 14, CrooksTheme.BRASS_HOT, false, true)
	cw_row.add_child(_client_wait_diamond)
	cw_row.add_child(_client_wait_lbl)
	_client_wait_pill.add_child(cw_row)
	col.add_child(_client_wait_pill)

	# Sleek minimalist noir buttons with compact inline keycap hints
	var btn_row := HBoxContainer.new()
	btn_row.alignment = BoxContainer.ALIGNMENT_CENTER
	btn_row.add_theme_constant_override("separation", 14)
	col.add_child(btn_row)

	_rematch_btn = CrooksTheme.make_noir_button("再来一局", 16, Vector2(204, 44), CrooksTheme.BRASS_GOLD, "SPACE")
	_rematch_btn.pressed.connect(func() -> void: rematch_requested.emit())
	btn_row.add_child(_rematch_btn)

	_lobby_btn = CrooksTheme.make_noir_button("返回房间候场", 16, Vector2(204, 44), CrooksTheme.FELT_SAFE, "R")
	_lobby_btn.visible = false
	_lobby_btn.pressed.connect(func() -> void: return_to_lobby_requested.emit())
	btn_row.add_child(_lobby_btn)

	_title_btn = CrooksTheme.make_noir_button("返回标题", 16, Vector2(196, 44), CrooksTheme.BRASS_DIM, "ESC")
	_title_btn.pressed.connect(func() -> void: return_title_requested.emit())
	btn_row.add_child(_title_btn)

	_apply_network_mode_ui()

func _style_button_accent(btn: Button, accent: Color) -> void:
	btn.add_theme_stylebox_override("normal", CrooksTheme.make_noir_button_style("normal", accent))
	btn.add_theme_stylebox_override("hover", CrooksTheme.make_noir_button_style("hover", accent))
	btn.add_theme_stylebox_override("focus", CrooksTheme.make_noir_button_style("focus", accent))
	btn.add_theme_stylebox_override("pressed", CrooksTheme.make_noir_button_style("pressed", accent))

func _stop_wait_tween() -> void:
	if _wait_tw != null and _wait_tw.is_valid():
		_wait_tw.kill()
	_wait_tw = null

func _apply_network_mode_ui() -> void:
	_stop_wait_tween()
	if _rematch_btn == null:
		return

	if not _is_network:
		_sheet.custom_minimum_size = Vector2(616, 412)
		_voice_hint_row.visible = false
		_client_wait_pill.visible = false
		_rematch_btn.visible = true
		_lobby_btn.visible = false
		_title_btn.visible = true
		CrooksTheme.set_noir_button_text(_rematch_btn, "再来一局")
		CrooksTheme.set_noir_button_text(_title_btn, "返回标题")
		_style_button_accent(_rematch_btn, CrooksTheme.BRASS_GOLD)
		_style_button_accent(_title_btn, CrooksTheme.BRASS_DIM)
		_title_btn.custom_minimum_size = Vector2(196, 44)
	elif _is_host:
		_sheet.custom_minimum_size = Vector2(736, 440)
		_voice_hint_row.visible = true
		_voice_hint_lbl.text = "语聊保持连通 · 可留桌复盘或返回房间换人"
		_client_wait_pill.visible = false
		_rematch_btn.visible = true
		_lobby_btn.visible = true
		_title_btn.visible = true
		CrooksTheme.set_noir_button_text(_rematch_btn, "原班再来一局")
		CrooksTheme.set_noir_button_text(_lobby_btn, "返回房间候场")
		CrooksTheme.set_noir_button_text(_title_btn, "解散并返回标题")
		_style_button_accent(_rematch_btn, CrooksTheme.BRASS_GOLD)
		_style_button_accent(_lobby_btn, CrooksTheme.FELT_SAFE)
		_style_button_accent(_title_btn, CrooksTheme.BLOOD_DANGER)
		_title_btn.custom_minimum_size = Vector2(218, 44)
	else:
		_sheet.custom_minimum_size = Vector2(616, 442)
		_voice_hint_row.visible = true
		_voice_hint_lbl.text = "语聊保持连通 · 可留桌复盘"
		_client_wait_pill.visible = true
		_rematch_btn.visible = false
		_lobby_btn.visible = false
		_title_btn.visible = true
		CrooksTheme.set_noir_button_text(_title_btn, "离开房间")
		_style_button_accent(_title_btn, CrooksTheme.BRASS_DIM)
		_title_btn.custom_minimum_size = Vector2(204, 44)
		if visible and is_inside_tree():
			_client_wait_diamond.modulate.a = 1.0
			_wait_tw = create_tween().set_loops()
			_wait_tw.tween_property(_client_wait_diamond, "modulate:a", 0.32, 0.85).set_trans(Tween.TRANS_SINE)
			_wait_tw.tween_property(_client_wait_diamond, "modulate:a", 1.0, 0.85).set_trans(Tween.TRANS_SINE)

	_refresh_focus_chain()

func _refresh_focus_chain() -> void:
	var vis_btns: Array[Button] = []
	for b in [_rematch_btn, _lobby_btn, _title_btn]:
		if b != null and b.visible:
			vis_btns.append(b)
	if vis_btns.is_empty():
		return
	for i in range(vis_btns.size()):
		var cur := vis_btns[i]
		var prev_b := vis_btns[(i - 1 + vis_btns.size()) % vis_btns.size()]
		var next_b := vis_btns[(i + 1) % vis_btns.size()]
		cur.focus_neighbor_left = prev_b.get_path()
		cur.focus_neighbor_right = next_b.get_path()

func _focus_primary_button() -> void:
	if not is_inside_tree():
		return
	if _rematch_btn != null and _rematch_btn.visible:
		_rematch_btn.grab_focus()
	elif _lobby_btn != null and _lobby_btn.visible:
		_lobby_btn.grab_focus()
	elif _title_btn != null and _title_btn.visible:
		_title_btn.grab_focus()

func _shortcut_input(event: InputEvent) -> void:
	if not visible or not _is_network or not _is_host:
		return
	if not (event is InputEventKey):
		return
	var ke := event as InputEventKey
	if not ke.pressed or ke.echo:
		return
	if ke.keycode == KEY_R:
		var focus_owner := get_viewport().gui_get_focus_owner() if is_inside_tree() else null
		if focus_owner != null and is_ancestor_of(focus_owner):
			return_to_lobby_requested.emit()
			get_viewport().set_input_as_handled()

func set_network_mode(is_network: bool, is_host: bool) -> void:
	_is_network = is_network
	_is_host = is_host
	_apply_network_mode_ui()
	if visible:
		_focus_primary_button()

func _compute_rank(won: bool, night: int, human: Dictionary) -> Dictionary:
	var swindles := int(human.get("swindles", 0))
	var survived := int(human.get("bombs_survived", 0))
	if won:
		if swindles >= 2 or night >= 3:
			return {"title": "酒馆之王", "roman": "VII", "accent": CrooksTheme.BRASS_HOT}
		return {"title": "幸存老千", "roman": "V", "accent": CrooksTheme.BRASS_GOLD}
	if survived >= 2:
		return {"title": "命硬赌徒", "roman": "III", "accent": CrooksTheme.PARCHMENT}
	if swindles >= 1:
		return {"title": "毒舌老千", "roman": "II", "accent": CrooksTheme.ASH_MUTED}
	return {"title": "伏桌亡魂", "roman": "I", "accent": CrooksTheme.BLOOD_DANGER}

func _make_stat_cell(label_txt: String, val_txt: String) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.custom_minimum_size = Vector2(84, 0)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", 2)
	var val_l := CrooksTheme.make_label(val_txt, 24, CrooksTheme.BRASS_HOT, true, true)
	val_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var cap_l := CrooksTheme.make_label(label_txt, 12, CrooksTheme.ASH_MUTED, false, false)
	cap_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(val_l)
	v.add_child(cap_l)
	return v

func _stop_glow_tween() -> void:
	if _glow_tw != null and _glow_tw.is_valid():
		_glow_tw.kill()

func show_result(won: bool, winner_name: String, night: int, human: Dictionary, animate := true) -> void:
	_stop_glow_tween()

	_headline_lbl.text = "唯一幸存者" if won else "牌局终结"
	_headline_lbl.add_theme_color_override("font_color", CrooksTheme.BRASS_HOT if won else CrooksTheme.BLOOD_DANGER)
	_winner_lbl.text = "今晚赢家  ·  %s" % (winner_name if not winner_name.is_empty() else "无人生还")
	var accent := CrooksTheme.BRASS_GOLD if won else CrooksTheme.BLOOD_DANGER
	_top_div.accent_color = accent
	_sheet.add_theme_stylebox_override("panel", CrooksTheme.make_noir_panel_style(44.0, 30.0, accent if won else CrooksTheme.BRASS_DIM, 0.78))

	var rank := _compute_rank(won, night, human)
	var r_acc: Color = rank["accent"]
	_rank_title_lbl.text = str(rank["title"])
	_rank_title_lbl.add_theme_color_override("font_color", r_acc)
	_rank_roman_lbl.text = str(rank["roman"])
	_rank_roman_lbl.add_theme_color_override("font_color", CrooksTheme.BRASS_HOT if won else r_acc)
	_rank_pill.add_theme_stylebox_override("panel", CrooksTheme.make_badge_pill_style(r_acc))

	_seal_glow.modulate = CrooksTheme.BRASS_GOLD if won else CrooksTheme.BLOOD_DANGER
	_seal_glow.modulate.a = 0.80 if won else 0.44

	for ch in _stats_row.get_children():
		_stats_row.remove_child(ch)
		ch.queue_free()
	var stat_defs := [
		["存活夜数", CrooksTheme.to_roman(night)],
		["买入黑盒", str(int(human.get("boxes_bought", 0)))],
		["成功坑人", str(int(human.get("swindles", 0)))],
		["空枪逃生", str(int(human.get("bombs_survived", 0)))],
	]
	for i in range(stat_defs.size()):
		_stats_row.add_child(_make_stat_cell(stat_defs[i][0], stat_defs[i][1]))
		if i < stat_defs.size() - 1:
			var vsep := CrooksTheme.make_vertical_fading_rule(CrooksTheme.BRASS_GOLD, 0.30)
			vsep.custom_minimum_size = Vector2(1, 38)
			vsep.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			_stats_row.add_child(vsep)

	if animate and is_inside_tree():
		CrooksTheme.animate_overlay(self, true, _sheet, 14.0)
		_glow_tw = create_tween().set_loops()
		var hi_a := 0.92 if won else 0.60
		var lo_a := 0.50 if won else 0.28
		_glow_tw.tween_property(_seal_glow, "modulate:a", hi_a, 1.15).set_trans(Tween.TRANS_SINE)
		_glow_tw.tween_property(_seal_glow, "modulate:a", lo_a, 1.15).set_trans(Tween.TRANS_SINE)
	else:
		visible = true
		modulate.a = 1.0

	_apply_network_mode_ui()
	_focus_primary_button()

func show_screen(animate := true) -> void:
	if animate and is_inside_tree():
		CrooksTheme.animate_overlay(self, true, _sheet, 14.0)
	else:
		visible = true
		modulate.a = 1.0
	_apply_network_mode_ui()
	_focus_primary_button()

func hide_screen(animate := true) -> void:
	hide_overlay(animate)

func hide_overlay(animate := true) -> void:
	_stop_glow_tween()
	_stop_wait_tween()
	if animate and visible and is_inside_tree():
		CrooksTheme.animate_overlay(self, false, _sheet, 10.0)
	else:
		visible = false
