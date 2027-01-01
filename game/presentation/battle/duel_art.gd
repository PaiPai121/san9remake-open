extends RefCounted
## Original duel scenery, mounted fighters and stamina gauges.

const BitmapData = preload("res://scripts/original/bitmap_data.gd")
const IndexedBitmap = preload("res://scripts/original/indexed_bitmap.gd")
const Surface = preload("res://scripts/original/software_surface.gd")
const CloseUpArt = preload("res://presentation/battle/weapon_closeup_art.gd")
const Duel = preload("res://core/rules/duel_round.gd")
const Portraits = preload("res://presentation/campaign_portraits.gd")
const GRAPHICS := "G_Ikki.s9"
const PALETTES := "P_Ikki.s9"
const RIDER_FRAME_MS := 100
const FEINT_PARRY_POSE := 7
const FEINT_PARRY_SOUND := 144
const REPLACEMENT_FADE_MS := 1000
const CUTIN_FADE_MS := 25
const CUTIN_FADE_STEP := 32
const CUTIN_DURATION_MS := 800
const STAGGER_CUTIN := 27
const DIALOGUE_ORIGINS := [Vector2i(223, 470), Vector2i(283, 166)]

var _bitmaps := BitmapData.new()
var _bindings: Dictionary
var _portraits: Dictionary
var _graphics: Dictionary[int, Dictionary] = {}


func load_original() -> Error:
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://assets/original/art/duel-art.json"))
	if not data is Dictionary or data["version"] != 1:
		return ERR_FILE_CORRUPT
	var faces: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://imported/messages/art.json"))
	if not faces is Dictionary:
		return ERR_FILE_CORRUPT
	var error := _bitmaps.load_bundle()
	if error != OK:
		return error
	_bindings = data
	_portraits = faces["portraits"]
	return OK


func backdrop_record(terrain: int, season: int) -> int:
	var records: Array = _bindings["backdrop_terrain"]
	if terrain < 0 or terrain >= records.size():
		return int(_bindings["fallback_backdrop"])
	return int(records[terrain][season if season in [2, 3] else 0])


func backdrop_origin() -> Vector2i:
	var point: Array = _bindings["backdrop_origin"]
	return Vector2i(int(point[0]), int(point[1]))


func draw_backdrop(surface: Surface, terrain: int, season: int) -> void:
	var record := backdrop_record(terrain, season)
	var bitmap := graphic(record)
	CloseUpArt.draw_stage(surface, bitmap, backdrop_origin())


func rider_record(side: int, alternate: bool, pose: int) -> int:
	var rider: Dictionary = _bindings["riders"][side]
	return int(rider["alternate_records" if alternate else "records"][pose])


func rider_origin(side: int) -> Vector2i:
	var point: Array = _bindings["riders"][side]["origin"]
	return Vector2i(int(point[0]), int(point[1]))


func rider_contact(side: int) -> Vector2i:
	var point: Array = _bindings["riders"][side]["contact"]
	return Vector2i(int(point[0]), int(point[1]))


func approach_duration(side: int) -> float:
	return _approach_steps(side) * RIDER_FRAME_MS / 1000.0


func approach_position(side: int, step: int) -> Vector2i:
	var steps := _approach_steps(side)
	step = clampi(step, 0, steps)
	return (rider_origin(side) * (steps - step) + rider_contact(side) * step) / steps


func _approach_steps(side: int) -> int:
	return absi(rider_contact(side).x - rider_origin(side).x) * 10 / 60


static func replacement_mode(entering: bool, elapsed_ms: int) -> int:
	if elapsed_ms >= REPLACEMENT_FADE_MS:
		return 0 if entering else 1
	var time := elapsed_ms if entering else REPLACEMENT_FADE_MS - elapsed_ms
	return (255 * time / REPLACEMENT_FADE_MS << 8) | 2


func entrance_flourish(extended: bool) -> Dictionary:
	return _bindings["entrances"][int(extended)]


func opening_swing(outcome: int) -> Dictionary:
	return _bindings["opening_swings"][outcome - Duel.Outcome.HEAVY_HIT] if outcome >= Duel.Outcome.HEAVY_HIT else {}


static func feint_count(outcome: int, roll: Callable) -> int:
	if outcome >= Duel.Outcome.HEAVY_HIT or roll.call() != 0:
		return 0
	return 2 - int(roll.call() != 0)


