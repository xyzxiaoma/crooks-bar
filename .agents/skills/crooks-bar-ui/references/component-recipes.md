# Crook's Bar — Godot 4 UI Component & Juice Recipes

Concrete Godot 4.3 GDScript patterns aligned with `crooks-bar-ui/SKILL.md`.

---

## 1. Dual Font Loading (`NotoSerifSC` + `Cinzel`)

```gdscript
class_name CrooksFonts
extends RefCounted

static var _zh_regular: Font
static var _zh_bold: Font
static var _display_en: Font

static func zh_regular() -> Font:
	if _zh_regular == null:
		var base := load("res://assets/fonts/NotoSerifSC.ttf") as FontFile
		if base:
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
		if base:
			var fv := FontVariation.new()
			fv.base_font = base
			fv.variation_opentype = {"wght": 700}
			fv.spacing_glyph = 1
			_zh_bold = fv
		else:
			_zh_bold = ThemeDB.fallback_font
	return _zh_bold

static func display_num() -> Font:
	if _display_en == null:
		var base := load("res://assets/fonts/Cinzel.ttf") as FontFile
		if base:
			var fv := FontVariation.new()
			fv.base_font = base
			fv.spacing_glyph = 2
			_display_en = fv
		else:
			_display_en = zh_bold()
	return _display_en
```

---

## 2. Clean 9-Slice Brass `StyleBoxTexture`

Convert `panel-ledger-raw.jpg` and `button-brass-raw.jpg` offline to transparent PNGs (e.g., `panel-ledger.png`, `button-brass.png`), then configure exact 9-slice margins so carved brass corners never stretch:

```gdscript
static func make_brass_panel_style(tex: Texture2D, margin := 36.0, pad_h := 28.0, pad_v := 22.0) -> StyleBoxTexture:
	var sb := StyleBoxTexture.new()
	sb.texture = tex
	sb.texture_margin_left = margin
	sb.texture_margin_right = margin
	sb.texture_margin_top = margin
	sb.texture_margin_bottom = margin
	sb.axis_stretch_horizontal = StyleBoxTexture.AXIS_STRETCH_MODE_STRETCH
	sb.axis_stretch_vertical = StyleBoxTexture.AXIS_STRETCH_MODE_STRETCH
	sb.content_margin_left = pad_h
	sb.content_margin_right = pad_h
	sb.content_margin_top = pad_v
	sb.content_margin_bottom = pad_v
	return sb
```

---

## 3. Custom 6-Chamber Revolver Cylinder Widget (Replaces `○ ●` Text)

```gdscript
class_name RevolverCylinderControl
extends Control

@export var total_chambers := 6:
	set(v):
		total_chambers = maxi(1, v)
		queue_redraw()

@export var shots_fired := 0:
	set(v):
		shots_fired = clampi(v, 0, total_chambers)
		queue_redraw()

var _spin_angle := 0.0

func _init() -> void:
	custom_minimum_size = Vector2(56, 56)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func pulse_spin() -> void:
	var tw := create_tween()
	tw.tween_method(func(a: float):
		_spin_angle = a
		queue_redraw()
	, _spin_angle, _spin_angle + TAU / float(total_chambers), 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

func _draw() -> void:
	var center := size * 0.5
	var outer_r := minf(size.x, size.y) * 0.46
	var orbit_r := outer_r * 0.56
	var hole_r := outer_r * 0.21

	# Outer steel-brass drum
	draw_circle(center, outer_r, Color(0.11, 0.085, 0.068, 0.94))
	draw_arc(center, outer_r, 0.0, TAU, 48, Color(0.78, 0.60, 0.30, 0.85), 2.0, true)
	draw_circle(center, outer_r * 0.14, Color(0.56, 0.42, 0.21, 0.9))

	for i in range(total_chambers):
		var ang := _spin_angle - PI * 0.5 + TAU * float(i) / float(total_chambers)
		var pos := center + Vector2(cos(ang), sin(ang)) * orbit_r
		var spent := i < shots_fired
		if spent:
			# Spent empty chamber (dark hollow)
			draw_circle(pos, hole_r, Color(0.035, 0.025, 0.02, 0.95))
			draw_arc(pos, hole_r, 0.0, TAU, 20, Color(0.45, 0.38, 0.30, 0.45), 1.2, true)
		else:
			# Remaining risky chamber (warm brass rim + crimson primer hint on final 2)
			var high_risk := (total_chambers - shots_fired) <= 2
			var fill := Color(0.85, 0.24, 0.20, 0.92) if high_risk else Color(0.88, 0.71, 0.35, 0.92)
			draw_circle(pos, hole_r, fill)
			draw_circle(pos, hole_r * 0.42, Color(0.98, 0.89, 0.66, 0.9))
```

---

## 4. Reusable Juice Tweens (Safe Kill-Before-Create Pattern)

```gdscript
## Safe overlay fade + subtle vertical slide
static func animate_overlay(node: Control, show: bool, slide_px := 14.0) -> Tween:
	var prev: Tween = node.get_meta("_ui_tween", null)
	if prev and prev.is_valid():
		prev.kill()
	var base_y: float = node.get_meta("_base_y", node.position.y)
	node.set_meta("_base_y", base_y)

	var tw := node.create_tween().set_parallel(true)
	node.set_meta("_ui_tween", tw)
	if show:
		node.visible = true
		node.modulate.a = 0.0
		node.position.y = base_y + slide_px
		tw.tween_property(node, "modulate:a", 1.0, 0.20).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		tw.tween_property(node, "position:y", base_y, 0.22).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	else:
		tw.tween_property(node, "modulate:a", 0.0, 0.14).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
		tw.tween_property(node, "position:y", base_y + slide_px * 0.6, 0.14).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
		tw.chain().tween_callback(func(): node.visible = false)
	return tw

## Tactile scale pop for price adjustments & keycap presses
static func pop_control(node: Control, peak := 1.14, dur := 0.12) -> void:
	node.pivot_offset = node.size * 0.5
	var prev: Tween = node.get_meta("_pop_tween", null)
	if prev and prev.is_valid():
		prev.kill()
	var tw := node.create_tween()
	node.set_meta("_pop_tween", tw)
	tw.tween_property(node, "scale", Vector2.ONE * peak, dur * 0.45).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(node, "scale", Vector2.ONE, dur * 0.55).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
```

---

## 5. Offline Asset Cleanup Command (Replacing Runtime JPEG Cutout)

When preparing raw black-background `.jpg` UI assets (`panel-ledger-raw.jpg`, `button-brass-raw.jpg`, `logo-bilingual-sign.jpg`) into clean anti-aliased alpha `.png` textures, process them **once offline** (e.g., Python + Pillow with soft edge feathering + tight crop) and save them beside the raw files as `*.png`, then load directly with `load("res://assets/ui/panel-ledger.png")`. Never run pixel-by-pixel BFS loops in GDScript at startup.
