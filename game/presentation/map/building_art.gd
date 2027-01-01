class_name BuildingArt
extends RefCounted
## Chooses the original sprite parts for a city or facility and where they go.
## Rules follow the original building renderer: a template per building type,
## damage state and (for cities) surroundings; some parts grow with city size.

## Sprite blend modes.
enum Blend { OPAQUE, ALPHA, ADDITIVE }
enum Emission { COMBAT = 1, FIRE = 2 }

const SpriteCrop := preload("res://scripts/original/startup_data.gd")
const EMISSION_FRAME_MS := 100
const CONSTRUCTION_PREVIEW_TEMPLATES := [42, 47, 52, 57, 61, 65, 70, 75, 80, 85, 90]

class Part:
	var graphic: int
	var position: Vector2i  # top-left, map pixels
	var draw_order: int
	var blend: Blend
	var body: bool  # highlighted when the building is selected
	# Non-body parts ignore input except the two pieces of a compound flag.
	var pick_bounds := Rect2i()
	var dim_in_fog := false
	var grid := Vector2i.ONE  # animation sheet columns x rows
	var frame := 0
	var flag := false
	var guard := false
	var emission := false

## Flags fly from fixed points on each building. Their direction follows the
## season's wind; each flag starts at a random phase of its 4-frame loop.
const NEUTRAL_FLAG_COLOR := 50
const FLAG_SIZE := Vector2i(68, 52)
const GARRISON_ARROW_OFFSETS := [
	[[82, -90], [158, -39], [82, -6], [0, 43], [-82, -8], [-157, -37], [-82, -91], [0, -113]],
	[[78, -91], [157, -45], [82, -6], [0, 45], [-79, -11], [-157, -40], [-78, -86], [0, -119]],
	[[78, -91], [157, -39], [82, -1], [0, 41], [-79, -11], [-157, -39], [-84, -82], [0, -115]],
	[[46, -34], [82, -9], [52, 9], [0, 32], [-48, 13], [-82, -9], [-43, -36], [0, -56]],
	[[52, -50], [51, -37], [11, -37], [-24, -2], [-48, 0], [-37, -17], [0, -48], [32, -52]],
	[[0, -48], [37, -17], [0, 48], [24, -2], [-11, -37], [-51, -37], [-49, -49], [-33, -52]],
	[[-80, -4], [-64, -24], [-14, -57], [44, -76], [83, -83], [67, -67], [19, -34], [-41, -14]],
	[[17, -54], [65, -23], [80, -2], [44, -11], [-16, -39], [-67, -67], [-83, -83], [-44, -76]],
	[[0, 0], [0, 0], [0, 0], [0, 0], [0, 0], [0, 0], [0, 0], [0, 0]],
	[[44, -44], [91, -22], [51, 0], [0, 24], [-47, 4], [-91, -22], [-42, -46], [0, -64]],
	[[17, -37], [17, -37], [17, -37], [17, -37], [17, -37], [17, -37], [17, -37], [17, -37]],
	[[48, -49], [95, -19], [48, 2], [0, 27], [-51, 2], [-96, -21], [-46, -51], [0, -67]],
]

var _flag_anchors: Array
var _flag: Dictionary

var _template_bases: Array
var _templates: Array
var _type_class: Array
var _class_damage_steps: Array
var _type_max_durability: Array
var _guards: Dictionary
var _indexed_textures: Dictionary[int, Texture2D] = {}
var _indexed_art: San9BitmapData
var _map_art_index: San9MapActors
var _emissions := San9MapEmissions.new(null, San9Calc.new())


func _init(rules: Dictionary) -> void:
	_template_bases = rules["template_bases"]
	_templates = rules["templates"]
	_type_class = rules["type_class"]
	_class_damage_steps = rules["class_damage_steps"]
	_type_max_durability = rules["type_max_durability"]
	_flag_anchors = rules["flag_anchors"]
	_flag = rules["flag"]
	_guards = JSON.parse_string(FileAccess.get_file_as_string("res://imported/map/garrison-guard-art.json"))


func type_class(building_type: int) -> int:
	return int(_type_class[building_type])


