extends RefCounted
## Original formation sprites for one army at a fixed map position.
## Animation clocks and flags are managed by the map presentation.

const CONTACT_ATTACK_BANKS := [[3], [3], [3], [3], [3], [3, 4], [3, 4], [3, 4, 5], [5], [5],
	[6], [5], [4], [7], [5], [4], [5], [4], [5], [5, 4]]
const RANGED_ATTACK_BANKS := [5, 5, 5, 5, 5, -1, 5, 5, 5, 5, -1, 5, -1, 7, 5, -1, 5, -1, 5, 5]

var rules: Dictionary
var geometry: MapGeometry


class Turn:
	# Fixed per-layer delays from the original two layer-seeded rolls.
	const LOOK_DELAY := [10, 13, 13, 12, 12]
	const RETURN_DELAY := [10, 18, 18, 12, 12]
	var wait := 0
	var target := 0
	var step := 0
	var status_wait := 0

	func advance(animation: Dictionary, actor: Dictionary, status: int, combat: bool, idle: bool) -> int:
		var layer: int = actor["layer"]
		var heading: int = actor["heading"]
		var condition := int(animation["status_map"][status])
		if condition < 0:
			status_wait = 0
		if condition >= 0 or not idle:
			wait = 0
			step = 0
			if condition >= 0 and (layer != 0 or actor["ordinal"] != 0):
				if status_wait > 0:
					status_wait -= 1
				elif condition != 4:
					var row: Array = animation["status_turns"][condition]
					status_wait = int(row[0])
					return (heading + int(row[layer + 1])) & 7
			return heading
		if layer == 0:
			return heading
		if wait > 0:
			wait -= 1
		elif step == 0 or heading == target:
			target = actor["outward"]
			if target == heading:
				target = 0
			wait = LOOK_DELAY[layer]
			step = 1
		elif step > (1 if combat else 3):
			target = 0
			wait = RETURN_DELAY[layer]
			step = 1
		else:
			# Four steps either way is a tie. Turn toward the lower heading.
			wait = 3
			step += 1
			return (heading + (1 if ((target - heading) & 7) < 4 else -1)) & 7
		return heading


static func movement_heading(first: Vector2i, second: Vector2i) -> int:
	var x := second.x - first.x
	var y := second.y - first.y
	if 3 * x - 2 * y < 0:
		if 3 * x + 2 * y > 0:
			return 3
		if 6 * y + x > 0:
			return 4
		return 5 + int(x - 6 * y > 0)
	if x - 6 * y < 0:
		return 2
	if 6 * y + x >= 0:
		return 1
	return (int(3 * x + 2 * y >= 0) - 1) & 7


func _init(map_geometry: MapGeometry) -> void:
	geometry = map_geometry
	rules = JSON.parse_string(FileAccess.get_file_as_string("res://imported/map/units.json"))


static func formation_amplitude(morale: int, layer: int, ordinal: int) -> int:
	if layer == 0:
		return clampi(2 * (100 - morale), 0, 100)
	return 0 if ordinal == 0 else clampi(100 - morale, 0, 100)


static func formation_shift(animation: Dictionary, phase: int, offset: Vector2i,
		amplitude: int, military_status: int) -> Vector2i:
	var step := phase & 127
	var wave := int(animation["quarter_wave"][mini(step, 128 - step)])
	if phase >= 128:
		wave = -wave
	var status := int(animation["status_map"][military_status])
	var coefficient := 35 if status == -1 else int(animation["status_wave_coefficients"][status])
	var percent := ((wave + 256) / 2) * amplitude * coefficient / 25600
	return offset * percent / 100


static func attack_bank(kind: int, contact: bool, rng: RandomNumberGenerator) -> int:
	if not contact:
		return RANGED_ATTACK_BANKS[kind]
	var choices: Array = CONTACT_ATTACK_BANKS[kind]
	return choices[rng.randi_range(0, choices.size() - 1)]


func sprite_types(state: GameState, army: GameState.Army, terrain: RefCounted) -> Dictionary:
	return sprite_types_at(state, army, terrain, army.position)


