class_name San9MapActors
extends RefCounted
## Original map actor component commands. Terrain is handled by map_compositor.
## Native52E9C0/531190; source tables retained in actors.json, not a new atlas.
## A building snapshot is the real120-byte52E4F0 output. Other actor layers
## have separate original builders; this class does not invent missing layers.

const DEFAULT_RULES := "res://assets/original/map/actors.json"
const Crop = preload("res://scripts/original/startup_data.gd")
const Calc = preload("res://scripts/original/san_calc.gd")
const PathData = preload("res://scripts/original/path_data.gd")
const BuildingActor = preload("res://scripts/original/map_building_actor.gd")
const UnitSprite = preload("res://scripts/original/unit_sprite.gd")
const SeparationEffect = preload("res://scripts/original/map_separation_effect.gd")
const FlagActor = preload("res://scripts/original/map_flag_actor.gd")
const BitmapActor = preload("res://scripts/original/map_bitmap_actor.gd")
const AuxUnitActor = preload("res://scripts/original/map_aux_unit_actor.gd")
const UnitBackdropActor = preload("res://scripts/original/map_unit_backdrop_actor.gd")
const UnitMovementActor = preload("res://scripts/original/map_unit_movement_actor.gd")
const CLASSES: Array[int] = [0, 1, 2, 2, 2, 2, 3, 4, 5, 6, 7, 7, 8, 8, 9, 9, 10]
var rules: Dictionary = {}
var last_error: String = ""
var grid: RefCounted
var bitmap_data: RefCounted
var _pairs: Dictionary = {}
var _pair_locations: Dictionary = {}


func _init(original_grid: RefCounted, original_art: RefCounted) -> void:
	grid = original_grid
	bitmap_data = original_art


func load_rules(path: String = DEFAULT_RULES) -> Error:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not parsed is Dictionary or int(parsed.get("format_version", 0)) != 1:
		last_error = "Missing original map actor source tables"
		return ERR_FILE_CORRUPT
	rules = parsed
	_pairs.clear()
	_pair_locations.clear()
	for i in rules["water_graphic_descriptor_palette_pairs"].size():
		var pair: Array=rules["water_graphic_descriptor_palette_pairs"][i]
		var graphic:=int(pair[0])&65535
		_pairs[graphic]=pair
		_pair_locations[graphic]=Vector2i(str(rules["water_pair_source"]["va"]).hex_to_int()+i*8,int(rules["water_pair_source"]["file_offset"])+i*8)
	# The original pair table is permuted near the Main/LocalM boundary.
	# Index by its actual descriptor ID, never by5000+table ordinal.
	for i in rules["graphic_descriptor_palette_pairs"].size():
		var pair: Array = rules["graphic_descriptor_palette_pairs"][i]
		var graphic := int(pair[0]) & 0xffff
		_pairs[graphic] = pair
		_pair_locations[graphic] = Vector2i(str(rules["pair_source"]["va"]).hex_to_int() + i * 8,
			int(rules["pair_source"]["file_offset"]) + i * 8)
	for i in rules["flag_graphic_descriptor_palette_pairs"].size():
		var pair: Array = rules["flag_graphic_descriptor_palette_pairs"][i]
		var graphic := int(pair[0]) & 0xffff
		var source_index := int(rules["flag_pair_source_indices"][i])
		_pairs[graphic] = pair
		_pair_locations[graphic] = Vector2i(str(rules["flag_pair_source"]["va"]).hex_to_int() + source_index * 8,
			int(rules["flag_pair_source"]["file_offset"]) + source_index * 8)
	for i in rules["status_graphic_descriptor_palette_pairs"].size():
		var pair: Array = rules["status_graphic_descriptor_palette_pairs"][i]
		var graphic := int(pair[0])&0xffff
		var index := int(rules["status_pair_source_indices"][i])
		_pairs[graphic] = pair
		_pair_locations[graphic] = Vector2i(str(rules["flag_pair_source"]["va"]).hex_to_int()+index*8,int(rules["flag_pair_source"]["file_offset"])+index*8)
	for i in rules["label_graphic_descriptor_palette_pairs"].size():
		var pair: Array = rules["label_graphic_descriptor_palette_pairs"][i]
		var graphic := int(pair[0])&0xffff
		var index := int(rules["label_pair_source_indices"][i])
		_pairs[graphic] = pair
		_pair_locations[graphic] = Vector2i(str(rules["flag_pair_source"]["va"]).hex_to_int()+index*8,int(rules["flag_pair_source"]["file_offset"])+index*8)
	for i in rules["movement_marker_pairs"].size():
		var pair: Array=rules["movement_marker_pairs"][i]
		var graphic:=int(pair[0])&65535
		var index: int=int(rules["movement_marker_first"])+i
		_pairs[graphic]=pair
		_pair_locations[graphic]=Vector2i(str(rules["flag_pair_source"]["va"]).hex_to_int()+index*8,int(rules["flag_pair_source"]["file_offset"])+index*8)
	for i in rules["target_marker_pairs"].size():
		var pair: Array = rules["target_marker_pairs"][i]
		var graphic := int(pair[0]) & 0xffff
		var index := int(rules["target_marker_pair_source_indices"][i])
		_pairs[graphic] = pair
		_pair_locations[graphic] = Vector2i(str(rules["flag_pair_source"]["va"]).hex_to_int() + index * 8,
			int(rules["flag_pair_source"]["file_offset"]) + index * 8)
	return OK


func resource_ref(requested_graphic_id: int) -> Dictionary:
	var graphic := (requested_graphic_id & 0xffff) if (requested_graphic_id & 0x80000000) != 0 else requested_graphic_id
	if not _pairs.has(graphic):
		return {}
	var pair: Array = _pairs[graphic]
	var image_group := _registered_group(graphic, "graphic_start", "image_count")
	var palette_group := _registered_group(int(pair[1]), "palette_start", "palette_count")
	if image_group.is_empty() or palette_group.is_empty():
		# PK local libraries must be registered by their actual lazy loader.
		# No inferred continuation of G_LocalM's four source images.
		return {}
	var location: Vector2i = _pair_locations[graphic]
	return {"graphic_id": graphic, "requested_graphic_id": requested_graphic_id,
		"descriptor_u32": int(pair[0]), "palette_id": int(pair[1]),
		"descriptor_va": location.x, "descriptor_file_offset": location.y,
		"member": str(image_group["member"]),
		"image_index": graphic - int(image_group["graphic_start"]),
		"palette_member": str(palette_group["member"]),
		"palette_index": int(pair[1]) - int(palette_group["palette_start"]),
		"source_member": image_group["source_member"],
		"source_sha256": image_group["source_sha256"],
		"palette_source_member": palette_group["source_member"],
		"palette_source_sha256": palette_group["source_sha256"]}


func _registered_group(value: int, start_key: String, count_key: String) -> Dictionary:
	for group: Dictionary in rules["registration"]:
		var start := int(group[start_key])
		if start >= 0 and value >= start and value < start + int(group[count_key]):
			return group
	return {}


func building_template_index(kind: int, durability_bit15: int, durability: int, environment: int) -> int:
	# 52E200->4353A0 supplies bit15; this is not435380's empty predicate.
	if kind < 0 or kind >= 17:
		return -1
	var index := int(rules["building_template_bases"][kind])
	if durability_bit15 != 0:
		return index
	index += 1 + building_damage_variant(kind, durability)
	if kind == 0:
		index += 5 * environment_variant(environment)
	return index


