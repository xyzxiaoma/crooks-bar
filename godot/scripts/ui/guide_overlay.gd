class_name GuideOverlay
extends Control

## Frameless Illustrated 3-Card Tavern Guide (`酒馆法则`) for Crook's Bar.
## - Unmistakable Hero Header with high-contrast 1-sentence win condition pill.
## - 3 bespoke 1920s ink-engraved illustrations (`guide-step-1-bid.jpg`,
##   `guide-step-2-pass.jpg`, `guide-step-3-rent.jpg`) linked by custom-drawn
##   Art-Deco brass flow arrows (`01 -> 02 -> 03`).
## - Bold scannable typography with bright ivory copy and color-coded keywords.
## - Two crystal-clear bottom pill rows: Box Contents (4 items with GuideGlyphControl)
##   and Cheat Cards & Accurate Keybinds (real `card-peek.jpg` / `card-swap.jpg` art).
## - Budgeted strictly for Linux FreeType NotoSerifSC (~3x vertical metrics) across
##   1280x720, 1600x900, and 1920x1080 with zero overflow or clipping.

signal close_requested
signal ui_sfx(key: String)

const PAGE_COUNT := 1
const CARD_W := 1120.0
const CARD_H := 652.0

const IVORY_BRIGHT := Color(0.957, 0.906, 0.784)   # #F4E7C8
const EMERALD_BRIGHT := Color(0.361, 0.878, 0.588) # #5CE096
const CRIMSON_BRIGHT := Color(1.0, 0.388, 0.349)   # #FF6359
const AMBER_SNIPE := Color(0.961, 0.651, 0.220)    # #F5A638

const TEX_STEP_1 := "res://assets/ui/guide-step-1-bid.jpg"
const TEX_STEP_2 := "res://assets/ui/guide-step-2-pass.jpg"
const TEX_STEP_3 := "res://assets/ui/guide-step-3-rent.jpg"


## Custom-drawn vintage Art-Deco brass flow arrow linking Story Cards (01 -> 02 -> 03)
class _FlowArrowControl extends Control:
	var accent_color := CrooksTheme.BRASS_GOLD:
		set(v):
			accent_color = v
			queue_redraw()

	func _init(p_col: Color = CrooksTheme.BRASS_GOLD) -> void:
		accent_color = p_col
		custom_minimum_size = Vector2(30, 44)
		size_flags_vertical = Control.SIZE_SHRINK_CENTER
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var c := size * 0.5
		var ink := Color(0.04, 0.02, 0.015, 0.92)
		var hi := CrooksTheme.BRASS_HOT

		# Subtle warm lantern aura behind brass arrow
		draw_circle(c, 14.0, Color(accent_color.r, accent_color.g, accent_color.b, 0.16))

		# Trailing faceted brass diamond accent on left
		var dot_c := Vector2(c.x - 10.5, c.y)
		var dr := 2.8
		var dot_pts := PackedVector2Array([
			dot_c + Vector2(0.0, -dr),
			dot_c + Vector2(dr, 0.0),
			dot_c + Vector2(0.0, dr),
			dot_c + Vector2(-dr, 0.0),
		])
		draw_colored_polygon(dot_pts, accent_color)

		# Beveled right-pointing brass arrow shaft + arrowhead
		var pts := PackedVector2Array([
			Vector2(c.x - 5.5, c.y - 3.2),
			Vector2(c.x + 1.5, c.y - 3.2),
			Vector2(c.x + 1.5, c.y - 8.5),
			Vector2(c.x + 12.0, c.y),
			Vector2(c.x + 1.5, c.y + 8.5),
			Vector2(c.x + 1.5, c.y + 3.2),
			Vector2(c.x - 5.5, c.y + 3.2),
		])
		var sh := PackedVector2Array()
		for p in pts:
			sh.append(p + Vector2(1.0, 2.0))
		draw_colored_polygon(sh, ink)
		draw_colored_polygon(pts, accent_color)
		draw_polyline(PackedVector2Array([pts[0], pts[1], pts[2], pts[3]]), hi, 1.4, true)
		var closed := PackedVector2Array()
		for p in pts:
			closed.append(p)
		closed.append(pts[0])
		draw_polyline(closed, Color(ink.r, ink.g, ink.b, 0.72), 1.0, true)


var _stage_panel: PanelContainer
var _header_row: HBoxContainer
var _page_cards: Array[PanelContainer] = []
var _story_cards: Array[PanelContainer] = []
var _flow_arrows: Array[Control] = []
var _close_top_btn: Button
var _cta_btn: Button
var _current_page := 0
var _fade_tw: Tween = null


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	_build_ui()
	L10n.on_change(Callable(self, "refresh_locale"))


func refresh_locale() -> void:
	if _fade_tw != null and _fade_tw.is_valid():
		_fade_tw.kill()
		_fade_tw = null
	for ch in get_children():
		remove_child(ch)
		ch.queue_free()
	_page_cards.clear()
	_story_cards.clear()
	_flow_arrows.clear()
	_build_ui()


