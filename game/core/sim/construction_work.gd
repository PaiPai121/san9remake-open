extends RefCounted
## Executes a construction order after the unit is within reach of the site.

const Construction = preload("res://core/commands/construction.gd")
const Arrival = preload("res://core/sim/army_arrival.gd")
const Order = preload("res://core/commands/army_order.gd")
const Feedback = preload("res://core/rules/battle_feedback.gd")
const Engagement = preload("res://core/sim/engagement.gd")
const GarrisonCoverage = preload("res://core/rules/garrison_coverage.gd")
const Proficiency = preload("res://core/rules/proficiency.gd")
const BattleOfficers = preload("res://core/rules/battle_officers.gd")
const BuildingTypes = preload("res://core/sim/path_costs.gd")


static func advance(state: GameState, terrain: CampaignTerrain, army: GameState.Army) -> Dictionary:
	if army.military_status not in [1, 8] or army.movement_delay > 0 or not Construction.in_work_range(army):
		return {"error": OK, "events": []}
	var district := Construction.district_for(terrain, army)
	if not terrain.construction_districts.has(district):
		return {"error": ERR_INVALID_DATA}
	var type := army.order_type - 34
	var definition: Dictionary = terrain.construction_types[type - Construction.FIRST_TYPE]
	var site: GameState.Facility = state.building(district)
	var beginning := site == null
	var events: Array = []
	if beginning:
		site = _open_site(terrain, district, army, type, definition)
		site.city = state.district_city(district, site.city)
		state.facilities[site.id] = site
		army.military_flags |= Construction.SITE_OPEN
	elif (army.military_flags & Construction.SITE_OPEN) == 0:
		army.construction_cell = Vector2i(-1, -1)
		return {"error": Order.assign_return(state, army.id, terrain), "events": []}
	var commander: GameState.Person = state.persons[army.officers[0]]
	var gain := Construction.work_per_day(army.soldiers, commander.effective_leadership)
	site.durability = mini(site.max_durability - int(beginning), site.durability + gain)
	var completed := site.durability == site.max_durability
	Proficiency.award_unit(state, army, 6, 3 if beginning or completed else 1)
	if beginning or completed:
		events.append({"type": "construction_site_changed", "building": district})
		events.append_array(Feedback.construction_work(state, army, site, String(definition["name_hex"]).hex_decode(), beginning))
		var tactic := 20 if type == BuildingTypes.STONE_SENTINELS else 19
		for officer: GameState.Person in BattleOfficers.learn_tactic(state, army, tactic):
			events.append(Feedback.tactic_learned(state, army, officer, tactic))
	if completed:
		site.under_construction = false
		if GarrisonCoverage.can_cover(site):
			GarrisonCoverage.refresh(state, terrain)
		army.military_flags &= ~Construction.SITE_OPEN
		army.construction_cell = Vector2i(-1, -1)
		if type >= 10:
			return {"error": Order.assign_return(state, army.id, terrain), "events": events}
		var engagement := Engagement.prepare_clear(state, terrain, army.id)
		if engagement["error"] != OK:
			return engagement
		Engagement.apply(state, engagement)
		var cleared := Order.clear_departing_target(state, terrain, army.id)
		if cleared != OK:
			return {"error": cleared}
		Arrival.station(state, site, district, army)
		events.append({"type": "actor_removal", "army": army.id})
	return {"error": OK, "events": events}


static func _open_site(terrain: CampaignTerrain, district: int, army: GameState.Army, type: int, definition: Dictionary) -> GameState.Facility:
	var region: Dictionary = terrain.construction_districts[district]
	var site := GameState.Facility.new()
	site.id = district - 50
	site.city = int(region["city"])
	site.name = String(region["name"])
	site.name_code = String(region["name_hex"]).hex_decode()
	site.building_type = type
	site.formation = GameState.Facility.GARRISON_FORMATION
	site.cell = army.construction_cell
	site.cell_rect = terrain.construction_cell_rect(type, site.cell)
	site.owner = army.owner
	site.max_durability = int(definition["durability"])
	site.under_construction = true
	site.extended_attack_range = bool(definition["extended_attack_range"])
	site.fortified_coverage = bool(definition["fortified_coverage"])
	site.military_status = 1
	site.military_flags = 1
	site.order_type = -1
	return site