func building_damage_variant(kind: int, durability: int) -> int:
	# 52E900->453740 normalizes an invalid type to the original type0.
	var normalized := kind if kind >= 0 and kind < 17 else 0
	var maximum := int(rules["type_definitions"][normalized]["maximum_durability"])
	if int(rules["class_variant_counts"][CLASSES[normalized]]) == 4:
		if durability < int(maximum * 20 / 100):
			return 0
		if durability < int(maximum * 40 / 100):
			return 1
		return 3 if durability >= int(maximum * 60 / 100) else 2
	if durability < int(maximum * 20 / 100):
		return 0
	return 2 if durability >= int(maximum * 60 / 100) else 1


static func environment_variant(environment: int) -> int:
	# 52E300 preserves all source values, including the non1/non2 branch.
	return 2 if environment == 1 else (0 if environment == 2 else 1)


static func attribute_graphic_variant(value54: int, value58: int) -> int:
	# 52E350; values become render+54/+58 through52E760.
	var maximum := maxi(value54, value58)
	return 0 if maximum < 301 else (2 if maximum > 600 else 1)


static func read_building_snapshot(snapshot: PackedByteArray) -> Dictionary:
	# Exact52E4F0->52E760 source ABI. Keep the bytes for fields outside this
	# component builder rather than assigning them guessed gameplay meanings.
	assert(snapshot.size() == 0x78)
	return {"source_snapshot": snapshot, "identity_index": snapshot.decode_s32(0),
		"flat_position": Vector2i(snapshot.decode_s32(4), snapshot.decode_s32(8)),
		"durability": snapshot.decode_s16(0x14), "native_field10": snapshot.decode_s32(0x0c), "native_field14": snapshot.decode_s32(0x10),
		"maximum_durability":snapshot.decode_s16(0x16),
		"name_bytes":_snapshot_string(snapshot,0x3c,0x43),
		"commander_surname_bytes":_snapshot_string(snapshot,0x43,0x48),
		"commander_given_name_bytes":_snapshot_string(snapshot,0x48,0x4d),
		"owner_leader_name_bytes":_snapshot_string(snapshot,0x58,0x64),
		"person_count":snapshot.decode_s32(0x54),"main_member_count":snapshot.decode_s32(0x74),
		"flag_color": snapshot.decode_s32(0x18),
		"flag_emblem": snapshot.decode_s32(0x1c),
		"attribute54": snapshot.decode_s32(0x24),
		"attribute58": snapshot.decode_s32(0x28),
		"environment": snapshot.decode_s32(0x2c),
		"flags44": snapshot.decode_u32(0x30),
		"render_flags": snapshot.decode_u32(0x34), "status_raw30": snapshot.decode_s32(0x50),
		"type_index": snapshot.decode_s32(0x38),
		"subcell_rect": Rect2i(snapshot.decode_s32(0x64),snapshot.decode_s32(0x68),
			snapshot.decode_s32(0x6c)-snapshot.decode_s32(0x64),snapshot.decode_s32(0x70)-snapshot.decode_s32(0x68))}


static func _snapshot_string(raw: PackedByteArray,begin: int,end: int) -> PackedByteArray:
	var terminal:=raw.find(0,begin)
	return raw.slice(begin,mini(terminal,end) if terminal>=0 else end)


static func read_building_render_object(raw: PackedByteArray) -> Dictionary:
	#Actual0x80-byte52E760 destination. It is distinct from the120-byte
	#snapshot; registry owners keep this mutable state rather than native_raw.
	assert(raw.size()==0x80)
	return {"source_render_bytes":raw,"identity_index":raw.decode_s32(4),
		"flat_position":Vector2i(raw.decode_s32(8),raw.decode_s32(12)),
		"native_field10":raw.decode_s32(0x10),"native_field14":raw.decode_s32(0x14),
		"flag_color":raw.decode_s32(0x18),"flag_emblem":raw.decode_s32(0x1c),
		"render_flags":raw.decode_u32(0x20),"status_raw30":raw.decode_s32(0x30),
		"person_count":raw.decode_s32(0x34),"flags44":raw.decode_u32(0x44),
		"durability":raw.decode_s32(0x48),"maximum_durability":raw.decode_s32(0x4c),
		"attribute54":raw.decode_s32(0x54),"attribute58":raw.decode_s32(0x58),
		"environment":raw.decode_s32(0x5c),"type_index":raw.decode_s32(0x60),
		"commander_surname_bytes":_snapshot_string(raw,0x24,0x29),
		"commander_given_name_bytes":_snapshot_string(raw,0x29,0x2e),
		"owner_leader_name_bytes":_snapshot_string(raw,0x38,0x44),
		"name_bytes":_snapshot_string(raw,0x64,0x6b),"main_member_count":raw.decode_s32(0x7c),
		"subcell_rect":Rect2i(raw.decode_s32(0x6c),raw.decode_s32(0x70),raw.decode_s32(0x74)-raw.decode_s32(0x6c),raw.decode_s32(0x78)-raw.decode_s32(0x70))}


func flat_pixel_cell(point: Vector2i) -> Vector2i:
	# 519090 is a diamond hit test with signed truncation, not floor division.
	# The original uses global1229770 in its parity/origin calculation.
	var column := int(point.x / 32)
	var row := int(point.y / 16)
	var within_x := point.x % 32
	var within_y := point.y % 16
	if (column + row) % 2 == int(grid.height) % 2:
		if (within_x + 2 * within_y) * 16 > 512:
			column += 1
			row += 1
	else:
		if (within_x - 2 * within_y) * 16 > 0:
			column += 1
		else:
			row += 1
	column -= int(grid.height)
	row -= (1 if row >= 0 else 0) + 1
	return Vector2i(int((row + column) / 2), int((row - column) / 2))


func actor_anchor(flat_position: Vector2i) -> Vector2i:
	# 52F130->532120->5320C0 subtracts ten pixels per level above1.
	var cell := flat_pixel_cell(flat_position)
	if not grid.contains_cell(cell):
		return flat_position
	var level := int(grid.record(grid.cell_index(cell))["level"])
	return flat_position - Vector2i(0, level * 10 - 10)


func actor_visible(render_flags: int, anchor: Vector2i, viewport: Rect2i,
		independent_unit: bool, check_view: bool) -> bool:
	# 530EB0 checks mask0x1, then530E40. Native building v+28 returns0 and Unit
	# returns1, selecting616064=(200,140) or61606C=(80,80). PtInRect's right
	# and bottom remain exclusive; this filters objects before child creation.
	if (render_flags & 1) == 0:
		return false
	if not check_view:
		return true
	var source: Array = rules["actor_view_margins"][1 if independent_unit else 0]
	var margin := Vector2i(int(source[0]),int(source[1]))
	return Rect2i(viewport.position - margin, viewport.size + margin * 2).has_point(anchor)


