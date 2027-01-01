extends RefCounted
## Select the original layered backdrop for both sides of a weapon tactic.

const Definitions = preload("res://core/sim/path_costs.gd")
const GARRISON_SCENERY := [1, 0, 1, 0, 2, 2, 1]


static func layers(season: int, terrain: CampaignTerrain, source: Dictionary,
		target: Dictionary, contact: bool) -> Array[Dictionary]:
	var attacker := _scenery(terrain, source)
	var defender := _scenery(terrain, target)
	var result: Array[Dictionary] = []
	_background(result, defender, season, false)
	_background(result, attacker, season, true)
	if contact:
		_combined_terrain(result, attacker, defender)
	else:
		_terrain_foreground(result, defender, false)
		_terrain_foreground(result, attacker, true)
	if defender["garrison"] == 0:
		result.append(_layer(54, 200, 120))
	if attacker["garrison"] >= 0:
		var foreground: Array = [[55, 80, 168], [51, 0, 152], [53, 24, 192]][attacker["garrison"]]
		result.append(_layer(foreground[0], foreground[1], foreground[2]))
	return result


static func tower_overlays(source: Dictionary, target: Dictionary) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	if garrison(target) == 2:
		result.append(_layer(56, 488, 56))
		result.append(_layer(56, 848, 236))
	if garrison(source) == 2:
		result.append(_layer(57, 120, 240))
		result.append(_layer(57, 480, 420))
	return result


static func _scenery(terrain: CampaignTerrain, unit: Dictionary) -> Dictionary:
	var cell: Vector2i = unit["cell"]
	var index := cell.y * terrain.width + cell.x
	return {"terrain": terrain.terrain_groups[index], "above_lowland": terrain.levels[index] > 3,
		"terrain_state": terrain.terrain_states[index], "garrison": garrison(unit)}


static func garrison(unit: Dictionary) -> int:
	if int(unit["building_type"]) < 0:
		return -1
	var category: int = Definitions.BUILDING_CLASSES[unit["building_type"]]
	return GARRISON_SCENERY[category] if category < GARRISON_SCENERY.size() else -1


static func _background(result: Array[Dictionary], side: Dictionary, season: int, attacking: bool) -> void:
	var garrison: int = side["garrison"]
	if garrison in [1, 2]:
		if not attacking:
			result.append(_layer(50 if garrison == 1 else 52, 144, 0 if garrison == 1 else 24))
		return
	var record := 0
	var high: int = int(side["above_lowland"])
	var road_state: int = side["terrain_state"]
	match int(side["terrain"]):
		0:
			record = (12 if season == 2 else 14 if season == 3 else 10) + high * 6
		1:
			record = 6 + high * 2
		2, 7:
			record = 2 if season == 2 else 4 if season == 3 else 0
		3:
			record = 24 if road_state == 1 else 22
		4:
			record = 28 if road_state in [3, 4] else 26
		5:
			record = 32 if road_state in [3, 4] else 30
	result.append(_layer(record + int(not attacking), 24 if attacking else 144, 104))


static func _terrain_foreground(result: Array[Dictionary], side: Dictionary, attacking: bool) -> void:
	var record := -1
	match int(side["terrain"]):
		0, 1, 2, 3, 7:
			record = 44 if attacking else 45
		4:
			record = 46 if attacking else 47
		5:
			record = 46 if attacking else 49 if side["terrain_state"] == 3 else 48
	if record >= 0:
		result.append(_layer(record, 144, 184 if attacking else 144))


static func _combined_terrain(result: Array[Dictionary], attacker: Dictionary, defender: Dictionary) -> void:
	var from: int = int(attacker["terrain"]) if attacker["terrain"] != 7 else 2
	var to: int = int(defender["terrain"]) if defender["terrain"] != 7 else 2
	var from_crossing: bool = attacker["terrain_state"] == 3
	var to_crossing: bool = defender["terrain_state"] == 3
	if from < 4 and to == 4:
		result.append(_layer(39, 120, 200) if to_crossing else _layer(35, 72, 184))
	elif from < 4 and to == 5:
		result.append(_layer(43 if to_crossing else 42, 176, 176))
	elif from == 4 and to < 4:
		result.append(_layer(40, 160, 192) if from_crossing else _layer(36, 120, 168))
	elif from == 4 and to == 4:
		var record := (38 if to_crossing else 41) if from_crossing else (37 if to_crossing else 34)
		result.append(_layer(record, 64, 104))


static func _layer(record: int, x: int, y: int) -> Dictionary:
	return {"image": record, "position": Vector2i(x, y)}
