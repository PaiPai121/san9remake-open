extends RefCounted
## Prepares speech from daily military activity without changing the live state or RNG.

const TEMPLATE := "res://imported/messages/marching.json"
const AttackRange = preload("res://core/rules/attack_range.gd")
const Definitions = preload("res://core/data/army_definitions.gd")
const Geometry = preload("res://core/sim/army_geometry.gd")
const BuildingTypes = preload("res://core/sim/path_costs.gd")
const Transport = preload("res://core/commands/troop_transport.gd")
const Construction = preload("res://core/commands/construction.gd")
const GROUPS := ["status", "demolition", "ram", "siege_tower", "catapult", "elephant", "naval_arrow", "ramming",
	"defending", "contact", "outnumbered", "converging", "advantaged", "disadvantaged", "ranged_approach", "melee",
	"low_morale", "marching", "advancing", "construction"]
const COMBAT_LINES := {9: "ram", 8: "siege_tower", 10: "catapult", 11: "elephant",
	20: "naval_arrow", 22: "naval_arrow", 23: "naval_arrow", 21: "ramming"}
const TARGET_COMMANDER_GROUPS := ["naval_arrow", "ramming", "defending", "contact", "outnumbered",
	"converging", "advantaged", "disadvantaged", "ranged_approach", "melee"]
const DISPOSITION_FILTERED_GROUPS := ["status", "demolition", "ram", "siege_tower", "catapult",
	"elephant", "naval_arrow", "ramming", "ranged_approach", "melee"]
const THREE_DISPOSITION_GROUPS := ["ram", "siege_tower", "catapult", "elephant", "naval_arrow", "ramming",
	"ranged_approach", "melee"]
static var _data := {}


static func prepare_common(state: GameState, terrain: RefCounted = null) -> Dictionary:
	var ids: Array[int] = []
	for id: int in state.cities:
		ids.append(id)
	for id: int in state.facilities:
		ids.append(50 + id)
	for id: int in state.armies:
		ids.append(id)
	ids.sort()
	var selected := {}
	for group: String in GROUPS:
		selected[group] = []
	var definitions := Definitions.new(state.scenario_id, state)
	for id: int in ids:
		var military := _military(state, id)
		if military.military_status == 0 or military.officers.is_empty():
			continue
		var flags: int = military.military_flags
		var embedded := (flags & 1) != 0
		var combat := (flags & 0x400000) != 0 if embedded else (flags & (4 | 0x400000)) != 0
		var order: int = _effective_order(military)
		var group := "silent"
		if military.military_status in [5, 6, 7]:
			group = "status"
		elif combat:
			if terrain == null:
				return {"error": ERR_UNAVAILABLE, "reason": "Combat speech requires campaign terrain", "military": id}
			var result := _combat_group(state, terrain, definitions, military, id)
			if result["error"] != OK:
				return result
			group = result["group"]
		elif (flags & 3) == 0 and military.morale <= 40:
			group = "low_morale"
		elif order == 38:
			group = "marching"
		elif order in range(39, 52) and (flags & 0x80000) == 0:
			if military is GameState.Army and ((Construction.is_order(order) and terrain != null) \
					or (order in [39, Transport.ORDER] and state.building(military.target_building) != null)):
				group = "advancing"
			else:
				return {"error": ERR_UNAVAILABLE, "reason": "Advancing speech requires an order destination", "military": id, "order": order}
		if group == "silent" and (flags & 0x80000) != 0:
			if military is GameState.Army and terrain != null and Construction.is_order(order):
				group = "construction"
			else:
				return {"error": ERR_UNAVAILABLE, "reason": "Construction speech requires a project", "military": id}
		if group != "silent":
			selected[group].append(id)
	var rng := RandomNumberGenerator.new()
	rng.state = state.rng.state
	var events := []
	for selected_group: String in GROUPS:
		for id: int in selected[selected_group]:
			var military := _military(state, id)
			var people := _speakers(state, military, selected_group)
			if people.is_empty() or rng.randi_range(0, 99) >= 15:
				continue
			var chosen := 0 if people.size() == 1 else rng.randi_range(0, people.size() - 1)
			var person: GameState.Person = state.persons[people[chosen]]
			var target_person: GameState.Person = null
			if selected_group in TARGET_COMMANDER_GROUPS:
				var target := _military(state, military.combat_target)
				if target == null or target.military_status == 0:
					continue
				var commander: int = int(target.officers[0]) if target is GameState.Army and not target.officers.is_empty() else -1
				if not target is GameState.Army:
					commander = target.commander
				target_person = state.persons.get(commander)
				if target_person == null:
					continue
			var destination := PackedByteArray()
			var group := selected_group
			if group == "construction":
				var cell := _cell(military)
				var project := state.building(terrain.region_location(cell.y * terrain.width + cell.x))
				if project == null:
					return {"error": ERR_UNAVAILABLE, "reason": "Construction speech requires the current region", "military": id}
				group = "construction_started" if project.durability < 2 * project.max_durability / 3 else "construction_nearly_done"
				destination = project.name_code
			elif group == "advancing":
				if Construction.is_order(military.order_type):
					var district := Construction.district_for(terrain, military)
					destination = String(terrain.construction_districts[district]["name_hex"]).hex_decode()
				else:
					destination = state.building(military.target_building).name_code
			var text := line(person, rng.randi_range(0, _variant_count(group) - 1), group, target_person, destination)
			if text.is_empty():
				return {"error": ERR_FILE_CORRUPT, "reason": "Missing original military speech", "group": group, "military": id}
			if not state.forces.has(military.owner):
				return {"error": ERR_UNAVAILABLE, "reason": "Speech speaker's force is not represented"}
			var parent: int = state.forces[military.owner].parent_force
			if not state.forces.has(parent) or not state.forces.has(state.forces[parent].parent_force):
				return {"error": ERR_UNAVAILABLE, "reason": "Speech speaker's force relationship is outside the campaign"}
			var color: int = state.forces[state.forces[parent].parent_force].color
			events.append({"type": "speech", "military": id, "speaker": person.id, "color": color, "square": _cell(military), "text": text})
	return {"error": OK, "events": events, "rng_before": state.rng.state, "rng_after": rng.state}


