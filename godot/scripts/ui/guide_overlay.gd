class_name GuideOverlay
extends Control

## Single-Page 3-Second Tavern Cheat-Sheet Card (`酒馆法则`) for Crook's Bar.
## - Compact centered Style C speakeasy poker card (`CARD_W x CARD_H`).
## - Zero tabs, zero pagination dots, zero prev/next flipping, zero walls of text.
## - Top section: 3-Step Core Loop horizontal flow with custom-drawn mini art &
##   real 6-chamber RevolverCylinderControl.
## - Bottom section: 2-row visual quick reference with vintage GuideGlyphControl
##   medallions, real bespoke tarot cards (`card-peek.jpg`, `card-swap.jpg`), and
##   tactile Cinzel keycaps.
## - Strictly in-bounds with zero clipping across 1280x720, 1600x900, and 1920x1080.

signal close_requested
signal ui_sfx(key: String)

const PAGE_COUNT := 1
const CARD_W := 860.0
const CARD_H := 470.0
const INK_OUTLINE := Color(0.055, 0.028, 0.022, 0.98)

var _card_holder: Control
var _card: PanelContainer
var _page_cards: Array[PanelContainer] = []
var _close_top_btn: Button
var _cta_btn: Button
var _current_page := 0
var _fade_tw: Tween = null


## Crisp Style C custom-drawn mini tabletop illustrations for Step 1 & Step 2.
class _StepMiniArt extends Control:
	var kind := "BID"

	func _init(p_kind := "BID") -> void:
		kind = p_kind
		custom_minimum_size = Vector2(88, 52)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var w := size.x
		var h := size.y
		var cx := w * 0.5
		if kind == "BID":
			# Warm lantern glow behind mystery black box
			draw_circle(Vector2(cx, h * 0.52), 26.0, Color(0.92, 0.68, 0.24, 0.14))
			draw_circle(Vector2(cx, h * 0.52), 16.0, Color(0.98, 0.80, 0.36, 0.18))

			# Brass-banded black mystery box
			var bx := Rect2(cx - 24.0, h * 0.44, 48.0, 26.0)
			draw_rect(Rect2(bx.position + Vector2(1.5, 2.5), bx.size), Color(0.03, 0.015, 0.012, 0.85), true)
			draw_rect(bx, Color(0.13, 0.095, 0.09, 1.0), true)
			draw_rect(bx, INK_OUTLINE, false, 2.0)
			draw_rect(bx.grow(-2.0), CrooksTheme.BRASS_GOLD, false, 1.2)

			# Mini brass lock clasp
			var lock_r := Rect2(cx - 5.0, bx.position.y + 7.0, 10.0, 11.0)
			draw_rect(lock_r, CrooksTheme.BRASS_GOLD, true)
			draw_rect(lock_r, INK_OUTLINE, false, 1.3)
			draw_circle(Vector2(cx, lock_r.position.y + 4.5), 1.6, INK_OUTLINE)

			# Cracked-open angled lid + secret gold rays
			var lid_pts := PackedVector2Array([
				Vector2(bx.position.x - 2.0, bx.position.y - 1.5),
				Vector2(bx.end.x + 2.5, bx.position.y - 10.0),
				Vector2(bx.end.x + 1.0, bx.position.y - 4.0),
				Vector2(bx.position.x - 1.0, bx.position.y + 2.0),
			])
			draw_colored_polygon(lid_pts, Color(0.24, 0.16, 0.12, 1.0))
			draw_polyline(lid_pts + PackedVector2Array([lid_pts[0]]), CrooksTheme.BRASS_HOT, 1.5, true)

			for ray in [
				[Vector2(cx - 9.0, bx.position.y - 6.0), Vector2(cx - 15.0, bx.position.y - 17.0)],
				[Vector2(cx, bx.position.y - 8.0), Vector2(cx, bx.position.y - 20.0)],
				[Vector2(cx + 10.0, bx.position.y - 9.0), Vector2(cx + 17.0, bx.position.y - 19.0)],
			]:
				draw_line(ray[0], ray[1], CrooksTheme.BRASS_HOT, 1.8, true)
		else:
			# Step 2: Buy emerald lane / Pass -$50 stepped nodes / Bounce-back crimson arrow
			var y_buy := h * 0.20
			var y_pass := h * 0.52
			var y_back := h * 0.82
			var x_l := 12.0
			var x_r := w - 12.0

			# Emerald BUY branch
			draw_line(Vector2(x_l, y_buy), Vector2(x_r - 6.0, y_buy), CrooksTheme.FELT_SAFE, 2.2, true)
			draw_colored_polygon(PackedVector2Array([
				Vector2(x_r, y_buy),
				Vector2(x_r - 8.0, y_buy - 4.5),
				Vector2(x_r - 8.0, y_buy + 4.5),
			]), CrooksTheme.FELT_SAFE)
			draw_circle(Vector2(x_l + 2.0, y_buy), 4.2, CrooksTheme.FELT_SAFE)
			draw_arc(Vector2(x_l + 2.0, y_buy), 4.2, 0.0, TAU, 16, INK_OUTLINE, 1.3, true)

			# Brass PASS stepped chain
			draw_line(Vector2(x_l + 2.0, y_pass), Vector2(x_r - 4.0, y_pass), CrooksTheme.BRASS_GOLD, 2.0, true)
			for nx in [x_l + 2.0, cx, x_r - 4.0]:
				draw_circle(Vector2(nx, y_pass), 5.2, Color(0.14, 0.10, 0.09, 1.0))
				draw_arc(Vector2(nx, y_pass), 5.2, 0.0, TAU, 16, CrooksTheme.BRASS_HOT, 1.5, true)
				draw_circle(Vector2(nx, y_pass), 2.0, CrooksTheme.BRASS_GOLD)

			# Crimson BOUNCEBACK return to merchant
			draw_line(Vector2(x_r - 4.0, y_pass + 6.0), Vector2(x_r - 4.0, y_back), CrooksTheme.BLOOD_DANGER, 1.8, true)
			draw_line(Vector2(x_r - 4.0, y_back), Vector2(x_l + 6.0, y_back), CrooksTheme.BLOOD_DANGER, 2.2, true)
			draw_colored_polygon(PackedVector2Array([
				Vector2(x_l - 1.0, y_back),
				Vector2(x_l + 7.5, y_back - 4.5),
				Vector2(x_l + 7.5, y_back + 4.5),
			]), CrooksTheme.BLOOD_DANGER)


