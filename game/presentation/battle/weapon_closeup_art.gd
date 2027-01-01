extends RefCounted
## Indexed artwork and pose strips for original weapon-tactic scenes.

const Bitmaps = preload("res://scripts/original/bitmap_data.gd")
const Surface = preload("res://scripts/original/software_surface.gd")
const ShipShadow = preload("res://presentation/ship_shadow.gd")
const STAGE_SIZE := Vector2i(1024, 768)
const DESCRIPTORS := "res://assets/original/art/weapon-closeup.json"
const GRAPHICS := "G_ZoomIn.s9"
const PALETTES := "P_ZoomIn.s9"
const SHIP_PALETTES := [71, 72, 73, 74]
const CLEAR_HIGH_BIT := 0x10000

var _bitmaps := Bitmaps.new()
var _shared_bitmaps := false
var _data: Dictionary
var _frames: Dictionary
var _palette_tables: Dictionary
var _flag_bindings: Array


class FormationSurface extends Surface:
	# Formations and dense volleys share the browser canvas.
	var canvas: JavaScriptObject
	var arrows := PackedInt32Array()

	func web_palette(sprite: Dictionary, pixels: PackedByteArray, key: int, table: PackedInt32Array) -> JavaScriptObject:
		if not sprite.has("web_indices"):
			sprite["web_indices"] = canvas.indices(Marshalls.raw_to_base64(pixels))
		var palettes: Dictionary = sprite["colors"].get_or_add("web", {})
		if not palettes.has(key):
			palettes[key] = canvas.palette(Marshalls.raw_to_base64(table.to_byte_array()))
		return palettes[key]

	func draw_layer(sprite: Dictionary, pixels: PackedByteArray, at: Vector2i, key: int, table: PackedInt32Array) -> void:
		var palette := web_palette(sprite, pixels, key, table)
		var size: Vector2i = sprite["size"]
		canvas.blit(at.x, at.y, size.x, size.y, sprite["stride"], sprite["web_indices"], palette)

	func flush_arrows() -> void:
		if not arrows.is_empty():
			canvas.drawArrows(Marshalls.raw_to_base64(arrows.to_byte_array()))
			arrows.clear()


func load_original(actors: San9MapActors = null) -> Error:
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(DESCRIPTORS))
	if not data is Dictionary or data["version"] != 1:
		return ERR_FILE_CORRUPT
	if actors != null:
		_bitmaps = actors.bitmap_data
		_shared_bitmaps = true
		_flag_bindings = actors.rules["flag_graphic_descriptor_palette_pairs"]
	else:
		var error := _bitmaps.load_bundle()
		if error != OK:
			return error
		var rules: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(San9MapActors.DEFAULT_RULES))
		_flag_bindings = rules["flag_graphic_descriptor_palette_pairs"]
	_data = data
	return OK


func pose(family: int, slot: int) -> int:
	var poses: Array = _data["troops"][family]
	return int(poses[slot]) if slot >= 0 and slot < poses.size() else -1


func cinematic(id: int) -> Dictionary:
	return _data["cinematics"][id]


func force_suffix() -> PackedByteArray:
	return String(_data["force_suffix"]).hex_decode()


func columns(record: int) -> int:
	return int(_data["images"][str(record)]["columns"])


