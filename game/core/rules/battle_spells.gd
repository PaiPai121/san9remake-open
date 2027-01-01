extends RefCounted
## Area tactics cast by an officer in an army or garrison.

const Definitions = preload("res://core/data/army_definitions.gd")
const BattleOfficers = preload("res://core/rules/battle_officers.gd")
const AttackRange = preload("res://core/rules/attack_range.gd")
const Combat = preload("res://core/rules/combat_stats.gd")
const Weapon = preload("res://core/rules/weapon_tactics.gd")
const Feedback = preload("res://core/rules/battle_feedback.gd")
const Geometry = preload("res://core/sim/army_geometry.gd")
const Threat = preload("res://core/sim/army_threat.gd")
const BuildingTypes = preload("res://core/sim/path_costs.gd")
const Defeat = preload("res://core/sim/army_defeat.gd")
const Capture = preload("res://core/sim/garrison_capture.gd")

const ILLUSION := 26
const SORCERY := 30


static func cast(state: GameState, terrain: RefCounted, source: RefCounted, primary: RefCounted,
		officer: GameState.Person, tactic: int) -> Dictionary:
	var actions: Array[Dictionary] = []
	var events: Array[Dictionary] = []
	var result := {"error": OK, "actions": actions, "events": events}
	if officer.timer_days > 0 or not _has_commander(primary):
		return result
	var targets := _targets(state, terrain, source, primary, 10 if tactic == ILLUSION else 20)
	if targets.is_empty():
		return result
	if source is GameState.Army and state.rng.randi_range(0, 99) >= BattleOfficers.tactic_participation_chance(state, officer, source, tactic):
		return result
	var definitions := Definitions.new(state.scenario_id)
	var group := int(definitions.tactic_groups[tactic])
	var strength := definitions.tactic_power(state, tactic)
	officer.timer_days = definitions.tactic_interval(state, tactic)
	var presented := false
	for target: RefCounted in targets:
		var shown := Feedback._is_controlled(state, source.owner) or Feedback._is_controlled(state, target.owner)
		var footprint := _footprint(state, terrain, target)
		var action := _hit(state, terrain, definitions, source, target, officer, tactic, group, strength)
		actions.append(action)
		if shown:
			if not presented:
				events.append_array(Feedback.spell_opening(state, source, target, action))
				presented = true
			events.append_array(Feedback.spell_hit(state, source, target, action))
		BattleOfficers.award_tactic_result(state, source, target, [officer], group, tactic, target.soldiers > 0, action)
		events.append_array(Feedback.tactic_growth_feedback(state, source, target, action))
		if tactic == ILLUSION and action["teacher"] >= 0:
			if target.soldiers > 0:
				_learn(state, target, 22, events)
			_learn(state, source, 22, events)
		if target == primary or target.soldiers > 0:
			continue
		if target is GameState.Army:
			var defeated := Defeat.resolve(state, terrain, target, source, footprint)
			if defeated["error"] != OK:
				return defeated
			events.append({"type": "actor_removal", "army": target.id, "retirement": "defeat"})
			if not defeated["speech"].is_empty():
				events.append(defeated["speech"])
			events.append(defeated["report"])
			events.append_array(defeated["notices"])
		elif source is GameState.Army and AttackRange.building_in_contact(state, terrain, source, action["target"]):
			var occupied := Capture.occupy(state, terrain, source, action["target"])
			if occupied["error"] != OK:
				return occupied
			events.append(occupied["event"])
			events.append({"type": "actor_removal", "army": source.id})
			events.append_array(occupied["aftermath"])
			return result
	return result


static func _learn(state: GameState, unit: RefCounted, tactic: int, events: Array[Dictionary]) -> void:
	for member: GameState.Person in BattleOfficers.learn_tactic(state, unit, tactic):
		events.append(Feedback.tactic_learned(state, unit, member, tactic))


static func _targets(state: GameState, terrain: RefCounted, source: RefCounted, primary: RefCounted, radius: int) -> Array[RefCounted]:
	var candidates := {}
	for city: GameState.City in state.cities.values():
		candidates[city.id] = city
	for site: GameState.Facility in state.facilities.values():
		if BuildingTypes.is_garrison_type(site.building_type):
			candidates[50 + site.id] = site
	candidates.merge(state.armies)
	var bounds := _footprint(state, terrain, source).grow(radius)
	var keys := candidates.keys()
	keys.sort()
	var targets: Array[RefCounted] = []
	for id: int in keys:
		var unit: RefCounted = candidates[id]
		if unit == source or unit.soldiers <= 0 or (unit.military_flags & 9) == 0 or not _has_commander(unit):
			continue
		if not unit is GameState.Army and unit.under_construction:
			continue
		if Threat.enemy(state, source.owner, unit.owner).get("value", false) and bounds.intersects(_footprint(state, terrain, unit)):
			targets.append(unit)
	# The native list moves the original opponent to the end before resolving hits.
	if not targets.is_empty():
		targets.erase(primary)
		targets.append(primary)
	return targets