## Clean etched brass flow chevron connecting the 3 core-loop steps.
class _FlowChevron extends Control:
	func _init() -> void:
		custom_minimum_size = Vector2(18, 28)
		size_flags_vertical = Control.SIZE_SHRINK_CENTER
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var cx := size.x * 0.5
		var cy := size.y * 0.5
		var dim := Color(CrooksTheme.BRASS_DIM.r, CrooksTheme.BRASS_DIM.g, CrooksTheme.BRASS_DIM.b, 0.65)
		var hi := Color(CrooksTheme.BRASS_HOT.r, CrooksTheme.BRASS_HOT.g, CrooksTheme.BRASS_HOT.b, 0.92)
		# Back subtle chevron
		draw_polyline(PackedVector2Array([
			Vector2(cx - 6.0, cy - 6.5),
			Vector2(cx - 0.5, cy),
			Vector2(cx - 6.0, cy + 6.5),
		]), dim, 1.8, true)
		# Front bright brass chevron
		draw_polyline(PackedVector2Array([
			Vector2(cx - 0.5, cy - 7.5),
			Vector2(cx + 6.0, cy),
			Vector2(cx - 0.5, cy + 7.5),
		]), hi, 2.2, true)


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	theme = CrooksTheme.get_theme()
	_build_ui()


func _make_header_title(text: String, font_size: int, col: Color = CrooksTheme.BRASS_HOT) -> Label:
	var l := Label.new()
	l.text = text
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.add_theme_font_override("font", CrooksTheme.zh_black())
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", col)
	l.add_theme_color_override("font_outline_color", INK_OUTLINE)
	l.add_theme_constant_override("outline_size", 2)
	l.add_theme_color_override("font_shadow_color", Color(0.03, 0.015, 0.01, 0.90))
	l.add_theme_constant_override("shadow_offset_x", 1)
	l.add_theme_constant_override("shadow_offset_y", 2)
	return l