func sprite_types_at(state: GameState, army: GameState.Army, terrain: RefCounted, position: Vector2i) -> Dictionary:
	var cell := position / 5
	var water: bool = terrain.terrain_groups[cell.y * terrain.width + cell.x] == 4 and (army.military_flags & 3) == 0
	var definition := (20 if army.ship == -1 else army.ship) if water else army.formation
	if definition < 0 or definition >= rules["definition_sprite_types"].size():
		return {"error": ERR_UNAVAILABLE}
	var kind := int(rules["definition_sprite_types"][definition])
	var types := PackedInt32Array()
	if water:
		types = PackedInt32Array([kind if definition >= 20 and definition <= 26 else 16, -1, -1, -1, -1])
	elif definition >= 8 and definition <= 11:
		types = PackedInt32Array([kind, 0, 0, 0, 0])
	else:
		types = PackedInt32Array([kind, kind, kind, kind, kind])
	var force: GameState.Force = state.forces.get(army.owner)
	if force == null or not state.forces.has(force.parent_force):
		return {"error": ERR_UNAVAILABLE}
	force = state.forces[force.parent_force]
	if not state.forces.has(force.parent_force):
		return {"error": ERR_UNAVAILABLE}
	force = state.forces[force.parent_force]
	var imperial := force.rank == 0
	var emperor: RefCounted = state.cities.get(state.emperor_city) if state.emperor_city >= 0 else state.facilities.get(state.emperor_facility)
	if not imperial and emperor == null and (state.emperor_city >= 0 or state.emperor_facility >= 0):
		return {"error": ERR_UNAVAILABLE}
	if not imperial and emperor != null and state.forces.has(emperor.owner):
		var emperor_force: GameState.Force = state.forces[emperor.owner]
		if not state.forces.has(emperor_force.parent_force):
			return {"error": ERR_UNAVAILABLE}
		emperor_force = state.forces[emperor_force.parent_force]
		if not state.forces.has(emperor_force.parent_force):
			return {"error": ERR_UNAVAILABLE}
		imperial = state.forces[emperor_force.parent_force].ruler == force.ruler
	if imperial:
		for i in 5:
			if types[i] == 0:
				types[i] = 3
	return {"error": OK, "types": types}


func components(rectangle: Rect2i, types: PackedInt32Array, banks: PackedInt32Array, direction: int) -> Dictionary:
	var size_index := rectangle.size.x - 4
	var center := _project_rect(rectangle)
	var result: Array[Dictionary] = []
	for layer in 5:
		var kind := types[layer]
		if kind < 0 or kind >= 20:
			continue
		var group := int(rules["source_groups"][kind])
		if group == 0 and int(rules["source_groups"][types[0]]) == 2:
			group = 2
		var index := size_index * 3 + group
		if index < 0 or index >= rules["formations"].size():
			return {"error": ERR_UNAVAILABLE}
		var formation: Dictionary = rules["formations"][index]
		var count := int(formation["counts"][0 if layer == 0 else 1])
		var offsets: Array = formation["layers"][layer]["rows"]
		var base := int(rules["graphic_bases"][banks[layer]][kind])
		if base < 0:
			return {"error": ERR_UNAVAILABLE}
		var anchor: Array = rules["sprite_anchors"][kind]
		for ordinal in count:
			var offset: Array = offsets[ordinal]
			var delta := Vector2i(int(offset[0]), int(offset[1]))
			var point := center + delta
			var cell := _flat_cell(point)
			result.append({"graphic": base + direction, "flat_cell": cell,
				"position": raised_at(point, cell) - Vector2i(int(anchor[0]), int(anchor[1])),
				"flat_point": point, "flat_offset": delta, "order": point.y + 30000, "layer": layer, "ordinal": ordinal})
	return {"error": OK, "components": result}


