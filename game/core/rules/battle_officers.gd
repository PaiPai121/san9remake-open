extends RefCounted
## Individual officer outcomes during and after an engagement.

const Definitions = preload("res://core/data/army_definitions.gd")
const Affinity = preload("res://core/rules/patrol.gd")
const Health = preload("res://core/rules/officer_health.gd")
const Treasures = preload("res://core/rules/treasures.gd")
const TacticAvailability = preload("res://core/rules/tactic_availability.gd")
const Commander = preload("res://core/rules/city_commander.gd")
const Proficiency = preload("res://core/rules/proficiency.gd")
const SUPPORT_RULES := "res://assets/original/entities/duel-support.json"

static var _support_rules: Dictionary


static func combat_row(officer: GameState.Person, unit: RefCounted) -> int:
	var order: int = 52 if unit.military_status in [4, 7] else unit.order_type
	if order in range(38, 53) and unit.military_status not in [5, 6, 7] \
			and unit.formation not in [-1, 12, 13, 14, 24, 25, 27] and officer.formation_position in range(9):
		return officer.formation_position / 3
	return 3


static func tactic_participation_chance(state: GameState, officer: GameState.Person, unit: RefCounted,
		tactic: int, formation_multiplier := 1, row := -1) -> int:
	if unit.officers.is_empty():
		return 0
	var size_band := mini(unit.officers.size(), 5) - 1
	var coefficient: int = GameState.DEFAULT_TACTIC_ALLOCATION[size_band]
	if unit is GameState.Army:
		coefficient = state.companion_tactic_allocation[size_band]
		if state.companion_tactic_ability:
			var stat := officer.effective_leadership if tactic in range(12) else officer.effective_intelligence
			coefficient = coefficient * mini(150, ability_power(stat) + 60) / 100
	var rank := maxi(3, 5 - (combat_row(officer, unit) if row < 0 else row))
	return coefficient * rank * formation_multiplier * 5 / 8


static func counter_tactic_chance(state: GameState, unit: RefCounted) -> int:
	return maxi(0, 50 + unit.morale - 80) if state.companion_tactic_counter_morale else 50


static func ability_power(stat: int) -> int:
	return maxi(1, mini(stat, 60) / 3 * 2) + maxi(0, mini(stat, 80) - 60) + maxi(0, stat * 2 - 160)


static func follow_up_chance(lead: GameState.Person, person: GameState.Person, formation: int,
		story_mode: int, favored_formation := 2, state: GameState = null) -> int:
	var distance := Affinity.compatibility_distance(lead.compatibility, person.compatibility)
	var base := 25 + maxi(0, 5 - distance) * 5
	return (base * 3 / 2 if formation == favored_formation else base) + support_bonus(lead, person, story_mode, state)


static func support_bonus(lead: GameState.Person, person: GameState.Person, story_mode: int, state: GameState = null) -> int:
	var personality_bonus := 10 if person.character_key == 9 else 0
	if story_mode == GameState.StoryMode.FICTIONAL:
		return personality_bonus
	if state != null and not state.companion_friendships.is_empty():
		var key := GameState.friendship_key(lead.id, person.id)
		if state.companion_friendships.has(key):
			return int(state.companion_friendships[key]) + personality_bonus
	_load_support_rules()
	var bonus := 0
	if state == null or not state.companion_friendship_table:
		for pair: Array in _support_rules["supports"]:
			if _matches_pair(lead.character_key, person.character_key, pair):
				bonus = int(pair[2])
				break
	if lead.parent >= 0 and lead.parent == person.parent:
		var exception := false
		for pair: Array in _support_rules["shared_parent_pairs"]:
			if _matches_pair(lead.character_key, person.character_key, pair):
				exception = true
				break
		if not exception:
			bonus = 20
	if lead.id == person.parent or person.id == lead.parent:
		bonus = 20
	return bonus + personality_bonus


static func original_friendships(state: GameState) -> Dictionary:
	_load_support_rules()
	var officers_by_character := {}
	for officer: GameState.Person in state.persons.values():
		# Registered officers can borrow a historical character key.
		if officer.id < 700 and officer.character_key > 0:
			officers_by_character[officer.character_key] = officer.id
	var pairs := {}
	for row: Array in _support_rules["supports"]:
		var first := int(row[0])
		var second := int(row[1])
		if officers_by_character.has(first) and officers_by_character.has(second):
			pairs[GameState.friendship_key(officers_by_character[first], officers_by_character[second])] = int(row[2])
	return pairs


