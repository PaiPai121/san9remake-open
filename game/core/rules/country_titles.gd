extends RefCounted
## Country names and the original rules for their assignment.

const MANUAL := [0, 1, 2, 3, 10, 11, 12, 13, 14, 15, 16, 17, 18]
const BLOODLINE_TITLES := {213: 19, 326: 0, 347: 2, 621: 1}


static func title(state: GameState, force: GameState.Force) -> int:
	if not force.has_country_name:
		return -1
	var bytes := force.country_name_code
	var end := bytes.find(0)
	var name := bytes.slice(0, end) if end >= 0 else bytes
	return CampaignLoader.region_reference(state.scenario_id)["country_titles"].find(name.hex_encode())


static func name_bytes(state: GameState, id: int) -> PackedByteArray:
	return String(CampaignLoader.region_reference(state.scenario_id)["country_titles"][id]).hex_decode()


static func assign(state: GameState, force: GameState.Force, id: int) -> Array[int]:
	force.has_country_name = true
	force.country_name_code = name_bytes(state, id)
	var art: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/original/map/actors.json"))
	var emblem: int = art["country_flag_emblems"][id]
	var owners: Array[int] = []
	for command: GameState.Force in state.forces.values():
		if command.parent_force == force.id:
			command.emblem = emblem
			owners.append(command.id)
	var buildings: Array[int] = []
	for city: GameState.City in state.cities.values():
		if city.owner in owners:
			buildings.append(city.id)
	for site: GameState.Facility in state.facilities.values():
		if site.owner in owners:
			buildings.append(50 + site.id)
	return buildings


static func manual_choices(state: GameState) -> Array[int]:
	var used := _occupied(state)
	var choices: Array[int] = []
	for id: int in MANUAL:
		if id not in used:
			choices.append(id)
	return choices


static func controlled_provinces(state: GameState, force_id: int) -> Array[int]:
	var source := CampaignLoader.region_reference(state.scenario_id)
	var provinces := {}
	for id in range(50):
		var original: Dictionary = source["buildings"][id]
		var province: int = original["province"]
		var site: GameState.City = state.cities.get(id)
		if province < 0 or (site == null and not original["valid"]) or (site != null and site.military_status == 0):
			continue
		var owner: int = site.owner if site != null else original["owner"]
		var holding: GameState.Force = state.forces.get(owner)
		var root := holding.parent_force if holding != null else owner
		provinces[province] = bool(provinces.get(province, true)) and root == force_id
	var result: Array[int] = []
	for province: int in provinces:
		if provinces[province]:
			result.append(province)
	return result


static func automatic_choice(state: GameState, force: GameState.Force, provinces: Array[int]) -> int:
	var used := _occupied(state)
	var choices := manual_choices(state)
	var player_courts := 0
	for court: GameState.Force in state.forces.values():
		if court.id == court.parent_force and court.rank != 0 and (court.id == state.player_force or (court.relation_flags & 1) != 0):
			player_courts += 1
	if choices.size() > player_courts:
		return -1
	var ruler: GameState.Person = state.persons[force.ruler]
	if ruler.character_key == 32 and 3 not in used:
		return 3
	var family: int = BLOODLINE_TITLES.get(ruler.kinship_group, -1)
	if family >= 0 and family not in used:
		return family
	if choices.is_empty():
		return -1
	var source := CampaignLoader.region_reference(state.scenario_id)
	var unit: GameState.Army = state.armies.get(ruler.location)
	var location := unit.service_site() if unit != null else ruler.location
	var city: int = state.district_city(location, source["buildings"][location]["parent_city"]) if location in range(250) else -1
	var home: int = source["buildings"][city]["province"] if city >= 0 else -1
	var provincial: Array = source["provincial_titles"]
	if home in provinces and int(provincial[home]) in choices:
		return int(provincial[home])
	var remaining := provinces.duplicate()
	while not remaining.is_empty():
		var province: int = remaining.pop_at(state.rng.randi_range(0, remaining.size() - 1))
		if int(provincial[province]) in choices:
			return int(provincial[province])
	return choices[state.rng.randi_range(0, choices.size() - 1)]


static func _occupied(state: GameState) -> Array[int]:
	var used: Array[int] = []
	for force: GameState.Force in state.forces.values():
		if force.id == force.parent_force and force.has_country_name:
			used.append(title(state, force))
	return used