func frame(record: int, ordinal := 0, mirrored := false) -> Dictionary:
	var key := Vector3i(record, ordinal, int(mirrored))
	if _frames.has(key):
		return _frames[key]
	var descriptor: Dictionary = _data["images"].get(str(record), {})
	if descriptor.is_empty() or ordinal < 0 or ordinal >= int(descriptor["columns"]):
		return {}
	var dynamic := descriptor.has("bank")
	var original := _bitmaps.read_indexed_image("G_DynEff.s9" if dynamic else GRAPHICS, int(descriptor.get("record", record)))
	var palette := _bitmaps.palette_quads("P_DynEff.s9" if dynamic else PALETTES, int(descriptor["palette"]))
	if original.is_empty() or palette.is_empty():
		return {}
	# The original loader swaps R/B before the DIB reader swaps them back.
	# Our surface accepts the resource's RGB order directly.
	var size := Vector2i(int(original["width"]) / int(descriptor["columns"]), int(original["height"]))
	var source: PackedByteArray = original["pixels"]
	var stride: int = original["stride"]
	var cropped: PackedByteArray
	if int(descriptor["columns"]) == 1 and not mirrored:
		cropped = source
	else:
		# Copy index bytes in native code. Treat row padding as extra columns.
		var sheet := Image.create_from_data(stride, size.y, false, Image.FORMAT_R8, source)
		var cell := sheet.get_region(Rect2i(Vector2i(ordinal * size.x, 0), size))
		if mirrored:
			cell.flip_x()
		cropped = cell.get_data()
		stride = size.x
	var result := {"pixels": cropped, "palette": palette, "stride": stride, "size": size}
	if record in [132, 133, 134, 139, 140]:
		result["dark_runs"] = true
	if not dynamic:
		result["colors"] = _palette_tables.get_or_add(int(descriptor["palette"]), {})
	if not dynamic and int(descriptor["palette"]) in SHIP_PALETTES:
		var shadow := ShipShadow.mask(cropped, stride, Rect2i(Vector2i.ZERO, size))
		var pixel := shadow.find(1)
		if pixel >= 0:
			var hull := cropped.duplicate()
			var top := pixel / size.x
			var bottom := top
			while pixel >= 0:
				bottom = pixel / size.x
				hull[bottom * stride + pixel % size.x] = 0
				pixel = shadow.find(1, pixel + 1)
			result["hull"] = hull
			result["shadow"] = shadow
			result["shadow_rows"] = Rect2i(0, top, size.x, bottom - top + 1)
	_frames[key] = result
	return result


func clear_frames() -> void:
	_frames.clear()
	_palette_tables.clear()
	if not _shared_bitmaps:
		_bitmaps.clear_cache()


func digit(value: int, large: bool) -> Dictionary:
	return _numeral(143 if large else 144, value * (96 if large else 28), 96 if large else 28)


func rolling_digit(ordinal: int) -> Dictionary:
	return _numeral(143, ordinal * 24, 96)


func _numeral(record: int, y: int, height: int) -> Dictionary:
	var key := Vector3i(record, y, 2)
	if _frames.has(key):
		return _frames[key]
	var atlas := frame(key.x)
	var width: int = atlas["size"].x
	var first: int = y * atlas["stride"]
	var pixels: PackedByteArray = atlas["pixels"].slice(first, first + height * atlas["stride"])
	var digit_frame := {"pixels": pixels, "palette": atlas["palette"], "colors": atlas["colors"], "stride": atlas["stride"],
		"size": Vector2i(width, height)}
	_frames[key] = digit_frame
	return digit_frame


static func flag_bank(graphic: int) -> String:
	return "G_Name.s9" if graphic >= 543 else "G_Flag.s9"


static func flag_record(graphic: int) -> int:
	return graphic - (543 if graphic >= 543 else 491)


func flag(part: BuildingArt.Part) -> Dictionary:
	var key := Vector3i(part.graphic, part.frame, 3)
	if _frames.has(key):
		return _frames[key]
	var emblem := part.graphic >= 543
	var bank := flag_bank(part.graphic)
	var record := flag_record(part.graphic)
	var source := _bitmaps.read_indexed_image(bank, record)
	var palette_index := int(_flag_bindings[part.graphic - 491][1]) - (289 if emblem else 285)
	var size := Vector2i(int(source["width"]) / part.grid.x, int(source["height"]) / part.grid.y)
	var origin := Vector2i(part.frame % part.grid.x, part.frame / part.grid.x) * size
	var start: int = origin.y * source["stride"] + origin.x
	var end: int = start + (size.y - 1) * source["stride"] + size.x
	var sprite := {"pixels": source["pixels"].slice(start, end), "size": size,
		"stride": source["stride"], "palette": _bitmaps.palette_quads(bank, palette_index)}
	_frames[key] = sprite
	return sprite


## Weapon and duel cut-ins share G_DynEff and its full-screen fade.
static func draw_cutin(surface: Surface, sprite: Dictionary, weight: int) -> void:
	var size: Vector2i = sprite["size"]
	# A clipped destination still uses the full stage's coordinate system.
	var origin := (STAGE_SIZE - size) / 2
	var mode := 0 if weight == 255 else (weight << 8) | 2
	draw(surface, sprite, origin, mode, true)