func occluded_sprite_mask(point: Vector2i, source_actor_fields: Array[Dictionary]) -> int:
	# Complete53CB00 mask decision. source_actor_fields indexes52F390's pool:
	# render_flags=+20,type_index=+60,subcell_rect=+6C. Only these fields are read.
	var start := flat_pixel_cell(point) + Vector2i(1,1)
	# Initial453280 flattens before range checking, unlike the later44A270 step.
	var index := start.y * int(grid.width) + start.x
	var result := 0
	for attempt in 2:
		if index < 0 or index >= int(grid.record_count):
			break
		var square: Dictionary = grid.record(index)
		var region := int(square["region_building_index"])
		if (int(square["flags_raw"]) & 1) != 0 and region >= 0 and region <= 250:
			var actor: Dictionary = source_actor_fields[region]
			if (int(actor["render_flags"]) & 1) != 0:
				var kind := int(actor["type_index"])
				var depth := 2 if kind == 0 or (kind >= 2 and kind <= 5) else 1
				if attempt < depth:
					var rectangle: Rect2i = PathData.subcell_rect_to_grid(actor["subcell_rect"])
					if rectangle.has_point(grid.cell_coordinates(index)):
						result = 1
						if kind != 0:
							break
						rectangle.position += Vector2i.ONE
						rectangle.size -= Vector2i(2,2)
						if not rectangle.has_point(start):
							break
						result = 0
		var next: Vector2i = grid.cell_coordinates(index) + Vector2i.ONE
		if not grid.contains_cell(next):
			break
		index = int(grid.cell_index(next))
	return result


func building_components(state: Dictionary, selected: bool) -> Array[Dictionary]:
	# 531190 emits these commands before its separate six auxiliary layers.
	var index := building_template_index(int(state["type_index"]), int(state["flags44"]) & 1,
		int(state["durability"]), int(state["environment"]))
	var commands: Array[Dictionary] = []
	if index < 0:
		return commands
	var template: Dictionary = rules["building_templates"][index]
	var anchor := actor_anchor(state["flat_position"])
	var variant := attribute_graphic_variant(int(state["attribute54"]), int(state["attribute58"]))
	var render_flags := int(state["render_flags"])
	var part_index := 0
	for part: Array in template["rows"]:
		var graphic := int(part[3]) + (variant if int(part[1]) != 0 else 0)
		var position := anchor + Vector2i(int(part[4]), int(part[5]))
		var order := position.y + int(part[6]) + 30000
		var body := true
		var mode := 0
		if int(part[0]) != 0:
			body = false
			mode = 0x40
			if int(part[1]) == 0:
				order = position.y + 10000
		elif int(part[1]) != 0:
			order -= 10
		elif int(part[2]) != 0:
			order = 1
			body = false
		var effects := 0
		if body and render_flags & 4:
			effects = 1
		elif int(part[0]) == 0 and render_flags & 8:
			effects = 2
		if body and selected:
			effects |= 4
		commands.append({"graphic_id": graphic, "position": position, "draw_order": order,
			"native_actor_type": 0x16,
			"effects": effects, "mode": mode,
			"aux_flags": 0x40200400 if body else 0x40000400,
			"owner_identity_index": int(state["identity_index"]),
			"template_index": index, "part_index": part_index,
			"source_part_va": str(template["source_va"]).hex_to_int() + part_index * 28,
			"source_part": part.duplicate()})
		part_index += 1
	return commands


func create_building_actors(state: Dictionary,selected: bool,target_list: RefCounted) -> Dictionary:
	#531190 allocates/loads/inserts each component in original source row order.
	var result: Array[RefCounted]=[]
	for command: Dictionary in building_components(state,selected):
		var actor:=BuildingActor.new(self,state)
		var error:=actor.initialize_component(command)
		if error!=OK:return {"error":error,"actors":result}
		target_list.register_actor(actor,int(command["aux_flags"]))
		result.append(actor)
	return {"error":OK,"actors":result}


func create_unit_actors(state: Dictionary,selected: bool,target_list: RefCounted,original_rng: RefCounted,tick: int,
		actor_fields: Array[Dictionary],has_e900_pane: bool,pane_field138: int) -> Array[RefCounted]:
	#531060 keeps five source layers and each original formation ordinal.
	#The scheduler owns these real persistent children; no composed unit icon.
	var result: Array[RefCounted]=[]
	var primary:=int(state["sprite_types"][0])
	for layer in 5:
		var kind:=int(state["sprite_types"][layer])
		if kind<0 or kind>=20:continue
		var count:=unit_formation_count(int(state["size_index"]),layer,kind,primary)
		for ordinal in count:
			var child:=UnitSprite.new(self,original_rng)
			child.create(state,layer,ordinal,tick,actor_fields,has_e900_pane,pane_field138)
			if selected:child.bitmap.encode_u32(0x48,child.bitmap.decode_u32(0x48)|4)
			target_list.register_actor(child,0x82200400)
			result.append(child)
	return result


func unit_sound_selection(sprite_type: int,event_mode: int,original_rng: RefCounted) -> Dictionary:
	#524770 reads an actual20-by4 source pair table and consumes the original
	#global RNG only for the native switch's bounded sound families.
	if sprite_type<0 or sprite_type>=20 or event_mode<0 or event_mode>=4:return {"sound_id":-1,"count":0}
	var pair: Array=rules["unit_sound_rows"][event_mode][sprite_type]
	var sound:=int(pair[0])
	var key:=str(sound)
	if rules["unit_sound_random_upper_by_base"].has(key):sound+=original_rng.rnd(int(rules["unit_sound_random_upper_by_base"][key])-sound,11,1)
	return {"sound_id":sound,"count":int(pair[1])}


func create_separation_effect(source_sprite: RefCounted,delay: int,tick: int,target_list: RefCounted) -> Dictionary:
	var actor:=SeparationEffect.new(self,tick)
	var error:=actor.initialize_original(source_sprite,delay,tick)
	if error!=OK:return {"error":error}
	target_list.register_actor(actor,0x20000100)
	return {"error":OK,"actor":actor}


func sprite_visual_center(source_sprite: RefCounted) -> Vector2i:
	#530710 bounds + signed midpoint in54DE80, using actual bitmap cell size.
	var point:=Vector2i(source_sprite.read_i32(4),source_sprite.read_i32(8))
	var source_command: Dictionary=source_sprite.command()
	var binding: Dictionary=resource_ref(int(source_command["graphic_id"]))
	var image: Dictionary=bitmap_data.image_info(str(binding["member"]),int(binding["image_index"]))
	var crop:=Crop.request_rect(int(source_command["graphic_id"]),int(binding["descriptor_u32"]),Vector2i(int(image["width"]),int(image["height"])))
	var cell:=Crop.cell_rect(crop.size,1,8,0).size
	return Vector2i(Calc.i32(Calc.i32(point.x+point.x)+cell.x)/2,
		Calc.i32(Calc.i32(point.y+point.y)+cell.y)/2)

func create_unit_movement_wake(source_sprite: RefCounted,tick: int,target_list: RefCounted) -> Dictionary:
	#53BC80's ground branch is a genuine one-cycle generic bitmap actor.
	#The distinct water84h movement callback remains a separate dependency.
	if source_sprite.read_i32(0x74)>=16:return {"error":ERR_UNAVAILABLE,"required_original_va":0x53bdaa}
	var graphic:=0x1603
	var binding:=resource_ref(graphic)
	if binding.is_empty():return {"error":ERR_DOES_NOT_EXIST}
	var info: Dictionary=bitmap_data.image_info(str(binding["member"]),int(binding["image_index"]))
	var crop:=Crop.request_rect(graphic,int(binding["descriptor_u32"]),Vector2i(int(info["width"]),int(info["height"])))
	var cell:=Crop.cell_rect(crop.size,1,4,0).size
	var command: Dictionary={"graphic_id":graphic,"position":sprite_visual_center(source_sprite)-Vector2i(cell.x/2,cell.y/2),
		"draw_order":source_sprite.draw_order(),"rows":1,"columns":4,"frame":0,"mode":0,"effects":0,
		"aux_flags":0x20000100,"native_actor_type":0}
	var actor:=BitmapActor.new(self,tick,1)
	var error:=actor.initialize_bitmap(command,125,1)
	if error!=OK:return {"error":error}
	target_list.register_actor(actor,0x20000100)
	return {"error":OK,"actor":actor}


