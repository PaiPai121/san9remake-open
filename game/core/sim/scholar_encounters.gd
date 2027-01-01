extends RefCounted
## Recurring encounters and one-time audiences with wandering scholars.

const MessagePool = preload("res://core/data/message_pool.gd")
const Text := preload("res://core/rules/battle_feedback.gd")
const Community := preload("res://core/sim/community_exploration.gd")
const Rewards := preload("res://core/sim/exploration_rewards.gd")
const Treasures := preload("res://core/rules/treasures.gd")
const NI_HENG := 296
const ZUO_CI := 500
const AUDIENCE_HOSTS := {13: NI_HENG, 23: 496, 29: 497, 40: ZUO_CI}
const AUDIENCE_TACTICS := {13: [27, 24, 19, 22], 23: [23, 14, 26, 30], 29: [21, 22, 29, 25], 40: [20, 23, 26, 30]}
const DEMAND_CHOICES := ["a4b9bfd5", "b1d9b1fe"] # 允諾、斬殺
const INSULT_CHOICES := ["b54cb5f8", "b342b1d9"] # 無視、處斬
const AUDIENCE_CHOICES := ["ae65b35c", "b342b1d9"] # 容許、處斬


static func prepare_demand(state: GameState, party: GameState.Army) -> bool:
	if state.head_mode in [2, 9]:
		return false
	var scout: GameState.Person = state.persons[party.officers[0]]
	var district: GameState.Force = state.forces[party.owner]
	var court: GameState.Force = state.forces[district.parent_force]
	if court.base_reputation >= 300 or scout.health >= 5 or district.funds <= 3000:
		return false
	var ni_heng := _scholar(state, NI_HENG)
	var zuo_ci := _scholar(state, ZUO_CI)
	if (ni_heng == null and zuo_ci == null) or state.rng.randi_range(0, 99) >= scout.effective_intelligence / 20:
		return false
	party.exploration_roll = (state.rng.randi_range(0, 1) if ni_heng != null and zuo_ci != null else int(ni_heng == null))
	return true


static func prepare_insult(state: GameState, party: GameState.Army) -> bool:
	var court := Community._local_court(state, party)
	var scout: GameState.Person = state.persons[party.officers[0]]
	return (court != null and court.base_reputation < 200 and scout.health < 5 and _scholar(state, NI_HENG) != null
		and state.rng.randi_range(0, 99) < scout.effective_intelligence / 30)


static func prepare_audience(state: GameState, party: GameState.Army) -> bool:
	var site := party.exploration_site
	if state.head_mode in [2, 9] or site not in AUDIENCE_HOSTS:
		return false
	var court: GameState.Force = state.forces[state.forces[party.owner].parent_force]
	var scout: GameState.Person = state.persons[party.officers[0]]
	return (court.base_reputation > 70 and scout.health < 5 and site not in court.scholar_audiences
		and _scholar(state, AUDIENCE_HOSTS[site]) != null and state.rng.randi_range(0, 99) < scout.effective_politics / 6
		and not state.armies.values().any(func(other: GameState.Army) -> bool:
			return (other.exploration_choice == GameState.ExplorationChoice.SCHOLAR_AUDIENCE
				and other.exploration_site == site and state.forces[other.owner].parent_force == court.id)))


static func proposal(state: GameState, party: GameState.Army) -> Dictionary:
	var ids: Array
	match party.exploration_choice:
		GameState.ExplorationChoice.SCHOLAR_AUDIENCE: ids = [7886, 7887, 7888]
		GameState.ExplorationChoice.SCHOLAR_DEMAND: ids = [7907, 7908, 8011]
		_: ids = [7903, 7904, 8010]
	var event := _dialogue(state, party, ids)
	if event["error"] == OK:
		var question: Dictionary = event["messages"].pop_back()
		event["question"] = question["text"]
	return event


