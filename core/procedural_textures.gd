class_name ProceduralTextures
extends RefCounted

## Generates and caches all procedural PBR textures once at startup via Image / ImageTexture.
## Lean mobile resolutions (256-512) keep VRAM friendly for Godot 4.8 Mobile texture streaming.

static var _initialized: bool = false
static var _cache: Dictionary = {}


static func ensure_initialized() -> void:
	if _initialized:
		return
	_initialized = true
	_build_asphalt_textures()
	_build_sand_textures()
	_build_wood_pier_textures()
	_build_stucco_textures()
	_build_skyscraper_textures()
	_build_neon_sign_textures()
	_build_stunt_concrete_textures()


static func get_texture(key: String) -> ImageTexture:
	ensure_initialized()
	if _cache.has(key):
		return _cache[key] as ImageTexture
	return null


static func clear_cache() -> void:
	_cache.clear()
	_initialized = false


static func _make_tex(img: Image) -> ImageTexture:
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


static func _hash2(x: int, y: int, seed_val: int) -> float:
	var n: int = (x * 374761393 + y * 668265263 + seed_val * 1442695041) & 0x7fffffff
	n = (n ^ (n >> 13)) * 1274126177
	n = n & 0x7fffffff
	return float(n % 10000) / 10000.0


static func _smooth_noise(u: float, v: float, freq: float, seed_val: int) -> float:
	var x: float = u * freq
	var y: float = v * freq
	var ix: int = int(floorf(x))
	var iy: int = int(floorf(y))
	var fx: float = x - float(ix)
	var fy: float = y - float(iy)
	var sx: float = fx * fx * (3.0 - 2.0 * fx)
	var sy: float = fy * fy * (3.0 - 2.0 * fy)
	var f_int: int = maxi(1, int(freq))
	var x0: int = ix % f_int
	var x1: int = (ix + 1) % f_int
	var y0: int = iy % f_int
	var y1: int = (iy + 1) % f_int
	if x0 < 0:
		x0 += f_int
	if y0 < 0:
		y0 += f_int
	var a: float = _hash2(x0, y0, seed_val)
	var b: float = _hash2(x1, y0, seed_val)
	var c: float = _hash2(x0, y1, seed_val)
	var d: float = _hash2(x1, y1, seed_val)
	return lerpf(lerpf(a, b, sx), lerpf(c, d, sx), sy)


static func _fbm(u: float, v: float, seed_val: int) -> float:
	var total: float = 0.0
	total += _smooth_noise(u, v, 6.0, seed_val) * 0.5
	total += _smooth_noise(u, v, 12.0, seed_val + 7) * 0.25
	total += _smooth_noise(u, v, 24.0, seed_val + 19) * 0.15
	total += _smooth_noise(u, v, 48.0, seed_val + 31) * 0.10
	return total


static func _build_asphalt_textures() -> void:
	var size: int = 256
	var albedo: Image = Image.create(size, size, false, Image.FORMAT_RGBA8)
	var rough: Image = Image.create(size, size, false, Image.FORMAT_L8)
	var height_buf: PackedFloat32Array = PackedFloat32Array()
	height_buf.resize(size * size)

	for y: int in range(size):
		var v: float = float(y) / float(size)
		for x: int in range(size):
			var u: float = float(x) / float(size)
			var grit: float = _hash2(x, y, 101) * 0.06
			var wear: float = _fbm(u, v, 11)
			var base: float = 0.13 + (wear - 0.5) * 0.06 + grit

			# Subtle tar cracks
			var crack_n: float = absf(_fbm(u * 1.5, v * 1.5, 42) - 0.5)
			var is_crack: bool = crack_n < 0.008 and wear > 0.42
			if is_crack:
				base *= 0.48

			# Puddle mask (smooth areas collect rain water)
			var puddle: float = clampf((wear - 0.50) * 5.0, 0.0, 1.0)
			var rough_val: float = lerpf(0.84, 0.16, puddle)
			if is_crack:
				rough_val = 0.92

			var col: Color = Color(base, base * 0.99, base * 1.05, 1.0)

			# Crisp edge lines & dashed amber center divider along U axis
			var edge_white: bool = (u > 0.045 and u < 0.075) or (u > 0.925 and u < 0.955)
			var center_dash: bool = absf(u - 0.5) < 0.014 and (v < 0.36 or (v > 0.52 and v < 0.88))
			if edge_white:
				col = Color(0.86, 0.86, 0.88, 1.0).lerp(col, 0.12 * (1.0 - wear))
				rough_val = minf(rough_val, 0.58)
			elif center_dash:
				col = Color(0.95, 0.68, 0.18, 1.0).lerp(col, 0.10 * (1.0 - wear))
				rough_val = minf(rough_val, 0.55)

			albedo.set_pixel(x, y, col)
			rough.set_pixel(x, y, Color(rough_val, rough_val, rough_val, 1.0))
			height_buf[y * size + x] = (0.42 if is_crack else (0.5 + grit * 0.45 + wear * 0.04))

	var normal: Image = _normal_from_heights(height_buf, size, 0.55)
	_cache["asphalt_albedo"] = _make_tex(albedo)
	_cache["asphalt_rough"] = _make_tex(rough)
	_cache["asphalt_normal"] = _make_tex(normal)


