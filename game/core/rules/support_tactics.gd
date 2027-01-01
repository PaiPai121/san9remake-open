extends RefCounted
## 鼓舞 strengthens the caster's unit. 治療 treats troops from the same force.

const Definitions = preload("res://core/data/army_definitions.gd")
const BattleOfficers = preload("res://core/rules/battle_officers.gd")
const Weapon = preload("res://core/rules/weapon_tactics.gd")
const Health = preload("res://core/rules/officer_health.gd")
const ENCOURAGE := 28
const HEAL := 29


## Rolled once for the initiating commander before ordinary tactics.
## This does not spend a tactic or change its cooldown.
static func inspire(state: GameState, unit: RefCounted) -> GameState.Person:
	if not state.companion_leader_inspire or unit.morale >= 70 or unit.military_status != 1:
		return null
	var commander: int
	if unit is GameState.Army:
		if unit.officers.is_empty():
			return null
		commander = unit.officers[0]
	else:
		if (unit.military_flags & 0x400000) == 0:
			return null
		commander = unit.commander
	var leader: GameState.Person = state.persons.get(commander)
	if leader == null or leader.status not in [0, 1] or leader.health != 0:
		return null
	if state.rng.randi_range(0, 99) >= 4:
		return null
	var total := leader.effective_leadership + leader.effective_strength + leader.effective_intelligence + leader.effective_politics
	unit.morale += maxi(6, total / 24)
	return leader


static func resolve(state: GameState, source: RefCounted, actor: GameState.Person, tactic: int) -> Dictionary:
	if actor.timer_days > 0 or (source.military_flags & 0x300000) != 0:
		return {}
	var definitions := Definitions.new(state.scenario_id)
	var power := Weapon.ability_power(actor.effective_intelligence)
	var group: int = definitions.tactic_groups[tactic]
	var experience := (actor.proficiency[group] + 100) / 250 + 1
	var strength: int = definitions.tactic_power(state, tactic)
	if tactic == ENCOURAGE:
		if source.morale >= 80:
			return {}
		if source is GameState.Army and not _participates(state, actor, source, tactic):
			return {}
		var boost := clampi(power / maxi(1, 15 - strength) + experience * 2, 6, 30)
		source.morale = mini(100, source.morale + boost)
		actor.timer_days = definitions.tactic_interval(state, tactic)
		var result := {"tactic": tactic, "officer": actor.id, "morale": source.morale}
		BattleOfficers.award_tactic_result(state, source, null, [actor], group, tactic, false, result)
		return result
	var center: Vector2i = source.position / 5 if source is GameState.Army else source.cell
	var realm: GameState.Force = state.forces[state.forces[source.owner].parent_force]
	var recipients := {}
	var urgent := false
	for army: GameState.Army in state.armies.values():
		if army.military_status == 0 or (army.military_flags & 8) == 0 or state.forces[army.owner].parent_force != realm.id:
			continue
		if roundi(center.distance_to(army.position / 5)) > 5:
			continue
		var officer: GameState.Person = state.persons[army.officers[0]]
		var room := maxi(0, mini(60000, definitions.soldier_limit(officer, realm)) - army.soldiers)
		var disrupted := army.military_status in [6, 7]
		var injured := army.officers.any(func(id: int) -> bool: return state.persons[id].health > 0)
		var has_wounded := room > 0 and army.secondary_soldiers > 0
		if has_wounded or disrupted or injured:
			recipients[army.id] = room
			urgent = urgent or disrupted or officer.health > 0 or (has_wounded and army.secondary_soldiers * 2 > army.soldiers)
	if not urgent or not _participates(state, actor, source, tactic):
		return {}
	var percent := mini(100, power / maxi(1, 20 - strength) + experience * 3)
	var restored := {}
	for id: int in recipients:
		var army: GameState.Army = state.armies[id]
		var wounded := army.secondary_soldiers
		var recovered := mini(recipients[id], mini(wounded, maxi(1000, percent * wounded / 100)))
		army.soldiers += recovered
		army.secondary_soldiers -= recovered
		army.military_status = 1
		army.status_days = 0
		for person_id: int in army.officers:
			var person: GameState.Person = state.persons[person_id]
			if person.health > 0:
				Health.set_health(person, 0)
		restored[id] = recovered
	actor.timer_days = definitions.tactic_interval(state, tactic)
	var result := {"tactic": tactic, "officer": actor.id, "restored": restored}
	BattleOfficers.award_tactic_result(state, source, null, [actor], group, tactic, false, result)
	return result


static func _participates(state: GameState, actor: GameState.Person, source: RefCounted, tactic: int) -> bool:
	return state.rng.randi_range(0, 99) < BattleOfficers.tactic_participation_chance(state, actor, source, tactic)