func create_unit_layer3_effects(source_sprite: RefCounted,tick: int,target_list: RefCounted,
		original_rng: RefCounted,has_e900_pane: bool,pane_field138: int) -> Dictionary:
	#54DE80 uses the actual sprite's bitmap bounds, not its logical cell.
	#Its third caller argument is unused; do not invent a staggered delay.
	var group:=int(rules["unit_layer3"]["type_groups"][source_sprite.read_i32(0x74)])
	var definition: Dictionary=rules["unit_layer3"]["groups"][group]
	var center:=sprite_visual_center(source_sprite)
	var anchor:=unit_anchor_point(source_sprite.owner,has_e900_pane,pane_field138)
	var result: Array[RefCounted]=[]
	var columns:=8 if group<2 else 4
	for ordinal in definition["rows"].size():
		var row: Array=definition["rows"][ordinal]
		var period: int=100+original_rng.rnd(50,11,1)
		var command: Dictionary={"graphic_id":5638 if group<2 else 5634,
			"rows":1,"columns":columns,"frame":original_rng.rnd(columns,11,1),
			"position":center+Vector2i(int(row[0]),int(row[1])),
			"draw_order":source_sprite.draw_order()+(1 if int(definition["threshold"])<=ordinal else -1),
			"mode":0x40 if group<2 else 0x5304,"effects":0,"aux_flags":0x82000203,
			"native_actor_type":source_sprite.read_i32(0x1c)}
		var actor:=BitmapActor.new(self,tick,-1)
		var error:=actor.initialize_bitmap(command,period,-1,source_sprite.owner)
		if error!=OK:return {"error":error,"actors":result}
		actor.set_owner_offset(command["position"]-anchor,int(command["draw_order"])-anchor.y)
		target_list.register_actor(actor,0x82000203)
		result.append(actor)
	return {"error":OK,"actors":result}


func create_unit_layer3_actors(state: Dictionary,tick: int,target_list: RefCounted,
		original_rng: RefCounted,has_e900_pane: bool,pane_field138: int) -> Dictionary:
	#5322E0 case3 ->530500: retain source owner/type and all-mask400 parts
	#in current draw-list order before registering any new effect children.
	var result: Array[RefCounted]=[]
	if (int(state["render_flags"])&2)==0:return {"error":OK,"actors":result}
	var source_parts: Array[RefCounted]=[]
	for child: RefCounted in target_list.entries:
		if child.read_i32(0x1c)==0x17 and is_same(child.owner,state) and (child.read_i32(0x18)&0x400)==0x400:source_parts.append(child)
	for source: RefCounted in source_parts:
		if source.read_i32(0x84)!=0 and original_rng.rnd(3,11,1)!=0:continue
		var made:=create_unit_layer3_effects(source,tick,target_list,original_rng,has_e900_pane,pane_field138)
		result.append_array(made["actors"])
		if int(made["error"])!=OK:return {"error":made["error"],"actors":result}
	return {"error":OK,"actors":result}


static func unit_effect_group(sprite_type: int) -> int:
	#52F6C0 is shared by53BEE0 and54EB60/54EBD0.
	return 0 if sprite_type==16 or sprite_type==17 else(1 if sprite_type==18 else(2 if sprite_type==19 else -1))


func create_unit_backdrop_actor(state: Dictionary,tick: int,target_list: RefCounted,
		has_e900_pane: bool,pane_field138: int) -> Dictionary:
	#5322E0 case7 keeps the original primary-type>=16 gate.
	if int(state["sprite_types"][0])<16:return {"error":OK,"actor":null}
	var actor:=UnitBackdropActor.new(self,tick)
	var error:=actor.initialize_original(state,has_e900_pane,pane_field138)
	if error!=OK:return {"error":error}
	target_list.register_actor(actor,0x82000207)
	return {"error":OK,"actor":actor}


func create_unit_movement_actor(state: Dictionary,live_formations: Array,tick: int,target_list: RefCounted,
		has_e900_pane: bool,pane_field138: int) -> Dictionary:
	#5322E0 case6: source render bit2 must be clear and motion origin differs.
	if (int(state["render_flags"])&2)!=0 or state["current_point"]==state["previous_point"]:return {"error":OK,"actor":null}
	var actor:=UnitMovementActor.new(self,live_formations,tick)
	var error:=actor.initialize_original(state,has_e900_pane,pane_field138)
	if error==ERR_INVALID_DATA:return {"error":OK,"actor":null}
	if error!=OK:return {"error":error}
	target_list.register_actor(actor,0x82000206)
	return {"error":OK,"actor":actor}


func building_flag_commands(state: Dictionary, frames: PackedInt32Array) -> Array[Dictionary]:
	# 532880 layer1 uses the same original91-way template choice, with a
	# separate source anchor list. Each native flag owns its animation phase.
	# The caller supplies those original phases; no new RNG/timer is implied.
	var index := building_template_index(int(state["type_index"]), int(state["flags44"]) & 1,
		int(state["durability"]), int(state["environment"]))
	var result: Array[Dictionary] = []
	if index < 0:
		return result
	var offsets: Array = rules["building_flag_anchors"][index]["rows"]
	assert(frames.size() == offsets.size())
	var anchor := actor_anchor(state["flat_position"])
	for i in offsets.size():
		var offset: Array = offsets[i]
		var position := anchor + Vector2i(int(offset[0]), int(offset[1]))
		var commands := flag_frame_components(int(state["flag_color"]), int(state["flag_emblem"]),
			frames[i], position, anchor.y + 30100)
		for command: Dictionary in commands:
			command["aux_flags"] = 0x48200201
			command["owner_identity_index"] = int(state["identity_index"])
			command["template_index"] = index
			command["flag_ordinal"] = i
		result.append_array(commands)
	return result


func create_building_flags(state: Dictionary,season_index: int,target_list: RefCounted,original_rng: RefCounted) -> Dictionary:
	#532880 case1: each template anchor creates a true compound flag owner.
	var template:=building_template_index(int(state["type_index"]),int(state["flags44"])&1,int(state["durability"]),int(state["environment"]))
	var result: Array[RefCounted]=[]
	if template<0:return {"error":OK,"actors":result}
	var anchor:=actor_anchor(state["flat_position"])
	for offset: Array in rules["building_flag_anchors"][template]["rows"]:
		var actor:=FlagActor.new(self,state,false)
		var error:=actor.initialize_original(1 if season_index==0 or season_index==1 else 5,0,original_rng)
		if error!=OK:return {"error":error,"actors":result}
		actor.set_position(anchor+Vector2i(int(offset[0]),int(offset[1])))
		actor.set_draw_order(anchor.y+30100)
		target_list.register_actor(actor,0x48200201)
		result.append(actor)
	return {"error":OK,"actors":result}


