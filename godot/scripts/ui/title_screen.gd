class_name TitleScreen
extends Control

## Liar's Bar-Style Standing Character Lineup Title Screen for Crook's Bar.
## - Top: Compact bilingual Crook's Bar title crest + subtle subtitle (zero clutter).
## - Center: 100% open unobstructed 3D stage displaying all 4 full-body standing characters,
##   with clickable diegetic foot nameplates & vector checkmark badges locked directly under their shoes.
## - Bottom: Compact selected-character funny bio/trait strip + clean action buttons + keycap legend.
## - Strictly obeys CrooksTheme & crooks-bar-ui skill: dual-font NotoSerifSC + Cinzel, zero emojis,
##   zero ASCII widgets, zero opaque sidebars blocking 3D characters, responsive at 1600x900 & 1280x720.

signal play_requested
signal multiplayer_requested
signal guide_requested
signal settings_requested
signal quit_requested
signal character_selected(index: int)
signal ui_sfx(key: String)

## Custom etched circular brass checkmark glyph (zero emojis / Unicode hacks!)
class _CheckBadge extends Control:
	var selected := false:
		set(v):
			if selected != v:
				selected = v
				queue_redraw()
	var hovered := false:
		set(v):
			if hovered != v:
				hovered = v
				queue_redraw()

	func _init() -> void:
		custom_minimum_size = Vector2(22, 22)
		size_flags_vertical = Control.SIZE_SHRINK_CENTER
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var c := size * 0.5
		var r := minf(size.x, size.y) * 0.42
		if selected:
			draw_circle(c, r, Color(CrooksTheme.FELT_SAFE.r, CrooksTheme.FELT_SAFE.g, CrooksTheme.FELT_SAFE.b, 0.24))
			draw_arc(c, r, 0.0, TAU, 24, CrooksTheme.FELT_SAFE, 1.8, true)
			var p1 := c + Vector2(-r * 0.44, 0.2)
			var p2 := c + Vector2(-r * 0.10, r * 0.36)
			var p3 := c + Vector2(r * 0.48, -r * 0.34)
			draw_line(p1, p2, CrooksTheme.BRASS_HOT, 2.2, true)
			draw_line(p2, p3, CrooksTheme.BRASS_HOT, 2.2, true)
		else:
			var ring_col := CrooksTheme.BRASS_GOLD if hovered else Color(CrooksTheme.BRASS_DIM.r, CrooksTheme.BRASS_DIM.g, CrooksTheme.BRASS_DIM.b, 0.65)
			draw_circle(c, r, Color(CrooksTheme.INK_DEEP.r, CrooksTheme.INK_DEEP.g, CrooksTheme.INK_DEEP.b, 0.45))
			draw_arc(c, r, 0.0, TAU, 24, ring_col, 1.4, true)
			if hovered:
				draw_circle(c, r * 0.32, Color(CrooksTheme.BRASS_GOLD.r, CrooksTheme.BRASS_GOLD.g, CrooksTheme.BRASS_GOLD.b, 0.80))

var _top_header: Control
var _bottom_dock: Control
var _foot_layer: Control
var _foot_plates: Dictionary = {}  # char_id -> Dictionary
var _action_btns: Array[Button] = []

var _char_info_wrap: VBoxContainer
var _char_name_lbl: Label
var _tags_row: HBoxContainer
var _char_quote_lbl: Label
var _char_swap_tw: Tween = null
var _keycaps: Dictionary = {}

var _selected_idx := 3
var _hovered_cid := ""
var _last_anchors: Dictionary = {}

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	theme = CrooksTheme.get_theme()
	_build_ui()

