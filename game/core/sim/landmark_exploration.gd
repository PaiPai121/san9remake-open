extends RefCounted
## Once-per-campaign visits to historical landmarks that can teach a tactic.

const Community := preload("res://core/sim/community_exploration.gd")
const Rewards := preload("res://core/sim/exploration_rewards.gd")
const MONUMENT_COST := 1500
const RITE_COST := 1000

# Locations are grouped by their original reward pool. Labels name the site of the rite.
const MONUMENTS := {
	110: [2, "a46aa4bdb1e6a145b3a8b3bda578"], 12: [2, "b169a87d"], 98: [2, "b3d5aef6a846"],
	30: [3, "b7a1a145b2f8a4fd"], 150: [3, "a97dadec"], 89: [3, "a46cb2a3"],
	73: [1, "a4b6a4a7b1c0"], 120: [1, "b6b5a6d0"], 182: [1, "a5f1aa69b14ead78"],
	69: [0, "b0a8b3aea4a7bed4"], 75: [0, "aaf8a5ada4a7bed4"], 77: [0, "a5d0b3e6"],
}
const MONUMENT_TACTICS := [[24, 3, 22, 16, 28], [1, 4, 8, 9, 10], [29, 22, 21, 25, 23], [20, 15, 18, 13, 29]]
const RITES := {
	30: [1, "be69a5d1b0f2", 28], 113: [1, "a7f5bc73", 29],
	80: [0, "ae5dc0d8", 36], 110: [0, "a4d3a4bdb1e6", 32], 11: [0, "b6c0a5dba4bd", 33],
	77: [0, "a571b0a8f6f8a542", 34], 9: [0, "a764b05f", 35], 5: [0, "ab48b3aea767", 37],
	78: [3, "badea5f2", 41], 76: [3, "aecbc0a6", 42], 105: [3, "b0d3bbdf", 43],
	16: [3, "a766a4a3adb3", 52], 21: [3, "b261ab6ea4fda145bc42a677", 54],
	82: [2, "a4d5a543", 55], 15: [2, "a6d1a46c", 60], 85: [2, "b2f8a950", 61],
}
const RITE_TACTICS := [[22, 4, 27, 24, 28], [8, 11, 10, 15, 14], [21, 23, 24, 16, 29], [13, 20, 17, 22, 29]]


static func monument_eligible(state: GameState, party: GameState.Army) -> bool:
	if state.head_mode in [2, 9] or not MONUMENTS.has(party.exploration_site) or party.exploration_site in state.completed_monuments:
		return false
	var district: GameState.Force = state.forces[party.owner]
	var court: GameState.Force = state.forces[district.parent_force]
	return district.funds > 4000 and court.base_reputation > 80 and court.base_reputation < 1000


static func rite_eligible(state: GameState, party: GameState.Army) -> bool:
	if state.head_mode in [2, 9] or not RITES.has(party.exploration_site) or party.exploration_site in state.completed_treasure_rites:
		return false
	var district: GameState.Force = state.forces[party.owner]
	var court: GameState.Force = state.forces[district.parent_force]
	var item: GameState.Treasure = state.treasures.get(RITES[party.exploration_site][2])
	return district.funds > 3500 and court.base_reputation < 1000 and item != null and item.owner == party.officers[0]


static func prepare(state: GameState, party: GameState.Army) -> int:
	if monument_eligible(state, party) and state.rng.randi_range(0, 99) < state.persons[party.officers[0]].effective_intelligence / 4:
		return GameState.ExplorationChoice.MONUMENT
	return GameState.ExplorationChoice.TREASURE_RITE if rite_eligible(state, party) else GameState.ExplorationChoice.NONE


static func was_completed(state: GameState, party: GameState.Army) -> bool:
	var completed := state.completed_monuments if party.exploration_choice == GameState.ExplorationChoice.MONUMENT \
		else state.completed_treasure_rites
	return party.exploration_site in completed


static func proposal(state: GameState, party: GameState.Army) -> Dictionary:
	var monument := party.exploration_choice == GameState.ExplorationChoice.MONUMENT
	var site := CampaignLoader.exploration_site(state, party.exploration_site)
	var data: Array = MONUMENTS[party.exploration_site] if monument else RITES[party.exploration_site]
	var subject := String(data[1]).hex_decode()
	var item: GameState.Treasure = null if monument else state.treasures[data[2]]
	var cost := MONUMENT_COST if monument else RITE_COST
	var notice := Community._line(state, party, 7981 if monument else 7985, 0, subject, item)
	return {"type": "scripted_dialogue", "square": site.cell,
		"messages": [{"type": "dialog", "text": notice, "sound_path": Community.ANNOUNCEMENT}],
		"question": Community._line(state, party, 7982 if monument else 7986, cost, subject, item)}


static func resolve(state: GameState, party: GameState.Army, accepted: bool) -> Dictionary:
	if was_completed(state, party):
		return {"error": OK, "event": {}}
	var monument := party.exploration_choice == GameState.ExplorationChoice.MONUMENT
	var data: Array = MONUMENTS[party.exploration_site] if monument else RITES[party.exploration_site]
	var subject := String(data[1]).hex_decode()
	var item: GameState.Treasure = null if monument else state.treasures[data[2]]
	var result_id := (7983 if accepted else 7984) if monument else (7987 if accepted else 7988)
	var result := {"type": "dialog", "text": Community._line(state, party, result_id, 0, subject, item),
		"sound_path": Community.ANNOUNCEMENT}
	var messages: Array[Dictionary] = [result]
	if accepted:
		result["still_id"] = 46
		result["sound_id"] = 8
		var completed := state.completed_monuments if monument else state.completed_treasure_rites
		completed.append(party.exploration_site)
		var district: GameState.Force = state.forces[party.owner]
		var court: GameState.Force = state.forces[district.parent_force]
		district.funds = maxi(0, district.funds - (MONUMENT_COST if monument else RITE_COST))
		Community._change_reputation(state, court, 2 if monument else 1)
		messages.append({"type": "dialog", "text": Community._line(state, party, 7857), "sound_path": Community.ACCEPT_SOUND})
		var scout: GameState.Person = state.persons[party.officers[0]]
		var ability: int = data[0]
		var pool: Array = MONUMENT_TACTICS[ability] if monument else RITE_TACTICS[ability]
		var learned := Rewards.teach_first(state, scout, pool)
		if not learned.is_empty():
			messages.append(learned)
		var growth := Rewards.increase_ability(state, scout, ability, 2)
		if growth["error"] != OK:
			return growth
		if growth.has("message"):
			messages.append(growth["message"])
	return {"error": OK, "event": {"type": "scripted_dialogue", "square": CampaignLoader.exploration_site(state, party.exploration_site).cell,
		"messages": messages}}