static func duel_protected_officer(state: GameState, person: GameState.Person) -> bool:
	if state.head_mode in [2, 9]:
		return Definitions.duel_protected_officer(state.scenario_id, person.id)
	_load_support_rules()
	var file := Definitions.scenario_source_file(state.scenario_id)
	var source_id := str(file.get_basename().trim_prefix("D_Sce").to_int())
	return _support_rules["protected"][source_id]["officers"].has(person.id)


static func _load_support_rules() -> void:
	if _support_rules.is_empty():
		_support_rules = JSON.parse_string(FileAccess.get_file_as_string(SUPPORT_RULES))
		for roster: Dictionary in _support_rules["protected"].values():
			roster["officers"] = PackedInt32Array(roster["officers"])


static func _matches_pair(first: int, second: int, pair: Array) -> bool:
	return (first == int(pair[0]) and second == int(pair[1])) or (first == int(pair[1]) and second == int(pair[0]))


static func learn_tactic(state: GameState, unit: RefCounted, tactic: int) -> Array[GameState.Person]:
	var group := int(Definitions.tactic_learning_requirements()[tactic][0])
	var threshold := Definitions.learning_threshold(state, tactic)
	var learned: Array[GameState.Person] = []
	var tier := tactic / 3 if tactic < 15 else (tactic - 15) / 4
	for id: int in unit.officers:
		var officer: GameState.Person = state.persons[id]
		if tactic < 31 and state.companion_officer_tiers.has(str(id)) and tier > state.officer_tactic_tiers(id)[group]:
			continue
		var excess := officer.proficiency[group] - threshold
		var previous := officer.skill_levels[tactic]
		if previous == 2 or excess < 0 or state.rng.randi_range(0, 99) >= mini(70, 30 + excess / 5):
			continue
		var already_available := TacticAvailability.levels(state, officer)[tactic] > 0
		officer.skill_levels[tactic] = 2
		if not already_available:
			officer.tactic_count += 1
		learned.append(officer)
	return learned


static func award_tactic_result(state: GameState, source: RefCounted, target: RefCounted, participants: Array[GameState.Person],
		group: int, lesson: int, target_survived: bool, action: Dictionary) -> void:
	if lesson >= 0 and target_survived:
		var learners := _learners(state, target, lesson)
		if not learners.is_empty():
			action["target_learned"] = learners
	var chosen: GameState.Person = participants[state.rng.randi_range(0, participants.size() - 1)]
	var base_field := "intelligence" if group >= 7 else "strength"
	if state.practice_ability(chosen, base_field):
		action["ability_growth"] = Vector3i(chosen.id, 2 if group >= 7 else 1, chosen.get(base_field))
	var base := 3
	if state.companion_proficiency_tactic_bonus:
		var force: GameState.Force = state.forces[state.forces[source.owner].parent_force]
		if force.id != state.player_force and (force.relation_flags & 1) == 0:
			base = 4
	Proficiency.award_unit(state, source, group, base)
	if state.companion_proficiency_tactic_bonus:
		for member: GameState.Person in participants:
			Proficiency.award(state, member, group, 2)
		Proficiency.award(state, participants[0], group, base)
	if lesson >= 0:
		var learners := _learners(state, source, lesson)
		if not learners.is_empty():
			action["source_learned"] = learners
	if action.has("target_learned") or action.has("source_learned"):
		action["lesson"] = lesson


static func _learners(state: GameState, unit: RefCounted, lesson: int) -> Array[int]:
	var learners: Array[int] = []
	for person: GameState.Person in learn_tactic(state, unit, lesson):
		learners.append(person.id)
	return learners


static func can_die(state: GameState, unit: RefCounted, officer: GameState.Person) -> bool:
	var realm: GameState.Force = state.forces[state.forces[unit.owner].parent_force]
	var commander: int = unit.officers[0] if unit is GameState.Army else unit.commander
	return (officer.id != commander or state.companion_battle["commander_death"]) and officer.status != 0 \
		and (realm.relation_flags & 4) == 0 and highest_base_ability(officer) < death_ability_limit(state)


static func highest_base_ability(officer: GameState.Person) -> int:
	return maxi(maxi(officer.leadership, officer.strength), maxi(officer.intelligence, officer.politics))


static func death_ability_limit(state: GameState) -> int:
	return 121 if state.companion_battle["high_officer_death"] else 80


static func record_death(state: GameState, unit: RefCounted, officer: GameState.Person, arrow := false) -> void:
	var realm: GameState.Force = state.forces[state.forces[unit.owner].parent_force]
	preload("res://core/sim/campaign_journal.gd").combat_death(state, realm, officer, arrow)
	unit.officers.erase(officer.id)
	Definitions.new(state.scenario_id).remove_rank(officer)
	officer.status = 8
	officer.prisoner_force = -1
	for item: GameState.Treasure in Treasures.held_by(state, officer.id):
		Treasures.give(state, item, realm.ruler)


