class_name UiAssets
extends RefCounted

## Liar's Bar-inspired dark-cinema Steam UI styling for Crook's Bar.
## Pure keyboard-first keycap badges, crisp high-contrast serif typography,
## and zero web-app clutter.

static var _font_cache: Font = null
static var _tex_cache: Dictionary = {}

static func get_game_font() -> Font:
	if _font_cache != null:
		return _font_cache
	var zh := load("res://assets/fonts/NotoSerifSC.ttf") as FontFile
	if zh != null:
		var fv := FontVariation.new()
		fv.base_font = zh
		fv.variation_opentype = {"wght": 700}
		fv.spacing_glyph = 1
		_font_cache = fv
		return _font_cache
	return ThemeDB.fallback_font

static func load_cutout_texture(res_path: String, threshold: float = 0.065) -> ImageTexture:
	if _tex_cache.has(res_path):
		return _tex_cache[res_path]
	var tex := load(res_path) as Texture2D
	if tex == null:
		return null
	var src := tex.get_image()
	if src == null:
		return null

	var img := src.duplicate() as Image
	if img.is_compressed():
		img.decompress()
	if img.get_width() > 720:
		var ratio := 720.0 / float(img.get_width())
		img.resize(720, int(round(float(img.get_height()) * ratio)), Image.INTERPOLATE_LANCZOS)
	img.convert(Image.FORMAT_RGBA8)

	var w := img.get_width()
	var h := img.get_height()
	var visited := PackedByteArray()
	visited.resize(w * h)
	var queue := PackedInt32Array()
	var head := 0

	for x in range(w):
		queue.append(x)
		visited[x] = 1
		var b_idx := (h - 1) * w + x
		queue.append(b_idx)
		visited[b_idx] = 1
	for y in range(1, h - 1):
		var l_idx := y * w
		queue.append(l_idx)
		visited[l_idx] = 1
		var r_idx := y * w + (w - 1)
		queue.append(r_idx)
		visited[r_idx] = 1

	while head < queue.size():
		var idx := queue[head]
		head += 1
		var px := idx % w
		var py := idx / w
		var c := img.get_pixel(px, py)
		var lum := maxf(c.r, maxf(c.g, c.b))
		if lum < threshold:
			img.set_pixel(px, py, Color(0, 0, 0, 0))
			if px > 0 and visited[idx - 1] == 0:
				visited[idx - 1] = 1
				queue.append(idx - 1)
			if px + 1 < w and visited[idx + 1] == 0:
				visited[idx + 1] = 1
				queue.append(idx + 1)
			if py > 0 and visited[idx - w] == 0:
				visited[idx - w] = 1
				queue.append(idx - w)
			if py + 1 < h and visited[idx + w] == 0:
				visited[idx + w] = 1
				queue.append(idx + w)
		elif lum < threshold * 2.0:
			var a := clampf((lum - threshold) / threshold, 0.0, 1.0)
			img.set_pixel(px, py, Color(c.r, c.g, c.b, a))

	var min_x := w
	var min_y := h
	var max_x := 0
	var max_y := 0
	for y in range(h):
		for x in range(w):
			if img.get_pixel(x, y).a > 0.08:
				if x < min_x: min_x = x
				if x > max_x: max_x = x
				if y < min_y: min_y = y
				if y > max_y: max_y = y

	if max_x > min_x and max_y > min_y:
		img = img.get_region(Rect2i(min_x, min_y, max_x - min_x + 1, max_y - min_y + 1))

	var out := ImageTexture.create_from_image(img)
	_tex_cache[res_path] = out
	return out

## Tactile engraved physical keycap badge (Liar's Bar bottom-right prompt legend)
static func make_keycap_style(accent: Color = Color(0.95, 0.88, 0.72), highlight := false) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(accent.r * 0.25 + 0.06, accent.g * 0.20 + 0.04, accent.b * 0.14 + 0.03, 0.92) if highlight else Color(0.08, 0.065, 0.055, 0.88)
	sb.border_color = Color(accent.r, accent.g, accent.b, 0.90 if highlight else 0.65)
	sb.set_border_width_all(1)
	sb.border_width_bottom = 3
	sb.set_corner_radius_all(4)
	sb.content_margin_left = 10.0
	sb.content_margin_right = 10.0
	sb.content_margin_top = 4.0
	sb.content_margin_bottom = 5.0
	return sb

static func make_cinema_btn_style(accent: Color = Color(0.88, 0.72, 0.38), hovered := false, disabled := false, pad_h := 24.0, pad_v := 10.0) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	if disabled:
		sb.bg_color = Color(0.05, 0.04, 0.035, 0.48)
		sb.border_color = Color(0.45, 0.40, 0.34, 0.25)
		sb.set_border_width_all(1)
	elif hovered:
		sb.bg_color = Color(accent.r * 0.24 + 0.06, accent.g * 0.19 + 0.04, accent.b * 0.14 + 0.03, 0.92)
		sb.border_color = Color(accent.r, accent.g, accent.b, 0.95)
		sb.set_border_width_all(1)
		sb.border_width_bottom = 2
	else:
		sb.bg_color = Color(0.05, 0.038, 0.03, 0.82)
		sb.border_color = Color(accent.r, accent.g, accent.b, 0.45)
		sb.set_border_width_all(1)
	sb.set_corner_radius_all(3)
	sb.content_margin_left = pad_h
	sb.content_margin_right = pad_h
	sb.content_margin_top = pad_v
	sb.content_margin_bottom = pad_v
	return sb

static func make_cinema_ribbon_style() -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.028, 0.020, 0.014, 0.88)
	sb.border_color = Color(0.90, 0.74, 0.40, 0.50)
	sb.border_width_top = 1
	sb.border_width_bottom = 1
	sb.content_margin_left = 44.0
	sb.content_margin_right = 44.0
	sb.content_margin_top = 20.0
	sb.content_margin_bottom = 22.0
	return sb

static func make_cinema_sheet_style() -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.038, 0.028, 0.020, 0.94)
	sb.border_color = Color(0.90, 0.74, 0.40, 0.45)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(4)
	sb.content_margin_left = 44.0
	sb.content_margin_right = 44.0
	sb.content_margin_top = 34.0
	sb.content_margin_bottom = 34.0
	return sb