static func draw(surface: Surface, sprite: Dictionary, destination: Vector2i, mode := 0x40, mmx := false) -> void:
	var pixels: PackedByteArray = sprite["pixels"]
	var size: Vector2i = sprite["size"]
	if sprite.has("shadow"):
		var opacity := ShipShadow.OPACITY
		if (mode & 0xff) == 2:
			opacity = opacity * (mode >> 8) / 255
		if surface.has_native_pixels():
			surface.blit_native(sprite["shadow"], size.x, size, sprite["palette"], destination,
				(opacity << 8) | 2, 0, false, mmx)
		else:
			# The mask only contains palette indices 0 (water) and 1 (black).
			if not sprite.has("shadow_mask"):
				sprite["shadow_mask"] = {"size": size, "stride": size.x, "palette": sprite["palette"].slice(0, 8),
					"colors": sprite["colors"].get_or_add("shadow", {})}
			var mask: Dictionary = sprite["shadow_mask"]
			_draw_indexed(surface, mask, sprite["shadow"], destination, Surface.Mode.UNIFORM_ALPHA_MMX, opacity, sprite["shadow_rows"])
		pixels = sprite["hull"]
	if not surface.has_native_pixels():
		if mode == 0x40:
			_draw_indexed(surface, sprite, pixels, destination,
				Surface.Mode.PALETTE_ALPHA_MMX if mmx else Surface.Mode.PALETTE_ALPHA_SCALAR)
			return
		if mmx and (mode & 255) == 4:
			_draw_indexed(surface, sprite, pixels, destination, Surface.Mode.ADD_BLEND_ALPHA_MMX, mini(mode >> 8, 256))
			return
		if mode == 0 or mode == 0xff02:
			_draw_indexed(surface, sprite, pixels, destination, Surface.Mode.HIGH_COLOR)
			return
		if (mode & 255) == 2 and (mode >> 8) < 255:
			_draw_indexed(surface, sprite, pixels, destination,
				Surface.Mode.UNIFORM_ALPHA_MMX if mmx else Surface.Mode.UNIFORM_ALPHA_SCALAR, mode >> 8)
			return
	surface.blit_native(pixels, sprite["stride"], size, sprite["palette"], destination, mode, 0, false, mmx)


static func _indexed_colors(sprite: Dictionary, mode: Surface.Mode, amount: int, key: int) -> PackedInt32Array:
	var colors: Dictionary = sprite.get_or_add("colors", {})
	if not colors.has(key):
		colors[key] = _palette_colors(sprite["palette"], mode, amount)
	return colors[key]


static func _draw_indexed(surface: Surface, sprite: Dictionary, pixels: PackedByteArray,
		destination: Vector2i, mode: Surface.Mode, amount := 0, source := Rect2i()) -> void:
	if not source.has_area():
		source.size = sprite["size"]
	var area := Rect2i(destination + source.position, source.size).intersection(Rect2i(0, 0, surface.width, surface.height))
	if not area.has_area():
		return
	var key := mode | (amount << 8)
	var table := _indexed_colors(sprite, mode, amount, key)
	if surface is FormationSurface and surface.canvas != null:
		surface.draw_layer(sprite, pixels, destination, key, table)
		return
	var words := surface.words
	var stride: int = sprite["stride"]
	# Splashes and hit flashes have long runs of index 1. Process eight at once only
	# when this palette and strength give them zero additive contribution.
	var dark_runs := sprite.has("dark_runs") and mode == Surface.Mode.ADD_BLEND_ALPHA_MMX and table[1] == CLEAR_HIGH_BIT
	var block := 8 if dark_runs else area.size.x
	for y in range(area.position.y, area.end.y):
		var src := (y - destination.y) * stride + area.position.x - destination.x
		var dst := (y * surface.width + area.position.x) * 2
		for start in range(0, area.size.x, block):
			var end := mini(start + block, area.size.x)
			if dark_runs and end - start == 8:
				var indices := pixels.decode_u64(src + start)
				if indices == 0:
					continue
				if indices == 0x0101010101010101:
					var at := dst + start * 2
					words.encode_u64(at, words.decode_u64(at) & 0x7fff7fff7fff7fff)
					words.encode_u64(at + 8, words.decode_u64(at + 8) & 0x7fff7fff7fff7fff)
					continue
			for x in range(start, end):
				var color := table[pixels[src + x]]
				if color == -1:
					continue
				var offset := dst + x * 2
				if color == CLEAR_HIGH_BIT:
					# Dark additive texels add no light. The original still
					# repacks RGB555, clearing the spare bit left by palette alpha.
					if words[offset + 1] >= 128:
						words[offset + 1] &= 127
					continue
				if color < 0:
					var old := words.decode_u16(offset)
					var base := -color
					color = (table[base + ((old >> 10) & 31)] & 0xfc00) \
						| (table[base + ((old >> 5) & 31)] & 0x3e0) | (table[base + (old & 31)] & 31)
				words.encode_u16(offset, color)


