class_name CrooksTheme
extends RefCounted

## Shared visual constitution, dual-font typography, 9-slice StyleBoxTexture
## builders, Art-Deco vector ornaments, unified Theme, and reusable Tween
## choreography for Crook's Bar.
## Targets Godot 4.3+ (Forward+, 1600x900 canvas_items expand).

# --- Locked Palette Tokens (Style C: Dark-Comedy Speakeasy Poker & Bold Graphic UI) ---
const INK_DEEP := Color(0.055, 0.035, 0.024)      # #0E0906
const COMIC_INK := Color(0.055, 0.032, 0.036)     # #0E0809
const WOOD_DARK := Color(0.110, 0.075, 0.051)     # #1C130D
const CHARCOAL_CARD := Color(0.105, 0.082, 0.092) # #1B1517
const VELVET_BURGUNDY := Color(0.285, 0.075, 0.115) # #49131D
const CRIMSON_CTA := Color(0.76, 0.19, 0.14)      # #C23024
const BRASS_DIM := Color(0.561, 0.420, 0.208)     # #8F6B35
const BRASS_GOLD := Color(0.878, 0.706, 0.353)    # #E0B45A
const BRASS_HOT := Color(0.988, 0.886, 0.608)     # #FCE29B
const PARCHMENT := Color(0.937, 0.902, 0.835)     # #EFE6D5
const ASH_MUTED := Color(0.663, 0.608, 0.518)     # #A99B84
const FELT_SAFE := Color(0.275, 0.722, 0.478)     # #46B87A
const BLOOD_DANGER := Color(0.851, 0.239, 0.204)  # #D93D34
const BLOOD_DARK := Color(0.322, 0.043, 0.035)    # #520B09

# --- Clean Pre-Processed Alpha PNG & Art Paths ---
const TEX_PANEL_LEDGER := "res://assets/ui/panel-ledger.png"
const TEX_BUTTON_BRASS := "res://assets/ui/button-brass.png"
const TEX_LOGO_SIGN := "res://assets/branding/logo-bilingual-sign.png"
const TEX_LOGO_CREST := "res://assets/branding/logo-crest-badge.png"
const TEX_CARD_PEEK := "res://assets/ui/card-peek.jpg"
const TEX_CARD_SWAP := "res://assets/ui/card-swap.jpg"
const SHADER_POKER_CTA := "res://shaders/poker_cta.gdshader"

static var _zh_regular: Font = null
static var _zh_bold: Font = null
static var _zh_black: Font = null
static var _display_num: Font = null
static var _display_tracked: Font = null
static var _theme_cache: Theme = null
static var _tex_cache: Dictionary = {}
static var _cb_tex_cache: Dictionary = {}
static var _poker_cta_shader: Shader = null

# --- Dual Font Pairing (Integer OpenType wght Tag Fix for Godot 4.3) ---

static func _wght_tag() -> int:
	var ts := TextServerManager.get_primary_interface()
	if ts != null:
		return ts.name_to_tag("wght")
	return 2003265652 # "wght" 0x77676874

static func zh_regular() -> Font:
	if _zh_regular == null:
		var base := load("res://assets/fonts/NotoSerifSC.ttf") as FontFile
		if base != null:
			var fv := FontVariation.new()
			fv.base_font = base
			fv.variation_opentype = { _wght_tag(): 600 }
			_zh_regular = fv
		else:
			_zh_regular = ThemeDB.fallback_font
	return _zh_regular

static func zh_bold() -> Font:
	if _zh_bold == null:
		var base := load("res://assets/fonts/NotoSerifSC.ttf") as FontFile
		if base != null:
			var fv := FontVariation.new()
			fv.base_font = base
			fv.variation_opentype = { _wght_tag(): 800 }
			fv.spacing_glyph = 1
			_zh_bold = fv
		else:
			_zh_bold = ThemeDB.fallback_font
	return _zh_bold

static func zh_black() -> Font:
	if _zh_black == null:
		var base := load("res://assets/fonts/NotoSerifSC.ttf") as FontFile
		if base != null:
			var fv := FontVariation.new()
			fv.base_font = base
			fv.variation_opentype = { _wght_tag(): 900 }
			fv.spacing_glyph = 1
			_zh_black = fv
		else:
			_zh_black = zh_bold()
	return _zh_black

static func display_num() -> Font:
	if _display_num == null:
		var base := load("res://assets/fonts/Cinzel.ttf") as FontFile
		if base != null:
			var fv := FontVariation.new()
			fv.base_font = base
			fv.variation_opentype = { _wght_tag(): 750 }
			fv.spacing_glyph = 2
			_display_num = fv
		else:
			_display_num = zh_bold()
	return _display_num

static func _display_tracked_font() -> Font:
	if _display_tracked == null:
		var base := load("res://assets/fonts/Cinzel.ttf") as FontFile
		if base != null:
			var fv := FontVariation.new()
			fv.base_font = base
			fv.variation_opentype = { _wght_tag(): 750 }
			fv.spacing_glyph = 4
			_display_tracked = fv
		else:
			_display_tracked = display_num()
	return _display_tracked

static func load_tex(path: String) -> Texture2D:
	if _tex_cache.has(path):
		return _tex_cache[path]
	var tex: Texture2D = null
	if ResourceLoader.exists(path):
		tex = load(path) as Texture2D
	if tex == null:
		var abs_path := ProjectSettings.globalize_path(path)
		var load_path := abs_path if FileAccess.file_exists(abs_path) else (path if FileAccess.file_exists(path) else "")
		if not load_path.is_empty():
			var img := Image.new()
			if img.load(load_path) == OK:
				tex = ImageTexture.create_from_image(img)
	if tex != null:
		_tex_cache[path] = tex
	return tex

static func to_roman(n: int) -> String:
	var val := clampi(n, 1, 39)
	var vals := [10, 9, 5, 4, 1]
	var syms := ["X", "IX", "V", "IV", "I"]
	var out := ""
	for i in range(vals.size()):
		while val >= vals[i]:
			out += syms[i]
			val -= vals[i]
	return out

# --- Custom Procedural Style C CheckBox Icons (22x22 RGBA) ---

static func _dist_to_segment(p: Vector2, a: Vector2, b: Vector2) -> float:
	var ab := b - a
	var len_sq := ab.length_squared()
	if len_sq <= 0.0001:
		return p.distance_to(a)
	var t := clampf((p - a).dot(ab) / len_sq, 0.0, 1.0)
	return p.distance_to(a + ab * t)

static func _make_checkbox_tex(checked: bool, disabled := false) -> ImageTexture:
	var key := "%s_%s" % [str(checked), str(disabled)]
	if _cb_tex_cache.has(key):
		return _cb_tex_cache[key]

	const S := 22
	var img := Image.create(S, S, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.0, 0.0, 0.0, 0.0))

	var alpha_scale := 0.52 if disabled else 1.0
	var col_ink := Color(0.051, 0.031, 0.035, alpha_scale)          # #0D0809 thick comic border
	var col_gold_rim := Color(0.851, 0.655, 0.290, alpha_scale)     # #D9A74A warm gold inner rim
	var col_fill := Color(0.114, 0.078, 0.090, alpha_scale)         # #1D1417 recessed deep charcoal
	var col_fill_top := Color(0.075, 0.048, 0.058, alpha_scale)     # top inner recess shadow
	var col_check_hi := Color(0.988, 0.886, 0.608, alpha_scale)     # #FCE29B ivory-gold check core
	var col_check_mid := Color(0.910, 0.710, 0.295, alpha_scale)    # burnished gold check edge
	var col_check_sh := Color(0.045, 0.025, 0.028, 0.92 * alpha_scale)

	# Stylized bold checkmark segments inside 22x22
	var p0 := Vector2(5.4, 11.4)
	var p1 := Vector2(9.3, 15.6)
	var p2 := Vector2(16.9, 6.4)

	for y in range(S):
		for x in range(S):
			# Clip 1px outer corners for rounded comic square silhouette
			var corner_dist := (1 if (x == 0 or x == S - 1) else 0) + (1 if (y == 0 or y == S - 1) else 0)
			if corner_dist >= 2:
				continue

			var px: Color
			if x <= 1 or x >= S - 2 or y <= 1 or y >= S - 2:
				px = col_ink
			elif x == 2 or x == S - 3 or y == 2 or y == S - 3:
				px = col_gold_rim
			elif y == 3:
				px = col_fill_top
			else:
				px = col_fill

			if checked and x >= 3 and x <= S - 4 and y >= 3 and y <= S - 4:
				var pf := Vector2(float(x) + 0.5, float(y) + 0.5)
				var d_sh := minf(_dist_to_segment(pf - Vector2(0.0, 1.3), p0, p1), _dist_to_segment(pf - Vector2(0.0, 1.3), p1, p2))
				var d := minf(_dist_to_segment(pf, p0, p1), _dist_to_segment(pf, p1, p2))
				if d <= 1.25:
					px = col_check_hi
				elif d <= 1.95:
					var f := clampf((1.95 - d) / 0.70, 0.0, 1.0)
					px = px.lerp(col_check_mid, f)
				elif d_sh <= 1.85:
					var sf := clampf((1.85 - d_sh) / 0.85, 0.0, 1.0)
					px = px.lerp(col_check_sh, sf * 0.85)

			img.set_pixel(x, y, px)

	var tex := ImageTexture.create_from_image(img)
	_cb_tex_cache[key] = tex
	return tex

# --- Shared Theme ---

static func get_theme() -> Theme:
	if _theme_cache != null:
		return _theme_cache
	var t := Theme.new()
	t.default_font = zh_regular()
	t.default_font_size = 16

	# Label defaults: crisp 1px dark comic contour + drop shadow
	t.set_font("font", "Label", zh_regular())
	t.set_color("font_color", "Label", PARCHMENT)
	t.set_color("font_shadow_color", "Label", Color(COMIC_INK.r, COMIC_INK.g, COMIC_INK.b, 0.92))
	t.set_constant("shadow_offset_x", "Label", 1)
	t.set_constant("shadow_offset_y", "Label", 2)
	t.set_color("font_outline_color", "Label", Color(COMIC_INK.r, COMIC_INK.g, COMIC_INK.b, 0.85))
	t.set_constant("outline_size", "Label", 1)

	# Button defaults: Style C chunky beveled charcoal & brass button
	t.set_font("font", "Button", zh_bold())
	t.set_font_size("font_size", "Button", 17)
	t.set_color("font_color", "Button", PARCHMENT)
	t.set_color("font_hover_color", "Button", BRASS_HOT)
	t.set_color("font_focus_color", "Button", BRASS_HOT)
	t.set_color("font_pressed_color", "Button", BRASS_HOT)
	t.set_color("font_disabled_color", "Button", Color(ASH_MUTED.r, ASH_MUTED.g, ASH_MUTED.b, 0.48))
	t.set_stylebox("normal", "Button", make_ghost_button_style("normal"))
	t.set_stylebox("hover", "Button", make_ghost_button_style("hover"))
	t.set_stylebox("pressed", "Button", make_ghost_button_style("pressed"))
	t.set_stylebox("focus", "Button", make_ghost_button_style("focus"))
	t.set_stylebox("disabled", "Button", make_ghost_button_style("disabled"))

	# CheckBox defaults: Custom Style C 22x22 recessed gold-checked icons (kills default white Godot box!)
	t.set_icon("checked", "CheckBox", _make_checkbox_tex(true, false))
	t.set_icon("unchecked", "CheckBox", _make_checkbox_tex(false, false))
	t.set_icon("checked_disabled", "CheckBox", _make_checkbox_tex(true, true))
	t.set_icon("unchecked_disabled", "CheckBox", _make_checkbox_tex(false, true))
	t.set_constant("h_separation", "CheckBox", 8)
	t.set_font("font", "CheckBox", zh_regular())
	t.set_color("font_color", "CheckBox", PARCHMENT)
	t.set_color("font_hover_color", "CheckBox", BRASS_HOT)
	t.set_color("font_focus_color", "CheckBox", BRASS_HOT)
	t.set_color("font_pressed_color", "CheckBox", BRASS_HOT)
	t.set_color("font_hover_pressed_color", "CheckBox", BRASS_HOT)
	t.set_color("font_disabled_color", "CheckBox", Color(ASH_MUTED.r, ASH_MUTED.g, ASH_MUTED.b, 0.50))

	# PanelContainer default: Style C dark charcoal poker card
	t.set_stylebox("panel", "PanelContainer", make_poker_velvet_style(22.0, 18.0, false))

	_theme_cache = t
	return _theme_cache

