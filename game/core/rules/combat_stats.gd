extends RefCounted
## Independent army combat strength and the base casualty calculation.
## Counterattacks, tactics and casualty application are separate rules.

const Definitions = preload("res://core/data/army_definitions.gd")
const AttackRange = preload("res://core/rules/attack_range.gd")
const Participants = preload("res://core/rules/combat_participants.gd")
const PathCosts = preload("res://core/sim/path_costs.gd")

static func army(state: GameState, terrain: RefCounted, army_id: int, divisor: int, target_is_building: bool) -> Dictionary:
	if not state.armies.has(army_id) or divisor <= 0:
		return {"error": ERR_INVALID_PARAMETER}
	var unit: GameState.Army = state.armies[army_id]
	var cell := unit.position / 5
	var square: int = cell.y * terrain.width + cell.x
	if not terrain.contains(square):
		return {"error": ERR_UNAVAILABLE}
	var order := 52 if unit.military_status in [4, 7] else unit.order_type
	var definitions := Definitions.new(state.scenario_id, state)
	var effective: Dictionary = definitions.effective_formation(unit.formation, unit.ship, unit.military_status, order, terrain.terrain_groups[square] == 4)
	if effective["error"] != OK:
		return effective
	var formation: int = effective["formation"]
	if formation < 0:
		return {"error": ERR_UNAVAILABLE}
	var power_result := army_power(state, army_id, divisor)
	if power_result["error"] != OK:
		return power_result
	var power: int = power_result["value"]
	var attack: int = definitions.formation_parameter(formation, "siege" if target_is_building else "attack")
	return {"error": OK, "power": power, "attack": maxi(1, power * attack * 2 / 25),
		"defense": maxi(1, power * definitions.formation_parameter(formation, "defense") * 2 / 15)}


static func army_power(state: GameState, army_id: int, divisor: int) -> Dictionary:
	if not state.armies.has(army_id) or divisor <= 0:
		return {"error": ERR_INVALID_PARAMETER}
	var unit: GameState.Army = state.armies[army_id]
	var order := 52 if unit.military_status in [4, 7] else unit.order_type
	var leadership := 0
	if state.companion_battle["highest_command"]:
		for id: int in unit.officers:
			leadership = maxi(leadership, state.persons[id].effective_leadership)
	elif not unit.officers.is_empty() and state.persons.has(unit.officers[0]):
		leadership = state.persons[unit.officers[0]].effective_leadership
	var power := 0
	if order >= 38 and order <= 52:
		var factor := 6 if unit.military_status == 7 else (8 if unit.military_status == 6 else 10)
		power = _power(leadership, unit.soldiers, factor, unit.morale, divisor)
	return {"error": OK, "value": power}


static func garrison(state: GameState, terrain: RefCounted, location: int, divisor: int) -> Dictionary:
	var building := state.building(location)
	if building == null or divisor <= 0:
		return {"error": ERR_INVALID_PARAMETER}
	if not PathCosts.is_garrison_type(building.building_type) or building.military_status == 0:
		return {"error": ERR_UNAVAILABLE}
	var square: int = building.cell.y * terrain.width + building.cell.x
	var order: int = 52 if building.military_status in [4, 7] else building.order_type
	if order >= 38 and order <= 52 and terrain.terrain_groups[square] == 4:
		return {"error": ERR_UNAVAILABLE}
	var definitions := Definitions.new(state.scenario_id, state)
	var effective: Dictionary = definitions.effective_formation(building.formation, -1, building.military_status, order, false)
	if effective["error"] != OK or effective["formation"] == -1:
		return {"error": ERR_UNAVAILABLE}
	var leadership := 0
	if building.commander != -1:
		leadership = state.persons[building.commander].effective_leadership
	var factor := 8 if building.military_status == 6 else 10
	var power := _power(leadership, building.soldiers, factor, building.morale, divisor)
	var formation: int = effective["formation"]
	var attack: int = power * definitions.formation_parameter(formation, "attack") * 2 / 25
	if uses_garrison_stones(building):
		var limit := leadership * 5 / 2
		var root := int(floor(sqrt(float(mini(building.soldiers, limit * limit))) + 0.5))
		attack = (root / 6 + leadership * 2 + 30) * 4 / 5
	var wall_defense: int = building.durability * (3 if state.companion_battle["wall_defense"] else 2) / 5
	return {"error": OK, "power": power, "attack": maxi(1, attack),
		"defense": maxi(1, wall_defense + power * definitions.formation_parameter(formation, "defense") * 2 / 15)}