static func _military(state: GameState, id: int) -> RefCounted:
	return state.building(id) if id < 250 else state.armies.get(id)


static func _cell(military: RefCounted) -> Vector2i:
	return military.position / 5 if military is GameState.Army else military.cell


static func _effective_order(military: RefCounted) -> int:
	return 52 if military.military_status in [4, 7] else military.order_type


static func _speakers(state: GameState, military: RefCounted, group: String) -> Array:
	if group == "contact":
		return military.officers.filter(func(id: int) -> bool:
			var person: GameState.Person = state.persons[id]
			return person.location == military.id and person.disposition in [0, 1] \
				and person.status in [0, 1, 2, 3] and person.formation_position in range(3))
	if group in DISPOSITION_FILTERED_GROUPS:
		return military.officers.filter(func(id: int) -> bool: return state.persons[id].disposition != 3)
	return military.officers


static func _combat_army_group(state: GameState, terrain: RefCounted, army: GameState.Army) -> Dictionary:
	return _combat_group(state, terrain, Definitions.new(state.scenario_id, state), army, army.id)


static func _combat_group(state: GameState, terrain: RefCounted, definitions: RefCounted, military: RefCounted, id: int) -> Dictionary:
	var target_id: int = military.combat_target
	var target := _military(state, target_id)
	var active_target: bool = target != null and target.military_status != 0
	var building_target: bool = target != null and target_id < 250
	if not _speakers(state, military, "demolition").is_empty():
		if building_target and target.building_type in range(BuildingTypes.BUILDING_CLASSES.size()) \
				and BuildingTypes.BUILDING_CLASSES[target.building_type] in [7, 8, 9, 10]:
			return {"error": OK, "group": "demolition"}
		var formation := _formation(terrain, definitions, military)
		if formation["error"] != OK:
			return formation
		var kind: int = formation["formation"]
		if COMBAT_LINES.has(kind):
			if building_target:
				return {"error": OK, "group": COMBAT_LINES[kind]}
			if active_target and kind not in [9, 11]:
				var ship := _formation(terrain, definitions, target)
				if ship["error"] != OK:
					return ship
				if int(ship["formation"]) in range(20, 27):
					return {"error": OK, "group": COMBAT_LINES[kind]}
	if active_target and (military.military_flags & 1) != 0:
		return {"error": OK, "group": "defending"}
	var contact := false
	if active_target:
		var source_rect := _footprint(state, terrain, military, id)
		contact = source_rect.grow(5).intersects(_footprint(state, terrain, target, target_id))
		if contact and _effective_order(military) in range(38, 53) and military.formation not in [-1, 12, 13, 14, 24, 25, 27] \
				and not _speakers(state, military, "contact").is_empty():
			return {"error": OK, "group": "contact"}
	var count := _attacker_count(state, terrain, id)
	if count["error"] != OK:
		return count
	if count["value"] > 1:
		return {"error": OK, "group": "outnumbered"}
	if active_target:
		count = _attacker_count(state, terrain, target_id)
		if count["error"] != OK:
			return count
		if count["value"] > 1:
			return {"error": OK, "group": "converging"}
		if military.soldiers >= 3000:
			return {"error": OK, "group": "advantaged" if military.soldiers >= target.soldiers * 2 else "disadvantaged"}
		return {"error": OK, "group": "melee" if contact else "ranged_approach"}
	return {"error": OK, "group": "silent"}