static func feint_windup(alternate: bool) -> Vector2i:
	var variation := int(alternate)
	return Vector2i(5 - variation, (1 + variation) * RIDER_FRAME_MS)


func rider_pose_duration(side: int, pose: int) -> float:
	return int(_bindings["riders"][side]["frame_counts"][pose]) * RIDER_FRAME_MS / 1000.0


static func strike_windup(outcome: int, alternate_swing: bool) -> Vector3i:
	var variation := int(alternate_swing)
	var hold := (1 if outcome == Duel.Outcome.GUARD else 2) + variation
	var sound := 152
	if outcome == Duel.Outcome.GUARD:
		sound = 148
	elif outcome == Duel.Outcome.HIT:
		sound = 151 - variation
	return Vector3i(5 - variation, hold * RIDER_FRAME_MS, sound)


static func strike_impact(outcome: int, stamina: int, sound: int) -> Vector2i:
	if stamina == 0:
		return Vector2i(9, 145)
	return Vector2i(7 + int(outcome != Duel.Outcome.GUARD), sound)


func draw_rider(surface: Surface, side: int, alternate: bool, pose: int, frame: int, position: Vector2i, mode := 0) -> void:
	if mode == 1:
		return
	var rider: Dictionary = _bindings["riders"][side]
	_draw_strip_frame(surface, rider_record(side, alternate, pose), int(rider["frame_counts"][pose]), frame, position, mode)


func spectators() -> Array:
	return _bindings["spectators"]


func draw_spectator(surface: Surface, group: Dictionary, pose: int, tick: int, position: Vector2i, canvas: Image = null) -> void:
	var count := int(group["frame_counts"][pose])
	var record := int(group["records"][pose])
	if canvas == null:
		_draw_strip_frame(surface, record, count, tick % count, position)
		return
	var bitmap := graphic(record)
	if not bitmap.has("opaque"):
		_prepare_masked_strip(bitmap, Surface.Mode.HIGH_COLOR)
	var frame_size := Vector2i(bitmap["size"]) / Vector2i(count, 1)
	var area := Rect2i(Vector2i((tick % count) * frame_size.x, 0), frame_size)
	canvas.blit_rect_mask(bitmap["opaque"], bitmap["mask"], area, position)


func effect(kind: int) -> Dictionary:
	return _bindings["effects"][kind]


func draw_effect(surface: Surface, binding: Dictionary, side: int, elapsed_msec: int) -> void:
	var count := int(binding["count"])
	var frame := elapsed_msec / int(binding["frame_msec"])
	if frame >= count:
		return
	for origin: Array in binding["origins"][side]:
		_draw_strip_frame(surface, int(binding["record"]), count, frame,
			Vector2i(int(origin[0]), int(origin[1])), int(binding["mode"]))


static func wound_cutin(attacker: int, left_female: bool, right_female: bool) -> int:
	return 19 + attacker * 4 + int(left_female) * 2 + int(right_female)


static func hit_streak(previous: int, outcome: int, damage: int, attacker_stamina: int, target_stamina: int) -> int:
	return previous + 1 if outcome != Duel.Outcome.GUARD and damage > 0 and target_stamina < attacker_stamina else 0


static func stagger_cutin(streak: int, target_stamina: int) -> bool:
	return streak >= 3 and target_stamina > 0


static func cutin_interval(step: int, frame_count: int) -> int:
	return CUTIN_DURATION_MS / frame_count if step < frame_count else CUTIN_FADE_MS


static func cutin_sample(step: int, frame_count: int) -> Vector2i:
	var frame := mini(step, frame_count - 1)
	var fade_steps := maxi(0, step - frame_count)
	return Vector2i(frame, maxi(0, 255 - fade_steps * CUTIN_FADE_STEP))


func cutin(id: int) -> Dictionary:
	return _bindings["cutins"][str(id)]


func draw_cutin(surface: Surface, binding: Dictionary, sample: Vector2i) -> void:
	if sample.y == 0:
		return
	var source := _bitmaps.read_indexed_image("G_DynEff.s9", int(binding["frames"][sample.x]["record"]))
	var palette := _bitmaps.palette_quads("P_DynEff.s9", int(binding["palette"]))
	var size := Vector2i(int(source["width"]), int(source["height"]))
	CloseUpArt.draw_cutin(surface, {"size": size, "stride": source["stride"],
		"pixels": source["pixels"], "palette": palette}, sample.y)


