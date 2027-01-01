extends RefCounted
## The search encounter with the former Han emperor at Shanyang.

const Court = preload("res://core/sim/imperial_court.gd")
const Titles = preload("res://core/rules/country_titles.gd")
const Peerage = preload("res://core/rules/peerage.gd")
const Relations = preload("res://core/rules/relief_agreement.gd")
const Battle = preload("res://core/sim/historical_battle.gd")
const Text = preload("res://core/rules/battle_feedback.gd")
const Journal = preload("res://core/sim/campaign_journal.gd")
const SITE := 95
const LIU := "bc42"
const RISE := "res://imported/development/sound_5.wav"
const FELL := "res://imported/development/sound_6.wav"
const CHOICES := ["ab4fc54000", "b342b1d900"]


static func eligible(state: GameState, party: GameState.Army) -> bool:
	if (party.exploration_site != SITE or state.head_mode in [2, 9] or not state.han_dynasty_abolished
			or state.shanyang_gong_completed):
		return false
	var force := Battle.realm(state, party.owner)
	if (force == null or (force.id != state.player_force and (force.relation_flags & 1) == 0)
			or (force.relation_flags & Court.ABOLISHED_HAN_FLAG) != 0 or force.reputation < 700):
		return false
	var ruler: GameState.Person = state.persons[force.ruler]
	var emperor := Court.person_by_biography(state, 565)
	return (emperor != null and emperor.status != 8 and (force.rank != 0 or _liu(ruler))
		and Titles.controlled_provinces(state, force.id).size() >= 2)


static func question(state: GameState, party: GameState.Army) -> PackedByteArray:
	var force := Battle.realm(state, party.owner)
	return Battle.dialog(9360, "", _names(state, force))["text"]


static func introduction(state: GameState, party: GameState.Army) -> Dictionary:
	return {"type": "shanyang_gong", "force": Battle.realm(state, party.owner).id,
		"square": state.building(SITE).cell, "messages": [Battle.dialog(7529), {"type": "movie", "id": 13}]}


static func resolve(state: GameState, party: GameState.Army, decision: Dictionary) -> Dictionary:
	if not eligible(state, party):
		return {"error": OK, "event": {}, "buildings": []}
	var force := Battle.realm(state, party.owner)
	var ruler: GameState.Person = state.persons[force.ruler]
	var protect: bool = decision["protect"]
	var title: int = decision["title"]
	if protect and not force.has_country_name:
		var available := Titles.manual_choices(state)
		if not available.is_empty() and title not in available:
			return {"error": ERR_INVALID_PARAMETER, "reason": "A free country title is required"}
	var buildings: Array[int] = []
	state.shanyang_gong_completed = true
	if protect and title >= 0 and not force.has_country_name:
		buildings = Titles.assign(state, force, title)
	var changed := false
	for person: GameState.Person in state.persons.values():
		if person.status not in [1, 2, 3] or Battle.realm(state, state.person_force(person.id)) != force:
			continue
		if protect or person.honor >= 11:
			var before := int(person.force_affinity[force.id])
			person.force_affinity[force.id] = clampi(before + (10 if protect else -20), 0, 255)
			changed = changed or int(person.force_affinity[force.id]) != before
	if protect:
		changed = Peerage.grant(state, force, 0, 20, false) or changed
	else:
		Court.person_by_biography(state, 565).status = 8
	var rival_found := false
	for rival: GameState.Force in state.forces.values():
		if rival.id == force.id or rival.parent_force != rival.id:
			continue
		var opposing := rival.rank == 0 if protect else _liu(state.persons[rival.ruler])
		if opposing:
			Relations.set_relation(force, rival, int(force.relations[rival.id]) - 40)
			rival_found = true
	var atoms := _names(state, force)
	var messages: Array[Dictionary] = []
	if protect:
		messages.append(Battle.dialog(9361, "res://imported/messages/sound_2.wav", atoms))
		messages.append(Battle.dialog(9324, RISE, atoms))
		if changed:
			messages.append(Battle.dialog(9325, RISE, atoms))
		if rival_found:
			messages.append(Battle.dialog(9362, FELL, atoms))
	else:
		var execution := Battle.dialog(9363, "", atoms)
		execution["sound_id"] = 3
		messages.append(execution)
		if changed:
			messages.append(Battle.dialog(9364, FELL, atoms))
		if rival_found:
			messages.append(Battle.dialog(9365, FELL, atoms))
	Journal.shanyang(state, force, ruler, protect)
	return {"error": OK, "buildings": buildings,
		"event": {"type": "shanyang_gong", "force": force.id, "square": state.building(SITE).cell, "messages": messages}}


static func _liu(person: GameState.Person) -> bool:
	return Text._trim(person.surname_code).hex_encode() == LIU


static func _names(state: GameState, force: GameState.Force) -> Dictionary:
	var ruler: GameState.Person = state.persons[force.ruler]
	return {0xd5: str(state.year).to_ascii_buffer(), 0xd7: str(state.month).to_ascii_buffer(),
		0x1fc7: Text._person_name(state.force_name_bytes(force.id)),
		0x1fc9: Text._name("military_inline_prefix", Text._officer_name(ruler))}