func create_unit_flags(state: Dictionary,target_list: RefCounted,original_rng: RefCounted,has_e900_pane: bool,pane_field138: int) -> Dictionary:
	#5322E0 case1->530F80: only the original primary type19 gets a second flag.
	var result: Array[RefCounted]=[]
	for ordinal in (2 if int(state["sprite_types"][0])==19 else 1):
		var actor:=FlagActor.new(self,state,true)
		var error:=actor.initialize_original(int(state["facing_code"]),ordinal,original_rng)
		if error!=OK:return {"error":error,"actors":result}
		if not actor.place_unit(has_e900_pane,pane_field138):
			actor.destroy()
			return {"error":ERR_INVALID_DATA,"actors":result}
		target_list.register_actor(actor,0x8a200201)
		result.append(actor)
	return {"error":OK,"actors":result}


func unit_formation_group(sprite_type: int, primary_type: int) -> int:
	# 5244B0: a group0 child uses group2's positions when its primary is2.
	var group := int(rules["unit_source_groups"][sprite_type])
	if group == 0 and int(rules["unit_source_groups"][primary_type]) == 2:
		return 2
	return group


func unit_formation_count(size_index: int, layer: int, sprite_type: int, primary_type: int) -> int:
	# 5244D0; size_index is render+48, sourced from native Unit RECT width-4.
	var index := size_index * 3 + unit_formation_group(sprite_type, primary_type)
	return int(rules["unit_formation"][index]["counts"][0 if layer == 0 else 1])


func unit_formation_offset(size_index: int, layer: int, ordinal: int,
		sprite_type: int, primary_type: int) -> Dictionary:
	# 524530 checks type and count; it leaves the output point untouched on0.
	if sprite_type < 0 or sprite_type >= 20:
		return {"valid": false}
	if ordinal >= unit_formation_count(size_index, layer, sprite_type, primary_type):
		return {"valid": false}
	var index := size_index * 3 + unit_formation_group(sprite_type, primary_type)
	var source: Dictionary = rules["unit_formation"][index]["layers"][layer]
	var point: Array = source["rows"][ordinal]
	return {"valid": true, "offset": Vector2i(int(point[0]), int(point[1])),
		"source_va": str(source["source_va"]).hex_to_int() + ordinal * 8}


func unit_sprite_graphic(sprite_type: int, bank: int, direction: int) -> int:
	# 53E0C0 uses an8×20 action-bank/type table, then adds the direction.
	# The original -1 entries stay -1 before addition; callers must retain the
	# real valid state combinations rather than normalizing absent animations.
	return int(rules["unit_graphic_bases"][bank][sprite_type]) + direction


func unit_sprite_command(sprite_type: int, bank: int, direction: int, frame: int,
		child_point: Vector2i, mode: int, effects: int) -> Dictionary:
	# 53D240: this point is the owner's v+14 result plus its original formation
	# offset. Height is sampled at that child point; source type anchor follows.
	# 52FE00 has real pane/interpolation and fallback paths; this interface does
	# not replace that current point with a scenario cell center.
	var offset: Array = rules["unit_sprite_anchors"][sprite_type]
	var position := actor_anchor(child_point) - Vector2i(int(offset[0]), int(offset[1]))
	return {"graphic_id": unit_sprite_graphic(sprite_type, bank, direction),
		"native_actor_type": 0x17,
		"position": position, "draw_order": child_point.y + 30000,
		"rows": 1, "columns": 8, "frame": frame, "mode": mode,
		"effects": effects, "effects_only_when_mode_zero": true,
		"aux_flags": 0x82200400, "sprite_type": sprite_type,
		"bank": bank, "direction": direction}


static func read_unit_render_object(raw: PackedByteArray) -> Dictionary:
	# Actual52FAF0/52F080 destination layout, including its cached old point.
	assert(raw.size() == 0x90)
	var initial_banks := PackedInt32Array()
	var types := PackedInt32Array()
	for i in 5:
		initial_banks.append(raw.decode_s32(0x54 + i * 4))
		types.append(raw.decode_s32(0x68 + i * 4))
	return {"source_render_bytes": raw, "identity_index": raw.decode_s32(4),
		"native_field10":raw.decode_s32(0x10),
		"commander_surname_bytes":_snapshot_string(raw,0x24,0x29),
		"commander_given_name_bytes":_snapshot_string(raw,0x29,0x2e),
		"render_flags": raw.decode_u32(0x20), "native_field14": raw.decode_s32(0x14),
		"status_raw30": raw.decode_s32(0x30),
		"member_count":raw.decode_s32(0x34),
		"owner_leader_name_bytes":_snapshot_string(raw,0x38,0x44),
		"source_building_name_bytes":_snapshot_string(raw,0x7c,0x88),
		"current_point": Vector2i(raw.decode_s32(8), raw.decode_s32(12)),
		"previous_point": Vector2i(raw.decode_s32(0x88), raw.decode_s32(0x8c)),
		"flags44": raw.decode_u32(0x44), "size_index": raw.decode_s32(0x48), "facing_code": raw.decode_s32(0x4c),
		"effective_formation_index":raw.decode_s32(0x50),
		"flag_color": raw.decode_s32(0x18), "flag_emblem": raw.decode_s32(0x1c),
		"initial_banks": initial_banks, "sprite_types": types}


func project_unit_rect(rectangle: Rect2i) -> Vector2i:
	# 52EE40 projects opposite subcell corners via449E20, then averages.
	# Projecting its integer center instead loses original odd-width rounding.
	var a := _project_subcell(Vector2i(rectangle.position.x, rectangle.end.y))
	var b := _project_subcell(Vector2i(rectangle.end.x, rectangle.position.y))
	var c := _project_subcell(rectangle.position)
	var d := _project_subcell(rectangle.end)
	return Vector2i(Calc.i32(a.x + b.x) / 2, Calc.i32(c.y + d.y) / 2)


func _project_subcell(point: Vector2i) -> Vector2i:
	# 449E20's two signed integer divisions retain subcell precision.
	var x := Calc.i32(Calc.i32(point.x - point.y) << 6) / 2
	var y := Calc.i32(Calc.i32(point.x + point.y + 1) << 5) / 2
	return Vector2i(Calc.i32(x / 5 + int(grid.width) * 32), y / 5)


static func interpolate_actor_point(first: Vector2i, second: Vector2i,
		numerator: int, denominator: int) -> Vector2i:
	# 530770; real533920 passes pane+138 and10. Its caller supplies current
	# then cached previous point; do not rename numerator to elapsed progress.
	if numerator < 0:
		return first
	if numerator >= denominator:
		return second
	return Vector2i(Calc.i32(first.x + Calc.i32(Calc.mul_low32(Calc.i32(second.x - first.x), numerator)) / denominator),
		Calc.i32(first.y + Calc.i32(Calc.mul_low32(Calc.i32(second.y - first.y), numerator)) / denominator))


func unit_current_point(state: Dictionary, has_e900_pane: bool, pane_field138: int) -> Vector2i:
	# 52FE00->533920 or its exact no-pane fallback52F130.
	if has_e900_pane:
		return interpolate_actor_point(state["current_point"], state["previous_point"], pane_field138, 10)
	return actor_anchor(state["current_point"])


func unit_anchor_point(state: Dictionary, has_e900_pane: bool, pane_field138: int) -> Vector2i:
	# v+18=52FEB0 projects current/previous heights before interpolation.
	# It differs from v+14 and must not share its raw-point interpolation path.
	var current := actor_anchor(state["current_point"])
	if not has_e900_pane:
		return current
	return interpolate_actor_point(current, actor_anchor(state["previous_point"]), pane_field138, 10)