# --- Minimalist 1920s Noir Cinema StyleBox Factories (Liar's Bar Restraint) ---

## Translucent dark smoky plate with delicate 1px hairline brass border (no heavy baroque frame)
static func make_noir_panel_style(pad_h := 36.0, pad_v := 28.0, accent: Color = BRASS_DIM, bg_alpha := 0.86) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(INK_DEEP.r * 1.15, INK_DEEP.g * 1.12, INK_DEEP.b * 1.08, bg_alpha)
	sb.border_color = Color(accent.r, accent.g, accent.b, 0.46)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(3)
	sb.shadow_color = Color(INK_DEEP.r, INK_DEEP.g, INK_DEEP.b, 0.72)
	sb.shadow_size = 18
	sb.shadow_offset = Vector2(0, 6)
	sb.content_margin_left = pad_h
	sb.content_margin_right = pad_h
	sb.content_margin_top = pad_v
	sb.content_margin_bottom = pad_v
	return sb

## Sleek minimalist noir button: dark smoky fill + 1px hairline border + subtle warm glow on focus/hover
static func make_noir_button_style(state := "normal", accent: Color = BRASS_GOLD, pad_h := 22.0, pad_v := 9.0) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.set_corner_radius_all(3)
	sb.content_margin_left = pad_h
	sb.content_margin_right = pad_h
	sb.content_margin_top = pad_v
	sb.content_margin_bottom = pad_v
	match state:
		"hover", "focus":
			sb.bg_color = Color(
				lerpf(WOOD_DARK.r, accent.r, 0.22),
				lerpf(WOOD_DARK.g, accent.g, 0.22),
				lerpf(WOOD_DARK.b, accent.b, 0.22),
				0.90
			)
			sb.border_color = Color(
				lerpf(accent.r, BRASS_HOT.r, 0.35),
				lerpf(accent.g, BRASS_HOT.g, 0.35),
				lerpf(accent.b, BRASS_HOT.b, 0.35),
				0.96
			)
			sb.border_width_left = 1
			sb.border_width_right = 1
			sb.border_width_top = 1
			sb.border_width_bottom = 2
			sb.shadow_color = Color(accent.r * 0.40, accent.g * 0.30, accent.b * 0.16, 0.48)
			sb.shadow_size = 8
			sb.shadow_offset = Vector2(0, 2)
		"pressed":
			sb.bg_color = Color(
				lerpf(INK_DEEP.r, accent.r, 0.28),
				lerpf(INK_DEEP.g, accent.g, 0.28),
				lerpf(INK_DEEP.b, accent.b, 0.28),
				0.95
			)
			sb.border_color = BRASS_HOT
			sb.set_border_width_all(1)
			sb.content_margin_top = pad_v + 1.0
			sb.content_margin_bottom = maxf(2.0, pad_v - 1.0)
		"disabled":
			sb.bg_color = Color(INK_DEEP.r, INK_DEEP.g, INK_DEEP.b, 0.42)
			sb.border_color = Color(BRASS_DIM.r, BRASS_DIM.g, BRASS_DIM.b, 0.25)
			sb.set_border_width_all(1)
		_:
			sb.bg_color = Color(WOOD_DARK.r * 0.90, WOOD_DARK.g * 0.88, WOOD_DARK.b * 0.86, 0.78)
			sb.border_color = Color(accent.r, accent.g, accent.b, 0.56)
			sb.set_border_width_all(1)
			sb.shadow_color = Color(INK_DEEP.r, INK_DEEP.g, INK_DEEP.b, 0.50)
			sb.shadow_size = 4
			sb.shadow_offset = Vector2(0, 2)
	return sb

## Tarot/Poker rule card style (delicate 1px brass hairline, dark velvet fill, warm highlight when focused)
static func make_tarot_card_style(accent: Color = BRASS_DIM, focused := false) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.095, 0.068, 0.048, 0.95) if focused else Color(0.072, 0.050, 0.036, 0.90)
	sb.border_color = Color(
		lerpf(accent.r, BRASS_HOT.r, 0.30),
		lerpf(accent.g, BRASS_HOT.g, 0.30),
		lerpf(accent.b, BRASS_HOT.b, 0.30),
		0.95
	) if focused else Color(accent.r, accent.g, accent.b, 0.45)
	sb.set_border_width_all(2 if focused else 1)
	sb.set_corner_radius_all(6)
	sb.shadow_color = Color(accent.r * 0.45, accent.g * 0.32, accent.b * 0.16, 0.52) if focused else Color(INK_DEEP.r, INK_DEEP.g, INK_DEEP.b, 0.72)
	sb.shadow_size = 14 if focused else 10
	sb.shadow_offset = Vector2(0, 6 if focused else 4)
	sb.content_margin_left = 18.0
	sb.content_margin_right = 18.0
	sb.content_margin_top = 14.0
	sb.content_margin_bottom = 14.0
	return sb

## Sleek minimalist noir button with optional inline compact Cinzel keycap hint
static func make_noir_button(text: String, font_size := 17, min_size := Vector2(180, 44), accent: Color = BRASS_GOLD, key_hint := "") -> Button:
	var b := Button.new()
	b.focus_mode = Control.FOCUS_ALL
	b.custom_minimum_size = min_size
	b.add_theme_font_override("font", zh_bold())
	b.add_theme_font_size_override("font_size", font_size)
	b.add_theme_color_override("font_color", PARCHMENT)
	b.add_theme_color_override("font_hover_color", BRASS_HOT)
	b.add_theme_color_override("font_focus_color", BRASS_HOT)
	b.add_theme_color_override("font_pressed_color", BRASS_HOT)
	b.add_theme_stylebox_override("normal", make_noir_button_style("normal", accent))
	b.add_theme_stylebox_override("hover", make_noir_button_style("hover", accent))
	b.add_theme_stylebox_override("focus", make_noir_button_style("focus", accent))
	b.add_theme_stylebox_override("pressed", make_noir_button_style("pressed", accent))
	b.add_theme_stylebox_override("disabled", make_noir_button_style("disabled", accent))

	if key_hint.is_empty():
		b.text = text
	else:
		b.text = ""
		b.tooltip_text = text
		var row := HBoxContainer.new()
		row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		row.alignment = BoxContainer.ALIGNMENT_CENTER
		row.add_theme_constant_override("separation", 10)
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_child(row)

		var lbl := make_label(text, font_size, PARCHMENT, false, true)
		lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		row.add_child(lbl)
		b.set_meta("_noir_btn_lbl", lbl)

		var k_pill := PanelContainer.new()
		k_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
		k_pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var ksb := StyleBoxFlat.new()
		ksb.bg_color = Color(INK_DEEP.r, INK_DEEP.g, INK_DEEP.b, 0.65)
		ksb.border_color = Color(accent.r, accent.g, accent.b, 0.55)
		ksb.set_border_width_all(1)
		ksb.set_corner_radius_all(3)
		ksb.content_margin_left = 7.0
		ksb.content_margin_right = 7.0
		ksb.content_margin_top = 2.0
		ksb.content_margin_bottom = 2.0
		k_pill.add_theme_stylebox_override("panel", ksb)
		var kl := make_label(key_hint, 11, BRASS_GOLD, true, true)
		kl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		kl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		k_pill.add_child(kl)
		row.add_child(k_pill)
		b.set_meta("_noir_btn_key_lbl", kl)
	return b

static func set_noir_button_text(b: Button, text: String) -> void:
	if b == null:
		return
	if b.has_meta("_noir_btn_lbl"):
		var lbl: Label = b.get_meta("_noir_btn_lbl")
		if lbl != null:
			lbl.text = text
		b.tooltip_text = text
	else:
		b.text = text

# --- Style C Component & StyleBox Factories (Bold Graphic Poker Card UI — Zero 9-Slice Distortion) ---

