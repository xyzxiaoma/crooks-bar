class_name CrooksTheme
extends RefCounted

## Shared visual constitution, dual-font typography, 9-slice StyleBoxTexture
## builders, Art-Deco vector ornaments, unified Theme, and reusable Tween
## choreography for Crook's Bar.
## Targets Godot 4.3+ (Forward+, 1600x900 canvas_items expand).

# --- Locked Palette Tokens (Victorian Speakeasy x Noir Casino) ---
const INK_DEEP := Color(0.055, 0.035, 0.024)      # #0E0906
const WOOD_DARK := Color(0.110, 0.075, 0.051)     # #1C130D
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

static var _zh_regular: Font = null
static var _zh_bold: Font = null
static var _display_num: Font = null
static var _display_tracked: Font = null
static var _theme_cache: Theme = null
static var _tex_cache: Dictionary = {}

# --- Dual Font Pairing ---

static func zh_regular() -> Font:
	if _zh_regular == null:
		var base := load("res://assets/fonts/NotoSerifSC.ttf") as FontFile
		if base != null:
			var fv := FontVariation.new()
			fv.base_font = base
			fv.variation_opentype = {"wght": 600}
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
			fv.variation_opentype = {"wght": 700}
			fv.spacing_glyph = 1
			_zh_bold = fv
		else:
			_zh_bold = ThemeDB.fallback_font
	return _zh_bold

static func display_num() -> Font:
	if _display_num == null:
		var base := load("res://assets/fonts/Cinzel.ttf") as FontFile
		if base != null:
			var fv := FontVariation.new()
			fv.base_font = base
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
			fv.spacing_glyph = 5
			_display_tracked = fv
		else:
			_display_tracked = display_num()
	return _display_tracked

static func load_tex(path: String) -> Texture2D:
	if _tex_cache.has(path):
		return _tex_cache[path]
	if not ResourceLoader.exists(path):
		return null
	var tex := load(path) as Texture2D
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

# --- Shared Theme ---

static func get_theme() -> Theme:
	if _theme_cache != null:
		return _theme_cache
	var t := Theme.new()
	t.default_font = zh_regular()
	t.default_font_size = 16

	# Label defaults: crisp 1px dark hairline + 1-2px drop shadow (never heavy cartoon outlines)
	t.set_font("font", "Label", zh_regular())
	t.set_color("font_color", "Label", PARCHMENT)
	t.set_color("font_shadow_color", "Label", Color(INK_DEEP.r, INK_DEEP.g, INK_DEEP.b, 0.90))
	t.set_constant("shadow_offset_x", "Label", 1)
	t.set_constant("shadow_offset_y", "Label", 2)
	t.set_color("font_outline_color", "Label", Color(INK_DEEP.r, INK_DEEP.g, INK_DEEP.b, 0.78))
	t.set_constant("outline_size", "Label", 1)

	# Button defaults: sleek minimalist 1920s noir button (no chunky golden slabs)
	t.set_font("font", "Button", zh_bold())
	t.set_font_size("font_size", "Button", 17)
	t.set_color("font_color", "Button", PARCHMENT)
	t.set_color("font_hover_color", "Button", BRASS_HOT)
	t.set_color("font_focus_color", "Button", BRASS_HOT)
	t.set_color("font_pressed_color", "Button", BRASS_HOT)
	t.set_color("font_disabled_color", "Button", Color(ASH_MUTED.r, ASH_MUTED.g, ASH_MUTED.b, 0.48))
	t.set_stylebox("normal", "Button", make_noir_button_style("normal"))
	t.set_stylebox("hover", "Button", make_noir_button_style("hover"))
	t.set_stylebox("pressed", "Button", make_noir_button_style("pressed"))
	t.set_stylebox("focus", "Button", make_noir_button_style("focus"))
	t.set_stylebox("disabled", "Button", make_noir_button_style("disabled"))

	# PanelContainer default: translucent smoky noir plate with 1px hairline border
	t.set_stylebox("panel", "PanelContainer", make_noir_panel_style())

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