func _build_ui() -> void:
	# Soft dark tabletop scrim blocking background input
	var scrim := ColorRect.new()
	scrim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	scrim.color = Color(CrooksTheme.INK_DEEP.r, CrooksTheme.INK_DEEP.g, CrooksTheme.INK_DEEP.b, 0.86)
	scrim.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(scrim)

	var center_veil := CrooksTheme.make_velvet_radial_scrim(CrooksTheme.INK_DEEP, 0.42)
	center_veil.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center_veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center_veil)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)

	# Non-layouting holder so open/close vertical slide never fights CenterContainer
	_card_holder = Control.new()
	_card_holder.custom_minimum_size = Vector2(CARD_W, CARD_H)
	_card_holder.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_card_holder.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_card_holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center.add_child(_card_holder)

	_card = PanelContainer.new()
	_card.position = Vector2.ZERO
	_card.size = Vector2(CARD_W, CARD_H)
	_card.custom_minimum_size = Vector2(CARD_W, CARD_H)
	_card.clip_contents = true
	_card.mouse_filter = Control.MOUSE_FILTER_STOP
	_card.add_theme_stylebox_override("panel", CrooksTheme.make_poker_velvet_style(24.0, 16.0, false))
	CrooksTheme.attach_poker_frame(_card, CrooksTheme.BRASS_GOLD)
	_card_holder.add_child(_card)

	_page_cards.clear()
	_page_cards.append(_card)

	var root_v := VBoxContainer.new()
	root_v.alignment = BoxContainer.ALIGNMENT_BEGIN
	root_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	root_v.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root_v.add_theme_constant_override("separation", 10)
	root_v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_card.add_child(root_v)

	# 1. Clean Header: Title + 1-line Tagline + Top-Right Close Button
	root_v.add_child(_build_header())

	var top_rule := CrooksTheme.make_fading_rule(CrooksTheme.BRASS_GOLD, CARD_W - 72.0, 1.5, true, true, 0.72)
	top_rule.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	root_v.add_child(top_rule)

	# 2. Top Section: 3-Step Core Loop (Horizontal 3-Column Flow)
	root_v.add_child(_build_core_loop_row())

	var mid_rule := CrooksTheme.make_fading_rule(CrooksTheme.BRASS_DIM, CARD_W - 72.0, 1.0, true, true, 0.55)
	mid_rule.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	root_v.add_child(mid_rule)

	# 3. Bottom Section: Compact 2-Row Visual Quick Reference
	var ref_v := VBoxContainer.new()
	ref_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ref_v.add_theme_constant_override("separation", 8)
	ref_v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ref_v.add_child(_build_box_items_row())
	ref_v.add_child(_build_cheats_and_keys_row())
	root_v.add_child(ref_v)

	# 4. Single Bottom Primary CTA
	var cta_row := HBoxContainer.new()
	cta_row.alignment = BoxContainer.ALIGNMENT_CENTER
	cta_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_cta_btn = CrooksTheme.make_primary_brass_cta("知道了 [SPACE]", Vector2(228, 40))
	_cta_btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_cta_btn.pressed.connect(func() -> void: close_requested.emit())
	cta_row.add_child(_cta_btn)
	root_v.add_child(cta_row)

	_wire_focus()


func _build_header() -> HBoxContainer:
	var header := HBoxContainer.new()
	header.alignment = BoxContainer.ALIGNMENT_BEGIN
	header.add_theme_constant_override("separation", 12)
	header.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var title_lbl := _make_header_title("酒馆法则", 24, CrooksTheme.BRASS_HOT)
	title_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	header.add_child(title_lbl)

	var vbar := ColorRect.new()
	vbar.custom_minimum_size = Vector2(2, 18)
	vbar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	vbar.color = Color(CrooksTheme.BRASS_DIM.r, CrooksTheme.BRASS_DIM.g, CrooksTheme.BRASS_DIM.b, 0.78)
	vbar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	header.add_child(vbar)

	var tagline := CrooksTheme.make_label("每夜 3 轮 · 赚够房租活下来", 13, CrooksTheme.ASH_MUTED, false, false)
	tagline.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	header.add_child(tagline)

	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	header.add_child(sp)

	_close_top_btn = CrooksTheme.make_ghost_button("关闭 [ESC]", 13, Vector2(114, 32), CrooksTheme.BRASS_GOLD)
	_close_top_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_close_top_btn.pressed.connect(func() -> void: close_requested.emit())
	header.add_child(_close_top_btn)

	return header