func _build_ui() -> void:
	# Soft cinema scrim letting the candlelit 3D tavern glow gently around edges
	var scrim := ColorRect.new()
	scrim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	scrim.color = Color(0.032, 0.018, 0.013, 0.88)
	scrim.mouse_filter = Control.MOUSE_FILTER_STOP
	scrim.gui_input.connect(func(ev: InputEvent) -> void:
		if ev is InputEventMouseButton and ev.pressed and (ev as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
			ui_sfx.emit("back")
			close_requested.emit()
	)
	add_child(scrim)

	# Top-right unobtrusive close pill
	_close_top_btn = _make_ghost_close_button(L10n.pick("关闭  [ESC]", "Close  [ESC]"))
	_close_top_btn.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	_close_top_btn.offset_left = -148
	_close_top_btn.offset_right = -20
	_close_top_btn.offset_top = 16
	_close_top_btn.offset_bottom = 52
	_close_top_btn.pressed.connect(func() -> void:
		ui_sfx.emit("back")
		close_requested.emit()
	)
	add_child(_close_top_btn)

	# Centered frameless stage container (transparent PanelContainer preserves _page_cards[0] contract)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)

	_stage_panel = PanelContainer.new()
	_stage_panel.custom_minimum_size = Vector2(CARD_W, 0)
	_stage_panel.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_stage_panel.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_stage_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var empty_sb := StyleBoxEmpty.new()
	empty_sb.content_margin_left = 8
	empty_sb.content_margin_right = 8
	empty_sb.content_margin_top = 2
	empty_sb.content_margin_bottom = 2
	_stage_panel.add_theme_stylebox_override("panel", empty_sb)
	center.add_child(_stage_panel)
	_page_cards = [_stage_panel]

	var root_col := VBoxContainer.new()
	root_col.alignment = BoxContainer.ALIGNMENT_CENTER
	root_col.add_theme_constant_override("separation", 8)
	root_col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stage_panel.add_child(root_col)

	# 1. Unmistakable Hero Header + High-Contrast Win Condition Pill
	_header_row = _build_header()
	root_col.add_child(_header_row)

	# 2. Three Bespoke Illustrated Story Cards Linked by Brass Flow Arrows (01 -> 02 -> 03)
	var cards_row := HBoxContainer.new()
	cards_row.alignment = BoxContainer.ALIGNMENT_CENTER
	cards_row.add_theme_constant_override("separation", 10)
	cards_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root_col.add_child(cards_row)

	var c1 := _build_story_card(
		"01",
		L10n.pick("坐庄叫价", "Peek & Price"),
		[
			[L10n.pick("掌柜", "Dealer "), IVORY_BRIGHT, false, false],
			[L10n.pick("暗看盒内", "peeks inside"), CrooksTheme.BRASS_HOT, true, false],
			[L10n.pick("后定价", " & sets price"), IVORY_BRIGHT, false, false],
		],
		[
			[L10n.pick("高价坑人，或", "Bluff high, or "), IVORY_BRIGHT, false, false],
			[L10n.pick("低价诱敌", "bait low"), CrooksTheme.BRASS_HOT, true, false],
		],
		TEX_STEP_1,
		CrooksTheme.BRASS_GOLD,
		CrooksTheme.BRASS_HOT
	)
	var arrow_1 := _FlowArrowControl.new(CrooksTheme.BRASS_GOLD)
	var c2 := _build_story_card(
		"02",
		L10n.pick("买盒或过牌", "Buy or Pass"),
		[
			[L10n.pick("买下开盒，或", "Buy it, or "), IVORY_BRIGHT, false, false],
			[L10n.pick("过牌降 ", "Pass -"), EMERALD_BRIGHT, true, false],
			["$50", EMERALD_BRIGHT, true, true],
		],
		[
			[L10n.pick("全过退掌柜", "All pass"), CrooksTheme.BRASS_HOT, true, false],
			[L10n.pick("，自掏腰包开盒", " → dealer eats the box"), IVORY_BRIGHT, false, false],
		],
		TEX_STEP_2,
		CrooksTheme.FELT_SAFE,
		EMERALD_BRIGHT
	)
	var arrow_2 := _FlowArrowControl.new(CrooksTheme.BRASS_GOLD)
	var c3 := _build_story_card(
		"03",
		L10n.pick("开盒与交租", "Open & Pay Rent"),
		[
			[L10n.pick("每夜 ", "Every "), IVORY_BRIGHT, false, false],
			["3", CrooksTheme.BRASS_HOT, true, true],
			[L10n.pick(" 轮结算，须交足房租", " rounds, pay the Owl"), IVORY_BRIGHT, false, false],
		],
		[
			[L10n.pick("踩雷或欠租", "Bomb or broke"), CRIMSON_BRIGHT, true, false],
			[" → ", CrooksTheme.BRASS_GOLD, true, false],
			[L10n.pick("扣扳机", "Pull Trigger"), CRIMSON_BRIGHT, true, false],
		],
		TEX_STEP_3,
		CrooksTheme.BLOOD_DANGER,
		CRIMSON_BRIGHT
	)
	cards_row.add_child(c1)
	cards_row.add_child(arrow_1)
	cards_row.add_child(c2)
	cards_row.add_child(arrow_2)
	cards_row.add_child(c3)
	_story_cards = [c1, c2, c3]
	_flow_arrows = [arrow_1, arrow_2]

	# 3. Crystal-Clear Scannable Quick-Reference Pill Strip
	root_col.add_child(_build_quick_strip())

	# 4. Primary CTA Button
	var cta_row := HBoxContainer.new()
	cta_row.alignment = BoxContainer.ALIGNMENT_CENTER
	cta_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root_col.add_child(cta_row)

	_cta_btn = _make_cta_button(L10n.pick("知道了  [SPACE]", "Got It  [SPACE]"))
	_cta_btn.pressed.connect(func() -> void:
		ui_sfx.emit("confirm")
		close_requested.emit()
	)
	cta_row.add_child(_cta_btn)


func _build_header() -> HBoxContainer:
	var title_row := HBoxContainer.new()
	title_row.alignment = BoxContainer.ALIGNMENT_CENTER
	title_row.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	title_row.add_theme_constant_override("separation", 12)
	title_row.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var left_rule := CrooksTheme.make_fading_rule(CrooksTheme.BRASS_GOLD, 64.0, 2.0, true, false, 0.85)
	left_rule.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	title_row.add_child(left_rule)

	var l_dia := CrooksTheme.ArtDecoDiamond.new(CrooksTheme.BRASS_GOLD, Vector2(10, 10))
	l_dia.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	title_row.add_child(l_dia)

	var title := Label.new()
	title.text = L10n.pick("酒馆法则", "HOUSE RULES")
	title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	title.add_theme_font_override("font", CrooksTheme.zh_black())
	title.add_theme_font_size_override("font_size", 26)
	title.add_theme_color_override("font_color", CrooksTheme.BRASS_HOT)
	title.add_theme_color_override("font_outline_color", Color(0.055, 0.025, 0.018, 0.96))
	title.add_theme_constant_override("outline_size", 2)
	title.add_theme_color_override("font_shadow_color", Color(0.03, 0.015, 0.01, 0.95))
	title.add_theme_constant_override("shadow_offset_x", 1)
	title.add_theme_constant_override("shadow_offset_y", 2)
	title_row.add_child(title)

	# High-contrast Win Condition Hero Pill
	var hero_pill := PanelContainer.new()
	hero_pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hero_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var pill_sb := StyleBoxFlat.new()
	pill_sb.bg_color = Color(0.155, 0.082, 0.044, 0.94)
	pill_sb.border_color = Color(CrooksTheme.BRASS_GOLD.r, CrooksTheme.BRASS_GOLD.g, CrooksTheme.BRASS_GOLD.b, 0.92)
	pill_sb.set_border_width_all(1)
	pill_sb.border_width_bottom = 2
	pill_sb.set_corner_radius_all(6)
	pill_sb.shadow_color = Color(0.02, 0.01, 0.008, 0.65)
	pill_sb.shadow_size = 6
	pill_sb.shadow_offset = Vector2(0, 2)
	pill_sb.content_margin_left = 14
	pill_sb.content_margin_right = 14
	pill_sb.content_margin_top = 3
	pill_sb.content_margin_bottom = 3
	hero_pill.add_theme_stylebox_override("panel", pill_sb)

	var pill_row := HBoxContainer.new()
	pill_row.alignment = BoxContainer.ALIGNMENT_CENTER
	pill_row.add_theme_constant_override("separation", 0)
	pill_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hero_pill.add_child(pill_row)

	var sub_main := CrooksTheme.make_label(L10n.pick("每夜 3 轮 · 赚够房租活下来，", "3 rounds/night · Pay rent to live, "), 15, IVORY_BRIGHT, false, true)
	sub_main.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	pill_row.add_child(sub_main)

	var sub_win := Label.new()
	sub_win.text = L10n.pick("活到最后即胜", "last crook standing wins")
	sub_win.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sub_win.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	sub_win.add_theme_font_override("font", CrooksTheme.zh_black())
	sub_win.add_theme_font_size_override("font_size", 15)
	sub_win.add_theme_color_override("font_color", CrooksTheme.BRASS_HOT)
	sub_win.add_theme_color_override("font_outline_color", Color(0.055, 0.025, 0.018, 0.90))
	sub_win.add_theme_constant_override("outline_size", 1)
	sub_win.add_theme_color_override("font_shadow_color", Color(0.03, 0.015, 0.01, 0.90))
	sub_win.add_theme_constant_override("shadow_offset_x", 1)
	sub_win.add_theme_constant_override("shadow_offset_y", 2)
	pill_row.add_child(sub_win)

	title_row.add_child(hero_pill)

	var r_dia := CrooksTheme.ArtDecoDiamond.new(CrooksTheme.BRASS_GOLD, Vector2(10, 10))
	r_dia.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	title_row.add_child(r_dia)

	var right_rule := CrooksTheme.make_fading_rule(CrooksTheme.BRASS_GOLD, 64.0, 2.0, false, true, 0.85)
	right_rule.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	title_row.add_child(right_rule)

	return title_row


func _build_story_card(
	step_num: String,
	title_text: String,
	line1_segments: Array,
	line2_segments: Array,
	tex_path: String,
	accent: Color,
	title_color: Color
) -> PanelContainer:
	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(332, 304)
	card.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	card.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	card.mouse_filter = Control.MOUSE_FILTER_PASS
	card.clip_children = CanvasItem.CLIP_CHILDREN_DISABLED

	var normal_sb := _make_story_card_style(accent, false)
	var hover_sb := _make_story_card_style(accent, true)
	card.add_theme_stylebox_override("panel", normal_sb)

	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 0)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(v)

	# Full-bleed top illustration window (328 x 184 -> lush 1920s speakeasy artwork!)
	var art_wrap := Control.new()
	art_wrap.custom_minimum_size = Vector2(328, 184)
	art_wrap.clip_contents = true
	art_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(art_wrap)

	var art := TextureRect.new()
	art.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	art.texture = CrooksTheme.load_tex(tex_path)
	art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	art_wrap.add_child(art)

	# Smooth dark mahogany gradient melting bottom edge of artwork into nameplate
	var fade_tex := GradientTexture2D.new()
	fade_tex.width = 4
	fade_tex.height = 64
	fade_tex.fill_from = Vector2(0.5, 0.0)
	fade_tex.fill_to = Vector2(0.5, 1.0)
	var grad := Gradient.new()
	grad.offsets = PackedFloat32Array([0.0, 0.48, 1.0])
	grad.colors = PackedColorArray([
		Color(0.085, 0.046, 0.034, 0.0),
		Color(0.085, 0.046, 0.034, 0.46),
		Color(0.090, 0.049, 0.036, 0.99),
	])
	fade_tex.gradient = grad
	var art_fade := TextureRect.new()
	art_fade.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	art_fade.offset_top = -48
	art_fade.texture = fade_tex
	art_fade.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	art_fade.stretch_mode = TextureRect.STRETCH_SCALE
	art_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	art_wrap.add_child(art_fade)

	# Tactile Cinzel step-number brass seal pinned cleanly at top-left of illustration
	var seal := PanelContainer.new()
	seal.position = Vector2(10, 10)
	seal.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var seal_sb := StyleBoxFlat.new()
	seal_sb.bg_color = Color(0.055, 0.030, 0.022, 0.92)
	seal_sb.border_color = Color(accent.r, accent.g, accent.b, 0.95)
	seal_sb.set_border_width_all(1)
	seal_sb.border_width_bottom = 2
	seal_sb.set_corner_radius_all(4)
	seal_sb.content_margin_left = 9
	seal_sb.content_margin_right = 9
	seal_sb.content_margin_top = 2
	seal_sb.content_margin_bottom = 2
	seal.add_theme_stylebox_override("panel", seal_sb)
	var num_lbl := CrooksTheme.make_label(step_num, 14, title_color, true, true)
	seal.add_child(num_lbl)
	art_wrap.add_child(seal)

	# Crisp 2px gilded accent divider between artwork and nameplate
	var rule := ColorRect.new()
	rule.custom_minimum_size = Vector2(0, 2)
	rule.color = Color(accent.r, accent.g, accent.b, 0.65)
	rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(rule)

	# Bottom engraved dark-mahogany nameplate (high-contrast title + 2-line keyword copy)
	var plate := PanelContainer.new()
	plate.size_flags_vertical = Control.SIZE_EXPAND_FILL
	plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var plate_sb := StyleBoxFlat.new()
	plate_sb.bg_color = Color(0.090, 0.049, 0.036, 0.99)
	plate_sb.corner_radius_bottom_left = 6
	plate_sb.corner_radius_bottom_right = 6
	plate_sb.content_margin_left = 12
	plate_sb.content_margin_right = 12
	plate_sb.content_margin_top = 4
	plate_sb.content_margin_bottom = 5
	plate.add_theme_stylebox_override("panel", plate_sb)
	v.add_child(plate)

	var pv := VBoxContainer.new()
	pv.alignment = BoxContainer.ALIGNMENT_CENTER
	pv.add_theme_constant_override("separation", 2)
	pv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	plate.add_child(pv)

	# Bold dual-font card title (`01 坐庄叫价` / `02 买盒或过牌` / `03 开盒与交租`)
	var title_hbox := HBoxContainer.new()
	title_hbox.alignment = BoxContainer.ALIGNMENT_CENTER
	title_hbox.add_theme_constant_override("separation", 6)
	title_hbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pv.add_child(title_hbox)

	var step_title_num := CrooksTheme.make_label(step_num, 18, title_color, true, true)
	step_title_num.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	title_hbox.add_child(step_title_num)

	var tlbl := Label.new()
	tlbl.text = title_text
	tlbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tlbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	tlbl.add_theme_font_override("font", CrooksTheme.zh_black())
	tlbl.add_theme_font_size_override("font_size", 19)
	tlbl.add_theme_color_override("font_color", title_color)
	tlbl.add_theme_color_override("font_outline_color", Color(0.055, 0.025, 0.018, 0.92))
	tlbl.add_theme_constant_override("outline_size", 1)
	tlbl.add_theme_color_override("font_shadow_color", Color(0.03, 0.015, 0.01, 0.92))
	tlbl.add_theme_constant_override("shadow_offset_x", 1)
	tlbl.add_theme_constant_override("shadow_offset_y", 2)
	title_hbox.add_child(tlbl)

	# Punchy 2-line bright ivory copy with bold colored keywords
	var copy_box := VBoxContainer.new()
	copy_box.alignment = BoxContainer.ALIGNMENT_CENTER
	copy_box.add_theme_constant_override("separation", -5)
	copy_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pv.add_child(copy_box)

	var copy_fs := 13 if L10n.is_en() else 15
	copy_box.add_child(_make_keyword_line(line1_segments, copy_fs))
	copy_box.add_child(_make_keyword_line(line2_segments, copy_fs))

	# Subtle tactile hover lift + brass rim glow (cleanly kills prior card tween)
	card.mouse_entered.connect(func() -> void:
		card.add_theme_stylebox_override("panel", hover_sb)
		card.pivot_offset = card.size * 0.5
		if is_inside_tree():
			if card.has_meta("_hover_tw"):
				var prev: Variant = card.get_meta("_hover_tw")
				if prev is Tween and (prev as Tween).is_valid():
					(prev as Tween).kill()
			var tw := card.create_tween()
			card.set_meta("_hover_tw", tw)
			tw.tween_property(card, "scale", Vector2(1.022, 1.022), 0.14).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		ui_sfx.emit("hover")
	)
	card.mouse_exited.connect(func() -> void:
		card.add_theme_stylebox_override("panel", normal_sb)
		if is_inside_tree():
			if card.has_meta("_hover_tw"):
				var prev: Variant = card.get_meta("_hover_tw")
				if prev is Tween and (prev as Tween).is_valid():
					(prev as Tween).kill()
			var tw := card.create_tween()
			card.set_meta("_hover_tw", tw)
			tw.tween_property(card, "scale", Vector2.ONE, 0.14).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	)
	return card