# --- StyleBox Factories (Modern AAA Noir Editorial — Zero Stretched Raster 9-Slice) ---

## Rich obsidian-mahogany translucent glass card with razor-thin antique brass hairline
static func make_glass_card_style(pad_h := 24.0, pad_v := 20.0, top_accent := false, bg_alpha := 0.84) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.070, 0.047, 0.033, bg_alpha)
	if top_accent:
		sb.border_width_top = 2
		sb.border_width_left = 1
		sb.border_width_right = 1
		sb.border_width_bottom = 1
		sb.border_color = Color(0.878, 0.706, 0.353, 0.68)
		sb.border_blend = true
	else:
		sb.set_border_width_all(1)
		sb.border_color = Color(0.878, 0.706, 0.353, 0.18)
	sb.set_corner_radius_all(6)
	sb.shadow_color = Color(0.025, 0.015, 0.010, 0.55)
	sb.shadow_size = 18
	sb.shadow_offset = Vector2(0, 8)
	sb.content_margin_left = pad_h
	sb.content_margin_right = pad_h
	sb.content_margin_top = pad_v
	sb.content_margin_bottom = pad_v
	return sb

static func make_brass_panel_style(pad_h := 40.0, pad_v := 32.0) -> StyleBox:
	return make_glass_card_style(pad_h, pad_v, true, 0.88)

## Clean obsidian-and-brass plaque for HUD decision dock
static func make_brass_plaque_style(accent: Color = BRASS_GOLD, pad_h := 34.0, pad_v := 14.0) -> StyleBox:
	return make_hud_stamp_style(accent, pad_h, pad_v)

## Solid burnished antique-gold StyleBoxFlat for primary hero CTAs
static func make_primary_brass_cta_style(state := "normal", pad_h := 24.0, pad_v := 9.0) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.set_corner_radius_all(5)
	sb.border_width_left = 0
	sb.border_width_right = 0
	sb.border_width_bottom = 0
	sb.border_width_top = 1
	sb.content_margin_left = pad_h
	sb.content_margin_right = pad_h
	sb.content_margin_top = pad_v
	sb.content_margin_bottom = pad_v
	match state:
		"hover", "focus":
			sb.bg_color = Color(0.93, 0.76, 0.40, 1.0)
			sb.border_color = Color(1.0, 0.96, 0.80, 0.72)
			sb.shadow_color = Color(0.84, 0.60, 0.20, 0.36)
			sb.shadow_size = 12
			sb.shadow_offset = Vector2(0, 4)
		"pressed":
			sb.bg_color = Color(0.72, 0.53, 0.20, 1.0)
			sb.border_color = Color(0.42, 0.28, 0.10, 0.35)
			sb.content_margin_top = pad_v + 1.0
			sb.content_margin_bottom = maxf(2.0, pad_v - 1.0)
			sb.shadow_color = Color(0.05, 0.03, 0.01, 0.45)
			sb.shadow_size = 4
			sb.shadow_offset = Vector2(0, 1)
		"disabled":
			sb.bg_color = Color(0.35, 0.28, 0.18, 0.48)
			sb.border_color = Color(0.65, 0.52, 0.30, 0.18)
			sb.shadow_size = 0
		_:
			sb.bg_color = Color(0.84, 0.65, 0.29, 1.0)
			sb.border_color = Color(1.0, 0.92, 0.70, 0.55)
			sb.shadow_color = Color(0.055, 0.032, 0.014, 0.52)
			sb.shadow_size = 10
			sb.shadow_offset = Vector2(0, 4)
	return sb

static func make_brass_button_style(state := "normal", _accent: Color = BRASS_GOLD, pad_h := 26.0, pad_v := 8.0) -> StyleBox:
	return make_primary_brass_cta_style(state, pad_h, pad_v)