static func _palette_colors(quads: PackedByteArray, mode: Surface.Mode, amount: int) -> PackedInt32Array:
	# Channels blend independently. One grey ramp covers all three lanes,
	# including the MMX alpha bit stored above red. Negative offsets point to ramps.
	var table := PackedInt32Array()
	table.resize(quads.size() / 4)
	var key := quads.decode_u32(0)
	var mmx := mode == Surface.Mode.PALETTE_ALPHA_MMX
	var dib := mode == Surface.Mode.DIB_PALETTE_ALPHA
	var palette_alpha := mmx or dib or mode == Surface.Mode.PALETTE_ALPHA_SCALAR
	var uniform := mode == Surface.Mode.UNIFORM_ALPHA_MMX or mode == Surface.Mode.UNIFORM_ALPHA_SCALAR
	var mask := 0xf8 if mmx or mode == Surface.Mode.UNIFORM_ALPHA_MMX else 0xff
	for index in range(table.size()):
		var quad := quads.decode_u32(index * 4)
		var alpha := quad >> 24
		if (index == 0 if dib else quad == key) or (mmx and alpha == 0):
			table[index] = -1
		elif mode == Surface.Mode.HIGH_COLOR:
			table[index] = Surface.Palette.opaque_rgb555(quad)
		elif mode == Surface.Mode.ADD_BLEND_ALPHA_MMX:
			# Background lanes are multiples of eight. Quantize the contribution
			# once and saturate each five-bit sum independently.
			var addition := Surface.Palette.add_blend_alpha_mmx(quad, 0, key, amount)
			if addition == 0:
				table[index] = CLEAR_HIGH_BIT
				continue
			var red := addition >> 10
			var green := (addition >> 5) & 31
			var blue := addition & 31
			table[index] = -table.size()
			for level in 32:
				table.append((mini(31, red + level) << 10) | (mini(31, green + level) << 5) | mini(31, blue + level))
		elif palette_alpha and (alpha == 128 or (mmx and alpha > 128)):
			table[index] = Surface.Palette.palette_alpha_mmx(quad, 0, key) if mmx else Surface.Palette.opaque_rgb555(quad)
		elif uniform or (palette_alpha and alpha < 128):
			# Double the /128 palette weights to use the same /256 lanes as
			# uniform fades. MMX uses 127-a and stores one alpha bit above red.
			var base := table.size()
			table[index] = -base
			table.resize(base + 32)
			var source := amount if uniform else 2 * alpha
			var background := 255 - amount if uniform else 2 * ((127 if mmx else 128) - alpha)
			var mixed := _rgb_lanes(quad, mask) * source
			if mmx:
				mixed |= ((alpha * alpha >> 7) & 1) << 48
			var grey_step := 0x000100010001 * 8 * background
			for level in 32:
				table[base + level] = ((mixed >> 33) & 0xfc00) | ((mixed >> 22) & 0x3e0) | ((mixed >> 11) & 31)
				mixed += grey_step
		else:
			# Above 128 the background weight is negative. Keep signed division.
			table[index] = -table.size()
			for level in range(32):
				var grey := level * 0x421
				if dib:
					table.append(Surface.Palette.dib_palette_alpha(quad, grey, index, 0))
				else:
					table.append(Surface.Palette.palette_alpha_scalar(quad, grey, key))
	return table


static func draw_actor(surface: Surface, sprite: Dictionary, destination: Vector2i, mode: int, mmx: bool) -> void:
	if mode != 0x40 or mmx or sprite.has("shadow") or (surface is FormationSurface and surface.canvas != null):
		draw(surface, sprite, destination, mode, mmx)
	else:
		_draw_sparse(surface, sprite, destination, mode, Surface.Mode.PALETTE_ALPHA_SCALAR)