func _make_keyword_line(segments: Array, font_size: int) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 0)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for seg in segments:
		var txt: String = seg[0]
		var col: Color = seg[1]
		var is_kw: bool = seg[2]
		var is_num: bool = seg[3]
		var lbl := Label.new()
		lbl.text = txt
		lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		if is_num:
			lbl.add_theme_font_override("font", CrooksTheme.display_num())
		elif is_kw:
			lbl.add_theme_font_override("font", CrooksTheme.zh_black())
		else:
			lbl.add_theme_font_override("font", CrooksTheme.zh_bold())
		lbl.add_theme_font_size_override("font_size", font_size)
		lbl.add_theme_color_override("font_color", col)
		lbl.add_theme_color_override("font_outline_color", Color(0.055, 0.025, 0.018, 0.88))
		lbl.add_theme_constant_override("outline_size", 1)
		lbl.add_theme_color_override("font_shadow_color", Color(0.03, 0.015, 0.01, 0.90))
		lbl.add_theme_constant_override("shadow_offset_x", 1)
		lbl.add_theme_constant_override("shadow_offset_y", 2)
		row.add_child(lbl)
	return row


func _build_quick_strip() -> PanelContainer:
	# Sleek dark velvet footer ribbon hosting two crystal-clear scannable pill rows
	var strip := PanelContainer.new()
	strip.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	strip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.070, 0.040, 0.030, 0.92)
	sb.border_color = Color(CrooksTheme.BRASS_GOLD.r, CrooksTheme.BRASS_GOLD.g, CrooksTheme.BRASS_GOLD.b, 0.52)
	sb.border_width_top = 1
	sb.border_width_bottom = 1
	sb.border_width_left = 0
	sb.border_width_right = 0
	sb.set_corner_radius_all(6)
	sb.content_margin_left = 14
	sb.content_margin_right = 14
	sb.content_margin_top = 5
	sb.content_margin_bottom = 5
	strip.add_theme_stylebox_override("panel", sb)

	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 4)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	strip.add_child(v)

	# Row 1: Box 4 Contents — high-contrast color-coded mini pills
	var row_items := HBoxContainer.new()
	row_items.alignment = BoxContainer.ALIGNMENT_CENTER
	row_items.add_theme_constant_override("separation", 12)
	row_items.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(row_items)

	row_items.add_child(_make_row_heading(L10n.pick("盒内 4 种货", "4 Box Items"), CrooksTheme.BRASS_GOLD))
	row_items.add_child(_make_item_pill("GOLD", L10n.pick("纯金", "Gold"), L10n.pick("赚差价", "Profit"), CrooksTheme.BRASS_GOLD, CrooksTheme.BRASS_HOT))
	row_items.add_child(_make_item_pill("BOMB", L10n.pick("炸弹", "Bomb"), L10n.pick("扣扳机", "Trigger"), CrooksTheme.BLOOD_DANGER, CRIMSON_BRIGHT))
	row_items.add_child(_make_item_pill("SNIPE", L10n.pick("借刀", "Snipe"), L10n.pick("指人开枪", "Pick Target"), AMBER_SNIPE, AMBER_SNIPE))
	row_items.add_child(_make_item_pill("ROBIN_HOOD", L10n.pick("劫富", "Robin"), L10n.pick("换首富钱", "Swap Wealth"), CrooksTheme.FELT_SAFE, EMERALD_BRIGHT))

	# Subtle brass center hairline between Row 1 and Row 2
	var mid_div := ColorRect.new()
	mid_div.custom_minimum_size = Vector2(0, 1)
	mid_div.color = Color(CrooksTheme.BRASS_DIM.r, CrooksTheme.BRASS_DIM.g, CrooksTheme.BRASS_DIM.b, 0.28)
	mid_div.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(mid_div)

	# Row 2: Tarot Cheat Cards + Accurate Core Keybinds (verified directly against main.gd)
	var row_keys := HBoxContainer.new()
	row_keys.alignment = BoxContainer.ALIGNMENT_CENTER
	row_keys.add_theme_constant_override("separation", 10)
	row_keys.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(row_keys)

	row_keys.add_child(_make_row_heading(L10n.pick("老千与操作", "Cheats & Keys"), CrooksTheme.BRASS_GOLD))
	row_keys.add_child(_make_cheat_pill())
	row_keys.add_child(_make_key_badge("A/D", L10n.pick("调价", "Price"), CrooksTheme.BRASS_GOLD))
	row_keys.add_child(_make_key_badge("E", L10n.pick("确认/买盒", "Confirm/Buy"), CrooksTheme.FELT_SAFE))
	row_keys.add_child(_make_key_badge("Q", L10n.pick("过牌", "Pass"), CrooksTheme.BRASS_GOLD))
	row_keys.add_child(_make_key_badge("1-5", L10n.pick("表情", "Emotes"), CrooksTheme.BRASS_GOLD))
	row_keys.add_child(_make_key_badge("M", L10n.pick("麦克风", "Mic"), CrooksTheme.FELT_SAFE))

	return strip


