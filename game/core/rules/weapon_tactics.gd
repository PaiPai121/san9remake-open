extends RefCounted
## Damage and fatigue for original weapon tactics.

const Definitions = preload("res://core/data/army_definitions.gd")
const Combat = preload("res://core/rules/combat_stats.gd")
const BattleOfficers = preload("res://core/rules/battle_officers.gd")
const OfficerTraining = preload("res://core/sim/officer_training.gd")


static func resolve(state: GameState, source: GameState.Army, target: RefCounted, officer_ids: Array, base_losses: int,
		naval_tactic := -1, secondary_tactic := -1) -> Dictionary:
	var definitions := Definitions.new(state.scenario_id)
	var naval := naval_tactic in range(31, 35)
	var formation := definitions.effective_formation(source.formation, source.ship, source.military_status, source.order_type, naval)
	if formation["error"] != OK:
		return formation
	var losses := 0
	var actions := []
	for id: int in officer_ids:
		var officer: GameState.Person = state.persons[id]
		if officer.timer_days > 0:
			continue
		var tactic := naval_tactic if naval else (secondary_tactic if secondary_tactic >= 0 else officer.default_tactic)
		if not naval and tactic not in range(12):
			return {"error": ERR_UNAVAILABLE, "reason": "A non-weapon tactic requires its own outcome", "officer": id, "tactic": tactic}
		var group: int = definitions.tactic_groups[tactic]
		var strength: int = definitions.tactic_power(state, tactic)
		var defenders_skill := 0
		var strongest := -1
		for member: int in target.officers:
			var skill: int = state.persons[member].proficiency[group]
			if strongest < 0 or skill > defenders_skill:
				defenders_skill = skill
				strongest = member
		var rate := 15 if group == 0 and target is GameState.Army and target.formation == 11 else 10
		if rate == 10 and state.rng.randi_range(0, 99) < (defenders_skill - officer.proficiency[group]) / 20:
			rate = 1
		var participants: Array[GameState.Person] = [officer]
		var joined_tactics := {}
		var favored_formation := 4 if state.companion_tactic_goose_linkage else 2
		var available_allies: Array = [] if secondary_tactic >= 0 else source.officers
		for member: int in available_allies:
			var ally: GameState.Person = state.persons[member]
			if ally == officer or ally.timer_days > 0 or ally.health > 0:
				continue
			var linked_tactic := tactic if naval else ally.default_tactic
			if linked_tactic != tactic and (not state.companion_tactic_same_family or linked_tactic not in range(12) \
					or definitions.tactic_groups[linked_tactic] != group):
				continue
			var chance := BattleOfficers.follow_up_chance(officer, ally, formation["formation"], state.story_mode, favored_formation, state)
			if state.rng.randi_range(0, 99) < chance:
				participants.append(ally)
				if linked_tactic != tactic:
					joined_tactics[member] = linked_tactic
		var power := _officer_damage(officer, strength, group)
		for ally: GameState.Person in participants.slice(1):
			var linked_strength: int = definitions.tactic_power(state, joined_tactics.get(ally.id, tactic))
			power += _officer_damage(ally, linked_strength, group) / 2
		var officer_hit := BattleOfficers.roll_arrow_volley(state, source, target, participants, tactic, rate)
		var last: GameState.Person = participants.back()
		var critical := state.rng.randi_range(0, 99) < last.proficiency[group] / 100 + 1
		if critical and not naval:
			OfficerTraining.recommend_after_critical_tactic(state, source.owner, officer, tactic)
		var tactic_damage := _companion_damage(state, source, target, officer, tactic, power * (2 if critical else 1))
		var damage := (base_losses + tactic_damage) * rate / 10
		if target.military_status in [5, 6, 7]:
			damage = damage * 13 / 10
		var remaining: int = target.soldiers - losses
		var reported := mini(remaining, damage)
		var raw_damage := damage
		if state.forces[target.owner].parent_force == state.player_force and state.forces[source.owner].parent_force != state.player_force:
			damage = wrapi(damage * (state.combat_intensity + 100), -2147483648, 2147483648) / 100
		damage = maxi(damage, 1)
		if rate < 4 and damage >= remaining:
			damage = maxi(1, damage - 1)
		damage = mini(remaining, damage)
		losses += damage
		for person: GameState.Person in participants:
			person.timer_days = definitions.tactic_interval(state, tactic) / (1 if person == officer else 3)
		var joined: Array[int] = []
		for person: GameState.Person in participants.slice(1):
			joined.append(person.id)
		var action := {"officer": id, "tactic": tactic, "casualties": damage, "reported_casualties": reported,
			"remaining_soldiers": remaining - damage,
			"defending_officer": strongest, "joined": joined, "critical": critical,
			"raw_damage": raw_damage, "effective": rate > 1}
		if not joined_tactics.is_empty():
			action["joined_tactics"] = joined_tactics
		if not officer_hit.is_empty():
			if damage < remaining:
				BattleOfficers.apply_arrow_hit(state, source, target, officer_hit)
			action["officer_hit"] = officer_hit
		var lesson := tactic
		if naval:
			var ship_type: int = formation["formation"]
			lesson = Definitions.REQUIRED_TACTICS[ship_type] if ship_type in range(21, 24) else -1
		BattleOfficers.award_tactic_result(state, source, target, participants, group, lesson, damage < remaining, action)
		actions.append(action)
		if losses == target.soldiers:
			break
	return {"error": OK, "losses": losses, "actions": actions}


