class_name San9Palette
extends RefCounted
## Supplied KOEIGrpX.dll SHA256 df682df708631448a71e44d8d031994424411263597c7552cfc36ea35a2af5ad.
## Ported from original instructions; scoped Ghidra p-code conformance passed.
## See original/decoded/palette-conformance.json; no Windows/screen acceptance.
## Source quads use little-endian R,G,B,A. Keep RGB555 words, including bit15.
## Evidence and branch limits: docs/original-rendering-evidence.md.

static func key_from_palette(quads: PackedByteArray, key_index: int) -> int:
	# BitBltKBMPHighColor 100099B0 and PaletteAlpha 1000C2A0:
	# key index -> full32-bit source quad; -1 installs FFFFFFFF sentinel.
	# Contract: quads is the original1024-byte CLUT, excluding its40-byte header.
	return 0xffffffff if key_index == -1 else quads.decode_u32(key_index * 4)

static func pack_rgb555(red: int, green: int, blue: int) -> int:
	# DLL10001000: signed upper bound255, no lower clamp, then exact masks.
	# Negative lanes are possible in the scalar alpha>128 branch.
	return ((mini(red, 255) & 0xf8) << 7) | ((mini(green, 255) & 0xf8) << 2) | ((mini(blue, 255) >> 3) & 0x1f)

static func unpack_rgb555(word: int) -> Vector3i:
	# DLL100097E3..9838: destination expands each5-bit lane by left shift3.
	return Vector3i((word >> 7) & 0xf8, (word >> 2) & 0xf8, (word << 3) & 0xf8)

static func rgb_quads_from_dib(bgra: PackedByteArray) -> PackedByteArray:
	var rgba := bgra.duplicate()
	for i in range(0, bgra.size(), 4):
		rgba[i] = bgra[i + 2]
		rgba[i + 2] = bgra[i]
	return rgba

static func opaque_rgb555(quad: int) -> int:
	# EXE 0x5BD120 -> 0x5C8010: unconditional indexed RGB conversion.
	# This no-key path also draws FFFFFFFF, unlike the DLL's -1 sentinel.
	return pack_rgb555(quad & 0xff, (quad >> 8) & 0xff, (quad >> 16) & 0xff)

static func high_color(quad: int, destination: int, key_quad: int) -> int:
	# BitBltKBMPHighColor -> MMX10001210/scalar100012B0.
	# Both compare the complete source quad to the key and ignore its alpha.
	quad &= 0xffffffff
	if quad == (key_quad & 0xffffffff):
		return destination
	return opaque_rgb555(quad)

static func palette_alpha_scalar(quad: int, destination: int, key_quad: int) -> int:
	# BitBltKBMPPaletteAlpha -> scalar10009780.
	# Uses raw8-bit source RGB, weights a and128-a, signed division toward0.
	# No bit7 shortcut or alpha clamp: preserve the original alpha>128 behavior.
	quad &= 0xffffffff
	if quad == (key_quad & 0xffffffff):
		return destination
	var alpha: int = (quad >> 24) & 0xff
	var background: Vector3i = unpack_rgb555(destination)
	var red: int = ((quad & 0xff) * alpha + background.x * (128 - alpha)) / 128
	var green: int = (((quad >> 8) & 0xff) * alpha + background.y * (128 - alpha)) / 128
	var blue: int = (((quad >> 16) & 0xff) * alpha + background.z * (128 - alpha)) / 128
	return pack_rgb555(red, green, blue)

static func palette_alpha_mmx(quad: int, destination: int, key_quad: int) -> int:
	# BitBltKBMPPaletteAlpha -> MMX10009630; selected by original CPU MMX flag.
	# Alpha0 skips; bit7 means opaque; partial blend quantizes source RGB first
	# and uses127-a for background. Do not replace this with standard PNG alpha.
	quad &= 0xffffffff
	var alpha: int = (quad >> 24) & 0xff
	if quad == (key_quad & 0xffffffff) or alpha == 0:
		return destination
	var red: int = quad & 0xf8
	var green: int = (quad >> 8) & 0xf8
	var blue: int = (quad >> 16) & 0xf8
	var alpha_lane: int = alpha
	if (alpha & 0x80) == 0:
		var background: Vector3i = unpack_rgb555(destination)
		red = (red * alpha + background.x * (127 - alpha)) >> 7
		green = (green * alpha + background.y * (127 - alpha)) >> 7
		blue = (blue * alpha + background.z * (127 - alpha)) >> 7
		alpha_lane = (alpha * alpha) >> 7
	# Original final red maskFC00 also copies alpha-lane bit0 into stored bit15.
	return pack_rgb555(red, green, blue) | ((alpha_lane & 1) << 15)

static func dib_palette_alpha(quad: int,destination: int,source_index: int,key_index: int) -> int:
	#EXE5C0E80 tests the source index. Each signed /128 result is packed
	#from its low byte, unlike the DLL's upper255 channel clamp.
	if source_index==key_index:return destination
	var alpha: int=(quad>>24)&255
	var previous:=unpack_rgb555(destination)
	var red: int=((quad&255)*alpha+previous.x*(128-alpha))/128
	var green: int=(((quad>>8)&255)*alpha+previous.y*(128-alpha))/128
	var blue: int=(((quad>>16)&255)*alpha+previous.z*(128-alpha))/128
	return ((red&248)<<7)|((green&248)<<2)|((blue&255)>>3)