func _make_row_heading(text: String, accent: Color) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.alignment = BoxContainer.ALIGNMENT_CENTER
	h.add_theme_constant_override("separation", 6)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var bar := ColorRect.new()
	bar.custom_minimum_size = Vector2(3, 18)
	bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bar.color = accent
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(bar)

	var lbl := Label.new()
	lbl.text = text
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lbl.add_theme_font_override("font", CrooksTheme.zh_black())
	lbl.add_theme_font_size_override("font_size", 14)
	lbl.add_theme_color_override("font_color", CrooksTheme.BRASS_HOT)
	lbl.add_theme_color_override("font_shadow_color", Color(0.03, 0.015, 0.01, 0.90))
	lbl.add_theme_constant_override("shadow_offset_x", 1)
	lbl.add_theme_constant_override("shadow_offset_y", 1)
	h.add_child(lbl)
	return h


func _make_item_pill(glyph_kind: String, name_txt: String, hint_txt: String, accent: Color, title_col: Color) -> PanelContainer:
	var pill := PanelContainer.new()
	pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(
		lerpf(0.075, accent.r, 0.17),
		lerpf(0.045, accent.g, 0.15),
		lerpf(0.036, accent.b, 0.13),
		0.95
	)
	sb.border_color = Color(accent.r, accent.g, accent.b, 0.80)
	sb.set_border_width_all(1)
	sb.border_width_left = 2
	sb.set_corner_radius_all(5)
	sb.content_margin_left = 10
	sb.content_margin_right = 12
	sb.content_margin_top = 2
	sb.content_margin_bottom = 2
	pill.add_theme_stylebox_override("panel", sb)

	var h := HBoxContainer.new()
	h.alignment = BoxContainer.ALIGNMENT_CENTER
	h.add_theme_constant_override("separation", 6)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pill.add_child(h)

	var glyph := GuideGlyphControl.new(glyph_kind, title_col)
	glyph.custom_minimum_size = Vector2(22, 22)
	glyph.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(glyph)

	var nl := Label.new()
	nl.text = name_txt
	nl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	nl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	nl.add_theme_font_override("font", CrooksTheme.zh_black())
	nl.add_theme_font_size_override("font_size", 14)
	nl.add_theme_color_override("font_color", title_col)
	nl.add_theme_color_override("font_shadow_color", Color(0.03, 0.015, 0.01, 0.90))
	nl.add_theme_constant_override("shadow_offset_x", 1)
	nl.add_theme_constant_override("shadow_offset_y", 1)
	h.add_child(nl)

	var sep := CrooksTheme.make_label("·", 14, Color(accent.r, accent.g, accent.b, 0.78), false, true)
	sep.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	h.add_child(sep)

	var hl := CrooksTheme.make_label(hint_txt, 14, IVORY_BRIGHT, false, true)
	hl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	h.add_child(hl)
	return pill