static func uses_garrison_stones(building: RefCounted) -> bool:
	return (not building.under_construction and (building.fortified_coverage
		or building.building_type == PathCosts.STONE_SENTINELS
		or PathCosts.BUILDING_CLASSES[building.building_type] == 6))


static func _power(leadership: int, soldiers: int, factor: int, morale: int, divisor: int) -> int:
	var limit := leadership * 5 / 2
	var bounded := mini(soldiers, limit * limit) / divisor
	var root := int(floor(sqrt(float(bounded)) + 0.5))
	var power := ((root / 6 + leadership * 2 + 30) * factor) / 10
	power = (power * 5) / (divisor + 4)
	return (power * (morale + 100)) / 200


static func attack_casualties(attack: int, defense: int, attackers: int, defenders: int) -> int:
	var advantage := attack - defense + 900
	var intensity := maxi(1, advantage * advantage / 2000)
	var scale := (attackers + defenders) / 70 + 400
	return mini(defenders, scale * intensity / 1200)


static func apply_wounded(unit: RefCounted, losses: int, formation: int = -1, reduced_rate := false) -> void:
	var divisor := 10
	if reduced_rate:
		divisor = 13 if unit is GameState.Army else 12
	var wounded := losses * (8 if formation == 7 else 5) / divisor
	unit.secondary_soldiers = mini(50000, unit.secondary_soldiers + wounded)


## Base exchange before tactics, casualty application and city capture. The
## targeting supplies the participant counts unless explicit counts
## are provided for a rule comparison.
static func building_exchange(state: GameState, terrain: RefCounted, army_id: int, location: int, army_divisor: int = 0, building_divisor: int = 0) -> Dictionary:
	var building := state.building(location)
	if not state.armies.has(army_id) or building == null:
		return {"error": ERR_INVALID_PARAMETER}
	if army_divisor == 0 and building_divisor == 0:
		var shares := Participants.building_exchange(state, terrain, army_id, location)
		if shares["error"] != OK:
			return shares
		army_divisor = int(shares["army_divisor"])
		building_divisor = int(shares["building_divisor"])
	elif army_divisor <= 0 or building_divisor <= 0:
		return {"error": ERR_INVALID_PARAMETER}
	var unit: GameState.Army = state.armies[army_id]
	if building.soldiers <= 0:
		return {"error": ERR_UNAVAILABLE, "reason": "Empty garrison capture requires its own resolution"}
	if not state.forces.has(unit.owner) or not state.forces.has(building.owner):
		return {"error": ERR_UNAVAILABLE, "reason": "Combat force is not represented"}
	var reach := AttackRange.building_in_range(state, terrain, army_id, location)
	if reach["error"] != OK:
		return reach
	if not reach["value"]:
		return {"error": ERR_UNAVAILABLE, "reason": "Garrison is outside the army's attack range"}
	var attacker := army(state, terrain, army_id, army_divisor, true)
	var defender := garrison(state, terrain, location, building_divisor)
	if attacker["error"] != OK:
		return attacker
	if defender["error"] != OK:
		return defender
	var counter_range := AttackRange.army_in_building_range(state, terrain, location, army_id)
	if counter_range["error"] != OK:
		return counter_range
	var counter := 0
	if counter_range["value"] and building.military_status not in [6, 7]:
		counter = attack_casualties(int(defender["attack"]), int(attacker["defense"]), building.soldiers, unit.soldiers)
	var garrison_losses := attack_casualties(int(attacker["attack"]), int(defender["defense"]), unit.soldiers, building.soldiers)
	var player: GameState.Force = state.forces.get(state.player_force)
	var player_root := player.parent_force if player != null else -1
	var army_controlled: bool = state.forces[unit.owner].parent_force == player_root
	var garrison_controlled: bool = state.forces[building.owner].parent_force == player_root
	if army_controlled != garrison_controlled:
		if army_controlled:
			counter = apply_intensity(counter, state.combat_intensity)
		else:
			garrison_losses = apply_intensity(garrison_losses, state.combat_intensity)
	var tactic := _army_tactic_ready(state, terrain, unit, building, garrison_losses)
	if tactic["error"] != OK:
		return tactic
	var counter_tactic: Variant = null
	if not tactic["value"]:
		counter_tactic = _garrison_tactic_roll_required(state, building, unit, garrison_losses, bool(counter_range["value"]))
	return {"error": OK, "garrison_casualties": garrison_losses, "army_casualties": counter,
		"army_tactic_ready": tactic["value"], "garrison_tactic_roll_required": counter_tactic}