func unit_flag_anchor(point: Vector2i, order: int, sprite_type: int,
		direction: int, second_flag: int) -> Dictionary:
	# 5245A0 mutates X/Y/order in place. Its default uses actual405D80 flag
	# bounds68×52; four special types use their source8-entry offset tables.
	if sprite_type < 0 or sprite_type >= 20 or direction < 0 or direction >= 8:
		return {"valid": false}
	if sprite_type < 16:
		return {"valid": true, "position": point - Vector2i(34,68), "draw_order": order}
	var key := str(sprite_type)
	if sprite_type == 19:
		key = "19_second" if second_flag != 0 else "19_first"
	var source: Dictionary = rules["unit_flag_rules"][key]
	var offset: Array = source["position_offsets"][direction]
	return {"valid": true, "position": point + Vector2i(int(offset[0]),int(offset[1])),
		"draw_order": order + int(source["order_offsets"][direction]),
		"source_position_va": str(source["position_source_va"]).hex_to_int() + direction * 8,
		"source_order_va": str(source["order_source_va"]).hex_to_int() + direction * 4}


func unit_flag_commands(state: Dictionary, frames: PackedInt32Array,
		has_e900_pane: bool, pane_field138: int) -> Array[Dictionary]:
	# 5322E0 layer1->530F80/538B00: the primary type19 gets a second flag.
	var kind := int(state["sprite_types"][0])
	assert(frames.size() == (2 if kind == 19 else 1))
	var anchor := unit_anchor_point(state, has_e900_pane, pane_field138)
	var result: Array[Dictionary] = []
	for i in frames.size():
		var selected := unit_flag_anchor(anchor, anchor.y + 30100, kind, int(state["facing_code"]), i)
		if not selected["valid"]:
			return []
		var commands := flag_frame_components(int(state["flag_color"]),int(state["flag_emblem"]),
			frames[i],selected["position"],int(selected["draw_order"]))
		for command: Dictionary in commands:
			command["aux_flags"] = 0x8a200201
			command["owner_identity_index"] = int(state["identity_index"])
			command["flag_ordinal"] = i
		result.append_array(commands)
	return result


func initial_unit_child_command(state: Dictionary, layer: int, ordinal: int, frame: int,
		mode: int, effects: int, has_e900_pane: bool, pane_field138: int) -> Dictionary:
	# 531060/53D240 creation glue. Runtime sprites retain their own bank,
	# micro-offset, queue and clock; do not recreate this command every frame.
	var kind := int(state["sprite_types"][layer])
	var selected := unit_formation_offset(int(state["size_index"]), layer, ordinal,
		kind, int(state["sprite_types"][0]))
	assert(selected["valid"])
	var point: Vector2i = unit_current_point(state, has_e900_pane, pane_field138) + selected["offset"]
	var command := unit_sprite_command(kind, int(state["initial_banks"][layer]), int(state["facing_code"]),
		frame, point, mode, effects)
	command["owner_identity_index"] = int(state["identity_index"])
	command["layer"] = layer
	command["sprite_ordinal"] = ordinal
	command["formation_source_va"] = selected["source_va"]
	return command


func building_layer6_commands(state: Dictionary, frames: PackedInt32Array) -> Array[Dictionary]:
	#532880 case6: original render+10 gates the source611B40 four-i32 rows.
	#53E180 receives the already-height-adjusted top-left; do not subtract a
	#UnitSprite type anchor or sample the terrain height a second time.
	var result: Array[Dictionary] = []
	if int(state["native_field10"]) <= 0: return result
	var template := building_template_index(int(state["type_index"]),int(state["flags44"])&1,int(state["durability"]),int(state["environment"]))
	if template < 0: return result
	return building_layer6_components(template,actor_anchor(state["flat_position"]),frames,int(state["identity_index"]))


func create_building_layer6_actors(state: Dictionary,tick: int,target_list: RefCounted) -> Dictionary:
	#532880 case6 retains every source611B40 row and creates53DDA0 actors.
	var result: Array[RefCounted]=[]
	if int(state["native_field10"])<=0:return {"error":OK,"actors":result}
	var template:=building_template_index(int(state["type_index"]),int(state["flags44"])&1,int(state["durability"]),int(state["environment"]))
	if template<0:return {"error":OK,"actors":result}
	var frames:=PackedInt32Array()
	frames.resize(rules["building_layer6"][template]["rows"].size())
	for command: Dictionary in building_layer6_commands(state,frames):
		var actor:=AuxUnitActor.new(self,tick)
		var error:=actor.initialize_original(command,state)
		if error!=OK:return {"error":error,"actors":result}
		target_list.register_actor(actor,0x40000206)
		result.append(actor)
	return {"error":OK,"actors":result}


func building_layer6_components(template: int, anchor: Vector2i, frames: PackedInt32Array, owner_identity: int) -> Array[Dictionary]:
	#The original per-template row block is independently addressable; some
	#stored templates are not reached by the currently sampled selector inputs.
	var result: Array[Dictionary] = []
	var source: Dictionary = rules["building_layer6"][template]
	assert(frames.size() == source["rows"].size())
	for i in frames.size():
		var row: Array = source["rows"][i]
		result.append({"graphic_id":unit_sprite_graphic(11,0,int(row[3])),"native_actor_type":0x16,
			"position":anchor+Vector2i(int(row[0]),int(row[1])),"draw_order":anchor.y+30000+int(row[2]),
			"rows":1,"columns":8,"frame":frames[i],"mode":0,"effects":0,
			"effects_only_when_mode_zero":true,"aux_flags":0x40000206,
			"owner_identity_index":owner_identity,"layer":6,"sprite_ordinal":i,
			"sprite_type":11,"bank":0,"direction":int(row[3]),
			"source_row_va":str(source["source_va"]).hex_to_int()+i*16})
	return result


static func building_layer6_clock_state() -> Dictionary:
	#53DDA0/53D9C0 creation: original generic53DA30 callback, not53D3B0.
	return {"frame":0,"period_ms":100,"last_tick":0,"initialized":false,"total_frames":8,"frame_sequence":PackedInt32Array(),"sequence_cursor":0}


static func advance_generic_bitmap_clock(state: Dictionary, native_tick_u32: int) -> bool:
	var tick := native_tick_u32 & 0xffffffff
	if not state["initialized"]:
		state["last_tick"] = tick
		state["initialized"] = true
	var elapsed := (tick-int(state["last_tick"])) & 0xffffffff
	if elapsed < int(state["period_ms"]): return true
	state["last_tick"] = tick
	#The generic callback consumes elapsed whole steps, unlike Unit/flag.
	var steps := elapsed/int(state["period_ms"])
	var sequence: PackedInt32Array = state["frame_sequence"]
	if not sequence.is_empty():
		state["sequence_cursor"] = (int(state["sequence_cursor"])+steps)%sequence.size()
		var next := sequence[int(state["sequence_cursor"])]
		if next >= 0 and next < int(state["total_frames"]): state["frame"] = next
	else:
		state["frame"] = (int(state["frame"])+steps)%int(state["total_frames"])
	return true


func unit_layer5_command(state: Dictionary, frame: int, has_e900_pane: bool, pane_field138: int) -> Dictionary:
	#5322E0 case5 keeps source render+44 mask1 as the activation predicate.
	if (int(state["flags44"])&1) == 0: return {}
	var result := unit_layer5_component(int(state["size_index"]),unit_anchor_point(state,has_e900_pane,pane_field138),frame)
	result["owner_identity_index"] = int(state["identity_index"])
	return result