func _make_cheat_pill() -> PanelContainer:
	var pill := PanelContainer.new()
	pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.165, 0.092, 0.048, 0.96)
	sb.border_color = Color(CrooksTheme.BRASS_GOLD.r, CrooksTheme.BRASS_GOLD.g, CrooksTheme.BRASS_GOLD.b, 0.92)
	sb.set_border_width_all(1)
	sb.border_width_left = 2
	sb.set_corner_radius_all(5)
	sb.content_margin_left = 8
	sb.content_margin_right = 11
	sb.content_margin_top = 2
	sb.content_margin_bottom = 2
	pill.add_theme_stylebox_override("panel", sb)

	var h := HBoxContainer.new()
	h.alignment = BoxContainer.ALIGNMENT_CENTER
	h.add_theme_constant_override("separation", 6)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pill.add_child(h)

	# Pair of real hand-painted tarot cheat card thumbnails (Peek + Swap)
	var thumbs := HBoxContainer.new()
	thumbs.alignment = BoxContainer.ALIGNMENT_CENTER
	thumbs.add_theme_constant_override("separation", 3)
	thumbs.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	thumbs.mouse_filter = Control.MOUSE_FILTER_IGNORE
	thumbs.add_child(_make_mini_tarot(CrooksTheme.TEX_CARD_PEEK, CrooksTheme.BRASS_HOT))
	thumbs.add_child(_make_mini_tarot(CrooksTheme.TEX_CARD_SWAP, CRIMSON_BRIGHT))
	h.add_child(thumbs)

	h.add_child(_make_keycap("F", CrooksTheme.BRASS_HOT))

	var lbl := Label.new()
	lbl.text = L10n.pick("偷窥/掉包", "Peek/Swap")
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lbl.add_theme_font_override("font", CrooksTheme.zh_black())
	lbl.add_theme_font_size_override("font_size", 14)
	lbl.add_theme_color_override("font_color", CrooksTheme.BRASS_HOT)
	lbl.add_theme_color_override("font_shadow_color", Color(0.03, 0.015, 0.01, 0.90))
	lbl.add_theme_constant_override("shadow_offset_x", 1)
	lbl.add_theme_constant_override("shadow_offset_y", 1)
	h.add_child(lbl)
	return pill


