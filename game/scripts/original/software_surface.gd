class_name San9SoftwareSurface
extends RefCounted
## Original RGB555 words. No PNG alpha, default skin, or inferred display gamma.
## Pixel kernels: supplied KOEIGrpX.dll; docs/original-rendering-evidence.md.
## The caller supplies original source orientation, palette, key and draw mode.
const Palette = preload("res://scripts/original/palette.gd")
enum Mode { OPAQUE, HIGH_COLOR, PALETTE_ALPHA_MMX, PALETTE_ALPHA_SCALAR, ADD_BLEND_ALPHA_MMX, ADD_BLEND_ALPHA_SCALAR, COLOR_BLEND_ALPHA_MMX, COLOR_BLEND_ALPHA_SCALAR, UNIFORM_ALPHA_MMX, UNIFORM_ALPHA_SCALAR, DIB_ADD_SCALAR, DIB_UNIFORM_SCALAR, DIB_HIGH_COLOR, DIB_PALETTE_ALPHA }

var width: int
var height: int
var _words := PackedByteArray()
var _native: Variant = null
var _native_dirty: bool = false
static var _extension_attempted: bool = false
var words: PackedByteArray:
	get:
		if _native != null and _native_dirty:
			_words = _native.snapshot()
			_native_dirty = false
		return _words

func _init(size: Vector2i = Vector2i.ZERO, use_native: bool = true) -> void:
	if use_native:
		if not _extension_attempted:
			_extension_attempted = true
			if not ClassDB.class_exists("San9PixelSurface") and OS.has_feature("macos"):
				var status := GDExtensionManager.load_extension("res://native/san9_pixels.gdextension")
				assert(status == GDExtensionManager.LOAD_STATUS_OK)
		if ClassDB.class_exists("San9PixelSurface"):
			_native = ClassDB.instantiate("San9PixelSurface")
	resize(size)

func resize(size: Vector2i) -> void:
	assert(size.x >= 0 and size.y >= 0)
	width = size.x
	height = size.y
	if _native != null:
		var success: bool = _native.resize(size)
		assert(success)
		_native_dirty = true
	else:
		_words.resize(width * height * 2)
		_words.fill(0)

func pixel(position: Vector2i) -> int:
	assert(position.x >= 0 and position.y >= 0 and position.x < width and position.y < height)
	return int(_native.pixel(position)) if _native != null else _words.decode_u16((position.y * width + position.x) * 2)

func fill_word(word: int) -> void:
	if _native != null:
		_native.fill_word(word)
		_native_dirty = true
	else:
		for offset in range(0, _words.size(), 2):
			_words.encode_u16(offset, word)

func has_native_pixels() -> bool:
	return _native != null

func to_rgb8() -> PackedByteArray:
	#Same RGB555 bit expansion as the screen hosts, once per frame rather
	#than one Godot/C call for every pixel. Drawing state stays untouched.
	if _native!=null:return _native.rgb8()
	var source:=words
	var result:=PackedByteArray()
	result.resize(width*height*3)
	for index in width*height:
		var word:=source.decode_u16(index*2)
		result[index*3]=(word>>7)&0xf8
		result[index*3+1]=(word>>2)&0xf8
		result[index*3+2]=(word<<3)&0xf8
	return result

func blit_rgb555_key_zero(source: PackedByteArray, stride_bytes: int, size: Vector2i, destination: Vector2i) -> void:
	# Original5BD650,16bit source/mode0 -> DLL BitBltHighColor(key0).
	# Source bit15 is masked BEFORE zero comparison; destination survives skip.
	assert(stride_bytes >= size.x*2 and (size.y == 0 or source.size() >= stride_bytes*(size.y-1)+size.x*2))
	if _native != null:
		var success: bool = _native.blit_rgb555_key_zero(source,stride_bytes,size,destination)
		assert(success)
		_native_dirty = true
		return
	var area := Rect2i(destination,size).intersection(Rect2i(0,0,width,height))
	for y in range(area.position.y,area.end.y):
		var offset := (y-destination.y)*stride_bytes+(area.position.x-destination.x)*2
		var output := (y*width+area.position.x)*2
		for x in range(area.size.x):
			var word := source.decode_u16(offset+x*2)&0x7fff
			if word != 0:
				_words.encode_u16(output+x*2,word)

