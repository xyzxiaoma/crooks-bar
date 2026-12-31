class_name GameOverOverlay
extends Control

## Style C (Stylized Dark-Comedy Speakeasy Poker) Victory / Defeat Overlay for Crook's Bar.
## Riveted charcoal poker ledger (`make_poker_velvet_style` + `attach_poker_frame`), burgundy velvet
## rank ribbon header accent, bold `zh_black()` comic-outlined headline, chunky stat plaques,
## and iconic crimson-gold 3D `make_primary_brass_cta` primary rematch button.
## Supports Single-Player, Multiplayer Host (Rematch / Return to Lobby / Disband),
## and Multiplayer Client (Wait for Host / Leave Room) flows.

signal rematch_requested
signal return_to_lobby_requested()
signal return_title_requested

const INK_OUTLINE := Color(0.055, 0.028, 0.022, 0.98)

## Subtle emerald voice-connected indicator dot for multiplayer post-match screen (zero emojis!)
class _VoiceActiveDot extends Control:
	func _init() -> void:
		custom_minimum_size = Vector2(10, 10)
		size_flags_vertical = Control.SIZE_SHRINK_CENTER
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var c := size * 0.5
		draw_circle(c, 4.6, Color(CrooksTheme.FELT_SAFE.r, CrooksTheme.FELT_SAFE.g, CrooksTheme.FELT_SAFE.b, 0.30))
		draw_circle(c, 2.8, CrooksTheme.FELT_SAFE)
		draw_arc(c, 2.8, 0.0, TAU, 14, Color(0.05, 0.03, 0.03, 0.9), 1.0, true)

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
var _last_won := false
var _last_winner_name := ""
var _last_night := 1
var _last_human: Dictionary = {}

var _glow_tw: Tween = null
var _wait_tw: Tween = null

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	theme = CrooksTheme.get_theme()
	_build_ui()
	L10n.on_change(Callable(self, "refresh_locale"))

func _make_comic_title(text: String, font_size: int, col: Color = CrooksTheme.BRASS_HOT, outline_px := 5) -> Label:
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
	l.add_theme_constant_override("shadow_offset_y", 4)
	return l