func flag_anchor(rectangle: Rect2i, kind: int, direction: int, ordinal: int) -> Dictionary:
	var anchor := _raised(_project_rect(rectangle))
	var order := anchor.y + 30100
	if kind < 16:
		return {"position": anchor - Vector2i(34, 68), "order": order}
	var key := str(kind)
	if kind == 19:
		key = "19_second" if ordinal != 0 else "19_first"
	var rule: Dictionary = rules["flag_offsets"][key]
	var offset: Array = rule["position_offsets"][direction]
	return {"position": anchor + Vector2i(int(offset[0]), int(offset[1])),
		"order": order + int(rule["order_offsets"][direction])}


func flag_identity(state: GameState, army: GameState.Army) -> Dictionary:
	if army.officers.is_empty() or not state.persons.has(army.officers[0]):
		return {"error": ERR_UNAVAILABLE}
	var force: GameState.Force = state.forces.get(army.owner)
	if force == null or not state.forces.has(force.parent_force):
		return {"error": ERR_UNAVAILABLE}
	force = state.forces[force.parent_force]
	if not state.forces.has(force.parent_force):
		return {"error": ERR_UNAVAILABLE}
	force = state.forces[force.parent_force]
	var commander: GameState.Person = state.persons[army.officers[0]]
	return {"error": OK, "color": force.color, "emblem": 0 if commander.status == 0 else commander.emblem}


func _project(point: Vector2i) -> Vector2i:
	return Vector2i(((point.x - point.y) * 64 / 2) / 5 + geometry.cells.x * 32,
		((point.x + point.y + 1) * 32 / 2) / 5)


func _project_rect(rectangle: Rect2i) -> Vector2i:
	var a := _project(Vector2i(rectangle.position.x, rectangle.end.y))
	var b := _project(Vector2i(rectangle.end.x, rectangle.position.y))
	var c := _project(rectangle.position)
	var d := _project(rectangle.end)
	return Vector2i((a.x + b.x) / 2, (c.y + d.y) / 2)


func occluded(point: Vector2i, terrain: CampaignTerrain, state: GameState, hidden: Dictionary) -> bool:
	var cell := _flat_cell(point)
	return cell_occluded(cell, sight_locations(cell, terrain), state, hidden)


# Region assignments are fixed for this terrain. Building occupancy and
# demolition visibility must still be evaluated against the current state.
func sight_locations(anchor: Vector2i, terrain: CampaignTerrain) -> Vector2i:
	var locations := Vector2i(-1, -1)
	for depth in 2:
		var cell := anchor + Vector2i.ONE * (depth + 1)
		var square := cell.y * terrain.width + cell.x
		if geometry.contains(cell) and terrain.contains(square) and (terrain.construction_flags[square] & 1):
			locations[depth] = terrain.region_location(square)
	return locations


func cell_occluded(anchor: Vector2i, locations: Vector2i, state: GameState, hidden: Dictionary) -> bool:
	var first := anchor + Vector2i.ONE
	for depth in 2:
		var location := locations[depth]
		if location < 0 or hidden.has(location):
			continue
		var building := state.building(location)
		if building == null or building.military_status == 0 or not building.cell_rect.has_point(first + Vector2i.ONE * depth):
			continue
		var kind: int = building.building_type
		if kind == 0:
			if not building.cell_rect.grow(-1).has_point(first):
				return true
		elif depth == 0 or (kind >= 2 and kind <= 5):
			return true
	return false


func _flat_cell(point: Vector2i) -> Vector2i:
	var column := point.x / 32
	var row := point.y / 16
	var x := point.x % 32
	var y := point.y % 16
	if (column + row) % 2 == geometry.cells.y % 2:
		if (x + 2 * y) * 16 > 512:
			column += 1
			row += 1
	else:
		if (x - 2 * y) * 16 > 0:
			column += 1
		else:
			row += 1
	column -= geometry.cells.y
	row -= (1 if row >= 0 else 0) + 1
	return Vector2i((row + column) / 2, (row - column) / 2)


func _raised(point: Vector2i) -> Vector2i:
	return raised_at(point, _flat_cell(point))


func raised_at(point: Vector2i, cell: Vector2i) -> Vector2i:
	if not geometry.contains(cell):
		return point
	return point - Vector2i(0, geometry.level(cell) * 10 - 10)