func blit_unit_occlusion(indices: PackedByteArray, stride: int, size: Vector2i,
		quads: PackedByteArray, destination: Vector2i, amount: int, mmx: bool = true) -> void:
	#53DEB0/5BD960 ->KBMPFrameBlt2(key0,color80F8F8A0,outer0).
	assert(amount >= 0 and amount <= 255)
	if _native != null:
		var success: bool = _native.blit_unit_occlusion(indices,stride,size,quads,destination,amount,mmx)
		assert(success)
		_native_dirty = true
		return
	var area := Rect2i(destination,size).intersection(Rect2i(0,0,width,height))
	var key := quads.decode_u32(0)
	for y in range(area.end.y-1,area.position.y-1,-1):
		var row := (y-destination.y)*stride
		for x in range(area.position.x,area.end.x):
			var sx := x-destination.x
			var is_key := quads.decode_u32(indices[row+sx]*4) == key
			var left := x>area.position.x and (quads.decode_u32(indices[row+sx-1]*4)==key)!=is_key
			var below := y<area.end.y-1 and (quads.decode_u32(indices[row+stride+sx]*4)==key)!=is_key
			if not left and not below:
				continue
			var target := Vector2i(x,y)
			if not mmx or not is_key:
				target += Vector2i(-1,0) if left else Vector2i(0,1)
			var offset := (target.y*width+target.x)*2
			var previous := Palette.unpack_rgb555(_words.decode_u16(offset))
			var background := (255 if mmx else 256)-amount
			_words.encode_u16(offset,Palette.pack_rgb555((160*amount+previous.x*background)>>8,
				(248*amount+previous.y*background)>>8,(248*amount+previous.z*background)>>8))

func blit_indexed(indices: PackedByteArray, stride: int, size: Vector2i,
		quads: PackedByteArray, destination: Vector2i, mode: Mode,
		key_index: int = -1, bottom_up: bool = false, amount: int = 255, packed_mode_word: int = 0) -> void:
	# quads may be an original 256-color image CLUT or 16-color font CLUT.
	assert(stride >= size.x and (size.y == 0 or indices.size() >= stride * (size.y-1) + size.x))
	assert(quads.size() % 4 == 0)
	if _native != null:
		var success: bool = _native.blit_indexed(indices,stride,size,quads,destination,mode,key_index,bottom_up,amount,packed_mode_word)
		assert(success)
		_native_dirty = true
		return
	var key := Palette.key_from_palette(quads, key_index)
	var color_parameters := Palette.packed_color_parameters(packed_mode_word)
	var area := Rect2i(destination, size).intersection(Rect2i(0, 0, width, height))
	if not area.has_area():
		return
	for y in range(area.position.y, area.end.y):
		var source_y := y - destination.y
		if bottom_up:
			source_y = size.y - 1 - source_y
		var source := source_y * stride + area.position.x - destination.x
		var output := (y * width + area.position.x) * 2
		for x in range(area.size.x):
			var quad := quads.decode_u32(indices[source + x] * 4)
			var previous := _words.decode_u16(output)
			var result: int
			match mode:
				Mode.OPAQUE:
					result = Palette.opaque_rgb555(quad)
				Mode.HIGH_COLOR:
					result = Palette.high_color(quad, previous, key)
				Mode.PALETTE_ALPHA_MMX:
					result = Palette.palette_alpha_mmx(quad, previous, key)
				Mode.PALETTE_ALPHA_SCALAR:
					result = Palette.palette_alpha_scalar(quad, previous, key)
				Mode.ADD_BLEND_ALPHA_MMX:
					result = Palette.add_blend_alpha_mmx(quad, previous, key, amount)
				Mode.ADD_BLEND_ALPHA_SCALAR:
					result = Palette.add_blend_alpha_scalar(quad, previous, key, amount)
				Mode.DIB_ADD_SCALAR:
					result = Palette.dib_add_scalar(quad, previous, indices[source+x], key_index, amount)
				Mode.DIB_UNIFORM_SCALAR:
					result = Palette.dib_uniform_scalar(quad, previous, indices[source+x], key_index, amount)
				Mode.DIB_HIGH_COLOR:
					result = previous if indices[source+x]==key_index else Palette.opaque_rgb555(quad)
				Mode.DIB_PALETTE_ALPHA:
					result = Palette.dib_palette_alpha(quad,previous,indices[source+x],key_index)
				Mode.COLOR_BLEND_ALPHA_MMX:
					result = Palette.color_blend_alpha(quad, previous, key, color_parameters, true)
				Mode.COLOR_BLEND_ALPHA_SCALAR:
					result = Palette.color_blend_alpha(quad, previous, key, color_parameters, false)
				Mode.UNIFORM_ALPHA_MMX:
					result = Palette.uniform_alpha(quad,previous,key,amount,true)
				Mode.UNIFORM_ALPHA_SCALAR:
					result = Palette.uniform_alpha(quad,previous,key,amount,false)
			_words.encode_u16(output, result)
			output += 2