func _make_mini_tarot(tex_path: String, accent: Color) -> PanelContainer:
	var thumb := PanelContainer.new()
	thumb.custom_minimum_size = Vector2(18, 25)
	thumb.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	thumb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var tsb := StyleBoxFlat.new()
	tsb.bg_color = CrooksTheme.INK_DEEP
	tsb.border_color = accent
	tsb.set_border_width_all(1)
	tsb.set_corner_radius_all(2)
	tsb.set_content_margin_all(1)
	thumb.add_theme_stylebox_override("panel", tsb)

	var img := TextureRect.new()
	img.texture = CrooksTheme.load_tex(tex_path)
	img.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	img.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	img.mouse_filter = Control.MOUSE_FILTER_IGNORE
	thumb.add_child(img)
	return thumb


func _make_key_badge(key_txt: String, label_txt: String, accent: Color) -> PanelContainer:
	var pill := PanelContainer.new()
	pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.115, 0.072, 0.054, 0.92)
	sb.border_color = Color(accent.r, accent.g, accent.b, 0.56)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(5)
	sb.content_margin_left = 7
	sb.content_margin_right = 10
	sb.content_margin_top = 2
	sb.content_margin_bottom = 2
	pill.add_theme_stylebox_override("panel", sb)

	var h := HBoxContainer.new()
	h.alignment = BoxContainer.ALIGNMENT_CENTER
	h.add_theme_constant_override("separation", 6)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pill.add_child(h)

	h.add_child(_make_keycap(key_txt, accent))
	var lbl := CrooksTheme.make_label(label_txt, 14, IVORY_BRIGHT, false, true)
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	h.add_child(lbl)
	return pill


