extends RefCounted
## Exploration visits to people who receive or teach the scout.

const MessagePool = preload("res://core/data/message_pool.gd")
const Text = preload("res://core/rules/battle_feedback.gd")
const Treasures = preload("res://core/rules/treasures.gd")
const VM = preload("res://scripts/original/message_vm.gd")
const Community = preload("res://core/sim/community_exploration.gd")
const Rewards = preload("res://core/sim/exploration_rewards.gd")
const CaiYan = preload("res://core/sim/cai_yan_return.gd")
const MedicalExploration = preload("res://core/sim/medical_exploration.gd")
const XIANGYANG := 29
const GUIYANG := 34
const DUNQIU := 65
const DIVINER := 498
const NORTH_STAR := 666
const SOUTH_STAR := 667
const LONGEVITY_COST := 500
const HOSTS := {XIANGYANG: 501, DUNQIU: DIVINER, 124: 496, 125: 497}
const MEDICAL_BOOKS := {124: 73, 125: 74}
const RECOMMENDED := [45, 114, 39, 298, 353, 250, 243]
const TACTIC_HOSTS := {11: 566, 15: CaiYan.CAI_YAN, 23: 567, 26: 568}
const HOST_TACTICS := {11: [12, 11, 24, 22], 15: [23, 10, 24, 17], 23: [13, 27, 24, 21], 26: [15, 19, 24, 28]}


static func settle(state: GameState, party: GameState.Army) -> Dictionary:
	var visit := _ordinary_visit(state, party) if party.exploration_site == DUNQIU else {}
	if visit.is_empty():
		visit = MedicalExploration.heal(state, party)
	if visit.is_empty() and party.exploration_site != DUNQIU:
		visit = _ordinary_visit(state, party)
	if visit.is_empty():
		visit = _teach_tactic(state, party)
	return visit


static func _ordinary_visit(state: GameState, party: GameState.Army) -> Dictionary:
	var place := party.exploration_site
	if place not in HOSTS or state.head_mode in [2, 9]:
		return {}
	var court: GameState.Force = state.forces[state.forces[party.owner].parent_force]
	if court.id != state.player_force and (court.relation_flags & 1) == 0:
		return {}
	var actor: GameState.Person = state.persons[party.officers[0]]
	var diviner := place == DUNQIU
	if diviner and (court.diviner_visited or court.reputation <= 50):
		return {}
	if state.rng.randi_range(0, 99) >= actor.effective_politics / (3 if diviner else 6) or (not diviner and court.base_reputation <= 75):
		return {}
	var host := _specialist(state, HOSTS[place])
	if host == null:
		return {}
	var book: GameState.Treasure = state.treasures.get(MEDICAL_BOOKS.get(place, -1))
	if MEDICAL_BOOKS.has(place) and (book == null or book.owner != host.id):
		return {}
	var site := CampaignLoader.exploration_site(state, place)
	var lines := _messages(state, court, actor, host, site, book)
	if lines.is_empty():
		return {"error": ERR_INVALID_DATA, "reason": "Original specialist visit text could not be resolved"}
	if diviner:
		court.diviner_visited = true
	elif place == XIANGYANG:
		for person: GameState.Person in state.persons.values():
			if person.character_key in RECOMMENDED and person.force_affinity[court.id] <= 80:
				person.force_affinity[court.id] += 3
	else:
		Treasures.give(state, book, actor.id)
	return {"type": "specialist_visit", "force": court.id, "square": site.cell, "messages": lines}


static func tactic_host(state: GameState, party: GameState.Army) -> GameState.Person:
	var place := party.exploration_site
	if place not in TACTIC_HOSTS or state.head_mode in [2, 9]:
		return null
	var court: GameState.Force = state.forces[state.forces[party.owner].parent_force]
	if court.base_reputation <= 50 or court.reputation >= 1000:
		return null
	var key: int = TACTIC_HOSTS[place]
	if key in [567, 568] and (not state.qiao_marriage_completed or state.persons[court.ruler].character_key not in [63, 64]
			or CampaignLoader.scenario_start_date(state.scenario_id).x < 200):
		return null
	if key == CaiYan.CAI_YAN and not court.cai_yan_returned and CampaignLoader.scenario_start_date(state.scenario_id).x < 208:
		return null
	for person: GameState.Person in state.persons.values():
		if person.character_key == key and person.status != 8:
			return person
	return null