static func counter_arrow_origins(building_type: int, environment: int, anchor: Vector2i, heading: int) -> Array[Vector2i]:
	var row := building_type + 2
	if building_type == 0:
		row = 2 if environment == 1 else 0 if environment == 2 else 1
	var origins: Array[Vector2i] = []
	for shot in 8:
		var direction := (heading + shot % 3 + 7) % 8
		var offset := _vec(GARRISON_ARROW_OFFSETS[row][direction]) if row < GARRISON_ARROW_OFFSETS.size() else Vector2i.ZERO
		origins.append(anchor + offset)
	return origins


func flag_frame_ms() -> int:
	return int(_flag["frame_ms"])


func flag_shadow_position(anchor: Vector2i) -> Vector2i:
	return anchor + _vec(_flag["shadow_offset"])


## Palette blending needs the unquantized source RGB and the original alpha.
func palette_texture(graphic: int) -> Texture2D:
	return _indexed_texture(graphic, Blend.ALPHA)


func _indexed_texture(graphic: int, blend: Blend) -> Texture2D:
	if _indexed_textures.has(graphic):
		return _indexed_textures[graphic]
	_load_indexed_art()
	var binding := _map_art_index.resource_ref(graphic)
	var source := _indexed_art.read_indexed_image(binding["member"], binding["image_index"])
	var palette := _indexed_art.palette_quads(binding["palette_member"], binding["palette_index"])
	var full_size := Vector2i(source["width"], source["height"])
	var crop := SpriteCrop.request_rect(graphic, int(binding["descriptor_u32"]), full_size)
	var stride := int(source["stride"])
	var indices: PackedByteArray = source["pixels"]
	var image := OriginalImage.palette_alpha_image(indices, stride, crop, palette) if blend == Blend.ALPHA \
		else OriginalImage.indexed_to_rgba(indices, stride, crop, palette, false, blend == Blend.ADDITIVE)
	var texture := ImageTexture.create_from_image(image)
	_indexed_textures[graphic] = texture
	return texture


func _load_indexed_art() -> void:
	if _indexed_art == null:
		_indexed_art = San9BitmapData.new()
		_map_art_index = San9MapActors.new(null, _indexed_art)
		var art_error := _indexed_art.load_bundle()
		var index_error := _map_art_index.load_rules()
		assert(art_error == OK and index_error == OK, "Cannot open the original map palettes")


func unit_animation_rules() -> Dictionary:
	_load_indexed_art()
	return _map_art_index.rules["unit_animation_rules"]


func status_icon(military_status: int, kind: int, mobile: bool) -> Dictionary:
	var status := int(unit_animation_rules()["status_map"][military_status])
	var rules: Dictionary = _map_art_index.rules["status_icon_rules"]
	var offsets: Array = rules["unit_offsets"] if mobile else rules["building_offsets"]
	var offset := _vec(offsets[kind] if kind >= 0 and kind < offsets.size() else rules["fallback_offset"])
	var sequence := PackedInt32Array(rules["frame_sequence"] if status in [0, 1, 4] else [0, 1, 2, 3])
	var graphic := int(rules["graphics"][status])
	return {"texture": _indexed_texture(graphic, Blend.ADDITIVE), "offset": offset, "frames": sequence}


func army_city_area_marker(size: int) -> Dictionary:
	_load_indexed_art()
	var row: Array = _map_art_index.rules["unit_layer5"][size - 4]
	return {"texture": _indexed_texture(int(row[0]), Blend.ADDITIVE), "offset": Vector2i(int(row[1]), int(row[2]))}


## The original sortie picker's map icon: crossed weapons for attack targets,
## the yellow down arrow for other targets. Both are four-frame strips.
func target_marker(kind: String) -> Dictionary:
	_load_indexed_art()
	for marker: Dictionary in _map_art_index.rules["target_marker_rules"]["markers"]:
		if String(marker["kind"]) == kind:
			return {"texture": _indexed_texture(int(marker["graphic_id"]), Blend.ALPHA),
				"columns": int(marker["columns"]), "frame_ms": int(marker["frame_ms"])}
	return {}


func target_marker_building_offset(type_index: int) -> Vector2i:
	_load_indexed_art()
	var offsets: Array = _map_art_index.rules["target_marker_rules"]["building_offsets"]
	return _vec(offsets[type_index]) if type_index >= 0 and type_index < offsets.size() else Vector2i.ZERO


func target_marker_unit_offset() -> Vector2i:
	_load_indexed_art()
	return _vec(_map_art_index.rules["target_marker_rules"]["unit_offset"])


