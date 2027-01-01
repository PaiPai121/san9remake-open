class_name CampaignLoader
extends RefCounted
## Builds a GameState from a campaign definition (data/campaigns/*.json) and
## the scenario converted from the original game (imported/scenarios/*.json,
## produced by tools/import/import_original.gd). Only entities inside the
## campaign are created.

const CAMPAIGNS := "res://data/campaigns/%s.json"
const SCENARIOS := "res://imported/scenarios/%d.json"
const SPECIAL_CAMPAIGNS := "res://imported/campaigns/special-index.json"
const WA_FORCE := 45
const WA_CITY := 45
const WA_PORT := 134  # facility index for military location 184
const TurnOrder = preload("res://core/sim/turn_order.gd")
const GrainMarket = preload("res://core/rules/grain_market.gd")
const BattleSettings = preload("res://core/rules/battle_settings.gd")
const FictionalOpening = preload("res://core/rules/fictional_opening.gd")
const Journal = preload("res://core/sim/campaign_journal.gd")
const Reputation = preload("res://core/rules/reputation.gd")
const HistoricalEdits = preload("res://core/save/historical_officer_edits.gd")
const OfficerDeployment = preload("res://core/commands/officer_deployment.gd")
const OPENING_GARRISON_TACTICS := {
	9: [0, 1, 3, 6, 7, 9, 10, 13, 17, 19, 20, 22, 23, 25, 26, 31, 33, 34, 35, 36, 39, 41, 44],
	10: [2, 16, 21, 30, 32, 42], 25: [4, 11, 12, 38], 24: [5, 8, 15, 27, 28, 37], 23: [14, 18, 24, 29],
	11: [40, 46, 47, 48], 30: [43, 49], 26: [WA_CITY],
}
static var _region_references: Dictionary = {}
static var _campaign_definitions: Dictionary = {}
static var _outside_neutral_order_reductions: Dictionary = {}
static var _scenario_info: Dictionary[int, ScenarioInfo] = {}


# Retain only fixed reference fields. Live officers, forces and garrisons belong to GameState.
class ScenarioInfo:
	var date: Vector3i
	var recovery: Array[int]
	var colors: Dictionary
	var cities: Dictionary[int, Dictionary]
	var courtesy_names: Dictionary
	var rules: Dictionary
	var names: Dictionary[int, PackedByteArray]
	var tactics: Array

	func _init(data: Dictionary) -> void:
		rules = data.duplicate()
		for table in ["persons", "forces", "cities", "facilities", "treasures"]:
			rules.erase(table)
		for person: Dictionary in data["persons"]:
			courtesy_names[int(person["id"])] = String(person["courtesy_name_hex"]).hex_decode()
		var start: Array = data["date"]
		date = Vector3i(int(start[0]), int(start[1]), int(start[2]))
		recovery.assign(data["garrison_recovery_rates"])
		tactics = data["tactic_names_hex"]
		for force: Dictionary in data["forces"]:
			colors[int(force["id"])] = int(force["color"])
		for city: Dictionary in data["cities"]:
			var id := int(city["id"])
			cities[id] = city
			names[id] = String(city["name_hex"]).hex_decode()
		for facility: Dictionary in data["facilities"]:
			names[int(facility["id"]) + 50] = String(facility["name_hex"]).hex_decode()


static func scenario_info(scenario_id: int) -> ScenarioInfo:
	if not _scenario_info.has(scenario_id):
		_scenario_info[scenario_id] = ScenarioInfo.new(_read_json(SCENARIOS % scenario_id))
	return _scenario_info[scenario_id]


static func scenario_start_date(scenario_id: int) -> Vector3i:
	return scenario_info(scenario_id).date


static func officer_courtesy_names(scenario_id: int) -> Dictionary:
	return scenario_info(scenario_id).courtesy_names


static func historical_battles_at_opening(scenario_id: int, date: Vector3i) -> Dictionary:
	var source := region_reference(scenario_id)
	return {
		"guandu_completed": source.get("guandu_completed", false) or date.x > 200 or (date.x == 200 and date.y >= 11),
		"red_cliffs_completed": source.get("red_cliffs_completed", false) or date.x >= 209,
	}