static func _teach_tactic(state: GameState, party: GameState.Army) -> Dictionary:
	var host := tactic_host(state, party)
	if host == null:
		return {}
	var actor: GameState.Person = state.persons[party.officers[0]]
	var pool: Array = HOST_TACTICS[party.exploration_site]
	if not pool.any(func(tactic: int) -> bool: return actor.skill_levels[tactic] != 2) or state.rng.randi_range(0, 99) >= actor.effective_politics / 8:
		return {}
	var site := CampaignLoader.exploration_site(state, party.exploration_site)
	var messages := _visit_dialogue(state, actor, host, site, true)
	if messages.is_empty():
		return {"error": ERR_INVALID_DATA, "reason": "Original tactic visit text could not be resolved"}
	messages.append(Rewards.teach_first(state, actor, pool))
	return {"type": "specialist_visit", "force": state.forces[party.owner].parent_force, "square": site.cell, "messages": messages}


static func _visit_dialogue(state: GameState, actor: GameState.Person, host: GameState.Person, site: RefCounted, teaches: bool) -> Array[Dictionary]:
	if MessagePool.ensure_loaded() != OK:
		return []
	var vm := VM.new()
	var people := [host, actor]
	var courtesy: PackedByteArray = CampaignLoader.officer_courtesy_names(state.scenario_id).get(actor.id, PackedByteArray())
	var source_atom := _atom.bind(people, site, courtesy)
	var messages: Array[Dictionary] = []
	var ids := [7859, 7860, 7864, 7865]
	if teaches:
		ids.append(7872)
	elif host.character_key == DIVINER:
		ids.append(7870)
	for id in ids:
		var line := vm.prepare_with_entities(MessagePool.source, id, source_atom, Callable(), state.rng.randi(),
			state.story_mode, [], {2: state.chained_plot_stage == GameState.ChainedPlotStage.CLOSED, 12: state.qiao_marriage_completed})
		if not line["resolved"]:
			push_error("Original specialist message %d: %s" % [id, line["error"]])
			return []
		var body: PackedByteArray = line["display_bytes"]
		if id in [7860, 7865, 7870, 7872]:
			messages.append({"type": "officer_dialogue", "text": body, "speaker": host.id, "force": -1,
				"sound_id": 8 if id == 7870 else 170})
		else:
			var narration := {"type": "dialog", "text": body, "sound_path": ""}
			if id == 7859:
				narration["still_id"] = 57
			messages.append(narration)
	return messages


static func _messages(state: GameState, court: GameState.Force, actor: GameState.Person, host: GameState.Person, site: RefCounted, book: GameState.Treasure) -> Array[Dictionary]:
	var messages := _visit_dialogue(state, actor, host, site, false)
	if messages.is_empty() or host.character_key == DIVINER:
		return messages
	if book == null:
		var name := {0x1fc7: Text._name("name_inline_prefix", state.force_name_bytes(court.id))}
		messages.append({"type": "dialog", "text": Text._render_bytes(Text._colored_source_text(7869), name, []), "sound_path": "res://imported/development/sound_5.wav"})
	else:
		var atoms := {0x01da: Text._person_name(Text._officer_name(actor)), 0x79: Text._trim(book.name_code)}
		messages.append({"type": "officer_dialogue", "text": Text._officer_line(7871, {}), "speaker": host.id, "force": -1})
		messages.append({"type": "dialog", "text": Text._render_bytes(Text._colored_source_text(7178), atoms, []), "sound_path": "res://imported/development/sound_5.wav"})
	return messages