static func _build_sand_textures() -> void:
	var size: int = 256
	var albedo: Image = Image.create(size, size, false, Image.FORMAT_RGBA8)
	var rough: Image = Image.create(size, size, false, Image.FORMAT_L8)
	for y: int in range(size):
		var v: float = float(y) / float(size)
		for x: int in range(size):
			var u: float = float(x) / float(size)
			var ripple: float = sin((u * 12.0 + _smooth_noise(u, v, 4.0, 55) * 1.4) * TAU) * 0.035
			var n: float = _fbm(u, v, 77)
			var grain: float = (_hash2(x, y, 203) - 0.5) * 0.05
			var lum: float = clampf(0.82 + ripple + (n - 0.5) * 0.08 + grain, 0.65, 0.96)
			albedo.set_pixel(x, y, Color(lum, lum * 0.84, lum * 0.58, 1.0))
			var rv: float = clampf(0.88 - grain * 0.8, 0.72, 0.98)
			rough.set_pixel(x, y, Color(rv, rv, rv, 1.0))
	_cache["sand_albedo"] = _make_tex(albedo)
	_cache["sand_rough"] = _make_tex(rough)


static func _build_wood_pier_textures() -> void:
	var size: int = 256
	var albedo: Image = Image.create(size, size, false, Image.FORMAT_RGBA8)
	var rough: Image = Image.create(size, size, false, Image.FORMAT_L8)
	var plank_count: int = 8
	for y: int in range(size):
		var v: float = float(y) / float(size)
		var plank_id: int = int(v * float(plank_count))
		var plank_f: float = fractf(v * float(plank_count))
		var seam: bool = plank_f < 0.06 or plank_f > 0.94
		var tone: float = 0.86 + (_hash2(plank_id, 3, 91) - 0.5) * 0.18
		for x: int in range(size):
			var u: float = float(x) / float(size)
			var grain: float = sin((v * 52.0 + _smooth_noise(u, v, 8.0, 12 + plank_id) * 2.2) * TAU) * 0.045
			var wear: float = (_fbm(u, v, 31) - 0.5) * 0.08
			var r: float = (0.44 + grain + wear) * tone
			var g: float = (0.31 + grain * 0.7 + wear * 0.8) * tone
			var b: float = (0.21 + grain * 0.5 + wear * 0.6) * tone
			var rv: float = 0.82
			if seam:
				r *= 0.25
				g *= 0.25
				b *= 0.25
				rv = 0.96
			# Occasional nail dots near edges
			var near_nail: bool = (absf(u - 0.08) < 0.015 or absf(u - 0.92) < 0.015) and (absf(plank_f - 0.26) < 0.05 or absf(plank_f - 0.74) < 0.05)
			if near_nail and not seam:
				r *= 0.35
				g *= 0.35
				b *= 0.35
				rv = 0.55
			albedo.set_pixel(x, y, Color(clampf(r, 0.0, 1.0), clampf(g, 0.0, 1.0), clampf(b, 0.0, 1.0), 1.0))
			rough.set_pixel(x, y, Color(rv, rv, rv, 1.0))
	_cache["wood_albedo"] = _make_tex(albedo)
	_cache["wood_rough"] = _make_tex(rough)


static func _build_stucco_textures() -> void:
	var size: int = 128
	var palettes: Dictionary = {
		"stucco_coral": Color(0.96, 0.62, 0.58),
		"stucco_mint": Color(0.56, 0.88, 0.80),
		"stucco_cream": Color(0.96, 0.90, 0.80),
		"stucco_blush": Color(0.95, 0.68, 0.80),
		"stucco_sky": Color(0.60, 0.80, 0.94),
	}
	for key: String in palettes.keys():
		var base_col: Color = palettes[key]
		var img: Image = Image.create(size, size, false, Image.FORMAT_RGBA8)
		for y: int in range(size):
			var v: float = float(y) / float(size)
			for x: int in range(size):
				var u: float = float(x) / float(size)
				var n: float = (_fbm(u, v, key.length() * 17) - 0.5) * 0.08
				var speck: float = (_hash2(x, y, 405) - 0.5) * 0.03
				var band: float = 0.04 if (v < 0.06 or v > 0.94) else 0.0
				var c: Color = Color(
					clampf(base_col.r + n + speck + band, 0.0, 1.0),
					clampf(base_col.g + n + speck + band, 0.0, 1.0),
					clampf(base_col.b + n + speck + band, 0.0, 1.0),
					1.0
				)
				img.set_pixel(x, y, c)
		_cache[key] = _make_tex(img)


