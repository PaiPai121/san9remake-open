extends RefCounted
## The Bronze Bird Terrace proposal discovered by an officer exploring Ye.

const Feedback = preload("res://core/rules/battle_feedback.gd")
const Reputation = preload("res://core/rules/reputation.gd")
const Community = preload("res://core/sim/community_exploration.gd")
const YE := 5
const BRONZE_BIRD := 81
const COST := 10000
const ANNOUNCEMENT := ""
const INCREASE := "res://imported/development/sound_5.wav"


static func eligible(state: GameState, party: GameState.Army) -> bool:
	if state.bronze_bird_terrace_completed or state.head_mode in [2, 9] or party.exploration_site != YE:
		return false
	var district: GameState.Force = state.forces[party.owner]
	var realm: GameState.Force = state.forces[district.parent_force]
	if (realm.relation_flags & 1) == 0 and realm.id != state.player_force:
		return false
	if realm.rank not in range(3) or district.funds <= 25000 or state.persons[party.officers[0]].status == 0:
		return false
	var site_owner: GameState.Force = state.forces.get(state.cities[YE].owner)
	var treasure: GameState.Treasure = state.treasures.get(BRONZE_BIRD)
	var holder_force: GameState.Force = state.forces.get(state.person_force(treasure.owner)) if treasure != null else null
	return site_owner != null and site_owner.parent_force == realm.id and holder_force != null and holder_force.parent_force == realm.id


static func introduction(state: GameState, party: GameState.Army) -> PackedByteArray:
	return _line(7977, _names(state, party))


static func question(state: GameState, party: GameState.Army) -> PackedByteArray:
	return _line(7978, _names(state, party), [COST])


static func resolve(state: GameState, party: GameState.Army, accepted: bool) -> Dictionary:
	if not eligible(state, party):
		return {}
	var realm: GameState.Force = state.forces[state.forces[party.owner].parent_force]
	var atoms := _names(state, party)
	var messages: Array[Dictionary] = [
		{"type": "dialog", "text": _line(7979 if accepted else 7980, atoms), "sound_path": ANNOUNCEMENT}]
	if accepted:
		messages[0]["still_id"] = 45
		messages[0]["sound_id"] = 8
		realm.funds = maxi(0, realm.funds - COST)
		realm.base_reputation = mini(1000, realm.base_reputation + 5)
		realm.reputation = Reputation.calculate(state, realm.id)
		state.bronze_bird_terrace_completed = true
		messages.append({"type": "dialog", "text": _line(7856, atoms), "sound_path": ANNOUNCEMENT})
		messages.append({"type": "dialog", "text": Community._line(state, party, 7857), "sound_path": INCREASE})
	return {"type": "bronze_bird_terrace", "force": realm.id, "square": state.cities[YE].cell, "messages": messages}


static func _names(state: GameState, party: GameState.Army) -> Dictionary:
	var realm: GameState.Force = state.forces[state.forces[party.owner].parent_force]
	return {0x01da: Feedback._person_name(Feedback._officer_name(state.persons[party.officers[0]])),
		0x1fc9: Feedback._person_name(Feedback._officer_name(state.persons[realm.ruler])),
		0x1fc7: Feedback._name("name_inline_prefix", state.force_name_bytes(realm.id))}


static func _line(id: int, atoms: Dictionary, numbers: Array[int] = []) -> PackedByteArray:
	return Feedback._render_bytes(Feedback._colored_source_text(id), atoms, numbers)