func _build_ui() -> void:
	# 1. Ultra-Light Top & Bottom Feathered Ink Scrims (Center 70% stays 100% unobstructed!)
	var top_curtain := TextureRect.new()
	top_curtain.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	top_curtain.offset_bottom = 136
	top_curtain.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_curtain.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	var tgrad := Gradient.new()
	tgrad.colors = PackedColorArray([
		Color(CrooksTheme.INK_DEEP.r, CrooksTheme.INK_DEEP.g, CrooksTheme.INK_DEEP.b, 0.78),
		Color(CrooksTheme.INK_DEEP.r, CrooksTheme.INK_DEEP.g, CrooksTheme.INK_DEEP.b, 0.36),
		Color(CrooksTheme.INK_DEEP.r, CrooksTheme.INK_DEEP.g, CrooksTheme.INK_DEEP.b, 0.0),
	])
	tgrad.offsets = PackedFloat32Array([0.0, 0.55, 1.0])
	var tgtex := GradientTexture2D.new()
	tgtex.gradient = tgrad
	tgtex.fill_from = Vector2(0.5, 0.0)
	tgtex.fill_to = Vector2(0.5, 1.0)
	tgtex.width = 16
	tgtex.height = 96
	top_curtain.texture = tgtex
	add_child(top_curtain)

	var bot_curtain := TextureRect.new()
	bot_curtain.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	bot_curtain.offset_top = -196
	bot_curtain.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bot_curtain.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	var bgrad := Gradient.new()
	bgrad.colors = PackedColorArray([
		Color(CrooksTheme.INK_DEEP.r, CrooksTheme.INK_DEEP.g, CrooksTheme.INK_DEEP.b, 0.0),
		Color(CrooksTheme.INK_DEEP.r, CrooksTheme.INK_DEEP.g, CrooksTheme.INK_DEEP.b, 0.56),
		Color(CrooksTheme.INK_DEEP.r, CrooksTheme.INK_DEEP.g, CrooksTheme.INK_DEEP.b, 0.88),
	])
	bgrad.offsets = PackedFloat32Array([0.0, 0.48, 1.0])
	var bgtex := GradientTexture2D.new()
	bgtex.gradient = bgrad
	bgtex.fill_from = Vector2(0.5, 0.0)
	bgtex.fill_to = Vector2(0.5, 1.0)
	bgtex.width = 16
	bgtex.height = 128
	bot_curtain.texture = bgtex
	add_child(bot_curtain)

	# 2. Compact Centered Top Bilingual Title Crest (Never touches character heads!)
	var header := VBoxContainer.new()
	header.anchor_left = 0.5
	header.anchor_right = 0.5
	header.anchor_top = 0.0
	header.anchor_bottom = 0.0
	header.grow_horizontal = Control.GROW_DIRECTION_BOTH
	header.offset_left = -300
	header.offset_right = 300
	header.offset_top = 14
	header.offset_bottom = 104
	header.alignment = BoxContainer.ALIGNMENT_BEGIN
	header.add_theme_constant_override("separation", 4)
	header.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(header)
	_top_header = header

	var title_row := HBoxContainer.new()
	title_row.alignment = BoxContainer.ALIGNMENT_CENTER
	title_row.add_theme_constant_override("separation", 12)
	title_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	header.add_child(title_row)

	var crest_tex := CrooksTheme.load_tex(CrooksTheme.TEX_LOGO_CREST)
	if crest_tex != null:
		var crest := TextureRect.new()
		crest.texture = crest_tex
		crest.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		crest.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		crest.custom_minimum_size = Vector2(40, 40)
		crest.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		crest.mouse_filter = Control.MOUSE_FILTER_IGNORE
		title_row.add_child(crest)

	var zh_title := CrooksTheme.make_label("奸商酒馆", 30, CrooksTheme.BRASS_HOT, false, true)
	zh_title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	title_row.add_child(zh_title)

	var diamond := CrooksTheme.ArtDecoDiamond.new(CrooksTheme.BRASS_GOLD, Vector2(8, 8))
	diamond.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	title_row.add_child(diamond)

	var en_title := CrooksTheme.make_label("CROOK'S BAR", 17, CrooksTheme.BRASS_GOLD, true, true)
	en_title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	title_row.add_child(en_title)

	var top_rule := CrooksTheme.make_fading_rule(CrooksTheme.BRASS_GOLD, 340.0, 1.0, true, true, 0.56)
	top_rule.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	header.add_child(top_rule)

	var sub_lbl := CrooksTheme.make_label("挑一名酒馆老千 · 点击角色或按 Q / E · A / D 切换", 13, CrooksTheme.ASH_MUTED, false, false)
	sub_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	header.add_child(sub_lbl)

	# 3. Diegetic Foot Nameplate Layer (Positioned directly under each standing character's 3D shoes!)
	_foot_layer = Control.new()
	_foot_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_foot_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_foot_layer)

	_foot_plates.clear()
	for i in range(GameCore.CHARACTER_ORDER.size()):
		var cid: String = GameCore.CHARACTER_ORDER[i]
		var prof: Dictionary = GameCore.CHARACTERS[cid]
		var plate := _make_foot_plate(i, cid, prof)
		_foot_layer.add_child(plate["btn"])
		_foot_plates[cid] = plate

	# 4. Compact Bottom Dock: Selected Character Bio Pill + Clean Action Row
	var dock := VBoxContainer.new()
	dock.anchor_left = 0.5
	dock.anchor_right = 0.5
	dock.anchor_top = 1.0
	dock.anchor_bottom = 1.0
	dock.grow_horizontal = Control.GROW_DIRECTION_BOTH
	dock.grow_vertical = Control.GROW_DIRECTION_BEGIN
	dock.offset_left = -420
	dock.offset_right = 420
	dock.offset_top = -132
	dock.offset_bottom = -16
	dock.alignment = BoxContainer.ALIGNMENT_END
	dock.add_theme_constant_override("separation", 10)
	dock.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dock)
	_bottom_dock = dock

	# Selected Character Compact Bio & Trait Pill
	var bio_pill := PanelContainer.new()
	bio_pill.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	bio_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var bio_sb := StyleBoxFlat.new()
	bio_sb.bg_color = Color(CrooksTheme.INK_DEEP.r * 1.2, CrooksTheme.INK_DEEP.g * 1.1, CrooksTheme.INK_DEEP.b * 1.0, 0.72)
	bio_sb.border_color = Color(CrooksTheme.BRASS_DIM.r, CrooksTheme.BRASS_DIM.g, CrooksTheme.BRASS_DIM.b, 0.48)
	bio_sb.set_border_width_all(1)
	bio_sb.set_corner_radius_all(4)
	bio_sb.content_margin_left = 20.0
	bio_sb.content_margin_right = 20.0
	bio_sb.content_margin_top = 7.0
	bio_sb.content_margin_bottom = 7.0
	bio_pill.add_theme_stylebox_override("panel", bio_sb)
	dock.add_child(bio_pill)

	_char_info_wrap = VBoxContainer.new()
	_char_info_wrap.alignment = BoxContainer.ALIGNMENT_CENTER
	_char_info_wrap.add_theme_constant_override("separation", 3)
	_char_info_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bio_pill.add_child(_char_info_wrap)

	var bio_top := HBoxContainer.new()
	bio_top.alignment = BoxContainer.ALIGNMENT_CENTER
	bio_top.add_theme_constant_override("separation", 10)
	bio_top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_char_info_wrap.add_child(bio_top)

	_char_name_lbl = CrooksTheme.make_label("", 18, CrooksTheme.BRASS_HOT, false, true)
	_char_name_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	bio_top.add_child(_char_name_lbl)

	_tags_row = HBoxContainer.new()
	_tags_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_tags_row.add_theme_constant_override("separation", 6)
	_tags_row.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_tags_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bio_top.add_child(_tags_row)

	var quote_sep := CrooksTheme.make_label("·", 14, CrooksTheme.BRASS_DIM, false, false)
	quote_sep.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	bio_top.add_child(quote_sep)

	_char_quote_lbl = CrooksTheme.make_label("", 14, CrooksTheme.PARCHMENT, false, false)
	_char_quote_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	bio_top.add_child(_char_quote_lbl)

	# Clean Action Button Bar
	var btn_row := HBoxContainer.new()
	btn_row.alignment = BoxContainer.ALIGNMENT_CENTER
	btn_row.add_theme_constant_override("separation", 12)
	btn_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dock.add_child(btn_row)

	var play_btn := CrooksTheme.make_noir_button("开始单人局", 17, Vector2(182, 44), CrooksTheme.BRASS_GOLD, "SPACE")
	play_btn.pressed.connect(func() -> void:
		ui_sfx.emit("click")
		play_requested.emit()
	)
	btn_row.add_child(play_btn)

	var mp_btn := CrooksTheme.make_noir_button("联机开黑", 16, Vector2(128, 44), CrooksTheme.BRASS_DIM)
	mp_btn.pressed.connect(func() -> void:
		ui_sfx.emit("click")
		multiplayer_requested.emit()
	)
	btn_row.add_child(mp_btn)

	var rules_btn := CrooksTheme.make_noir_button("规则", 16, Vector2(110, 44), CrooksTheme.BRASS_DIM, "F1")
	rules_btn.pressed.connect(func() -> void:
		ui_sfx.emit("click")
		guide_requested.emit()
	)
	btn_row.add_child(rules_btn)

	var settings_btn := CrooksTheme.make_noir_button("设置", 16, Vector2(98, 44), CrooksTheme.BRASS_DIM)
	settings_btn.pressed.connect(func() -> void:
		ui_sfx.emit("click")
		settings_requested.emit()
	)
	btn_row.add_child(settings_btn)

	var quit_btn := CrooksTheme.make_noir_button("退出", 15, Vector2(86, 44), Color(CrooksTheme.ASH_MUTED.r, CrooksTheme.ASH_MUTED.g, CrooksTheme.ASH_MUTED.b, 0.72))
	quit_btn.pressed.connect(func() -> void:
		ui_sfx.emit("click")
		quit_requested.emit()
	)
	btn_row.add_child(quit_btn)

	_action_btns = [play_btn, mp_btn, rules_btn, settings_btn, quit_btn]
	for b in _action_btns:
		b.focus_entered.connect(func() -> void: ui_sfx.emit("click"))
		b.mouse_entered.connect(func() -> void: b.grab_focus())
	_wire_focus_neighbors()

	# 5. Compact Bottom-Right Physical Keycap Legend
	var keys_box := VBoxContainer.new()
	keys_box.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	keys_box.grow_vertical = Control.GROW_DIRECTION_BEGIN
	keys_box.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	keys_box.offset_left = -218
	keys_box.offset_right = -20
	keys_box.offset_top = -126
	keys_box.offset_bottom = -16
	keys_box.alignment = BoxContainer.ALIGNMENT_END
	keys_box.add_theme_constant_override("separation", 5)
	keys_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(keys_box)

	var kc_char := CrooksTheme.make_keycap_row("Q / E", "切换老千", CrooksTheme.BRASS_GOLD, false, true)
	var kc_nav := CrooksTheme.make_keycap_row("TAB", "导航按钮", CrooksTheme.BRASS_DIM, false, true)
	var kc_guide := CrooksTheme.make_keycap_row("F1", "酒馆法则", CrooksTheme.BRASS_GOLD, false, true)
	var kc_start := CrooksTheme.make_keycap_row("SPACE", "入座开局", CrooksTheme.BRASS_HOT, true, true)
	kc_char["cap"].set_meta("_cap_highlight", false)
	kc_nav["cap"].set_meta("_cap_highlight", false)
	kc_guide["cap"].set_meta("_cap_highlight", false)
	kc_start["cap"].set_meta("_cap_highlight", true)
	keys_box.add_child(kc_char["row"])
	keys_box.add_child(kc_nav["row"])
	keys_box.add_child(kc_guide["row"])
	keys_box.add_child(kc_start["row"])
	_keycaps = {
		"CHAR": kc_char,
		"NAV": kc_nav,
		"GUIDE": kc_guide,
		"START": kc_start,
	}

	_layout_fallback_foot_plates()
	set_selected_character(_selected_idx, false)