static func map_mask(quad: int, destination: int, mask_index: int, background_weight: int) -> int:
	# EXE 519A70..519B05: index0 skips; weight is mask CLUT byte0.
	# Denominator256, original unquantized source RGB. Quad alpha is unused.
	if mask_index == 0:
		return destination
	var previous := unpack_rgb555(destination)
	var source_weight := 256 - background_weight
	var red := ((quad & 0xff) * source_weight + previous.x * background_weight) >> 8
	var green := (((quad >> 8) & 0xff) * source_weight + previous.y * background_weight) >> 8
	var blue := (((quad >> 16) & 0xff) * source_weight + previous.z * background_weight) >> 8
	return pack_rgb555(red, green, blue)

static func add_blend_alpha_mmx(quad: int, destination: int, key_quad: int, amount: int) -> int:
	# DLL1000AE90, CPU MMX branch: quantize source before /256 addition.
	if (quad & 0xffffffff) == (key_quad & 0xffffffff):
		return destination
	var previous := unpack_rgb555(destination)
	var red := previous.x + (((quad & 0xff) & 0xf8) * amount >> 8)
	var green := previous.y + ((((quad >> 8) & 0xff) & 0xf8) * amount >> 8)
	var blue := previous.z + ((((quad >> 16) & 0xff) & 0xf8) * amount >> 8)
	return pack_rgb555(red, green, blue)

static func add_blend_alpha_scalar(quad: int, destination: int, key_quad: int, amount: int) -> int:
	# Original scalar branch adds the RED contribution to all three lanes.
	# Preserve this DLL behavior instead of repairing it to match the MMX path.
	if (quad & 0xffffffff) == (key_quad & 0xffffffff):
		return destination
	var previous := unpack_rgb555(destination)
	var addition: int = ((quad & 0xff) * amount) / 256
	return pack_rgb555(previous.x + addition, previous.y + addition, previous.z + addition)

static func dib_add_scalar(quad: int, destination: int, source_index: int, key_index: int, amount: int) -> int:
	# EXE5C0F80/5C8560: source INDEX key, raw independent RGB lanes.
	# The DIB palette alpha and the DLL CPU branch are both unused.
	if source_index == key_index:
		return destination
	var previous := unpack_rgb555(destination)
	return pack_rgb555(previous.x + (quad & 255)*amount/256,
		previous.y + ((quad >> 8) & 255)*amount/256,
		previous.z + ((quad >> 16) & 255)*amount/256)

static func dib_uniform_scalar(quad: int, destination: int, source_index: int, key_index: int, amount: int) -> int:
	# EXE5C0D00: unlike DLL uniform alpha, denominator255, lower bound8.
	if source_index == key_index:
		return destination
	var previous := unpack_rgb555(destination)
	return pack_rgb555(maxi(8,((quad&255)*amount+previous.x*(255-amount))/255),
		maxi(8,(((quad>>8)&255)*amount+previous.y*(255-amount))/255),
		maxi(8,(((quad>>16)&255)*amount+previous.z*(255-amount))/255))

static func packed_color_parameters(mode_word: int) -> Vector3i:
	# 5C7FB0 -> 5BCD30, native mode8. Color DWORD is assembled in the
	# original byte order, including its R/B reversal relative to the CLUT.
	var encoded := (mode_word & 0xffffffff) >> 8
	var red := ((encoded >> 10) & 31) << 3
	var green := ((encoded >> 5) & 31) << 3
	var blue := (encoded & 31) << 3
	return Vector3i((red << 16) | (green << 8) | blue, (encoded >> 16) & 0xf0, (encoded >> 12) & 0xf0)

static func uniform_alpha(quad: int, destination: int, key_quad: int, amount: int, mmx: bool) -> int:
	# DLL10009C80: source palette alpha is ignored. Source/key is full32bit;
	# MMX first quantizes RGB. Both weights total255 but divide256.
	if (quad & 0xffffffff) == (key_quad & 0xffffffff):
		return destination
	var source_mask := 0xf8 if mmx else 0xff
	var previous := unpack_rgb555(destination)
	return pack_rgb555(((quad & source_mask)*amount+previous.x*(255-amount)) >> 8,
		(((quad >> 8) & source_mask)*amount+previous.y*(255-amount)) >> 8,
		(((quad >> 16) & source_mask)*amount+previous.z*(255-amount)) >> 8)

static func color_blend_alpha(quad: int, destination: int, key_quad: int,
		parameters: Vector3i, mmx: bool) -> int:
	# Original DLL1000A270: tint first, then destination blend. Both stages
	# use255-complement weights but divide256. MMX first quantizes source.
	if (quad & 0xffffffff) == (key_quad & 0xffffffff):
		return destination
	var source_mask := 0xf8 if mmx else 0xff
	var tint := parameters.z
	var opacity := parameters.y
	var color := parameters.x
	var red := (((quad & source_mask) * (255-tint)) + (color & 255)*tint) >> 8
	var green := ((((quad >> 8) & source_mask) * (255-tint)) + ((color >> 8) & 255)*tint) >> 8
	var blue := ((((quad >> 16) & source_mask) * (255-tint)) + ((color >> 16) & 255)*tint) >> 8
	var previous := unpack_rgb555(destination)
	return pack_rgb555((red*opacity + previous.x*(255-opacity)) >> 8,
		(green*opacity + previous.y*(255-opacity)) >> 8,
		(blue*opacity + previous.z*(255-opacity)) >> 8)