static func resolve(state: GameState, party: GameState.Army, peaceful: bool) -> Dictionary:
	var demand := party.exploration_choice == GameState.ExplorationChoice.SCHOLAR_DEMAND
	var audience := party.exploration_choice == GameState.ExplorationChoice.SCHOLAR_AUDIENCE
	var court: GameState.Force = state.forces[state.forces[party.owner].parent_force]
	var scout: GameState.Person = state.persons[party.officers[0]]
	var host := _scholar(state, _host_key(party))
	if host == null:
		return {"error": OK, "event": {}}
	var ids: Array
	if audience:
		ids = [7889] if peaceful else [7890, 7891]
	elif demand:
		ids = [7911] if peaceful else [7914]
	else:
		ids = [7905] if peaceful else [7906]
	var event := _dialogue(state, party, ids)
	if event["error"] != OK:
		return event
	var messages: Array[Dictionary] = event["messages"]
	if not peaceful:
		messages.append(Rewards.incur_serious_injury(state, party, scout))
		Community._change_reputation(state, court, -2)
		messages.append({"type": "dialog", "text": Community._line(state, party, 7858), "sound_path": Community.DECLINE_SOUND})
		if audience:
			scout.lifespan = 1
			var estate := host.location if CampaignLoader.exploration_site(state, host.location) != null else party.exploration_site
			for item: GameState.Treasure in Treasures.held_by(state, host.id):
				Treasures.leave_at(state, item, estate)
			host.status = 8
	elif audience:
		Community._change_reputation(state, court, 3)
		messages.append({"type": "dialog", "text": Community._line(state, party, 7857), "sound_path": Community.ACCEPT_SOUND})
		var reward := Rewards.teach_first(state, scout, AUDIENCE_TACTICS[party.exploration_site])
		if not reward.is_empty():
			messages.append(reward)
	elif demand or scout.intelligence >= 115:
		if demand:
			court.funds = maxi(0, court.funds - _demanded_payment(scout))
		Community._change_reputation(state, court, 2)
		messages.append({"type": "dialog", "text": Community._line(state, party, 7857), "sound_path": Community.ACCEPT_SOUND})
	else:
		var growth := Rewards.increase_ability(state, scout, Rewards.Ability.INTELLIGENCE, 2)
		if growth["error"] != OK:
			return growth
		if growth.has("message"):
			messages.append(growth["message"])
	if audience:
		court.scholar_audiences.append(party.exploration_site)
	return {"error": OK, "event": event}


static func _scholar(state: GameState, key: int) -> GameState.Person:
	for person: GameState.Person in state.persons.values():
		if person.character_key == key and person.status != 8:
			return person
	return null


static func _demanded_payment(scout: GameState.Person) -> int:
	return 100 * (2 - scout.effective_politics / 100)


static func _host_key(party: GameState.Army) -> int:
	if party.exploration_choice == GameState.ExplorationChoice.SCHOLAR_AUDIENCE:
		return AUDIENCE_HOSTS[party.exploration_site]
	return ZUO_CI if party.exploration_choice == GameState.ExplorationChoice.SCHOLAR_DEMAND and party.exploration_roll == 1 else NI_HENG


static func _dialogue(state: GameState, party: GameState.Army, ids: Array) -> Dictionary:
	var demand := party.exploration_choice == GameState.ExplorationChoice.SCHOLAR_DEMAND
	var key := _host_key(party)
	var host := _scholar(state, key)
	if host == null:
		return {"error": ERR_UNAVAILABLE, "reason": "The wandering scholar is unavailable"}
	var error := MessagePool.ensure_loaded()
	if error != OK:
		return {"error": error}
	var scout: GameState.Person = state.persons[party.officers[0]]
	var court: GameState.Force = state.forces[state.forces[party.owner].parent_force]
	var site := CampaignLoader.exploration_site(state, party.exploration_site)
	var people := [host, scout] if demand else [scout, host]
	var source_atom := func(family: int, slot: int, field: int) -> Variant:
		if family == 0 and slot in [0, 1]:
			var person: GameState.Person = people[slot]
			if field == 0xda:
				return Text._person_name(Text._officer_name(person))
			if field == 0x39:
				return person.character_key
		if family == 3 and slot == 0:
			if field == 0x32:
				return court.rank
			if field == 0xc7:
				return Text._name("name_inline_prefix", state.force_name_bytes(court.id))
		if family == 4 and slot == 0 and field == 0x9e:
			return Text._name("name_inline_prefix", site.name_code)
		return null
	var vm := San9MessageVM.new()
	var messages: Array[Dictionary] = []
	for id: int in ids:
		if party.exploration_choice == GameState.ExplorationChoice.SCHOLAR_AUDIENCE:
			people.assign([host, scout] if id != 7886 and id != 7891 else [scout, host])
		var line := vm.prepare_with_entities(MessagePool.source, id, source_atom, Callable(), state.rng.state ^ id, state.story_mode, [_demanded_payment(scout)])
		if not line["resolved"]:
			return {"error": ERR_INVALID_DATA, "reason": line["error"]}
		var body: PackedByteArray = line["display_bytes"]
		if id == 7891:
			messages.append({"type": "officer_dialogue", "text": body, "speaker": scout.id, "force": -1, "sound_id": 170})
		elif id in [7887, 7889, 7890, 7904, 7905, 7906, 7908, 7911, 7914]:
			messages.append(Community.resident_speech(state, body, key))
		else:
			messages.append({"type": "dialog", "text": body, "sound_path": ""})
	return {"error": OK, "type": "scripted_dialogue", "square": site.cell, "messages": messages}
