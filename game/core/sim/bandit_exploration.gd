extends RefCounted
## Bandit suppression, rescuing a traveller, and arbitrating a bandit dispute.

const MessagePool = preload("res://core/data/message_pool.gd")
const Community := preload("res://core/sim/community_exploration.gd")
const Rewards := preload("res://core/sim/exploration_rewards.gd")
const Feedback := preload("res://core/rules/battle_feedback.gd")
const GrainMarket := preload("res://core/rules/grain_market.gd")
const PROVINCE_CATEGORIES := [0, 1, 0, 2, 1, 2, 1, 3, 3, 0, 4, 4, 1, 2, 3]
const BANDIT_NAMES := ["b0a8b8e9", "a473b8e9", "aefcb8e9", "b573b8e9", "a6bfb8e9"]
const SUPPRESSION_CHOICES := ["b051a5ef", "", "a9dab5b4"]
const RESCUE_CHOICES := ["b051a5ef", "b54cb5f8"]
const ARBITRATION_CHOICES := ["aa5aa44fa5f2b5f4", "a94da5ada5f2b5f4", "b54cb5f8"]
const DISPUTES := {70: [0, 3], 115: [0, 4], 90: [1, 36], 122: [4, 62]}
const BANDIT_SPEAKER := 668
enum Reply { FIGHT, CONCILIATE, DECLINE }


static func prepare(state: GameState, party: GameState.Army) -> int:
	var court := Community._local_court(state, party)
	var scout: GameState.Person = state.persons[party.officers[0]]
	if court == null or scout.health >= 5:
		return GameState.ExplorationChoice.NONE
	var district: GameState.Force = state.forces[party.owner]
	if (court.base_reputation < 260 and district.funds > 2000
			and state.rng.randi_range(0, 99) < scout.effective_leadership / 25):
		return GameState.ExplorationChoice.SUPPRESS_BANDITS
	if district.funds >= GrainMarket.RESOURCE_LIMIT:
		return GameState.ExplorationChoice.NONE
	if state.rng.randi_range(0, 99) < scout.effective_leadership / 34:
		return GameState.ExplorationChoice.RESCUE_TRAVELLER
	if (court.base_reputation < 260 and DISPUTES.has(party.exploration_site) and _district_soldiers(state, district.id) != 60000
			and state.rng.randi_range(0, 99) < scout.effective_strength / 4):
		return GameState.ExplorationChoice.ARBITRATE_BANDITS
	return GameState.ExplorationChoice.NONE


static func pacification_cost(scout: GameState.Person) -> int:
	return 6 * maxi(0, 120 - scout.politics)


static func proposal(state: GameState, party: GameState.Army) -> Dictionary:
	var category := _category(state, party)
	var subject := String(BANDIT_NAMES[category]).hex_decode()
	var notice := 7851
	var question := 8019
	var captions := SUPPRESSION_CHOICES.duplicate()
	var speaker := 671
	var request := 7852
	match party.exploration_choice:
		GameState.ExplorationChoice.RESCUE_TRAVELLER:
			notice = 7955
			question = 8020
			captions = RESCUE_CHOICES
		GameState.ExplorationChoice.ARBITRATE_BANDITS:
			notice = 7957
			question = 8021
			captions = ARBITRATION_CHOICES
			speaker = BANDIT_SPEAKER
			request = 7958
		_:
			var price := pacification_cost(state.persons[party.officers[0]])
			captions[1] = "a548aaf7bffa" + str(price).to_ascii_buffer().hex_encode() + "c368ac58"
	var choices: Array[PackedByteArray] = []
	for caption: String in captions:
		choices.append((caption + "00").hex_decode())
	return {"type": "scripted_dialogue", "square": CampaignLoader.exploration_site(state, party.exploration_site).cell,
		"messages": [{"type": "dialog", "text": Community._line(state, party, notice, 0, subject),
			"still_id": 59 if category in [2, 4] else 58, "sound_id": -1},
			Community.resident_speech(state, Community._line(state, party, request), speaker)],
		"question": Community._line(state, party, question), "choices": choices, "cancel": Reply.DECLINE}


