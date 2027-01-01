class_name San9StartupData
extends RefCounted
## Source-bound title/startup resources and original sprite/button arithmetic.
## No substitute images, Unicode labels, default skins or guessed control metrics.

const DEFAULT_RULES := "res://assets/original/art/startup-rules.json"
const Surface = preload("res://scripts/original/software_surface.gd")
var rules: Dictionary = {}
var last_error: String = ""


func load_rules(path: String = DEFAULT_RULES) -> Error:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not parsed is Dictionary or int(parsed.get("format_version", 0)) != 1:
		return ERR_FILE_UNRECOGNIZED
	rules = parsed
	return OK


func resource_ref(graphic_id: int) -> Dictionary:
	var base: int = (graphic_id & 0xffff) if graphic_id & 0x80000000 else graphic_id
	if not rules["resources"].has(str(base)):
		return {}
	var result: Dictionary = rules["resources"][str(base)].duplicate()
	result["requested_graphic_id"] = graphic_id
	return result


func menu_controls() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var table: Dictionary = rules["tables"]["menu_controls"]
	for i in range(table["values"].size()):
		var r: Array = table["values"][i]
		var extent: int = int(r[4])
		result.append({"command_id": int(r[1]), "style_u32": int(r[0]),
			"rect": Rect2i(int(r[2]), int(r[3]), extent & 0xffff, extent >> 16),
			"graphic_id": 3627 + i, "source_va": int(str(table["va"]).hex_to_int()) + i * 32,
			"source_record": r.duplicate()})
	return result


static func request_rect(request_id: int, descriptor: int, size: Vector2i) -> Rect2i:
	# San9PK5BDAF0: signed request alone enables1-based component cropping.
	var result := Rect2i(Vector2i.ZERO, size)
	if (request_id & 0x80000000) == 0:
		return result
	var column: int = (request_id >> 16) & 255
	var row: int = (request_id >> 24) & 127
	if column != 0:
		var columns: int = (descriptor >> 16) & 255
		result.position.x = int((column - 1) * size.x / columns)
		result.size.x = int(size.x / columns)
	if row != 0:
		var rows: int = (descriptor >> 24) & 127
		result.position.y = int((row - 1) * size.y / rows)
		result.size.y = int(size.y / rows)
	return result


static func cell_rect(size: Vector2i, rows: int, columns: int, frame: int) -> Rect2i:
	# 5BC000/5BC040 integer division; 5BBE70 row-major ordinal;5BBD90.
	var cell := Vector2i(int(size.x / columns), int(size.y / rows))
	return Rect2i(Vector2i(frame % columns, int(frame / columns)) * cell, cell)


static func button_state(flags: int) -> int:
	# San9PK428260: eight-state font/effect table index, not frame ordinal.
	return (flags & 1) | (2 if flags & 2 else 0) | (4 if flags & 4 else 0)


static func button_category(flags: int) -> int:
	# San9PK428230: separate interaction category used by the native control.
	if flags & 4:
		return 4 if flags & 8 else 3
	if flags & 2:
		return 2
	return 1 if flags & 9 else 0


static func button_frame(flags: int) -> int:
	# 427D90 initializes C8=33332210;428130/428160 select a state nibble.
	return (0x33332210 >> (button_state(flags) * 4)) & 15


static func advance_linear(frame: int, steps: int, count: int, remaining_loops: int) -> Dictionary:
	# Original53DA30→53D810. Negative loop counters keep running indefinitely.
	var next: int = frame + steps
	var loops: int = int(next / count)
	if loops > 0:
		next %= count
		if remaining_loops > 0:
			remaining_loops = maxi(remaining_loops - loops, 0)
		if remaining_loops == 0:
			return {"frame": next, "remaining_loops": 0, "alive": false}
	return {"frame": next, "remaining_loops": remaining_loops, "alive": true}