func _build_core_loop_row() -> HBoxContainer:
	var row := HBoxContainer.new()
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	row.add_theme_constant_override("separation", 6)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var cyl := RevolverCylinderControl.new()
	cyl.custom_minimum_size = Vector2(52, 52)
	cyl.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	cyl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	cyl.total_chambers = 6
	cyl.shots_fired = 1

	row.add_child(_make_step_card(
		"1. 坐庄定价",
		"掌柜暗看黑箱，\n定高价坑人或低价诱敌",
		CrooksTheme.BRASS_HOT,
		_StepMiniArt.new("BID")
	))
	row.add_child(_FlowChevron.new())
	row.add_child(_make_step_card(
		"2. 买盒或过牌",
		"买家可买下开盒，\n过牌降 $50；全过退回掌柜",
		CrooksTheme.BRASS_GOLD,
		_StepMiniArt.new("PASS")
	))
	row.add_child(_FlowChevron.new())
	row.add_child(_make_step_card(
		"3. 开盒与交租",
		"踩雷或交不起房租，\n立刻扣动左轮扳机",
		CrooksTheme.BLOOD_DANGER,
		cyl
	))
	return row


func _make_step_card(title_txt: String, desc_txt: String, accent: Color, icon_ctrl: Control) -> PanelContainer:
	var p := PanelContainer.new()
	p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	p.size_flags_vertical = Control.SIZE_EXPAND_FILL
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(
		lerpf(0.105, accent.r, 0.11),
		lerpf(0.072, accent.g, 0.07),
		lerpf(0.078, accent.b, 0.07),
		0.94
	)
	sb.border_color = Color(accent.r, accent.g, accent.b, 0.56)
	sb.border_width_top = 3
	sb.border_width_left = 1
	sb.border_width_right = 1
	sb.border_width_bottom = 2
	sb.set_corner_radius_all(6)
	sb.content_margin_left = 10.0
	sb.content_margin_right = 10.0
	sb.content_margin_top = 10.0
	sb.content_margin_bottom = 10.0
	p.add_theme_stylebox_override("panel", sb)

	var v := VBoxContainer.new()
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", 6)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_child(v)

	var icon_wrap := CenterContainer.new()
	icon_wrap.custom_minimum_size = Vector2(0, 54)
	icon_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon_wrap.add_child(icon_ctrl)
	v.add_child(icon_wrap)

	var t_lbl := CrooksTheme.make_label(title_txt, 15, accent, false, true)
	t_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(t_lbl)

	var d_lbl := CrooksTheme.make_label(desc_txt, 13, CrooksTheme.PARCHMENT, false, false)
	d_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(d_lbl)

	return p


func _build_box_items_row() -> HBoxContainer:
	var row := HBoxContainer.new()
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_theme_constant_override("separation", 8)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var tag_lbl := CrooksTheme.make_label("盒内 4 种货", 12, CrooksTheme.BRASS_GOLD, false, true)
	tag_lbl.custom_minimum_size = Vector2(78, 0)
	tag_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(tag_lbl)

	var items := [
		{"glyph": "GOLD", "name": "纯金", "desc": "赚差价", "col": CrooksTheme.BRASS_HOT},
		{"glyph": "BOMB", "name": "炸弹", "desc": "扣扳机", "col": CrooksTheme.BLOOD_DANGER},
		{"glyph": "SNIPE", "name": "借刀", "desc": "指人开枪", "col": CrooksTheme.BRASS_GOLD},
		{"glyph": "ROBIN_HOOD", "name": "劫富", "desc": "换首富钱", "col": CrooksTheme.FELT_SAFE},
	]
	for item in items:
		row.add_child(_make_item_pill(item["glyph"], item["name"], item["desc"], item["col"]))
	return row


