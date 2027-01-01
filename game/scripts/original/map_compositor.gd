class_name San9MapCompositor
extends RefCounted
## Original per-record land drawing, before buildings, units and other layers.
## Native 51BF50 -> 519860 (neighbor material) / 51BD00 (base spans).
## Caller retains the original record order and viewport; no inferred layer sort.
const Palette = preload("res://scripts/original/palette.gd")

var map_data: RefCounted
var bitmap_data: RefCounted
var _prepared: Dictionary = {}
var _prepared_season: int = -1
var _visible_viewport: Rect2i
var _visible_indices := PackedInt32Array()
var _has_visible_cache: bool = false

func _init(original_map: RefCounted, original_art: RefCounted) -> void:
	map_data = original_map
	bitmap_data = original_art

func visible_record_indices(viewport: Rect2i) -> PackedInt32Array:
	if _has_visible_cache and viewport == _visible_viewport:
		return _visible_indices
	# 51C3B0 filters the ordered original list by projected cell center, using
	# this exact expanded rectangle. The cell bounds below only accelerate it.
	var region := Rect2i(viewport.position - Vector2i(128,64), viewport.size + Vector2i(256,272))
	var left := region.position.x - int(map_data.width) * 32
	var right := region.end.x - 1 - int(map_data.width) * 32
	var top := region.position.y - 16
	var bottom := region.end.y - 1 - 16
	var x0 := maxi(0, floori(float(left + top * 2) / 64.0))
	var x1 := mini(int(map_data.width)-1, floori(float(right + bottom * 2) / 64.0))
	var y0 := maxi(0, floori(float(top * 2 - right) / 64.0))
	var y1 := mini(int(map_data.height)-1, floori(float(bottom * 2 - left) / 64.0))
	var selected := PackedInt32Array()
	for y in range(y0,y1+1):
		for x in range(x0,x1+1):
			var cell := Vector2i(x,y)
			if region.has_point(map_data.tile_center(cell)):
				selected.append_array(map_data.cell_part_indices(cell))
	# 520FE0 -> 518270 AddTail preserves D_Land record order; 51C0A0 walks it.
	selected.sort()
	_visible_viewport = viewport
	_visible_indices = selected
	_has_visible_cache = true
	return selected

func draw_land(surface: RefCounted, season: int, viewport: Rect2i,
		output_offset: Vector2i = Vector2i.ZERO) -> void:
	# D_Land/art are immutable source inputs. Retain only the current visible
	# records and shared source bytes, so scrolling cannot grow this cache.
	if season != _prepared_season:
		_prepared.clear()
		_prepared_season = season
	var current: Dictionary = {}
	for index in visible_record_indices(viewport):
		var prepared: Dictionary = _prepared[index] if _prepared.has(index) else _prepare_record(index,season)
		current[index] = prepared
		_draw_prepared(surface,prepared,viewport,output_offset)
	_prepared = current

func draw_record(surface: RefCounted, record_index: int, season: int,
		viewport: Rect2i, output_offset: Vector2i = Vector2i.ZERO) -> void:
	_draw_prepared(surface,_prepare_record(record_index,season),viewport,output_offset)

func _prepare_record(record_index: int, season: int) -> Dictionary:
	var record: Dictionary = map_data.record(record_index)
	var selection: Dictionary = map_data.source_selection(record_index, season)
	var origin: Vector2i = map_data.record_draw_origin(record_index)
	var texture: Dictionary = bitmap_data.read_indexed_image(str(selection.land_member).get_file(), int(selection.land_image_index))
	var mask: Dictionary = bitmap_data.read_indexed_image(str(selection.mask_member).get_file(), int(selection.mask_image_index))
	var colors: PackedByteArray = bitmap_data.palette_quads(str(selection.palette_member).get_file(), int(selection.palette_index))
	var mask_colors: PackedByteArray = bitmap_data.palette_quads(str(selection.mask_palette_member).get_file(), int(selection.mask_palette_index))
	var base: bool = int(record.part_slot) == 9
	var extent := Vector2i(64 if base else int(mask.width), int(mask.height))
	return {"origin":origin,"extent":extent,"base":base,"texture":texture,"mask":mask,"colors":colors,"mask_colors":mask_colors}

func _draw_prepared(surface: RefCounted, prepared: Dictionary, viewport: Rect2i, output_offset: Vector2i) -> void:
	var origin: Vector2i = prepared.origin
	var texture: Dictionary = prepared.texture
	var mask: Dictionary = prepared.mask
	var target := origin - viewport.position
	var area := Rect2i(target, prepared.extent).intersection(Rect2i(Vector2i.ZERO, viewport.size))
	area = area.intersection(Rect2i(-output_offset, Vector2i(surface.width, surface.height)))
	if not area.has_area():
		return
	var source_delta := area.position - target
	var world_start := origin + source_delta
	var period_x: int = int(texture.width) - 64
	var period_y: int = int(texture.height)
	# Native view clamping keeps sampled world coordinates nonnegative.
	assert(world_start.x >= 0 and world_start.y >= 0 and period_x > 0)
	# 51BD00 span trimming and519A70 mask weights execute in the same surface
	# kernel; native acceleration retains the portable source-checked path.
	surface.blit_land(texture.pixels,int(texture.stride),period_x,period_y,
		mask.pixels,int(mask.stride),prepared.colors,prepared.mask_colors,area,source_delta,world_start,output_offset,bool(prepared.base))