static func three_visits_at_opening(scenario_id: int, date: Vector3i) -> int:
	var source := region_reference(scenario_id)
	if date.x > 207 or (date.x == 207 and date.y >= 10):
		return GameState.ThreeVisitsStage.CLOSED
	return int(source.get("three_visits_stage", GameState.ThreeVisitsStage.UNSTARTED))


static func chained_plot_at_opening(scenario_id: int, date: Vector3i) -> int:
	var stage := int(region_reference(scenario_id).get("chained_plot_stage", GameState.ChainedPlotStage.UNSTARTED))
	if date.x > 192 or (date.x == 192 and date.y >= 5):
		return GameState.ChainedPlotStage.CLOSED
	if date.x == 192 and date.y >= 4:
		return maxi(stage, GameState.ChainedPlotStage.STARTED)
	return stage


static func qiao_marriage_at_opening(scenario_id: int, date: Vector3i) -> bool:
	return date.x >= 211 or region_reference(scenario_id).get("qiao_marriage_completed", false)


static func sun_marriage_at_opening(scenario_id: int, date: Vector3i) -> bool:
	return date.x >= 210 or region_reference(scenario_id).get("sun_marriage_completed", false)


static func garrison_recovery_rates(scenario_id: int) -> Array[int]:
	return scenario_info(scenario_id).recovery.duplicate()


static func region_reference(scenario_id: int) -> Dictionary:
	if not _region_references.has(scenario_id):
		var reference := _read_json("res://imported/scenarios/%d-frontier.json" % scenario_id)
		# Array membership compares city IDs by type. JSON reads numbers as floats.
		var neighbors: Array = reference["strategic_city_neighbors"]
		for city in neighbors.size():
			neighbors[city] = _ints(neighbors[city])
		_region_references[scenario_id] = reference
	return _region_references[scenario_id]


static func strategic_neighbors(state: GameState, city_id: int) -> Array:
	var city: GameState.City = state.cities.get(city_id)
	if city != null and not city.attack_neighbors.is_empty():
		return city.attack_neighbors.filter(func(id: int) -> bool: return id < 50 and id != city_id)
	return region_reference(state.scenario_id)["strategic_city_neighbors"][city_id]


static func source_force_colors(scenario_id: int) -> Dictionary:
	return scenario_info(scenario_id).colors.duplicate()


static func outside_neutral_order_reduction(state: GameState) -> int:
	if not _outside_neutral_order_reductions.has(state.campaign_id):
		var reduction := 0
		for city: Dictionary in scenario_info(state.scenario_id).cities.values():
			if int(city["owner"]) < 0 and not state.cities.has(int(city["id"])):
				var order := int(city["order"])
				reduction += order - order / 2
		_outside_neutral_order_reductions[state.campaign_id] = reduction
	return _outside_neutral_order_reductions[state.campaign_id]


static func campaign_definition(campaign_id: String) -> Dictionary:
	if not _campaign_definitions.has(campaign_id):
		if campaign_id.begins_with("tutorial_") or campaign_id.begins_with("trial_"):
			_campaign_definitions.merge(_read_json(SPECIAL_CAMPAIGNS))
		else:
			var path := CAMPAIGNS % campaign_id
			if not FileAccess.file_exists(path):
				return {}
			var definition: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
			if definition is not Dictionary:
				return {}
			_campaign_definitions[campaign_id] = definition
	return _campaign_definitions.get(campaign_id, {})


static func is_nationwide(campaign_id: String) -> bool:
	return bool(campaign_definition(campaign_id).get("nationwide", false))


## A named district is a valid investigation site before a garrison is built.
static func exploration_site(state: GameState, location: int) -> RefCounted:
	var site := state.building(location)
	if site != null or location not in range(50, 250):
		return site
	var original: Dictionary = region_reference(state.scenario_id)["buildings"][location]
	if not original["valid"] or not original["empty"] or not state.cities.has(int(original["parent_city"])):
		return null
	var district := GameState.Facility.new()
	district.id = location - 50
	district.city = state.district_city(location, original["parent_city"])
	district.name_code = String(original["name_hex"]).hex_decode()
	district.cell = _vec(original["center"]) / 5
	district.owner = state.cities[district.city].owner
	district.building_type = -1
	return district