func _make_item_pill(glyph_id: String, name_txt: String, desc_txt: String, accent: Color) -> PanelContainer:
	var p := PanelContainer.new()
	p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	p.custom_minimum_size = Vector2(0, 48)
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.115, 0.082, 0.086, 0.94)
	sb.border_color = Color(accent.r, accent.g, accent.b, 0.52)
	sb.border_width_left = 3
	sb.border_width_top = 1
	sb.border_width_right = 1
	sb.border_width_bottom = 2
	sb.set_corner_radius_all(5)
	sb.content_margin_left = 8.0
	sb.content_margin_right = 8.0
	sb.content_margin_top = 4.0
	sb.content_margin_bottom = 4.0
	p.add_theme_stylebox_override("panel", sb)

	var h := HBoxContainer.new()
	h.alignment = BoxContainer.ALIGNMENT_BEGIN
	h.add_theme_constant_override("separation", 8)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_child(h)

	var glyph := GuideGlyphControl.new(glyph_id, accent)
	glyph.custom_minimum_size = Vector2(32, 32)
	glyph.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(glyph)

	var tv := VBoxContainer.new()
	tv.alignment = BoxContainer.ALIGNMENT_CENTER
	tv.add_theme_constant_override("separation", 0)
	tv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(tv)

	var n_lbl := CrooksTheme.make_label(name_txt, 13, accent, false, true)
	tv.add_child(n_lbl)
	var d_lbl := CrooksTheme.make_label(desc_txt, 12, CrooksTheme.PARCHMENT, false, false)
	tv.add_child(d_lbl)

	return p


func _build_cheats_and_keys_row() -> PanelContainer:
	var strip := PanelContainer.new()
	strip.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	strip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.085, 0.058, 0.064, 0.92)
	sb.border_color = Color(CrooksTheme.BRASS_DIM.r, CrooksTheme.BRASS_DIM.g, CrooksTheme.BRASS_DIM.b, 0.55)
	sb.set_border_width_all(1)
	sb.border_width_bottom = 2
	sb.set_corner_radius_all(6)
	sb.content_margin_left = 12.0
	sb.content_margin_right = 12.0
	sb.content_margin_top = 7.0
	sb.content_margin_bottom = 7.0
	strip.add_theme_stylebox_override("panel", sb)

	var h := HBoxContainer.new()
	h.alignment = BoxContainer.ALIGNMENT_CENTER
	h.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_theme_constant_override("separation", 14)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	strip.add_child(h)

	# Left: Real bespoke mini tarot cheat cards
	var cheats_row := HBoxContainer.new()
	cheats_row.alignment = BoxContainer.ALIGNMENT_CENTER
	cheats_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cheats_row.add_theme_constant_override("separation", 20)
	cheats_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cheats_row.add_child(_make_mini_cheat_card(CrooksTheme.TEX_CARD_PEEK, "F", "偷窥", "暗看盒内", CrooksTheme.BRASS_HOT))
	cheats_row.add_child(_make_mini_cheat_card(CrooksTheme.TEX_CARD_SWAP, "R", "掉包", "暗换炸弹", CrooksTheme.BLOOD_DANGER))
	h.add_child(cheats_row)

	var vdiv := CrooksTheme.make_vertical_fading_rule(CrooksTheme.BRASS_DIM, 0.48)
	vdiv.custom_minimum_size = Vector2(2, 42)
	vdiv.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(vdiv)

	# Right: Quick tabletop controls
	var keys_row := HBoxContainer.new()
	keys_row.alignment = BoxContainer.ALIGNMENT_CENTER
	keys_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	keys_row.add_theme_constant_override("separation", 16)
	keys_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	keys_row.add_child(_make_shortcut_chip("1-5", "表情", CrooksTheme.BRASS_GOLD))
	keys_row.add_child(_make_shortcut_chip("M", "麦克风", CrooksTheme.FELT_SAFE))
	keys_row.add_child(_make_shortcut_chip("TAB", "战况", CrooksTheme.BRASS_GOLD))
	h.add_child(keys_row)

	return strip