## Unstretched inner gold pinstripe + 4 fixed-size notched dark-metal corner plates with brass rivets.
## Automatically compensates for PanelContainer content margins so the hardware always hugs the outer card!
class PokerFrameOverlay extends Control:
	var accent_color := CrooksTheme.BRASS_GOLD:
		set(v):
			if accent_color != v:
				accent_color = v
				queue_redraw()
	var _connected_host: Control = null

	func _init(p_accent: Color = CrooksTheme.BRASS_GOLD) -> void:
		accent_color = p_accent
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		z_index = 2
		set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		item_rect_changed.connect(queue_redraw)

	func _enter_tree() -> void:
		var host := get_parent() as Control
		if host != null and host != _connected_host:
			_connected_host = host
			if not host.resized.is_connected(queue_redraw):
				host.resized.connect(queue_redraw)
		queue_redraw()

	func _exit_tree() -> void:
		if _connected_host != null and is_instance_valid(_connected_host):
			if _connected_host.resized.is_connected(queue_redraw):
				_connected_host.resized.disconnect(queue_redraw)
		_connected_host = null

	func _draw() -> void:
		var host := get_parent() as Control
		var r := Rect2(-position, host.size) if host != null else Rect2(Vector2.ZERO, size)
		if r.size.x < 34.0 or r.size.y < 28.0:
			return

		var min_dim := minf(r.size.x, r.size.y)
		var plate := 14.0 if min_dim >= 68.0 else 10.0
		var inset_x := 5.0
		var inset_t := 5.0
		var inset_b := 6.5  # clears 5px chunky bottom bevel lip

		var x0 := r.position.x + inset_x
		var y0 := r.position.y + inset_t
		var x1 := r.end.x - inset_x
		var y1 := r.end.y - inset_b
		if x1 - x0 < plate * 2.1 or y1 - y0 < plate * 2.1:
			return

		var line_col := Color(accent_color.r, accent_color.g, accent_color.b, 0.85)
		var notch := plate + 1.5
		var step := plate - 3.5

		# Continuous unstretched 1.5px antique-gold pinstripe stepping neatly around the 4 notched corners
		var outline_pts := PackedVector2Array([
			Vector2(x0 + notch, y0),
			Vector2(x1 - notch, y0),
			Vector2(x1 - notch, y0 + step),
			Vector2(x1 - step, y0 + notch),
			Vector2(x1, y0 + notch),
			Vector2(x1, y1 - notch),
			Vector2(x1 - step, y1 - notch),
			Vector2(x1 - notch, y1 - step),
			Vector2(x1 - notch, y1),
			Vector2(x0 + notch, y1),
			Vector2(x0 + notch, y1 - step),
			Vector2(x0 + step, y1 - notch),
			Vector2(x0, y1 - notch),
			Vector2(x0, y0 + notch),
			Vector2(x0 + step, y0 + notch),
			Vector2(x0 + notch, y0 + step),
			Vector2(x0 + notch, y0),
		])
		draw_polyline(outline_pts, line_col, 1.5, true)

		# 4 fixed-size notched dark-metal corner plates with gleaming brass rivets
		var metal_fill := Color(0.145, 0.125, 0.138, 0.98)
		var metal_rim := Color(0.045, 0.025, 0.030, 1.0)
		var rivet_col := Color(0.961, 0.808, 0.455, 1.0) # #F5CE74
		var rivet_hi := Color(1.0, 0.969, 0.840, 0.95)
		var rivet_r := 2.5 if min_dim >= 68.0 else 2.0

		var px0 := r.position.x + 2.5
		var py0 := r.position.y + 2.5
		var px1 := r.end.x - 2.5
		var py1 := r.end.y - 4.0
		var chamfer := plate * 0.42

		# Top-Left corner plate
		var tl := PackedVector2Array([
			Vector2(px0, py0),
			Vector2(px0 + plate, py0),
			Vector2(px0 + plate, py0 + plate - chamfer),
			Vector2(px0 + plate - chamfer, py0 + plate),
			Vector2(px0, py0 + plate),
		])
		_draw_corner_plate(tl, Vector2(px0 + plate * 0.44, py0 + plate * 0.44), metal_fill, metal_rim, line_col, rivet_col, rivet_hi, rivet_r)

		# Top-Right corner plate
		var tr := PackedVector2Array([
			Vector2(px1, py0),
			Vector2(px1, py0 + plate),
			Vector2(px1 - plate + chamfer, py0 + plate),
			Vector2(px1 - plate, py0 + plate - chamfer),
			Vector2(px1 - plate, py0),
		])
		_draw_corner_plate(tr, Vector2(px1 - plate * 0.44, py0 + plate * 0.44), metal_fill, metal_rim, line_col, rivet_col, rivet_hi, rivet_r)

		# Bottom-Right corner plate
		var br := PackedVector2Array([
			Vector2(px1, py1),
			Vector2(px1 - plate, py1),
			Vector2(px1 - plate, py1 - plate + chamfer),
			Vector2(px1 - plate + chamfer, py1 - plate),
			Vector2(px1, py1 - plate),
		])
		_draw_corner_plate(br, Vector2(px1 - plate * 0.44, py1 - plate * 0.44), metal_fill, metal_rim, line_col, rivet_col, rivet_hi, rivet_r)

		# Bottom-Left corner plate
		var bl := PackedVector2Array([
			Vector2(px0, py1),
			Vector2(px0, py1 - plate),
			Vector2(px0 + plate - chamfer, py1 - plate),
			Vector2(px0 + plate, py1 - plate + chamfer),
			Vector2(px0 + plate, py1),
		])
		_draw_corner_plate(bl, Vector2(px0 + plate * 0.44, py1 - plate * 0.44), metal_fill, metal_rim, line_col, rivet_col, rivet_hi, rivet_r)

	func _draw_corner_plate(poly: PackedVector2Array, rivet_pos: Vector2, fill: Color, rim: Color, gold_edge: Color, rivet_col: Color, rivet_hi: Color, rivet_r: float) -> void:
		draw_colored_polygon(poly, fill)
		var closed := PackedVector2Array()
		for pt in poly:
			closed.append(pt)
		closed.append(poly[0])
		draw_polyline(closed, rim, 1.4, true)
		# Crisp gold bevel highlight along inner chamfered notch (indices 2..3)
		draw_line(poly[2], poly[3], gold_edge, 1.3, true)
		# Gleaming brass corner rivet with 1px dark rim + specular dot
		draw_circle(rivet_pos + Vector2(0.0, 0.7), rivet_r + 1.0, rim)
		draw_circle(rivet_pos, rivet_r, rivet_col)
		draw_circle(rivet_pos + Vector2(-rivet_r * 0.30, -rivet_r * 0.32), rivet_r * 0.38, rivet_hi)

static func attach_poker_frame(panel: Control, accent: Color = BRASS_GOLD) -> Control:
	if panel == null:
		return null
	if panel.has_meta("_poker_frame_overlay"):
		var existing: Variant = panel.get_meta("_poker_frame_overlay")
		if existing is PokerFrameOverlay and is_instance_valid(existing):
			(existing as PokerFrameOverlay).accent_color = accent
			return existing
	var overlay := PokerFrameOverlay.new(accent)
	panel.add_child(overlay)
	panel.set_meta("_poker_frame_overlay", overlay)
	return overlay

## Signature Style C wine-burgundy velvet or rich espresso-charcoal poker card with thick comic ink border
static func make_poker_velvet_style(pad_h := 22.0, pad_v := 18.0, burgundy := false) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.285, 0.075, 0.115, 0.96) if burgundy else Color(0.105, 0.082, 0.092, 0.95)
	sb.border_color = Color(0.06, 0.04, 0.045, 1.0)
	sb.border_width_left = 3
	sb.border_width_right = 3
	sb.border_width_top = 3
	sb.border_width_bottom = 5
	sb.set_corner_radius_all(8)
	sb.shadow_color = Color(0.02, 0.01, 0.015, 0.78)
	sb.shadow_size = 12
	sb.shadow_offset = Vector2(0, 6)
	sb.content_margin_left = pad_h
	sb.content_margin_right = pad_h
	sb.content_margin_top = pad_v
	sb.content_margin_bottom = pad_v
	return sb

## Style C chunky poker card style (rich dark charcoal, thick 3px dark comic border + 4px bottom bevel)
static func make_glass_card_style(pad_h := 22.0, pad_v := 18.0, top_accent := false, bg_alpha := 0.94) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.102, 0.078, 0.086, bg_alpha)
	if top_accent:
		sb.border_color = Color(0.56, 0.40, 0.18, 0.92)
		sb.border_width_top = 3
		sb.border_width_left = 3
		sb.border_width_right = 3
		sb.border_width_bottom = 4
	else:
		sb.border_color = Color(0.06, 0.04, 0.045, 1.0)
		sb.border_width_top = 3
		sb.border_width_left = 3
		sb.border_width_right = 3
		sb.border_width_bottom = 4
	sb.set_corner_radius_all(8)
	sb.shadow_color = Color(0.02, 0.01, 0.015, 0.76)
	sb.shadow_size = 12
	sb.shadow_offset = Vector2(0, 5)
	sb.content_margin_left = pad_h
	sb.content_margin_right = pad_h
	sb.content_margin_top = pad_v
	sb.content_margin_bottom = pad_v
	return sb

static func make_brass_panel_style(pad_h := 40.0, pad_v := 32.0) -> StyleBox:
	return make_poker_velvet_style(pad_h, pad_v, false)

## Clean obsidian-and-brass plaque for HUD decision dock
static func make_brass_plaque_style(accent: Color = BRASS_GOLD, pad_h := 34.0, pad_v := 14.0) -> StyleBox:
	return make_hud_stamp_style(accent, pad_h, pad_v)

## Style C Iconic Crimson-Red & Burnished Gold 3D Beveled Poker CTA StyleBox
static func make_primary_brass_cta_style(state := "normal", pad_h := 28.0, pad_v := 9.0) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.set_corner_radius_all(7)
	sb.content_margin_left = pad_h
	sb.content_margin_right = pad_h
	sb.content_margin_top = pad_v
	sb.content_margin_bottom = pad_v
	match state:
		"hover", "focus":
			sb.bg_color = Color(0.88, 0.25, 0.18, 1.0)
			sb.border_color = Color(0.99, 0.87, 0.50, 1.0)
			sb.border_width_left = 2
			sb.border_width_right = 2
			sb.border_width_top = 2
			sb.border_width_bottom = 4
			sb.shadow_color = Color(0.90, 0.36, 0.14, 0.52)
			sb.shadow_size = 9
			sb.shadow_offset = Vector2(0, 4)
		"pressed":
			sb.bg_color = Color(0.58, 0.12, 0.10, 1.0)
			sb.border_color = Color(0.82, 0.62, 0.24, 1.0)
			sb.border_width_left = 2
			sb.border_width_right = 2
			sb.border_width_top = 2
			sb.border_width_bottom = 1
			sb.content_margin_top = pad_v + 2.0
			sb.content_margin_bottom = maxf(2.0, pad_v - 1.0)
			sb.shadow_color = Color(0.05, 0.02, 0.02, 0.65)
			sb.shadow_size = 3
			sb.shadow_offset = Vector2(0, 1)
		"disabled":
			sb.bg_color = Color(0.32, 0.18, 0.17, 0.55)
			sb.border_color = Color(0.58, 0.46, 0.28, 0.42)
			sb.border_width_left = 2
			sb.border_width_right = 2
			sb.border_width_top = 2
			sb.border_width_bottom = 3
			sb.shadow_size = 2
		_:
			sb.bg_color = Color(0.76, 0.19, 0.14, 1.0)
			sb.border_color = Color(0.941, 0.769, 0.353, 1.0) # #F0C45A
			sb.border_width_left = 2
			sb.border_width_right = 2
			sb.border_width_top = 2
			sb.border_width_bottom = 4
			sb.shadow_color = Color(0.04, 0.015, 0.015, 0.85)
			sb.shadow_size = 6
			sb.shadow_offset = Vector2(0, 4)
	return sb

static func make_brass_button_style(state := "normal", _accent: Color = BRASS_GOLD, pad_h := 26.0, pad_v := 8.0) -> StyleBox:
	return make_primary_brass_cta_style(state, pad_h, pad_v)

## Style C chunky beveled dark-charcoal & brass game button style
static func make_ghost_button_style(state := "normal", accent: Color = BRASS_GOLD, pad_h := 14.0, pad_v := 6.0) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.set_corner_radius_all(6)
	sb.content_margin_left = pad_h
	sb.content_margin_right = pad_h
	sb.content_margin_top = pad_v
	sb.content_margin_bottom = pad_v
	match state:
		"hover", "focus":
			sb.bg_color = Color(
				lerpf(0.165, accent.r, 0.16),
				lerpf(0.130, accent.g, 0.14),
				lerpf(0.138, accent.b, 0.12),
				0.98
			)
			sb.border_color = Color(
				lerpf(accent.r, BRASS_HOT.r, 0.32),
				lerpf(accent.g, BRASS_HOT.g, 0.32),
				lerpf(accent.b, BRASS_HOT.b, 0.32),
				0.98
			)
			sb.border_width_left = 2
			sb.border_width_right = 2
			sb.border_width_top = 2
			sb.border_width_bottom = 3
			sb.shadow_color = Color(accent.r * 0.45, accent.g * 0.32, accent.b * 0.12, 0.42)
			sb.shadow_size = 6
			sb.shadow_offset = Vector2(0, 3)
		"pressed":
			sb.bg_color = Color(0.10, 0.075, 0.082, 0.98)
			sb.border_color = Color(accent.r, accent.g, accent.b, 0.92)
			sb.border_width_left = 2
			sb.border_width_right = 2
			sb.border_width_top = 2
			sb.border_width_bottom = 1
			sb.content_margin_top = pad_v + 1.5
			sb.content_margin_bottom = maxf(2.0, pad_v - 1.0)
			sb.shadow_color = Color(0.03, 0.015, 0.02, 0.65)
			sb.shadow_size = 2
			sb.shadow_offset = Vector2(0, 1)
		"disabled":
			sb.bg_color = Color(0.11, 0.09, 0.098, 0.48)
			sb.border_color = Color(0.06, 0.04, 0.045, 0.55)
			sb.set_border_width_all(2)
		_:
			sb.bg_color = Color(0.141, 0.110, 0.118, 0.96) # #241C1E
			sb.border_color = Color(
				lerpf(0.05, accent.r, 0.52),
				lerpf(0.03, accent.g, 0.52),
				lerpf(0.035, accent.b, 0.52),
				0.92
			)
			sb.border_width_left = 2
			sb.border_width_right = 2
			sb.border_width_top = 2
			sb.border_width_bottom = 3
			sb.shadow_color = Color(0.035, 0.02, 0.025, 0.72)
			sb.shadow_size = 4
			sb.shadow_offset = Vector2(0, 2)
	return sb