func blit_native(indices: PackedByteArray, stride: int, size: Vector2i,
		quads: PackedByteArray, destination: Vector2i, mode_word: int,
		key_index: int = 0, bottom_up: bool = false, mmx: bool = true) -> Error:
	var mode: Mode
	var amount := 255
	match mode_word & 255:
		0: mode = Mode.HIGH_COLOR
		2:
			amount = (mode_word & 0xffffffff) >> 8
			if amount > 255:
				return ERR_UNAVAILABLE
			mode = Mode.HIGH_COLOR if amount == 255 else (Mode.UNIFORM_ALPHA_MMX if mmx else Mode.UNIFORM_ALPHA_SCALAR)
		0x40: mode = Mode.PALETTE_ALPHA_MMX if mmx else Mode.PALETTE_ALPHA_SCALAR
		4:
			mode = Mode.ADD_BLEND_ALPHA_MMX if mmx else Mode.ADD_BLEND_ALPHA_SCALAR
			amount = mini((mode_word & 0xffffffff) >> 8, 256)
		8: mode = Mode.COLOR_BLEND_ALPHA_MMX if mmx else Mode.COLOR_BLEND_ALPHA_SCALAR
		_: return ERR_UNAVAILABLE
	blit_indexed(indices,stride,size,quads,destination,mode,key_index,bottom_up,amount,mode_word)
	return OK

func blit_masked_region(indices: PackedByteArray, stride: int,
		mask_indices: PackedByteArray, mask_stride: int, size: Vector2i,
		quads: PackedByteArray, mask_quads: PackedByteArray,
		destination: Vector2i, bottom_up: bool = false) -> void:
	# 519A70's pixel kernel for an explicitly selected source/mask rectangle.
	# Map material wrapping, layer order and native placement belong to the
	# map compositor; this method never guesses them from image dimensions.
	assert(stride >= size.x and indices.size() >= stride * size.y)
	assert(mask_stride >= size.x and mask_indices.size() >= mask_stride * size.y)
	if _native != null:
		var success: bool = _native.blit_masked_region(indices,stride,mask_indices,mask_stride,size,quads,mask_quads,destination,bottom_up)
		assert(success)
		_native_dirty = true
		return
	var area := Rect2i(destination, size).intersection(Rect2i(0, 0, width, height))
	if not area.has_area():
		return
	for y in range(area.position.y, area.end.y):
		var source_y := y - destination.y
		if bottom_up:
			source_y = size.y - 1 - source_y
		var source := source_y * stride + area.position.x - destination.x
		var mask := source_y * mask_stride + area.position.x - destination.x
		var output := (y * width + area.position.x) * 2
		for x in range(area.size.x):
			var index: int = mask_indices[mask + x]
			if index != 0:
				var quad := quads.decode_u32(indices[source + x] * 4)
				var weight: int = mask_quads[index * 4]
				_words.encode_u16(output, Palette.map_mask(quad, _words.decode_u16(output), index, weight))
			output += 2

func blit_land(indices: PackedByteArray, stride: int, period_x: int, period_y: int,
		mask: PackedByteArray, mask_stride: int, quads: PackedByteArray, mask_quads: PackedByteArray,
		area: Rect2i, source_delta: Vector2i, world_start: Vector2i, output_offset: Vector2i, base: bool) -> void:
	if _native != null:
		var success: bool = _native.blit_land(indices,stride,period_x,period_y,mask,mask_stride,quads,mask_quads,area,source_delta,world_start,output_offset,base)
		assert(success)
		_native_dirty = true
		return
	var key := Palette.key_from_palette(quads,0)
	for row in range(area.size.y):
		var mask_row := (source_delta.y + row) * mask_stride + source_delta.x
		var left := 0
		var right := area.size.x
		if base:
			while left < right and mask[mask_row + left] == 0:
				left += 1
			while right > left and mask[mask_row + right - 1] == 0:
				right -= 1
		if left == right:
			continue
		var source_x := (world_start.x + (left if base else 0)) % period_x
		var source_y := (world_start.y + row) % period_y
		var source := source_y * stride + source_x
		var output := ((area.position.y + row + output_offset.y) * width + area.position.x + left + output_offset.x) * 2
		for column in range(left,right):
			var mask_index: int = mask[mask_row + column]
			if base or mask_index != 0:
				var source_index: int = indices[source + column - left]
				var quad := quads.decode_u32(source_index * 4)
				var previous := _words.decode_u16(output)
				var word := Palette.high_color(quad,previous,key) if base else Palette.map_mask(quad,previous,mask_index,int(mask_quads[mask_index * 4]))
				_words.encode_u16(output,word)
			output += 2