func _build_ui() -> void:
	var scrim := ColorRect.new()
	scrim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	scrim.color = Color(0.045, 0.020, 0.022, 0.85)
	scrim.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(scrim)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)

	# Riveted Charcoal Poker Ledger Sheet
	_sheet = PanelContainer.new()
	_sheet.custom_minimum_size = Vector2(628, 428)
	_sheet.add_theme_stylebox_override("panel", CrooksTheme.make_poker_velvet_style(36.0, 24.0, false))
	CrooksTheme.attach_poker_frame(_sheet, CrooksTheme.BRASS_GOLD)
	center.add_child(_sheet)

	var col := VBoxContainer.new()
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	col.add_theme_constant_override("separation", 10)
	_sheet.add_child(col)

	# Compact Brass Crest Seal with soft radial aura
	var seal_wrap := Control.new()
	seal_wrap.custom_minimum_size = Vector2(96, 74)
	seal_wrap.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	seal_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(seal_wrap)

	_seal_glow = CrooksTheme.make_radial_glow(Color.WHITE, 0.55)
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

	# Burgundy-Velvet Header Accent Rank Ribbon with Cinzel Roman Numeral
	var rank_row := HBoxContainer.new()
	rank_row.alignment = BoxContainer.ALIGNMENT_CENTER
	rank_row.add_theme_constant_override("separation", 12)
	rank_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(rank_row)

	var left_wing := CrooksTheme.make_fading_rule(CrooksTheme.BRASS_GOLD, 72.0, 2.0, true, false, 0.72)
	left_wing.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	rank_row.add_child(left_wing)

	_rank_pill = PanelContainer.new()
	_rank_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rank_pill.add_theme_stylebox_override("panel", _make_burgundy_ribbon_style(CrooksTheme.BRASS_GOLD))
	var rp_row := HBoxContainer.new()
	rp_row.alignment = BoxContainer.ALIGNMENT_CENTER
	rp_row.add_theme_constant_override("separation", 8)
	rp_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rank_title_lbl = CrooksTheme.make_label(L10n.pick("酒馆之王", "Tavern King"), 14, CrooksTheme.BRASS_HOT, false, true)
	var dot := CrooksTheme.ArtDecoDiamond.new(CrooksTheme.BRASS_HOT, Vector2(8, 8))
	dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_rank_roman_lbl = CrooksTheme.make_label("VII", 14, CrooksTheme.BRASS_HOT, true, true)
	rp_row.add_child(_rank_title_lbl)
	rp_row.add_child(dot)
	rp_row.add_child(_rank_roman_lbl)
	_rank_pill.add_child(rp_row)
	rank_row.add_child(_rank_pill)

	var right_wing := CrooksTheme.make_fading_rule(CrooksTheme.BRASS_GOLD, 72.0, 2.0, false, true, 0.72)
	right_wing.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	rank_row.add_child(right_wing)

	_headline_lbl = _make_comic_title(L10n.pick("牌局终结", "GAME OVER"), 40, CrooksTheme.BRASS_HOT, 5)
	_headline_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(_headline_lbl)

	_winner_lbl = CrooksTheme.make_label("", 17, CrooksTheme.PARCHMENT, false, true)
	_winner_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(_winner_lbl)

	_top_div = CrooksTheme.ArtDecoDivider.new(380.0, CrooksTheme.BRASS_GOLD, false, false)
	_top_div.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	col.add_child(_top_div)

	_stats_row = HBoxContainer.new()
	_stats_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_stats_row.add_theme_constant_override("separation", 12)
	col.add_child(_stats_row)

	var bot_rule := CrooksTheme.make_fading_rule(CrooksTheme.BRASS_GOLD, 340.0, 1.0, true, true, 0.45)
	bot_rule.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	col.add_child(bot_rule)

	# Warm multiplayer voice-connected note (shown in network mode)
	_voice_hint_row = HBoxContainer.new()
	_voice_hint_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_voice_hint_row.add_theme_constant_override("separation", 8)
	_voice_hint_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_voice_hint_row.visible = false
	_voice_hint_row.add_child(_VoiceActiveDot.new())
	_voice_hint_lbl = CrooksTheme.make_label(L10n.pick("语聊保持连通 · 可留桌复盘或返回房间换人", "Voice stays live · Recap here or return to room"), 13, CrooksTheme.PARCHMENT, false, false)
	_voice_hint_row.add_child(_voice_hint_lbl)
	col.add_child(_voice_hint_row)

	# Burgundy-velvet client waiting pill (shown for non-host clients in network mode)
	_client_wait_pill = PanelContainer.new()
	_client_wait_pill.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_client_wait_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_client_wait_pill.visible = false
	_client_wait_pill.add_theme_stylebox_override("panel", CrooksTheme.make_poker_velvet_style(18.0, 8.0, true))
	var cw_row := HBoxContainer.new()
	cw_row.alignment = BoxContainer.ALIGNMENT_CENTER
	cw_row.add_theme_constant_override("separation", 9)
	cw_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_client_wait_diamond = CrooksTheme.ArtDecoDiamond.new(CrooksTheme.BRASS_HOT, Vector2(9, 9))
	_client_wait_diamond.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_client_wait_lbl = CrooksTheme.make_label(L10n.pick("等待房主开启下一局或返回房间…", "Waiting for host to start rematch or return…"), 14, CrooksTheme.BRASS_HOT, false, true)
	cw_row.add_child(_client_wait_diamond)
	cw_row.add_child(_client_wait_lbl)
	_client_wait_pill.add_child(cw_row)
	col.add_child(_client_wait_pill)

	# Style C Action Row: Iconic Crimson-Gold 3D Rematch CTA + Chunky Beveled Secondary Buttons
	var btn_row := HBoxContainer.new()
	btn_row.alignment = BoxContainer.ALIGNMENT_CENTER
	btn_row.add_theme_constant_override("separation", 14)
	col.add_child(btn_row)

	# Primary Rematch CTA (do NOT override styleboxes!)
	_rematch_btn = CrooksTheme.make_primary_brass_cta(L10n.pick("再来一局", "Play Again"), Vector2(204, 46))
	_rematch_btn.pressed.connect(func() -> void: rematch_requested.emit())
	btn_row.add_child(_rematch_btn)

	_lobby_btn = CrooksTheme.make_ghost_button(L10n.pick("返回房间候场", "Back to Lobby"), 15, Vector2(198, 46), CrooksTheme.FELT_SAFE)
	_lobby_btn.visible = false
	_lobby_btn.pressed.connect(func() -> void: return_to_lobby_requested.emit())
	btn_row.add_child(_lobby_btn)

	_title_btn = CrooksTheme.make_ghost_button(L10n.pick("返回标题", "Main Menu"), 15, Vector2(196, 46), CrooksTheme.BRASS_GOLD)
	_title_btn.pressed.connect(func() -> void: return_title_requested.emit())
	btn_row.add_child(_title_btn)

	_apply_network_mode_ui()