## Style C chunky folder index tab (raised burnished gold active vs recessed dark charcoal inactive)
static func _make_underline_tab_style(active: bool, hovered: bool, compact := false) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.corner_radius_top_left = 7
	sb.corner_radius_top_right = 7
	sb.corner_radius_bottom_left = 0
	sb.corner_radius_bottom_right = 0
	sb.border_width_left = 2
	sb.border_width_right = 2
	sb.border_width_top = 2
	sb.border_width_bottom = 0
	sb.content_margin_left = 12.0 if compact else 18.0
	sb.content_margin_right = 12.0 if compact else 18.0
	sb.content_margin_top = 6.0 if compact else 8.0
	sb.content_margin_bottom = 6.0 if compact else 8.0
	if active:
		sb.bg_color = Color(0.95, 0.74, 0.34, 1.0) if hovered else Color(0.86, 0.64, 0.24, 1.0)
		sb.border_color = Color(0.06, 0.04, 0.045, 1.0)
		sb.shadow_color = Color(0.03, 0.015, 0.02, 0.45)
		sb.shadow_size = 4
		sb.shadow_offset = Vector2(0, -1)
	else:
		sb.bg_color = Color(0.22, 0.18, 0.20, 0.96) if hovered else Color(0.16, 0.13, 0.14, 0.94)
		sb.border_color = Color(0.06, 0.04, 0.045, 1.0)
	return sb

## Sleek dark-mahogany engraved HUD stamp with a brass left accent pillar
static func make_hud_stamp_style(accent: Color = BRASS_GOLD, pad_h := 14.0, pad_v := 9.0) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(WOOD_DARK.r * 0.85, WOOD_DARK.g * 0.82, WOOD_DARK.b * 0.78, 0.90)
	sb.border_color = Color(accent.r, accent.g, accent.b, 0.78)
	sb.border_width_left = 3
	sb.border_width_top = 1
	sb.border_width_right = 1
	sb.border_width_bottom = 1
	sb.set_corner_radius_all(3)
	sb.shadow_color = Color(INK_DEEP.r, INK_DEEP.g, INK_DEEP.b, 0.68)
	sb.shadow_size = 6
	sb.shadow_offset = Vector2(0, 3)
	sb.content_margin_left = pad_h
	sb.content_margin_right = pad_h
	sb.content_margin_top = pad_v
	sb.content_margin_bottom = pad_v
	return sb

## Tactile obsidian-and-brass typewriter keycap with beveled bottom rim & warm glow
static func make_keycap_style(accent: Color = BRASS_GOLD, highlight := false) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	if highlight:
		sb.bg_color = Color(
			lerpf(WOOD_DARK.r, accent.r, 0.30),
			lerpf(WOOD_DARK.g, accent.g, 0.30),
			lerpf(WOOD_DARK.b, accent.b, 0.30),
			0.97
		)
		sb.border_color = Color(
			lerpf(accent.r, BRASS_HOT.r, 0.25),
			lerpf(accent.g, BRASS_HOT.g, 0.25),
			lerpf(accent.b, BRASS_HOT.b, 0.25),
			0.98
		)
		sb.border_width_left = 1
		sb.border_width_right = 1
		sb.border_width_top = 1
		sb.border_width_bottom = 4
		sb.shadow_color = Color(accent.r * 0.45, accent.g * 0.35, accent.b * 0.18, 0.68)
		sb.shadow_size = 7
		sb.shadow_offset = Vector2(0, 2)
	else:
		sb.bg_color = Color(WOOD_DARK.r * 0.92, WOOD_DARK.g * 0.90, WOOD_DARK.b * 0.88, 0.94)
		sb.border_color = Color(accent.r, accent.g, accent.b, 0.72)
		sb.border_width_left = 1
		sb.border_width_right = 1
		sb.border_width_top = 1
		sb.border_width_bottom = 3
		sb.shadow_color = Color(INK_DEEP.r, INK_DEEP.g, INK_DEEP.b, 0.74)
		sb.shadow_size = 4
		sb.shadow_offset = Vector2(0, 2)
	sb.set_corner_radius_all(4)
	sb.content_margin_left = 10.0
	sb.content_margin_right = 10.0
	sb.content_margin_top = 4.0
	sb.content_margin_bottom = 5.0
	return sb

## Backing pill for primary contextual action rows in bottom-right legend
static func make_action_pill_style(accent: Color = BRASS_GOLD, primary := false) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	if primary:
		sb.bg_color = Color(
			lerpf(WOOD_DARK.r, accent.r, 0.14),
			lerpf(WOOD_DARK.g, accent.g, 0.14),
			lerpf(WOOD_DARK.b, accent.b, 0.14),
			0.90
		)
		sb.border_color = Color(accent.r, accent.g, accent.b, 0.72)
		sb.border_width_right = 3
		sb.border_width_top = 1
		sb.border_width_bottom = 1
		sb.border_width_left = 1
		sb.shadow_color = Color(INK_DEEP.r, INK_DEEP.g, INK_DEEP.b, 0.65)
		sb.shadow_size = 5
		sb.shadow_offset = Vector2(0, 2)
	else:
		sb.bg_color = Color(INK_DEEP.r, INK_DEEP.g, INK_DEEP.b, 0.62)
		sb.border_color = Color(BRASS_DIM.r, BRASS_DIM.g, BRASS_DIM.b, 0.40)
		sb.set_border_width_all(1)
	sb.set_corner_radius_all(4)
	sb.content_margin_left = 14.0
	sb.content_margin_right = 10.0
	sb.content_margin_top = 5.0
	sb.content_margin_bottom = 5.0
	return sb

static func make_badge_pill_style(accent: Color = BRASS_GOLD) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(
		lerpf(INK_DEEP.r, accent.r, 0.22),
		lerpf(INK_DEEP.g, accent.g, 0.22),
		lerpf(INK_DEEP.b, accent.b, 0.22),
		0.92
	)
	sb.border_color = Color(accent.r, accent.g, accent.b, 0.85)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(3)
	sb.shadow_color = Color(INK_DEEP.r, INK_DEEP.g, INK_DEEP.b, 0.60)
	sb.shadow_size = 3
	sb.shadow_offset = Vector2(0, 1)
	sb.content_margin_left = 8.0
	sb.content_margin_right = 8.0
	sb.content_margin_top = 2.0
	sb.content_margin_bottom = 2.0
	return sb

## Embossed wax-seal / speakeasy stamp pill for Rent Showdown verdicts & out stamps
static func make_wax_seal_badge_style(accent: Color = FELT_SAFE, bold_seal := false) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	var mix := 0.36 if bold_seal else 0.24
	sb.bg_color = Color(
		lerpf(INK_DEEP.r, accent.r, mix),
		lerpf(INK_DEEP.g, accent.g, mix),
		lerpf(INK_DEEP.b, accent.b, mix),
		0.96
	)
	sb.border_color = Color(
		lerpf(accent.r, BRASS_HOT.r, 0.22),
		lerpf(accent.g, BRASS_HOT.g, 0.22),
		lerpf(accent.b, BRASS_HOT.b, 0.22),
		0.94
	)
	sb.border_width_left = 2 if bold_seal else 1
	sb.border_width_right = 2 if bold_seal else 1
	sb.border_width_top = 1
	sb.border_width_bottom = 2
	sb.set_corner_radius_all(4)
	sb.shadow_color = Color(accent.r * 0.40, accent.g * 0.20, accent.b * 0.16, 0.65 if bold_seal else 0.45)
	sb.shadow_size = 6 if bold_seal else 4
	sb.shadow_offset = Vector2(0, 2)
	sb.content_margin_left = 10.0
	sb.content_margin_right = 10.0
	sb.content_margin_top = 3.0
	sb.content_margin_bottom = 3.0
	return sb

static func make_guide_card_style(accent: Color = BRASS_GOLD) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(WOOD_DARK.r * 0.94, WOOD_DARK.g * 0.92, WOOD_DARK.b * 0.90, 0.92)
	sb.border_color = Color(accent.r, accent.g, accent.b, 0.72)
	sb.border_width_left = 3
	sb.border_width_top = 1
	sb.border_width_right = 1
	sb.border_width_bottom = 1
	sb.set_corner_radius_all(3)
	sb.shadow_color = Color(INK_DEEP.r, INK_DEEP.g, INK_DEEP.b, 0.62)
	sb.shadow_size = 5
	sb.shadow_offset = Vector2(0, 2)
	sb.content_margin_left = 14.0
	sb.content_margin_right = 14.0
	sb.content_margin_top = 10.0
	sb.content_margin_bottom = 10.0
	return sb

## 1px-2px horizontal hairline rule with optional smooth edge fades (Liar's Bar refs 08, 24)
static func make_fading_rule(col: Color = BRASS_GOLD, width := 220.0, height := 1.0, fade_left := true, fade_right := true, alpha := 0.72) -> TextureRect:
	var tr := TextureRect.new()
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.custom_minimum_size = Vector2(width, height)
	var grad := Gradient.new()
	var c_full := Color(col.r, col.g, col.b, alpha)
	var c_zero := Color(col.r, col.g, col.b, 0.0)
	if fade_left and fade_right:
		grad.colors = PackedColorArray([c_zero, c_full, c_full, c_zero])
		grad.offsets = PackedFloat32Array([0.0, 0.20, 0.80, 1.0])
	elif fade_right:
		grad.colors = PackedColorArray([c_full, c_full, c_zero])
		grad.offsets = PackedFloat32Array([0.0, 0.52, 1.0])
	elif fade_left:
		grad.colors = PackedColorArray([c_zero, c_full, c_full])
		grad.offsets = PackedFloat32Array([0.0, 0.48, 1.0])
	else:
		grad.colors = PackedColorArray([c_full, c_full])
		grad.offsets = PackedFloat32Array([0.0, 1.0])
	var gtex := GradientTexture2D.new()
	gtex.gradient = grad
	gtex.fill_from = Vector2(0.0, 0.5)
	gtex.fill_to = Vector2(1.0, 0.5)
	gtex.width = 128
	gtex.height = 4
	tr.texture = gtex
	return tr

## Soft horizontal strip that fades cleanly at left & right edges (frameless showdown rows / spotlight)
static func make_fading_bar_bg(col: Color = INK_DEEP, center_alpha := 0.58) -> TextureRect:
	var tr := TextureRect.new()
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	var grad := Gradient.new()
	grad.colors = PackedColorArray([
		Color(col.r, col.g, col.b, 0.0),
		Color(col.r, col.g, col.b, center_alpha),
		Color(col.r, col.g, col.b, center_alpha),
		Color(col.r, col.g, col.b, 0.0),
	])
	grad.offsets = PackedFloat32Array([0.0, 0.16, 0.84, 1.0])
	var gtex := GradientTexture2D.new()
	gtex.gradient = grad
	gtex.fill_from = Vector2(0.0, 0.5)
	gtex.fill_to = Vector2(1.0, 0.5)
	gtex.width = 256
	gtex.height = 8
	tr.texture = gtex
	return tr

## Subtle vertical 1px editorial hairline fading top & bottom (Liar's Bar refs 03, 04)
static func make_vertical_fading_rule(col: Color = BRASS_DIM, alpha := 0.28) -> TextureRect:
	var tr := TextureRect.new()
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	var grad := Gradient.new()
	grad.colors = PackedColorArray([
		Color(col.r, col.g, col.b, 0.0),
		Color(col.r, col.g, col.b, alpha),
		Color(col.r, col.g, col.b, alpha),
		Color(col.r, col.g, col.b, 0.0),
	])
	grad.offsets = PackedFloat32Array([0.0, 0.15, 0.85, 1.0])
	var gtex := GradientTexture2D.new()
	gtex.gradient = grad
	gtex.fill_from = Vector2(0.5, 0.0)
	gtex.fill_to = Vector2(0.5, 1.0)
	gtex.width = 4
	gtex.height = 256
	tr.texture = gtex
	return tr