static func new_campaign(campaign_id: String, player_force: int, difficulty: int,
		battle_settings: PackedInt32Array = PackedInt32Array(BattleSettings.DEFAULT),
		show_other_force_tactics := true, battle_deaths_enabled := false,
		story_mode: int = GameState.StoryMode.HISTORICAL, historical_officer_edits: Dictionary = {},
		officer_deployment: Dictionary = {}) -> GameState:
	var campaign := campaign_definition(campaign_id)
	var state := load_campaign(campaign_id)
	if state == null or difficulty not in [0, 1] \
			or story_mode not in GameState.StoryMode.values() or not BattleSettings.valid(battle_settings):
		return null
	if not OfficerDeployment.valid_courts(state, officer_deployment):
		return null
	if not officer_deployment.get("courts", {}).has(player_force) \
			and (not state.forces.has(player_force) or state.forces[player_force].parent_force != player_force):
		return null
	state.player_force = player_force
	state.difficulty = difficulty
	state.story_mode = story_mode
	if state.head_mode in [0, 1]:
		_hide_wa_at_opening(state)
	OfficerDeployment.start(state, officer_deployment)
	if story_mode == GameState.StoryMode.FICTIONAL:
		FictionalOpening.prepare(state, region_reference(state.scenario_id))
	state.show_other_force_tactics = show_other_force_tactics
	state.battle_deaths_enabled = battle_deaths_enabled
	for force: GameState.Force in state.forces.values():
		if force.id == player_force:
			force.relation_flags |= 1
		else:
			force.relation_flags &= ~1
	if bool(campaign.get("nationwide", false)) and state.head_mode in [0, 1]:
		_prepare_nationwide_opening(state)
	for city: GameState.City in state.cities.values():
		city.defense_tactic = int(campaign.get("opening_city_tactics", {}).get(str(city.id), city.defense_tactic))
	BattleSettings.apply(state, battle_settings)
	if bool(campaign.get("nationwide", false)):
		for id: int in state.forces:
			state.forces[id].reputation = Reputation.calculate(state, id)
	HistoricalEdits.apply(state, historical_officer_edits)
	Journal.start(state)
	state.command_force_order = TurnOrder.for_campaign(state)
	return state


static func _prepare_nationwide_opening(state: GameState) -> void:
	var player: GameState.Force = state.forces[state.player_force]
	player.relation_flags &= ~4
	player.ai_orders_enabled = true
	for force: GameState.Force in state.forces.values():
		if force.id != force.parent_force or force.ai_orders_enabled:
			continue
		var seat: GameState.City = state.cities.get(state.persons[force.ruler].location)
		if seat == null:
			for city: GameState.City in state.cities.values():
				if city.owner == force.id:
					seat = city
					break
		if seat != null:
			seat.soldiers = mini(seat.max_garrison, seat.soldiers + 200000)
	for person: GameState.Person in state.persons.values():
		if person.character_key in range(675, 686):
			prepare_tribal_birth(person, state.year)
	for tactic: int in OPENING_GARRISON_TACTICS:
		for id: int in OPENING_GARRISON_TACTICS[tactic]:
			var city: GameState.City = state.cities.get(id)
			if city != null:
				city.defense_tactic = tactic


static func prepare_tribal_birth(person: GameState.Person, opening_year: int) -> void:
	var age := 34 if person.character_key in [675, 678, 680, 682, 684] else 19
	person.birth_year_offset = maxi(0, opening_year - age - 130)


static func _hide_wa_at_opening(state: GameState) -> void:
	if not state.forces.has(WA_FORCE) or state.player_force == WA_FORCE or not state.cities.has(WA_CITY):
		return
	for id: int in state.cities[WA_CITY].officers:
		if id in range(700, 800) and state.persons[id].status != 8:
			return
	for person: GameState.Person in state.persons.values():
		if person.character_key in range(675, 678):
			state.persons.erase(person.id)
	state.forces.erase(WA_FORCE)
	state.cities.erase(WA_CITY)
	state.facilities.erase(WA_PORT)


