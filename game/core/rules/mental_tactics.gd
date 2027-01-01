extends RefCounted
## Land tactics that contest the opposing officers' intelligence and proficiency.

const Definitions = preload("res://core/data/army_definitions.gd")
const Weapon = preload("res://core/rules/weapon_tactics.gd")
const Combat = preload("res://core/rules/combat_stats.gd")
const Geometry = preload("res://core/sim/army_geometry.gd")
const DEFECTION := 25
const INSULT := 27
const BattleOfficers = preload("res://core/rules/battle_officers.gd")


static func resolve(state: GameState, terrain: RefCounted, source: RefCounted, target: RefCounted, actor: GameState.Person, tactic: int) -> Dictionary:
	if (source.military_flags & 0x300000) != 0 or target.officers.is_empty():
		return {}
	var mobile_source := source is GameState.Army
	var mobile_target := target is GameState.Army
	var source_area: Rect2i = Geometry.subcell_rect(source, terrain) if mobile_source else terrain.building_rect(state, _location(source))
	var target_area: Rect2i = Geometry.subcell_rect(target, terrain) if mobile_target else terrain.building_rect(state, _location(target))
	if not source_area.grow(5).intersects(target_area) or (not mobile_target and target.commander < 0):
		return {}
	if mobile_source and state.rng.randi_range(0, 99) >= BattleOfficers.tactic_participation_chance(state, actor, source, tactic, 1, actor.formation_position / 3):
		return {}
	var definitions := Definitions.new(state.scenario_id)
	var group := int(definitions.tactic_groups[tactic])
	var strongest: GameState.Person = state.persons[target.officers[0]]
	var strategist: GameState.Person = strongest
	var advised := false
	for id: int in target.officers:
		var person: GameState.Person = state.persons[id]
		if person.effective_intelligence > strategist.effective_intelligence:
			strategist = person
		if person.proficiency[group] > strongest.proficiency[group]:
			strongest = person
		advised = advised or person.default_tactic == 22
	var power := Weapon.ability_power(actor.effective_intelligence)
	var skill := actor.proficiency[group]
	var resistance := Weapon.ability_power(strategist.effective_intelligence)
	var rate := 0
	actor.timer_days = definitions.tactic_interval(state, tactic)
	if state.rng.randi_range(0, 99) < 100 + (power - resistance - 5) * 6 / 5:
		rate = 3 if state.rng.randi_range(0, 99) < (strongest.proficiency[group] - skill) / 10 else 10
	var result := {"tactic": tactic, "officer": actor.id, "rate": rate, "strategist": strategist.id,
		"resistance": strongest.id}
	var strength := definitions.tactic_power(state, tactic)
	var experience := (skill + 100) / 250 + 1
	if tactic == INSULT:
		var morale_loss := maxi(3, power / maxi(1, 10 - strength) + experience) * rate / 10
		result["morale_lost"] = mini(maxi(0, target.morale - 1), morale_loss)
		target.morale -= result["morale_lost"]
	else:
		result.merge(_transfer(state, definitions, source, target, strategist, advised, rate, power, strength, experience))
	BattleOfficers.award_tactic_result(state, source, target, [actor], group, tactic, target.soldiers > 0, result)
	return result


static func _transfer(state: GameState, definitions: RefCounted, source: RefCounted, target: RefCounted, strategist: GameState.Person, advised: bool, rate: int, power: int, strength: int, experience: int) -> Dictionary:
	var amount := 0
	var pinned := false
	if rate > 0:
		var mobile_target := target is GameState.Army
		var percent := power / maxi(1, 30 - strength) + 4 + experience
		amount = percent * target.soldiers / 100 * rate / 10
		amount = mini(amount, target.soldiers if mobile_target else mini(3000, target.soldiers))
		Combat.apply_wounded(target, amount, target.formation if mobile_target else -1, state.companion_battle["wounded"])
		target.soldiers -= amount
		var force: GameState.Force = state.forces[state.forces[source.owner].parent_force]
		var leader: GameState.Person = state.persons[source.officers[0]]
		var limit: int = definitions.soldier_limit(leader, force) if source is GameState.Army else 500000
		var additional := mini(amount, maxi(0, limit - source.soldiers))
		source.soldiers += additional
		source.secondary_soldiers = mini(50000, source.secondary_soldiers + amount - additional)
		if rate == 10 and mobile_target and target.soldiers > 0 and target.military_status != 8 and not advised:
			if state.rng.randi_range(0, 99) < 130 - strategist.effective_intelligence:
				pinned = target.formation != 7 or state.rng.randi_range(0, 99) < 50
				if pinned:
					target.military_status = 5
					target.status_days = maxi(target.status_days, mini(5, power / 15 + experience) + 1)
	return {"transferred_soldiers": amount, "pinned": pinned}


static func _location(site: RefCounted) -> int:
	return site.id + 50 if site is GameState.Facility else site.id