## Soft radial aura for victory crest badge & focal highlights (Liar's Bar refs 27, 28)
static func make_radial_glow(col: Color = BRASS_GOLD, center_alpha := 0.45) -> TextureRect:
	var tr := TextureRect.new()
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	var grad := Gradient.new()
	grad.colors = PackedColorArray([
		Color(col.r, col.g, col.b, center_alpha),
		Color(col.r, col.g, col.b, center_alpha * 0.38),
		Color(col.r, col.g, col.b, 0.0),
	])
	grad.offsets = PackedFloat32Array([0.0, 0.48, 1.0])
	var gtex := GradientTexture2D.new()
	gtex.gradient = grad
	gtex.fill = GradientTexture2D.FILL_RADIAL
	gtex.fill_from = Vector2(0.5, 0.5)
	gtex.fill_to = Vector2(0.98, 0.5)
	gtex.width = 192
	gtex.height = 192
	tr.texture = gtex
	return tr

## Feathered translucent dark-velvet radial gradient scrim (zero hard borders!)
static func make_velvet_radial_scrim(col: Color = INK_DEEP, center_alpha := 0.84) -> TextureRect:
	var tr := TextureRect.new()
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	var grad := Gradient.new()
	grad.colors = PackedColorArray([
		Color(col.r, col.g, col.b, center_alpha),
		Color(col.r, col.g, col.b, center_alpha * 0.72),
		Color(col.r, col.g, col.b, center_alpha * 0.24),
		Color(col.r, col.g, col.b, 0.0),
	])
	grad.offsets = PackedFloat32Array([0.0, 0.38, 0.72, 1.0])
	var gtex := GradientTexture2D.new()
	gtex.gradient = grad
	gtex.fill = GradientTexture2D.FILL_RADIAL
	gtex.fill_from = Vector2(0.5, 0.62)
	gtex.fill_to = Vector2(1.0, 0.62)
	gtex.width = 256
	gtex.height = 160
	tr.texture = gtex
	return tr

## Luminous Art-Deco hover sheen strip (fades gently from warm brass on left to transparent)
static func make_hover_sheen_style(accent: Color = BRASS_GOLD) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(accent.r, accent.g, accent.b, 0.16)
	sb.border_color = Color(BRASS_HOT.r, BRASS_HOT.g, BRASS_HOT.b, 0.42)
	sb.border_width_top = 1
	sb.border_width_bottom = 1
	sb.set_corner_radius_all(2)
	sb.content_margin_left = 14
	sb.content_margin_right = 24
	sb.content_margin_top = 4
	sb.content_margin_bottom = 4
	return sb

# --- Custom Art-Deco Vector Ornaments (Zero Unicode / Emoji Hacks) ---

## Custom-drawn beveled brass triangular chevron (replaces raw ASCII '<' / '>' hacks)
class BrassChevron extends Control:
	var direction := 1  # -1 = left, +1 = right
	var accent_color := CrooksTheme.BRASS_GOLD:
		set(v):
			accent_color = v
			queue_redraw()
	var nudge_x := 0.0:
		set(v):
			nudge_x = v
			queue_redraw()

	func _init(p_dir := 1, p_col: Color = CrooksTheme.BRASS_GOLD, p_size := Vector2(18, 22)) -> void:
		direction = -1 if p_dir < 0 else 1
		accent_color = p_col
		custom_minimum_size = p_size
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var c := size * 0.5 + Vector2(nudge_x, 0.0)
		var hw := minf(size.x, size.y) * 0.34
		var hh := minf(size.x, size.y) * 0.42
		var dir := float(direction)
		var pts := PackedVector2Array([
			c + Vector2(dir * hw, 0.0),
			c + Vector2(-dir * hw, -hh),
			c + Vector2(-dir * hw * 0.36, 0.0),
			c + Vector2(-dir * hw, hh),
		])
		var sh_pts := PackedVector2Array()
		for p in pts:
			sh_pts.append(p + Vector2(1.0, 2.0))
		draw_colored_polygon(sh_pts, Color(CrooksTheme.INK_DEEP.r, CrooksTheme.INK_DEEP.g, CrooksTheme.INK_DEEP.b, 0.80))
		draw_colored_polygon(pts, accent_color)
		draw_polyline(PackedVector2Array([pts[1], pts[0], pts[3]]), Color(CrooksTheme.BRASS_HOT.r, CrooksTheme.BRASS_HOT.g, CrooksTheme.BRASS_HOT.b, 0.88), 1.3, true)

## Custom-drawn 1920s Art-Deco faceted brass diamond ornament
class ArtDecoDiamond extends Control:
	var accent_color := CrooksTheme.BRASS_GOLD:
		set(v):
			accent_color = v
			queue_redraw()

	func _init(p_col: Color = CrooksTheme.BRASS_GOLD, p_size := Vector2(12, 12)) -> void:
		accent_color = p_col
		custom_minimum_size = p_size
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var c := size * 0.5
		var r := minf(size.x, size.y) * 0.40
		var outer := PackedVector2Array([
			c + Vector2(0.0, -r),
			c + Vector2(r * 1.1, 0.0),
			c + Vector2(0.0, r),
			c + Vector2(-r * 1.1, 0.0),
		])
		var sh := PackedVector2Array()
		for p in outer:
			sh.append(p + Vector2(0.8, 1.4))
		draw_colored_polygon(sh, Color(CrooksTheme.INK_DEEP.r, CrooksTheme.INK_DEEP.g, CrooksTheme.INK_DEEP.b, 0.78))
		draw_colored_polygon(outer, accent_color)
		var inner := PackedVector2Array([
			c + Vector2(0.0, -r * 0.45),
			c + Vector2(r * 0.48, 0.0),
			c + Vector2(0.0, r * 0.45),
			c + Vector2(-r * 0.48, 0.0),
		])
		draw_colored_polygon(inner, Color(CrooksTheme.BRASS_HOT.r, CrooksTheme.BRASS_HOT.g, CrooksTheme.BRASS_HOT.b, 0.92))

## Custom-drawn 1920s Art-Deco double-hairline divider with central faceted brass diamond
class ArtDecoDivider extends Control:
	var accent_color := CrooksTheme.BRASS_GOLD:
		set(v):
			accent_color = v
			queue_redraw()
	var double_line := true
	var align_left := false

	func _init(p_width := 320.0, p_col: Color = CrooksTheme.BRASS_GOLD, p_double := true, p_align_left := false) -> void:
		accent_color = p_col
		double_line = p_double
		align_left = p_align_left
		custom_minimum_size = Vector2(p_width, 12.0 if p_double else 10.0)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var cy := size.y * 0.5
		var col_hi := Color(accent_color.r, accent_color.g, accent_color.b, 0.82)
		var col_mid := Color(accent_color.r, accent_color.g, accent_color.b, 0.44)
		var col_dim := Color(accent_color.r, accent_color.g, accent_color.b, 0.14)

		if align_left:
			var dx := 6.0
			var d := 3.6
			var pts := PackedVector2Array([
				Vector2(dx, cy - d),
				Vector2(dx + d * 1.15, cy),
				Vector2(dx, cy + d),
				Vector2(dx - d * 1.15, cy),
			])
			draw_colored_polygon(pts, col_hi)
			draw_circle(Vector2(dx, cy), 1.3, CrooksTheme.BRASS_HOT)
			var start_x := dx + 10.0
			var mid_x := lerpf(start_x, size.x, 0.58)
			draw_line(Vector2(start_x, cy), Vector2(mid_x, cy), col_hi, 1.3, true)
			draw_line(Vector2(mid_x, cy), Vector2(size.x, cy), col_dim, 1.0, true)
			if double_line:
				var end2 := lerpf(start_x, size.x, 0.72)
				draw_line(Vector2(start_x + 4.0, cy + 3.0), Vector2(end2, cy + 3.0), col_mid, 1.0, true)
			return

		var cx := size.x * 0.5
		var span := size.x * 0.48
		var gap := 12.0
		# Symmetrical main tapered rule
		draw_line(Vector2(cx - span, cy), Vector2(cx - gap, cy), col_dim, 1.0, true)
		draw_line(Vector2(cx - span * 0.62, cy), Vector2(cx - gap, cy), col_hi, 1.3, true)
		draw_line(Vector2(cx + gap, cy), Vector2(cx + span, cy), col_dim, 1.0, true)
		draw_line(Vector2(cx + gap, cy), Vector2(cx + span * 0.62, cy), col_hi, 1.3, true)
		# Delicate secondary parallel Art-Deco hairline
		if double_line:
			var sub_span := span * 0.52
			var sub_gap := gap + 6.0
			draw_line(Vector2(cx - sub_span, cy + 3.2), Vector2(cx - sub_gap, cy + 3.2), col_mid, 1.0, true)
			draw_line(Vector2(cx + sub_gap, cy + 3.2), Vector2(cx + sub_span, cy + 3.2), col_mid, 1.0, true)
			draw_line(Vector2(cx - sub_span * 0.65, cy - 3.2), Vector2(cx - sub_gap, cy - 3.2), col_dim, 1.0, true)
			draw_line(Vector2(cx + sub_gap, cy - 3.2), Vector2(cx + sub_span * 0.65, cy - 3.2), col_dim, 1.0, true)

		# Central faceted brass diamond
		var d := 4.2
		var pts := PackedVector2Array([
			Vector2(cx, cy - d),
			Vector2(cx + d * 1.15, cy),
			Vector2(cx, cy + d),
			Vector2(cx - d * 1.15, cy),
		])
		draw_colored_polygon(pts, col_hi)
		draw_circle(Vector2(cx, cy), 1.5, CrooksTheme.BRASS_HOT)

## Minimalist 1920s Art-Deco brass dealer crown badge (for TAB Live Ledger)
class ArtDecoCrown extends Control:
	var accent_color := CrooksTheme.BRASS_HOT:
		set(v):
			accent_color = v
			queue_redraw()

	func _init(p_col: Color = CrooksTheme.BRASS_HOT, p_size := Vector2(16, 13)) -> void:
		accent_color = p_col
		custom_minimum_size = p_size
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var w := size.x
		var h := size.y
		var pts := PackedVector2Array([
			Vector2(w * 0.10, h * 0.84),
			Vector2(w * 0.14, h * 0.28),
			Vector2(w * 0.34, h * 0.56),
			Vector2(w * 0.50, h * 0.14),
			Vector2(w * 0.66, h * 0.56),
			Vector2(w * 0.86, h * 0.28),
			Vector2(w * 0.90, h * 0.84),
		])
		draw_colored_polygon(pts, accent_color)
		draw_line(Vector2(w * 0.10, h * 0.92), Vector2(w * 0.90, h * 0.92), CrooksTheme.BRASS_GOLD, 1.4, true)
		draw_circle(Vector2(w * 0.50, h * 0.14), 1.4, CrooksTheme.PARCHMENT)

