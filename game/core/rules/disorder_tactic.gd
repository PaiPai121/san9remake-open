extends RefCounted
## Resolve 混亂 from a field officer or a garrison commander.

const Definitions = preload("res://core/data/army_definitions.gd")
const Weapon = preload("res://core/rules/weapon_tactics.gd")
const BattleOfficers = preload("res://core/rules/battle_officers.gd")
const Geometry = preload("res://core/sim/army_geometry.gd")
const TACTIC := 23
const ADVICE := 22


static func resolve(state: GameState, terrain: RefCounted, source: RefCounted, target: RefCounted, officer: GameState.Person) -> Dictionary:
	if officer.timer_days > 0 or (source.military_flags & 0x300000) != 0 or target.military_status in [6, 7]:
		return {}
	var mobile_target := target is GameState.Army
	if target.officers.is_empty() or (not mobile_target and target.commander < 0):
		return {}
	if not _footprint(state, terrain, source).grow(5).intersects(_footprint(state, terrain, target)):
		return {}
	if source is GameState.Army and state.rng.randi_range(0, 99) >= BattleOfficers.tactic_participation_chance(state, officer, source, TACTIC):
		return {}
	var definitions := Definitions.new(state.scenario_id)
	var formation: int = target.formation
	if mobile_target:
		var cell: Vector2i = target.position / 5
		var on_water: bool = terrain.terrain_groups[cell.y * terrain.width + cell.x] == 4
		var order: int = 52 if target.military_status == 4 else target.order_type
		formation = definitions.effective_formation(formation, target.ship, target.military_status, order, on_water)["formation"]
	var group := int(definitions.tactic_groups[TACTIC])
	var lookout: GameState.Person = state.persons[target.officers[0]]
	var resistance: GameState.Person = lookout
	var adviser: GameState.Person
	for id: int in target.officers:
		var person: GameState.Person = state.persons[id]
		if person.effective_intelligence > lookout.effective_intelligence:
			lookout = person
		if person.proficiency[group] > resistance.proficiency[group]:
			resistance = person
		if adviser == null and person.default_tactic == ADVICE:
			adviser = person
	var power := Weapon.ability_power(officer.effective_intelligence)
	var skill := officer.proficiency[group]
	var rate := 0
	var block := adviser != null and formation not in [12, 13, 14, 24, 25]
	var composed := false
	if not block and target.military_status != 8:
		var chance := (power - Weapon.ability_power(lookout.effective_intelligence) - 5) * 6 / 5 + 100
		if state.rng.randi_range(0, 99) < chance:
			composed = formation == 7 and state.rng.randi_range(0, 99) < 50
			if not composed:
				rate = 3 if state.rng.randi_range(0, 99) < (resistance.proficiency[group] - skill) / 10 else 10
	officer.timer_days = definitions.tactic_interval(state, TACTIC)
	if rate > 0:
		var duration := mini(10, power / 20 + (skill + 100) / 250 + 1)
		target.military_status = 6
		target.status_days = maxi(target.status_days, duration * rate / 10 + 1)
	var result := {"tactic": TACTIC, "officer": officer.id, "rate": rate, "lookout": lookout.id, "resistance": resistance.id,
		"adviser": adviser.id if block else -1, "composed": composed, "charging": target.military_status == 8}
	BattleOfficers.award_tactic_result(state, source, target, [officer], group, TACTIC, target.soldiers > 0, result)
	return result


static func _footprint(state: GameState, terrain: RefCounted, unit: RefCounted) -> Rect2i:
	if unit is GameState.Army:
		return Geometry.subcell_rect(unit, terrain)
	return terrain.building_rect(state, unit.id + 50 if unit is GameState.Facility else unit.id)
