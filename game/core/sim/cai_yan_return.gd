extends RefCounted
## A northern exploration encounter that can unlock Cai Yan's later visits.

const MessagePool = preload("res://core/data/message_pool.gd")
const Text := preload("res://core/rules/battle_feedback.gd")
const Community := preload("res://core/sim/community_exploration.gd")
const Rewards := preload("res://core/sim/exploration_rewards.gd")
const NORTHERN_FRONTIER := 96
const CAI_YAN := 569
const RANSOM := 1000
const TACTICS := [10, 25, 22, 29]


static func eligible(state: GameState, party: GameState.Army) -> bool:
	if state.cai_yan_concluded or state.head_mode in [2, 9] or party.exploration_site != NORTHERN_FRONTIER or state.year not in range(195, 208):
		return false
	var district: GameState.Force = state.forces[party.owner]
	var court: GameState.Force = state.forces[district.parent_force]
	if district.funds <= 3000 or court.reputation <= 300 or court.base_reputation >= 1000:
		return false
	var scout: GameState.Person = state.persons[party.officers[0]]
	if scout.intelligence >= 115 or scout.politics >= 115:
		return false
	return state.persons.values().any(func(person: GameState.Person) -> bool:
		return person.character_key == CAI_YAN and person.status != 8)


static func prepare(state: GameState, party: GameState.Army) -> bool:
	return eligible(state, party) and state.rng.randi_range(0, 99) < state.persons[party.officers[0]].effective_politics / 3


static func proposal(state: GameState, party: GameState.Army) -> Dictionary:
	var event := _dialogue(state, party, [7917, 7918])
	if event["error"] == OK:
		var question: Dictionary = event["messages"].pop_back()
		event["question"] = question["text"]
	return event


static func resolve(state: GameState, party: GameState.Army, accepted: bool) -> Dictionary:
	var scout: GameState.Person = state.persons[party.officers[0]]
	var event := _dialogue(state, party, [7919, 7920] if accepted else [7921])
	if event["error"] != OK:
		return event
	if accepted:
		var court: GameState.Force = state.forces[state.forces[party.owner].parent_force]
		var messages: Array[Dictionary] = event["messages"]
		messages.append({"type": "dialog", "text": Community._line(state, party, 7857), "sound_path": Community.ACCEPT_SOUND})
		var growth := Rewards.increase_ability(state, scout, Rewards.Ability.INTELLIGENCE, 2)
		if growth["error"] != OK:
			return growth
		if growth.has("message"):
			messages.append(growth["message"])
		var reward := Rewards.teach_first(state, scout, TACTICS)
		if reward.is_empty():
			growth = Rewards.increase_ability(state, scout, Rewards.Ability.POLITICS, 2)
			if growth["error"] != OK:
				return growth
			reward = growth.get("message", {})
		if not reward.is_empty():
			messages.append(reward)
		court.cai_yan_returned = true
		Community._change_reputation(state, court, 2)
	state.cai_yan_concluded = true
	return {"error": OK, "event": event}


static func _dialogue(state: GameState, party: GameState.Army, ids: Array) -> Dictionary:
	var error := MessagePool.ensure_loaded()
	if error != OK:
		return {"error": error}
	var scout: GameState.Person = state.persons[party.officers[0]]
	var name := Text._person_name(Text._officer_name(scout))
	var source_atom := func(family: int, slot: int, field: int) -> Variant:
		return name if family == 0 and slot == 0 and field == 0xda else null
	var vm := San9MessageVM.new()
	var messages: Array[Dictionary] = []
	for id: int in ids:
		var line := vm.prepare_with_entities(MessagePool.source, id, source_atom, Callable(), state.rng.state, state.story_mode, [RANSOM])
		if not line["resolved"]:
			return {"error": ERR_INVALID_DATA, "reason": line["error"]}
		var body: PackedByteArray = line["display_bytes"]
		match id:
			7919: messages.append({"type": "dialog", "text": body, "sound_id": 8})
			7920: messages.append(Community.resident_speech(state, body, CAI_YAN))
			7921: messages.append({"type": "dialog", "text": body, "sound_id": 9})
			_: messages.append({"type": "dialog", "text": body, "sound_path": ""})
	return {"error": OK, "type": "scripted_dialogue",
		"square": CampaignLoader.exploration_site(state, party.exploration_site).cell, "messages": messages}
