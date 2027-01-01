extends RefCounted
## Merchant encounters use the current grain quote and the explorer's own treasury.

const Community := preload("res://core/sim/community_exploration.gd")
const Feedback := preload("res://core/rules/battle_feedback.gd")
const GrainMarket := preload("res://core/rules/grain_market.gd")
const CHOICES := ["a4b9bfd5", "a9dab5b4", "b342b1d9b0d3a448"]
const MONEY := "b8eaaaf7" # 資金
const MINIMUM_STAKE := 100
const SECTORS := [
	["c651a5d0", [53, 57, 61, 76, 79, 85, 97, 125, 126]],
	["afbcc2b4ab7e", [9, 39, 59, 80, 167, 170, 175]],
	["ac79b371", [5, 10, 13, 15, 22, 27, 31, 37, 95]],
	["b654a9f6", [0, 16, 44, 115, 117, 118, 132, 181]],
	["a9f1aaaa", [20, 58, 70, 71, 72, 103, 114, 116]],
	["c54bc471", [6, 32, 34, 109, 124, 127, 133, 157, 160]],
	["b941a661", [8, 11, 18, 21, 30, 38, 65, 67, 83]],
	["aa47bef0", [176, 177, 178, 179, 180, 182, 183, 186]],
]
enum Reply { INVEST, DECLINE, PUNISH }


static func sector(site: int) -> int:
	for index in SECTORS.size():
		if site in SECTORS[index][1]:
			return index
	return -1


static func banned(state: GameState, party: GameState.Army) -> bool:
	var court: GameState.Force = state.forces[state.forces[party.owner].parent_force]
	return (court.merchant_bans & (1 << sector(party.exploration_site))) != 0


static func eligible(state: GameState, party: GameState.Army) -> bool:
	if sector(party.exploration_site) < 0 or state.head_mode in [2, 9] or banned(state, party):
		return false
	var district: GameState.Force = state.forces[party.owner]
	var court: GameState.Force = state.forces[district.parent_force]
	return (court.base_reputation > 50 and district.funds > 1000
		and district.funds < GrainMarket.RESOURCE_LIMIT and district.food < GrainMarket.RESOURCE_LIMIT)


static func prepare(state: GameState, party: GameState.Army) -> bool:
	return eligible(state, party) and state.rng.randi_range(0, 99) < state.persons[party.officers[0]].effective_politics / 12


static func proposal(state: GameState, party: GameState.Army) -> Dictionary:
	var category := sector(party.exploration_site)
	var subject := String(SECTORS[category][0]).hex_decode()
	var captions: Array[PackedByteArray] = []
	for choice: String in CHOICES:
		captions.append((choice + "00").hex_decode())
	return {"type": "scripted_dialogue", "square": CampaignLoader.exploration_site(state, party.exploration_site).cell,
		"messages": [{"type": "dialog", "text": Community._line(state, party, 7996, 0, subject), "still_id": category + 49, "sound_id": -1},
			Community._speech(state, party, 7997, 0, subject)],
		"question": Community._line(state, party, 8023), "choices": captions, "cancel": Reply.DECLINE}


static func payment_prompt(state: GameState, party: GameState.Army) -> PackedByteArray:
	return Community._line(state, party, 7998)


static func advance_notice(state: GameState, party: GameState.Army, stake: int) -> Dictionary:
	var subject := String(SECTORS[sector(party.exploration_site)][0]).hex_decode()
	return {"type": "scripted_dialogue", "square": CampaignLoader.exploration_site(state, party.exploration_site).cell,
		"messages": [Community._speech(state, party, 7999, stake),
			{"type": "dialog", "text": Community._line(state, party, 8000, 0, subject), "sound_path": Community.ANNOUNCEMENT}]}


static func resolve(state: GameState, party: GameState.Army, decision: Dictionary, opening_funds: int) -> Dictionary:
	var category := sector(party.exploration_site)
	if category < 0:
		return {"error": ERR_INVALID_DATA, "reason": "The exploration site has no merchant"}
	if banned(state, party):
		return {"error": OK, "event": {}}
	var reply: int = decision.get("reply", -1)
	var stake: int = decision.get("stake", 0)
	if reply not in Reply.values() or (reply == Reply.INVEST and (stake < MINIMUM_STAKE or stake > opening_funds / 5)):
		return {"error": ERR_INVALID_PARAMETER, "reason": "The merchant needs a valid decision and investment amount"}
	var district: GameState.Force = state.forces[party.owner]
	var court: GameState.Force = state.forces[district.parent_force]
	var subject := String(SECTORS[category][0]).hex_decode()
	var messages: Array[Dictionary] = []
	if reply == Reply.PUNISH:
		court.merchant_bans |= 1 << category
		Community._change_reputation(state, court, -5)
		messages.append(Community._speech(state, party, 8006))
		messages.append({"type": "dialog", "text": Community._line(state, party, 7858), "sound_path": Community.ANNOUNCEMENT})
		messages.append({"type": "dialog", "text": Community._line(state, party, 8007, 0, subject), "sound_path": Community.DECLINE_SOUND})
	elif reply == Reply.DECLINE or stake > district.funds:
		messages.append(Community._speech(state, party, 8004))
		messages.append({"type": "dialog", "text": Community._line(state, party, 8005, 0, subject), "sound_path": Community.ANNOUNCEMENT})
	else:
		var politics: int = state.persons[party.officers[0]].effective_politics
		district.funds -= stake
		if state.rng.randi_range(0, 99) < maxi(20, politics):
			var speech := Community._speech(state, party, 8001)
			speech["sound_id"] = 8
			messages.append(speech)
			var grain := category >= 6
			var payout := 3 * stake / 2 + 4 * politics
			var gain: int
			if grain:
				gain = mini(GrainMarket.RESOURCE_LIMIT - district.food, payout * state.grain_price)
				district.food += gain
			else:
				payout = mini(GrainMarket.RESOURCE_LIMIT - district.funds, payout)
				district.funds += payout
				gain = payout - stake
			if gain > 0:
				messages.append({"type": "dialog", "text": Feedback.resource_increase_text(state, district, gain, grain),
					"sound_path": Community.ACCEPT_SOUND})
		else:
			var speech := Community._speech(state, party, 8002)
			speech["sound_id"] = 9
			messages.append(speech)
			messages.append({"type": "dialog", "text": Community._line(state, party, 8003, stake), "sound_path": Community.DECLINE_SOUND})
	return {"error": OK, "event": {"type": "scripted_dialogue", "square": CampaignLoader.exploration_site(state, party.exploration_site).cell,
		"messages": messages}}