func unit_layer5_component(size: int, anchor: Vector2i, frame: int) -> Dictionary:
	#616078 seven source triples: graphic,offsetX,offsetY. The generic bitmap
	#group uses125ms,8 columns, mode4804, and stores this offset for owner moves.
	var row: Array = rules["unit_layer5"][size]
	return {"graphic_id":int(row[0]),"position":anchor+Vector2i(int(row[1]),int(row[2])),
		"draw_order":anchor.y+30032,"rows":1,"columns":8,"frame":frame,
		"mode":0x4804,"effects":0,"aux_flags":0x82000205,"native_actor_type":0x17,
		"period_ms":125,"owner_anchor_offset":Vector2i(int(row[1]),int(row[2])),
		"owner_order_offset":30032,"layer":5,"source_table_va":0x616078+size*12}


func create_unit_layer5_actor(state: Dictionary,tick: int,target_list: RefCounted,
		has_e900_pane: bool,pane_field138: int) -> Dictionary:
	#5322E0 case5 creates the real532160 owner, not a stateless draw command.
	var command:=unit_layer5_command(state,0,has_e900_pane,pane_field138)
	if command.is_empty():return {"error":OK,"actor":null}
	var actor:=BitmapActor.new(self,tick,-1)
	var error:=actor.initialize_bitmap(command,125,-1,state)
	if error!=OK:return {"error":error}
	actor.set_owner_offset(command["owner_anchor_offset"],30032)
	target_list.register_actor(actor,0x82000205)
	return {"error":OK,"actor":actor}


func status_icon_anchor(kind: int, independent_unit: bool) -> Dictionary:
	#54DD10 uses the real owner v+28 class branch and source type, not flags.
	var source: Dictionary = rules["status_icon_rules"]
	var offset: Array = source["fallback_offset"]
	var va := 0x6658d8
	if independent_unit and kind >= 0 and kind < 20:
		offset = source["unit_offsets"][kind]
		va = 0x665968+kind*8
	elif not independent_unit and kind >= 0 and kind <= 9:
		offset = source["building_offsets"][kind]
		va = 0x6658e0+kind*8
	return {"offset":Vector2i(int(offset[0]),int(offset[1])),"source_va":va}


func status_icon_command(state: Dictionary, frame: int, independent_unit: bool,
		has_e900_pane: bool, pane_field138: int) -> Dictionary:
	#532880 case5 /5322E0 case4 share54DD70/54DD10. Status table itself
	#maps real owner+30 states0..8 to-1 or0..4; it is never inferred from troops.
	var status := int(rules["unit_animation_rules"]["status_map"][int(state["status_raw30"])])
	if status == -1: return {}
	var kind := int(state["sprite_types"][0]) if independent_unit else int(state["type_index"])
	var anchor: Vector2i = unit_anchor_point(state,has_e900_pane,pane_field138) if independent_unit else actor_anchor(state["flat_position"])
	var selected := status_icon_anchor(kind,independent_unit)
	return {"graphic_id":int(rules["status_icon_rules"]["graphics"][status]),
		"position":anchor+selected["offset"],"draw_order":anchor.y+40000,
		"rows":1,"columns":8,"frame":frame,"mode":0x8004,"effects":0,
		"aux_flags":0x82000204 if independent_unit else 0x40000205,
		"native_actor_type":0x17 if independent_unit else 0x16,
		"owner_identity_index":int(state["identity_index"]),"owner_anchor_offset":selected["offset"],
		"owner_order_offset":40000,"status_index":status,"period_ms":125,
		"layer":4 if independent_unit else 5,"source_anchor_va":selected["source_va"]}


func status_icon_animation_state(status: int) -> Dictionary:
	#54DD70 bitmap1x8, parent1x4; statuses0/1/4 use the original six-step table.
	return {"frame":0,"period_ms":125,"last_tick":0,"initialized":false,"total_frames":4,
		"frame_sequence":PackedInt32Array(rules["status_icon_rules"]["frame_sequence"]) if status == 0 or status == 1 or status == 4 else PackedInt32Array(),"sequence_cursor":0}


func new_status_actor(status: int,tick: int) -> Dictionary:
	#54DD70 returns the actual532160 owner before caller placement/registration.
	if status==-1:return {"error":OK,"actor":null}
	var actor:=BitmapActor.new(self,tick,-1)
	var command: Dictionary={"graphic_id":int(rules["status_icon_rules"]["graphics"][status]),
		"position":Vector2i.ZERO,"draw_order":0,"rows":1,"columns":8,"actor_columns":4,
		"frame":0,"mode":0x8004,"effects":0,"aux_flags":0,"native_actor_type":0}
	var error:=actor.initialize_bitmap(command,125,-1)
	if error!=OK:return {"error":error}
	if status in [0,1,4]:actor.set_frame_sequence(PackedInt32Array(rules["status_icon_rules"]["frame_sequence"]),0x665a08)
	return {"error":OK,"actor":actor}


func create_status_actor(state: Dictionary,independent_unit: bool,tick: int,target_list: RefCounted,
		has_e900_pane: bool,pane_field138: int) -> Dictionary:
	#532880 case5 /5322E0 case4. Follow offsets only apply to the Unit branch.
	var command:=status_icon_command(state,0,independent_unit,has_e900_pane,pane_field138)
	if command.is_empty():return {"error":OK,"actor":null}
	var made:=new_status_actor(int(command["status_index"]),tick)
	if int(made["error"])!=OK or made["actor"]==null:return made
	var actor: RefCounted=made["actor"]
	actor.owner=state
	actor.write_i32(0x1c,0x17 if independent_unit else 0x16)
	actor.set_position(command["position"])
	actor.set_draw_order(int(command["draw_order"]))
	if independent_unit:actor.set_owner_offset(command["owner_anchor_offset"],40000)
	target_list.register_actor(actor,0x82000204 if independent_unit else 0x40000205)
	return made


func flag_frame_components(color: int, emblem: int, frame: int,
		position: Vector2i, draw_order: int) -> Array[Dictionary]:
	# 405FF0 and4062B0: the flag consists of source shadow, body, and an
	# optional G_Name emblem. Direction3/7 suppress that emblem; the source
	# table moves the shadow after the other two parts for directions2..5.
	assert(color >= 0 and color <= 50 and frame >= 0 and frame < 32)
	var flag: Dictionary = rules["flag_rules"]
	var direction := int(frame / 4)
	var offset: Array = flag["direction_offsets"][direction]
	var shadow_offset: Array = flag["shadow_offset"]
	var shadow := {"graphic_id": int(flag["shadow_graphic"]),
		"position": position + Vector2i(int(shadow_offset[0]), int(shadow_offset[1])),
		"draw_order": draw_order, "effects": 0, "mode": 0}
	var body := {"graphic_id": int(flag["body_graphic_base"]) + color,
		"position": position + Vector2i(int(offset[0]), int(offset[1])),
		"draw_order": draw_order, "effects": 0, "mode": 0,
		"rows": 8, "columns": 4, "frame": frame}
	var result: Array[Dictionary] = []
	var shadow_last := int(flag["shadow_after_body"][direction]) != 0
	if not shadow_last:
		result.append(shadow)
	result.append(body)
	var emblem_row := int(flag["emblem_rows"][direction])
	if emblem >= 0 and emblem < 186 and emblem_row >= 0:
		var bank := int(flag["emblem_bank_by_color"][color])
		result.append({"graphic_id": int(flag["emblem_graphic_bases"][bank]) + emblem,
			"position": body["position"], "draw_order": draw_order,
			"effects": 0, "mode": 0x40, "rows": 6, "columns": 4,
			"frame": emblem_row * 4 + frame % 4})
	if shadow_last:
		result.append(shadow)
	return result