func _draw_strip_frame(surface: Surface, record: int, count: int, frame: int, position: Vector2i, mode := 0) -> void:
	var bitmap := graphic(record)
	var size := Vector2i(bitmap["size"]) / Vector2i(count, 1)
	var stride := int(bitmap["stride"])
	var start := frame * size.x
	var end := start + (size.y - 1) * stride + size.x
	var pixels: PackedByteArray = bitmap["pixels"].slice(start, end)
	CloseUpArt.draw(surface, {"pixels": pixels, "stride": stride, "size": size, "palette": bitmap["palette"],
		"colors": bitmap.get_or_add("colors", {})}, position, mode, true)


func stamina_origin(side: int) -> Vector2i:
	var point: Array = _bindings["stamina_origins"][side]
	return Vector2i(int(point[0]), int(point[1]))


func panel_origin(side: int, part: String) -> Vector2i:
	var point: Array = _bindings["panels"][side][part]
	return Vector2i(int(point[0]), int(point[1]))


func panel_label(part: String) -> PackedByteArray:
	return String(_bindings["labels"][part]).hex_decode()


func draw_panel(surface: Surface, side: int, canvas: Image) -> void:
	var bitmap := graphic(int(_bindings["panels"][side]["record"]))
	var origin := panel_origin(side, "origin")
	if surface.has_native_pixels():
		CloseUpArt.draw(surface, bitmap, origin, 0x40, true)
		return
	var size: Vector2i = bitmap["size"]
	if not bitmap.has("opaque"):
		_prepare_masked_strip(bitmap, Surface.Mode.PALETTE_ALPHA_MMX)
	canvas.blit_rect_mask(bitmap["opaque"], bitmap["mask"], Rect2i(Vector2i.ZERO, size), origin)


func blend_panel_edges(words: PackedByteArray, width: int, side: int) -> void:
	var bitmap := graphic(int(_bindings["panels"][side]["record"]))
	var origin := panel_origin(side, "origin")
	var table: PackedInt32Array = bitmap["ramps"]
	for dot: Vector3i in bitmap["edges"]:
		var offset := ((origin.y + dot.y) * width + origin.x + dot.x) * 2
		var old := words.decode_u16(offset)
		var color := (table[dot.z + ((old >> 10) & 31)] & 0xfc00) \
			| (table[dot.z + ((old >> 5) & 31)] & 0x3e0) | (table[dot.z + (old & 31)] & 31)
		words.encode_u16(offset, color)


static func _prepare_masked_strip(bitmap: Dictionary, mode: Surface.Mode) -> void:
	# Spectators only have a color key. Panel edges also blend with the live field.
	var size: Vector2i = bitmap["size"]
	var stride: int = bitmap["stride"]
	var pixels: PackedByteArray = bitmap["pixels"]
	var table := CloseUpArt._palette_colors(bitmap["palette"], mode, 0)
	var edges: Array[Vector3i] = []
	var words := PackedByteArray()
	words.resize(size.x * size.y * 2)
	var mask := PackedByteArray()
	mask.resize(words.size())
	for y in size.y:
		for x in size.x:
			var color := table[pixels[y * stride + x]]
			if color >= 0:
				var offset := (y * size.x + x) * 2
				words.encode_u16(offset, color)
				mask[offset + 1] = 255
			elif color != -1:
				edges.append(Vector3i(x, y, -color))
	bitmap["opaque"] = Image.create_from_data(size.x, size.y, false, Image.FORMAT_RG8, words)
	bitmap["mask"] = Image.create_from_data(size.x, size.y, false, Image.FORMAT_LA8, mask)
	bitmap["edges"] = edges
	bitmap["ramps"] = table


func draw_dialogue(surface: Surface, side: int, columns: int) -> Vector2i:
	var position: Vector2i = DIALOGUE_ORIGINS[side]
	var first := 11 + side * 3
	if side == 1 and columns > 28:
		position.x += 336 - columns
	var text_origin := position + Vector2i(graphic(first)["size"].x, 20)
	position.x += _draw_dialogue_part(surface, first, position)
	for tile in maxi(28, columns) / 2:
		position.x += _draw_dialogue_part(surface, first + 1, position)
	_draw_dialogue_part(surface, first + 2, position)
	return text_origin


func _draw_dialogue_part(surface: Surface, record: int, position: Vector2i) -> int:
	var bitmap := graphic(record)
	CloseUpArt.draw(surface, bitmap, position, 0x40, true)
	return bitmap["size"].x