static func load_campaign(campaign_id: String) -> GameState:
	var campaign := campaign_definition(campaign_id)
	if campaign.is_empty():
		return null
	var scenario_id := int(campaign["scenario"])
	var scenario: Dictionary = _read_json(SCENARIOS % scenario_id)
	if not _scenario_info.has(scenario_id):
		_scenario_info[scenario_id] = ScenarioInfo.new(scenario)
	var nationwide := bool(campaign.get("nationwide", false))
	var city_ids := [] if nationwide else _ints(campaign["cities"])
	var force_ids := [] if nationwide else _ints(campaign["forces"])

	var state := GameState.new()
	var reference := region_reference(int(campaign["scenario"]))
	state.historical_recognitions.assign(reference.get("historical_recognitions", []))
	state.han_dynasty_abolished = reference.get("han_dynasty_abolished", false)
	state.shanyang_gong_completed = reference.get("shanyang_gong_completed", false)
	state.imperial_rite_completed = reference.get("imperial_rite_completed", false)
	state.bronze_bird_terrace_completed = reference.get("bronze_bird_terrace_completed", false)
	state.cai_yan_concluded = reference.get("cai_yan_concluded", false)
	var comments: Dictionary = scenario["patrol_comment_background"]
	for id: String in comments["cities"]:
		var row: Dictionary = comments["cities"][id]
		state.patrol_comment_outside[id] = {"order": int(row["order"]), "commerce": int(row["commerce"]),
			"durability": int(row["durability"]), "ruler": int(row["ruler"])}
	for force_id: Variant in comments["hidden_forces"]:
		if not nationwide and int(force_id) not in force_ids:
			state.patrol_comment_hidden_outside = true
	state.campaign_id = campaign_id
	state.scenario_id = int(campaign["scenario"])
	state.head_mode = int(scenario["head_mode"])
	state.scenario_countdown = int(scenario["scenario_countdown"])
	state.difficulty = int(scenario["difficulty"])
	state.rank_wages = _ints(scenario["rank_wages"])
	state.player_force = int(campaign.get("player_force", force_ids[0] if not force_ids.is_empty() else -1))
	state.year = int(scenario["date"][0])
	state.month = int(scenario["date"][1])
	state.day = int(scenario["date"][2])
	state.qiao_marriage_completed = qiao_marriage_at_opening(state.scenario_id, Vector3i(state.year, state.month, state.day))
	state.sun_marriage_completed = sun_marriage_at_opening(state.scenario_id, Vector3i(state.year, state.month, state.day))
	var battles := historical_battles_at_opening(state.scenario_id, Vector3i(state.year, state.month, state.day))
	state.guandu_completed = battles["guandu_completed"]
	state.red_cliffs_completed = battles["red_cliffs_completed"]
	state.three_visits_stage = three_visits_at_opening(state.scenario_id, Vector3i(state.year, state.month, state.day))
	state.chained_plot_stage = chained_plot_at_opening(state.scenario_id, Vector3i(state.year, state.month, state.day))
	state.emperor_city = int(scenario["emperor_city"])
	state.emperor_facility = int(scenario["emperor_facility"])
	state.seal_holder = int(scenario["seal_holder"])
	for field: String in ["civilian", "military", "order"]:
		state.forecast_outside[field] = int(scenario["population_forecast"][field])
	for pair: Array in scenario["patrol_special_pairs"]:
		state.patrol_special_pairs.append([int(pair[0]), int(pair[1])])
	for pair: Array in scenario["commerce_special_pairs"]:
		state.commerce_special_pairs.append([int(pair[0]), int(pair[1])])
	for pair: Array in scenario["agriculture_special_pairs"]:
		state.agriculture_special_pairs.append([int(pair[0]), int(pair[1])])
	for pair: Array in scenario["training_special_pairs"]:
		state.training_special_pairs.append([int(pair[0]), int(pair[1])])
	for pair: Array in scenario["repair_special_pairs"]:
		state.repair_special_pairs.append([int(pair[0]), int(pair[1])])

	var careers: Dictionary = region_reference(state.scenario_id)["officer_careers"]
	for row: Dictionary in scenario["persons"]:
		var person := GameState.Person.new()
		person.id = int(row["id"])
		person.surname = String(row["surname"])
		person.given_name = String(row["given_name"])
		person.surname_code = String(row["surname_hex"]).hex_decode()
		person.given_name_code = String(row["given_name_hex"]).hex_decode()
		person.location = int(row.get("location", -1))
		person.status = int(row["status"])
		person.prisoner_force = int(row["prisoner_force"])
		person.leadership = int(row["leadership"])
		person.strength = int(row["strength"])
		person.intelligence = int(row["intelligence"])
		person.effective_intelligence = int(row["effective_intelligence"])
		person.effective_strength = int(row["effective_strength"])
		person.effective_politics = int(row["effective_politics"])
		person.effective_leadership = int(row["effective_leadership"])
		person.portrait = int(row["portrait"])
		person.emblem = int(row["emblem"])
		person.formation_position = int(row["formation_position"])
		person.default_tactic = int(row["default_tactic"])
		person.tactic_count = int(row["tactic_count"])
		person.health = int(row["health"])
		person.timer_days = int(row["timer_days"])
		person.item_count = int(row["item_count"])
		person.rank = int(row["rank"])
		person.birth_year_offset = int(row["birth_year_offset"])
		person.service_year_offset = int(row["service_year_offset"])
		person.parent = int(row["parent"])
		person.kinship_group = int(row["kinship_group"])
		person.disposition = int(row["trait"])
		person.name_sort_key = int(row["name_sort_key"])
		person.female = bool(row["female"])
		person.force_affinity = String(row["force_affinity_hex"]).hex_decode()
		person.proficiency = _ints(row["proficiency"])
		person.proficiency_talents = int(row["proficiency_talents"])
		person.skill_levels = _ints(row["skill_levels"])
		person.compatibility = int(row["compatibility"])
		person.honor = int(row["honor"])
		if careers.has(str(person.id)):
			var career: Dictionary = careers[str(person.id)]
			person.ambition = int(career["ambition"])
			person.lifespan = int(career["lifespan"])
		person.home_site = int(row["home_site"])
		person.character_key = int(row["character_key"])
		person.acted = bool(row["acted"])
		person.rewarded = bool(row.get("rewarded", false))
		person.politics = int(row["politics"])
		state.persons[person.id] = person
	for row: Dictionary in scenario["treasures"]:
		var treasure := GameState.Treasure.new()
		treasure.id = int(row["id"])
		treasure.owner = int(row["owner"])
		treasure.site = int(row["site"])
		treasure.name_code = String(row["name_hex"]).hex_decode()
		treasure.attribute = int(row["attribute"])
		treasure.value = int(row["value"])
		treasure.bonus = int(row["bonus"])
		treasure.mount = bool(row["mount"])
		state.treasures[treasure.id] = treasure

	for row: Dictionary in scenario["forces"]:
		if not nationwide and int(row["id"]) not in force_ids:
			continue
		var force := GameState.Force.new()
		force.id = int(row["id"])
		force.ruler = int(row["ruler"])
		force.parent_force = int(row["parent_force"])
		force.relation_flags = int(row["relation_flags"])
		force.relations = String(row["relations_hex"]).hex_decode()
		force.relation_link = int(row["relation_link"])
		force.funds = int(row["funds"])
		force.food = int(row["food"])
		force.color = int(row["color"])
		force.emblem = int(row.get("emblem", -1))
		force.rank = int(row["rank"])
		force.base_reputation = int(row["base_reputation"])
		force.outside_support = 0 if nationwide else int(row["outside_support"])
		force.reputation = int(row["reputation"])
		force.has_country_name = bool(row["has_country_name"])
		force.country_name_code = String(row["country_name_hex"]).hex_decode()
		force.ai_orders_enabled = bool(row["ai_orders_enabled"])
		force.ai_efficiency_reduced = bool(row["ai_efficiency_reduced"])
		state.forces[force.id] = force

	for row: Dictionary in scenario.get("initial_armies", []):
		var army := GameState.Army.new()
		for field: String in row:
			if field == "position":
				army.position = _vec(row[field])
			elif field == "officers":
				army.officers.assign(_ints(row[field]))
			else:
				army.set(field, int(row[field]))
		state.armies[army.id] = army

	for row: Dictionary in scenario["cities"]:
		if not nationwide and int(row["id"]) not in city_ids:
			continue
		var city := GameState.City.new()
		city.id = int(row["id"])
		city.defense_tactic = int(scenario["city_defense_tactics"][city.id])
		city.name_code = PackedByteArray(String(row["name_hex"]).hex_decode())
		city.name = String(row["name"])
		city.cell = _vec(row["cell"])
		city.cell_rect = _rect(row["cell_rect"])
		city.owner = int(row["owner"])
		# A trial may retain a city reference to a force slot with no ruler.
		if state.head_mode == 9 and not state.forces.has(city.owner):
			city.owner = -1
		city.building_type = int(row["building_type"])
		city.durability = int(row["durability"])
		city.max_durability = int(row["max_durability"])
		city.under_construction = bool(row["under_construction"])
		city.environment = int(row["environment"])
		city.order = int(row["order"])
		city.commerce = int(row["commerce"])
		city.commerce_max = int(row["commerce_max"])
		city.agriculture = int(row["agriculture"])
		city.agriculture_max = int(row["agriculture_max"])
		city.population = int(row["population"])
		city.military_population = int(row["military_population"])
		city.soldiers = int(row["soldiers"])
		city.secondary_soldiers = int(row["secondary_soldiers"])
		city.morale = int(row["morale"])
		city.major_city = bool(row["major_city"])
		city.extended_attack_range = bool(row["extended_attack_range"])
		city.fortified_coverage = bool(row["fortified_coverage"])
		city.patrol_done = bool(row["patrol_done"])
		city.commerce_done = bool(row["commerce_done"])
		city.agriculture_done = bool(row["agriculture_done"])
		city.trade_done = bool(row.get("trade_done", false))
		city.recruitment_done = bool(row.get("recruitment_done", false))
		city.training_done = bool(row["training_done"])
		city.repair_done = bool(row["repair_done"])
		city.military_status = int(row["military_status"])
		city.status_days = int(row["status_days"])
		city.formation = int(row["formation"])
		city.order_type = int(row["order_type"])
		city.combat_target = int(row["combat_target"])
		city.military_flags = int(row["military_flags"])
		city.officers = _ints(row["officers"])
		city.commander = int(row["commander"])
		state.cities[city.id] = city
		state.patrol_comment_outside.erase(str(city.id))
		state.forecast_outside["civilian"] -= city.population
		state.forecast_outside["military"] -= city.military_population + city.soldiers + city.secondary_soldiers
		state.forecast_outside["order"] -= city.order

	for row: Dictionary in scenario["facilities"]:
		if not state.cities.has(int(row["city"])):
			continue
		var facility := GameState.Facility.new()
		facility.id = int(row["id"])
		facility.name_code = PackedByteArray(String(row["name_hex"]).hex_decode())
		facility.name = String(row["name"])
		facility.cell = _vec(row["cell"])
		facility.cell_rect = _rect(row["cell_rect"])
		facility.owner = int(row["owner"])
		facility.city = int(row["city"])
		facility.building_type = int(row["building_type"])
		facility.durability = int(row["durability"])
		facility.max_durability = int(row["max_durability"])
		facility.under_construction = bool(row["under_construction"])
		facility.extended_attack_range = bool(row["extended_attack_range"])
		facility.fortified_coverage = bool(row["fortified_coverage"])
		facility.training_done = bool(row["training_done"])
		facility.repair_done = bool(row["repair_done"])
		facility.soldiers = int(row["soldiers"])
		facility.secondary_soldiers = int(row["secondary_soldiers"])
		facility.officers = _ints(row["officers"])
		facility.commander = int(row["commander"])
		facility.morale = int(row["morale"])
		facility.military_status = int(row["military_status"])
		facility.status_days = int(row["status_days"])
		facility.formation = int(row["formation"])
		facility.military_flags = int(row["military_flags"])
		facility.order_type = int(row["order_type"])
		facility.combat_target = int(row["combat_target"])
		state.facilities[facility.id] = facility
		state.forecast_outside["military"] -= facility.soldiers + facility.secondary_soldiers
	if state.is_command_phase():
		GrainMarket.refresh(state)
		state.command_force_order = TurnOrder.for_campaign(state)
	if campaign.has("opening_morale"):
		var morale: Array = campaign["opening_morale"]
		state.cities[int(morale[0])].morale = int(morale[1])
	return state


static func _read_json(path: String) -> Dictionary:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	assert(parsed is Dictionary, "missing or invalid %s (run tools/import/import_original.gd)" % path)
	return parsed


static func _ints(values: Array) -> Array[int]:
	var result: Array[int] = []
	for value: Variant in values:
		result.append(int(value))
	return result


static func _vec(value: Array) -> Vector2i:
	return Vector2i(int(value[0]), int(value[1]))


static func _rect(value: Array) -> Rect2i:
	return Rect2i(int(value[0]), int(value[1]), int(value[2]), int(value[3]))