func _make_foot_plate(idx: int, cid: String, prof: Dictionary) -> Dictionary:
	var btn := Button.new()
	btn.focus_mode = Control.FOCUS_NONE
	btn.custom_minimum_size = Vector2(154, 48)
	btn.size = Vector2(154, 48)
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND

	var vb := VBoxContainer.new()
	vb.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	vb.alignment = BoxContainer.ALIGNMENT_CENTER
	vb.add_theme_constant_override("separation", 2)
	vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	btn.add_child(vb)

	var top_row := HBoxContainer.new()
	top_row.alignment = BoxContainer.ALIGNMENT_CENTER
	top_row.add_theme_constant_override("separation", 7)
	top_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(top_row)

	var badge := _CheckBadge.new()
	top_row.add_child(badge)

	var name_lbl := CrooksTheme.make_label(str(prof["name"]), 18, CrooksTheme.PARCHMENT, false, true)
	name_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	top_row.add_child(name_lbl)

	var en_lbl := CrooksTheme.make_label(str(prof["en"]).to_upper(), 10, CrooksTheme.ASH_MUTED, true, true)
	en_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(en_lbl)

	var rule := CrooksTheme.make_fading_rule(CrooksTheme.BRASS_HOT, 118.0, 2.0, true, true, 0.90)
	rule.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	rule.modulate.a = 0.0
	vb.add_child(rule)

	btn.pressed.connect(func() -> void:
		set_selected_character(idx, true)
		character_selected.emit(idx)
	)
	btn.mouse_entered.connect(func() -> void:
		set_hovered_character(cid)
	)
	btn.mouse_exited.connect(func() -> void:
		if _hovered_cid == cid:
			set_hovered_character("")
	)

	return {
		"idx": idx,
		"cid": cid,
		"btn": btn,
		"badge": badge,
		"name_lbl": name_lbl,
		"en_lbl": en_lbl,
		"rule": rule,
	}

