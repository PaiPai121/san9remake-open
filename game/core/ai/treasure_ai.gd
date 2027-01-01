extends RefCounted
## Court treasure orders use the same inventory and affinity changes as the player.

const Assignment = preload("res://core/commands/treasure_assignment.gd")
const Treasures = preload("res://core/rules/treasures.gd")
const Relations = preload("res://core/commands/covert_mission.gd")
const SOURCE := "res://assets/original/entities/treasure-ai.json"


static func award(state: GameState, force_id: int) -> Dictionary:
	var force: GameState.Force = state.forces[force_id]
	var inventory := Treasures.held_by(state, force.ruler)
	var events: Array[Dictionary] = []
	if inventory.size() < 3:
		return {"error": OK, "events": events}
	var ruler: GameState.Person = state.persons[force.ruler]
	if ruler.honor < 6 and ruler.ambition > 10:
		return {"error": OK, "events": events}
	var recipient: GameState.Person
	var lowest := 101
	for id: int in state.persons:
		var officer: GameState.Person = state.persons[id]
		if officer.status not in [1, 2, 3] or _court(state, state.person_force(id)) != force_id:
			continue
		var loyalty := int(officer.force_affinity[force_id])
		if loyalty >= 70 and loyalty < lowest:
			recipient = officer
			lowest = loyalty
	if recipient == null or recipient.item_count >= 5:
		return {"error": OK, "events": events}
	var source: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(SOURCE))
	var offers := _award_candidates(inventory, source, ruler, recipient)
	if offers.is_empty():
		return {"error": OK, "events": events}
	var item: GameState.Treasure = offers[state.rng.randi_range(0, offers.size() - 1)]
	var result := Assignment.award(state, force, item, recipient, false)
	if result["error"] != OK:
		return result
	events.append({"type": "treasure_awarded", "force": force_id, "item": item.id, "person": recipient.id})
	return {"error": OK, "events": events}


static func confiscate(state: GameState, force_id: int) -> Dictionary:
	var force: GameState.Force = state.forces[force_id]
	var ruler: GameState.Person = state.persons[force.ruler]
	var region := CampaignLoader.region_reference(state.scenario_id)
	var targets: Array[GameState.Person] = []
	var events: Array[Dictionary] = []
	for person: GameState.Person in state.persons.values():
		if person.item_count < 2 or (person.kinship_group >= 0 and person.kinship_group == ruler.kinship_group):
			continue
		if person.status == 4:
			var holding := state.building(person.location)
			if holding == null or _court(state, holding.owner) != force_id or person.force_affinity[force_id] > 60:
				continue
			if person.prisoner_force >= 0 and Relations.relationship(state, region, person.prisoner_force, force_id) >= 20:
				continue
		elif person.status not in [1, 2, 3] or _court(state, state.person_force(person.id)) != force_id or person.force_affinity[force_id] > 50:
			continue
		targets.append(person)
	if targets.is_empty():
		return {"error": OK, "events": events}
	var source: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(SOURCE))
	targets.sort_custom(func(a: GameState.Person, b: GameState.Person) -> bool:
		var first := _confiscation_priority(a, force_id)
		var second := _confiscation_priority(b, force_id)
		return first > second if first != second else a.id < b.id)
	for person: GameState.Person in targets:
		var eligible := Treasures.held_by(state, person.id).filter(func(item: GameState.Treasure) -> bool:
			return not _keepsake(source, item, person))
		if eligible.is_empty():
			continue
		var item: GameState.Treasure = eligible[state.rng.randi_range(0, eligible.size() - 1)]
		var result := Assignment.confiscate(state, force, item, false)
		if result["error"] != OK:
			return result
		events.append({"type": "treasure_confiscated", "force": force_id, "item": item.id, "person": person.id})
	return {"error": OK, "events": events}


static func _award_candidates(inventory: Array[GameState.Treasure], source: Dictionary, ruler: GameState.Person, recipient: GameState.Person) -> Array[GameState.Treasure]:
	var retained := {}
	var eligible: Array[GameState.Treasure] = []
	for item: GameState.Treasure in inventory:
		if source["protected"].any(func(id: Variant) -> bool: return int(id) == item.id):
			continue
		var attribute := item.attribute
		var value := item.bonus if attribute >= 0 else item.value
		if _keepsake(source, item, ruler):
			retained[attribute] = {"value": 2147483647, "item": item}
		elif not _keepsake(source, item, recipient) and value > int(retained.get(attribute, {"value": -1})["value"]):
			if retained.has(attribute):
				eligible.append(retained[attribute]["item"])
			retained[attribute] = {"value": value, "item": item}
		else:
			eligible.append(item)
	return eligible


static func _keepsake(source: Dictionary, item: GameState.Treasure, person: GameState.Person) -> bool:
	return source["keepsakes"].get(str(item.id), []).any(func(key: Variant) -> bool: return int(key) == person.character_key)


static func _court(state: GameState, force_id: int) -> int:
	var force: GameState.Force = state.forces.get(force_id)
	return force.parent_force if force != null else -1


static func _confiscation_priority(person: GameState.Person, force_id: int) -> int:
	if person.status == 4:
		return 255 + (int(person.force_affinity[person.prisoner_force]) if person.prisoner_force >= 0 else 0)
	return 255 - int(person.force_affinity[force_id])