static func make_corner_scrim(fill_from: Vector2, fill_to: Vector2, max_alpha := 0.72) -> TextureRect:
	var tr := TextureRect.new()
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	var grad := Gradient.new()
	grad.colors = PackedColorArray([
		Color(INK_DEEP.r, INK_DEEP.g, INK_DEEP.b, max_alpha),
		Color(INK_DEEP.r, INK_DEEP.g, INK_DEEP.b, max_alpha * 0.45),
		Color(INK_DEEP.r, INK_DEEP.g, INK_DEEP.b, 0.0),
	])
	grad.offsets = PackedFloat32Array([0.0, 0.48, 1.0])
	var gtex := GradientTexture2D.new()
	gtex.gradient = grad
	gtex.fill = GradientTexture2D.FILL_RADIAL
	gtex.fill_from = fill_from
	gtex.fill_to = fill_to
	gtex.width = 256
	gtex.height = 256
	tr.texture = gtex
	return tr

# --- Widget Factories ---

static func make_label(text: String, font_size: int, col: Color = PARCHMENT, use_num_font := false, bold := true) -> Label:
	var l := Label.new()
	l.text = text
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.add_theme_font_override("font", display_num() if use_num_font else (zh_bold() if bold else zh_regular()))
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", col)
	l.add_theme_color_override("font_shadow_color", Color(INK_DEEP.r, INK_DEEP.g, INK_DEEP.b, 0.90))
	l.add_theme_constant_override("shadow_offset_x", 1)
	l.add_theme_constant_override("shadow_offset_y", 2)
	l.add_theme_color_override("font_outline_color", Color(INK_DEEP.r, INK_DEEP.g, INK_DEEP.b, 0.78))
	l.add_theme_constant_override("outline_size", 1)
	return l

## Flanking brass spade/club ornaments + outer 1px comic-ink contour for Style C Poker CTAs
class _PokerCtaOrnament extends Control:
	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		item_rect_changed.connect(queue_redraw)

	func _draw() -> void:
		if size.x < 48.0 or size.y < 24.0:
			return
		var ink := Color(0.06, 0.025, 0.025, 0.96)
		var gold := Color(0.955, 0.805, 0.420, 0.95)
		var gold_hi := Color(1.0, 0.94, 0.72, 0.90)
		var dark_pip := Color(0.11, 0.06, 0.06, 0.96)

		# Crisp 1px outer comic-ink contour hugging the rounded CTA silhouette
		draw_rect(Rect2(Vector2(0.5, 0.5), size - Vector2(1.0, 1.0)), ink, false, 1.2)

		var cy := size.y * 0.5 - 1.0
		if size.x >= 165.0:
			# Left spade emblem + Right club/diamond emblem (matching Style C concept!)
			_draw_spade(Vector2(17.5, cy), 6.2, dark_pip, gold)
			_draw_club(Vector2(size.x - 17.5, cy), 5.6, dark_pip, gold)
		elif size.x >= 110.0:
			# Compact flanking gold diamonds for narrower CTAs
			_draw_mini_diamond(Vector2(11.0, cy), 3.6, gold, gold_hi)
			_draw_mini_diamond(Vector2(size.x - 11.0, cy), 3.6, gold, gold_hi)

	func _draw_spade(c: Vector2, r: float, fill: Color, rim: Color) -> void:
		var pts := PackedVector2Array([
			c + Vector2(0.0, -r * 1.15),
			c + Vector2(r * 0.95, r * 0.15),
			c + Vector2(r * 0.45, r * 0.65),
			c + Vector2(0.0, r * 0.35),
			c + Vector2(-r * 0.45, r * 0.65),
			c + Vector2(-r * 0.95, r * 0.15),
		])
		draw_colored_polygon(pts, fill)
		var closed := PackedVector2Array()
		for p in pts:
			closed.append(p)
		closed.append(pts[0])
		draw_polyline(closed, rim, 1.3, true)
		var stem := PackedVector2Array([
			c + Vector2(0.0, r * 0.25),
			c + Vector2(r * 0.38, r * 1.05),
			c + Vector2(-r * 0.38, r * 1.05),
		])
		draw_colored_polygon(stem, fill)
		draw_line(c + Vector2(-r * 0.38, r * 1.05), c + Vector2(r * 0.38, r * 1.05), rim, 1.2, true)

	func _draw_club(c: Vector2, r: float, fill: Color, rim: Color) -> void:
		var rad := r * 0.50
		var top_c := c + Vector2(0.0, -r * 0.48)
		var left_c := c + Vector2(-r * 0.52, r * 0.16)
		var right_c := c + Vector2(r * 0.52, r * 0.16)
		for lp in [top_c, left_c, right_c]:
			draw_circle(lp, rad + 1.0, rim)
		for lp in [top_c, left_c, right_c]:
			draw_circle(lp, rad, fill)
		draw_circle(c + Vector2(0.0, -r * 0.04), rad * 0.62, fill)
		var stem := PackedVector2Array([
			c + Vector2(0.0, r * 0.20),
			c + Vector2(r * 0.36, r * 1.05),
			c + Vector2(-r * 0.36, r * 1.05),
		])
		draw_colored_polygon(stem, fill)
		draw_line(c + Vector2(-r * 0.36, r * 1.05), c + Vector2(r * 0.36, r * 1.05), rim, 1.2, true)

	func _draw_mini_diamond(c: Vector2, r: float, col: Color, hi: Color) -> void:
		var pts := PackedVector2Array([
			c + Vector2(0.0, -r),
			c + Vector2(r * 0.9, 0.0),
			c + Vector2(0.0, r),
			c + Vector2(-r * 0.9, 0.0),
		])
		draw_colored_polygon(pts, col)
		draw_circle(c, r * 0.32, hi)

## Mini custom-drawn gold spade or diamond pip for the Style C title ribbon plaque
class _MiniSuitPip extends Control:
	var suit := "diamond"  # "spade" | "diamond"
	var pip_color := Color(0.955, 0.805, 0.420)

	func _init(p_suit := "diamond", p_size := Vector2(12, 12), p_col := Color(0.955, 0.805, 0.420)) -> void:
		suit = p_suit
		pip_color = p_col
		custom_minimum_size = p_size
		size_flags_vertical = Control.SIZE_SHRINK_CENTER
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var c := size * 0.5
		var r := minf(size.x, size.y) * 0.42
		var ink := Color(0.08, 0.03, 0.03, 0.92)
		if suit == "spade":
			var pts := PackedVector2Array([
				c + Vector2(0.0, -r * 1.05),
				c + Vector2(r * 0.92, r * 0.12),
				c + Vector2(r * 0.42, r * 0.58),
				c + Vector2(0.0, r * 0.30),
				c + Vector2(-r * 0.42, r * 0.58),
				c + Vector2(-r * 0.92, r * 0.12),
			])
			draw_colored_polygon(pts, pip_color)
			var stem := PackedVector2Array([
				c + Vector2(0.0, r * 0.20),
				c + Vector2(r * 0.35, r * 0.95),
				c + Vector2(-r * 0.35, r * 0.95),
			])
			draw_colored_polygon(stem, pip_color)
		else:
			var sh := PackedVector2Array([
				c + Vector2(0.8, -r + 1.0),
				c + Vector2(r * 0.95 + 0.8, 1.0),
				c + Vector2(0.8, r + 1.0),
				c + Vector2(-r * 0.95 + 0.8, 1.0),
			])
			draw_colored_polygon(sh, ink)
			var pts := PackedVector2Array([
				c + Vector2(0.0, -r),
				c + Vector2(r * 0.95, 0.0),
				c + Vector2(0.0, r),
				c + Vector2(-r * 0.95, 0.0),
			])
			draw_colored_polygon(pts, pip_color)
			draw_circle(c, r * 0.30, CrooksTheme.BRASS_HOT)

static func _load_poker_cta_shader() -> Shader:
	if _poker_cta_shader == null and ResourceLoader.exists(SHADER_POKER_CTA):
		_poker_cta_shader = load(SHADER_POKER_CTA) as Shader
	return _poker_cta_shader

static func make_brass_button(text: String, font_size := 18, min_size := Vector2(190, 48), _accent: Color = BRASS_GOLD) -> Button:
	var b := make_primary_brass_cta(text, min_size)
	b.add_theme_font_size_override("font_size", font_size)
	return b

## Style C Iconic Crimson-Gold 3D Beveled Poker CTA with gloss shader, flanking suit pips & press bounce
static func make_primary_brass_cta(text: String, min_size := Vector2(220, 48)) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_ALL
	b.custom_minimum_size = min_size
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.add_theme_font_override("font", zh_black())
	b.add_theme_font_size_override("font_size", 18 if min_size.y >= 44.0 else 16)
	var ivory := Color(1.0, 0.96, 0.88)
	var ivory_hi := Color(1.0, 0.99, 0.92)
	b.add_theme_color_override("font_color", ivory)
	b.add_theme_color_override("font_hover_color", ivory_hi)
	b.add_theme_color_override("font_focus_color", ivory_hi)
	b.add_theme_color_override("font_pressed_color", Color(0.96, 0.88, 0.72))
	b.add_theme_color_override("font_disabled_color", Color(ASH_MUTED.r, ASH_MUTED.g, ASH_MUTED.b, 0.58))
	b.add_theme_color_override("font_outline_color", Color(0.102, 0.031, 0.024, 1.0)) # #1A0806
	b.add_theme_constant_override("outline_size", 2)
	b.add_theme_color_override("font_shadow_color", Color(0.08, 0.02, 0.02, 0.94))
	b.add_theme_constant_override("shadow_offset_x", 0)
	b.add_theme_constant_override("shadow_offset_y", 2)
	var pad_h := 32.0 if min_size.x >= 165.0 else 22.0
	var pad_v := 8.0 if min_size.y >= 44.0 else 5.0
	b.add_theme_stylebox_override("normal", make_primary_brass_cta_style("normal", pad_h, pad_v))
	b.add_theme_stylebox_override("hover", make_primary_brass_cta_style("hover", pad_h, pad_v))
	b.add_theme_stylebox_override("focus", make_primary_brass_cta_style("focus", pad_h, pad_v))
	b.add_theme_stylebox_override("pressed", make_primary_brass_cta_style("pressed", pad_h, pad_v))
	b.add_theme_stylebox_override("disabled", make_primary_brass_cta_style("disabled", pad_h, pad_v))

	# Glossy bevel & diagonal sheen shader overlay (inset inside gold border, leaves text crystal clear)
	var sh := _load_poker_cta_shader()
	var smat: ShaderMaterial = null
	if sh != null:
		smat = ShaderMaterial.new()
		smat.shader = sh
		var gloss := ColorRect.new()
		gloss.mouse_filter = Control.MOUSE_FILTER_IGNORE
		gloss.color = Color(1.0, 1.0, 1.0, 1.0)
		gloss.material = smat
		gloss.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		gloss.offset_left = 3.0
		gloss.offset_top = 3.0
		gloss.offset_right = -3.0
		gloss.offset_bottom = -5.0
		b.add_child(gloss)

	# Flanking brass suit pips + outer 1px black comic contour
	var orn := _PokerCtaOrnament.new()
	b.add_child(orn)

	# Interactive hover sheen & physical press bounce
	b.mouse_entered.connect(func() -> void:
		if smat != null:
			smat.set_shader_parameter("hover_amount", 1.0)
	)
	b.mouse_exited.connect(func() -> void:
		if smat != null:
			smat.set_shader_parameter("hover_amount", 0.0)
			smat.set_shader_parameter("pressed_amount", 0.0)
	)
	b.focus_entered.connect(func() -> void:
		if smat != null:
			smat.set_shader_parameter("hover_amount", 1.0)
	)
	b.focus_exited.connect(func() -> void:
		if smat != null:
			smat.set_shader_parameter("hover_amount", 0.0)
	)
	b.button_down.connect(func() -> void:
		if smat != null:
			smat.set_shader_parameter("pressed_amount", 1.0)
		if b.is_inside_tree():
			b.pivot_offset = b.size * 0.5
			if b.has_meta("_cta_bounce_tw"):
				var prev: Variant = b.get_meta("_cta_bounce_tw")
				if prev is Tween and (prev as Tween).is_valid():
					(prev as Tween).kill()
			var tw := b.create_tween()
			b.set_meta("_cta_bounce_tw", tw)
			tw.tween_property(b, "scale", Vector2(0.975, 0.96), 0.06).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	)
	b.button_up.connect(func() -> void:
		if smat != null:
			smat.set_shader_parameter("pressed_amount", 0.0)
		if b.is_inside_tree():
			b.pivot_offset = b.size * 0.5
			if b.has_meta("_cta_bounce_tw"):
				var prev: Variant = b.get_meta("_cta_bounce_tw")
				if prev is Tween and (prev as Tween).is_valid():
					(prev as Tween).kill()
			var tw := b.create_tween()
			b.set_meta("_cta_bounce_tw", tw)
			tw.tween_property(b, "scale", Vector2.ONE, 0.14).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	)
	return b