func _layout_fallback_foot_plates() -> void:
	var vp := get_viewport_rect().size
	if vp.x < 10.0 or vp.y < 10.0:
		vp = Vector2(1600.0, 900.0)
	var xs := [0.21, 0.405, 0.595, 0.79]
	var y_px := vp.y * 0.765
	for i in range(GameCore.CHARACTER_ORDER.size()):
		var cid: String = GameCore.CHARACTER_ORDER[i]
		if _foot_plates.has(cid):
			var btn: Button = _foot_plates[cid]["btn"]
			btn.position = Vector2(vp.x * float(xs[i]) - btn.size.x * 0.5, y_px)

## Positions all 4 clickable diegetic foot nameplates directly under each standing character's 3D shoes!
func update_lineup_anchors(anchors: Dictionary) -> void:
	if anchors.is_empty():
		_layout_fallback_foot_plates()
		return
	_last_anchors = anchors
	var vp := get_viewport_rect().size
	if vp.x < 10.0 or vp.y < 10.0:
		return
	# Keep foot plates cleanly BELOW shoes and safely ABOVE the bottom bio/action dock at every resolution!
	var max_plate_y := vp.y - 186.0
	for cid in _foot_plates.keys():
		var plate: Dictionary = _foot_plates[cid]
		var btn: Button = plate["btn"]
		if not anchors.has(cid) or not bool(anchors[cid].get("visible", false)):
			btn.visible = false
			continue
		btn.visible = true
		var foot: Vector2 = anchors[cid]["foot"]
		var px := clampf(foot.x - btn.size.x * 0.5, 16.0, vp.x - btn.size.x - 16.0)
		var py := clampf(foot.y + 18.0, vp.y * 0.58, max_plate_y)
		btn.position = Vector2(px, py)

