extends RefCounted
## Original opening dialogue bound to a new court's live officers.

const Text = preload("res://core/rules/battle_feedback.gd")
const Estimate = preload("res://core/sim/force_estimates.gd")
const SortieFeedback = preload("res://core/rules/sortie_feedback.gd")


static func prepare(state: GameState) -> Dictionary:
	var messages := San9TextData.new()
	var error := messages.load_bundle()
	if error != OK:
		return {"error": error}
	var force: GameState.Force = state.forces[state.player_force]
	var ruler: GameState.Person = state.persons[force.ruler]
	var speaker := ruler
	var cities := 0
	for city: GameState.City in state.cities.values():
		if city.owner != force.id:
			continue
		cities += 1
		for id: int in city.officers:
			var candidate: GameState.Person = state.persons[id]
			if candidate.id != ruler.id and (speaker.id == ruler.id or candidate.effective_intelligence > speaker.effective_intelligence):
				speaker = candidate
	var title := state.force_name_bytes(force.id)
	var speaker_name := Text._officer_name(speaker)
	var people: Array[GameState.Person] = [speaker, ruler, ruler, ruler]
	var vm := San9MessageVM.new()
	var codes: Array[int] = [0x17b7, 0x17ba, 0x17bb, 0x17bc]
	if Estimate.wages(state, force.id) > force.funds or Estimate.food(state, force.id) > force.food:
		codes.append(0x17bd)
	codes.append(0x17be)
	var speeches: Array[Dictionary] = []
	var random := RandomNumberGenerator.new()
	random.state = state.rng.state
	for id in codes:
		var context: Array[int] = [cities if id == 0x17be else 0]
		var source := vm.prepare_with_entities(messages, id, _atom.bind(people, title, force.id), _relation.bind(people),
			random.randi(), state.story_mode, context)
		if not source["resolved"]:
			push_error("New force opening message %04X: %s" % [id, source["error"]])
			return {"error": ERR_INVALID_DATA}
		speeches.append({"text": source["display_bytes"].hex_encode(), "portrait": speaker.portrait,
			"speaker": speaker_name.hex_encode(), "force": title.hex_encode(), "sound": 170})
	var ready := vm.prepare_with_entities(messages, 0x1768, _atom.bind([ruler], title, force.id), Callable(),
		random.randi(), state.story_mode)
	if not ready["resolved"]:
		return {"error": ERR_INVALID_DATA}
	return {"error": OK, "speeches": speeches, "ready": ready["display_bytes"].hex_encode(),
		"ready_sound": {"path": "res://imported/messages/sound_27.wav"}}


static func _atom(family: int, slot: int, field: int, people: Array, title: PackedByteArray, force_id: int) -> Variant:
	if family == 3:
		if field == 0x32:
			return force_id
		if field == 0x3f:
			return 8
		if field == 0xc7:
			return Text._person_name(title)
	if family != 0 or slot not in range(people.size()):
		return null
	var person: GameState.Person = people[slot]
	match field:
		0x47: return person.status
		0xda: return Text._person_name(Text._officer_name(person))
		0xf7: return int(person.female)
	return null


static func _relation(operation: int, first: int, second: int, people: Array) -> int:
	if first not in range(people.size()) or second not in range(people.size()):
		return 0
	var a: GameState.Person = people[first]
	var b: GameState.Person = people[second]
	match operation:
		3: return int(a.id == b.parent or b.id == a.parent)
		5: return int(a.kinship_group >= 0 and a.kinship_group == b.kinship_group)
		6: return int(SortieFeedback.senior_relative(a, b))
	return 0