func read_portrait(state: GameState, id: int) -> IndexedBitmap:
	var binding: Dictionary = _portraits.get(str(id), {})
	if binding.is_empty():
		return null
	var source := _bitmaps.read_indexed_image(binding["member"], int(binding["image_index"]))
	var bounds: Array = binding["crop"]
	var crop := Rect2i(int(bounds[0]), int(bounds[1]), int(bounds[2]), int(bounds[3]))
	var face := IndexedBitmap.new(crop.size, true)
	face.copy_original(source, crop, Vector2i.ZERO)
	var palette: Dictionary = Portraits.alternates(state).get(str(id), binding)
	face.clone_original_palette(_bitmaps.palette_quads(palette["palette_member"], int(palette["palette_index"])))
	return face


static func stamina_crop(side: int, stamina: int, size: Vector2i) -> Rect2i:
	var width := maxi(1, size.x * stamina / Duel.MAX_STAMINA) if stamina > 0 else 0
	var left := size.x - width if side == 0 else 0
	return Rect2i(left, 0, width, size.y)


static func stamina_after_ticks(before: int, target: int, ticks: int) -> int:
	var step := maxi(1, absi(target - before) * 10 / Duel.MAX_STAMINA)
	var movement := step * ticks
	return before + clampi(target - before, -movement, movement)


func draw_stamina(surface: Surface, side: int, stamina: int, trailing_stamina: int) -> void:
	var bitmap := graphic(9 + side)
	_paint_stamina(surface, bitmap, stamina_origin(side), side, stamina, trailing_stamina)


func draw_stamina_on_canvas(canvas: Image, side: int, stamina: int, trailing_stamina: int) -> void:
	var bitmap := graphic(9 + side)
	var area := Rect2i(stamina_origin(side), bitmap["size"])
	var background := canvas.get_region(area).get_data()
	# The trailing bar is translucent. Even at unchanged stamina it must be
	# repainted if a rider or flash changes the pixels behind the gauge.
	var levels := Vector2i(stamina, trailing_stamina)
	if bitmap.get("levels") != levels or bitmap["background"] != background:
		var strip := Surface.new(area.size, false)
		OriginalImage.restore_rgb555(strip, background)
		_paint_stamina(strip, bitmap, Vector2i.ZERO, side, stamina, trailing_stamina)
		bitmap["levels"] = levels
		bitmap["background"] = background
		bitmap["gauge"] = Image.create_from_data(area.size.x, area.size.y, false, Image.FORMAT_RG8, strip.words)
	canvas.blit_rect(bitmap["gauge"], Rect2i(Vector2i.ZERO, area.size), area.position)


static func _paint_stamina(surface: Surface, bitmap: Dictionary, origin: Vector2i, side: int, stamina: int, trailing_stamina: int) -> void:
	_draw_stamina_fill(surface, bitmap, origin, stamina_crop(side, trailing_stamina, bitmap["size"]), 0xcc02)
	_draw_stamina_fill(surface, bitmap, origin, stamina_crop(side, stamina, bitmap["size"]), 0x40)


static func _draw_stamina_fill(surface: Surface, bitmap: Dictionary, origin: Vector2i, crop: Rect2i, mode: int) -> void:
	if crop.size.x == 0:
		return
	var stride := int(bitmap["stride"])
	var pixels: PackedByteArray = bitmap["pixels"].slice(crop.position.x, (crop.size.y - 1) * stride + crop.end.x)
	CloseUpArt.draw(surface, {"pixels": pixels, "stride": stride, "size": crop.size, "palette": bitmap["palette"],
		"colors": bitmap.get_or_add("colors", {})}, origin + crop.position, mode, true)


func clear_frames() -> void:
	_graphics.clear()
	_bitmaps.clear_cache()


func graphic(record: int) -> Dictionary:
	if not _graphics.has(record):
		var binding: Dictionary = _bindings["images"][record]
		var bitmap := _bitmaps.read_indexed_image(GRAPHICS, record)
		var palette := _bitmaps.palette_quads(PALETTES, int(binding["palette"]))
		_graphics[record] = {"pixels": bitmap["pixels"], "stride": int(bitmap["stride"]),
			"size": Vector2i(int(bitmap["width"]), int(bitmap["height"])),
			"palette": palette}
	return _graphics[record]
