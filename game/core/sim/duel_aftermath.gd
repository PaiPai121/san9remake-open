extends RefCounted
## Apply the original duel's officer outcomes on the daily candidate.

const Dialogue = preload("res://core/rules/duel_dialogue.gd")
const Officers = preload("res://core/rules/battle_officers.gd")
const Health = preload("res://core/rules/officer_health.gd")
const Treasures = preload("res://core/rules/treasures.gd")
const Feedback = preload("res://core/rules/battle_feedback.gd")
const Defeat = preload("res://core/sim/army_defeat.gd")
const OfficerTraining = preload("res://core/sim/officer_training.gd")
const Lifecycle = preload("res://core/sim/officer_lifecycle.gd")
const Rulers = preload("res://core/sim/acting_ruler.gd")
const Definitions = preload("res://core/data/army_definitions.gd")


static func apply(state: GameState, terrain: RefCounted, attacker: GameState.Army, defender: GameState.Army,
		duel: Dictionary, previous_morale: Vector2i) -> Dictionary:
	var armies := [attacker, defender]
	var winner := int(duel["winner"])
	var victor: GameState.Army = armies[winner]
	var loser: GameState.Army = armies[1 - winner]
	var victor_force: GameState.Force = state.forces[state.forces[victor.owner].parent_force]
	var loser_force: GameState.Force = state.forces[state.forces[loser.owner].parent_force]
	var visible := Feedback._is_controlled(state, victor.owner) or Feedback._is_controlled(state, loser.owner)
	if visible:
		var dialogue := Dialogue.new().prepare(state, attacker, defender, duel["bouts"])
		if dialogue["error"] != OK:
			return dialogue
		duel["dialogue"] = dialogue["bouts"]
	var events: Array[Dictionary] = Feedback.duel_opening(state, attacker, defender, duel, visible)
	var defeated: Array = duel["defeated"]
	var former_commander := int(loser.officers[0])
	var report_if_removed := Feedback.army_disbanded(state, loser)
	var candidates: Dictionary[int, bool] = {}
	for id: int in duel["lineups"][1 - winner]:
		var person: GameState.Person = state.persons[id]
		candidates[id] = id in duel["continued"] or (loser_force.relation_flags & 4) != 0 or Officers.duel_protected_officer(state, person)
	if visible and state.battle_deaths_enabled:
		for id in candidates:
			var person: GameState.Person = state.persons[id]
			var protected: bool = candidates[id] or (id == former_commander and not state.companion_battle["commander_death"])
			var chance := death_chance(person, state.head_mode, protected,
				Officers.death_ability_limit(state), state.companion_battle["duel_death_coefficient"])
			if chance > 0 and state.rng.randi_range(0, 99) < chance:
				events.append_array(Feedback.duel_death(person, loser_force.id, loser.position / 5))
				Officers.record_death(state, loser, person)
	if (victor_force.relation_flags & 4) == 0:
		var definitions := Definitions.new(state.scenario_id)
		var took_prisoner := false
		for id in candidates:
			var person: GameState.Person = state.persons[id]
			var chance := capture_chance(person, state.head_mode, candidates[id] or id == former_commander or Treasures.has_mount(state, id))
			if chance <= 0 or state.rng.randi_range(0, 99) >= chance:
				continue
			var ruler := person.status == 0
			loser.officers.erase(person.id)
			Defeat.take_prisoner(person, definitions, loser.owner, victor.id)
			took_prisoner = true
			events.append_array(Feedback.duel_capture(state, person, loser, victor))
			if loser_force.ruler == person.id:
				var appointment := Rulers.appoint(state, loser_force, person.id, ruler, loser.position / 5)
				if appointment["error"] != OK:
					return appointment
				events.append_array(appointment["events"])
		if took_prisoner:
			OfficerTraining.recommend_after_prisoner_capture(state, victor)
	for result: Vector2i in defeated:
		var person: GameState.Person = state.persons[result.y]
		if person.status in [4, 8]:
			continue
		Health.set_health(person, 7)
		if Feedback._is_controlled(state, armies[result.x].owner):
			events.append(Feedback.duel_rescued(person, armies[result.x]))
	if visible:
		for side in 2:
			var army: GameState.Army = armies[side]
			if not army.officers.is_empty() and army.morale != previous_morale[side]:
				events.append(Feedback.duel_morale(state, army, army.morale > previous_morale[side]))
	if former_commander not in loser.officers:
		var error := Lifecycle.reorganize_army(state, terrain, loser)
		if error != OK:
			return {"error": error, "reason": "A duel left the army without its commander"}
		if not state.armies.has(loser.id):
			events.append(report_if_removed)
			events.append({"type": "actor_removal", "army": loser.id})
	return {"error": OK, "events": events}


static func capture_chance(person: GameState.Person, mode: int, protected: bool) -> int:
	if protected or mode == 9 or person.status == 8:
		return 0
	return clampi(120 - Officers.strength_score(person.effective_strength), 0, 60)


static func death_chance(person: GameState.Person, mode: int, protected: bool, ability_limit := 80, coefficient := 0) -> int:
	if protected or mode in [2, 9] or person.status == 0 or Officers.highest_base_ability(person) >= ability_limit:
		return 0
	return clampi(80 + 4 * coefficient - person.effective_strength, 0, 30)