## Clean low-noise translucent glass button style
static func make_ghost_button_style(state := "normal", accent: Color = BRASS_GOLD, pad_h := 14.0, pad_v := 6.0) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.set_corner_radius_all(5)
	sb.set_border_width_all(1)
	sb.content_margin_left = pad_h
	sb.content_margin_right = pad_h
	sb.content_margin_top = pad_v
	sb.content_margin_bottom = pad_v
	match state:
		"hover", "focus":
			sb.bg_color = Color(accent.r, accent.g, accent.b, 0.14)
			sb.border_color = Color(accent.r, accent.g, accent.b, 0.68)
		"pressed":
			sb.bg_color = Color(accent.r, accent.g, accent.b, 0.22)
			sb.border_color = Color(lerpf(accent.r, BRASS_HOT.r, 0.4), lerpf(accent.g, BRASS_HOT.g, 0.4), lerpf(accent.b, BRASS_HOT.b, 0.4), 0.85)
			sb.content_margin_top = pad_v + 1.0
			sb.content_margin_bottom = maxf(2.0, pad_v - 1.0)
		"disabled":
			sb.bg_color = Color(1.0, 0.941, 0.831, 0.02)
			sb.border_color = Color(ASH_MUTED.r, ASH_MUTED.g, ASH_MUTED.b, 0.14)
		_:
			sb.bg_color = Color(1.0, 0.941, 0.831, 0.05)
			sb.border_color = Color(accent.r, accent.g, accent.b, 0.24)
	return sb

static func _make_underline_tab_style(active: bool, hovered: bool) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(1.0, 0.941, 0.831, 0.03) if (hovered and not active) else Color(0.0, 0.0, 0.0, 0.0)
	sb.border_width_left = 0
	sb.border_width_right = 0
	sb.border_width_top = 0
	sb.border_width_bottom = 2 if active else (1 if hovered else 0)
	sb.border_color = BRASS_GOLD if active else Color(BRASS_GOLD.r, BRASS_GOLD.g, BRASS_GOLD.b, 0.34)
	sb.content_margin_left = 4.0
	sb.content_margin_right = 4.0
	sb.content_margin_top = 6.0
	sb.content_margin_bottom = 9.0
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

static func make_brass_button(text: String, font_size := 18, min_size := Vector2(190, 48), _accent: Color = BRASS_GOLD) -> Button:
	var b := make_primary_brass_cta(text, min_size)
	b.add_theme_font_size_override("font_size", font_size)
	return b

## Solid burnished antique-gold primary hero CTA with crisp deep espresso ink text
static func make_primary_brass_cta(text: String, min_size := Vector2(220, 46)) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_ALL
	b.custom_minimum_size = min_size
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.add_theme_font_override("font", zh_bold())
	b.add_theme_font_size_override("font_size", 17 if min_size.y >= 46.0 else 16)
	var ink := Color(0.08, 0.05, 0.03)
	b.add_theme_color_override("font_color", ink)
	b.add_theme_color_override("font_hover_color", ink)
	b.add_theme_color_override("font_focus_color", ink)
	b.add_theme_color_override("font_pressed_color", Color(0.06, 0.03, 0.02))
	b.add_theme_color_override("font_disabled_color", Color(ASH_MUTED.r, ASH_MUTED.g, ASH_MUTED.b, 0.55))
	b.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.0))
	b.add_theme_constant_override("shadow_offset_x", 0)
	b.add_theme_constant_override("shadow_offset_y", 0)
	b.add_theme_constant_override("outline_size", 0)
	var pad_v := 8.0 if min_size.y >= 44.0 else 5.0
	b.add_theme_stylebox_override("normal", make_primary_brass_cta_style("normal", 24.0, pad_v))
	b.add_theme_stylebox_override("hover", make_primary_brass_cta_style("hover", 24.0, pad_v))
	b.add_theme_stylebox_override("focus", make_primary_brass_cta_style("focus", 24.0, pad_v))
	b.add_theme_stylebox_override("pressed", make_primary_brass_cta_style("pressed", 24.0, pad_v))
	b.add_theme_stylebox_override("disabled", make_primary_brass_cta_style("disabled", 24.0, pad_v))
	return b