func hit_command(bitmaps, command: Dictionary, position: Vector2i) -> bool:
	#5B9640→5BF1D0→428020→5BB8E0 for the original8bpp button path.
	# Hit compares raw index with this+34=0; drawing compares full CLUT quads.
	if (int(command["mode"]) & 1) != 0 or int(command.get("draw_order",0)) < 0:
		return false
	var ref := resource_ref(int(command["graphic_id"]))
	if ref.is_empty():ref=bitmaps.resource_ref(int(command["graphic_id"])) #Same native global registry, including verifiedMMap.
	if ref.is_empty():
		return false
	var source: Dictionary = bitmaps.read_indexed_image(str(ref["member"]),int(ref["image_index"]))
	if source.is_empty():
		return false
	var rect := request_rect(int(command["graphic_id"]),int(ref["descriptor_u32"]),Vector2i(int(source["width"]),int(source["height"])))
	if command.has("columns"):
		var cell := cell_rect(rect.size,int(command["rows"]),int(command["columns"]),int(command["frame"]))
		cell.position += rect.position
		rect = cell
	var local: Vector2i = position - Vector2i(command["position"])
	if not Rect2i(Vector2i.ZERO,rect.size).has_point(local):
		return false
	var pixel: Vector2i = rect.position + local
	var indices: PackedByteArray = source["pixels"]
	return indices[pixel.y*int(source["stride"])+pixel.x] != 0


func draw_command(surface, bitmaps, command: Dictionary, clip: Rect2i, use_mmx: bool) -> Error:
	# Original5BBEE0 intersection and5BD650 modes0/40/8004, key0.
	# 8004→5BCCE0→IAT5FF284=BitBltKBMPAddblendAlpha, amount128.
	# Its MMX/scalar source instruction comparison is addblend-conformance.json.
	var mode: int = int(command["mode"])
	if mode != 0 and mode != 0x40 and mode != 0x8004:
		last_error = "Original startup draw mode unresolved: " + String.num_int64(mode, 16)
		return ERR_UNAVAILABLE
	var ref := resource_ref(int(command["graphic_id"]))
	if ref.is_empty():
		# Common165..167 help components use the separately recovered original
		# Common bank descriptors. This is source mapping, not a guessed fallback.
		ref = bitmaps.resource_ref(int(command["graphic_id"]))
	if ref.is_empty():
		last_error = "Original startup resource has no source mapping"
		return ERR_DOES_NOT_EXIST
	var source: Dictionary = bitmaps.read_indexed_image(str(ref["member"]), int(ref["image_index"]))
	if source.is_empty():
		return ERR_FILE_CORRUPT
	var full_size := Vector2i(int(source["width"]), int(source["height"]))
	var source_rect := request_rect(int(command["graphic_id"]), int(ref["descriptor_u32"]), full_size)
	if command.has("columns"):
		var cell := cell_rect(source_rect.size, int(command["rows"]), int(command["columns"]), int(command["frame"]))
		cell.position += source_rect.position
		source_rect = cell
	var destination: Vector2i = command["position"]
	var visible := Rect2i(destination, source_rect.size).intersection(clip).intersection(Rect2i(Vector2i.ZERO, Vector2i(surface.width, surface.height)))
	if not visible.has_area():
		return OK
	var start := source_rect.position + visible.position - destination
	var pixels: PackedByteArray = source["pixels"]
	var source_stride := int(source["stride"])
	var offset := start.y * source_stride + start.x
	var cropped := pixels.slice(offset,offset+(visible.size.y-1)*source_stride+visible.size.x)
	#591E90 updates the real MMap CLUT in memory. A source-backed mutable
	#CLUT is explicit in those commands; ordinary assets keep their raw table.
	var quads: PackedByteArray = command["palette_quads"] if command.has("palette_quads") else bitmaps.palette_quads(str(ref["member"]), int(ref["palette_index"]))
	var kernel: int = Surface.Mode.HIGH_COLOR
	var amount: int = 255
	if mode == 0x40:
		kernel = Surface.Mode.PALETTE_ALPHA_MMX if use_mmx else Surface.Mode.PALETTE_ALPHA_SCALAR
	elif mode == 0x8004:
		kernel = Surface.Mode.ADD_BLEND_ALPHA_MMX if use_mmx else Surface.Mode.ADD_BLEND_ALPHA_SCALAR
		amount = 128
	surface.blit_indexed(cropped, source_stride, visible.size, quads, visible.position, kernel, 0, false, amount)
	return OK