func army_battle_effect(kind: int) -> Dictionary:
	_load_indexed_art()
	var rules: Dictionary = _map_art_index.rules["unit_layer3"]
	var group := int(rules["type_groups"][kind])
	var placement: Dictionary = rules["groups"][group]
	var naval := group >= 2
	return {"texture": _indexed_texture(5634 if naval else 5638, Blend.ADDITIVE if naval else Blend.ALPHA), "naval": naval,
		"rows": placement["rows"], "foreground_start": placement["threshold"]}


func sabotage_texture() -> Texture2D:
	return _indexed_texture(5614, Blend.ADDITIVE)


func march_dust_texture() -> Texture2D:
	return _indexed_texture(5635, Blend.OPAQUE)


## Flag parts for one building. Each returned flag is an Array[Part] whose
## animated parts all advance together; `phase` picks the start frame (0..3).
func flags(building_type: int, durability: int, under_construction: bool, environment: int,
		anchor: Vector2i, season: int, color: int, emblem: int, rng: RandomNumberGenerator) -> Array:
	var result: Array = []
	var template := _template_index(building_type, durability, under_construction, environment)
	if template < 0:
		return result
	var direction := 1 if season <= 1 else 5
	for offset: Array in _flag_anchors[template]:
		var position := anchor + Vector2i(int(offset[0]), int(offset[1]))
		var order := anchor.y + 30100
		var frame := direction * 4 + rng.randi_range(0, 3)
		result.append(flag_parts(position, order, color, emblem, frame))
	return result


func flag_parts(position: Vector2i, order: int, color: int, emblem: int, frame: int) -> Array[Part]:
	var direction := frame / 4
	var parts: Array[Part] = []
	var shadow := _flag_part(int(_flag["shadow_graphic"]), flag_shadow_position(position), order, Blend.OPAQUE)
	var body := _flag_part(int(_flag["body_graphic_base"]) + color, position + _vec(_flag["direction_offsets"][direction]), order, Blend.OPAQUE)
	body.grid = _vec(_flag["body_grid"])
	body.frame = frame
	shadow.pick_bounds = Rect2i(position - shadow.position, FLAG_SIZE)
	body.pick_bounds = Rect2i(position - body.position, FLAG_SIZE)
	var shadow_last := int(_flag["shadow_after_body"][direction]) != 0
	if not shadow_last:
		parts.append(shadow)
	parts.append(body)
	var emblem_row := int(_flag["emblem_rows"][direction])
	if emblem >= 0 and emblem < int(_flag["emblem_count"]) and emblem_row >= 0:
		var bank := int(_flag["emblem_bank_by_color"][color])
		var mark := _flag_part(int(_flag["emblem_graphic_bases"][bank]) + emblem, body.position, order, Blend.ALPHA)
		mark.grid = _vec(_flag["emblem_grid"])
		mark.frame = emblem_row * 4 + frame % 4
		parts.append(mark)
	if shadow_last:
		parts.append(shadow)
	for part in parts:
		part.flag = true
	return parts


func _flag_part(graphic: int, position: Vector2i, order: int, blend: Blend) -> Part:
	var part := Part.new()
	part.graphic = graphic
	part.position = position
	part.draw_order = order
	part.blend = blend
	part.body = false
	return part


static func _vec(value: Array) -> Vector2i:
	return Vector2i(int(value[0]), int(value[1]))


## Parts for one building whose ground point is `anchor`.
## size_value: for cities the larger of commerce and agriculture, else 0.
func parts(building_type: int, durability: int, under_construction: bool,
		environment: int, size_value: int, anchor: Vector2i) -> Array[Part]:
	var result: Array[Part] = []
	var template := _template_index(building_type, durability, under_construction, environment)
	if template < 0:
		return result
	var variant := size_variant(size_value)
	for row: Dictionary in _templates[template]:
		var part := Part.new()
		var grows := bool(row["size_variant"])
		part.graphic = int(row["graphic"]) + (variant if grows else 0)
		part.position = anchor + Vector2i(int(row["offset"][0]), int(row["offset"][1]))
		part.draw_order = part.position.y + int(row["order_bias"]) + 30000
		part.blend = Blend.OPAQUE
		part.dim_in_fog = not bool(row["overlay"])
		part.body = true
		if bool(row["overlay"]):
			part.blend = Blend.ALPHA
			part.body = false
			if not grows:
				part.draw_order = part.position.y + 10000
		elif grows:
			part.draw_order -= 10
		elif bool(row["ground"]):
			part.draw_order = 1
			part.body = false
		result.append(part)
	return result