func _make_burgundy_ribbon_style(accent: Color) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.48, 0.10, 0.15, 0.98)
	sb.border_color = accent
	sb.border_width_left = 2
	sb.border_width_right = 2
	sb.border_width_top = 2
	sb.border_width_bottom = 3
	sb.set_corner_radius_all(6)
	sb.shadow_color = Color(0.03, 0.012, 0.015, 0.72)
	sb.shadow_size = 5
	sb.shadow_offset = Vector2(0, 2)
	sb.content_margin_left = 16.0
	sb.content_margin_right = 16.0
	sb.content_margin_top = 4.0
	sb.content_margin_bottom = 4.0
	return sb

func _style_beveled_secondary(btn: Button, accent: Color) -> void:
	var is_danger := (accent == CrooksTheme.BLOOD_DANGER)
	var norm := StyleBoxFlat.new()
	norm.bg_color = Color(0.32, 0.085, 0.105, 0.96) if is_danger else Color(0.145, 0.112, 0.125, 0.96)
	norm.border_color = Color(0.06, 0.03, 0.035, 1.0)
	norm.border_width_left = 2
	norm.border_width_right = 2
	norm.border_width_top = 2
	norm.border_width_bottom = 4
	norm.set_corner_radius_all(6)
	norm.content_margin_left = 16.0
	norm.content_margin_right = 16.0
	norm.content_margin_top = 6.0
	norm.content_margin_bottom = 6.0

	var hov := norm.duplicate() as StyleBoxFlat
	hov.bg_color = Color(0.44, 0.11, 0.13, 0.98) if is_danger else Color(0.22, 0.16, 0.18, 0.98)
	hov.border_color = CrooksTheme.BLOOD_DANGER if is_danger else CrooksTheme.BRASS_GOLD

	var pr := hov.duplicate() as StyleBoxFlat
	pr.border_width_bottom = 2
	pr.content_margin_top = 8.0
	pr.content_margin_bottom = 4.0

	btn.add_theme_stylebox_override("normal", norm)
	btn.add_theme_stylebox_override("hover", hov)
	btn.add_theme_stylebox_override("focus", hov)
	btn.add_theme_stylebox_override("pressed", pr)
	btn.add_theme_color_override("font_color", CrooksTheme.PARCHMENT)
	btn.add_theme_color_override("font_hover_color", CrooksTheme.BRASS_HOT)
	btn.add_theme_color_override("font_focus_color", CrooksTheme.BRASS_HOT)

func _stop_wait_tween() -> void:
	if _wait_tw != null and _wait_tw.is_valid():
		_wait_tw.kill()
	_wait_tw = null

func _apply_network_mode_ui() -> void:
	_stop_wait_tween()
	if _rematch_btn == null:
		return

	if not _is_network:
		_sheet.custom_minimum_size = Vector2(628, 428)
		_voice_hint_row.visible = false
		_client_wait_pill.visible = false
		_rematch_btn.visible = true
		_lobby_btn.visible = false
		_title_btn.visible = true
		_rematch_btn.text = L10n.pick("再来一局", "Play Again")
		_title_btn.text = L10n.pick("返回标题", "Main Menu")
		_style_beveled_secondary(_title_btn, CrooksTheme.BRASS_GOLD)
		_title_btn.custom_minimum_size = Vector2(196, 46)
	elif _is_host:
		_sheet.custom_minimum_size = Vector2(736, 452)
		_voice_hint_row.visible = true
		_voice_hint_lbl.text = L10n.pick("语聊保持连通 · 可留桌复盘或返回房间换人", "Voice stays live · Recap here or return to room")
		_client_wait_pill.visible = false
		_rematch_btn.visible = true
		_lobby_btn.visible = true
		_title_btn.visible = true
		_rematch_btn.text = L10n.pick("原班再来一局", "Rematch")
		_lobby_btn.text = L10n.pick("返回房间候场", "Back to Lobby")
		_title_btn.text = L10n.pick("解散并返回标题", "Disband & Exit")
		_style_beveled_secondary(_title_btn, CrooksTheme.BLOOD_DANGER)
		_title_btn.custom_minimum_size = Vector2(214, 46)
	else:
		_sheet.custom_minimum_size = Vector2(628, 456)
		_voice_hint_row.visible = true
		_voice_hint_lbl.text = L10n.pick("语聊保持连通 · 可留桌复盘", "Voice stays live · Recap at table")
		_client_wait_lbl.text = L10n.pick("等待房主开启下一局或返回房间…", "Waiting for host to start rematch or return…")
		_client_wait_pill.visible = true
		_rematch_btn.visible = false
		_lobby_btn.visible = false
		_title_btn.visible = true
		_title_btn.text = L10n.pick("离开房间", "Leave Room")
		_style_beveled_secondary(_title_btn, CrooksTheme.BRASS_GOLD)
		_title_btn.custom_minimum_size = Vector2(204, 46)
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
			return {"title": L10n.pick("酒馆之王", "Tavern King"), "roman": "VII", "accent": CrooksTheme.BRASS_HOT}
		return {"title": L10n.pick("幸存老千", "Last Crook"), "roman": "V", "accent": CrooksTheme.BRASS_GOLD}
	if survived >= 2:
		return {"title": L10n.pick("命硬赌徒", "Lucky Gambler"), "roman": "III", "accent": CrooksTheme.PARCHMENT}
	if swindles >= 1:
		return {"title": L10n.pick("毒舌老千", "Sly Swindler"), "roman": "II", "accent": CrooksTheme.BRASS_GOLD}
	return {"title": L10n.pick("伏桌亡魂", "Table Ghost"), "roman": "I", "accent": CrooksTheme.BLOOD_DANGER}

