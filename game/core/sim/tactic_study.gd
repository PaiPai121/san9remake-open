extends RefCounted
## Local quarterly instruction for officers already serving in a course city.

const MessagePool = preload("res://core/data/message_pool.gd")
const Courses := "res://imported/development/tactic_study.json"
const Definitions := preload("res://core/data/army_definitions.gd")
const Travel := preload("res://core/commands/personnel_return.gd")
const Tactics := preload("res://core/rules/tactic_availability.gd")
const Text := preload("res://core/rules/battle_feedback.gd")
const Sortie := preload("res://core/rules/sortie_feedback.gd")

static var _source: Dictionary


static func settle(state: GameState, choices: Dictionary) -> Dictionary:
	if _source.is_empty():
		_source = JSON.parse_string(FileAccess.get_file_as_string(Courses))
	var events: Array[Dictionary] = []
	for course: Array in _source["courses"]:
		var city: GameState.City = state.cities.get(int(course[0]))
		var tactic := int(course[1])
		if city == null or not _player_city(state, city) or _study_underway(state, city.id):
			continue
		var group := int(Definitions.tactic_learning_requirements()[tactic][0])
		var threshold := Definitions.learning_threshold(state, tactic)
		var people: Array[int] = []
		for id: int in city.officers:
			var officer: GameState.Person = state.persons[id]
			if officer.skill_levels[tactic] != 2 and officer.proficiency[group] >= threshold / 2:
				people.append(id)
		if people.is_empty():
			continue
		if not choices.has(city.id):
			return {"error": ERR_BUSY, "choice": "tactic_study", "city": city.id, "tactic": tactic,
				"candidates": people, "campaign": state, "events": events}
		var selected: int = choices[city.id]
		if selected < 0:
			continue
		if selected not in people:
			return {"error": ERR_INVALID_PARAMETER}
		var officer: GameState.Person = state.persons[selected]
		var party := Travel.dispatch(state, city.id, officer, 37, city.cell * 5 + Vector2i(2, 2), 91)
		if party == null:
			return {"error": ERR_UNAVAILABLE, "reason": "The officer needs a personnel slot for quarterly instruction"}
		party.study_tactic = tactic
		var departure := _speech(state, city, officer, tactic, false)
		if departure.is_empty():
			return {"error": ERR_INVALID_DATA, "reason": "The original study departure message cannot be rendered"}
		events.append(departure)
	# The old class blocks enrollment for this quarter until it graduates.
	for party: GameState.Army in state.armies.values():
		if party.study_tactic < 0 or party.personnel_days > 1:
			continue
		var city: GameState.City = state.cities.get(party.personnel_site)
		var officer: GameState.Person = state.persons[party.officers[0]]
		if city != null and _player_city(state, city) and party.owner == city.owner:
			if Tactics.learn(state, officer, party.study_tactic):
				var completion := _speech(state, city, officer, party.study_tactic, true)
				if completion.is_empty():
					return {"error": ERR_INVALID_DATA, "reason": "The original study completion message cannot be rendered"}
				events.append(completion)
		party.study_tactic = -1
		party.personnel_days = 0
	return {"error": OK, "events": events}


static func _player_city(state: GameState, city: GameState.City) -> bool:
	var court: GameState.Force = state.forces.get(city.owner)
	return (court != null and court.id == court.parent_force
		and (court.id == state.player_force or (court.relation_flags & 1) != 0)
		and city.military_status != 0 and city.durability > 0)


static func _study_underway(state: GameState, city: int) -> bool:
	for party: GameState.Army in state.armies.values():
		if party.study_tactic >= 0 and party.personnel_site == city:
			return true
	return false


static func question(state: GameState, city: GameState.City, tactic: int) -> PackedByteArray:
	var ruler: GameState.Person = state.persons[state.forces[city.owner].ruler]
	var rules := Definitions.new(state.scenario_id)
	var name := String(rules.tactic_names[tactic]).hex_decode()
	var category := String(_source["category_names"][int(rules.tactic_groups[tactic])]).hex_decode()
	var atoms := {0x01da: Text._person_name(Text._officer_name(ruler)),
		0x3da7: Text._name("name_inline_prefix", city.name_code), 0x4736: category, 0x4761: Text._trim(name)}
	return Text._render_bytes(Text._source_text(6227), atoms, [])


static func cancel_question(city: GameState.City) -> PackedByteArray:
	return Text._render_bytes(Text._source_text(6229), {0x3d9e: Text._name("name_inline_prefix", city.name_code)}, [])


static func _speech(state: GameState, city: GameState.City, officer: GameState.Person, tactic: int, complete: bool) -> Dictionary:
	var ruler: GameState.Person = state.persons[state.forces[city.owner].ruler]
	var tactic_name := Text._trim(String(Definitions.new(state.scenario_id).tactic_names[tactic]).hex_decode())
	if MessagePool.ensure_loaded() != OK:
		return {}
	var atom := func(family: int, slot: int, field: int) -> Variant:
		if family == 7 and field == 0x61:
			return tactic_name
		if family != 0:
			return null
		var person := officer if slot == 0 else ruler
		match field:
			0x47: return person.status
			0xf7: return int(person.female)
		return null
	var relation := func(operation: int, first: int, second: int) -> int:
		var a := officer if first == 0 else ruler
		var b := officer if second == 0 else ruler
		match operation:
			3: return int(a.id == b.parent or b.id == a.parent)
			5: return int(a.kinship_group >= 0 and a.kinship_group == b.kinship_group)
			6: return int(Sortie.senior_relative(a, b))
		return 0
	var message := San9MessageVM.new().prepare_with_entities(MessagePool.source, 6236 if complete else 6230, atom, relation, state.rng.randi(), state.story_mode)
	if not message["resolved"]:
		push_error("Original study message: %s" % message["error"])
		return {}
	return {"type": "tactic_study", "officer": officer.id, "force": city.owner, "square": city.cell,
		"completed": complete, "messages": [{"type": "officer_dialogue", "speaker": officer.id, "force": city.owner,
			"text": message["display_bytes"], "sound_id": 5 if complete else 17}]}