static func flag_animation_state(season_index: int, original_random_phase: int) -> Dictionary:
	# 532880->5389E0: phase is original rnd(4, stream11, 1), supplied by the
	# campaign's original RNG service. Each source flag requests its own value.
	assert(original_random_phase >= 0 and original_random_phase < 4)
	var row := 1 if season_index == 0 or season_index == 1 else 5
	return {"frame": row * 4 + original_random_phase,
		"period_ms": 142, "last_tick": 0, "initialized": false}


static func unit_flag_animation_state(direction: int, original_random_phase: int) -> Dictionary:
	# 538B00 passes actual render+4C directly to5389E0, not the season branch.
	assert(direction >= 0 and direction < 8 and original_random_phase >= 0 and original_random_phase < 4)
	return {"frame": direction * 4 + original_random_phase,
		"period_ms": 142, "last_tick": 0, "initialized": false}


static func refresh_unit_flag_facing(state: Dictionary, direction: int) -> void:
	# 538BA0's owner update sets direction*columns, preserving its clock.
	state["frame"] = direction * 4


static func next_flag_frame(frame: int) -> int:
	# 538920 ignores the scheduler's elapsed-step argument.
	return int(frame / 4) * 4 + (frame + 1) % 4


static func advance_flag_clock(state: Dictionary, native_tick_u32: int) -> bool:
	# 53DB10 specialized to the exact5388F0/5389E0 flag context: start0,
	# total32, unlimited cycles, overridden538920. Keep unsigned TickCount wrap,
	# discard elapsed remainder and advance once even after multiple periods.
	var tick := native_tick_u32 & 0xffffffff
	if not state["initialized"]:
		state["last_tick"] = tick
		state["initialized"] = true
	var elapsed := (tick - int(state["last_tick"])) & 0xffffffff
	if elapsed < int(state["period_ms"]):
		return true
	state["last_tick"] = tick
	state["frame"] = next_flag_frame(int(state["frame"]))
	return true


static func effective_mode(command: Dictionary) -> int:
	# 522A20's priority is bit1, then2, then4, otherwise the original mode.
	# Unit53DEB0 first preserves any explicit nonzero bitmap+14 mode.
	if command.get("effects_only_when_mode_zero", false) and int(command["mode"]) != 0:
		return int(command["mode"])
	var effects := int(command["effects"])
	if effects & 1:
		return 0xf3ffff08
	if effects & 2:
		return 0xf7842108
	if effects & 4:
		return 0xf5fbde08
	return int(command["mode"])


static func order_commands(commands: Array[Dictionary]) -> Array[Dictionary]:
	# 5B9520->5182A0 inserts after equal keys: retain original enqueue order.
	var indexed: Array[Dictionary] = []
	for i in commands.size():
		indexed.append({"ordinal": i, "command": commands[i]})
	indexed.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var a_order := int(a["command"]["draw_order"])
		var b_order := int(b["command"]["draw_order"])
		return a_order < b_order or (a_order == b_order and int(a["ordinal"]) < int(b["ordinal"])))
	var result: Array[Dictionary] = []
	for row: Dictionary in indexed:
		result.append(row["command"])
	return result


func draw_command(surface: RefCounted, command: Dictionary, clip: Rect2i,
		viewport_origin: Vector2i, use_mmx: bool) -> Error:
	return _draw_source_sprite(surface,command,clip,viewport_origin,use_mmx,-1)


static func unit_outline_amount(bitmap_mode: int) -> int:
	# 53DF5E->5C7FB0->53DE10: only low-mode bit2 selects its encoded alpha.
	if (bitmap_mode & 2) != 0:
		return mini((bitmap_mode & 0xffffffff) >> 8,255)
	return 255


func draw_occlusion_command(surface: RefCounted, command: Dictionary,
		bitmap_flags44: int, clip: Rect2i, viewport_origin: Vector2i, use_mmx: bool) -> Error:
	# 5347A0's separate source pass, then53DEB0/5BD960. Preserve the regular
	# draw even when bitmap+44 is set: this pass adds the source edge treatment.
	if int(command.get("native_actor_type",-1)) != 0x17 or (int(command["aux_flags"]) & 0x400) == 0 or bitmap_flags44 == 0:
		return OK
	return _draw_source_sprite(surface,command,clip,viewport_origin,use_mmx,unit_outline_amount(int(command["mode"])))


func _draw_source_sprite(surface: RefCounted, command: Dictionary, clip: Rect2i,
		viewport_origin: Vector2i, use_mmx: bool, occlusion_amount: int) -> Error:
	# Both original bitmap draw entries test raw+14 mask1 before mode effects.
	if (int(command["mode"]) & 1) != 0:
		return OK
	var mode := effective_mode(command)
	#Some original compound labels bind already-registered Common bitmaps
	#explicitly; they do not extend the map's lazy actor registration tables.
	var ref: Dictionary = command["bitmap_binding"] if command.has("bitmap_binding") else resource_ref(int(command["graphic_id"]))
	if ref.is_empty():
		last_error = "Original map actor resource is not registered"
		return ERR_DOES_NOT_EXIST
	var source: Dictionary = bitmap_data.read_indexed_image(str(ref["member"]), int(ref["image_index"]))
	if source.is_empty():
		return ERR_FILE_CORRUPT
	var source_rect := Crop.request_rect(int(command["graphic_id"]), int(ref["descriptor_u32"]),
		Vector2i(int(source["width"]), int(source["height"])))
	if command.has("source_crop_size"):
		#404950 limits the child clip to an actual sub-size of its source bitmap.
		var size: Vector2i=command["source_crop_size"]
		assert(size.x>=0 and size.y>=0 and size.x<=source_rect.size.x and size.y<=source_rect.size.y)
		source_rect.size=size
	if command.has("columns"):
		var cell := Crop.cell_rect(source_rect.size, int(command["rows"]), int(command["columns"]), int(command["frame"]))
		cell.position += source_rect.position
		source_rect = cell
	var destination: Vector2i = command["position"] - viewport_origin
	var visible := Rect2i(destination, source_rect.size).intersection(clip).intersection(Rect2i(0, 0, int(surface.width), int(surface.height)))
	if not visible.has_area():
		return OK
	var start := source_rect.position + visible.position - destination
	var pixels: PackedByteArray = source["pixels"]
	var cropped := PackedByteArray()
	cropped.resize(visible.size.x * visible.size.y)
	for y in visible.size.y:
		var offset: int = (start.y + y) * int(source["stride"]) + start.x
		for x in visible.size.x:
			cropped[y * visible.size.x + x] = pixels[offset + x]
	var colors: PackedByteArray = bitmap_data.palette_quads(str(ref["palette_member"]), int(ref["palette_index"]))
	if occlusion_amount >= 0:
		surface.blit_unit_occlusion(cropped,visible.size.x,visible.size,colors,visible.position,occlusion_amount,use_mmx)
		return OK
	return surface.blit_native(cropped, visible.size.x, visible.size, colors,
		visible.position, mode, 0, false, use_mmx)