func _make_keycap(key_txt: String, accent: Color) -> PanelContainer:
	var cap := PanelContainer.new()
	cap.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	cap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.068, 0.044, 0.034, 0.98)
	sb.border_color = Color(accent.r, accent.g, accent.b, 0.92)
	sb.set_border_width_all(1)
	sb.border_width_bottom = 2
	sb.set_corner_radius_all(4)
	sb.content_margin_left = 7
	sb.content_margin_right = 7
	sb.content_margin_top = 1
	sb.content_margin_bottom = 1
	cap.add_theme_stylebox_override("panel", sb)

	var kl := CrooksTheme.make_label(key_txt, 12, CrooksTheme.BRASS_HOT, true, true)
	kl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	kl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	cap.add_child(kl)
	return cap


func _make_story_card_style(accent: Color, hovered: bool) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.090, 0.049, 0.036, 0.99)
	sb.border_color = Color(accent.r, accent.g, accent.b, 0.98 if hovered else 0.78)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(8)
	sb.shadow_color = Color(accent.r * 0.30, accent.g * 0.22, accent.b * 0.12, 0.56) if hovered else Color(0.0, 0.0, 0.0, 0.72)
	sb.shadow_size = 18 if hovered else 14
	sb.shadow_offset = Vector2(0, 6)
	sb.set_content_margin_all(2)
	return sb


func _make_ghost_close_button(text: String) -> Button:
	var btn := Button.new()
	btn.text = text
	btn.focus_mode = Control.FOCUS_NONE
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	btn.add_theme_font_override("font", CrooksTheme.zh_bold())
	btn.add_theme_font_size_override("font_size", 13)
	btn.add_theme_color_override("font_color", IVORY_BRIGHT)
	btn.add_theme_color_override("font_hover_color", CrooksTheme.BRASS_HOT)
	btn.add_theme_color_override("font_pressed_color", CrooksTheme.BRASS_GOLD)
	var n := StyleBoxFlat.new()
	n.bg_color = Color(0.08, 0.05, 0.04, 0.84)
	n.border_color = Color(CrooksTheme.BRASS_DIM.r, CrooksTheme.BRASS_DIM.g, CrooksTheme.BRASS_DIM.b, 0.72)
	n.set_border_width_all(1)
	n.set_corner_radius_all(4)
	n.content_margin_left = 12
	n.content_margin_right = 12
	n.content_margin_top = 4
	n.content_margin_bottom = 4
	var h := n.duplicate() as StyleBoxFlat
	h.bg_color = Color(0.16, 0.10, 0.07, 0.96)
	h.border_color = CrooksTheme.BRASS_GOLD
	btn.add_theme_stylebox_override("normal", n)
	btn.add_theme_stylebox_override("hover", h)
	btn.add_theme_stylebox_override("pressed", h)
	btn.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	return btn