static func _has_commander(unit: RefCounted) -> bool:
	return not unit.officers.is_empty() if unit is GameState.Army else unit.commander >= 0


static func _footprint(state: GameState, terrain: RefCounted, unit: RefCounted) -> Rect2i:
	if unit is GameState.Army:
		return Geometry.subcell_rect(unit, terrain)
	return terrain.building_rect(state, unit.id + 50 if unit is GameState.Facility else unit.id)


static func _hit(state: GameState, terrain: RefCounted, definitions: RefCounted, source: RefCounted, target: RefCounted,
		officer: GameState.Person, tactic: int, group: int, strength: int) -> Dictionary:
	var mobile := target is GameState.Army
	var commander: GameState.Person = state.persons[target.officers[0] if mobile else target.commander]
	var lookout := commander
	var resistance := commander
	var adviser: GameState.Person
	for id: int in target.officers:
		var member: GameState.Person = state.persons[id]
		if member.effective_intelligence > lookout.effective_intelligence:
			lookout = member
		if member.proficiency[group] > resistance.proficiency[group]:
			resistance = member
		if adviser == null and member.default_tactic == 22:
			adviser = member
	var power := Weapon.ability_power(officer.effective_intelligence)
	var skill := officer.proficiency[group]
	var experience := (skill + 100) / 250 + 1
	var chance := 100 + (power - Weapon.ability_power(lookout.effective_intelligence) - 5) * 6 / 5
	var rate := 0
	if state.rng.randi_range(0, 99) < chance:
		rate = 3 if state.rng.randi_range(0, 99) < (resistance.proficiency[group] - skill) / 10 else 10
	var action := {"tactic": tactic, "officer": officer.id, "rate": rate,
		"target": target.id + 50 if target is GameState.Facility else target.id,
		"lookout": lookout.id, "resistance": resistance.id, "adviser": -1,
		"teacher": adviser.id if adviser != null else -1,
		"reported_casualties": 0, "casualties": 0, "critical": false,
		"confused": false, "composed": false, "morale_lost": 0}
	if rate == 0:
		return action
	var formation: int = target.formation
	if mobile:
		var cell: Vector2i = target.position / 5
		var water: bool = terrain.terrain_groups[cell.y * terrain.width + cell.x] == 4
		var order: int = 52 if target.military_status in [4, 7] else target.order_type
		formation = definitions.effective_formation(formation, target.ship, target.military_status, order, water).get("formation", formation)
	var percentage := power / maxi(1, 33 - strength) + experience + (7 if tactic == ILLUSION else 8)
	var casualties := mini(target.soldiers, maxi(500, target.soldiers * percentage / 100) * rate / 10)
	action["reported_casualties"] = casualties
	if not Feedback._is_controlled(state, source.owner) and Feedback._is_controlled(state, target.owner):
		casualties = Combat.apply_intensity(casualties, state.combat_intensity)
	if rate < 4 and casualties >= target.soldiers:
		casualties -= 1
	casualties = maxi(1, casualties)
	Combat.apply_wounded(target, casualties, formation if mobile else -1, state.companion_battle["wounded"])
	action["casualties"] = mini(target.soldiers, casualties)
	target.soldiers -= int(action["casualties"])
	if rate != 10 or target.soldiers == 0:
		return action
	if tactic == SORCERY:
		if state.rng.randi_range(0, 99) < 150 - lookout.effective_intelligence:
			var loss := mini(maxi(0, target.morale - 1), maxi(3, power / maxi(1, 10 - strength) + experience) * 7 / 4)
			target.morale -= loss
			action["morale_lost"] = loss
	elif adviser != null:
		action["adviser"] = adviser.id
	elif formation not in [12, 13, 14, 24, 25] and target.military_status != 8 and state.rng.randi_range(0, 99) < 150 - lookout.effective_intelligence:
		if formation == 7 and state.rng.randi_range(0, 99) < 50:
			action["composed"] = true
		else:
			action["confused"] = target.military_status != 6
			target.military_status = 6
			target.status_days = maxi(target.status_days, mini(5, power / 15 + experience))
	return action