func _make_mini_keycap(key_txt: String, accent: Color) -> PanelContainer:
	var cap := PanelContainer.new()
	cap.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	cap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := CrooksTheme.make_keycap_style(accent, false)
	sb.content_margin_left = 7.0
	sb.content_margin_right = 7.0
	sb.content_margin_top = 2.0
	sb.content_margin_bottom = 3.0
	cap.add_theme_stylebox_override("panel", sb)

	var kl := CrooksTheme.make_label(key_txt, 11, CrooksTheme.BRASS_HOT, true, true)
	kl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	kl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	cap.add_child(kl)
	return cap


func _make_mini_cheat_card(tex_path: String, key_txt: String, title_txt: String, desc_txt: String, accent: Color) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.alignment = BoxContainer.ALIGNMENT_CENTER
	h.add_theme_constant_override("separation", 8)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var fr := PanelContainer.new()
	fr.custom_minimum_size = Vector2(36, 50)
	fr.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	fr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var fsb := StyleBoxFlat.new()
	fsb.bg_color = CrooksTheme.INK_DEEP
	fsb.border_color = accent
	fsb.set_border_width_all(2)
	fsb.set_corner_radius_all(4)
	fsb.set_content_margin_all(1)
	fr.add_theme_stylebox_override("panel", fsb)

	var art := TextureRect.new()
	art.texture = CrooksTheme.load_tex(tex_path)
	art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fr.add_child(art)
	h.add_child(fr)

	var tv := VBoxContainer.new()
	tv.alignment = BoxContainer.ALIGNMENT_CENTER
	tv.add_theme_constant_override("separation", 3)
	tv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(tv)

	var top := HBoxContainer.new()
	top.alignment = BoxContainer.ALIGNMENT_BEGIN
	top.add_theme_constant_override("separation", 6)
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_child(_make_mini_keycap(key_txt, accent))
	top.add_child(CrooksTheme.make_label(title_txt, 13, accent, false, true))
	tv.add_child(top)

	tv.add_child(CrooksTheme.make_label(desc_txt, 12, CrooksTheme.ASH_MUTED, false, false))
	return h


func _make_shortcut_chip(key_txt: String, desc_txt: String, accent: Color) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.alignment = BoxContainer.ALIGNMENT_CENTER
	h.add_theme_constant_override("separation", 6)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(_make_mini_keycap(key_txt, accent))
	h.add_child(CrooksTheme.make_label(desc_txt, 13, CrooksTheme.PARCHMENT, false, false))
	return h


func _wire_focus() -> void:
	_cta_btn.focus_neighbor_top = _close_top_btn.get_path()
	_close_top_btn.focus_neighbor_bottom = _cta_btn.get_path()


func get_current_page() -> int:
	return _current_page


func get_page_count() -> int:
	return PAGE_COUNT


func move_focus(_delta: int) -> void:
	pass


func flip_page(_delta: int) -> void:
	pass


func go_to_page(_idx: int, _animate := true) -> void:
	_current_page = 0
	if _card != null:
		_card.visible = true


func _clear_tweens() -> void:
	if _fade_tw != null and _fade_tw.is_valid():
		_fade_tw.kill()


func show_overlay(animate := true) -> void:
	_clear_tweens()
	visible = true
	_current_page = 0
	_card.visible = true

	if animate and is_inside_tree():
		modulate.a = 0.0
		_card.position = Vector2(0.0, 14.0)
		_fade_tw = create_tween().set_parallel(true)
		_fade_tw.tween_property(self, "modulate:a", 1.0, 0.20).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		_fade_tw.tween_property(_card, "position:y", 0.0, 0.20).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	else:
		modulate.a = 1.0
		_card.position = Vector2.ZERO

	_cta_btn.grab_focus()


func hide_overlay(animate := true) -> void:
	_clear_tweens()
	if animate and visible and is_inside_tree():
		_fade_tw = create_tween().set_parallel(true)
		_fade_tw.tween_property(self, "modulate:a", 0.0, 0.14).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
		_fade_tw.tween_property(_card, "position:y", 10.0, 0.14).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
		_fade_tw.chain().tween_callback(func() -> void:
			visible = false
			_card.position = Vector2.ZERO
		)
	else:
		visible = false
		_card.position = Vector2.ZERO
