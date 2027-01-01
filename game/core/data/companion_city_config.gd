extends RefCounted
## Text exchange with the 2014 Companion's San9PKHardCity.txt.

const WorldEdit := preload("res://core/commands/world_edit.gd")
const TACTICS := [9, 10, 11, 23, 24, 25, 26, 27, 28, 29, 30, -1]
const CAPS := ["max_garrison", "max_durability", "max_order", "commerce_max", "agriculture_max"]
const CITY_COUNT := 50


static func decode(text: String) -> Array[Dictionary]:
	var lines := text.strip_edges().split("\n")
	if lines.size() != CITY_COUNT * 5:
		return []
	var words := PackedInt64Array()
	for line in lines:
		var number := line.strip_edges()
		if not number.is_valid_int():
			return []
		var value := number.to_int()
		if value < -2147483648 or value > 2147483647:
			return []
		words.append(value)

	var records: Array[Dictionary] = []
	for id in CITY_COUNT:
		var first := words[id * 2]
		var second := words[id * 2 + 1]
		var tactic := first & 15
		if tactic >= TACTICS.size():
			return []
		var record := {
			"defense_tactic": TACTICS[tactic],
			"fortified_coverage": (first & 16) != 0,
			"extended_attack_range": (first & 32) != 0,
			"resident_merchant": (first & 128) != 0,
		}
		var units := [(first >> 8) & 255, (first >> 16) & 255, (first >> 24) & 255, second & 255, (second >> 8) & 255]
		for index in CAPS.size():
			var field: String = CAPS[index]
			var limits: Vector3i = WorldEdit.COMPANION_CITY_CAPS[field]
			if units[index] < limits.x:
				return []
			record[field] = mini(units[index], limits.y) * limits.z
		var offset := CITY_COUNT * 2 + id * 3
		var neighbors: Array[int] = []
		for index in 8:
			var neighbor := (words[offset + index / 4] >> ((index % 4) * 8)) & 255
			if neighbor > CITY_COUNT:
				return []
			neighbors.append(neighbor)
		var days := words[offset + 2]
		if days not in range(20, 101):
			return []
		record["attack_neighbors"] = neighbors
		record["attack_day_limit"] = days
		records.append(record)
	return records


static func encode(records: Array[Dictionary]) -> String:
	var cities := PackedStringArray()
	var links := PackedStringArray()
	for record in records:
		var flags := TACTICS.find(record["defense_tactic"])
		flags |= int(record["fortified_coverage"]) << 4
		flags |= int(record["extended_attack_range"]) << 5
		flags |= int(record["resident_merchant"]) << 7
		cities.append(str(flags | (int(record["max_garrison"]) / 10000 << 8)
			| (int(record["max_durability"]) / 100 << 16) | (int(record["max_order"]) / 100 << 24)))
		cities.append(str(int(record["commerce_max"]) / 100 | (int(record["agriculture_max"]) / 100 << 8)))
		var neighbors: Array = record["attack_neighbors"]
		for half in 2:
			var packed := 0
			for slot in 4:
				packed |= int(neighbors[half * 4 + slot]) << (slot * 8)
			links.append(str(packed))
		links.append(str(record["attack_day_limit"]))
	cities.append_array(links)
	return "\n".join(cities) + "\n"


static func from_campaign(state: GameState, preset: Array[Dictionary]) -> Array[Dictionary]:
	# A regional scenario may have no instantiated object for an inactive city.
	# Keep the imported setting for it, or use the selected scenario's source data.
	var source := CampaignLoader.scenario_info(state.scenario_id)
	var records: Array[Dictionary] = []
	for id in CITY_COUNT:
		var city: GameState.City = state.cities.get(id)
		if city == null:
			if not preset.is_empty():
				records.append(preset[id])
				continue
			var original: Dictionary = source.cities[id]
			city = GameState.City.new()
			city.id = id
			city.max_durability = int(original["max_durability"])
			city.commerce_max = int(original["commerce_max"])
			city.agriculture_max = int(original["agriculture_max"])
			city.fortified_coverage = bool(original["fortified_coverage"])
			city.extended_attack_range = bool(original["extended_attack_range"])
			city.defense_tactic = int(source.rules["city_defense_tactics"][id])
			if state.head_mode in [0, 1]:
				for tactic: int in CampaignLoader.OPENING_GARRISON_TACTICS:
					if id in CampaignLoader.OPENING_GARRISON_TACTICS[tactic]:
						city.defense_tactic = tactic
						break
		var record := {
			"defense_tactic": city.defense_tactic,
			"fortified_coverage": city.fortified_coverage,
			"extended_attack_range": city.extended_attack_range,
			"resident_merchant": city.resident_merchant,
			"attack_neighbors": WorldEdit.city_neighbor_slots(state, city),
			"attack_day_limit": city.attack_day_limit if city.attack_day_limit > 0 else WorldEdit.COMPANION_ATTACK_DAYS[id],
		}
		for field: String in CAPS:
			var limits: Vector3i = WorldEdit.COMPANION_CITY_CAPS[field]
			record[field] = clampi(int(city.get(field)) / limits.z, limits.x, limits.y) * limits.z
		records.append(record)
	return records


static func apply(state: GameState, records: Array[Dictionary]) -> Array[int]:
	var changed: Array[int] = []
	for city: GameState.City in state.cities.values():
		var record := records[city.id]
		for field: String in CAPS:
			WorldEdit.set_companion_city_cap(city, field, record[field])
		city.defense_tactic = record["defense_tactic"]
		city.fortified_coverage = record["fortified_coverage"]
		city.extended_attack_range = record["extended_attack_range"]
		city.resident_merchant = record["resident_merchant"]
		if city.resident_merchant and city.military_status != 0:
			city.merchant_available = true
		city.attack_neighbors.assign(record["attack_neighbors"])
		city.attack_day_limit = record["attack_day_limit"]
		changed.append(city.id)
	return changed
