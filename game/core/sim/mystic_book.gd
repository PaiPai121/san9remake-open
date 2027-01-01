extends RefCounted
## Zuo Ci offers his book at Emei and later asks its current reader to return it.

const MessagePool = preload("res://core/data/message_pool.gd")
const Text := preload("res://core/rules/battle_feedback.gd")
const Community := preload("res://core/sim/community_exploration.gd")
const Rewards := preload("res://core/sim/exploration_rewards.gd")
const Treasures := preload("res://core/rules/treasures.gd")
const EMEI := 172
const ZUO_CI := 500
const BOOK := 76
const PRICE := 500
const REFUSAL_FEE := 100
const TACTICS := [26, 30, 29, 22]
const CHOICES := ["a4b9bfd5", "a9dab5b4"] # 允諾、拒絕


static func prepare(state: GameState, party: GameState.Army) -> int:
	if state.head_mode in [2, 9] or party.exploration_site != EMEI:
		return GameState.ExplorationChoice.NONE
	var mystic := _mystic(state)
	var book: GameState.Treasure = state.treasures.get(BOOK)
	if mystic == null or book == null:
		return GameState.ExplorationChoice.NONE
	var scout: GameState.Person = state.persons[party.officers[0]]
	if book.owner == mystic.id and state.forces[party.owner].funds > 1500 and not state.armies.values().any(
			func(other: GameState.Army) -> bool: return other.exploration_choice == GameState.ExplorationChoice.MYSTIC_BOOK_OFFER):
		if state.rng.randi_range(0, 99) < scout.effective_leadership / 3:
			return GameState.ExplorationChoice.MYSTIC_BOOK_OFFER
	if book.owner == scout.id and TACTICS.any(func(tactic: int) -> bool: return scout.skill_levels[tactic] != 2):
		if state.rng.randi_range(0, 99) < scout.effective_leadership / 6:
			return GameState.ExplorationChoice.MYSTIC_BOOK_RETURN
	return GameState.ExplorationChoice.NONE


static func proposal(state: GameState, party: GameState.Army) -> Dictionary:
	var offered := party.exploration_choice == GameState.ExplorationChoice.MYSTIC_BOOK_OFFER
	var event := _dialogue(state, party, [7892, 7893, 8008] if offered else [7898, 7899, 8009], PRICE)
	if event["error"] == OK:
		var question: Dictionary = event["messages"].pop_back()
		event["question"] = question["text"]
	return event


static func resolve(state: GameState, party: GameState.Army, accepted: bool) -> Dictionary:
	var offered := party.exploration_choice == GameState.ExplorationChoice.MYSTIC_BOOK_OFFER
	var scout: GameState.Person = state.persons[party.officers[0]]
	var mystic := _mystic(state)
	var book: GameState.Treasure = state.treasures.get(BOOK)
	if mystic == null or book == null or book.owner != (mystic.id if offered else scout.id):
		return {"error": OK, "event": {}}
	var ids: Array
	if offered:
		ids = [7894, 7895] if accepted else [7896, 7897]
	else:
		ids = [7900, 7901] if accepted else [7902]
	var cost := PRICE if accepted else REFUSAL_FEE
	var event := _dialogue(state, party, ids, cost)
	if event["error"] != OK:
		return event
	if offered:
		var court: GameState.Force = state.forces[state.forces[party.owner].parent_force]
		court.funds = maxi(0, court.funds - cost)
		if accepted:
			Treasures.give(state, book, scout.id)
	elif accepted:
		Treasures.give(state, book, mystic.id)
	else:
		var learned := Rewards.teach_first(state, scout, TACTICS)
		if not learned.is_empty():
			event["messages"].append(learned)
	return {"error": OK, "event": event}


static func _mystic(state: GameState) -> GameState.Person:
	for person: GameState.Person in state.persons.values():
		if person.character_key == ZUO_CI and person.status == 9:
			return person
	return null


static func _dialogue(state: GameState, party: GameState.Army, ids: Array, amount: int) -> Dictionary:
	var error := MessagePool.ensure_loaded()
	if error != OK:
		return {"error": error}
	var scout: GameState.Person = state.persons[party.officers[0]]
	var name := Text._person_name(Text._officer_name(scout))
	var site := CampaignLoader.exploration_site(state, party.exploration_site)
	var source_atom := func(family: int, slot: int, field: int) -> Variant:
		if family == 0 and slot == 0 and field == 0xda:
			return name
		if family == 4 and slot == 0 and field == 0x9e:
			return Text._name("name_inline_prefix", site.name_code)
		return null
	var vm := San9MessageVM.new()
	var messages: Array[Dictionary] = []
	for id: int in ids:
		var line := vm.prepare_with_entities(MessagePool.source, id, source_atom, Callable(), state.rng.state, state.story_mode, [amount])
		if not line["resolved"]:
			return {"error": ERR_INVALID_DATA, "reason": line["error"]}
		var body: PackedByteArray = line["display_bytes"]
		match id:
			7893, 7894, 7896, 7899, 7900, 7902: messages.append(Community.resident_speech(state, body, ZUO_CI))
			7895: messages.append({"type": "dialog", "text": body, "sound_path": Community.ACCEPT_SOUND})
			7897, 7901: messages.append({"type": "dialog", "text": body, "sound_path": Community.DECLINE_SOUND})
			_: messages.append({"type": "dialog", "text": body, "sound_path": ""})
	return {"error": OK, "type": "scripted_dialogue", "square": site.cell, "messages": messages}