## Clean obsidian-glass ledger card (zero stretched panel-ledger.png)
static func make_ledger_panel_style(pad_x := 24.0, pad_y := 20.0) -> StyleBoxFlat:
	return make_glass_card_style(pad_x, pad_y, true, 0.86)

## Clean low-noise translucent glass button for secondary/utility actions
static func make_ghost_button(text: String, font_size := 14, min_size := Vector2(80, 34), accent: Color = BRASS_GOLD) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_ALL
	b.custom_minimum_size = min_size
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.add_theme_font_override("font", zh_regular())
	b.add_theme_font_size_override("font_size", font_size)
	b.add_theme_color_override("font_color", PARCHMENT)
	b.add_theme_color_override("font_hover_color", BRASS_HOT)
	b.add_theme_color_override("font_focus_color", BRASS_HOT)
	b.add_theme_color_override("font_pressed_color", BRASS_HOT)
	b.add_theme_color_override("font_disabled_color", Color(ASH_MUTED.r, ASH_MUTED.g, ASH_MUTED.b, 0.45))
	var pad_h := 10.0 if min_size.x <= 72.0 else 14.0
	var pad_v := 3.0 if min_size.y <= 30.0 else 6.0
	b.add_theme_stylebox_override("normal", make_ghost_button_style("normal", accent, pad_h, pad_v))
	b.add_theme_stylebox_override("hover", make_ghost_button_style("hover", accent, pad_h, pad_v))
	b.add_theme_stylebox_override("focus", make_ghost_button_style("focus", accent, pad_h, pad_v))
	b.add_theme_stylebox_override("pressed", make_ghost_button_style("pressed", accent, pad_h, pad_v))
	b.add_theme_stylebox_override("disabled", make_ghost_button_style("disabled", accent, pad_h, pad_v))
	return b

## Borderless flat editorial underline tab with crisp 2px bottom gold bar when active
static func make_underline_tab(text: String, active := false, font_size := 16) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_ALL
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.add_theme_font_size_override("font_size", font_size)
	b.add_theme_color_override("font_disabled_color", Color(ASH_MUTED.r, ASH_MUTED.g, ASH_MUTED.b, 0.42))
	set_underline_tab_active(b, active)
	return b

static func set_underline_tab_active(btn: Button, active: bool) -> void:
	if btn == null:
		return
	btn.set_meta("_underline_active", active)
	btn.add_theme_font_override("font", zh_bold() if active else zh_regular())
	btn.add_theme_color_override("font_color", BRASS_HOT if active else ASH_MUTED)
	btn.add_theme_color_override("font_hover_color", BRASS_HOT if active else PARCHMENT)
	btn.add_theme_color_override("font_focus_color", BRASS_HOT if active else PARCHMENT)
	btn.add_theme_color_override("font_pressed_color", BRASS_HOT)
	btn.add_theme_stylebox_override("normal", _make_underline_tab_style(active, false))
	btn.add_theme_stylebox_override("hover", _make_underline_tab_style(active, true))
	btn.add_theme_stylebox_override("focus", _make_underline_tab_style(active, true))
	btn.add_theme_stylebox_override("pressed", _make_underline_tab_style(true, true))
	btn.add_theme_stylebox_override("disabled", _make_underline_tab_style(active, false))

