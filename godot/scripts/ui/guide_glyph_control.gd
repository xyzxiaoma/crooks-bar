class_name GuideGlyphControl
extends Control

## Vintage brass-etched monochrome vector glyphs for the Crook's Bar Guide.
## Replaces forbidden system emojis with cohesive tavern iconography.

@export var glyph_id := "GOLD":
	set(v):
		glyph_id = v
		queue_redraw()

@export var accent_color := Color(0.878, 0.706, 0.353):
	set(v):
		accent_color = v
		queue_redraw()

func _init(p_glyph_id := "GOLD", p_accent := Color(0.878, 0.706, 0.353)) -> void:
	glyph_id = p_glyph_id
	accent_color = p_accent
	custom_minimum_size = Vector2(46, 46)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func _draw() -> void:
	var c := size * 0.5
	var r := minf(size.x, size.y) * 0.44
	var stroke := accent_color
	var hi := Color(0.988, 0.886, 0.608, 0.95)
	var dark := Color(0.055, 0.035, 0.024, 0.95)

	# Etched circular medallion backing
	draw_circle(c, r + 1.0, Color(0.08, 0.055, 0.038, 0.92))
	draw_arc(c, r, 0.0, TAU, 36, Color(stroke.r, stroke.g, stroke.b, 0.55), 1.4, true)

	match glyph_id:
		"GOLD":
			_draw_gold_coins(c, r, stroke, hi, dark)
		"BOMB":
			_draw_bomb(c, r, stroke, hi, dark)
		"SNIPE":
			_draw_snipe(c, r, stroke, hi)
		"ROBIN_HOOD":
			_draw_scales(c, r, stroke, hi)
		_:
			draw_circle(c, r * 0.4, stroke)

func _draw_gold_coins(c: Vector2, r: float, stroke: Color, hi: Color, dark: Color) -> void:
	# Stacked vintage gold coins with inner emblem
	var offsets := [Vector2(-r * 0.24, r * 0.20), Vector2(r * 0.24, r * 0.14), Vector2(0.0, -r * 0.14)]
	var cr := r * 0.36
	for idx in range(offsets.size()):
		var p: Vector2 = c + offsets[idx]
		draw_circle(p + Vector2(0, 1.5), cr, dark)
		draw_circle(p, cr, stroke if idx == 2 else Color(stroke.r * 0.78, stroke.g * 0.78, stroke.b * 0.78, 0.95))
		draw_arc(p, cr, 0.0, TAU, 24, hi, 1.3, true)
		draw_arc(p, cr * 0.62, 0.0, TAU, 20, dark, 1.1, true)
	# Center diamond gleam on top coin
	var top_p: Vector2 = c + offsets[2]
	var d := cr * 0.28
	var pts := PackedVector2Array([
		top_p + Vector2(0, -d),
		top_p + Vector2(d * 0.75, 0),
		top_p + Vector2(0, d),
		top_p + Vector2(-d * 0.75, 0),
	])
	draw_colored_polygon(pts, hi)

func _draw_bomb(c: Vector2, r: float, stroke: Color, hi: Color, dark: Color) -> void:
	# Cast-iron round bomb + brass collar + curved spark fuse
	var bc := c + Vector2(-r * 0.08, r * 0.14)
	var br := r * 0.46
	draw_circle(bc, br, Color(0.18, 0.12, 0.10, 0.98))
	draw_arc(bc, br, 0.0, TAU, 28, stroke, 2.0, true)
	# Specular crescent on bomb
	draw_arc(bc + Vector2(-br * 0.22, -br * 0.22), br * 0.38, PI * 0.95, PI * 1.55, 12, Color(hi.r, hi.g, hi.b, 0.65), 1.6, true)
	# Collar
	var collar := Rect2(bc + Vector2(br * 0.28, -br * 1.02), Vector2(br * 0.44, br * 0.28))
	draw_rect(collar, stroke, true)
	# Fuse arc
	var f0 := bc + Vector2(br * 0.50, -br * 1.02)
	var f1 := c + Vector2(r * 0.36, -r * 0.56)
	var f2 := c + Vector2(r * 0.52, -r * 0.42)
	draw_line(f0, f1, hi, 1.8, true)
	draw_line(f1, f2, hi, 1.8, true)
	# Spark star
	for a_i in range(6):
		var a := float(a_i) * PI / 3.0
		var sp := f2 + Vector2(cos(a), sin(a)) * (r * 0.22)
		draw_line(f2, sp, hi if a_i % 2 == 0 else stroke, 1.5, true)
	draw_circle(f2, r * 0.09, dark)
	draw_circle(f2, r * 0.06, hi)

func _draw_snipe(c: Vector2, r: float, stroke: Color, hi: Color) -> void:
	# Brass telescopic crosshair
	var ring_r := r * 0.56
	draw_arc(c, ring_r, 0.0, TAU, 32, stroke, 1.8, true)
	draw_arc(c, ring_r * 0.48, 0.0, TAU, 24, Color(stroke.r, stroke.g, stroke.b, 0.55), 1.1, true)
	var gap := ring_r * 0.24
	var ext := ring_r * 1.28
	draw_line(c + Vector2(0, -ext), c + Vector2(0, -gap), stroke, 1.8, true)
	draw_line(c + Vector2(0, gap), c + Vector2(0, ext), stroke, 1.8, true)
	draw_line(c + Vector2(-ext, 0), c + Vector2(-gap, 0), stroke, 1.8, true)
	draw_line(c + Vector2(gap, 0), c + Vector2(ext, 0), stroke, 1.8, true)
	draw_circle(c, r * 0.11, stroke)
	draw_circle(c, r * 0.05, hi)

func _draw_scales(c: Vector2, r: float, stroke: Color, hi: Color) -> void:
	# Vintage balanced apothecary scales
	var top := c + Vector2(0.0, -r * 0.52)
	var base := c + Vector2(0.0, r * 0.56)
	# Pillar & base
	draw_line(top, base, stroke, 2.0, true)
	draw_line(base + Vector2(-r * 0.34, 0), base + Vector2(r * 0.34, 0), stroke, 2.4, true)
	draw_circle(top, r * 0.09, hi)
	# Crossbeam
	var left_pt := top + Vector2(-r * 0.54, r * 0.12)
	var right_pt := top + Vector2(r * 0.54, r * 0.12)
	draw_line(left_pt, right_pt, stroke, 2.0, true)
	# Hanging pans
	for side_pt in [left_pt, right_pt]:
		var pan_y: float = side_pt.y + r * 0.44
		var p_l := Vector2(side_pt.x - r * 0.22, pan_y)
		var p_r := Vector2(side_pt.x + r * 0.22, pan_y)
		draw_line(side_pt, p_l, Color(hi.r, hi.g, hi.b, 0.75), 1.1, true)
		draw_line(side_pt, p_r, Color(hi.r, hi.g, hi.b, 0.75), 1.1, true)
		draw_arc(Vector2(side_pt.x, pan_y - r * 0.04), r * 0.23, 0.15, PI - 0.15, 14, stroke, 2.0, true)