static func draw_arrow(surface: Surface, sprite: Dictionary, destination: Vector2i, blend: int) -> void:
	if not surface is FormationSurface or surface.canvas == null:
		_draw_sparse(surface, sprite, destination, blend, Surface.Mode.UNIFORM_ALPHA_SCALAR)
		return
	# Each close-up owns both the sprite frames and the canvas registry.
	# The browser clips the batch in draw order, including overlapping trails.
	var ids: Dictionary = sprite.get_or_add("arrow_ids", {})
	if not ids.has(blend):
		var mode := Surface.Mode.UNIFORM_ALPHA_SCALAR
		var key := mode | (blend & 0xff00)
		var table := _indexed_colors(sprite, mode, blend >> 8, key)
		var palette: JavaScriptObject = surface.web_palette(sprite, sprite["pixels"], key, table)
		var size: Vector2i = sprite["size"]
		ids[blend] = surface.canvas.registerArrow(size.x, size.y, sprite["stride"], sprite["web_indices"], palette)
	surface.arrows.append(ids[blend])
	surface.arrows.append(destination.x)
	surface.arrows.append(destination.y)


# A pose or arrow is reused at many locations. Store only non-key pixels,
# addressed relative to the top-left corner at this canvas width.
static func _draw_sparse(surface: Surface, sprite: Dictionary, destination: Vector2i, blend: int, mode: Surface.Mode) -> void:
	var size: Vector2i = sprite["size"]
	var width := surface.width
	if surface.has_native_pixels() or destination.x < 0 or destination.y < 0 \
			or destination.x + size.x > width or destination.y + size.y > surface.height:
		draw(surface, sprite, destination, blend)
		return
	if sprite.get("ink_width", 0) != width:
		var stride: int = sprite["stride"]
		var palette: PackedByteArray = sprite["palette"]
		var key := palette.decode_u32(0)
		var pixels: PackedByteArray = sprite["pixels"]
		var ink: Array[Vector2i] = []
		for y in size.y:
			for x in size.x:
				var index := pixels[y * stride + x]
				if palette.decode_u32(index * 4) != key:
					ink.append(Vector2i((y * width + x) * 2, index))
		sprite["ink"] = ink
		sprite["ink_width"] = width
	if mode == Surface.Mode.UNIFORM_ALPHA_SCALAR:
		_blend_arrow(surface, sprite, destination, blend >> 8)
		return
	var colors: Dictionary = sprite["colors"]
	if not colors.has(mode):
		colors[mode] = _palette_colors(sprite["palette"], mode, 0)
	var table: PackedInt32Array = colors[mode]
	var words := surface.words
	var origin := (destination.y * surface.width + destination.x) * 2
	for dot: Vector2i in sprite["ink"]:
		var offset := origin + dot.x
		var color := table[dot.y]
		if color < 0:
			var old := words.decode_u16(offset)
			var base := -color
			color = (table[base + ((old >> 10) & 31)] & 0xfc00) \
				| (table[base + ((old >> 5) & 31)] & 0x3e0) | (table[base + (old & 31)] & 31)
		words.encode_u16(offset, color)


static func draw_stage(surface: Surface, sprite: Dictionary, destination: Vector2i) -> void:
	if not surface.has_native_pixels():
		_draw_indexed(surface, sprite, sprite["pixels"], destination, Surface.Mode.DIB_PALETTE_ALPHA)
		return
	surface.blit_indexed(sprite["pixels"], sprite["stride"], sprite["size"], sprite["palette"],
		destination, Surface.Mode.DIB_PALETTE_ALPHA, 0)


static func _rgb_lanes(quad: int, mask: int) -> int:
	return ((quad & mask) << 32) | (((quad >> 8) & mask) << 16) | ((quad >> 16) & mask)


# Trail opacity changes every step. Blend just the visible dots instead of
# constructing a 256 x 32 ramp for every weight. Each lane fits in 16 bits.
static func _blend_arrow(surface: Surface, sprite: Dictionary, destination: Vector2i, amount: int) -> void:
	var colors: Dictionary = sprite["colors"]
	if not colors.has("lanes"):
		var palette: PackedByteArray = sprite["palette"]
		var lanes := PackedInt64Array()
		for i in palette.size() / 4:
			lanes.append(_rgb_lanes(palette.decode_u32(i * 4), 0xff))
		colors["lanes"] = lanes
	var lanes: PackedInt64Array = colors["lanes"]
	var words := surface.words
	var origin := (destination.y * surface.width + destination.x) * 2
	var inverse := 255 - amount
	for dot: Vector2i in sprite["ink"]:
		var offset := origin + dot.x
		var old := words.decode_u16(offset)
		var bg := ((old & 0x7c00) << 25) | ((old & 0x3e0) << 14) | ((old & 31) << 3)
		var mixed := lanes[dot.y] * amount + bg * inverse
		words.encode_u16(offset, ((mixed >> 33) & 0x7c00) | ((mixed >> 22) & 0x3e0) | ((mixed >> 11) & 31))