## Pure high-craft typographic title block (replaces cartoon hanging chain-sign)
static func make_editorial_title(title_zh := "奸商酒馆", subtitle_en := "CROOK'S BAR", compact := false) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 3 if compact else 5)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var zh := Label.new()
	zh.text = title_zh
	zh.mouse_filter = Control.MOUSE_FILTER_IGNORE
	zh.add_theme_font_override("font", zh_bold())
	zh.add_theme_font_size_override("font_size", 32 if compact else 38)
	zh.add_theme_color_override("font_color", Color(0.96, 0.92, 0.84))
	zh.add_theme_color_override("font_shadow_color", Color(INK_DEEP.r, INK_DEEP.g, INK_DEEP.b, 0.82))
	zh.add_theme_constant_override("shadow_offset_x", 1)
	zh.add_theme_constant_override("shadow_offset_y", 2)
	zh.add_theme_constant_override("outline_size", 0)
	v.add_child(zh)

	var en := Label.new()
	en.text = subtitle_en
	en.mouse_filter = Control.MOUSE_FILTER_IGNORE
	en.add_theme_font_override("font", _display_tracked_font())
	en.add_theme_font_size_override("font_size", 12 if compact else 13)
	en.add_theme_color_override("font_color", BRASS_GOLD)
	en.add_theme_color_override("font_shadow_color", Color(INK_DEEP.r, INK_DEEP.g, INK_DEEP.b, 0.78))
	en.add_theme_constant_override("shadow_offset_x", 1)
	en.add_theme_constant_override("shadow_offset_y", 1)
	en.add_theme_constant_override("outline_size", 0)
	v.add_child(en)

	var bar_wrap := MarginContainer.new()
	bar_wrap.add_theme_constant_override("margin_top", 5 if compact else 7)
	bar_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var bar := ColorRect.new()
	bar.custom_minimum_size = Vector2(48.0, 2.0)
	bar.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	bar.color = BRASS_GOLD
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar_wrap.add_child(bar)
	v.add_child(bar_wrap)
	return v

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
	sb.bg_color = WOOD_DARK
	sb.border_color = BRASS_HOT if selected else Color(BRASS_DIM.r, BRASS_DIM.g, BRASS_DIM.b, 0.85)
	sb.set_border_width_all(2 if selected else 1)
	sb.set_corner_radius_all(4)
	sb.set_content_margin_all(2.0)
	if selected:
		sb.shadow_color = Color(BRASS_GOLD.r * 0.55, BRASS_GOLD.g * 0.42, BRASS_GOLD.b * 0.16, 0.65)
		sb.shadow_size = 8
		sb.shadow_offset = Vector2(0, 2)
	else:
		sb.shadow_color = Color(INK_DEEP.r, INK_DEEP.g, INK_DEEP.b, 0.55)
		sb.shadow_size = 4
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

## Sleek recessed dark-obsidian input field style for Login / LobbyHub / LAN dialog
static func make_input_style(focused := false) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.038, 0.025, 0.018, 0.82)
	sb.border_color = BRASS_GOLD if focused else Color(0.878, 0.706, 0.353, 0.20)
	sb.set_border_width_all(1)
	sb.border_width_bottom = 2 if focused else 1
	sb.set_corner_radius_all(5)
	sb.content_margin_left = 13.0
	sb.content_margin_right = 13.0
	sb.content_margin_top = 7.0
	sb.content_margin_bottom = 7.0
	return sb

static func make_input_field(placeholder: String, min_size := Vector2(200, 36), use_num_font := false, secret := false) -> LineEdit:
	var le := LineEdit.new()
	le.placeholder_text = placeholder
	le.custom_minimum_size = min_size
	le.secret = secret
	le.focus_mode = Control.FOCUS_ALL
	le.add_theme_font_override("font", display_num() if use_num_font else zh_regular())
	le.add_theme_font_size_override("font_size", 15 if use_num_font else 14)
	le.add_theme_color_override("font_color", PARCHMENT)
	le.add_theme_color_override("font_placeholder_color", Color(ASH_MUTED.r, ASH_MUTED.g, ASH_MUTED.b, 0.50))
	le.add_theme_color_override("caret_color", BRASS_HOT)
	le.add_theme_color_override("selection_color", Color(BRASS_GOLD.r, BRASS_GOLD.g, BRASS_GOLD.b, 0.32))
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