static func _build_skyscraper_textures() -> void:
	var size: int = 256
	var albedo: Image = Image.create(size, size, false, Image.FORMAT_RGBA8)
	var emit: Image = Image.create(size, size, false, Image.FORMAT_RGBA8)
	var cols: int = 8
	var rows: int = 16
	for y: int in range(size):
		var v: float = float(y) / float(size)
		var ry: int = int(v * float(rows))
		var rf: float = fractf(v * float(rows))
		for x: int in range(size):
			var u: float = float(x) / float(size)
			var cx: int = int(u * float(cols))
			var cf: float = fractf(u * float(cols))
			var is_frame: bool = cf < 0.14 or cf > 0.86 or rf < 0.22 or rf > 0.88
			if is_frame:
				albedo.set_pixel(x, y, Color(0.08, 0.10, 0.15, 1.0))
				emit.set_pixel(x, y, Color(0.0, 0.0, 0.0, 1.0))
			else:
				var rnd: float = _hash2(cx, ry, 712)
				if rnd > 0.62:
					# Warm lit office / sunset penthouse / cyan tech floor
					var tint: Color = Color(1.0, 0.84, 0.56)
					if rnd > 0.88:
						tint = Color(0.35, 0.92, 1.0)
					elif rnd > 0.80:
						tint = Color(1.0, 0.45, 0.82)
					albedo.set_pixel(x, y, tint.darkened(0.18))
					emit.set_pixel(x, y, tint * (0.65 + (rnd - 0.62) * 0.9))
				else:
					albedo.set_pixel(x, y, Color(0.12, 0.18, 0.28, 1.0))
					emit.set_pixel(x, y, Color(0.01, 0.02, 0.04, 1.0))
	_cache["skyscraper_albedo"] = _make_tex(albedo)
	_cache["skyscraper_emission"] = _make_tex(emit)


static func _build_neon_sign_textures() -> void:
	var w: int = 256
	var h: int = 64
	var specs: Array = [
		["neon_magenta", Color(1.0, 0.16, 0.66), Color(0.18, 0.94, 1.0)],
		["neon_cyan", Color(0.12, 0.95, 1.0), Color(1.0, 0.24, 0.72)],
		["neon_sunset", Color(1.0, 0.52, 0.16), Color(1.0, 0.20, 0.58)],
	]
	for spec_var: Variant in specs:
		var spec: Array = spec_var as Array
		var key: String = spec[0] as String
		var primary: Color = spec[1] as Color
		var secondary: Color = spec[2] as Color
		var img: Image = Image.create(w, h, false, Image.FORMAT_RGBA8)
		for y: int in range(h):
			var v: float = float(y) / float(h)
			for x: int in range(w):
				var u: float = float(x) / float(w)
				var border: bool = u < 0.03 or u > 0.97 or v < 0.10 or v > 0.90
				var inner_bar: bool = (absf(v - 0.5) < 0.10 and u > 0.10 and u < 0.90)
				var dash_wave: bool = (absf(v - 0.26) < 0.05 or absf(v - 0.74) < 0.05) and int(u * 14.0) % 2 == 0 and u > 0.08 and u < 0.92
				if border:
					img.set_pixel(x, y, secondary)
				elif inner_bar:
					img.set_pixel(x, y, primary)
				elif dash_wave:
					img.set_pixel(x, y, primary.lerp(Color.WHITE, 0.35))
				else:
					img.set_pixel(x, y, Color(0.06, 0.03, 0.10, 1.0))
		_cache[key] = _make_tex(img)


static func _build_stunt_concrete_textures() -> void:
	var size: int = 256
	var albedo: Image = Image.create(size, size, false, Image.FORMAT_RGBA8)
	for y: int in range(size):
		var v: float = float(y) / float(size)
		for x: int in range(size):
			var u: float = float(x) / float(size)
			var n: float = _fbm(u, v, 513)
			var base: float = 0.36 + (n - 0.5) * 0.10
			var grid: bool = fractf(u * 4.0) < 0.03 or fractf(v * 4.0) < 0.03
			if grid:
				base *= 0.72
			albedo.set_pixel(x, y, Color(base, base * 0.98, base * 0.96, 1.0))
	_cache["concrete_albedo"] = _make_tex(albedo)


static func _normal_from_heights(heights: PackedFloat32Array, size: int, strength: float) -> Image:
	var img: Image = Image.create(size, size, false, Image.FORMAT_RGBA8)
	for y: int in range(size):
		var ym: int = (y - 1 + size) % size
		var yp: int = (y + 1) % size
		for x: int in range(size):
			var xm: int = (x - 1 + size) % size
			var xp: int = (x + 1) % size
			var hl: float = heights[y * size + xm]
			var hr: float = heights[y * size + xp]
			var hd: float = heights[ym * size + x]
			var hu: float = heights[yp * size + x]
			var nx: float = (hl - hr) * strength
			var ny: float = (hd - hu) * strength
			var n: Vector3 = Vector3(nx, ny, 1.0).normalized()
			img.set_pixel(x, y, Color(n.x * 0.5 + 0.5, n.y * 0.5 + 0.5, n.z * 0.5 + 0.5, 1.0))
	return img


static func fractf(v: float) -> float:
	return v - floorf(v)