static func resolve(state: GameState, party: GameState.Army, reply: int) -> Dictionary:
	var kind: int = party.exploration_choice
	var suppress := kind == GameState.ExplorationChoice.SUPPRESS_BANDITS
	var arbitrate := kind == GameState.ExplorationChoice.ARBITRATE_BANDITS
	if reply not in Reply.values() or (reply == Reply.CONCILIATE and not (suppress or arbitrate)):
		return {"error": ERR_INVALID_PARAMETER, "reason": "Unknown reply to the bandit encounter"}
	var district: GameState.Force = state.forces[party.owner]
	var court: GameState.Force = state.forces[district.parent_force]
	var scout: GameState.Person = state.persons[party.officers[0]]
	var subject := String(BANDIT_NAMES[_category(state, party)]).hex_decode()
	var messages: Array[Dictionary] = []
	if reply == Reply.DECLINE:
		if not arbitrate:
			messages.append(Community._speech(state, party, 7849))
		_apply_trust(state, party, court, messages, -2)
	elif suppress and reply == Reply.CONCILIATE:
		var paid := mini(district.funds, pacification_cost(scout))
		district.funds -= paid
		messages.append({"type": "dialog", "text": Community._line(state, party, 7954, paid), "sound_id": 8})
		messages.append(Community._speech(state, party, 7847))
		_apply_trust(state, party, court, messages, 1)
	else:
		var chance := maxi(50, scout.effective_strength if arbitrate else scout.effective_leadership)
		if arbitrate and scout.character_key in [3, 4, 36, 62]:
			chance = 100
		elif not (arbitrate or suppress):
			chance = scout.effective_leadership
		if state.rng.randi_range(0, 99) < chance:
			messages.append({"type": "dialog", "text": Community._line(state, party, 7959 if arbitrate else 7853, 0, subject), "sound_id": 8})
			if arbitrate:
				var ruler: GameState.Person = state.persons[court.ruler]
				var favored: bool = ruler.character_key == DISPUTES[party.exploration_site][1]
				var exchange := _arbitration_response(state, scout, ruler, court)
				if exchange["error"] != OK:
					return exchange
				messages.append(exchange["message"])
				if favored:
					var gift := mini(1000, GrainMarket.RESOURCE_LIMIT - district.funds)
					district.funds += gift
					if gift > 0:
						messages.append({"type": "dialog", "text": Feedback.resource_increase_text(state, district, gift),
							"sound_path": Community.ACCEPT_SOUND})
				var home := state.building(party.personnel_site)
				var capacity := GameState.garrison_capacity(home)
				var recruits := mini(capacity - home.soldiers, scout.effective_strength * (25 if favored else 15))
				if recruits > 0:
					home.soldiers += recruits
					messages.append({"type": "dialog", "text": Community._line(state, party, 7855, recruits), "sound_path": Community.ACCEPT_SOUND})
				_apply_trust(state, party, court, messages, 2)
			elif suppress:
				messages.append(Community._speech(state, party, 7847))
				_apply_trust(state, party, court, messages, 2)
			else:
				var gift := mini(2 * scout.effective_intelligence + 50, GrainMarket.RESOURCE_LIMIT - district.funds)
				district.funds += gift
				if gift > 0:
					messages.append(Community._speech(state, party, 7850))
					messages.append({"type": "dialog", "text": Community._line(state, party, 7956, gift), "sound_path": Community.ACCEPT_SOUND})
		else:
			messages.append({"type": "dialog", "text": Community._line(state, party, 7854), "sound_id": 9})
			if arbitrate:
				messages.append(Community.resident_speech(state, Community._line(state, party, 7962), BANDIT_SPEAKER))
			else:
				messages.append(Community._speech(state, party, 7848))
			_apply_trust(state, party, court, messages, -2)
			messages.append(Rewards.incur_serious_injury(state, party, scout))
	return {"error": OK, "event": {"type": "scripted_dialogue", "square": CampaignLoader.exploration_site(state, party.exploration_site).cell,
		"messages": messages}}


static func _category(state: GameState, party: GameState.Army) -> int:
	if party.exploration_choice == GameState.ExplorationChoice.ARBITRATE_BANDITS:
		return DISPUTES[party.exploration_site][0]
	var site := CampaignLoader.exploration_site(state, party.exploration_site)
	var city: int = site.id if site is GameState.City else site.city
	var province: int = CampaignLoader.region_reference(state.scenario_id)["buildings"][city]["province"]
	return PROVINCE_CATEGORIES[province]


static func _district_soldiers(state: GameState, district: int) -> int:
	var soldiers := 0
	for group: Dictionary in [state.cities, state.facilities, state.armies]:
		for unit: RefCounted in group.values():
			if unit.owner == district:
				soldiers += unit.soldiers
	return soldiers


static func _apply_trust(state: GameState, party: GameState.Army, court: GameState.Force,
		messages: Array[Dictionary], amount: int) -> void:
	Community._change_reputation(state, court, amount)
	messages.append({"type": "dialog", "text": Community._line(state, party, 7857 if amount > 0 else 7858),
		"sound_path": Community.ACCEPT_SOUND if amount > 0 else Community.DECLINE_SOUND})


static func _arbitration_response(state: GameState, scout: GameState.Person, ruler: GameState.Person, court: GameState.Force) -> Dictionary:
	var error := MessagePool.ensure_loaded()
	if error != OK:
		return {"error": error}
	var court_name := Feedback._name("name_inline_prefix", state.force_name_bytes(court.id))
	var response := San9MessageVM.new().prepare_with_entities(MessagePool.source, 7960,
		func(family: int, slot: int, field: int) -> Variant:
			if family == 0 and slot == 1 and field == 0x39:
				return scout.character_key
			if family == 3 and slot == 0:
				if field == 0x32:
					return ruler.character_key
				if field == 0xc7:
					return court_name
			return null,
		Callable(), state.rng.state, state.story_mode)
	if not response["resolved"]:
		return {"error": ERR_INVALID_DATA, "reason": response["error"]}
	return {"error": OK, "message": Community.resident_speech(state, response["display_bytes"], BANDIT_SPEAKER)}