static func apply_intensity(losses: int, intensity: int) -> int:
	return wrapi(losses * (intensity + 100), -2147483648, 2147483648) / 100


## Whether the attacker enters the tactic action after the initial exchange.
## The tactic itself is a separate action and may change both damage amounts.
static func _army_tactic_ready(state: GameState, terrain: RefCounted, unit: GameState.Army, target: RefCounted, losses: int) -> Dictionary:
	if target.soldiers <= losses or (unit.military_flags & 0x300000) != 0:
		return {"error": OK, "value": false}
	var cell := unit.position / 5
	var square: int = cell.y * terrain.width + cell.x
	var water: bool = terrain.terrain_groups[square] == 4
	var order := 52 if unit.military_status in [4, 7] else unit.order_type
	var definitions := Definitions.new(state.scenario_id, state)
	var formation: Dictionary = definitions.effective_formation(unit.formation, unit.ship, unit.military_status, order, water)
	if formation["error"] != OK:
		return formation
	if int(formation["formation"]) == 27:
		return {"error": OK, "value": false}
	if water and (unit.military_flags & 3) == 0:
		return {"error": OK, "value": true}
	for person_id: int in unit.officers:
		var person: GameState.Person = state.persons[person_id]
		if person.default_tactic >= 0 and person.default_tactic < definitions.tactic_groups.size() and int(definitions.tactic_groups[person.default_tactic]) >= 0 and person.timer_days < 1:
			return {"error": OK, "value": true}
	return {"error": OK, "value": false}


## The defender's 50% draw occurs only after the attacker tactic has returned;
## this identifies its prerequisites without consuming a random number. The
## original passes projected city losses to both tactic eligibility checks.
static func garrison_tactic(site: RefCounted) -> int:
	if site is GameState.City:
		return site.defense_tactic
	# Facilities use a fixed volley for the building class, independent of city settings.
	match PathCosts.BUILDING_CLASSES[site.building_type]:
		2: return 11
		4, 6: return 9
		5: return 10
	return -1


static func _garrison_tactic_roll_required(state: GameState, site: RefCounted, unit: GameState.Army, garrison_losses: int, in_range: bool) -> bool:
	if unit.soldiers <= garrison_losses or site.military_status not in [1, 8] or not in_range or site.commander == -1:
		return false
	if (site.military_flags & 1) == 0 or state.persons[site.commander].health > 0:
		return false
	if site is GameState.Facility and garrison_tactic(site) < 0:
		return false
	var definitions := Definitions.new(state.scenario_id, state)
	var formation: Dictionary = definitions.effective_formation(site.formation, -1, site.military_status, site.order_type, false)
	return formation["error"] == OK and int(formation["formation"]) != 27