func construction_preview_parts(building_type: int) -> Array[Part]:
	var result: Array[Part] = []
	for row: Dictionary in _templates[CONSTRUCTION_PREVIEW_TEMPLATES[building_type - 6]]:
		if row["overlay"] or row["ground"]:
			continue
		var part := Part.new()
		part.graphic = int(row["graphic"])
		part.position = _vec(row["offset"])
		result.append(part)
	return result


static func size_variant(value: int) -> int:
	return 0 if value < 301 else (2 if value > 600 else 1)


func emission_mask(kind: int, durability: int, construction: bool, combat: bool) -> int:
	if kind < 0 or kind >= _template_bases.size():
		return 0
	var fire := _damage_state(kind, durability) == 0 and (not construction or combat)
	return (Emission.COMBAT if combat else 0) | (Emission.FIRE if fire else 0)


func emission_parts(kind: int, template: int, size: int, flat: Vector2i, raised_y: int,
		mask: int, month: int, morale: int, location: int) -> Array[Part]:
	var parts: Array[Part] = []
	if mask == 0:
		return parts
	_load_indexed_art()
	var rules: Dictionary = _map_art_index.rules["building_emission_rules"]
	var base_order := raised_y + 30000
	var behind := base_order - 1
	var ahead := base_order + 1
	for row: Dictionary in _templates[template]:
		var order := base_order + int(row["order_bias"])
		behind = mini(behind, order - 1)
		ahead = maxi(ahead, order + 1)
	var seed := month + morale + location
	var commands: Array[Dictionary] = []
	if (mask & Emission.COMBAT) != 0:
		for source: Dictionary in rules["layer3"][kind]:
			var order := ahead if int(source["order_side"]) == 1 else behind
			commands.append_array(_emissions.emit_rows(0, source, flat, order, seed, 25, location))
	if (mask & Emission.FIRE) != 0:
		if size == 2 or seed % 2 != 0:
			commands.append_array(_emissions.emit_rows(1, rules["layer4_mode1"][kind], flat, ahead, seed, 50, location))
		if size == 2 or seed % 2 == 0:
			commands.append_array(_emissions.emit_rows(2, rules["layer4_mode2"][kind], flat, ahead, seed, 50, location))
	for command: Dictionary in commands:
		var part := _flag_part(command["graphic_id"], command["position"], command["draw_order"], Blend.ALPHA)
		part.grid = Vector2i(command["columns"], command["rows"])
		part.frame = command["frame"]
		part.emission = true
		parts.append(part)
	return parts


func guard_parts(building_type: int, durability: int, under_construction: bool,
		environment: int, anchor: Vector2i) -> Array[Part]:
	var parts: Array[Part] = []
	var template := _template_index(building_type, durability, under_construction, environment)
	if template < 0:
		return parts
	for row: Array in _guards["templates"][template]["rows"]:
		var part := Part.new()
		part.graphic = int(_guards["graphics"][int(row[3])])
		part.position = anchor + Vector2i(int(row[0]), int(row[1]))
		part.draw_order = anchor.y + 30000 + int(row[2])
		part.blend = Blend.OPAQUE
		part.guard = true
		part.grid = Vector2i(int(_guards["frames"]), 1)
		parts.append(part)
	return parts


func guard_graphics() -> PackedInt32Array:
	return PackedInt32Array(_guards["graphics"])


func guard_frame_ms() -> int:
	return int(_guards["frame_ms"])


func _template_index(building_type: int, durability: int, under_construction: bool, environment: int) -> int:
	if building_type < 0 or building_type >= _template_bases.size():
		return -1
	var index := int(_template_bases[building_type])
	if under_construction:
		return index
	index += 1 + _damage_state(building_type, durability)
	if building_type == 0:
		# Cities have five damage states for each of three surroundings.
		index += 5 * (2 if environment == 1 else (0 if environment == 2 else 1))
	return index


func _damage_state(building_type: int, durability: int) -> int:
	var maximum := int(_type_max_durability[building_type])
	if int(_class_damage_steps[int(_type_class[building_type])]) == 4:
		if durability < maximum * 20 / 100:
			return 0
		if durability < maximum * 40 / 100:
			return 1
		return 3 if durability >= maximum * 60 / 100 else 2
	if durability < maximum * 20 / 100:
		return 0
	return 2 if durability >= maximum * 60 / 100 else 1
