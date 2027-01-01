extends RefCounted
## Rules shared by historical and ordinary endings of a coalition.

const Messages = preload("res://core/sim/historical_battle.gd")
const Reputation = preload("res://core/rules/reputation.gd")
const Text = preload("res://core/rules/battle_feedback.gd")

const MEMBER := 0x10
const LEADER := 0x20
const TARGET := 0x40
const ROLES := MEMBER | LEADER | TARGET


static func ruler_died(state: GameState, court: GameState.Force, deceased: GameState.Person, square: Vector2i) -> Dictionary:
	if state.scenario_countdown <= 0 or (court.relation_flags & (LEADER | TARGET)) == 0:
		return {}
	var target := _ruler(state, TARGET)
	var leader := _ruler(state, LEADER)
	var aimed_at := (court.relation_flags & TARGET) != 0
	var target_name := _person(deceased if aimed_at else target)
	var leader_name := _person(deceased if not aimed_at else leader)
	_clear(state)
	var names := _date(state)
	names[0x1fc9] = target_name if aimed_at else leader_name
	names[0x20c9] = target_name
	return _dissolved(court.id, square, names, target_name, 9401 if aimed_at else 9398)


static func court_lost(state: GameState, court: GameState.Force, square: Vector2i, victor: GameState.Force = null) -> Dictionary:
	if state.scenario_countdown <= 0 or (court.relation_flags & ROLES) == 0:
		return {}
	var target := _ruler(state, TARGET)
	var target_name := _person(target)
	var names := _date(state)
	names[0x1fc9] = target_name
	names[0x20c9] = target_name
	names[0x1fc7] = _force(state, court)
	if (court.relation_flags & TARGET) != 0 and victor != null and (victor.relation_flags & MEMBER) != 0:
		return _subjugated(state, court, victor, square, names)
	var notice := 0
	if (court.relation_flags & LEADER) != 0:
		notice = 9397
	elif (court.relation_flags & TARGET) != 0:
		notice = 9402
	elif _role_holders(state, MEMBER).size() <= 2:
		notice = 9399
	if notice == 0:
		court.relation_flags &= ~MEMBER
		return {}
	_clear(state)
	return _dissolved(court.id, square, names, target_name, notice)


static func _subjugated(state: GameState, target: GameState.Force, victor: GameState.Force, square: Vector2i, names: Dictionary) -> Dictionary:
	victor.base_reputation = mini(1000, victor.base_reputation + 15)
	victor.reputation = Reputation.calculate(state, victor.id)
	names[0x20c7] = _force(state, victor)
	var scene := Messages.dialog(9403, "", names)
	scene["still_id"] = 67
	var speaker := {"type": "officer_dialogue", "speaker": victor.ruler, "force": victor.id,
		"text": Messages.dialog(9404, "", names)["text"]}
	var notices: Array[Dictionary] = [scene, speaker,
		Messages.dialog(9405, "res://imported/development/sound_5.wav", names), Messages.dialog(9406, "", names)]
	notices.append(_report(10105, names))
	notices.append(_report(10106, {0x1fc7: names[0x20c7]}))
	notices.append(_report(10107, names))
	_clear(state)
	return {"type": "coalition_subjugated", "force": victor.id, "target": target.id, "square": square, "messages": notices}


static func _dissolved(force: int, square: Vector2i, names: Dictionary, target: PackedByteArray, notice: int) -> Dictionary:
	return {"type": "coalition_expired", "force": force, "square": square, "messages": [
		Messages.dialog(notice, "res://imported/messages/sound_27.wav", names), _report(10104, {0x1fc9: target})]}


static func _report(id: int, atoms: Dictionary) -> Dictionary:
	return {"type": "report", "text": Messages.dialog(id, "", atoms)["text"], "style": 1}


static func _date(state: GameState) -> Dictionary:
	return {0xd5: str(state.year).to_ascii_buffer(), 0xd7: str(state.month).to_ascii_buffer()}


static func _force(state: GameState, court: GameState.Force) -> PackedByteArray:
	return Text._name("name_inline_prefix", state.force_name_bytes(court.id))


static func _person(person: GameState.Person) -> PackedByteArray:
	return Text._name("military_inline_prefix", Text._officer_name(person)) if person != null else PackedByteArray()


static func _ruler(state: GameState, role: int) -> GameState.Person:
	var holders := _role_holders(state, role)
	if holders.is_empty():
		return null
	var id := holders[0]
	var court: GameState.Force = state.forces.get(id)
	if court != null:
		return state.persons.get(court.captive_ruler if court.captive_ruler >= 0 else court.ruler)
	return state.persons.get(int(CampaignLoader.region_reference(state.scenario_id)["forces"][id]["ruler"]))


static func _role_holders(state: GameState, role: int) -> Array[int]:
	var ids: Array[int] = []
	for court: GameState.Force in state.forces.values():
		if court.id == court.parent_force and (court.relation_flags & role) != 0:
			ids.append(court.id)
	if CampaignLoader.is_nationwide(state.campaign_id):
		return ids
	var included: Array = CampaignLoader.campaign_definition(state.campaign_id)["forces"]
	var source: Array = CampaignLoader.region_reference(state.scenario_id)["forces"]
	for id in source.size():
		if not state.forces.has(id) and id not in included and source[id]["valid"] and (int(source[id]["relation_flags"]) & role) != 0:
			ids.append(id)
	return ids


static func _clear(state: GameState) -> void:
	for court: GameState.Force in state.forces.values():
		court.relation_flags &= ~ROLES
	state.scenario_countdown = 0