func _make_cta_button(text: String) -> Button:
	var btn := Button.new()
	btn.text = text
	btn.custom_minimum_size = Vector2(220, 38)
	btn.focus_mode = Control.FOCUS_ALL
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	btn.add_theme_font_override("font", CrooksTheme.zh_black())
	btn.add_theme_font_size_override("font_size", 15)
	btn.add_theme_color_override("font_color", IVORY_BRIGHT)
	btn.add_theme_color_override("font_hover_color", Color.WHITE)
	btn.add_theme_color_override("font_focus_color", Color.WHITE)
	btn.add_theme_color_override("font_pressed_color", CrooksTheme.BRASS_HOT)

	var n := StyleBoxFlat.new()
	n.bg_color = Color(0.62, 0.14, 0.11, 0.98)
	n.border_color = CrooksTheme.BRASS_GOLD
	n.set_border_width_all(2)
	n.border_width_bottom = 3
	n.set_corner_radius_all(6)
	n.shadow_color = Color(0.0, 0.0, 0.0, 0.62)
	n.shadow_size = 10
	n.shadow_offset = Vector2(0, 3)
	n.content_margin_left = 26
	n.content_margin_right = 26
	n.content_margin_top = 4
	n.content_margin_bottom = 4

	var h := n.duplicate() as StyleBoxFlat
	h.bg_color = Color(0.74, 0.18, 0.13, 1.0)
	h.border_color = CrooksTheme.BRASS_HOT

	var p := n.duplicate() as StyleBoxFlat
	p.bg_color = Color(0.46, 0.10, 0.08, 1.0)
	p.border_color = CrooksTheme.BRASS_GOLD

	btn.add_theme_stylebox_override("normal", n)
	btn.add_theme_stylebox_override("hover", h)
	btn.add_theme_stylebox_override("focus", h)
	btn.add_theme_stylebox_override("pressed", p)
	btn.mouse_entered.connect(func() -> void: ui_sfx.emit("hover"))
	return btn


# --- Public API (maintains full compatibility with main.gd & test_ui_layout.gd) ---

func get_page_count() -> int:
	return PAGE_COUNT


func get_current_page() -> int:
	return _current_page


func go_to_page(_idx: int, _animate: bool = true) -> void:
	_current_page = 0


func flip_page(_delta: int) -> void:
	_current_page = 0


func show_overlay(animate: bool = true) -> void:
	_current_page = 0
	if _fade_tw != null and _fade_tw.is_valid():
		_fade_tw.kill()
	visible = true
	if _cta_btn != null and is_inside_tree():
		_cta_btn.call_deferred("grab_focus")
	if not animate or not is_inside_tree():
		modulate.a = 1.0
		for c in _story_cards:
			c.modulate.a = 1.0
			c.scale = Vector2.ONE
		for a in _flow_arrows:
			a.modulate.a = 1.0
			a.scale = Vector2.ONE
		return

	modulate.a = 0.0
	_fade_tw = create_tween()
	_fade_tw.set_parallel(true)
	_fade_tw.tween_property(self, "modulate:a", 1.0, 0.20).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	for i in range(_story_cards.size()):
		var c: PanelContainer = _story_cards[i]
		c.pivot_offset = c.size * 0.5
		c.modulate.a = 0.0
		c.scale = Vector2(0.92, 0.92)
		var delay := 0.04 + float(i) * 0.06
		_fade_tw.tween_property(c, "modulate:a", 1.0, 0.22).set_delay(delay).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		_fade_tw.tween_property(c, "scale", Vector2.ONE, 0.24).set_delay(delay).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	for j in range(_flow_arrows.size()):
		var a: Control = _flow_arrows[j]
		a.pivot_offset = a.size * 0.5
		a.modulate.a = 0.0
		a.scale = Vector2(0.75, 0.75)
		var a_delay := 0.08 + float(j) * 0.06
		_fade_tw.tween_property(a, "modulate:a", 1.0, 0.18).set_delay(a_delay).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		_fade_tw.tween_property(a, "scale", Vector2.ONE, 0.20).set_delay(a_delay).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func hide_overlay(animate: bool = true) -> void:
	if _fade_tw != null and _fade_tw.is_valid():
		_fade_tw.kill()
	if not animate or not is_inside_tree():
		visible = false
		modulate.a = 1.0
		return
	_fade_tw = create_tween()
	_fade_tw.tween_property(self, "modulate:a", 0.0, 0.14).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	_fade_tw.tween_callback(func() -> void:
		visible = false
		modulate.a = 1.0
	)
