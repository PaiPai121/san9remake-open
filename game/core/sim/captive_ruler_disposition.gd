extends RefCounted
## The captor decides a genuine ruler's fate at the end of a day.

const Prisoners = preload("res://core/sim/prisoners.gd")
const Lifecycle = preload("res://core/sim/officer_lifecycle.gd")
const Succession = preload("res://core/sim/ruler_succession.gd")
const Coalition = preload("res://core/sim/coalition_lifecycle.gd")
const History = preload("res://core/sim/historical_battle.gd")
const Feedback = preload("res://core/rules/battle_feedback.gd")
const ActingRuler = preload("res://core/sim/acting_ruler.gd")
const ForceCollapse = preload("res://core/sim/force_collapse.gd")

enum Choice { RELEASE, EXECUTE }


static func settle(state: GameState, terrain: RefCounted, choices: Dictionary, successors: Dictionary) -> Dictionary:
	var events: Array[Dictionary] = []
	for id: int in captives(state):
		var ruler: GameState.Person = state.persons[id]
		var former := History.realm(state, ruler.prisoner_force)
		var site := state.building(ruler.location)
		var escort: GameState.Army = state.armies.get(ruler.location)
		if former == null or (site == null and escort == null):
			continue
		var holder := History.realm(state, site.owner if site != null else escort.owner)
		if holder == null or holder == former:
			continue
		var square: Vector2i = site.cell if site != null else escort.position / 5
		if former.ruler == id and former.captive_ruler == -1:
			var appointment := ActingRuler.appoint(state, former, id, true, square)
			if appointment["error"] != OK:
				return appointment
			if former.captive_ruler == id:
				events.append_array(appointment["events"])
				continue
			var region := CampaignLoader.region_reference(state.scenario_id)
			var supported := ForceCollapse.check_last_city(state, former, -1, region)
			if supported["error"] != OK:
				return supported
			var defeated := ForceCollapse.collapse(state, terrain, former, square, region, holder)
			if defeated["error"] != OK:
				return defeated
			events.append_array(defeated["events"])
			if state.campaign_outcome() != GameState.Outcome.IN_PROGRESS:
				break
			continue
		var execute := false
		if _controlled(state, holder):
			if not choices.has(id):
				return {"error": ERR_BUSY, "choice": "captive_ruler", "person": id,
					"force": holder.id, "square": square, "campaign": state}
			execute = choices[id] == Choice.EXECUTE
		else:
			execute = _subjugates(state, former, holder) or state.rng.randi_range(0, 99) < execution_chance(former, holder, ruler)
		if execute:
			var result := _execute(state, terrain, former, holder, ruler, square, successors)
			if result["error"] != OK:
				return result
			events.append_array(result["events"])
		else:
			var released := Prisoners.release(state, terrain, holder, ruler)
			if released["error"] != OK:
				return released
			if _controlled(state, former):
				var notice := Feedback.prisoner_released(state, holder, former, ruler)
				events.append({"type": "prisoner_released", "force": holder.id, "square": square, "messages": [notice]})
		if state.campaign_outcome() != GameState.Outcome.IN_PROGRESS:
			break
	return {"error": OK, "events": events}


static func captives(state: GameState) -> Array[int]:
	var rulers: Array[int] = []
	for force: GameState.Force in state.forces.values():
		if force.parent_force == force.id:
			var ruler: int = force.captive_ruler if force.captive_ruler >= 0 else force.ruler
			if state.persons[ruler].status == 4:
				rulers.append(ruler)
	rulers.sort()
	return rulers


static func execution_chance(former: GameState.Force, holder: GameState.Force, ruler: GameState.Person) -> int:
	var highest := maxi(maxi(ruler.effective_strength, ruler.effective_leadership), maxi(ruler.effective_intelligence, ruler.effective_politics))
	return maxi(0, 70 - holder.base_reputation / 10 - highest / 2 - holder.relations[former.id])


static func question(state: GameState, captor_id: int, ruler_id: int) -> PackedByteArray:
	var captive: GameState.Person = state.persons[ruler_id]
	var captor: GameState.Person = state.persons[state.forces[captor_id].ruler]
	return History.dialog(7207, "", {0x01da: Feedback._person_name(Feedback._officer_name(captor)),
		0x02da: Feedback._person_name(Feedback._officer_name(captive))})["text"]


static func _execute(state: GameState, terrain: RefCounted, former: GameState.Force, holder: GameState.Force,
		ruler: GameState.Person, square: Vector2i, successors: Dictionary) -> Dictionary:
	var events: Array[Dictionary] = []
	if _subjugates(state, former, holder):
		if _controlled(state, former) and not successors.has(ruler.id) and not Succession.candidates(state, former, ruler, true).is_empty():
			return Lifecycle.resolve_death(state, terrain, ruler, successors)
		events.append(Coalition.court_lost(state, former, square, holder))
	var death := Lifecycle.resolve_death(state, terrain, ruler, successors)
	if death["error"] != OK:
		return death
	for person: GameState.Person in state.persons.values():
		if History.realm(state, state.person_force(person.id)) != former:
			continue
		var family := int(person.kinship_group >= 0 and person.kinship_group == ruler.kinship_group)
		var direct := int(person.parent == ruler.id or ruler.parent == person.id)
		person.force_affinity[holder.id] = maxi(0, mini(50, int(person.force_affinity[holder.id])) - 5 * (1 + family + direct))
	var aftermath: Array = death["events"]
	if successors.has(ruler.id):
		aftermath = aftermath.filter(func(event: Dictionary) -> bool: return event.get("officer") != ruler.id or event["type"] != "officer_death")
	events.append_array(aftermath)
	return {"error": OK, "events": events}


static func _subjugates(state: GameState, former: GameState.Force, holder: GameState.Force) -> bool:
	return state.scenario_countdown > 0 and (holder.relation_flags & Coalition.MEMBER) != 0 and (former.relation_flags & Coalition.TARGET) != 0


static func _controlled(state: GameState, force: GameState.Force) -> bool:
	return force.id == state.player_force or (force.relation_flags & 1) != 0
