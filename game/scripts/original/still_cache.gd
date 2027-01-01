class_name San9StillCache
extends RefCounted
## Original421E50/421E70/421EB0/421EE0/423860/4239E0.
## Slot tags are source state, not evidence that a failed image load succeeded.

const DEFAULT_RULES := "res://assets/original/art/menu-assets.json"
var rules: Dictionary = {}
var bitmaps: RefCounted
var ids := PackedInt32Array()
var ages := PackedInt32Array()
var last_error: String = ""
var _loaded: Array[Dictionary] = []


func _init(original_art: RefCounted) -> void:
	bitmaps = original_art
	reset()


func load_rules(path: String = DEFAULT_RULES) -> Error:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not parsed is Dictionary or int(parsed.get("format_version", 0)) != 1:
		last_error = "Missing original CityInfo asset rules"
		return ERR_FILE_CORRUPT
	rules = parsed
	reset()
	return OK


func reset() -> void:
	#421E50: separate32-bit arrays; empty ID is -1, not zero.
	ids.resize(8)
	ids.fill(-1)
	ages.resize(8)
	ages.fill(0)
	_loaded.resize(8)
	for slot in range(8):
		_loaded[slot] = {}
	last_error = ""


func request_city(raw_city_id: int) -> Dictionary:
	if rules.is_empty():
		last_error = "Original Still rules are not loaded"
		return {"error": ERR_UNCONFIGURED, "message": last_error}
	#4239E0 clamps invalid city IDs before scanning the second source column.
	var city := raw_city_id
	if city < 0 or city >= 45:
		city = 0
	for row: Array in rules["city_still_rows"]:
		if int(row[1]) == city:
			if int(row[0]) == -1:
				return {"error": ERR_DOES_NOT_EXIST, "city_id": city, "slot": -1, "graphic_id": -1}
			var result := request_still(int(row[0]))
			result["city_id"] = city
			result["requested_city_id"] = raw_city_id
			return result
	return {"error": ERR_DOES_NOT_EXIST, "city_id": city, "slot": -1, "graphic_id": -1}


func request_still(still_id: int) -> Dictionary:
	# Public423860 entry also preserves the PK-library branch for actual callers.
	if rules.is_empty():
		last_error = "Original Still rules are not loaded"
		return {"error": ERR_UNCONFIGURED, "message": last_error}
	var slot := _lookup(still_id)
	var hit := slot != -1
	if not hit:
		slot = _choose_slot()
		_loaded[slot] = _load_slot(slot, still_id)
	#423860 does this even when the underlying original loader returned zero.
	_touch(slot, still_id)
	var result: Dictionary = _loaded[slot].duplicate()
	result["slot"] = slot
	result["graphic_id"] = int(rules["still_slots"][slot]["graphic_id"])
	result["still_id"] = still_id
	result["hit"] = hit
	# A raw -1 request may hit an empty original slot. Keep its source tag/age
	# behavior, but never manufacture loaded pixels for that unbacked slot.
	if not result.has("error"):
		result["error"] = ERR_DOES_NOT_EXIST
		result["message"] = "Original cache tag has no loaded backing"
	last_error = str(result.get("message", ""))
	return result


func _lookup(still_id: int) -> int:
	for slot in range(8):
		if ids[slot] == still_id:
			ages[slot] = 0
			return slot
	return -1


func _choose_slot() -> int:
	var chosen := 0
	var maximum := 0
	for slot in range(8):
		if ids[slot] == -1:
			return slot
		if ages[slot] > maximum:
			maximum = ages[slot]
			chosen = slot
	return chosen


func _touch(slot: int, still_id: int) -> void:
	ids[slot] = still_id
	ages[slot] = 0
	for other in range(8):
		if ids[other] != -1 and ids[other] != still_id:
			ages[other] = (ages[other] + 1) & 0x7fff


func _load_slot(slot: int, still_id: int) -> Dictionary:
	var base_count := int(rules["still_cache"]["base_image_count"])
	var member := "G_Still.s9" if still_id < base_count else "G_StilPK.s9"
	var index := still_id if still_id < base_count else still_id - base_count
	var descriptor: Dictionary = rules["still_slots"][slot]
	var library: Dictionary = rules["still_libraries"][member]
	var binding := descriptor.duplicate()
	binding.merge({"member": member, "image_index": index,
		"requested_graphic_id": int(descriptor["graphic_id"]),
		"palette_member": member, "palette_index": index,
		"source_member": library["source_member"], "source_sha256": library["source_sha256"],
		"palette_source_member": library["source_member"], "palette_source_sha256": library["source_sha256"]})
	var result := {"error": OK, "member": member, "image_index": index,
		"palette_index": index, "palette_id": int(descriptor["palette_id"]), "binding": binding}
	#BitmapData is the actual source-record/CLUT hash and header verifier.
	if bitmaps == null or bitmaps.metadata.is_empty():
		result["error"] = ERR_UNCONFIGURED
		result["message"] = "Original art bundle is not loaded"
		return result
	if index < 0 or index >= bitmaps.image_count(member) or index >= bitmaps.palette_count(member):
		result["error"] = ERR_INVALID_PARAMETER
		result["message"] = "Original Still index is outside its source member"
		return result
	#422240 loads the palette before the image. Do not return a previous slot's
	# pixels as this request's successful image after either actual read fails.
	var palette: PackedByteArray = bitmaps.palette_quads(member, index)
	var palette_error: String = bitmaps.last_error if palette.is_empty() else ""
	var image: Dictionary = bitmaps.read_indexed_image(member, index)
	if palette.is_empty() or image.is_empty():
		result["error"] = ERR_FILE_CORRUPT
		result["message"] = palette_error if not palette_error.is_empty() else str(bitmaps.last_error)
		return result
	result["image"] = image
	result["palette"] = palette
	return result
