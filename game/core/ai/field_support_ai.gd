extends RefCounted

const Aid := preload("res://core/commands/field_support.gd")
const Travel := preload("res://core/commands/personnel_return.gd")
const Frontier := preload("res://core/ai/frontier.gd")
const Threat := preload("res://core/sim/army_threat.gd")


static func run_turn(state: GameState, terrain: RefCounted, force_id: int, order := Aid.REINFORCE) -> Dictionary:
	var force: GameState.Force = state.forces[force_id]
	var root: GameState.Force = state.forces[force.parent_force]
	var events: Array[Dictionary] = []
	if root.ai_efficiency_reduced and state.rng.randi_range(0, 99) < 50:
		return {"error": OK, "events": events}
	var targets: Array[int] = []
	var reinforce := order == Aid.REINFORCE
	var limit := 3 - int(state.difficulty == 0) - int(root.ai_efficiency_reduced)
	for id: int in state.armies:
		var unit := Aid.target(state, force_id, id)
		if unit == null:
			continue
		var field_order: int = 52 if unit.military_status in [4, 7] else unit.order_type
		var engaged := (unit.military_flags & 0x400004) != 0
		if reinforce:
			if unit.morale < 25 or Aid.capacity(state, unit) - unit.soldiers < Aid.TROOPS or field_order == 51:
				continue
			if field_order in range(39, 53) and not engaged:
				continue
		elif unit.military_status == 8 or unit.morale > 80 or not engaged:
			continue
		targets.append(id)
	targets.sort_custom(func(a: int, b: int) -> bool:
		return state.armies[a].soldiers < state.armies[b].soldiers if reinforce else state.armies[a].morale < state.armies[b].morale)
	if targets.is_empty():
		return {"error": OK, "events": events}
	var donors := _origins(state, force_id, reinforce)
	for id: int in targets:
		var selection := _best_officer(state, terrain, donors, id, order)
		if selection["error"] != OK:
			return selection
		var officer: GameState.Person = selection["officer"]
		if officer == null:
			continue
		var sent := Aid.start(state, terrain, officer, id, order)
		if sent["error"] != OK:
			return sent
		events.append_array(sent["events"])
		if events.size() == limit:
			break
	return {"error": OK, "events": events}


static func _origins(state: GameState, force_id: int, reinforce: bool) -> Array[int]:
	var donors: Array[int] = []
	for id: int in range(250 if reinforce else 50):
		var garrison := state.building(id)
		if not Travel.can_depart(garrison) or garrison.owner != force_id:
			continue
		if reinforce and garrison.soldiers < 11000:
			continue
		donors.append(id)
	return donors


static func _best_officer(state: GameState, terrain: RefCounted, donors: Array[int], target_id: int, order: int) -> Dictionary:
	var unit: GameState.Army = state.armies[target_id]
	var best: GameState.Person
	var best_chance := 19
	for id: int in donors:
		var garrison := state.building(id)
		var distance := Travel.days_between(terrain.building_rect(state, id).get_center(), unit.position)
		if distance > 20:
			continue
		if order == Aid.REINFORCE:
			var reserve := _reinforcement_reserve(state, garrison, id)
			if reserve["error"] != OK:
				return reserve
			if garrison.soldiers < int(reserve["soldiers"]) + Aid.TROOPS:
				continue
		for person: int in garrison.officers:
			var officer: GameState.Person = state.persons[person]
			var relevant := officer.effective_leadership if order == Aid.REINFORCE else officer.effective_intelligence
			if officer.acted or relevant not in range(45, 116):
				continue
			var chance := Aid.chance(officer, order)
			if chance > best_chance or (best != null and chance == best_chance and officer.id < best.id):
				best = officer
				best_chance = chance
	return {"error": OK, "officer": best}


static func _reinforcement_reserve(state: GameState, garrison: RefCounted, id: int) -> Dictionary:
	var incoming := 0
	for enemy: GameState.Army in state.armies.values():
		if enemy.order_type != 38 or (enemy.military_flags & 10) != 8 or id not in [enemy.target_building, enemy.combat_target]:
			continue
		var relationship := Threat.enemy(state, garrison.owner, enemy.owner)
		if relationship["error"] != OK:
			return relationship
		incoming += int(relationship["value"])
	var reserve := 8000 + mini(20000, incoming * 4000)
	if garrison is GameState.City and Frontier.is_frontier(state, garrison.owner, id):
		reserve = maxi(10000, reserve)
	return {"error": OK, "soldiers": reserve}