static func _specialist(state: GameState, key: int) -> GameState.Person:
	for person: GameState.Person in state.persons.values():
		if person.character_key == key and person.status == 9:
			return person
	return null


static func longevity_eligible(state: GameState, party: GameState.Army) -> bool:
	if party.exploration_site != GUIYANG or state.head_mode in [1, 2, 9]:
		return false
	var district: GameState.Force = state.forces[party.owner]
	var court: GameState.Force = state.forces[district.parent_force]
	return court.diviner_visited and district.funds > 2500 and _specialist(state, DIVINER) != null


static func prepare_longevity(state: GameState, party: GameState.Army) -> bool:
	return longevity_eligible(state, party) and state.rng.randi_range(0, 99) < state.persons[party.officers[0]].effective_intelligence / 3


static func longevity_proposal(state: GameState, party: GameState.Army) -> Dictionary:
	var result := _longevity_dialogue(state, party, [7878, 7879, 7880, 7881])
	if result["error"] == OK:
		var question: Dictionary = result["messages"].pop_back()
		result["question"] = question["text"]
	return result


static func resolve_longevity(state: GameState, party: GameState.Army, accepted: bool) -> Dictionary:
	var event := _longevity_dialogue(state, party, [7882, 7883, 7175] if accepted else [7884, 7885])
	if event["error"] != OK:
		return event
	if accepted:
		var court: GameState.Force = state.forces[state.forces[party.owner].parent_force]
		var officer: GameState.Person = state.persons[party.officers[0]]
		court.funds = maxi(0, court.funds - LONGEVITY_COST)
		officer.lifespan = 7
	return {"error": OK, "event": event}


static func _longevity_dialogue(state: GameState, party: GameState.Army, ids: Array) -> Dictionary:
	var error := MessagePool.ensure_loaded()
	if error != OK:
		return {"error": error}
	var scout: GameState.Person = state.persons[party.officers[0]]
	var name := Text._person_name(Text._officer_name(scout))
	var person_name := func(family: int, slot: int, field: int) -> Variant:
		return name if family == 0 and slot in [0, 1] and field == 0xda else null
	var vm := VM.new()
	var messages: Array[Dictionary] = []
	for id: int in ids:
		var line := vm.prepare_with_entities(MessagePool.source, id, person_name, Callable(), state.rng.state, state.story_mode, [LONGEVITY_COST])
		if not line["resolved"]:
			return {"error": ERR_INVALID_DATA, "reason": line["error"]}
		var text: PackedByteArray = line["display_bytes"]
		match id:
			7879, 7883, 7884: messages.append(Community.resident_speech(state, text, NORTH_STAR))
			7880, 7882: messages.append(Community.resident_speech(state, text, SOUTH_STAR))
			7878: messages.append({"type": "dialog", "text": text, "still_id": 62, "sound_id": -1})
			7175: messages.append({"type": "dialog", "text": text, "sound_path": Community.ACCEPT_SOUND})
			7885: messages.append({"type": "dialog", "text": text, "sound_path": Community.DECLINE_SOUND})
			_: messages.append({"type": "dialog", "text": text, "sound_path": ""})
	return {"error": OK, "type": "scripted_dialogue", "square": CampaignLoader.exploration_site(state, party.exploration_site).cell,
		"messages": messages}


static func _atom(family: int, slot: int, field: int, people: Array, site: RefCounted, courtesy: PackedByteArray) -> Variant:
	if family == 4 and slot == 0 and field == 0x9e:
		return Text._name("name_inline_prefix", site.name_code)
	if family != 0 or slot not in [0, 1]:
		return null
	var person: GameState.Person = people[slot]
	match field:
		0x39: return person.character_key
		0x91: return person.disposition
		0xda: return Text._person_name(Text._officer_name(person))
		0xdd: return Text._name("name_inline_prefix", courtesy)
		0xf7: return int(person.female)
	return null
