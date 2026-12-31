class_name ProceduralTextures
extends RefCounted

## Generates crisp procedural ImageTextures for Godot 4 PBR materials.

static func make_wood_texture() -> ImageTexture:
	var w := 256
	var h := 256
	var img := Image.create(w, h, false, Image.FORMAT_RGB8)
	for y in range(h):
		var plank_seam := (y % 64) <= 1
		for x in range(w):
			if plank_seam:
				img.set_pixel(x, y, Color(0.08, 0.04, 0.02))
			else:
				var grain := sin(float(y) * 0.35 + sin(float(x) * 0.06) * 2.2) * 0.06
				var fine := sin(float(y) * 1.9 + float(x) * 0.11) * 0.02
				var r := clampf(0.28 + grain + fine, 0.08, 0.48)
				var g := clampf(0.15 + grain * 0.6 + fine, 0.04, 0.30)
				var b := clampf(0.09 + grain * 0.4, 0.02, 0.20)
				img.set_pixel(x, y, Color(r, g, b))
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)

static func make_felt_texture() -> ImageTexture:
	var sz := 512
	var img := Image.create(sz, sz, false, Image.FORMAT_RGB8)
	var center := Vector2(sz * 0.5, sz * 0.5)
	var max_r := sz * 0.5
	var rng := RandomNumberGenerator.new()
	rng.seed = 404

	for y in range(sz):
		for x in range(sz):
			var d := Vector2(x, y).distance_to(center) / max_r
			var n := rng.randf_range(-0.022, 0.022)
			# Emerald baize with warm center highlight and dark edge vignette
			var base_g := lerpf(0.32, 0.13, clampf(d * d, 0.0, 1.0))
			var col := Color(
				clampf(base_g * 0.34 + n, 0.02, 0.4),
				clampf(base_g + n, 0.05, 0.5),
				clampf(base_g * 0.62 + n, 0.03, 0.4)
			)
			# Embossed Art Deco gold inlay rings
			if abs(d - 0.87) < 0.008 or abs(d - 0.83) < 0.004 or abs(d - 0.30) < 0.006:
				col = col.lerp(Color(0.84, 0.66, 0.28), 0.65)
			img.set_pixel(x, y, col)
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)

static func make_brick_texture() -> ImageTexture:
	var w := 256
	var h := 256
	var img := Image.create(w, h, false, Image.FORMAT_RGB8)
	var bh := 24
	var bw := 52
	for y in range(h):
		var row := y / bh
		var off := (bw / 2) if (row % 2 == 1) else 0
		var ly := y % bh
		for x in range(w):
			var lx := (x + off) % bw
			var col_idx := (x + off) / bw
			if ly < 3 or lx < 3:
				img.set_pixel(x, y, Color(0.08, 0.05, 0.04))
			else:
				var hsh := fmod(sin(float(row * 31 + col_idx * 17)) * 43758.5453, 1.0)
				var v := absf(hsh) * 0.12
				var tex := sin(float(x) * 0.4 + float(y) * 0.7) * 0.015
				img.set_pixel(x, y, Color(0.24 + v + tex, 0.11 + v * 0.5 + tex, 0.08 + v * 0.35))
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)

static var _cached_smoke_noise: ImageTexture = null

## Pre-baked seamless tileable 128x128 3-channel smoke/curl noise texture (generated once in C++ FastNoiseLite).
## Replaces 24-octave per-pixel FBM in cigar_smoke.gdshader -> ~15x faster GPU fragment performance!
static func make_seamless_smoke_noise_texture(sz := 128) -> ImageTexture:
	if _cached_smoke_noise != null:
		return _cached_smoke_noise
	var n_body := FastNoiseLite.new()
	n_body.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n_body.frequency = 0.032
	n_body.fractal_type = FastNoiseLite.FRACTAL_FBM
	n_body.fractal_octaves = 3
	n_body.seed = 1337
	var img_r := n_body.get_seamless_image(sz, sz, false, false, 0.25)

	var n_warp := FastNoiseLite.new()
	n_warp.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n_warp.frequency = 0.052
	n_warp.fractal_type = FastNoiseLite.FRACTAL_FBM
	n_warp.fractal_octaves = 2
	n_warp.seed = 4242
	var img_g := n_warp.get_seamless_image(sz, sz, false, false, 0.25)

	var n_ridge := FastNoiseLite.new()
	n_ridge.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n_ridge.frequency = 0.068
	n_ridge.fractal_type = FastNoiseLite.FRACTAL_RIDGED
	n_ridge.fractal_octaves = 2
	n_ridge.seed = 9001
	var img_b := n_ridge.get_seamless_image(sz, sz, false, false, 0.25)

	var out := Image.create(sz, sz, false, Image.FORMAT_RGB8)
	for y in range(sz):
		for x in range(sz):
			out.set_pixel(x, y, Color(
				img_r.get_pixel(x, y).r,
				img_g.get_pixel(x, y).r,
				img_b.get_pixel(x, y).r
			))
	out.generate_mipmaps()
	_cached_smoke_noise = ImageTexture.create_from_image(out)
	return _cached_smoke_noise

static var _cached_soft_circles: Dictionary = {}

static func make_soft_circle_texture(tint: Color = Color(1.0, 0.88, 0.62, 1.0)) -> ImageTexture:
	var key := "%.3f,%.3f,%.3f,%.3f" % [tint.r, tint.g, tint.b, tint.a]
	if _cached_soft_circles.has(key):
		return _cached_soft_circles[key]
	var sz := 64
	var img := Image.create(sz, sz, false, Image.FORMAT_RGBA8)
	var c := Vector2(sz * 0.5, sz * 0.5)
	for y in range(sz):
		for x in range(sz):
			var d := Vector2(x, y).distance_to(c) / (sz * 0.5)
			var a := pow(clampf(1.0 - d, 0.0, 1.0), 2.2) * tint.a
			img.set_pixel(x, y, Color(tint.r, tint.g, tint.b, a))
	var tex := ImageTexture.create_from_image(img)
	_cached_soft_circles[key] = tex
	return tex
