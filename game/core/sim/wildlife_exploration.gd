extends RefCounted
## Dangerous encounters found while exploring named regions.

const Community := preload("res://core/sim/community_exploration.gd")
const Rewards := preload("res://core/sim/exploration_rewards.gd")
const TIGER_PROVINCES := [0, 1, 2, 4, 9, 11, 12, 13]
const TIGER_CHOICES := ["a4b9bfd5", "a9dab5b4"] # 允諾、拒絕
const BEAST_CHOICES := ["bed4b0ab", "b06ba8ab"] # 戰鬥、逃走
const BEASTS := {
	73: ["a5d5aaea", [11, 24, 22, 30, 26]],
	178: ["a4bfaaea", [10, 23, 18, 26, 29]],
	128: ["bcc9aaea", [13, 24, 8, 29, 30]],
}


static func tiger_eligible(state: GameState, party: GameState.Army) -> bool:
	var place := CampaignLoader.exploration_site(state, party.exploration_site)
	var city: int = place.id if place is GameState.City else place.city
	var province: int = CampaignLoader.region_reference(state.scenario_id)["buildings"][city]["province"]
	var court: GameState.Force = state.forces[state.forces[party.owner].parent_force]
	return province in TIGER_PROVINCES and court.base_reputation < 260 and state.persons[party.officers[0]].health < 5


static func prepare(state: GameState, party: GameState.Army) -> int:
	if state.head_mode in [2, 9]:
		return GameState.ExplorationChoice.NONE
	var scout: GameState.Person = state.persons[party.officers[0]]
	if tiger_eligible(state, party) and state.rng.randi_range(0, 99) < scout.effective_strength / 20:
		return GameState.ExplorationChoice.TIGER
	if (BEASTS.has(party.exploration_site) and party.exploration_site not in state.completed_beast_sites and scout.health < 5
			and state.rng.randi_range(0, 99) < scout.effective_strength / 8):
		return GameState.ExplorationChoice.SACRED_BEAST
	return GameState.ExplorationChoice.NONE


static func proposal(state: GameState, party: GameState.Army) -> Dictionary:
	var tiger := party.exploration_choice == GameState.ExplorationChoice.TIGER
	var subject := _subject(party, tiger)
	var messages: Array[Dictionary] = [
		{"type": "dialog", "text": Community._line(state, party, 7968 if tiger else 7972, 0, subject), "still_id": 60, "sound_id": -1}]
	if tiger:
		messages.append(Community._speech(state, party, 7969, 0, subject))
	return {"type": "scripted_dialogue", "square": CampaignLoader.exploration_site(state, party.exploration_site).cell,
		"messages": messages, "question": Community._line(state, party, 8022 if tiger else 7973)}


static func chance(scout: GameState.Person, tiger: bool) -> int:
	if tiger:
		return maxi(20, scout.effective_strength)
	if scout.skill_levels[1] != 2 and scout.skill_levels[28] != 2:
		return 0
	return 10 if scout.effective_strength < 10 else scout.effective_strength / 5


static func resolve(state: GameState, party: GameState.Army, fought: bool) -> Dictionary:
	var tiger := party.exploration_choice == GameState.ExplorationChoice.TIGER
	if not tiger:
		if party.exploration_site in state.completed_beast_sites:
			return {"error": OK, "event": {}}
		state.completed_beast_sites.append(party.exploration_site)
	var subject := _subject(party, tiger)
	var scout: GameState.Person = state.persons[party.officers[0]]
	var court: GameState.Force = state.forces[state.forces[party.owner].parent_force]
	var messages: Array[Dictionary] = []
	if not fought:
		if tiger:
			messages.append(Community._speech(state, party, 7849))
			_add_reputation(state, party, court, messages, -2)
		else:
			messages.append({"type": "dialog", "text": Community._line(state, party, 7976, 0, subject), "sound_id": 9})
	elif state.rng.randi_range(0, 99) < chance(scout, tiger):
		messages.append({"type": "dialog", "text": Community._line(state, party, 7970 if tiger else 7974, 0, subject), "sound_id": 8})
		if tiger:
			messages.append(Community._speech(state, party, 7847))
		_add_reputation(state, party, court, messages, 1 if tiger else 2)
		var growth := Rewards.increase_ability(state, scout, Rewards.Ability.STRENGTH, 1 if tiger else 2)
		if growth["error"] != OK:
			return growth
		if growth.has("message"):
			messages.append(growth["message"])
		if not tiger:
			var learned := Rewards.teach_first(state, scout, BEASTS[party.exploration_site][1])
			if not learned.is_empty():
				messages.append(learned)
	else:
		messages.append({"type": "dialog", "text": Community._line(state, party, 7971 if tiger else 7975, 0, subject), "sound_id": 9})
		if tiger:
			_add_reputation(state, party, court, messages, -2)
		elif state.head_mode != 1:
			scout.lifespan = maxi(0, scout.lifespan - 1)
		messages.append(Rewards.incur_serious_injury(state, party, scout))
	return {"error": OK, "event": {"type": "scripted_dialogue", "square": CampaignLoader.exploration_site(state, party.exploration_site).cell,
		"messages": messages}}


static func _subject(party: GameState.Army, tiger: bool) -> PackedByteArray:
	return String("aaea" if tiger else BEASTS[party.exploration_site][0]).hex_decode()


static func _add_reputation(state: GameState, party: GameState.Army, court: GameState.Force,
		messages: Array[Dictionary], amount: int) -> void:
	Community._change_reputation(state, court, amount)
	messages.append({"type": "dialog", "text": Community._line(state, party, 7857 if amount > 0 else 7858),
		"sound_path": Community.ACCEPT_SOUND if amount > 0 else Community.DECLINE_SOUND})
