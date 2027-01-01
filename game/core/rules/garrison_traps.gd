extends RefCounted
## Original terrain traps selected by the officer's 陷阱 tactic.

const Definitions = preload("res://core/data/army_definitions.gd")
const Weapon = preload("res://core/rules/weapon_tactics.gd")
const Combat = preload("res://core/rules/combat_stats.gd")
const BattleOfficers = preload("res://core/rules/battle_officers.gd")
const TACTIC := 24
const PIT := 35
const FIRE := 36
const WATER := 37
const ROCK := 38


static func resolve(state: GameState, terrain: RefCounted, source: RefCounted, target: RefCounted, officer_id: int) -> Dictionary:
	if (source.military_flags & 0x300000) != 0 or target.officers.is_empty():
		return {}
	var cell: Vector2i = target.position / 5 if target is GameState.Army else target.cell
	var tactic := _terrain_trap(terrain, cell)
	if tactic < 0:
		return {}
	var officer: GameState.Person = state.persons[officer_id]
	var definitions := Definitions.new(state.scenario_id)
	var group := int(definitions.tactic_groups[tactic])
	var skill := officer.proficiency[group]
	var power := Weapon.ability_power(officer.effective_intelligence)
	var lookout: GameState.Person = state.persons[target.officers[0]]
	var resistance: GameState.Person = lookout
	var disarmer: GameState.Person
	var adviser: GameState.Person
	for id: int in target.officers:
		var person: GameState.Person = state.persons[id]
		if person.effective_intelligence > lookout.effective_intelligence:
			lookout = person
		if person.proficiency[group] > resistance.proficiency[group]:
			resistance = person
		if disarmer == null and person.default_tactic == 21:
			disarmer = person
		if adviser == null and person.default_tactic == 22:
			adviser = person
	var formation: int = target.formation
	if target is GameState.Army and terrain.terrain_groups[cell.y * terrain.width + cell.x] == 4:
		formation = target.ship
	var siege_equipment := formation in [12, 13, 14, 24, 25]
	var rate := 0
	if (disarmer == null or siege_equipment) and state.rng.randi_range(0, 99) < (power - Weapon.ability_power(lookout.effective_intelligence) - 5) * 6 / 5 + 100:
		rate = 3 if state.rng.randi_range(0, 99) < (resistance.proficiency[group] - skill) / 10 else 10
	officer.timer_days = definitions.tactic_interval(state, tactic)
	var casualties := 0
	var reported := 0
	var confused := false
	var composed := false
	if rate > 0:
		var strength := definitions.tactic_power(state, tactic)
		var ratio := power / maxi(1, 20 - strength) + 13 + ((skill + 100) / 250 + 1) * 2
		reported = mini(target.soldiers, maxi(500, ratio * target.soldiers / 100) * rate / 10)
		casualties = reported
		if state.forces[target.owner].parent_force == state.player_force and state.forces[source.owner].parent_force != state.player_force:
			casualties = Combat.apply_intensity(casualties, state.combat_intensity)
		if rate < 4 and casualties >= target.soldiers:
			casualties -= 1
		casualties = mini(target.soldiers, maxi(1, casualties))
		if rate == 10 and casualties < target.soldiers and target.military_status != 8 and (adviser == null or siege_equipment):
			if state.rng.randi_range(0, 99) < 130 - lookout.effective_intelligence:
				confused = formation != 7 or state.rng.randi_range(0, 99) < 50
				composed = not confused
				if confused:
					target.military_status = 6
					target.status_days = mini(10, power / 20 + (skill + 100) / 250 + 1) + 1
	var result := {"tactic": tactic, "officer": officer.id, "target": target.id, "source": source.id, "rate": rate,
		"casualties": casualties, "reported_casualties": reported, "confused": confused, "composed": composed, "lookout": lookout.id,
		"resistance": resistance.id, "disarmer": disarmer.id if disarmer != null else -1,
		"adviser": adviser.id if adviser != null else -1, "siege_equipment": siege_equipment}
	BattleOfficers.award_tactic_result(state, source, target, [officer], group, TACTIC, casualties < target.soldiers, result)
	return result


static func _terrain_trap(terrain: RefCounted, cell: Vector2i) -> int:
	var square: int = cell.y * terrain.width + cell.x
	var height: int = terrain.levels[square]
	for y in range(maxi(0, cell.y - 3), mini(terrain.height, cell.y + 4)):
		for x in range(maxi(0, cell.x - 3), mini(terrain.width, cell.x + 4)):
			var nearby: int = y * terrain.width + x
			if terrain.terrain_groups[nearby] == 6 and terrain.levels[nearby] < height and roundi(cell.distance_to(Vector2i(x, y))) <= 3:
				return ROCK
	match int(terrain.terrain_groups[square]):
		0: return FIRE
		1, 2: return PIT
		4: return WATER
	return -1