## Style C dark charcoal poker ledger panel
static func make_ledger_panel_style(pad_x := 22.0, pad_y := 18.0) -> StyleBoxFlat:
	return make_glass_card_style(pad_x, pad_y, true, 0.95)

## Style C chunky beveled dark-charcoal/brass game button for secondary & utility actions
static func make_ghost_button(text: String, font_size := 14, min_size := Vector2(84, 36), accent: Color = BRASS_GOLD) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_ALL
	b.custom_minimum_size = min_size
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.add_theme_font_override("font", zh_bold())
	b.add_theme_font_size_override("font_size", font_size)
	b.add_theme_color_override("font_color", PARCHMENT)
	b.add_theme_color_override("font_hover_color", BRASS_HOT)
	b.add_theme_color_override("font_focus_color", BRASS_HOT)
	b.add_theme_color_override("font_pressed_color", BRASS_HOT)
	b.add_theme_color_override("font_disabled_color", Color(ASH_MUTED.r, ASH_MUTED.g, ASH_MUTED.b, 0.45))
	b.add_theme_color_override("font_outline_color", Color(COMIC_INK.r, COMIC_INK.g, COMIC_INK.b, 0.88))
	b.add_theme_constant_override("outline_size", 1)
	b.add_theme_color_override("font_shadow_color", Color(COMIC_INK.r, COMIC_INK.g, COMIC_INK.b, 0.82))
	b.add_theme_constant_override("shadow_offset_x", 0)
	b.add_theme_constant_override("shadow_offset_y", 1)
	var pad_h := 10.0 if min_size.x <= 72.0 else 14.0
	var pad_v := 3.0 if min_size.y <= 30.0 else 6.0
	b.add_theme_stylebox_override("normal", make_ghost_button_style("normal", accent, pad_h, pad_v))
	b.add_theme_stylebox_override("hover", make_ghost_button_style("hover", accent, pad_h, pad_v))
	b.add_theme_stylebox_override("focus", make_ghost_button_style("focus", accent, pad_h, pad_v))
	b.add_theme_stylebox_override("pressed", make_ghost_button_style("pressed", accent, pad_h, pad_v))
	b.add_theme_stylebox_override("disabled", make_ghost_button_style("disabled", accent, pad_h, pad_v))
	return b

## Style C Chunky Folder Index Tab (raised burnished gold active vs recessed dark charcoal inactive)
static func make_underline_tab(text: String, active := false, font_size := 15) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_ALL
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.add_theme_font_size_override("font_size", font_size)
	b.add_theme_color_override("font_disabled_color", Color(ASH_MUTED.r, ASH_MUTED.g, ASH_MUTED.b, 0.42))
	b.set_meta("_tab_compact", font_size <= 14)

	# Crisp top specular gold bevel strip shown only when tab is active
	var top_hi := ColorRect.new()
	top_hi.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_hi.color = Color(1.0, 0.91, 0.62, 0.82)
	top_hi.anchor_left = 0.0
	top_hi.anchor_right = 1.0
	top_hi.anchor_top = 0.0
	top_hi.anchor_bottom = 0.0
	top_hi.offset_left = 5.0
	top_hi.offset_right = -5.0
	top_hi.offset_top = 2.0
	top_hi.offset_bottom = 4.0
	b.add_child(top_hi)
	b.set_meta("_tab_top_hi", top_hi)

	set_underline_tab_active(b, active)
	return b

static func set_underline_tab_active(btn: Button, active: bool) -> void:
	if btn == null:
		return
	var compact: bool = btn.get_meta("_tab_compact") if btn.has_meta("_tab_compact") else false
	btn.set_meta("_underline_active", active)
	if active:
		var dark_ink := Color(0.086, 0.043, 0.020) # #160B05
		btn.add_theme_font_override("font", zh_black())
		btn.add_theme_color_override("font_color", dark_ink)
		btn.add_theme_color_override("font_hover_color", dark_ink)
		btn.add_theme_color_override("font_focus_color", dark_ink)
		btn.add_theme_color_override("font_pressed_color", dark_ink)
		btn.add_theme_constant_override("outline_size", 0)
		btn.add_theme_color_override("font_shadow_color", Color(1.0, 0.90, 0.58, 0.42))
		btn.add_theme_constant_override("shadow_offset_x", 0)
		btn.add_theme_constant_override("shadow_offset_y", 1)
	else:
		btn.add_theme_font_override("font", zh_bold())
		btn.add_theme_color_override("font_color", Color(0.749, 0.682, 0.627)) # #BFAEA0
		btn.add_theme_color_override("font_hover_color", Color(1.0, 0.949, 0.839)) # #FFF2D6
		btn.add_theme_color_override("font_focus_color", Color(1.0, 0.949, 0.839))
		btn.add_theme_color_override("font_pressed_color", Color(1.0, 0.949, 0.839))
		btn.add_theme_color_override("font_outline_color", Color(COMIC_INK.r, COMIC_INK.g, COMIC_INK.b, 0.85))
		btn.add_theme_constant_override("outline_size", 1)
		btn.add_theme_color_override("font_shadow_color", Color(COMIC_INK.r, COMIC_INK.g, COMIC_INK.b, 0.85))
		btn.add_theme_constant_override("shadow_offset_x", 0)
		btn.add_theme_constant_override("shadow_offset_y", 1)
	btn.add_theme_stylebox_override("normal", _make_underline_tab_style(active, false, compact))
	btn.add_theme_stylebox_override("hover", _make_underline_tab_style(active, true, compact))
	btn.add_theme_stylebox_override("focus", _make_underline_tab_style(active, true, compact))
	btn.add_theme_stylebox_override("pressed", _make_underline_tab_style(true, true, compact))
	btn.add_theme_stylebox_override("disabled", _make_underline_tab_style(active, false, compact))
	if btn.has_meta("_tab_top_hi"):
		var top_hi: Control = btn.get_meta("_tab_top_hi")
		if top_hi != null:
			top_hi.visible = active

## Style C Bold Graphic Game Logo Block (Heavy comic-outlined main title + Crimson-Gold Ribbon Plaque)
static func make_editorial_title(title_zh := "", subtitle_en := "", compact := false) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 4 if compact else 6)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.set_meta("_compact", compact)
	v.set_meta("_custom_title", title_zh)
	v.set_meta("_custom_subtitle", subtitle_en)

	var zh := Label.new()
	zh.mouse_filter = Control.MOUSE_FILTER_IGNORE
	zh.add_theme_color_override("font_color", Color(0.988, 0.878, 0.545)) # #FCE08B
	zh.add_theme_color_override("font_outline_color", Color(0.078, 0.043, 0.027, 1.0)) # #140B07
	zh.add_theme_constant_override("outline_size", 5)
	zh.add_theme_color_override("font_shadow_color", Color(0.045, 0.020, 0.015, 0.96))
	zh.add_theme_constant_override("shadow_offset_x", 2)
	zh.add_theme_constant_override("shadow_offset_y", 4)
	v.add_child(zh)
	v.set_meta("_title_main_lbl", zh)

	# Crimson-burgundy poker ribbon plaque flanking bold Cinzel subtitle with mini gold suit pips
	var ribbon := PanelContainer.new()
	ribbon.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	ribbon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var rsb := StyleBoxFlat.new()
	rsb.bg_color = Color(0.541, 0.110, 0.141, 0.98) # #8A1C24
	rsb.border_color = Color(0.922, 0.749, 0.345, 1.0) # #EBBF58
	rsb.border_width_left = 2
	rsb.border_width_right = 2
	rsb.border_width_top = 2
	rsb.border_width_bottom = 3
	rsb.set_corner_radius_all(4)
	rsb.shadow_color = Color(0.04, 0.015, 0.018, 0.88)
	rsb.shadow_size = 5
	rsb.shadow_offset = Vector2(0, 3)
	rsb.content_margin_left = 10.0 if compact else 14.0
	rsb.content_margin_right = 10.0 if compact else 14.0
	rsb.content_margin_top = 3.0 if compact else 4.0
	rsb.content_margin_bottom = 3.0 if compact else 4.0
	ribbon.add_theme_stylebox_override("panel", rsb)
	v.add_child(ribbon)

	var r_row := HBoxContainer.new()
	r_row.alignment = BoxContainer.ALIGNMENT_CENTER
	r_row.add_theme_constant_override("separation", 8 if compact else 10)
	r_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ribbon.add_child(r_row)

	var pip_sz := Vector2(10, 10) if compact else Vector2(12, 12)
	r_row.add_child(_MiniSuitPip.new("spade", pip_sz, Color(0.945, 0.785, 0.390)))

	var en := Label.new()
	en.mouse_filter = Control.MOUSE_FILTER_IGNORE
	en.add_theme_font_override("font", _display_tracked_font())
	en.add_theme_font_size_override("font_size", 12 if compact else 14)
	en.add_theme_color_override("font_color", Color(1.0, 0.957, 0.863)) # #FFF4DC
	en.add_theme_color_override("font_outline_color", Color(0.10, 0.03, 0.03, 0.95))
	en.add_theme_constant_override("outline_size", 1)
	en.add_theme_color_override("font_shadow_color", Color(0.06, 0.02, 0.02, 0.88))
	en.add_theme_constant_override("shadow_offset_x", 0)
	en.add_theme_constant_override("shadow_offset_y", 1)
	r_row.add_child(en)
	v.set_meta("_title_sub_lbl", en)

	r_row.add_child(_MiniSuitPip.new("diamond", pip_sz, Color(0.945, 0.785, 0.390)))
	refresh_editorial_title(v)
	return v

static func refresh_editorial_title(v: VBoxContainer) -> void:
	if v == null or not v.has_meta("_title_main_lbl"):
		return
	var compact: bool = bool(v.get_meta("_compact", false))
	var main_lbl: Label = v.get_meta("_title_main_lbl")
	var sub_lbl: Label = v.get_meta("_title_sub_lbl")
	var is_en_mode := L10n.is_en()
	if main_lbl != null:
		main_lbl.text = L10n.t("brand.title_main")
		main_lbl.add_theme_font_override("font", display_num() if is_en_mode else zh_black())
		main_lbl.add_theme_font_size_override("font_size", (34 if compact else 42) if is_en_mode else (38 if compact else 46))
	if sub_lbl != null:
		sub_lbl.text = L10n.t("brand.title_sub")

