class_name UiAssets
extends RefCounted

## Loads bundled vintage serif game fonts and converts painted black-background
## UI plates (button plaques, ledger frames, hanging signboard) into crisp
## alpha-cutout textures (edge flood-fill preserves dark wood interiors!).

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

## Flood-fills exterior black pixels from the 4 borders into transparent alpha
## and tightly crops the ornate brass/wood plate without touching dark interiors.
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

	# Seed BFS from all 4 outer edges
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
			# Soft anti-aliased edge feathering
			var a := clampf((lum - threshold) / threshold, 0.0, 1.0)
			img.set_pixel(px, py, Color(c.r, c.g, c.b, a))

	# Tightly crop to non-transparent bounding box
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
		var rect := Rect2i(min_x, min_y, max_x - min_x + 1, max_y - min_y + 1)
		img = img.get_region(rect)

	var out := ImageTexture.create_from_image(img)
	_tex_cache[res_path] = out
	return out

static func make_brass_button_style(tint: Color = Color(1, 1, 1), pad_h := 28.0, pad_v := 14.0) -> StyleBoxTexture:
	var sb := StyleBoxTexture.new()
	sb.texture = load_cutout_texture("res://assets/ui/button-brass-raw.jpg", 0.07)
	sb.texture_margin_left = 26.0
	sb.texture_margin_right = 26.0
	sb.texture_margin_top = 14.0
	sb.texture_margin_bottom = 14.0
	sb.content_margin_left = pad_h
	sb.content_margin_right = pad_h
	sb.content_margin_top = pad_v
	sb.content_margin_bottom = pad_v
	sb.modulate_color = tint
	return sb

static func make_ledger_panel_style() -> StyleBoxTexture:
	var sb := StyleBoxTexture.new()
	sb.texture = load_cutout_texture("res://assets/ui/panel-ledger-raw.jpg", 0.07)
	sb.texture_margin_left = 54.0
	sb.texture_margin_right = 54.0
	sb.texture_margin_top = 46.0
	sb.texture_margin_bottom = 46.0
	sb.content_margin_left = 52.0
	sb.content_margin_right = 52.0
	sb.content_margin_top = 44.0
	sb.content_margin_bottom = 44.0
	return sb