func _make_stat_cell(label_txt: String, val_txt: String) -> PanelContainer:
	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(108, 62)
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.20, 0.068, 0.098, 0.90)
	sb.border_color = Color(CrooksTheme.BRASS_GOLD.r, CrooksTheme.BRASS_GOLD.g, CrooksTheme.BRASS_GOLD.b, 0.65)
	sb.border_width_left = 2
	sb.border_width_right = 2
	sb.border_width_top = 1
	sb.border_width_bottom = 3
	sb.set_corner_radius_all(6)
	sb.content_margin_left = 10.0
	sb.content_margin_right = 10.0
	sb.content_margin_top = 6.0
	sb.content_margin_bottom = 6.0
	card.add_theme_stylebox_override("panel", sb)

	var v := VBoxContainer.new()
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", 2)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var val_l := CrooksTheme.make_label(val_txt, 24, CrooksTheme.BRASS_HOT, true, true)
	val_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var cap_l := CrooksTheme.make_label(label_txt, 12, CrooksTheme.PARCHMENT, false, true)
	cap_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(val_l)
	v.add_child(cap_l)
	card.add_child(v)
	return card

func _stop_glow_tween() -> void:
	if _glow_tw != null and _glow_tw.is_valid():
		_glow_tw.kill()

func show_result(won: bool, winner_name: String, night: int, human: Dictionary, animate := true) -> void:
	_last_won = won
	_last_winner_name = winner_name
	_last_night = night
	_last_human = human.duplicate(true)
	_stop_glow_tween()

	_headline_lbl.text = L10n.pick("唯一幸存者", "SOLE SURVIVOR") if won else L10n.pick("牌局终结", "GAME OVER")
	_headline_lbl.add_theme_color_override("font_color", Color(0.988, 0.878, 0.545) if won else CrooksTheme.BLOOD_DANGER)
	_winner_lbl.text = L10n.pick("今晚赢家  ·  %s", "TONIGHT'S WINNER  ·  %s", [winner_name if not winner_name.is_empty() else L10n.pick("无人生还", "No Survivors")])
	var accent := CrooksTheme.BRASS_GOLD if won else CrooksTheme.BLOOD_DANGER
	_top_div.accent_color = accent
	_sheet.add_theme_stylebox_override("panel", CrooksTheme.make_poker_velvet_style(36.0, 24.0, false))

	var rank := _compute_rank(won, night, human)
	var r_acc: Color = rank["accent"]
	_rank_title_lbl.text = str(rank["title"])
	_rank_title_lbl.add_theme_color_override("font_color", r_acc)
	_rank_roman_lbl.text = str(rank["roman"])
	_rank_roman_lbl.add_theme_color_override("font_color", CrooksTheme.BRASS_HOT if won else r_acc)
	_rank_pill.add_theme_stylebox_override("panel", _make_burgundy_ribbon_style(r_acc))

	_seal_glow.modulate = CrooksTheme.BRASS_GOLD if won else CrooksTheme.BLOOD_DANGER
	_seal_glow.modulate.a = 0.82 if won else 0.48

	for ch in _stats_row.get_children():
		_stats_row.remove_child(ch)
		ch.queue_free()
	var stat_defs := [
		[L10n.pick("存活夜数", "Nights"), CrooksTheme.to_roman(night)],
		[L10n.pick("买入黑盒", "Bought"), str(int(human.get("boxes_bought", 0)))],
		[L10n.pick("成功坑人", "Swindles"), str(int(human.get("swindles", 0)))],
		[L10n.pick("空枪逃生", "Clicks"), str(int(human.get("bombs_survived", 0)))],
	]
	for i in range(stat_defs.size()):
		_stats_row.add_child(_make_stat_cell(stat_defs[i][0], stat_defs[i][1]))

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

func refresh_locale() -> void:
	if visible:
		show_result(_last_won, _last_winner_name, _last_night, _last_human, false)
	else:
		_apply_network_mode_ui()