static func _formation(terrain: RefCounted, definitions: RefCounted, military: RefCounted) -> Dictionary:
	var cell := _cell(military)
	var square: int = cell.y * terrain.width + cell.x
	if not terrain.contains(square):
		return {"error": ERR_UNAVAILABLE, "reason": "Military speech position is outside the loaded map"}
	var ship: int = military.ship if military is GameState.Army else -1
	return definitions.effective_formation(military.formation, ship, military.military_status, _effective_order(military), terrain.terrain_groups[square] == 4)


static func _footprint(state: GameState, terrain: RefCounted, military: RefCounted, id: int) -> Rect2i:
	return Geometry.subcell_rect(military, terrain) if military is GameState.Army else terrain.building_rect(state, id)


static func _attacker_count(state: GameState, terrain: RefCounted, target_id: int) -> Dictionary:
	var target := _military(state, target_id)
	if target == null:
		return {"error": ERR_UNAVAILABLE}
	var count := 0
	for source: GameState.Army in state.armies.values():
		if source.id == target_id or source.soldiers <= 0 or source.military_status not in [1, 5, 8] or (source.military_flags & 3) != 0 or source.combat_target != target_id:
			continue
		var reach := AttackRange.army_in_army_range(state, terrain, source.id, target_id) if target is GameState.Army else AttackRange.building_in_range(state, terrain, source.id, target_id)
		if reach["error"] != OK:
			return reach
		if reach["value"]:
			count += 1
	return {"error": OK, "value": count}


static func line(person: GameState.Person, variant: int, group: String = "marching", target: GameState.Person = null, destination := PackedByteArray()) -> PackedByteArray:
	var variant_count := _variant_count(group)
	if variant < 0 or variant >= variant_count:
		return PackedByteArray()
	var group_bases := {"status": 0x2c3a, "demolition": 0x2c4c, "ram": 0x2b7e, "siege_tower": 0x2b85,
		"catapult": 0x2b8c, "elephant": 0x2b93, "naval_arrow": 0x2b9a, "ramming": 0x2ba1,
		"defending": 0x2ba8, "contact": 0x2bb1, "outnumbered": 0x2bb7, "converging": 0x2bc0,
		"advantaged": 0x2bc9, "disadvantaged": 0x2bd2, "ranged_approach": 0x2bdb, "melee": 0x2be2,
		"low_morale": 0x2be9, "marching": 0x2bf2, "advancing": 0x2bfb,
		"construction_started": 0x2c0d, "construction_nearly_done": 0x2c04}
	if not group_bases.has(group):
		return PackedByteArray()
	if _data.is_empty():
		_data = JSON.parse_string(FileAccess.get_file_as_string(TEMPLATE))
	var disposition := person.disposition if person.disposition in [0, 1, 2] else 3
	var per_gender := 3 if group in THREE_DISPOSITION_GROUPS else 4
	var offset := (0 if person.female else per_gender) + mini(disposition, per_gender - 1)
	if group == "contact":
		if person.female:
			offset = 0 if disposition == 0 else 1
		elif person.character_key == 1:
			offset = 2
		else:
			offset = 3 if disposition == 0 else 4
	var id: int = int(group_bases[group]) + offset
	var variants: Array = _data["lines"].get(str(id), [])
	if variants.size() != variant_count:
		return PackedByteArray()
	var raw := String(variants[variant]).hex_decode()
	var text := PackedByteArray()
	var cursor := 0
	while cursor < raw.size():
		if raw[cursor] == 2:
			var token := raw.slice(cursor, cursor + 3)
			if token == PackedByteArray([2, 0x3d, 0xa8]) and not destination.is_empty():
				text.append_array(_without_terminator(String(_data["city_prefix"]).hex_decode()))
				text.append_array(_without_terminator(destination))
			elif token in [PackedByteArray([2, 1, 0xda]), PackedByteArray([2, 2, 0xda])]:
				var named: GameState.Person = person if token[1] == 1 else target
				if named == null:
					return PackedByteArray()
				text.append_array(_without_terminator(String(_data["person_prefix"]).hex_decode()))
				text.append_array(_without_terminator(named.surname_code))
				text.append_array(_without_terminator(named.given_name_code))
			else:
				return PackedByteArray()
			text.append_array(_without_terminator(String(_data["person_suffix"]).hex_decode()))
			cursor += 3
		else:
			text.append(raw[cursor])
			cursor += 1
	text.append(0)
	return text


static func _variant_count(group: String) -> int:
	return 2 if group == "demolition" else 3


static func _without_terminator(bytes: PackedByteArray) -> PackedByteArray:
	var end := bytes.find(0)
	return bytes if end < 0 else bytes.slice(0, end)