static func roll_arrow_volley(state: GameState, source: RefCounted, target: RefCounted,
		participants: Array[GameState.Person], tactic: int, damage_rate: int) -> Dictionary:
	if damage_rate < 10 or (tactic not in range(6, 12) and tactic not in [31, 32]):
		return {}
	var marksmen := participants.filter(func(person: GameState.Person) -> bool: return person.proficiency[3] > 300)
	if marksmen.is_empty():
		return {}
	var defenders: Array[GameState.Person] = []
	var target_order: int = 52 if target.military_status in [4, 7] else target.order_type
	for id: int in target.officers:
		var person: GameState.Person = state.persons[id]
		if person.health == 0 and (combat_row(person, target) < 2 if target_order in range(38, 53) else not person.acted):
			defenders.append(person)
	if defenders.is_empty():
		return {}
	var shooter: GameState.Person = marksmen[state.rng.randi_range(0, marksmen.size() - 1)]
	var formation_bonus := 30 if tactic < 31 and source.formation == 5 else 0
	var chance := arrow_volley_chance(state, shooter.proficiency[3], formation_bonus)
	if state.rng.randi_range(0, 99) >= chance:
		return {}
	var defender: GameState.Person = defenders[state.rng.randi_range(0, defenders.size() - 1)]
	var difference := strength_score(shooter.effective_strength) - strength_score(defender.effective_strength)
	var injury := 0
	if shooter.effective_strength < defender.effective_strength:
		injury = 4 if state.rng.randi_range(0, 99) < maxi(0, 70 + difference) else 1
	else:
		injury = 7 if state.rng.randi_range(0, 99) < difference else 4
	return {"shooter": shooter.id, "officer": defender.id, "injury": injury}


static func arrow_volley_chance(state: GameState, proficiency: int, formation_bonus: int) -> int:
	if state.companion_battle["sniping"]:
		var divisor := 40 - 2 * int(state.companion_battle["sniping_coefficient"])
		return maxi(0, formation_bonus - 5) + mini(50, proficiency / divisor)
	var skill := proficiency / 100
	return skill * skill / 2 + formation_bonus


static func apply_arrow_hit(state: GameState, source: RefCounted, target: RefCounted, hit: Dictionary) -> void:
	var officer: GameState.Person = state.persons[hit["officer"]]
	var injury: int = hit["injury"]
	Health.set_health(officer, maxi(officer.health, injury))
	hit["reported_health"] = mini(7, officer.health + injury)
	var source_force: int = state.forces[source.owner].parent_force
	var target_force: int = state.forces[target.owner].parent_force
	hit["died"] = state.battle_deaths_enabled and state.head_mode not in [2, 9] \
		and (source_force == state.player_force or target_force == state.player_force) \
		and can_die(state, target, officer) and state.rng.randi_range(0, 99) < injury * injury
	if hit["died"]:
		var commander: int = target.officers[0] if target is GameState.Army else target.commander
		# A commander remains attached until the report has captured the original unit name.
		if officer.id == commander:
			hit["replace_commander"] = true
		else:
			record_death(state, target, officer, true)


static func finish_commander_arrow_hits(state: GameState, terrain: RefCounted, target: RefCounted, actions: Array) -> Dictionary:
	var events: Array[Dictionary] = []
	for action: Dictionary in actions:
		var hit: Dictionary = action.get("officer_hit", {})
		if not hit.get("replace_commander", false):
			continue
		var mobile := target is GameState.Army
		var disbanded := {} if not mobile else preload("res://core/rules/battle_feedback.gd").army_disbanded(state, target)
		record_death(state, target, state.persons[hit["officer"]], true)
		if mobile:
			var result: Error = preload("res://core/sim/officer_lifecycle.gd").reorganize_army(state, terrain, target)
			if result != OK:
				return {"error": result}
			if not state.armies.has(target.id):
				events.append_array([disbanded, {"type": "actor_removal", "army": target.id}])
		else:
			target.commander = -1
			Commander.select(state, target)
	return {"error": OK, "events": events}


static func strength_score(strength: int) -> int:
	return maxi(1, mini(strength, 60) / 2) + maxi(0, mini(strength, 80) - 60) \
		+ maxi(0, maxi(0, strength - 90) * 3 - 160 + mini(strength, 90) * 2)