static func garrison_volley(state: GameState, garrison: RefCounted, target: GameState.Army, base_losses: int) -> Dictionary:
	var officer: GameState.Person = state.persons[garrison.commander]
	var tactic := Combat.garrison_tactic(garrison)
	var definitions := Definitions.new(state.scenario_id)
	var group := int(definitions.tactic_groups[tactic])
	var strength := definitions.tactic_power(state, tactic)
	var skill := officer.proficiency[group]
	var opposing_skill := 0
	var strongest: int = target.officers[0]
	for id: int in target.officers:
		var proficiency: int = state.persons[id].proficiency[group]
		if proficiency > opposing_skill:
			opposing_skill = proficiency
			strongest = id
	var rate := 1 if state.rng.randi_range(0, 99) < (opposing_skill - skill) / 20 else 10
	var marksmen: Array[GameState.Person] = [officer]
	var officer_hit := BattleOfficers.roll_arrow_volley(state, garrison, target, marksmen, tactic, rate)
	var critical := state.rng.randi_range(0, 99) < skill / 100 * 2 + 1
	if critical:
		OfficerTraining.recommend_after_critical_tactic(state, garrison.owner, officer, tactic)
	var power := _officer_damage(officer, strength, group) * (2 if critical else 1)
	var damage := (base_losses + _companion_damage(state, garrison, target, officer, tactic, power)) * rate / 10
	if target.military_status in [5, 6, 7]:
		damage = damage * 13 / 10
	var reported := mini(target.soldiers, damage)
	var raw_damage := damage
	if state.forces[target.owner].parent_force == state.player_force and state.forces[garrison.owner].parent_force != state.player_force:
		damage = Combat.apply_intensity(damage, state.combat_intensity)
	if rate < 4 and damage >= target.soldiers:
		damage = maxi(0, damage - 1)
	var losses := mini(target.soldiers, maxi(1, damage))
	officer.timer_days = 3
	var source_id: int = garrison.id + 50 if garrison is GameState.Facility else garrison.id
	var result := {"officer": officer.id, "tactic": tactic, "source": source_id, "target": target.id,
		"remaining_soldiers": target.soldiers - losses,
		"casualties": losses, "reported_casualties": reported, "defending_officer": strongest, "critical": critical,
		"raw_damage": raw_damage, "effective": rate > 1}
	if not officer_hit.is_empty() and losses < target.soldiers:
		BattleOfficers.apply_arrow_hit(state, garrison, target, officer_hit)
		result["officer_hit"] = officer_hit
	BattleOfficers.award_tactic_result(state, garrison, target, marksmen, group, tactic, losses < target.soldiers, result)
	return result


static func _officer_damage(person: GameState.Person, strength: int, group: int) -> int:
	return maxi(70, ability_power(person.effective_strength) + 45) * (person.proficiency[group] / 2 + 1000) * strength / 1000


static func _companion_damage(state: GameState, source: RefCounted, target: RefCounted, officer: GameState.Person, tactic: int, power: int) -> int:
	var options := state.companion_battle
	var soldiers: int = source.soldiers
	if soldiers >= 10000 and options["large_force"]:
		var effective := mini(maxi(0, officer.effective_leadership - 60) * 1000, soldiers)
		power = ((100000 + effective) / 16) * power / 6250
	elif soldiers < 10000 and options["small_force"]:
		power = floori(sqrt(float(soldiers))) * power / 100
	if options["ranged_garrison"] and not target is GameState.Army and tactic in range(6, 12):
		if tactic < 9 or source.formation != 8:
			power = power * maxi(1024, 2048 - target.durability) / 2048
	return power * int(options["damage"]) / 10


static func ability_power(stat: int) -> int:
	return BattleOfficers.ability_power(stat)