func _make_tag_pill(tag_text: String) -> PanelContainer:
	var p := PanelContainer.new()
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(CrooksTheme.WOOD_DARK.r, CrooksTheme.WOOD_DARK.g, CrooksTheme.WOOD_DARK.b, 0.84)
	sb.border_color = Color(CrooksTheme.BRASS_DIM.r, CrooksTheme.BRASS_DIM.g, CrooksTheme.BRASS_DIM.b, 0.65)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(3)
	sb.content_margin_left = 8.0
	sb.content_margin_right = 8.0
	sb.content_margin_top = 1.0
	sb.content_margin_bottom = 1.0
	p.add_theme_stylebox_override("panel", sb)
	var lbl := CrooksTheme.make_label(tag_text, 12, CrooksTheme.BRASS_GOLD, false, false)
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	p.add_child(lbl)
	return p

func _wire_focus_neighbors() -> void:
	for i in range(_action_btns.size()):
		var b: Button = _action_btns[i]
		var prev_b: Button = _action_btns[(i - 1 + _action_btns.size()) % _action_btns.size()]
		var next_b: Button = _action_btns[(i + 1) % _action_btns.size()]
		b.focus_neighbor_left = prev_b.get_path()
		b.focus_neighbor_right = next_b.get_path()

func _refresh_foot_plate_styles() -> void:
	for raw_cid in _foot_plates.keys():
		var cid: String = str(raw_cid)
		var plate: Dictionary = _foot_plates[cid]
		var idx: int = int(plate["idx"])
		var sel: bool = (idx == _selected_idx)
		var hov: bool = (cid == _hovered_cid and not sel)
		var btn: Button = plate["btn"]
		var badge: _CheckBadge = plate["badge"]
		var name_lbl: Label = plate["name_lbl"]
		var en_lbl: Label = plate["en_lbl"]
		var rule: Control = plate["rule"]

		badge.selected = sel
		badge.hovered = hov

		var sb := StyleBoxFlat.new()
		sb.set_corner_radius_all(5)
		sb.content_margin_left = 10.0
		sb.content_margin_right = 10.0
		sb.content_margin_top = 4.0
		sb.content_margin_bottom = 4.0
		if sel:
			sb.bg_color = Color(CrooksTheme.INK_DEEP.r * 1.1, CrooksTheme.INK_DEEP.g * 1.1, CrooksTheme.INK_DEEP.b * 1.0, 0.72)
			sb.border_color = Color(CrooksTheme.BRASS_GOLD.r, CrooksTheme.BRASS_GOLD.g, CrooksTheme.BRASS_GOLD.b, 0.72)
			sb.set_border_width_all(1)
			sb.shadow_color = Color(CrooksTheme.BRASS_GOLD.r * 0.45, CrooksTheme.BRASS_GOLD.g * 0.35, CrooksTheme.BRASS_GOLD.b * 0.16, 0.42)
			sb.shadow_size = 8
		elif hov:
			sb.bg_color = Color(CrooksTheme.INK_DEEP.r, CrooksTheme.INK_DEEP.g, CrooksTheme.INK_DEEP.b, 0.56)
			sb.border_color = Color(CrooksTheme.BRASS_DIM.r, CrooksTheme.BRASS_DIM.g, CrooksTheme.BRASS_DIM.b, 0.55)
			sb.set_border_width_all(1)
		else:
			sb.bg_color = Color(CrooksTheme.INK_DEEP.r, CrooksTheme.INK_DEEP.g, CrooksTheme.INK_DEEP.b, 0.34)
			sb.border_color = Color(CrooksTheme.BRASS_DIM.r, CrooksTheme.BRASS_DIM.g, CrooksTheme.BRASS_DIM.b, 0.22)
			sb.set_border_width_all(1)

		btn.add_theme_stylebox_override("normal", sb)
		btn.add_theme_stylebox_override("hover", sb)
		btn.add_theme_stylebox_override("focus", sb)
		btn.add_theme_stylebox_override("pressed", sb)

		name_lbl.add_theme_color_override("font_color", CrooksTheme.BRASS_HOT if sel else (CrooksTheme.PARCHMENT if hov else Color(CrooksTheme.PARCHMENT.r, CrooksTheme.PARCHMENT.g, CrooksTheme.PARCHMENT.b, 0.78)))
		en_lbl.add_theme_color_override("font_color", CrooksTheme.BRASS_GOLD if sel else CrooksTheme.ASH_MUTED)
		rule.modulate.a = 1.0 if sel else (0.35 if hov else 0.0)

