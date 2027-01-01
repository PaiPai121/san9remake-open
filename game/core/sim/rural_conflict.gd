extends RefCounted
## Residents may ask an investigating officer to settle trouble in their own territory.

const Community := preload("res://core/sim/community_exploration.gd")
const Rewards := preload("res://core/sim/exploration_rewards.gd")
const Feedback := preload("res://core/rules/battle_feedback.gd")
const GrainMarket := preload("res://core/rules/grain_market.gd")
const CHOICES := ["aa5aa44fb8d1a84d", "b4bca44fb8d1a84d", "a9dab5b4"]
enum Reply { FORCE, WIT, DECLINE }


static func prepare_thugs(state: GameState, party: GameState.Army) -> bool:
	var court := Community._local_court(state, party)
	return (court != null and state.season() in [1, 3] and court.base_reputation < 200
		and state.rng.randi_range(0, 99) < state.persons[party.officers[0]].effective_politics / 15)


static func prepare_impostors(state: GameState, party: GameState.Army) -> bool:
	var court := Community._local_court(state, party)
	var scout: GameState.Person = state.persons[party.officers[0]]
	return (court != null and state.season() in [1, 3] and court.base_reputation < 260 and scout.health < 5
		and state.forces[party.owner].funds < GrainMarket.RESOURCE_LIMIT
		and state.rng.randi_range(0, 99) < scout.effective_politics / 8)


static func proposal(state: GameState, party: GameState.Army) -> Dictionary:
	var thugs := party.exploration_choice == GameState.ExplorationChoice.THUGS
	var subject := _subject(party) if thugs else PackedByteArray()
	var choices: Array[PackedByteArray] = []
	for choice: String in CHOICES:
		choices.append((choice + "00").hex_decode())
	return {"type": "scripted_dialogue", "square": CampaignLoader.exploration_site(state, party.exploration_site).cell,
		"messages": [{"type": "dialog", "text": Community._line(state, party, 7846), "sound_path": Community.ANNOUNCEMENT},
			Community._speech(state, party, 7930 if thugs else 7951, 0, subject)],
		"question": Community._line(state, party, 8014 if thugs else 8018), "choices": choices, "cancel": Reply.DECLINE}


static func resolve(state: GameState, party: GameState.Army, reply: int) -> Dictionary:
	if reply not in Reply.values():
		return {"error": ERR_INVALID_PARAMETER, "reason": "Choose how to address the residents' request"}
	var district: GameState.Force = state.forces[party.owner]
	var court: GameState.Force = state.forces[district.parent_force]
	var scout: GameState.Person = state.persons[party.officers[0]]
	var thugs := party.exploration_choice == GameState.ExplorationChoice.THUGS
	var subject := _subject(party) if thugs else PackedByteArray()
	var messages: Array[Dictionary] = []
	var succeeded := false
	if reply == Reply.DECLINE:
		messages.append(Community._speech(state, party, 7933 if thugs else 7849, 0, subject))
	else:
		var ability := scout.effective_strength if reply == Reply.FORCE else scout.effective_politics
		succeeded = state.rng.randi_range(0, 99) < maxi(50, ability)
		var notice := (7931 if succeeded else 7932) if thugs else (7952 if succeeded else 7953)
		messages.append({"type": "dialog", "text": Community._line(state, party, notice, 0, subject), "sound_id": 8 if succeeded else 9})
		if succeeded and not thugs:
			messages.append(Community._speech(state, party, 7850))
		messages.append(Community._speech(state, party, 7847 if succeeded else 7848))
		if succeeded and not thugs:
			var received := mini(200, GrainMarket.RESOURCE_LIMIT - district.funds)
			district.funds += received
			if received > 0:
				messages.append({"type": "dialog", "text": Feedback.resource_increase_text(state, district, received), "sound_path": Community.ACCEPT_SOUND})
	Community._change_reputation(state, court, 2 if succeeded else -2)
	messages.append({"type": "dialog", "text": Community._line(state, party, 7857 if succeeded else 7858),
		"sound_path": Community.ACCEPT_SOUND if succeeded else Community.DECLINE_SOUND})
	if reply != Reply.DECLINE and not succeeded and not thugs:
		messages.append(Rewards.incur_serious_injury(state, party, scout))
	return {"error": OK, "event": {"type": "scripted_dialogue", "square": CampaignLoader.exploration_site(state, party.exploration_site).cell,
		"messages": messages}}


static func _subject(party: GameState.Army) -> PackedByteArray:
	return String(Community.BRIBE_VISITORS[party.exploration_roll % 2]).hex_decode()