## Chunky comic-outlined game badge pill for rule stats, presets, and tags
static func make_gold_pill_badge(text: String, accent: Color = BRASS_GOLD, use_num_font := false) -> PanelContainer:
	var pill := PanelContainer.new()
	pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(
		lerpf(0.105, accent.r, 0.24),
		lerpf(0.075, accent.g, 0.20),
		lerpf(0.085, accent.b, 0.18),
		0.96
	)
	sb.border_color = Color(
		lerpf(accent.r, BRASS_HOT.r, 0.18),
		lerpf(accent.g, BRASS_HOT.g, 0.18),
		lerpf(accent.b, BRASS_HOT.b, 0.18),
		0.94
	)
	sb.border_width_left = 2
	sb.border_width_right = 2
	sb.border_width_top = 1
	sb.border_width_bottom = 3
	sb.set_corner_radius_all(5)
	sb.shadow_color = Color(0.04, 0.02, 0.025, 0.72)
	sb.shadow_size = 4
	sb.shadow_offset = Vector2(0, 2)
	sb.content_margin_left = 9.0
	sb.content_margin_right = 9.0
	sb.content_margin_top = 3.0
	sb.content_margin_bottom = 3.0
	pill.add_theme_stylebox_override("panel", sb)

	var lbl := make_label(text, 12, Color(1.0, 0.955, 0.855), use_num_font, true)
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	pill.add_child(lbl)
	pill.set_meta("_badge_lbl", lbl)
	return pill

## Framed character portrait card mounting res://assets/characters/<char_id>.jpg
static func make_portrait_frame(char_id: String, size := Vector2(64, 68), selected := false) -> Control:
	var frame := PanelContainer.new()
	frame.custom_minimum_size = size
	frame.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.add_theme_stylebox_override("panel", _make_portrait_frame_style(selected))

	var tex_rect := TextureRect.new()
	tex_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tex_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	tex_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tex_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var cid: String = char_id if not char_id.is_empty() else "deadpan-shiba"
	var portrait_path := "res://assets/characters/%s.jpg" % cid
	var tex := load_tex(portrait_path)
	if tex == null:
		tex = load_tex("res://assets/characters/deadpan-shiba.jpg")
	tex_rect.texture = tex
	frame.add_child(tex_rect)

	frame.set_meta("_portrait_tex", tex_rect)
	frame.set_meta("_char_id", cid)
	return frame

static func _make_portrait_frame_style(selected := false) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = COMIC_INK
	sb.border_color = Color(0.961, 0.808, 0.455, 1.0) if selected else Color(0.06, 0.04, 0.045, 1.0)
	sb.border_width_left = 3 if selected else 2
	sb.border_width_right = 3 if selected else 2
	sb.border_width_top = 3 if selected else 2
	sb.border_width_bottom = 4 if selected else 3
	sb.set_corner_radius_all(6)
	sb.set_content_margin_all(2.0)
	if selected:
		sb.shadow_color = Color(BRASS_GOLD.r * 0.65, BRASS_GOLD.g * 0.46, BRASS_GOLD.b * 0.16, 0.72)
		sb.shadow_size = 9
		sb.shadow_offset = Vector2(0, 3)
	else:
		sb.shadow_color = Color(COMIC_INK.r, COMIC_INK.g, COMIC_INK.b, 0.75)
		sb.shadow_size = 5
		sb.shadow_offset = Vector2(0, 2)
	return sb

static func update_portrait_frame(frame: Control, char_id: String, selected := false) -> void:
	if frame == null:
		return
	if frame is PanelContainer:
		(frame as PanelContainer).add_theme_stylebox_override("panel", _make_portrait_frame_style(selected))
	if frame.has_meta("_portrait_tex"):
		var tex_rect: TextureRect = frame.get_meta("_portrait_tex")
		if tex_rect != null:
			var cid: String = char_id if not char_id.is_empty() else "deadpan-shiba"
			var tex := load_tex("res://assets/characters/%s.jpg" % cid)
			if tex == null:
				tex = load_tex("res://assets/characters/deadpan-shiba.jpg")
			tex_rect.texture = tex
			frame.set_meta("_char_id", cid)

## Formats a 6-character room code cleanly for Cinzel display ("A7K9P2" -> "A7K-9P2")
static func format_room_code(code: String) -> String:
	var cleaned := code.strip_edges().to_upper().replace("-", "").replace(" ", "")
	if cleaned.length() == 6:
		return cleaned.substr(0, 3) + "-" + cleaned.substr(3, 3)
	return cleaned

## Style C recessed dark-charcoal input slot with thick 2px comic-ink border / glowing gold focus
static func make_input_style(focused := false) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.11, 0.085, 0.095, 0.96)
	sb.border_color = Color(0.949, 0.773, 0.357, 1.0) if focused else Color(0.05, 0.03, 0.035, 1.0) # #F2C55B focus
	sb.set_border_width_all(2)
	sb.border_width_top = 3 if not focused else 2
	sb.set_corner_radius_all(6)
	if focused:
		sb.shadow_color = Color(0.95, 0.76, 0.32, 0.34)
		sb.shadow_size = 7
		sb.shadow_offset = Vector2(0, 0)
	sb.content_margin_left = 13.0
	sb.content_margin_right = 13.0
	sb.content_margin_top = 7.0
	sb.content_margin_bottom = 7.0
	return sb

static func make_input_field(placeholder: String, min_size := Vector2(200, 38), use_num_font := false, secret := false) -> LineEdit:
	var le := LineEdit.new()
	le.placeholder_text = placeholder
	le.custom_minimum_size = min_size
	le.secret = secret
	le.focus_mode = Control.FOCUS_ALL
	le.add_theme_font_override("font", display_num() if use_num_font else zh_regular())
	le.add_theme_font_size_override("font_size", 15 if use_num_font else 14)
	le.add_theme_color_override("font_color", Color(0.97, 0.94, 0.88))
	le.add_theme_color_override("font_placeholder_color", Color(ASH_MUTED.r, ASH_MUTED.g, ASH_MUTED.b, 0.58))
	le.add_theme_color_override("caret_color", BRASS_HOT)
	le.add_theme_color_override("selection_color", Color(BRASS_GOLD.r, BRASS_GOLD.g, BRASS_GOLD.b, 0.36))
	le.add_theme_stylebox_override("normal", make_input_style(false))
	le.add_theme_stylebox_override("focus", make_input_style(true))
	le.add_theme_stylebox_override("read_only", make_input_style(false))
	return le

static func make_keycap_row(key_txt: String, action_txt: String, accent: Color = BRASS_GOLD, highlight := false, compact := false) -> Dictionary:
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_END
	row.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_theme_constant_override("separation", 8 if compact else 11)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var act_size := 13 if compact else (17 if highlight else 16)
	var act_col := BRASS_HOT if (highlight and accent == BRASS_GOLD) else (accent if highlight else PARCHMENT)
	var act_lbl := make_label(action_txt, act_size, act_col, false, true)
	act_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(act_lbl)

	var cap := PanelContainer.new()
	cap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cap.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	cap.add_theme_stylebox_override("panel", make_keycap_style(accent, highlight))
	cap.custom_minimum_size = Vector2(34, 25) if compact else (Vector2(50, 34) if highlight else Vector2(46, 31))
	var key_lbl := make_label(key_txt, 11 if compact else (14 if highlight else 13), BRASS_HOT if highlight else PARCHMENT, true, true)
	key_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	key_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	cap.add_child(key_lbl)
	row.add_child(cap)

	return {
		"row": row,
		"cap": cap,
		"key_lbl": key_lbl,
		"action_lbl": act_lbl,
		"accent": accent,
		"highlight": highlight,
	}

static func format_dollars(amount: int) -> String:
	var neg := amount < 0
	var s := str(absi(amount))
	var out := ""
	var count := 0
	for i in range(s.length() - 1, -1, -1):
		if count > 0 and count % 3 == 0:
			out = "," + out
		out = s[i] + out
		count += 1
	return ("-$" if neg else "$") + out

# --- Reusable Juice & Motion Choreography (Kill-Before-Create) ---

static func animate_overlay(root_node: Control, show: bool, slide_node: Control = null, slide_px := 14.0) -> Tween:
	if root_node.has_meta("_ui_tween"):
		var prev: Tween = root_node.get_meta("_ui_tween")
		if prev != null and prev.is_valid():
			prev.kill()

	# Never overwrite position:y on a direct child of a Container or bottom-anchored auto-grow docks!
	var in_container := slide_node != null and slide_node.get_parent() is Container
	var is_bottom_anchored := slide_node != null and slide_node.anchor_bottom >= 0.99 and slide_node.anchor_top >= 0.99
	var target: Control = slide_node if slide_node != null else root_node
	var base_y := 0.0
	if not in_container and not is_bottom_anchored:
		base_y = target.get_meta("_base_y") if target.has_meta("_base_y") else target.position.y
		target.set_meta("_base_y", base_y)

	var tw := root_node.create_tween().set_parallel(true)
	root_node.set_meta("_ui_tween", tw)
	if show:
		root_node.visible = true
		root_node.modulate.a = 0.0
		if in_container:
			target.pivot_offset = target.size * 0.5
			target.scale = Vector2(0.96, 0.96)
			tw.tween_property(target, "scale", Vector2.ONE, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		elif is_bottom_anchored:
			target.pivot_offset = Vector2(target.size.x * 0.5, target.size.y)
			target.scale = Vector2(0.97, 0.97)
			tw.tween_property(target, "scale", Vector2.ONE, 0.20).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		elif slide_node != null:
			target.position.y = base_y + slide_px
			tw.tween_property(target, "position:y", base_y, 0.22).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		tw.tween_property(root_node, "modulate:a", 1.0, 0.20).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	else:
		tw.tween_property(root_node, "modulate:a", 0.0, 0.14).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
		if in_container or is_bottom_anchored:
			target.pivot_offset = target.size * 0.5
			tw.tween_property(target, "scale", Vector2(0.97, 0.97), 0.14).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
		elif slide_node != null:
			tw.tween_property(target, "position:y", base_y + slide_px * 0.6, 0.14).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
		tw.chain().tween_callback(func() -> void:
			root_node.visible = false
			if in_container or is_bottom_anchored:
				target.scale = Vector2.ONE
			elif slide_node != null:
				target.position.y = base_y
		)
	return tw

static func pop_control(node: Control, peak := 1.14, dur := 0.12) -> void:
	if node == null or not node.is_inside_tree():
		return
	node.pivot_offset = node.size * 0.5
	if node.has_meta("_pop_tween"):
		var prev: Tween = node.get_meta("_pop_tween")
		if prev != null and prev.is_valid():
			prev.kill()
	var tw := node.create_tween()
	node.set_meta("_pop_tween", tw)
	tw.tween_property(node, "scale", Vector2.ONE * peak, dur * 0.45).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(node, "scale", Vector2.ONE, dur * 0.55).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)

static func press_keycap(cap: Control, accent: Color = BRASS_GOLD) -> void:
	if cap == null or not cap.is_inside_tree():
		return
	if cap.has_meta("_cap_tween"):
		var prev: Tween = cap.get_meta("_cap_tween")
		if prev != null and prev.is_valid():
			prev.kill()
	var base_y: float = cap.get_meta("_cap_base_y") if cap.has_meta("_cap_base_y") else cap.position.y
	cap.set_meta("_cap_base_y", base_y)
	var tw := cap.create_tween()
	cap.set_meta("_cap_tween", tw)
	cap.modulate = Color(1.38, 1.26, 1.06, 1.0)
	if cap is PanelContainer:
		(cap as PanelContainer).add_theme_stylebox_override("panel", make_keycap_style(BRASS_HOT, true))
	tw.tween_property(cap, "position:y", base_y + 2.0, 0.05).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(cap, "position:y", base_y, 0.10).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(cap, "modulate", Color.WHITE, 0.14)
	tw.tween_callback(func() -> void:
		if is_instance_valid(cap) and cap is PanelContainer:
			var hi: bool = cap.get_meta("_cap_highlight") if cap.has_meta("_cap_highlight") else false
			(cap as PanelContainer).add_theme_stylebox_override("panel", make_keycap_style(accent, hi))
	)