func set_hovered_character(char_id: String) -> void:
	if _hovered_cid == char_id:
		return
	_hovered_cid = char_id
	_refresh_foot_plate_styles()

func set_selected_character(idx: int, animate := true) -> void:
	var prev_idx := _selected_idx
	_selected_idx = clampi(idx, 0, GameCore.CHARACTER_ORDER.size() - 1)
	var cid: String = GameCore.CHARACTER_ORDER[_selected_idx]
	var prof: Dictionary = GameCore.CHARACTERS[cid]
	_char_name_lbl.text = str(prof["title"])
	_char_quote_lbl.text = str(prof["tagline"])

	for ch in _tags_row.get_children():
		_tags_row.remove_child(ch)
		ch.queue_free()
	var tags: Array = prof.get("tags", [str(prof.get("species", ""))])
	for t in tags:
		_tags_row.add_child(_make_tag_pill(str(t)))

	if animate and prev_idx != _selected_idx and is_inside_tree():
		if _char_swap_tw != null and _char_swap_tw.is_valid():
			_char_swap_tw.kill()
		_char_info_wrap.modulate.a = 0.0
		_char_swap_tw = _char_info_wrap.create_tween()
		_char_swap_tw.tween_property(_char_info_wrap, "modulate:a", 1.0, 0.18).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		if _foot_plates.has(cid):
			CrooksTheme.pop_control(_foot_plates[cid]["btn"], 1.07, 0.15)

	_refresh_foot_plate_styles()

func flash_keycap(key_id: String) -> void:
	if _keycaps.has(key_id):
		var entry: Dictionary = _keycaps[key_id]
		CrooksTheme.press_keycap(entry["cap"], entry["accent"])

func show_screen(animate := true) -> void:
	if animate:
		CrooksTheme.animate_overlay(self, true, _bottom_dock, 14.0)
	else:
		visible = true
		modulate.a = 1.0
	focus_default()

func hide_screen(animate := true) -> void:
	if animate and visible:
		CrooksTheme.animate_overlay(self, false, _bottom_dock, 10.0)
	else:
		visible = false

func focus_default() -> void:
	focus_action_bar(0)

func is_action_bar_focused() -> bool:
	var vp := get_viewport()
	if vp == null:
		return false
	var owner := vp.gui_get_focus_owner()
	return owner != null and _action_btns.has(owner)

func focus_action_bar(index: int = 0) -> void:
	if _action_btns.is_empty():
		return
	var clamped := clampi(index, 0, _action_btns.size() - 1)
	_action_btns[clamped].grab_focus()
