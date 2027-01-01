extends RefCounted
## Original execution reports for field losses and prisoners.

const MessagePool = preload("res://core/data/message_pool.gd")
const Definitions = preload("res://core/data/army_definitions.gd")
const Disorder = preload("res://core/rules/disorder_tactic.gd")
const AttackRange = preload("res://core/rules/attack_range.gd")
const Geometry = preload("res://core/sim/army_geometry.gd")
const Affinity = preload("res://core/rules/patrol.gd")
const Departure = preload("res://core/rules/sortie_feedback.gd")
const Reward = preload("res://core/rules/officer_reward.gd")
const Advisor = preload("res://core/rules/advisor_appointment.gd")
const Ranks = preload("res://core/rules/officer_ranks.gd")
const TreasureAssignment = preload("res://core/commands/treasure_assignment.gd")
const BuildingTypes = preload("res://core/sim/path_costs.gd")
const BuildingNames = preload("res://core/data/building_names.gd")
const LAND_BATTLE_CRIES := [0x1a24, 0x1a49, 0x1bd2, 0x1bd5, 0x1a4f, 0x1a4c,
	0x1a52, 0x1a57, 0x1bd8, 0x1a5c, 0x1a61, 0x1a66]
const WATER_BATTLE_CRIES := [0x1a6d, 0x1a72, 0x1a78, 0x1a7b]
const LINKED_BATTLE_CRIES := [0x1a27, 0x1a2a, 0x1a2d, 0x1a30]

static var _messages: Dictionary
static var _trap_dialogues: Dictionary
static var _names: Dictionary


static func imperial_text(state: GameState, id: int, holder: GameState.Force, emperor: GameState.Person) -> PackedByteArray:
	var ruler: GameState.Person = state.persons[holder.ruler]
	return _render(id, {
		0x01da: _person_name(_officer_name(emperor)),
		0x1fc7: _name("name_inline_prefix", state.force_name_bytes(holder.id)),
		0x1fc9: _name("military_inline_prefix", _officer_name(ruler)),
		0xd5: str(state.year).to_ascii_buffer(), 0xd7: str(state.month).to_ascii_buffer(),
	}, [400])


static func prisoner_negotiation_text(state: GameState, id: int, requester: int, holder: int, prisoner: int) -> PackedByteArray:
	var captured := _person_name(_officer_name(state.persons[prisoner]))
	var receiver := _person_name(_officer_name(state.persons[state.forces[holder].ruler]))
	var sender := _person_name(_officer_name(state.persons[state.forces[requester].ruler]))
	var raw := _source_text(id)
	if raw.is_empty():
		return raw
	match id:
		0x18cf:
			return _render_bytes(raw, {0x01da: receiver, 0x02da: _name("name_inline_prefix", state.force_name_bytes(requester))}, [])
		0x1bc8:
			return _render_bytes(raw, {0x01da: sender, 0x03da: receiver}, [], 9)
		0x18e7:
			return _render_bytes(raw, {0x01da: captured}, [])
		0x199e:
			return _render_bytes(raw, {0x01da: receiver, 0x02da: captured}, [])
	var start := 6 if raw[0] == 1 and raw[1] == 0x53 else 0
	return _render_bytes(raw, {0x01da: sender, 0x02da: receiver, 0x03da: sender if id == 0x18d7 else captured}, [], start)


static func prisoner_request_departure(state: GameState, envoy: GameState.Person, force: int) -> Dictionary:
	var ruler: GameState.Person = state.persons[state.forces[force].ruler]
	var line := 0x1666
	if envoy.status == 0:
		line = 0x1664 if envoy.female else 0x1662
	elif Departure.senior_relative(envoy, ruler):
		line = 0x1665 if envoy.female else 0x1663
	return {"type": "prisoner_request_departure", "speaker": envoy.id, "force": force, "sound_id": 170,
		"text": _random_officer_line(state.rng, line, {0x01da: _person_name(_officer_name(envoy))})}


static func prisoner_terms_text(state: GameState, base: int, partner: GameState.Person, speaker: GameState.Person, relation: int, captive: int, terms: Dictionary) -> PackedByteArray:
	var offset := 1 if relation >= 80 else (3 if relation >= 30 else 5)
	var senior := Departure.senior_relative(speaker, partner)
	if speaker.female:
		offset += 6 if senior else 7
	elif senior:
		offset += 1
	var officer: GameState.Person = state.persons[int(terms.get("officer", captive))]
	var atoms := {0x03da: _person_name(_officer_name(officer))}
	if terms.has("item"):
		atoms[0x1543] = _trim(state.treasures[terms["item"]].name_code)
	var raw := _source_text(base + offset)
	return _render_bytes(raw, atoms, [int(terms.get("amount", 0))], 6)


static func prisoner_envoy_answer(accepted: bool, refused: bool, unconditional: bool) -> PackedByteArray:
	var line := 0x1901 if refused else (0x18f0 if unconditional else (0x18f8 if accepted else 0x18fd))
	return _officer_line(line, {})


static func unpaid_wages(state: GameState, force: GameState.Force, ruler: GameState.Person) -> Dictionary:
	var site := state.building(ruler.location)
	var square: Vector2i = site.cell if site != null else state.armies[ruler.location].position / 5
	var name := _name("name_inline_prefix", state.force_name_bytes(force.id))
	return {"type": "unpaid_wages", "force": force.id, "square": square, "messages": [
		{"type": "dialog", "text": _render_bytes(_source_text(0x1852), {0x1fcb: name}, []),
			"sound_path": "res://imported/messages/sound_27.wav"}]}


static func construction_departure(state: GameState, army: GameState.Army, district_name: PackedByteArray) -> Dictionary:
	var speaker: GameState.Person = state.persons[army.officers[0]]
	var ruler: GameState.Person = state.persons[state.forces[army.owner].ruler]
	var line := 0x15d3
	if speaker.status == 0:
		line = 0x15d1 if speaker.female else 0x15cf
	elif Departure.senior_relative(speaker, ruler):
		line = 0x15d2 if speaker.female else 0x15d0
	return {"type": "construction_departure", "speaker": speaker.id, "force": army.owner, "sound_id": 19,
		"text": _random_officer_line(state.rng, line, {0x3da7: _name("name_inline_prefix", district_name)})}


static func route_waypoint_arrival(state: GameState, army: GameState.Army) -> Array[Dictionary]:
	var commander: GameState.Person = state.persons[army.officers[0]]
	var line := (0x2c55 if commander.female else 0x2c59) + commander.disposition
	var square := army.position / 5
	var report := _render_bytes(_source_text(0x27a0), {0x3379: _battle_unit_name(state, army)}, [])
	return [
		{"type": "speech", "army": army.id, "square": square, "speaker": commander.id,
			"text": _random_officer_line(state.rng, line, {})},
		_sabotage_report(report, army.owner, square, 1),
	]


static func construction_work(state: GameState, army: GameState.Army, site: GameState.Facility,
		type_name: PackedByteArray, beginning: bool) -> Array:
	var force: GameState.Force = state.forces[army.owner]
	var person: GameState.Person = state.persons[army.officers[0]]
	var atoms := {0x1fc7: _name("name_inline_prefix", state.force_name_bytes(force.id)),
		0x3d9e: place_name(state, site, 0x3d9e), 0x3d3e: _trim(type_name)}
	var events: Array = []
	if beginning or state.player_force == force.parent_force or (force.relation_flags & 1) != 0:
		events.append({"type": "report", "square": site.cell, "force": force.parent_force,
			"text": _render_bytes(_source_text(0x2700 if beginning else 0x26b7), atoms, []), "style": 1})
	var disposition := clampi(person.disposition, 0, 3)
	var line := (0x2921 if beginning else 0x292a) + (0 if person.female else 4) + disposition
	events.append({"type": "speech", "army": army.id, "square": site.cell,
		"speaker": person.id, "text": _random_officer_line(state.rng, line, atoms)})
	return events


static func construction_abandoned(state: GameState, force_id: int, site: GameState.Facility) -> Dictionary:
	var atoms := {0x3d9f: place_name(state, site, 0x3d9f)}
	return {"type": "report", "square": site.cell, "force": force_id,
		"text": _render_bytes(_source_text(0x2730), atoms, []), "style": 1}


static func obstacle_demolished(state: GameState, army: GameState.Army, site: GameState.Facility) -> Dictionary:
	var attacking: GameState.Force = state.forces[army.owner]
	var defending: GameState.Force = state.forces.get(site.owner)
	var atoms := {0x3d9f: place_name(state, site, 0x3d9f)}
	var force := attacking.parent_force
	var square := army.position / 5
	var style := 1
	var line := 0x26ba
	if force == state.player_force or (attacking.relation_flags & 1) != 0:
		atoms[0x01da] = _person_name(_officer_name(state.persons[army.officers[0]]))
	else:
		line = 0x26bb
		square = site.cell
		force = defending.parent_force if defending != null else -1
		if force != state.player_force and (defending == null or (defending.relation_flags & 1) == 0):
			style = 2
			if defending != null:
				line = 0x26bc
				atoms[0x3da0] = _name("name_inline_prefix", state.force_name_bytes(force))
	return _sabotage_report(_render_bytes(_source_text(line), atoms, []), force, square, style)


static func _source_text(id: int) -> PackedByteArray:
	if MessagePool.ensure_loaded() != OK:
		return PackedByteArray()
	return MessagePool.source.source_message(id)["raw"]


static func _colored_source_text(id: int) -> PackedByteArray:
	return _source_text(id).hex_encode().replace("028c3462", "1b5b3462").replace("028c333262", "1b5b62").hex_decode()


static func _officer_line(id: int, atoms: Dictionary) -> PackedByteArray:
	var raw := _source_text(id)
	return _render_bytes(raw, atoms, [], 6 if not raw.is_empty() and raw[0] == 1 and raw[1] == 0x53 else 0)


static func exploration_departure(state: GameState, officer: GameState.Person, force_id: int, site: int) -> Dictionary:
	var place := _name("name_inline_prefix", CampaignLoader.exploration_site(state, site).name_code)
	var line := 0x1626 if officer.status == 0 else 0x162a
	return {"type": "exploration_departure", "speaker": officer.id, "force": force_id, "sound_id": 170,
		"text": _officer_line(line, {0x3da7: place})}


static func enlistment_departure(state: GameState, actor: GameState.Person, target: GameState.Person, force_id: int) -> Dictionary:
	var ruler: GameState.Person = state.persons[state.forces[force_id].ruler]
	var line := 0x1697 if target.status == 4 else 0x1630
	if actor.status == 0:
		line -= 4
	elif Departure.senior_relative(actor, ruler):
		line -= 3
	var origin: int = state.armies[target.location].source_city if target.location >= 250 else target.location
	var place: PackedByteArray = state.building(origin).name_code
	return {"type": "enlistment_departure", "speaker": actor.id, "force": force_id, "sound_id": 170,
		"text": _random_officer_line(state.rng, line, {0x01da: _person_name(_officer_name(actor)), 0x3da7: _name("name_inline_prefix", place)})}


static func enlistment_result(state: GameState, force: GameState.Force, actor: GameState.Person, target: GameState.Person, square: Vector2i, accepted: bool) -> Dictionary:
	var former_force := state.person_force(target.id)
	var line := 0x18a2 if accepted else 0x18b3
	var report := 0x26be if accepted else 0x26c0
	var atoms := {0x01da: _person_name(_officer_name(actor)), 0x02da: _person_name(_officer_name(target))}
	if target.status == 4:
		line = 0x15b9 if accepted else (0x1577 if former_force >= 0 else 0x1699)
		if accepted and former_force >= 0:
			report = 0x273e
			atoms[0x01da] = atoms[0x02da]
			atoms[0x1fc7] = _name("name_inline_prefix", state.force_name_bytes(former_force))
	return {"type": "enlistment_result", "force": force.id, "square": square, "messages": [
		{"type": "officer_dialogue", "speaker": target.id, "force": former_force,
			"text": _random_officer_line(state.rng, line, {0x01da: _person_name(_officer_name(target))})},
		{"type": "report", "style": 1, "text": _render_bytes(_source_text(report), atoms, [])}]}


static func field_support_departure(state: GameState, envoy: GameState.Person, unit: GameState.Army, reinforce: bool) -> Dictionary:
	var force: GameState.Force = state.forces[state.forces[unit.owner].parent_force]
	var ruler: GameState.Person = state.persons[force.ruler]
	var commander: GameState.Person = state.persons[unit.officers[0]]
	var line := 0x165a if reinforce else 0x1654
	if envoy.status == 0:
		line -= 4
	elif Departure.senior_relative(envoy, ruler):
		line -= 3
	return {"type": "field_support_departure", "speaker": envoy.id, "force": force.id, "sound_id": 170,
		"text": _random_officer_line(state.rng, line, {0x03da: _person_name(_officer_name(commander))})}


static func field_scheme_departure(state: GameState, envoy: GameState.Person, unit: GameState.Army, order: int) -> Dictionary:
	var force: GameState.Force = state.forces[state.player_force]
	var ruler: GameState.Person = state.persons[force.ruler]
	var commander: GameState.Person = state.persons[unit.officers[0]]
	var line := 0x1636 if order == 25 else 0x1660
	if envoy.status == 0:
		line -= 2 if envoy.female else 4
	elif Departure.senior_relative(envoy, ruler):
		line -= 1 if envoy.female else 3
	return {"type": "field_scheme_departure", "speaker": envoy.id, "force": force.id, "sound_id": 170,
		"text": _random_officer_line(state.rng, line, {0x03da: _person_name(_officer_name(commander))})}


static func discord_departure(state: GameState, envoy: GameState.Person, target: GameState.Person, origin: RefCounted) -> Dictionary:
	var owner: GameState.Force = state.forces[state.person_force(target.id)]
	var holder: GameState.Person = state.persons[state.forces[owner.parent_force].ruler]
	var ruler: GameState.Person = state.persons[state.forces[origin.owner].ruler]
	var line := 0x1642
	if envoy.status == 0:
		line -= 2 if envoy.female else 4
	elif Departure.senior_relative(envoy, ruler):
		line -= 1 if envoy.female else 3
	var target_site := state.building(target.location)
	if target_site == null:
		target_site = state.building(state.armies[target.location].source_city)
	var atoms := {0x03da: _person_name(_officer_name(target)), 0x04da: _person_name(_officer_name(holder)),
		0x3da8: place_name(state, target_site, 0x3da8)}
	return {"type": "discord_departure", "speaker": envoy.id, "force": origin.owner, "sound_id": 170,
		"text": _random_officer_line(state.rng, line, atoms)}


static func field_support_result(state: GameState, envoy: GameState.Person, unit: GameState.Army, reinforce: bool, succeeded: bool, square: Vector2i, added := 0, recovered := false) -> Array[Dictionary]:
	var force: int = state.forces[unit.owner].parent_force
	var commander: GameState.Person = state.persons[unit.officers[0]]
	var commander_name := _person_name(_officer_name(commander))
	var envoy_name := _person_name(_officer_name(envoy))
	var greeting := 0x297e if reinforce else 0x2971
	var arrival := _disposition_line(envoy, greeting)
	var soldier := _soldier(state)
	var response := (0x2987 if succeeded else 0x2988) if reinforce else (0x297d if not succeeded else (0x297b if commander.disposition == 0 else 0x297c))
	var color: int = state.forces[force].color
	var events: Array[Dictionary] = [
		{"type": "speech", "speaker": envoy.id, "military": unit.id, "color": color, "square": square,
			"text": _random_officer_line(state.rng, arrival, {0x02da: commander_name})},
		{"type": "speech", "speaker": soldier.id, "military": unit.id, "color": color, "square": square, "delay": 1.0,
			"text": _random_officer_line(state.rng, response, {0x02da: commander_name if reinforce else envoy_name})},
	]
	var atoms := {0x01da: commander_name, 0x02da: envoy_name}
	var line := (0x26e6 if succeeded else 0x26e9) if reinforce else (0x26e1 if succeeded else 0x26e4)
	if not reinforce and not succeeded:
		atoms = {0x01da: envoy_name, 0x02da: commander_name}
	events.append(_sabotage_report(_render_bytes(_source_text(line), atoms, []), force, square, 1))
	record_unit_values(events.back(), unit)
	if succeeded and not reinforce:
		_record_army_status(events.back(), unit)
	if added > 0:
		events.append(_sabotage_report(_render_bytes(_source_text(0x26e8), atoms, [unit.soldiers]), force, square, 2))
	if recovered:
		events.append(_sabotage_report(_render_bytes(_source_text(0x2712), atoms, []), force, square, 1))
		_record_army_status(events.back(), unit)
	return events


static func _disposition_line(speaker: GameState.Person, root: int) -> int:
	var branch := (0 if speaker.female else 4) + clampi(speaker.disposition, 0, 3)
	return root + branch + 1


static func _soldier(state: GameState) -> GameState.Person:
	for person: GameState.Person in state.persons.values():
		if person.character_key == 670:
			return person
	return null


static func transport_departure(state: GameState, army: GameState.Army) -> Dictionary:
	var leader: GameState.Person = state.persons[army.officers[0]]
	var ruler: GameState.Person = state.persons[state.forces[state.forces[army.owner].parent_force].ruler]
	var line := 0x16a1 if leader.status == 0 else (0x16a2 if Departure.senior_relative(leader, ruler) else 0x16a5)
	var raw := _source_text(line)
	var start := 6
	for variant in state.rng.randi_range(0, 2):
		start = raw.find(5, start) + 3
	var site := state.building(army.target_building)
	return {"type": "transport_departure", "speaker": leader.id, "force": army.owner, "sound_id": 19,
		"text": _render_bytes(raw, {0x3da7: place_name(state, site, 0x3da7), 0x3da8: place_name(state, site, 0x3da8)}, [], start)}


static func transport_arrival(state: GameState, army: GameState.Army, site: RefCounted) -> Dictionary:
	var name := _name("name_inline_prefix", site.name_code)
	var atoms := {0x3d9e: place_name(state, site, 0x3d9e), 0x3da7: name}
	var total: int = site.soldiers
	var added := mini(army.soldiers, (GameState.garrison_capacity(site)) - total)
	var dialog_atoms := {0x3d9e: _unit_name(_officer_name(state.persons[army.officers[0]])), 0x3da7: name}
	return {"type": "troop_transport_arrival", "force": state.forces[army.owner].parent_force, "square": site.cell, "messages": [
		{"type": "dialog", "text": _render_bytes(_source_text(0x1d13), dialog_atoms, [total + added, added]),
			"sound_path": "res://imported/development/sound_15.wav"},
		{"type": "report", "text": _render_bytes(_source_text(0x272e), atoms, [total + added]), "style": 1}]}


static func exploration_report(state: GameState, force: GameState.Force, site: int, officer: GameState.Person, funds: int, treasure := -1, discovered := -1) -> Dictionary:
	var building := CampaignLoader.exploration_site(state, site)
	var ruler: int = state.forces[force.parent_force].ruler
	var atoms := {0x01da: _person_name(_officer_name(officer)), 0x3d9e: place_name(state, building, 0x3d9e),
		0x1fc9: _person_name(_officer_name(state.persons[ruler]))}
	var messages: Array[Dictionary] = []
	var text: PackedByteArray
	if discovered >= 0:
		var found: GameState.Person = state.persons[discovered]
		atoms[0x02da] = _person_name(_officer_name(found))
		var raw := _source_text(0x18c4)
		text = _render_bytes(raw, atoms, [], 10 if officer.status == 0 else raw.find(5, 10) + 3)
	elif treasure >= 0:
		atoms[0x1543] = _name("name_inline_prefix", state.treasures[treasure].name_code)
		var illustration := 172 + (treasure if treasure in range(100) else 0)
		messages.append({"type": "dialog", "text": _render_bytes(_source_text(0x18c7), atoms, []),
			"still_id": illustration, "sound_id": 8})
		return {"type": "exploration_report", "force": force.id, "square": building.cell, "messages": messages}
	elif funds > 0:
		text = _render_bytes(_source_text(0x18c8), atoms, [funds])
	else:
		var raw := _source_text(0x18ce)
		messages.append({"type": "officer_dialogue", "speaker": officer.id, "force": force.id,
			"text": _officer_line(0x18ca if officer.status == 0 else 0x18cc, {})})
		text = _render_bytes(raw, atoms, [], 10 if officer.status == 0 else raw.find(5, 10) + 3)
	messages.append({"type": "dialog", "sound_path": "res://imported/messages/sound_27.wav", "text": text})
	return {"type": "exploration_report", "force": force.id, "square": building.cell, "messages": messages}


static func exploration_enlistment_report(state: GameState, person_id: int, force_id: int, recruited: bool) -> PackedByteArray:
	var atoms := {0x01da: _person_name(_officer_name(state.persons[person_id])),
		0x1fc7: _name("name_inline_prefix", state.force_name_bytes(force_id))}
	return _render_bytes(_source_text(0x18c5 if recruited else 0x18c6), atoms, [])


static func exploration_growth(state: GameState, officer: GameState.Person, owner: int, site: int) -> Dictionary:
	var error := MessagePool.ensure_loaded()
	if error != OK:
		return {"error": error}
	var name := _person_name(_officer_name(officer))
	var target := func(family: int, slot: int, field: int) -> Variant:
		return name if family == 0 and slot == 0 and field == 0xda else null
	var vm := San9MessageVM.new()
	var numbers: Array[int] = [3, 1, officer.politics]
	var notice := vm.prepare_with_entities(MessagePool.source, 7233, target, Callable(), state.rng.state, state.story_mode, numbers)
	var report := vm.prepare_with_entities(MessagePool.source, 10001, target, Callable(), state.rng.state, state.story_mode, numbers)
	return {"type": "officer_growth", "force": state.forces[owner].parent_force,
		"square": CampaignLoader.exploration_site(state, site).cell,
		"messages": [
			{"type": "dialog", "text": notice["display_bytes"], "sound_id": 5},
			{"type": "report", "text": report["display_bytes"], "style": 1}]}


static func acting_ruler(_state: GameState, force: GameState.Force, officer: GameState.Person, square: Vector2i) -> Dictionary:
	var atoms := {0x01da: _person_name(_officer_name(officer))}
	return {"type": "acting_ruler", "force": force.id, "square": square, "messages": [
		{"type": "dialog", "text": _render_bytes(_source_text(0x1c17), atoms, []), "sound_path": "res://imported/messages/sound_27.wav"},
		{"type": "report", "text": _render_bytes(_source_text(0x2753), atoms, []), "style": 1}]}


static func field_defection(state: GameState, former: GameState.Force, target: GameState.Force, officer: GameState.Person, square: Vector2i) -> Dictionary:
	var atoms := {0x01da: _person_name(_officer_name(officer)), 0x1fc7: _name("name_inline_prefix", state.force_name_bytes(target.id))}
	return {"type": "field_allegiance", "force": former.id, "square": square,
		"messages": [{"type": "dialog", "text": _render_bytes(_source_text(0x181f), atoms, []),
			"sound_path": "res://imported/messages/sound_27.wav"}]}


static func garrison_defected(state: GameState, former: GameState.Force, target: GameState.Force, site: RefCounted, commander: GameState.Person, followers: Array[int]) -> Dictionary:
	var place := _name("name_inline_prefix", site.name_code)
	var atoms := {0x1fc7: _name("name_inline_prefix", state.force_name_bytes(target.id)), 0x3d9f: place_name(state, site, 0x3d9f), 0x01e0: place}
	var messages: Array[Dictionary] = []
	if commander != null:
		atoms[0x01da] = _person_name(_officer_name(commander))
		var line := 0x17f0 + commander.disposition + (0 if commander.female else 4)
		messages.append({"type": "officer_dialogue", "speaker": commander.id, "force": former.id,
			"text": _random_officer_line(state.rng, line, atoms)})
	messages.append({"type": "dialog", "text": _render_bytes(_source_text(0x1821 if commander == null else 0x17f8), atoms, []),
		"sound_path": "res://imported/messages/sound_27.wav"})
	for id: int in followers.slice(1):
		atoms[0x01da] = _person_name(_officer_name(state.persons[id]))
		messages.append({"type": "dialog", "text": _render_bytes(_source_text(0x1820), atoms, []),
			"sound_path": "res://imported/messages/sound_27.wav"})
	return {"type": "garrison_defected", "force": former.id, "square": site.cell, "messages": messages}


static func imperial_succession(state: GameState, holder: GameState.Force, emperor: GameState.Person, square: Vector2i, supported: bool, has_loyalists: bool) -> Dictionary:
	var messages: Array[Dictionary] = []
	if holder.id == state.player_force:
		messages.append({"type": "officer_dialogue", "speaker": emperor.id, "force": -1,
			"text": imperial_text(state, 0x246f if supported else 0x2472, holder, emperor)})
	var notices := [0x2470, 0x246c] if supported else [0x2473]
	if has_loyalists:
		notices.append(0x2471 if supported else 0x2474)
	for id in notices:
		messages.append({"type": "dialog", "text": imperial_text(state, id, holder, emperor),
			"sound_path": "res://imported/messages/sound_27.wav"})
	return {"type": "imperial_succession", "force": holder.id, "square": square, "supported": supported, "messages": messages}


static func officer_death(state: GameState, person: GameState.Person, site: RefCounted, square: Vector2i) -> Dictionary:
	var army: GameState.Army = state.armies.get(person.location)
	var owner: GameState.Force = state.forces.get(army.owner if army != null else site.owner)
	var force_id := owner.parent_force if owner != null else -1
	var atoms := {0x01da: _person_name(_officer_name(person)), 0x3d9e: place_name(state, site, 0x3d9e)}
	if owner != null:
		atoms[0x1fc7] = _name("name_inline_prefix", state.force_name_bytes(force_id))
	var text: PackedByteArray
	match person.status:
		4:
			text = _render(0x1cf7, atoms)
		5:
			text = _render(0x1cf8, atoms)
		_:
			# The first branch includes a named subordinate district.
			_load_messages()
			var raw := String(_messages[str(0x1c19)])
			var branches := raw.split("050505")
			text = _render_bytes(String(branches[1]).hex_decode(), atoms, [])
	return {"type": "officer_death", "force": force_id, "square": square, "messages": [
		{"type": "dialog", "text": text, "sound_path": "res://imported/messages/sound_27.wav"}]}


static func battle_death(person: GameState.Person, force: int, square: Vector2i, arrow := false) -> Array[Dictionary]:
	var text := _render_bytes(_source_text(0x279e if arrow else 0x279f), {0x01da: _person_name(_officer_name(person))}, [])
	return [_sabotage_report(text, force, square, 1),
		{"type": "officer_death", "force": force, "officer": person.id, "square": square, "messages": [
			{"type": "dialog", "text": text, "sound_path": "res://imported/messages/sound_169.wav"}]}]


static func duel_opening(state: GameState, attacker: GameState.Army, defender: GameState.Army,
		duel: Dictionary, visible: bool) -> Array[Dictionary]:
	var events: Array[Dictionary] = []
	var left_force: int = state.forces[attacker.owner].parent_force
	var right_force: int = state.forces[defender.owner].parent_force
	var square := defender.position / 5
	if visible:
		var initial: Vector2i = duel["bouts"][0]["officers"]
		var challenger := _person_name(_officer_name(state.persons[initial.x]))
		var opponent := _person_name(_officer_name(state.persons[initial.y]))
		var friendly := _is_controlled(state, attacker.owner)
		var challenge := _render_bytes(_source_text(0x26f7 if friendly else 0x276c), {
			0x01da: challenger if friendly else opponent, 0x02da: opponent if friendly else challenger,
			0x1fc7: _name("name_inline_prefix", state.force_name_bytes(right_force if friendly else left_force))}, [])
		events.append(_tactic_activation(attacker, 41))
		events.append(_sabotage_report(challenge, left_force if friendly else right_force, attacker.position / 5 if friendly else square, 1))
		var atoms := {0x01da: challenger,
			0x02da: _person_name(state.force_name_bytes(left_force)),
			0x03da: opponent,
			0x04da: _person_name(state.force_name_bytes(right_force))}
		events.append(_duel_notice(square, left_force, atoms))
		events.append({"type": "duel_closeup", "square": square, "duel": duel, "army": attacker.id, "defender": defender.id})
	for bout: Dictionary in duel["bouts"]:
		var people: Vector2i = bout["officers"]
		var loser := int(bout["losing_side"])
		var winner := 1 - loser
		var winning_name := _person_name(_officer_name(state.persons[people[winner]]))
		var losing_name := _person_name(_officer_name(state.persons[people[loser]]))
		var owners := [attacker.owner, defender.owner]
		var forces := [left_force, right_force]
		if _is_controlled(state, owners[winner]):
			var text := _render_bytes(_source_text(0x2772), {0x01da: winning_name, 0x02da: losing_name}, [])
			events.append(_sabotage_report(text, forces[winner], square, 1))
		if _is_controlled(state, owners[loser]):
			var text := _render_bytes(_source_text(0x2773), {0x01da: losing_name, 0x02da: winning_name}, [])
			events.append(_sabotage_report(text, forces[loser], square, 1))
	return events


static func duel_capture(state: GameState, person: GameState.Person, loser: GameState.Army, victor: GameState.Army) -> Array[Dictionary]:
	var events: Array[Dictionary] = []
	var winner: int = state.forces[victor.owner].parent_force
	var name := _person_name(_officer_name(person))
	if _is_controlled(state, loser.owner):
		var text := _render_bytes(_source_text(0x26f9), {0x01da: name, 0x1fc7: _person_name(state.force_name_bytes(winner))}, [])
		events.append(_sabotage_report(text, state.forces[loser.owner].parent_force, loser.position / 5, 1))
	elif _is_controlled(state, victor.owner):
		var text := _render_bytes(_source_text(0x2784), {0x01da: name}, [])
		events.append(_sabotage_report(text, winner, loser.position / 5, 1))
	return events


static func scripted_duel_notice(state: GameState, square: Vector2i, officers: Vector2i, forces: Vector2i) -> Dictionary:
	var atoms := {0x01da: _person_name(_officer_name(state.persons[officers.x])),
		0x02da: _person_name(state.force_name_bytes(forces.x)),
		0x03da: _person_name(_officer_name(state.persons[officers.y])),
		0x04da: _person_name(state.force_name_bytes(forces.y))}
	return _duel_notice(square, forces.x, atoms)


static func _duel_notice(square: Vector2i, force_id: int, atoms: Dictionary) -> Dictionary:
	return {"type": "duel_notice", "square": square, "force": force_id, "messages": [
		{"type": "dialog", "text": _render_bytes(_source_text(0x1bdd), atoms, []), "sound_path": ""}]}


static func duel_death(person: GameState.Person, force: int, square: Vector2i) -> Array[Dictionary]:
	var atoms := {0x01da: _person_name(_officer_name(person))}
	return [_sabotage_report(_render_bytes(_source_text(0x279d), atoms, []), force, square, 1),
		{"type": "officer_death", "force": force, "officer": person.id, "square": square, "messages": [
			{"type": "dialog", "text": _render_bytes(_source_text(0x1bff), atoms, []),
				"sound_path": "res://imported/messages/sound_169.wav"}]}]


static func duel_rescued(person: GameState.Person, army: GameState.Army) -> Dictionary:
	var text := _render_bytes(_source_text(0x26f8), {0x01da: _person_name(_officer_name(person))}, [])
	return _sabotage_report(text, army.owner, army.position / 5, 1)


static func duel_morale(state: GameState, army: GameState.Army, increased: bool) -> Dictionary:
	var text := _render_bytes(_source_text(0x26e3 if increased else 0x26e5),
		{0x3379: _battle_unit_name(state, army)}, [army.morale])
	return _sabotage_report(text, army.owner, army.position / 5, 1)


static func ruler_death(person: GameState.Person, force: int, square: Vector2i) -> Dictionary:
	var text := _render_bytes(_source_text(0x1c18), {0x01da: _person_name(_officer_name(person))}, [])
	return {"type": "officer_death", "force": force, "officer": person.id, "square": square, "messages": [
		{"type": "dialog", "text": text, "sound_path": "res://imported/messages/sound_27.wav"}]}


static func succession_prompt(state: GameState, force_id: int) -> PackedByteArray:
	return _render_bytes(_source_text(0x1c0f), {0x1fc7: _name("name_inline_prefix", state.force_name_bytes(force_id))}, [])


static func ruler_succeeded(state: GameState, force: GameState.Force, former: GameState.Person, successor: GameState.Person, square: Vector2i) -> Dictionary:
	var atoms := {0x01da: _person_name(_officer_name(successor)), 0x02da: _person_name(_officer_name(former))}
	var line := 0x1c12 + (0 if successor.female else 2) + (1 if successor.disposition >= 2 else 0)
	var speech := _random_officer_line(state.rng, line, atoms)
	return {"type": "ruler_succeeded", "force": force.id, "square": square, "successor": successor.id, "messages": [
		{"type": "officer_dialogue", "speaker": successor.id, "force": force.id, "text": speech},
		{"type": "dialog", "text": _render_bytes(_source_text(0x1c16), atoms, []), "sound_path": "res://imported/messages/sound_27.wav"},
		{"type": "report", "text": _render_bytes(_source_text(0x2708), atoms, []), "style": 1}]}


static func officer_comes_of_age(state: GameState, force: GameState.Force, officer: GameState.Person, square: Vector2i) -> Dictionary:
	var ruler: GameState.Person = state.persons[force.ruler]
	var ruler_name := _person_name(_officer_name(ruler))
	var newcomer_name := _person_name(_officer_name(officer))
	var speech_names := {0x01da: newcomer_name, 0x01db: _person_name(officer.surname_code)}
	return {"type": "officer_comes_of_age", "force": force.id, "square": square, "officer": officer.id, "messages": [
		{"type": "dialog", "text": _render_bytes(_source_text(0x1850), {0x01da: ruler_name, 0x02da: newcomer_name}, []),
			"sound_path": "res://imported/messages/sound_27.wav"},
		{"type": "officer_dialogue", "speaker": officer.id, "force": force.id,
			"text": _random_officer_line(state.rng, 0x17fe + officer.disposition, speech_names)},
		{"type": "report", "text": _render_bytes(_source_text(0x1802), {0x01da: newcomer_name, 0x02da: ruler_name}, []), "style": 1}]}


static func officer_reward(state: GameState, plan: Dictionary) -> Dictionary:
	var person: GameState.Person = state.persons[plan["people"][0]]
	var ruler: GameState.Person = state.persons[state.forces[plan["force"]].ruler]
	var affinity := int(plan["loyalty"][person.id])
	var senior := Departure.senior_relative(person, ruler)
	var line := 0x1619
	if affinity <= 75 or person.honor <= 5:
		line = (0x160f if senior else 0x1612) + (0 if person.female else (5 if senior else 5)) + int(affinity > 75)
	elif senior:
		line = 0x1611 if person.female else 0x1616
	var rng := RandomNumberGenerator.new()
	rng.state = state.rng.state
	var atoms := {0x01da: _person_name(_officer_name(person)), 0x02da: _person_name(_officer_name(ruler))}
	var speech := _random_officer_line(rng, line, atoms)
	var increase := Reward.gain(affinity, person.honor)
	var count: int = plan["people"].size()
	var raw := _source_text(0x16e3)
	var report_start := 9 if count == 1 else raw.find(5, 9) + 3
	return {"error": OK, "rng_after": rng.state, "messages": [
		{"type": "person", "speaker": person.id, "force": plan["force"], "sound_id": 170, "text": speech},
		{"type": "report", "sound_id": 5, "text": _render_bytes(raw, atoms, [count, count - 1, affinity + increase, increase], report_start)}]}


static func treasure_assignment(state: GameState, plan: Dictionary) -> Dictionary:
	var candidate := GameState.from_snapshot(state.to_snapshot())
	var result := TreasureAssignment.apply(candidate, plan)
	if result["error"] != OK:
		return result
	var force_id: int = plan["force"]
	var officer: GameState.Person = state.persons[result["person"]]
	var ruler: GameState.Person = state.persons[state.forces[force_id].ruler]
	var item: GameState.Treasure = state.treasures[plan["item"]]
	var confiscate: bool = plan["confiscate"]
	var previous: int = result["loyalty_before"]
	var current: int = result["loyalty_after"]
	var atoms := {0x01da: _person_name(_officer_name(officer)), 0x02da: _person_name(_officer_name(ruler)),
		0x1543: _trim(item.name_code)}
	var line := _treasure_reaction(officer, ruler, confiscate, previous >= 95)
	var speech := _random_officer_line(candidate.rng, line, atoms)
	var messages: Array[Dictionary] = [
		{"type": "person", "speaker": officer.id, "force": force_id, "sound_id": 170, "text": speech},
		{"type": "report", "sound_id": 170, "text": _render_bytes(_source_text(0x15c7 if confiscate else 0x15c6), atoms, [])}]
	if officer.status != 4 and current != previous:
		if previous <= 100 and current <= 100:
			var loyalty_line := 0x1c08 if current > previous else 0x1c09
			messages.append({"type": "report", "sound_id": 5 if current > previous else 6,
				"text": _render_bytes(_source_text(loyalty_line), atoms, [current, absi(current - previous)])})
		elif current < previous:
			messages.append({"type": "report", "sound_id": 6, "text": _render_bytes(_source_text(0x1cef),
				{0x01da: atoms[0x02da], 0x02da: atoms[0x01da]}, [])})
	return {"error": OK, "rng_after": candidate.rng.state, "messages": messages}


static func _treasure_reaction(officer: GameState.Person, ruler: GameState.Person, confiscate: bool, loyal: bool) -> int:
	if officer.status == 4:
		# The three prisoner response records contain identical source variants.
		return 0x169d
	var senior := Departure.senior_relative(officer, ruler)
	if confiscate:
		if senior:
			return (0x15a7 if loyal else 0x15a9) + int(not officer.female)
		return 0x15ab if loyal else 0x15ac
	if senior:
		return (0x15a0 if loyal else 0x15a2) + int(not officer.female)
	return 0x15a4 if loyal else 0x15a5


static func _random_officer_line(rng: RandomNumberGenerator, line: int, atoms: Dictionary) -> PackedByteArray:
	var raw := _source_text(line)
	var start := 6
	for variant in rng.randi_range(0, raw[5] - 49):
		start = raw.find(5, start) + 3
	return _render_bytes(raw, atoms, [], start)


static func advisor_appointment(state: GameState, plan: Dictionary) -> Dictionary:
	var force: GameState.Force = state.forces[plan["force"]]
	var next: GameState.Person = state.persons[plan["person"]]
	var previous := Advisor.current(state, force)
	var ruler: GameState.Person = state.persons[force.ruler]
	var rng := RandomNumberGenerator.new()
	rng.state = state.rng.state
	var penalty := Advisor.loyalty_penalty(next, previous, rng)
	var atoms := {0x01da: _person_name(_officer_name(next)), 0x03da: _person_name(_officer_name(next)),
		0x1fc7: _name("name_inline_prefix", state.force_name_bytes(force.id))}
	var line := 0x1590 if next.effective_intelligence >= 95 else (0x1591 if next.effective_intelligence >= 90 else 0x1592)
	if Departure.senior_relative(next, ruler):
		line = (0x158c if next.female else 0x158e) + int(next.effective_intelligence < 90)
	var messages: Array[Dictionary] = [{"type": "person", "speaker": next.id, "force": force.id,
		"sound_id": 170, "text": _random_officer_line(rng, line, atoms)}]
	if previous != null:
		var senior := Departure.senior_relative(previous, ruler)
		if next.effective_intelligence > previous.effective_intelligence:
			line = 0x1594 if senior else (0x1596 if previous.female else 0x1598)
			line += int(Departure.senior_relative(previous, next))
		else:
			line = (0x159b if previous.female else 0x159c) if senior else 0x159d
		messages.append({"type": "person", "speaker": previous.id, "force": force.id,
			"sound_id": 170, "text": _random_officer_line(rng, line, atoms)})
	messages.append({"type": "report", "sound_id": 27, "text": _render_bytes(_source_text(0x159e), atoms, [])})
	return {"error": OK, "penalty": penalty, "rng_after": rng.state, "messages": messages}


static func rank_appointments(state: GameState, plan: Dictionary) -> Dictionary:
	var force_id: int = plan["force"]
	var atoms := {0x1fc7: _name("name_inline_prefix", state.force_name_bytes(force_id))}
	var messages: Array[Dictionary] = [{"type": "report", "sound_id": 27, "text": _render_bytes(_source_text(0x15c4), atoms, [])}]
	for person: int in plan["ranks"]:
		if Ranks.wage_change(state, state.persons[person].rank, plan["ranks"][person]) < 0:
			messages.append({"type": "report", "sound_id": 27, "text": _render_bytes(_source_text(0x15c5), {}, [])})
			break
	return {"error": OK, "rng_after": state.rng.state, "messages": messages}


static func audience_notice(state: GameState, event: Dictionary, accepted := false) -> PackedByteArray:
	var visitor: GameState.Person = state.persons[event["officer"]]
	var host: GameState.Person = state.persons[event["commander"]]
	var atoms := {0x01da: _person_name(_officer_name(visitor)), 0x02da: _person_name(_officer_name(host)),
		0x1fc7: _name("name_inline_prefix", state.force_name_bytes(event["force"]))}
	return _render(0x181e if accepted else 0x17f9, atoms)


static func audience_line(state: GameState, text_id: int, speaker: GameState.Person, listener: GameState.Person, force_id: int) -> PackedByteArray:
	var direct := speaker.parent == listener.id or listener.parent == speaker.id
	var sibling := speaker.parent >= 0 and speaker.parent == listener.parent
	var related := speaker.kinship_group >= 0 and speaker.kinship_group == listener.kinship_group
	var senior := Departure.senior_relative(speaker, listener)
	var distance := Affinity.compatibility_distance(speaker.compatibility, listener.compatibility)
	var branch: int
	match text_id:
		0x182c:
			if direct or sibling:
				branch = (0 if direct else 3) + (0 if senior else (1 if listener.female else 2))
			elif related:
				branch = 6 if senior else 7
			else:
				branch = 8 if speaker.female else (17 if speaker.character_key == 1 else 18)
			if (direct or sibling or related) and not speaker.female:
				branch += 9
		0x1838, 0x1843:
			if direct:
				branch = 0 if senior else (1 if listener.female else 2)
			elif related:
				branch = 3 if senior else 4
			else:
				branch = 5
			if not speaker.female:
				branch += 6
		0x1810:
			if direct or related:
				branch = (0 if direct else 2) + (0 if senior else 1)
			else:
				branch = 4 if distance <= 5 else 5 if speaker.honor <= 5 else 6 if distance <= 23 else 7
			if not speaker.female:
				branch += 8
		0x1804:
			if direct or related:
				branch = (0 if direct else 2) + (0 if senior else 1) + (0 if speaker.female else 8)
			else:
				branch = 4 if distance <= 5 else 5 if distance <= 13 else 6 if distance <= 23 else 7
				if not speaker.female:
					branch = 12 if speaker.character_key == 1 else branch + 9
	_load_messages()
	var variants: Array = _trap_dialogues[str(text_id)][branch]
	var text := String(variants[state.rng.randi_range(0, variants.size() - 1)])
	text = text.replace("0201da", _person_name(_officer_name(speaker)).hex_encode())
	text = text.replace("0202da", _person_name(_officer_name(listener)).hex_encode())
	text = text.replace("021fc7", _name("name_inline_prefix", state.force_name_bytes(force_id)).hex_encode())
	return text.hex_decode() + PackedByteArray([0])


static func army_defeat(state: GameState, army: GameState.Army, victor: RefCounted) -> Dictionary:
	var loser_force: int = state.forces[army.owner].parent_force
	var victor_force: int = state.forces[victor.owner].parent_force
	var controlled_loser: bool = loser_force == state.player_force or (state.forces[loser_force].relation_flags & 1) != 0
	var controlled_victor: bool = victor_force == state.player_force or (state.forces[victor_force].relation_flags & 1) != 0
	var id := 0x2709 if controlled_loser else (0x2771 if controlled_victor else 0x270a)
	var loser_name := _officer_name(state.persons[army.officers[0]])
	var military_name := _unit_name(loser_name)
	if controlled_victor:
		military_name = _battle_unit_name(state, victor)
	var text := _render(id, {
		0x3379: military_name,
		0x1fc7: _name("name_inline_prefix", state.force_name_bytes(loser_force)),
		0x01da: _person_name(loser_name),
	})
	return {"type": "report", "text": text, "style": 1 if controlled_loser or controlled_victor else 2,
		"force": victor_force if controlled_victor else loser_force, "square": army.position / 5}


static func defeated_army_speech(state: GameState, army: GameState.Army) -> Dictionary:
	var officer: GameState.Person = state.persons[army.officers[0]]
	var demeanor := officer.disposition if officer.disposition in range(3) else 3
	var leaf := 0x2b62 + demeanor + (0 if officer.female else 4)
	var lines := _closeup_variants(leaf, {})
	var voice := RandomNumberGenerator.new()
	voice.state = state.rng.state
	var force: GameState.Force = state.forces[state.forces[army.owner].parent_force]
	return {"type": "speech", "military": army.id, "speaker": officer.id, "color": force.color,
		"square": army.position / 5, "subcell": army.position, "text": (lines[voice.randi_range(0, lines.size() - 1)] + "00").hex_decode()}


static func army_disbanded(state: GameState, army: GameState.Army) -> Dictionary:
	var force: GameState.Force = state.forces[army.owner]
	var controlled := force.id == state.player_force or (force.relation_flags & 1) != 0
	var id := 0x26ff if army.morale == 0 else (0x2709 if controlled else 0x270a)
	var text := _render(id, {
		0x3379: _unit_name(_officer_name(state.persons[army.officers[0]])),
		0x1fc7: _name("name_inline_prefix", state.force_name_bytes(force.parent_force)),
	})
	return {"type": "report", "text": text, "style": 1 if army.morale == 0 or controlled else 2,
		"force": force.parent_force if army.morale == 0 or controlled else -1, "square": army.position / 5}


static func stone_disorder(state: GameState, army: GameState.Army) -> Array[Dictionary]:
	return confusion_feedback(state, army)


static func confusion_feedback(state: GameState, unit: RefCounted, source_force := -1) -> Array[Dictionary]:
	var events: Array[Dictionary] = [map_tactic_effect(unit, Disorder.TACTIC)]
	if _is_controlled(state, unit.owner) or (source_force >= 0 and _is_controlled(state, source_force)):
		var mobile := unit is GameState.Army
		var name_atom := 0x3379 if mobile else 0x3d9f
		var text := _render(0x26fa if mobile else 0x270f, {name_atom: _battle_unit_name(state, unit, not mobile)})
		events.append(_sabotage_report(text, state.forces[unit.owner].parent_force, _battle_square(unit), 1))
	return events


static func tactic_learned(state: GameState, unit: RefCounted, officer: GameState.Person, tactic: int) -> Dictionary:
	var name := String(Definitions.new(state.scenario_id).tactic_names[tactic]).hex_decode()
	var atoms := {0x01da: _person_name(_officer_name(officer)), 0x4761: _trim(name)}
	var force: int = state.forces[unit.owner].parent_force
	var square := _battle_square(unit)
	if not _is_controlled(state, unit.owner):
		return _remote_report(_render_bytes(_source_text(0x270e), atoms, []), force, square, [_battle_unit_id(unit)])
	return {"type": "tactic_learned", "force": force, "square": square, "messages": [
		{"type": "dialog", "text": _render_bytes(_source_text(0x1c40), atoms, []), "sound_path": "res://imported/messages/sound_27.wav"},
		{"type": "report", "text": _render_bytes(_source_text(0x270d), atoms, []), "style": 1}]}


static func _battle_ability_growth(state: GameState, unit: RefCounted, officer: GameState.Person, ability: int, value: int) -> Dictionary:
	var atoms := {0x01da: _person_name(_officer_name(officer))}
	var numbers: Array[int] = [ability, 1, value]
	var opening := _source_text(0x1c41)
	var report := _source_text(0x2711)
	var branch := "0505040265043d3%d" % ability
	return {"type": "officer_growth", "force": state.forces[unit.owner].parent_force, "square": _battle_square(unit),
		"messages": [
			{"type": "dialog", "text": _render_bytes(opening, atoms, numbers, (opening.hex_encode().find(branch) + branch.length()) / 2)},
			{"type": "report", "text": _render_bytes(report, atoms, numbers, (report.hex_encode().find(branch) + branch.length()) / 2), "style": 1}]}


static func army_routed(state: GameState, army: GameState.Army, enemy_owner: int) -> Dictionary:
	var visible := _is_controlled(state, army.owner) or _is_controlled(state, enemy_owner)
	var text := _render(0x2710 if visible else 0x273d, {0x3379: _unit_name(_officer_name(state.persons[army.officers[0]]))})
	var force: int = state.forces[army.owner].parent_force
	var report := _sabotage_report(text, force, army.position / 5, 1) if visible else _remote_report(text, force, army.position / 5, [army.id])
	_record_army_status(report, army)
	return report


static func field_scheme(state: GameState, actor: GameState.Person, target: GameState.Army, attacker: int, order: int, success: bool, morale_loss: int) -> Array[Dictionary]:
	var events: Array[Dictionary] = []
	var defender: int = state.forces[target.owner].parent_force
	var sent := _is_controlled(state, attacker)
	var received := _is_controlled(state, defender)
	var enemy: GameState.Person = state.persons[target.officers[0]]
	var square := target.position / 5
	var false_report := order == 25
	var atoms := {0x01da: _person_name(_officer_name(actor)), 0x02da: _person_name(_officer_name(enemy)),
		0x1fc7: _name("name_inline_prefix", state.force_name_bytes(defender if sent else attacker))}
	var text := PackedByteArray()
	if success:
		if false_report:
			if sent or received:
				var city_name := _name("name_inline_prefix", state.building(target.source_city).name_code)
				var speech := _trap_speech(state, 0x293b, enemy, actor, PackedByteArray(), target.id, defender, square, city_name)
				events.append(speech)
				text = _render(0x26c4, {0x01da: atoms[0x02da]})
		else:
			if sent or received:
				events.append(_trap_speech(state, 0x295f, enemy, actor, PackedByteArray(), target.id, defender, square))
				text = _render(0x26eb if sent else 0x26ec, atoms)
			else:
				atoms[0x01da] = atoms[0x02da]
				atoms[0x1fc7] = _name("name_inline_prefix", state.force_name_bytes(defender))
				text = _render(0x26ed, atoms)
	elif sent or received:
		var response := (0x2944 if false_report else 0x2968)
		if target.formation == 7:
			response = 0x294d if false_report else 0x29f0
		events.append(_trap_speech(state, response, enemy, actor, PackedByteArray(), target.id, defender, square))
		if sent:
			text = _render(0x26c6 if false_report else 0x26ee, atoms)
		else:
			atoms[0x01da] = atoms[0x02da]
			text = _render(0x26c7 if false_report else 0x2786, atoms)
	if not text.is_empty():
		events.append(_sabotage_report(text, attacker if sent else defender, square, 1) if sent or received
			else _remote_report(text, defender, square, [target.id]))
		if success:
			_record_army_status(events.back(), target)
	if morale_loss > 0 and (sent or received):
		var army_name := _unit_name(_officer_name(enemy))
		events.append(_sabotage_report(_render(0x26e5, {0x3379: army_name}, [target.morale]), defender, square, 1))
		record_unit_values(events.back(), target)
	return events


static func record_unit_values(event: Dictionary, unit: RefCounted, soldiers := -1) -> void:
	# Freeze this exchange, not the final army state after any later counterattacks.
	var values: Dictionary = event.get_or_add("unit_values", {})
	values[_battle_unit_id(unit)] = Vector2i(unit.soldiers if soldiers < 0 else soldiers, unit.morale)


static func _record_army_status(report: Dictionary, unit: GameState.Army) -> void:
	# Another mission can change the same unit again before the day commits.
	report["army_status"] = {"army": unit.id, "position": unit.position, "military_status": unit.military_status}


static func ai_field_reinforcements(state: GameState, unit: GameState.Army, square: Vector2i, recovered: bool) -> Dictionary:
	var force: int = state.forces[unit.owner].parent_force
	var commander: GameState.Person = state.persons[unit.officers[0]]
	var text := _render(0x26e7, {0x01da: _person_name(_officer_name(commander)),
		0x1fc7: _name("name_inline_prefix", state.force_name_bytes(force))})
	var report := _remote_report(text, force, square, [unit.id])
	record_unit_values(report, unit)
	if recovered:
		_record_army_status(report, unit)
	return report


static func ai_field_encouragement(state: GameState, unit: GameState.Army) -> Dictionary:
	var force: int = state.forces[unit.owner].parent_force
	var commander: GameState.Person = state.persons[unit.officers[0]]
	var text := _render(0x26e2, {0x01da: _person_name(_officer_name(commander)),
		0x1fc7: _name("name_inline_prefix", state.force_name_bytes(force))})
	var report := _remote_report(text, force, unit.position / 5, [unit.id])
	record_unit_values(report, unit)
	_record_army_status(report, unit)
	return report


static func army_recovered(state: GameState, army: GameState.Army) -> Dictionary:
	var atoms := {0x01da: _person_name(_officer_name(state.persons[army.officers[0]]))}
	return {"type": "army_recovered", "force": state.forces[army.owner].parent_force, "recovered_location": army.id,
		"square": army.position / 5, "messages": [
			{"type": "dialog", "text": _render(0x1c42, atoms), "sound_path": "res://imported/messages/sound_27.wav"},
			{"type": "report", "text": _render(0x2712, atoms), "style": 1}]}


static func encouragement_expired(state: GameState, army: GameState.Army, force: int, lost: int) -> Array[Dictionary]:
	var commander: GameState.Person = state.persons[army.officers[0]]
	var name := _person_name(_officer_name(commander))
	var square := army.position / 5
	var ended := _render_bytes(_source_text(0x2716), {0x01da: name}, [])
	var reports: Array[Dictionary] = [_sabotage_report(ended, force, square, 1)]
	reports[0]["recovered_location"] = army.id
	record_unit_values(reports[0], army)
	if lost > 0:
		var morale := _render(0x26e5, {0x3379: _battle_unit_name(state, army)}, [army.morale, lost])
		reports.append(_sabotage_report(morale, force, square, 1))
	return reports


static func garrison_recovered(state: GameState, garrison: RefCounted) -> Dictionary:
	var atoms := {0x3379: _battle_unit_name(state, garrison), 0x3d9f: _battle_unit_name(state, garrison, true)}
	var report := _sabotage_report(_render(0x2713, atoms), state.forces[garrison.owner].parent_force, garrison.cell, 1)
	report["recovered_location"] = _battle_unit_id(garrison)
	return report


static func _is_controlled(state: GameState, owner: int) -> bool:
	var force: GameState.Force = state.forces[owner]
	return force.id == state.player_force or (force.relation_flags & 1) != 0


static func weapon_tactic(state: GameState, terrain: RefCounted, source: RefCounted, target: RefCounted, result: Dictionary) -> Array[Dictionary]:
	var report := _tactic_report(state, source, target, result)
	var growth := tactic_growth_feedback(state, source, target, result)
	if report["style"] == 2:
		report["battle_actors"] = report["report_subjects"]
		record_unit_values(report, target, result["remaining_soldiers"])
		growth.push_front(report)
		return growth
	var events: Array[Dictionary] = [_tactic_activation(source, result["tactic"]), report]
	var source_force: int = state.forces[source.owner].parent_force
	var target_force: int = state.forces[target.owner].parent_force
	var tactic_names: Array = Definitions.new(state.scenario_id).tactic_names
	var tactic_name := String(tactic_names[int(result["tactic"])]).hex_decode()
	var joined_names := {}
	for id: int in result.get("joined_tactics", {}):
		joined_names[id] = String(tactic_names[int(result["joined_tactics"][id])]).hex_decode()
	var scene := {"attacker": _closeup_side(state, terrain, source, source_force),
		"defender": _closeup_side(state, terrain, target, target_force), "contact": _close_contact(state, terrain, source, target),
		"tactic": result["tactic"], "tactic_name": _trim(tactic_name), "result": result,
		"opening_speech": _closeup_opening_speech(state, source_force, target, result, tactic_name, joined_names),
		"reaction_speech": _closeup_reaction_speech(state, source, target, source_force, target_force, result, tactic_name)}
	for id: int in result.get("joined", []):
		var participant := _person_name(_officer_name(state.persons[id]))
		var text := _render(0x26f5, {0x01da: participant, 0x4761: _trim(joined_names.get(id, tactic_name))})
		events.append(_sabotage_report(text, source_force, _battle_square(source), 1))
	# The activation and every participant's report precede the close-up.
	events.back()["closeup"] = scene
	events.back()["battle_actors"] = [_battle_unit_id(source), _battle_unit_id(target)]
	var hit: Dictionary = result.get("officer_hit", {})
	var follow_up: PackedByteArray
	var defender := int(result["defending_officer"])
	if int(result["reported_casualties"]) < 10 and defender >= 0:
		follow_up = _render(0x26f6, {0x01da: _person_name(_officer_name(state.persons[defender]))})
	else:
		follow_up = _render(0x2750, {0x3379: _battle_unit_name(state, target)}, [int(result["reported_casualties"])])
	events.append(_sabotage_report(follow_up, target_force, _battle_square(target), 1))
	record_unit_values(events.back(), target, result["remaining_soldiers"])
	if hit.has("reported_health"):
		var defender_person: GameState.Person = state.persons[hit["officer"]]
		var shooter: GameState.Person = state.persons[result["officer"]]
		var opening := _source_text(0x1a1f).hex_encode().substr(12).split("050505", false)
		var reaction_id := 0x1a20 if int(hit["injury"]) == 7 else 0x1a21 if int(hit["injury"]) == 4 else 0x1a22
		var reaction := _source_text(reaction_id).hex_encode()
		var disposition := defender_person.disposition
		var gate := "050504020191043d3%d" % disposition
		var at := reaction.rfind("050505", reaction.length() - 7) + 6 if disposition == 3 else reaction.find(gate) + gate.length()
		var line := reaction.substr(at, reaction.find("050505", at) - at)
		scene["arrow_speech"] = [
			_closeup_speech(state, shooter, source_force, Array(opening)),
			_closeup_speech(state, defender_person, target_force, [line]),
		]
		var defending_player := _is_controlled(state, target.owner)
		var severity := "adabb6cb" if int(hit["reported_health"]) >= 5 else "bbb4b6cb"
		var raw := _source_text(0x26f1 if defending_player else 0x2787).hex_encode().replace("0279", severity).hex_decode()
		var shooter_name := _person_name(_officer_name(state.persons[result["officer"]]))
		var target_name := _person_name(_officer_name(defender_person))
		var text := _render_bytes(raw, {0x01da: target_name if defending_player else shooter_name,
			0x02da: shooter_name if defending_player else target_name}, [])
		events.append(_sabotage_report(text, target_force if defending_player else source_force, _battle_square(source), 1))
		if hit["died"]:
			events.append_array(battle_death(defender_person, target_force, _battle_square(target), true))
	events.append_array(growth)
	return events


static func tactic_growth_feedback(state: GameState, source: RefCounted, target: RefCounted, result: Dictionary) -> Array[Dictionary]:
	var events: Array[Dictionary] = []
	for id: int in result.get("target_learned", []):
		events.append(tactic_learned(state, target, state.persons[id], result["lesson"]))
	if result.has("ability_growth") and _is_controlled(state, source.owner):
		var gain: Vector3i = result["ability_growth"]
		events.append(_battle_ability_growth(state, source, state.persons[gain.x], gain.y, gain.z))
	for id: int in result.get("source_learned", []):
		events.append(tactic_learned(state, source, state.persons[id], result["lesson"]))
	return events


static func arrow_ambush(state: GameState, terrain: RefCounted, garrison: RefCounted, target: GameState.Army, shooter: int, lines: Array) -> Dictionary:
	var source_force: int = state.forces[garrison.owner].parent_force
	var target_force: int = state.forces[target.owner].parent_force
	var volleys := Array(_source_text(0x1a1f).hex_encode().substr(12).split("050505", false))
	var cue := _closeup_speech(state, state.persons[shooter], source_force, volleys)
	var speeches: Array[Dictionary] = []
	for line: Dictionary in lines:
		var bytes: PackedByteArray = line["text"]
		speeches.append(_closeup_speech(state, state.persons[line["speaker"]], line["force"], [_trim(bytes).hex_encode()]))
	return {"type": "weapon_cinematic", "closeup": {"tactic": 9, "tactic_name": PackedByteArray(),
		"attacker": _closeup_side(state, terrain, garrison, source_force), "defender": _closeup_side(state, terrain, target, target_force),
		"contact": _close_contact(state, terrain, garrison, target), "result": {"effective": false},
		"scripted_arrow": true, "opening_speech": [], "arrow_speech": [cue, speeches.pop_front()], "reaction_speech": speeches}}


static func _closeup_opening_speech(state: GameState, force: int, target: RefCounted,
		result: Dictionary, tactic_name: PackedByteArray, joined_names := {}) -> Array[Dictionary]:
	var group: Array = [result["officer"]]
	group.append_array(result.get("joined", []))
	var enemy_id: int = target.officers[0] if target is GameState.Army else target.commander
	var enemy: GameState.Person = state.persons.get(enemy_id)
	var defensive_position := not target is GameState.Army or enemy == null or enemy.character_key == 670
	var enemy_name := _person_name(_officer_name(enemy)) if enemy != null else PackedByteArray()
	var force_name := _name("name_inline_prefix", state.force_name_bytes(force))
	var tactic := int(result["tactic"])
	var lines: Array[Dictionary] = []
	for i in mini(group.size(), 5):
		var officer: GameState.Person = state.persons[group[i]]
		var id: int = _battle_cry(tactic, officer, defensive_position) if i == 0 else LINKED_BATTLE_CRIES[i - 1] + int(not officer.female)
		var atoms := {0x01da: _person_name(_officer_name(officer)), 0x02da: enemy_name,
			0x4761: _trim(joined_names.get(officer.id, tactic_name)), 0x1fc7: force_name}
		lines.append(_closeup_speech(state, officer, force, _closeup_variants(id, atoms)))
	return lines


static func _closeup_reaction_speech(state: GameState, source: RefCounted, target: RefCounted,
		source_force: int, target_force: int, result: Dictionary, tactic: PackedByteArray) -> Array[Dictionary]:
	var speaker: GameState.Person
	var opponent: GameState.Person
	var line: int
	if result["effective"]:
		var target_leader: int = target.officers[0] if target is GameState.Army else target.commander
		var source_leader: int = source.officers[0] if source is GameState.Army else source.commander
		speaker = state.persons.get(target_leader)
		if speaker == null:
			speaker = _soldier(state)
		opponent = state.persons[source_leader]
		line = 0x1a33 if speaker.character_key == 670 else _disposition_line(speaker, 0x1a33)
	else:
		speaker = state.persons.get(int(result["defending_officer"]))
		if speaker == null:
			speaker = _soldier(state)
		opponent = state.persons[result["officer"]]
		line = _disposition_line(speaker, 0x1a3c)
	var atoms := {0x01da: _person_name(_officer_name(speaker)),
		0x02da: _person_name(_officer_name(opponent)), 0x4761: _trim(tactic)}
	var lines: Array[Dictionary] = [_closeup_speech(state, speaker, target_force, _closeup_variants(line, atoms))]
	if not result["effective"]:
		atoms[0x01da] = atoms[0x02da]
		line = 0x1a46 if opponent.female else 0x1a47
		lines.append(_closeup_speech(state, opponent, source_force, _closeup_variants(line, atoms)))
	return lines


static func _closeup_variants(id: int, atoms: Dictionary) -> Array[String]:
	var template := _source_text(id).hex_encode().substr(12).split("050505", false)
	var lines: Array[String] = []
	for quote: String in template:
		lines.append(_trim(_render_bytes(quote.hex_decode(), atoms, [])).hex_encode())
	return lines


static func _battle_cry(tactic: int, officer: GameState.Person, defensive_position: bool) -> int:
	var base: int = LAND_BATTLE_CRIES[tactic] if tactic < 12 else WATER_BATTLE_CRIES[tactic - 31]
	if tactic in [6, 7, 8, 9, 10, 31]:
		base += 0 if defensive_position else 2
	elif tactic == 11:
		base += 0 if defensive_position else 3
		return base + (0 if officer.female else 1 if officer.character_key == 45 else 2)
	elif tactic == 32 and not defensive_position:
		return base + (2 if officer.female else 3 if officer.character_key == 91 else 4)
	elif tactic == 34:
		return base + (0 if officer.female else 1 if officer.character_key == 17 else 2)
	return base + int(not officer.female)


static func _closeup_speech(state: GameState, officer: GameState.Person, force: int, variants: Array) -> Dictionary:
	return {"portrait": officer.portrait, "name": _officer_name(officer), "force": state.force_name_bytes(force),
		"variants": variants}


static func _closeup_side(state: GameState, terrain: RefCounted, unit: RefCounted, force_id: int) -> Dictionary:
	var army := unit is GameState.Army
	var force: GameState.Force = state.forces[force_id]
	var cell := _battle_square(unit)
	var index: int = cell.y * terrain.width + cell.x
	var name := BuildingNames.short_name(unit) if not army else _officer_name(state.persons[unit.officers[0]])
	if army:
		name.append_array(_trim(String(_entity_names()["military_name_suffix"]["bytes_hex"]).hex_decode()))
	var emblems: Array[int] = []
	var units: Array = unit.officers if army else [unit.commander]
	for id: int in units.slice(0, 5):
		var officer: GameState.Person = state.persons.get(id)
		emblems.append(officer.emblem if officer != null else -1)
	return {"cell": cell, "building_type": -1 if army else unit.building_type,
		"ship": unit.ship if army else -1, "on_water": army and terrain.terrain_groups[index] == 4 and (unit.military_flags & 3) == 0,
		"force": _trim(state.force_name_bytes(force_id)), "name": name, "color": force.color,
		"country_title": preload("res://core/rules/country_titles.gd").title(state, force),
		"imperial_infantry": force.rank == 0,
		"emblems": emblems}


static func _close_contact(state: GameState, terrain: RefCounted, source: RefCounted, target: RefCounted) -> bool:
	if source is GameState.Army and target is GameState.Army:
		return Geometry.subcell_rect(source, terrain).grow(5).intersects(Geometry.subcell_rect(target, terrain))
	var army: GameState.Army = source if source is GameState.Army else target
	var building: RefCounted = target if source is GameState.Army else source
	var location: int = building.id if building is GameState.City else 50 + building.id
	return AttackRange.building_in_contact(state, terrain, army, location)


static func _tactic_report(state: GameState, source: RefCounted, target: RefCounted, result: Dictionary) -> Dictionary:
	var source_controlled := _is_controlled(state, source.owner)
	var target_controlled := _is_controlled(state, target.owner)
	var source_force: int = state.forces[source.owner].parent_force
	var target_force: int = state.forces[target.owner].parent_force
	var definitions := Definitions.new(state.scenario_id)
	var tactic_name := String(definitions.tactic_names[int(result["tactic"])]).hex_decode()
	var atoms := {
		0x01da: _person_name(_officer_name(state.persons[result["officer"]])),
		0x3379: _battle_unit_name(state, source),
		0x3479: _battle_unit_name(state, target),
		0x4761: _trim(tactic_name),
		0x1fc7: _name("name_inline_prefix", state.force_name_bytes(source_force)),
	}
	if not source_controlled and not target_controlled:
		return _remote_report(_render(0x26f4, atoms), source_force, _battle_square(source),
			[_battle_unit_id(source), _battle_unit_id(target)])
	return _sabotage_report(_render(0x26f2 if source_controlled else 0x26f3, atoms), source_force if source_controlled else target_force, _battle_square(source if source_controlled else target), 1)


static func _battle_unit_name(state: GameState, unit: RefCounted, include_parent := false) -> PackedByteArray:
	if unit is GameState.Army:
		return _unit_name(_officer_name(state.persons[unit.officers[0]]))
	return place_name(state, unit, 0x3d9f if include_parent else 0x3da8)


# Building operands independently select a class suffix and a parent city.
static func place_name(state: GameState, site: RefCounted, field: int) -> PackedByteArray:
	var raw: PackedByteArray = BuildingNames.short_name(site) if field in [0x3d9f, 0x3da8] else site.name_code
	var name := _name("name_inline_prefix", raw)
	if field in [0x3d9e, 0x3d9f] and site is GameState.Facility:
		var parent: GameState.City = state.cities.get(site.city)
		var strings := _entity_names()
		name += _trim(String(strings["parent_name_prefix"]["bytes_hex"]).hex_decode())
		name += _name("name_inline_prefix", parent.name_code if parent != null else PackedByteArray())
		name += _trim(String(strings["parent_name_suffix"]["bytes_hex"]).hex_decode())
	return name


static func _battle_square(unit: RefCounted) -> Vector2i:
	return unit.position / 5 if unit is GameState.Army else unit.cell


static func disorder_tactic(state: GameState, source: RefCounted, target: RefCounted, result: Dictionary) -> Array[Dictionary]:
	var events: Array[Dictionary] = []
	if not _is_controlled(state, source.owner) and not _is_controlled(state, target.owner):
		return tactic_growth_feedback(state, source, target, result)
	var actor: GameState.Person = state.persons[result["officer"]]
	var mobile_target := target is GameState.Army
	var enemy: GameState.Person = state.persons[target.officers[0] if mobile_target else target.commander]
	var lookout: GameState.Person = state.persons[result["lookout"]]
	var name := String(Definitions.new(state.scenario_id).tactic_names[int(result["tactic"])]).hex_decode()
	var source_force: int = state.forces[source.owner].parent_force
	var target_force: int = state.forces[target.owner].parent_force
	var square := _battle_square(target)
	var source_square := _battle_square(source)
	var target_id := _battle_unit_id(target)
	var rate := int(result["rate"])
	var voice := _trap_variant(state, 0x1a8a, int(not actor.female), actor, enemy, name)
	events.append(_tactic_activation(source, result["tactic"]))
	events.append(_tactic_report(state, source, target, result))
	events.append({"type": "garrison_tactic_notice", "force": source_force, "square": source_square,
		"messages": [{"type": "officer_dialogue", "speaker": actor.id, "force": source_force, "text": voice}]})
	events.append(_trap_speech(state, 0x2a1d, actor, enemy, name, _battle_unit_id(source), source_force, source_square))
	var response: int
	var responder: GameState.Person = enemy
	if rate > 0:
		events.append(map_tactic_effect(target, result["tactic"]))
		response = 0x2a2f
		if rate == 3:
			response = 0x2a38
			responder = state.persons[result["resistance"]]
	elif result["charging"]:
		response = 0x29f9
	elif result["adviser"] >= 0:
		response = 0x2a02
		responder = state.persons[result["adviser"]]
	else:
		if result["composed"]:
			events.append(_trap_speech(state, 0x29e9, enemy, actor, name, target_id, target_force, square))
		response = 0x2a26
		responder = lookout
	events.append(_trap_speech(state, response, responder, actor, name, target_id, target_force, square))
	if rate > 0:
		var name_atom := 0x3379 if mobile_target else 0x3d9f
		var message := 0x26fa if mobile_target else 0x270f
		events.append(_sabotage_report(_render(message, {name_atom: _battle_unit_name(state, target, not mobile_target)}), target_force, square, 1))
	else:
		events.append(_sabotage_report(_render(0x272a, {0x01da: _person_name(_officer_name(lookout))}), target_force, square, 1))
	events.append_array(tactic_growth_feedback(state, source, target, result))
	return events


static func leader_inspiration(state: GameState, source: RefCounted, opponent: RefCounted, actor: GameState.Person, tactic: int) -> Array[Dictionary]:
	var events: Array[Dictionary] = []
	if _is_controlled(state, source.owner) or (state.forces.has(opponent.owner) and _is_controlled(state, opponent.owner)):
		var name := String(Definitions.new(state.scenario_id).tactic_names[tactic]).hex_decode()
		var branch := (0 if actor.female else 4) + clampi(actor.disposition, 0, 3)
		var voice := _trap_variant(state, 0x1ab4, branch, actor, _soldier(state), name)
		var force: int = state.forces[source.owner].parent_force
		events.append({"type": "garrison_tactic_notice", "force": force, "square": _battle_square(source),
			"messages": [{"type": "officer_dialogue", "speaker": actor.id, "force": force, "text": voice}]})
	events.append(map_tactic_effect(source, tactic))
	record_unit_values(events.back(), source)
	return events


static func support_tactic(state: GameState, source: RefCounted, opponent: RefCounted, result: Dictionary) -> Array[Dictionary]:
	var events: Array[Dictionary] = []
	var friendly := _is_controlled(state, source.owner)
	if not friendly and (opponent == null or not _is_controlled(state, opponent.owner)):
		return tactic_growth_feedback(state, source, null, result)
	var encourage := result.has("morale")
	var tactic: int = result["tactic"]
	var actor: GameState.Person = state.persons[result["officer"]]
	var name := String(Definitions.new(state.scenario_id).tactic_names[tactic]).hex_decode()
	var force: int = state.forces[source.owner].parent_force
	var square := _battle_square(source)
	var military := _battle_unit_id(source)
	var soldier := _soldier(state)
	var branch := (0 if actor.female else 4) + clampi(actor.disposition, 0, 3) if encourage else int(not actor.female)
	var voice := _trap_variant(state, 0x1ab4 if encourage else 0x1b3d, branch, actor, soldier, name)
	var report_force: int = force if friendly else state.forces[opponent.owner].parent_force
	var announcement := _render_bytes(_source_text(0x2763), {0x3379: _battle_unit_name(state, source),
		0x01da: _person_name(_officer_name(actor)), 0x4761: _trim(name)}, [])
	events.append(_tactic_activation(source, tactic))
	events.append(_sabotage_report(announcement, report_force, square, 1))
	events.append({"type": "garrison_tactic_notice", "force": force, "square": square,
		"messages": [{"type": "officer_dialogue", "speaker": actor.id, "force": force, "text": voice}]})
	events.append(_trap_speech(state, 0x2a69 if encourage else 0x2b5b, actor, soldier, name, military, force, square))
	if encourage:
		events.append(map_tactic_effect(source, tactic))
		record_unit_values(events.back(), source)
	else:
		for id: int in result["restored"]:
			events.append(map_tactic_effect(state.armies[id], tactic))
			record_unit_values(events.back(), state.armies[id])
	var answer := _random_officer_line(state.rng, 0x2a72 if encourage else 0x2b60, {0x02da: _person_name(_officer_name(actor))})
	events.append({"type": "speech", "speaker": soldier.id, "military": military, "color": state.forces[force].color,
		"square": square, "text": answer})
	if friendly and encourage:
		var morale := _render(0x26e3, {0x3379: _battle_unit_name(state, source)}, [int(result["morale"])])
		events.append(_sabotage_report(morale, force, square, 1))
	elif friendly:
		for id: int in result["restored"]:
			var amount: int = result["restored"][id]
			if amount > 0:
				var army: GameState.Army = state.armies[id]
				var commander := _person_name(_officer_name(state.persons[army.officers[0]]))
				var text := _render(0x26fe, {0x01da: commander}, [amount])
				events.append(_sabotage_report(text, force, _battle_square(army), 1))
	events.append_array(tactic_growth_feedback(state, source, null, result))
	return events


static func map_tactic_effect(unit: RefCounted, tactic: int) -> Dictionary:
	var effect := {"type": "garrison_tactic_effect", "tactic": tactic, "square": _battle_square(unit),
		"military_status": unit.military_status}
	if unit is GameState.Army:
		effect.merge({"army": unit.id, "position": unit.position})
	else:
		effect["building"] = _battle_unit_id(unit)
	return effect


static func _tactic_activation(unit: RefCounted, tactic: int) -> Dictionary:
	var effect := map_tactic_effect(unit, tactic)
	effect["type"] = "tactic_activation"
	return effect


static func spell_opening(state: GameState, source: RefCounted, target: RefCounted, action: Dictionary) -> Array[Dictionary]:
	var illusion: bool = action["tactic"] == 26
	var actor: GameState.Person = state.persons[action["officer"]]
	var mobile := target is GameState.Army
	var enemy: GameState.Person = state.persons[target.officers[0] if mobile else target.commander]
	var tactic := String(Definitions.new(state.scenario_id).tactic_names[action["tactic"]]).hex_decode()
	var force: int = state.forces[source.owner].parent_force
	var square := _battle_square(source)
	var branch := int(not actor.female) + (2 if illusion and mobile else 0)
	var voice := _trap_variant(state, 0x1b1f if illusion else 0x1b35, branch, actor, enemy, tactic)
	var cutin := map_tactic_effect(target, action["tactic"])
	cutin["type"] = "spell_cutin"
	cutin["animation"] = 17 if illusion else 18
	return [_tactic_activation(source, action["tactic"]), _tactic_report(state, source, target, action),
		{"type": "garrison_tactic_notice", "force": force, "square": square,
			"messages": [{"type": "officer_dialogue", "speaker": actor.id, "force": force, "text": voice}]},
		_trap_speech(state, 0x2b1d if illusion else 0x2b3f, actor, enemy, tactic, _battle_unit_id(source), force, square),
		cutin]


static func spell_hit(state: GameState, source: RefCounted, target: RefCounted, action: Dictionary) -> Array[Dictionary]:
	var events: Array[Dictionary] = []
	var illusion: bool = action["tactic"] == 26
	var actor: GameState.Person = state.persons[action["officer"]]
	var tactic := String(Definitions.new(state.scenario_id).tactic_names[action["tactic"]]).hex_decode()
	var force: int = state.forces[target.owner].parent_force
	var square := _battle_square(target)
	var target_id := _battle_unit_id(target)
	var mobile := target is GameState.Army
	var commander: GameState.Person = state.persons[target.officers[0] if mobile else target.commander]
	var responder := commander
	var rate: int = action["rate"]
	var root := 0x2b2d if illusion else 0x2b4f
	if rate > 0:
		events.append(map_tactic_effect(target, action["tactic"]))
	if rate == 0:
		root = 0x2b26 if illusion else 0x2b48
		responder = state.persons[action["lookout"]]
	elif rate == 3:
		root = 0x2b36 if illusion else 0x2b56
		responder = state.persons[action["resistance"]]
	events.append(_trap_speech(state, root, responder, actor, tactic, target_id, force, square))
	var name := _battle_unit_name(state, target)
	var text := _render(0x2750, {0x3379: name}, [int(action["reported_casualties"])]) if rate == 10 \
		else _render(0x272a if rate == 0 else 0x274f, {0x01da: _person_name(_officer_name(responder))})
	events.append(_sabotage_report(text, force, square, 1))
	if rate > 0:
		record_unit_values(events.back(), target)
	if action["confused"]:
		events.append_array(confusion_feedback(state, target))
	elif action["composed"]:
		events.append(_trap_speech(state, 0x29e9, commander, actor, tactic, target_id, force, square))
	elif action["adviser"] >= 0:
		var adviser: GameState.Person = state.persons[action["adviser"]]
		events.append(_sabotage_report(_render(0x2774, {0x01da: _person_name(_officer_name(adviser))}), force, square, 1))
	elif action["morale_lost"] > 0:
		events.append(_sabotage_report(_render(0x26e5, {0x3379: name}, [target.morale]), force, square, 1))
	return events


static func _mental_values(event: Dictionary, source: RefCounted, target: RefCounted, result: Dictionary) -> void:
	var transfer := int(result.get("transferred_soldiers", 0))
	if transfer > 0:
		record_unit_values(event, source)
	if transfer > 0 or int(result.get("morale_lost", 0)) > 0:
		record_unit_values(event, target)


static func mental_tactic(state: GameState, source: RefCounted, target: RefCounted, result: Dictionary) -> Array[Dictionary]:
	var events: Array[Dictionary] = [_tactic_report(state, source, target, result)]
	var source_force: int = state.forces[source.owner].parent_force
	var target_force: int = state.forces[target.owner].parent_force
	var actor: GameState.Person = state.persons[result["officer"]]
	var leader: GameState.Person = state.persons[source.officers[0] if source is GameState.Army else source.commander]
	var enemy: GameState.Person = state.persons[target.officers[0] if target is GameState.Army else target.commander]
	var name := String(Definitions.new(state.scenario_id).tactic_names[int(result["tactic"])]).hex_decode()
	var atoms := {0x3379: _battle_unit_name(state, target), 0x01da: _person_name(_officer_name(leader))}
	var defection := result.has("transferred_soldiers")
	var lines := [0x1abc, 0x2a73, 0x2a7c, 0x2a85, 0x2a8c] if defection else [0x1aa0, 0x2a41, 0x2a4e, 0x2a57, 0x2a60]
	var rate := int(result["rate"])
	var square := _battle_square(target)
	if events[0]["style"] == 2:
		if defection and rate == 10:
			events.append(_remote_report(_render(0x26fd, atoms, [int(result["transferred_soldiers"])]),
				target_force, square, events[0]["report_subjects"]))
		_mental_values(events.back(), source, target, result)
		events.append_array(tactic_growth_feedback(state, source, target, result))
		return events
	events.push_front(_tactic_activation(source, result["tactic"]))
	var voice := _trap_variant(state, lines[0], int(not actor.female), actor, enemy, name)
	var force_name := _name("name_inline_prefix", state.force_name_bytes(target_force))
	voice = voice.hex_encode().replace("021fc7", force_name.hex_encode()).hex_decode()
	events.append({"type": "garrison_tactic_notice", "force": source_force, "square": _battle_square(source),
		"messages": [{"type": "officer_dialogue", "speaker": actor.id, "force": source_force, "text": voice}]})
	events.append(_trap_speech(state, lines[1], actor, enemy, name, _battle_unit_id(source), source_force, _battle_square(source)))
	var responder: GameState.Person = state.persons[result["strategist"] if rate == 0 else result["resistance"]]
	var target_id := _battle_unit_id(target)
	var response: int = lines[2]
	if rate > 0:
		response = lines[3] if rate == 10 else lines[4]
		responder = enemy if rate == 10 else responder
		events.append(map_tactic_effect(target, result["tactic"]))
		if defection and rate == 3:
			_mental_values(events.back(), source, target, result)
	events.append(_trap_speech(state, response, responder, actor, name, target_id, target_force, square))
	if defection and rate == 10:
		# The local defection line supplies both 隊 suffixes itself.
		if target is GameState.Army:
			atoms[0x3379] = _name("military_inline_prefix", _officer_name(enemy))
		events.append(_sabotage_report(_render(0x26fc, atoms), target_force, square, 1))
	elif not defection and int(result["morale_lost"]) > 0:
		events.append(_sabotage_report(_render(0x26e5, atoms, [int(target.morale)]), target_force, square, 1))
	if events.back()["type"] == "report":
		_mental_values(events.back(), source, target, result)
	events.append_array(tactic_growth_feedback(state, source, target, result))
	return events


static func terrain_trap(state: GameState, source: RefCounted, target: RefCounted, trap: Dictionary) -> Array[Dictionary]:
	var events: Array[Dictionary] = []
	if not _is_controlled(state, source.owner) and not _is_controlled(state, target.owner):
		return tactic_growth_feedback(state, source, target, trap)
	var actor: GameState.Person = state.persons[trap["officer"]]
	var enemy_id: int = target.officers[0] if target is GameState.Army or target.commander < 0 else target.commander
	var enemy: GameState.Person = state.persons[enemy_id]
	var definitions := Definitions.new(state.scenario_id)
	var tactic := int(trap["tactic"])
	var name := String(definitions.tactic_names[tactic]).hex_decode()
	var index := tactic - 35
	var announcement: int = [0x1ad4, 0x1aed, 0x1b01, 0x1b10][index]
	var branch := int(not actor.female)
	if tactic == 36:
		branch = 0 if actor.character_key in [91, 45, 117] else branch + 3
	var voice := _trap_variant(state, announcement, branch, actor, enemy, name)
	var source_force: int = state.forces[source.owner].parent_force
	var target_force: int = state.forces[target.owner].parent_force
	var square := _battle_square(target)
	var source_square := _battle_square(source)
	var target_id := _battle_unit_id(target)
	var rate := int(trap["rate"])
	events.append(_tactic_activation(source, tactic))
	events.append(_tactic_report(state, source, target, trap))
	events.append({"type": "garrison_tactic_notice", "force": source_force, "square": source_square,
		"messages": [{"type": "officer_dialogue", "speaker": actor.id, "force": source_force, "text": voice}]})
	var activation: int = [0x2a95, 0x2ab9, 0x2adb, 0x2afd][index]
	events.append(_trap_speech(state, activation, actor, enemy, name, _battle_unit_id(source), source_force, source_square))
	var responder: GameState.Person = enemy
	var response: int = [0x2aa7, 0x2acb, 0x2aed, 0x2b0f][index]
	var notice := 0
	if rate > 0:
		events.append(map_tactic_effect(target, tactic))
		if rate == 3:
			responder = state.persons[trap["resistance"]]
			response = [0x2ab0, 0x2ad4, 0x2af6, 0x2b18][index]
			notice = 0x274f
	else:
		responder = state.persons[trap["disarmer"] if trap["disarmer"] >= 0 else trap["lookout"]]
		response = 0x2a0b if trap["disarmer"] >= 0 else [0x2a9e, 0x2ac2, 0x2ae4, 0x2b06][index]
		notice = 0x272a
	events.append(_trap_speech(state, response, responder, actor, name, target_id, target_force, square))
	var military_name := _battle_unit_name(state, target)
	if notice != 0:
		events.append(_sabotage_report(_render(notice, {0x01da: _person_name(_officer_name(responder))}), target_force, square, 1))
	if rate == 10:
		var text := _render(0x2750, {0x3379: military_name}, [int(trap["reported_casualties"])])
		events.append(_sabotage_report(text, target_force, square, 1))
	if rate > 0:
		# Trap feedback is queued before FieldCombat applies the losses.
		record_unit_values(events.back(), target, target.soldiers - int(trap["casualties"]))
	if rate == 10:
		if trap["confused"]:
			events.append(_sabotage_report(_render(0x26fa, {0x3379: military_name}), target_force, square, 1))
		elif trap["composed"]:
			events.append(_trap_speech(state, 0x29e9, enemy, actor, name, target_id, target_force, square))
		elif trap["adviser"] >= 0 and not trap["siege_equipment"] and target.soldiers > int(trap["casualties"]):
			var adviser: GameState.Person = state.persons[trap["adviser"]]
			events.append(_sabotage_report(_render(0x2774, {0x01da: _person_name(_officer_name(adviser))}), target_force, square, 1))
	events.append_array(tactic_growth_feedback(state, source, target, trap))
	return events


static func _battle_unit_id(unit: RefCounted) -> int:
	return unit.id + 50 if unit is GameState.Facility else unit.id


static func _trap_speech(state: GameState, id: int, speaker: GameState.Person, other: GameState.Person, tactic: PackedByteArray, military: int, force: int, square: Vector2i, destination := PackedByteArray()) -> Dictionary:
	var branch := (0 if speaker.female else 4) + (speaker.disposition if speaker.disposition in [0, 1, 2] else 3)
	return {"type": "speech", "speaker": speaker.id, "military": military, "color": state.forces[force].color,
		"square": square, "text": _trap_variant(state, id, branch, speaker, other, tactic, destination)}


static func _trap_variant(state: GameState, id: int, branch: int, speaker: GameState.Person, other: GameState.Person, tactic: PackedByteArray, destination := PackedByteArray()) -> PackedByteArray:
	_load_messages()
	var variants: Array = _trap_dialogues[str(id)][branch]
	var text := String(variants[state.rng.randi_range(0, variants.size() - 1)])
	text = text.replace("0201da", _person_name(_officer_name(speaker)).hex_encode())
	text = text.replace("0202da", _person_name(_officer_name(other)).hex_encode())
	text = text.replace("024761", _trim(tactic).hex_encode())
	text = text.replace("023da7", _trim(destination).hex_encode())
	text = text.replace("028c3462", "1b5b3462").replace("028c333262", "1b5b62")
	return text.hex_decode() + PackedByteArray([0])


static func garrison_captured(state: GameState, army: GameState.Army, garrison: RefCounted) -> Dictionary:
	var attacker: GameState.Force = state.forces[state.forces[army.owner].parent_force]
	var defender: GameState.Force = null if garrison.owner == -1 else state.forces[state.forces[garrison.owner].parent_force]
	var attacker_controlled := attacker.id == state.player_force or (attacker.relation_flags & 1) != 0
	var defender_controlled := defender != null and (defender.id == state.player_force or (defender.relation_flags & 1) != 0)
	var event := {"type": "building_capture", "force": defender.id if defender_controlled else attacker.id, "square": garrison.cell}
	var messages: Array[Dictionary] = []
	event["messages"] = messages
	if defender == null and not attacker_controlled:
		return event
	var name := _officer_name(state.persons[army.officers[0]])
	var atoms := {
		0x3d9f: _battle_unit_name(state, garrison, true),
		0x1fc7: _name("name_inline_prefix", state.force_name_bytes(attacker.id)),
		0x20c7: _name("name_inline_prefix", state.force_name_bytes(attacker.id)),
		0x01da: _person_name(name),
		0x3379: _unit_name(name),
	}
	messages.append({"type": "report", "style": 1 if defender_controlled or attacker_controlled else 2,
		"text": _render(0x276d if defender_controlled else 0x276f, atoms)})
	if defender_controlled or attacker_controlled:
		if defender_controlled:
			atoms[0x1fc7] = _name("name_inline_prefix", state.force_name_bytes(defender.id))
		var notice := {"type": "dialog", "text": _render(0x1cdd if defender_controlled else 0x1cdb, atoms)}
		var category: int = BuildingTypes.BUILDING_CLASSES[garrison.building_type]
		if defender == null:
			notice["sound_path"] = "res://imported/messages/sound_27.wav"
		elif category < 3 or garrison.durability > 0:
			notice["still_id"] = 69 if category in [0, 2, 6] else 70
			if category == 0:
				notice["music_id"] = 24 if defender_controlled else 23
			else:
				notice["sound_id"] = 27
		messages.append(notice)
	if attacker_controlled:
		messages.append({"type": "report", "style": 1, "text": _render(0x272f, atoms)})
	return event


static func defenders_displaced(state: GameState, army: GameState.Army, defender: GameState.Force, captured: Array[int], escaped: Array[int]) -> Array[Dictionary]:
	var attacker: GameState.Force = state.forces[state.forces[army.owner].parent_force]
	var attacker_controlled := attacker.id == state.player_force or (attacker.relation_flags & 1) != 0
	var defender_controlled := defender.id == state.player_force or (defender.relation_flags & 1) != 0
	var messages: Array[Dictionary] = []
	if not captured.is_empty() and (attacker_controlled or defender_controlled):
		var subject := defender.id if attacker_controlled else attacker.id
		var text := _render(0x2726 if attacker_controlled else 0x2766, {
			0x3379: _unit_name(_officer_name(state.persons[army.officers[0]])),
			0x01da: _person_name(_officer_name(state.persons[captured[0]])),
			0x1fc7: _name("name_inline_prefix", state.force_name_bytes(subject)),
		}, [], captured.size())
		messages.append({"type": "report", "text": text, "style": 1})
	if not escaped.is_empty() and defender_controlled:
		var text := _render(0x2754, {0x01da: _person_name(_officer_name(state.persons[escaped[0]]))}, [], escaped.size())
		messages.append({"type": "report", "text": text, "style": 1})
	return messages


static func reception(state: GameState, city: GameState.City, attacker: GameState.Force, welcomed: bool) -> Dictionary:
	var text := _render(0x275d if welcomed else 0x275e, {
		0x3d9e: place_name(state, city, 0x3d9e),
		0x1fc7: _name("name_inline_prefix", state.force_name_bytes(attacker.id)),
	})
	return {"type": "report", "text": text, "style": 2}


static func realm_collapsed(state: GameState, force: GameState.Force, square: Vector2i) -> Dictionary:
	var atoms := {0x1fc7: _name("name_inline_prefix", state.force_name_bytes(force.id))}
	var messages := [
		_realm_end_scene(state, force.id),
		{"type": "report", "text": _render(0x2780, atoms), "style": 1}]
	var ruler := force.captive_ruler if force.captive_ruler >= 0 else force.ruler
	return {"type": "realm_collapsed", "force": force.id, "ruler": ruler, "square": square, "messages": messages}


static func _realm_end_scene(state: GameState, force_id: int) -> Dictionary:
	var atoms := {0x1fc7: _name("name_inline_prefix", state.force_name_bytes(force_id))}
	return {"type": "dialog", "text": _render(0x1c1a, atoms, [state.year, state.month]), "still_id": 64, "music_id": 25}


static func campaign_victory(state: GameState, square: Vector2i) -> Dictionary:
	var winner := state.victorious_force()
	var text := _render(0x1d96, {0x1fc7: _name("name_inline_prefix", state.force_name_bytes(winner))}, [state.year])
	# The original announcement describes national unification. The same
	# announcement in the regional campaign reads 平定洛陽 instead.
	if not CampaignLoader.is_nationwide(state.campaign_id):
		text = text.hex_encode().replace("a440b2cea4a4a467", "a5ada977aca5b6a7").hex_decode()
	return {"type": "campaign_victory", "force": winner, "square": square,
		"messages": [{"type": "dialog", "text": text}]}


static func campaign_time_limit(year: int) -> PackedByteArray:
	return _render_bytes(_source_text(0x1c44), {}, [year])


static func prisoner_escape(state: GameState, officer: GameState.Person, city: GameState.City) -> Dictionary:
	var text := _render(0x1851, {
		0x3d9e: place_name(state, city, 0x3d9e),
		0x01da: _person_name(_officer_name(officer)),
	})
	return {"type": "report", "style": 1, "force": state.forces[city.owner].parent_force, "square": city.cell, "text": text}


static func prisoner_released(state: GameState, holder: GameState.Force, receiver: GameState.Force, person: GameState.Person) -> Dictionary:
	var ruler: GameState.Person = state.persons[receiver.ruler]
	var text := _render(0x16e2, {
		0x1fc7: _name("name_inline_prefix", state.force_name_bytes(holder.id)),
		0x01da: _person_name(_officer_name(ruler)),
		0x02da: _person_name(_officer_name(person)),
	}, [], 1)
	return {"type": "dialog", "text": text, "sound_path": "res://imported/messages/sound_2.wav"}


static func prisoner_execution(state: GameState, person: GameState.Person) -> Array[Dictionary]:
	var court: GameState.Force = state.forces[state.player_force]
	var ruler: GameState.Person = state.persons[court.ruler]
	var guard := _court_guard(state)
	var captive_name := _person_name(_officer_name(person))
	var ruler_name := _person_name(_officer_name(ruler))
	var atoms := {0x01da: ruler_name, 0x02da: captive_name}
	var order := _random_officer_line(state.rng, 0x1679, atoms)
	atoms = {0x01da: captive_name, 0x02da: ruler_name}
	var farewell: PackedByteArray
	if person.character_key in [36, 2, 1, 91, 96]:
		var raw := _source_text(0x155c)
		var condition := "04020139043d" + str(person.character_key).to_ascii_buffer().hex_encode()
		var cursor := (raw.hex_encode().find(condition) + condition.length()) / 2
		farewell = _render_bytes(raw, atoms, [], cursor)
	else:
		farewell = _random_officer_line(state.rng, _disposition_line(person, 0x155d), atoms)
	return [
		{"speaker": guard.id, "force": court.id, "text": order},
		{"speaker": person.id, "force": state.person_force(person.id), "text": farewell},
		prisoner_execution_notice(state, court, person),
	]


static func prisoner_execution_notice(state: GameState, court: GameState.Force, person: GameState.Person) -> Dictionary:
	var text := _render_bytes(_source_text(0x167a), {0x01da: _person_name(_officer_name(person)),
		0x1fc7: _name("name_inline_prefix", state.force_name_bytes(court.id))}, [])
	return {"type": "dialog", "text": text, "sound_path": "res://imported/messages/sound_27.wav"}


static func relief_expired(state: GameState, recipient: int, requester: int, square: Vector2i, reputation_fell: bool, loyalty_fell: bool) -> Dictionary:
	var atoms := {0x1fc7: _name("name_inline_prefix", state.force_name_bytes(recipient)),
		0x20c7: _name("name_inline_prefix", state.force_name_bytes(requester))}
	var sound := "res://imported/messages/sound_27.wav"
	var messages: Array[Dictionary] = [
		{"type": "dialog", "text": _render_bytes(_source_text(0x1957), atoms, []), "sound_path": sound},
		{"type": "report", "text": _render_bytes(_source_text(0x272b), atoms, []), "style": 1},
	]
	_append_diplomatic_losses(messages, atoms, reputation_fell, loyalty_fell)
	return {"type": "relief_expired", "square": square, "force": state.player_force, "messages": messages}


static func declare_war(state: GameState, attacker: GameState.Force, defender: GameState.Force, source: int, losses: Vector2i) -> Dictionary:
	var ruler: GameState.Person = state.persons[attacker.ruler]
	var defender_name := _name("name_inline_prefix", state.force_name_bytes(defender.id))
	var atoms := _diplomatic_pair(state, attacker.id, defender.id)
	var messages: Array[Dictionary] = []
	if attacker.id == state.player_force:
		messages.append(_diplomatic_speech(state, ruler, attacker.id, 0x167e + int(ruler.female), {0x1fc7: defender_name}))
	_diplomatic_notice(messages, 0x1680, 0x2781, 7, 1, atoms)
	if attacker.id == state.player_force:
		_append_diplomatic_losses(messages, atoms, losses.x > 0, losses.y > 0)
	return _diplomatic_event(state, attacker, source, messages)


static func abandon_relief(state: GameState, attacker: GameState.Force, defender: GameState.Force, source: int) -> Dictionary:
	var ruler: GameState.Person = state.persons[attacker.ruler]
	var atoms := {0x1fc7: _name("name_inline_prefix", state.force_name_bytes(defender.id))}
	return _diplomatic_event(state, attacker, source,
		[_diplomatic_speech(state, ruler, attacker.id, 0x1688 + int(ruler.female), atoms)])


static func broken_relief(state: GameState, attacker: GameState.Force, defender: GameState.Force, source: int, losses: Vector2i, loyalty_visible: bool) -> Dictionary:
	if state.player_force not in [attacker.id, defender.id]:
		return {}
	var atoms := _diplomatic_pair(state, attacker.id, defender.id)
	var messages: Array[Dictionary] = []
	_diplomatic_notice(messages, 0x1957, 0x272b, 27, 1, atoms)
	_append_diplomatic_losses(messages, atoms, losses.x > 0, losses.y > 0 and loyalty_visible)
	return _diplomatic_event(state, attacker, source, messages)


static func coalition_betrayal(state: GameState, attacker: GameState.Force, target: GameState.Force, source: int, leader: bool, dissolved: bool, losses: Vector2i) -> Dictionary:
	var ruler: GameState.Person = state.persons[attacker.ruler]
	var opponent: GameState.Person = state.persons[target.ruler]
	var actor := _name("name_inline_prefix", state.force_name_bytes(attacker.id))
	var name := _name("military_inline_prefix", _officer_name(opponent))
	var atoms := {0x1fc7: actor, 0x20c7: actor, 0x01da: _person_name(_officer_name(opponent)),
		0x02da: _person_name(_officer_name(opponent)), 0x1fc9: name, 0x20c9: name}
	var messages: Array[Dictionary] = []
	if attacker.id == state.player_force:
		messages.append(_diplomatic_speech(state, ruler, attacker.id, (0x1682 if leader else 0x1683) + 2 * int(ruler.female), atoms))
		var body := _source_text(0x1686)
		var cursor := body.hex_encode().find("021fc7") / 2
		if not leader:
			cursor = body.find(5, cursor) + 3
		messages.append({"type": "dialog", "text": _render_bytes(body, atoms, [], cursor), "sound_path": "res://imported/development/sound_7.wav"})
		messages.append({"type": "report", "text": _render_bytes(_source_text(0x2782 if leader else 0x2783), atoms, []), "style": 1})
	messages.append({"type": "dialog", "text": _render_bytes(_source_text(0x24bf), atoms, []), "sound_path": "res://imported/messages/sound_27.wav"})
	var message := 0x24c0 if leader else (0x24c2 if dissolved else 0x24c1)
	var report := 0x277d if leader else (0x277f if dissolved else 0x277e)
	_diplomatic_notice(messages, message, report, 27, 2 if leader else 1, atoms)
	_append_diplomatic_losses(messages, atoms, losses.x > 0, losses.y > 0)
	return _diplomatic_event(state, attacker, source, messages)


static func _diplomatic_pair(state: GameState, attacker: int, defender: int) -> Dictionary:
	return {0x1fc7: _name("name_inline_prefix", state.force_name_bytes(attacker)),
		0x20c7: _name("name_inline_prefix", state.force_name_bytes(defender))}


static func _diplomatic_event(state: GameState, court: GameState.Force, source: int, messages: Array[Dictionary]) -> Dictionary:
	var ruler: GameState.Person = state.persons[court.ruler]
	var army: GameState.Army = state.armies.get(ruler.location)
	var site := state.building(ruler.location)
	var square: Vector2i = army.position / 5 if army != null else (site.cell if site != null else state.building(source).cell)
	return {"type": "attack_diplomacy", "messages": messages, "force": court.id, "square": square}


static func _diplomatic_speech(state: GameState, ruler: GameState.Person, court: int, line: int, atoms: Dictionary) -> Dictionary:
	return {"type": "officer_dialogue", "speaker": ruler.id, "force": court, "sound_id": 170,
		"text": _random_officer_line(state.rng, line, atoms)}


static func _diplomatic_notice(messages: Array[Dictionary], notice: int, report: int, sound: int, style: int, atoms: Dictionary) -> void:
	var directory := "messages" if sound == 27 else "development"
	messages.append({"type": "dialog", "text": _render_bytes(_source_text(notice), atoms, []), "sound_path": "res://imported/%s/sound_%d.wav" % [directory, sound]})
	messages.append({"type": "report", "text": _render_bytes(_source_text(report), atoms, []), "style": style})


static func _append_diplomatic_losses(messages: Array[Dictionary], atoms: Dictionary, reputation_fell: bool, loyalty_fell: bool) -> void:
	if reputation_fell:
		_diplomatic_notice(messages, 0x24c3, 0x275a, 6, 2, atoms)
	if loyalty_fell:
		_diplomatic_notice(messages, 0x24c4, 0x275b, 6, 2, atoms)


static func relief_departure(state: GameState, envoy: GameState.Person, requester: int, recipient: int, objective: int) -> Dictionary:
	var ruler: GameState.Person = state.persons[state.forces[requester].ruler]
	var line := 0x166c
	if envoy.status == 0:
		line = 0x166a if envoy.female else 0x1668
	elif Departure.senior_relative(envoy, ruler):
		line = 0x166b if envoy.female else 0x1669
	var atoms := {0x01da: _person_name(_officer_name(envoy)),
		0x1fc7: _name("name_inline_prefix", state.force_name_bytes(recipient)),
		0x3da8: place_name(state, state.building(objective), 0x3da8)}
	return {"type": "relief_departure", "speaker": envoy.id, "force": requester, "sound_id": 170,
		"text": _random_officer_line(state.rng, line, atoms)}


static func relief_advice(state: GameState, advisor: GameState.Person, requester: int, recipient: int, unconditional: bool, refused: bool) -> PackedByteArray:
	var ruler: GameState.Person = state.persons[state.forces[requester].ruler]
	var line := 0x1cae if unconditional else (0x1cb2 if refused else 0x1c9e)
	line += int(advisor.female) if Departure.senior_relative(advisor, ruler) else 2
	var rng := RandomNumberGenerator.new()
	rng.state = state.rng.state
	return _random_officer_line(rng, line, {0x1fc7: _name("name_inline_prefix", state.force_name_bytes(recipient))})


static func relief_visit_speech(state: GameState, party: GameState.Army) -> Array[PackedByteArray]:
	var recipient: GameState.Person = state.persons[state.forces[party.relief_recipient].ruler]
	var envoy: GameState.Person = state.persons[party.officers[0]]
	var sender: GameState.Person = state.persons[state.forces[state.forces[party.owner].parent_force].ruler]
	var objective := state.building(party.relief_objective)
	var atoms := {0x01da: _person_name(_officer_name(envoy)), 0x02da: _person_name(_officer_name(recipient)),
		0x03da: _person_name(_officer_name(sender)), 0x1fc7: _name("name_inline_prefix", state.force_name_bytes(state.forces[objective.owner].parent_force)),
		0x3da8: place_name(state, objective, 0x3da8)}
	var rng := RandomNumberGenerator.new()
	rng.state = state.rng.state
	var senior := Departure.senior_relative(envoy, recipient)
	var request := (0x1903 if senior else 0x1905) + 3 * int(envoy.female)
	if envoy.status == 0:
		request = 0x1904 if not envoy.female else 0x1907
	return [_random_officer_line(rng, 0x18d7 if senior else 0x18d3, atoms), _random_officer_line(rng, request, atoms)]


static func relief_decision(state: GameState, party: GameState.Army, accepted: bool, existing: bool) -> Dictionary:
	var target := state.building(party.relief_objective)
	var atoms := {0x1fc7: _name("name_inline_prefix", state.force_name_bytes(party.relief_recipient)),
		0x3d9f: place_name(state, target, 0x3d9f)}
	var text: PackedByteArray
	if existing:
		var envoy: GameState.Person = state.persons[party.officers[0]]
		var source := state.building(party.personnel_site)
		text = _render_bytes(_source_text(0x1cf3), {0x01da: _person_name(_officer_name(envoy)),
			0x79: "bdddad44".hex_decode(), 0x3d9f: place_name(state, source, 0x3d9f)}, [])
	else:
		text = _render_bytes(_source_text(0x1956 if accepted else 0x1958), atoms, [])
	var path := "res://imported/messages/sound_8.wav" if accepted else "res://imported/development/sound_9.wav"
	return {"type": "dialog", "text": text, "sound_path": path}


static func surrender_departure(state: GameState, envoy: GameState.Person, issuer: int, target: int) -> Dictionary:
	var ruler: GameState.Person = state.persons[state.forces[issuer].ruler]
	var line := 0x1678
	if envoy.status == 0:
		line = 0x1674 + 2 * int(envoy.female)
	elif Departure.senior_relative(envoy, ruler):
		line = 0x1675 + 2 * int(envoy.female)
	var atoms := {0x01da: _person_name(_officer_name(envoy)), 0x1fc7: _name("name_inline_prefix", state.force_name_bytes(target))}
	return {"type": "surrender_departure", "speaker": envoy.id, "force": issuer, "sound_id": 170,
		"text": _random_officer_line(state.rng, line, atoms)}


static func surrender_audience(state: GameState, party: GameState.Army) -> Array[PackedByteArray]:
	var envoy: GameState.Person = state.persons[party.officers[0]]
	var ruler: GameState.Person = state.persons[state.forces[party.surrender_recipient].ruler]
	var issuer: GameState.Person = state.persons[state.forces[state.forces[party.owner].parent_force].ruler]
	var atoms := {0x01da: _person_name(_officer_name(envoy)), 0x02da: _person_name(_officer_name(ruler)),
		0x03da: _person_name(_officer_name(issuer))}
	var rng := RandomNumberGenerator.new()
	rng.state = state.rng.state
	var greeting := 0x18d7 if Departure.senior_relative(envoy, ruler) else 0x18d3
	var demand := 0x19c5 + 3 * int(envoy.female) if envoy.status == 0 else (0x19cb if envoy.female else 0x19c7)
	return [_random_officer_line(rng, greeting, atoms), _random_officer_line(rng, demand, atoms)]


static func surrender_advice(state: GameState, advisor: GameState.Person, issuer: int, target: int, favorable: bool) -> PackedByteArray:
	var ruler: GameState.Person = state.persons[state.forces[issuer].ruler]
	var line := 0x1cca if favorable else 0x1cce
	line += int(advisor.female) if Departure.senior_relative(advisor, ruler) else 2
	var rng := RandomNumberGenerator.new()
	rng.state = state.rng.state
	return _random_officer_line(rng, line, {0x1fc7: _name("name_inline_prefix", state.force_name_bytes(target))})


static func surrender_decided(state: GameState, issuer: int, target: int, square: Vector2i, accepted: bool) -> Dictionary:
	var atoms := _diplomatic_pair(state, issuer, target)
	var messages := [
		{"type": "dialog", "text": _render_bytes(_source_text(0x19f0 if accepted else 0x19f1), atoms, []),
			"sound_path": "res://imported/messages/sound_8.wav" if accepted else "res://imported/development/sound_9.wav"}]
	if accepted:
		messages.append(_realm_end_scene(state, target))
	return {"type": "surrender_decided", "force": issuer, "square": square, "messages": messages}


static func corps_assignment_notice(state: GameState, corps: int, created: bool) -> PackedByteArray:
	var name := _name("name_inline_prefix", state.force_name_bytes(corps))
	return _render_bytes(_source_text(0x15af if created else 0x15ae), {0x1fce: name}, [])


static func officer_dismissal(state: GameState, selected: Array[int]) -> Array[Dictionary]:
	var court: GameState.Force = state.forces[state.player_force]
	var ruler: GameState.Person = state.persons[court.ruler]
	var guard := _court_guard(state)
	var representative: GameState.Person = state.persons[selected[0]]
	for id: int in selected:
		if state.persons[id].status != 4:
			representative = state.persons[id]
			break
	var captive := representative.status == 4
	var name := _person_name(_officer_name(representative))
	var greeting := _random_officer_line(state.rng, 0x167c if captive else 0x167b, {
		0x01da: _person_name(_officer_name(guard)), 0x02da: name})
	var reaction: int
	if captive:
		var related := representative.kinship_group >= 0 and representative.kinship_group == ruler.kinship_group
		if related:
			reaction = (0x1580 if representative.female else 0x1585) + int(not Departure.senior_relative(representative, ruler))
		elif representative.character_key == 1 and not representative.female:
			reaction = 0x1587
		else:
			reaction = (0x1582 if representative.female else 0x1588) + maxi(0, representative.disposition - 1)
	else:
		var disposition := 0 if representative.force_affinity[court.id] <= 80 or representative.honor >= 11 else (1 if representative.disposition <= 1 else 2)
		reaction = (0x1579 if representative.female else 0x157c) + disposition
	var reply := _random_officer_line(state.rng, reaction, {0x01da: name, 0x02da: _person_name(_officer_name(ruler))})
	var messages: Array[Dictionary] = [
		{"speaker": guard.id, "force": court.id, "text": greeting},
		{"speaker": representative.id, "force": state.person_force(representative.id), "text": reply},
		_dismissal_notice(state, court, selected),
	]
	for receiver: GameState.Force in state.forces.values():
		if receiver.id == court.id or (receiver.relation_flags & 1) == 0:
			continue
		var released: Array[int] = selected.filter(func(id: int) -> bool:
			var person: GameState.Person = state.persons[id]
			return person.status == 4 and state.person_force(id) == receiver.id)
		if not released.is_empty():
			messages.append(_dismissal_notice(state, court, released, receiver))
	return messages


static func _dismissal_notice(state: GameState, court: GameState.Force, selected: Array[int], receiver: GameState.Force = null) -> Dictionary:
	var atoms := {0x1fc7: _name("name_inline_prefix", state.force_name_bytes(court.id))}
	var first := 0x01da
	if receiver != null:
		atoms[first] = _person_name(_officer_name(state.persons[receiver.ruler]))
		first += 0x100
	for index in mini(selected.size(), 3):
		atoms[first + index * 0x100] = _person_name(_officer_name(state.persons[selected[index]]))
	var raw := _source_text(0x16e1 if receiver == null else 0x16e2)
	var cursor := 9
	for branch in mini(3, selected.size() - 1):
		cursor = raw.find(5, cursor) + 3
		if branch < 2:
			cursor += 9
	var text := _render_bytes(raw, atoms, [selected.size(), selected.size() - 2], cursor)
	return {"type": "dialog", "text": text, "sound_path": "res://imported/messages/sound_2.wav"}


static func _court_guard(state: GameState) -> GameState.Person:
	for actor: GameState.Person in state.persons.values():
		if actor.character_key == 669:
			return actor
	return null


static func coalition_expired(state: GameState, target: GameState.Force) -> Dictionary:
	var ruler: GameState.Person = state.persons[target.ruler]
	var site := state.building(ruler.location)
	var square: Vector2i = site.cell if site != null else state.armies[ruler.location].position / 5
	var atoms := {0x1fc9: _name("military_inline_prefix", _officer_name(ruler)),
		0xd5: str(state.year).to_ascii_buffer(), 0xd7: str(state.month).to_ascii_buffer()}
	return {"type": "coalition_expired", "force": target.id, "square": square, "messages": [
		{"type": "dialog", "text": _render(0x24b8, atoms), "sound_path": "res://imported/messages/sound_27.wav"},
		{"type": "report", "text": _render(0x2778, atoms), "style": 1}]}


static func garrison_mission_departure(state: GameState, officer: GameState.Person, target: RefCounted, force: int, raid: bool) -> Dictionary:
	var ruler: GameState.Person = state.persons[state.forces[force].ruler]
	var line := 0x164e
	if officer.status == 0:
		line = 0x164a if officer.female else 0x164c
	elif Departure.senior_relative(officer, ruler):
		line = 0x164b if officer.female else 0x164d
	var realm: GameState.Force = state.forces[state.forces[target.owner].parent_force]
	var atoms := {0x3da8: place_name(state, target, 0x3da8),
		0x1fc7: _name("name_inline_prefix", state.force_name_bytes(realm.id))}
	return {"type": "raid_departure" if raid else "sabotage_departure", "speaker": officer.id, "force": force, "sound_id": 170,
		"text": _random_officer_line(state.rng, line - 6 if raid else line, atoms)}


static func mission_advice(state: GameState, advisor: GameState.Person, ruler: GameState.Person, favorable: bool) -> PackedByteArray:
	var line := 0x1c94 if favorable else 0x1c98
	if Departure.senior_relative(advisor, ruler):
		line -= 2 if advisor.female else 1
	var rng := RandomNumberGenerator.new()
	rng.state = state.rng.state
	return _random_officer_line(rng, line, {})


static func search_advice(state: GameState, advisor: GameState.Person, ruler: GameState.Person,
		place: PackedByteArray, favorable: bool) -> PackedByteArray:
	var line := 7300 if favorable else 7304
	if Departure.senior_relative(advisor, ruler):
		line -= 2 if advisor.female else 1
	var rng := RandomNumberGenerator.new()
	rng.state = state.rng.state
	return _random_officer_line(rng, line, {0x3da7: _name("name_inline_prefix", place)})


static func enlistment_advice(state: GameState, advisor: GameState.Person, ruler: GameState.Person, favorable: bool) -> PackedByteArray:
	var line := 7308 if favorable else 7312
	if Departure.senior_relative(advisor, ruler):
		line -= 2 if advisor.female else 1
	var rng := RandomNumberGenerator.new()
	rng.state = state.rng.state
	return _random_officer_line(rng, line, {})


static func instigation_departure(state: GameState, officer: GameState.Person, force: int, receiver: PackedByteArray, suspect: PackedByteArray) -> Dictionary:
	var ruler: GameState.Person = state.persons[state.forces[force].ruler]
	var line := 0x163c
	if officer.status == 0:
		line = 0x1638 if officer.female else 0x163a
	elif Departure.senior_relative(officer, ruler):
		line = 0x1639 if officer.female else 0x163b
	var atoms := {0x1fc7: _name("name_inline_prefix", receiver), 0x20c7: _name("name_inline_prefix", suspect)}
	return {"type": "instigation_departure", "speaker": officer.id, "force": force, "sound_id": 170,
		"text": _random_officer_line(state.rng, line, atoms)}


static func sabotage(state: GameState, officer: GameState.Person, target: RefCounted, attacker: GameState.Force, defender: GameState.Force, succeeded: bool, old_durability: int, old_food: int) -> Array[Dictionary]:
	var player_sent := attacker.id == state.player_force or (attacker.relation_flags & 1) != 0
	var player_targeted := defender.id == state.player_force or (defender.relation_flags & 1) != 0
	var visible := player_sent or player_targeted
	var reports: Array[Dictionary] = []
	var atoms := {0x01da: _person_name(_officer_name(officer)), 0x3d9f: place_name(state, target, 0x3d9f),
		0x1fc7: _name("name_inline_prefix", state.force_name_bytes(defender.id))}
	var subject := attacker.id if player_sent else defender.id
	if visible:
		var rng := RandomNumberGenerator.new()
		rng.state = state.rng.state
		var location := _battle_unit_id(target)
		var name := place_name(state, target, 0x3da7)
		if player_sent:
			reports.append({"type": "speech", "speaker": officer.id, "military": location, "color": attacker.color,
				"square": target.cell, "text": _random_officer_line(rng, _disposition_line(officer, 0x2989), {0x3da7: name})})
		var defender_speaker: GameState.Person = state.persons.get(target.commander)
		if defender_speaker == null:
			defender_speaker = _soldier(state)
		var response := _disposition_line(defender_speaker, 0x2992 if succeeded else 0x299b)
		var response_atoms := {0x3da8: place_name(state, target, 0x3da8), 0x1fc7: _name("name_inline_prefix", state.force_name_bytes(attacker.id))}
		reports.append({"type": "speech", "speaker": defender_speaker.id, "military": location, "color": defender.color,
			"square": target.cell, "delay": 1.0,
			"text": _random_officer_line(rng, response, response_atoms)})
	if succeeded:
		var message := 0x26d8 if player_sent else (0x26d9 if player_targeted else 0x26da)
		reports.append(_sabotage_report(_render(message, atoms), subject, target.cell, 1 if visible else 2))
		if visible and target.durability < old_durability:
			var damage := _render(0x2721, atoms, [target.durability, old_durability - target.durability])
			reports.append(_sabotage_report(damage, defender.id, target.cell, 2))
		var remaining_food: int = state.forces[target.owner].food
		if visible and remaining_food < old_food:
			var food := _render(0x2701, atoms, [remaining_food, old_food - remaining_food])
			reports.append(_sabotage_report(food, defender.id, target.cell, 1))
	elif visible:
		var message := 0x26dc if player_sent else 0x26dd
		reports.append(_sabotage_report(_render(message, atoms), subject, target.cell, 1))
	return reports


static func raid(state: GameState, officer: GameState.Person, target: RefCounted, attacker: GameState.Force, defender: GameState.Force, succeeded: bool, gold: int) -> Array[Dictionary]:
	var player_sent := attacker.id == state.player_force or (attacker.relation_flags & 1) != 0
	var realm: GameState.Force = state.forces[defender.parent_force]
	var player_targeted := realm.id == state.player_force or (realm.relation_flags & 1) != 0
	var visible := player_sent or player_targeted
	if not succeeded and not visible:
		return []
	var reports: Array[Dictionary] = []
	var rng := RandomNumberGenerator.new()
	rng.state = state.rng.state
	var atoms := {0x01da: _person_name(_officer_name(officer)), 0x3d9f: place_name(state, target, 0x3d9f),
		0x1fc7: _name("name_inline_prefix", state.force_name_bytes(defender.id))}
	if player_sent:
		reports.append(_raid_speech(rng, target, officer, attacker.color, _disposition_line(officer, 0x29ce), {}))
	if visible:
		var responder: GameState.Person = state.persons.get(target.commander)
		if responder == null:
			responder = _soldier(state)
		var line := _disposition_line(responder, 0x29d7 if succeeded else 0x29e0)
		var response := {0x1fc7: _name("name_inline_prefix", state.force_name_bytes(attacker.id))}
		reports.append(_raid_speech(rng, target, responder, realm.color, line, response, 1.0))
	var message: int
	var numbers: Array[int] = []
	if succeeded:
		message = 0x276a if player_sent else (0x276b if player_targeted else 0x26d0)
		numbers.assign([gold] if player_sent else [defender.funds, gold])
	else:
		message = 0x26d1 if player_sent else 0x26d2
	reports.append(_sabotage_report(_render(message, atoms, numbers), attacker.id if player_sent else realm.id, target.cell, 1 if visible else 2))
	return reports


static func raid_treasure(state: GameState, officer: GameState.Person, target: RefCounted, attacker: GameState.Force, defender: GameState.Force, item: GameState.Treasure) -> Array[Dictionary]:
	var player_sent := attacker.id == state.player_force or (attacker.relation_flags & 1) != 0
	var player_targeted := defender.id == state.player_force or (defender.relation_flags & 1) != 0
	var visible := player_sent or player_targeted
	var reports: Array[Dictionary] = []
	var rng := RandomNumberGenerator.new()
	rng.state = state.rng.state
	var holder: GameState.Person = state.persons[item.owner]
	var holder_name := _person_name(_officer_name(holder))
	var officer_name := _person_name(_officer_name(officer))
	var item_name := _trim(item.name_code)
	if player_sent:
		reports.append(_raid_speech(rng, target, officer, attacker.color, _disposition_line(officer, 0x29a4), {0x01da: officer_name, 0x1543: item_name}))
	if visible:
		var response := _disposition_line(holder, 0x29b3 if holder.female else 0x29b7)
		if item.mount:
			var mount_lines := [0x29ae, 0x29af, 0x29b6, 0x29b0, 0x29b1, 0x29b2, 0x29ba, 0x29b3]
			var index := (0 if holder.female else 4) + clampi(holder.disposition, 0, 3)
			response = mount_lines[index]
		reports.append(_raid_speech(rng, target, holder, defender.color, response, {0x01da: holder_name, 0x1543: item_name}, 1.0))
	var atoms := {0x01da: officer_name if player_sent else holder_name, 0x02da: holder_name, 0x1543: item_name}
	var line := 0x26c9 if player_sent else (0x26ca if player_targeted else 0x26cb)
	reports.append(_sabotage_report(_render_bytes(_source_text(line), atoms, []), attacker.id if player_sent else defender.id, target.cell, 1 if visible else 2))
	return reports


static func raid_rescue(state: GameState, officer: GameState.Person, target: RefCounted, attacker: GameState.Force, defender: GameState.Force, rescued: GameState.Person) -> Array[Dictionary]:
	var player_sent := attacker.id == state.player_force or (attacker.relation_flags & 1) != 0
	var player_targeted := defender.id == state.player_force or (defender.relation_flags & 1) != 0
	var visible := player_sent or player_targeted
	var reports: Array[Dictionary] = []
	var rng := RandomNumberGenerator.new()
	rng.state = state.rng.state
	if player_sent:
		reports.append(_raid_speech(rng, target, officer, attacker.color, _disposition_line(officer, 0x29bc), {}))
	if visible:
		var responder: GameState.Person = state.persons.get(target.commander)
		if responder == null:
			responder = _soldier(state)
		var speech_atoms := {0x01da: _person_name(_officer_name(responder))}
		reports.append(_raid_speech(rng, target, responder, defender.color, _disposition_line(responder, 0x29c5), speech_atoms, 1.0))
	var rescued_name := _person_name(_officer_name(rescued))
	var atoms := {0x01da: _person_name(_officer_name(officer)) if player_sent else rescued_name, 0x02da: rescued_name}
	var line := 0x26cc if player_sent else (0x26cd if player_targeted else 0x26ce)
	reports.append(_sabotage_report(_render_bytes(_source_text(line), atoms, []), attacker.id if player_sent else defender.id, target.cell, 1 if visible else 2))
	return reports


static func _raid_speech(rng: RandomNumberGenerator, target: RefCounted, speaker: GameState.Person, color: int, line: int, atoms: Dictionary, delay := 0.0) -> Dictionary:
	return {"type": "speech", "speaker": speaker.id, "military": _battle_unit_id(target), "color": color,
		"square": target.cell, "delay": delay, "text": _random_officer_line(rng, line, atoms)}


static func raid_treasure_returned(site: RefCounted, officer: GameState.Person, item: GameState.Treasure, force: int) -> Dictionary:
	var atoms := {0x01da: _person_name(_officer_name(officer)), 0x1543: _trim(item.name_code)}
	return {"type": "raid_treasure_returned", "force": force, "square": site.cell, "messages": [
		{"type": "dialog", "text": _render_bytes(_source_text(0x1ceb), atoms, []), "sound_path": "res://imported/messages/sound_27.wav"},
		{"type": "report", "text": _render_bytes(_source_text(0x2724), atoms, []), "style": 1}]}


static func discord(state: GameState, actor: GameState.Person, target: GameState.Person, attacker: GameState.Force, defender: GameState.Force, blamed: PackedByteArray, square: Vector2i, succeeded: bool, previous: int) -> Array[Dictionary]:
	var player_sent := attacker.id == state.player_force or (attacker.relation_flags & 1) != 0
	var player_targeted := defender.id == state.player_force or (defender.relation_flags & 1) != 0
	var reports: Array[Dictionary] = []
	var target_name := _person_name(_officer_name(target))
	if player_targeted:
		var notice := _render(0x26bd, {0x01da: target_name, 0x1fc7: _name("name_inline_prefix", blamed)})
		reports.append(_sabotage_report(notice, defender.id, square, 1))
	var outcome := {0x01da: _person_name(_officer_name(actor)), 0x02da: target_name}
	if not succeeded:
		if player_sent or player_targeted:
			reports.append(_sabotage_report(_render(0x26df, outcome), attacker.id, square, 1))
		return reports
	if player_sent:
		reports.append(_sabotage_report(_render(0x2734, outcome), attacker.id, square, 1))
	var loyalty := int(target.force_affinity[defender.id])
	if player_targeted and loyalty < previous:
		var change := _render(0x26de, {0x01da: target_name, 0x02da: _name("name_inline_prefix", state.force_name_bytes(defender.id))}) if previous > 100 else (
			_render(0x2705, {0x01da: target_name}, [loyalty, previous - loyalty]))
		reports.append(_sabotage_report(change, defender.id, square, 1))
	return reports


static func _remote_report(text: PackedByteArray, force: int, square: Vector2i, subjects: Array) -> Dictionary:
	# Reports can require sight without starting a map battle animation.
	var report := _sabotage_report(text, force, square, 2)
	report["report_subjects"] = subjects
	return report


static func _sabotage_report(text: PackedByteArray, force: int, square: Vector2i, style: int) -> Dictionary:
	return {"type": "report", "style": style, "force": force, "square": square, "text": text}


static func instigation_notice(speaker: GameState.Person, force: int, blamed: PackedByteArray, square: Vector2i) -> Dictionary:
	return _sabotage_report(_render(0x26bd, {0x01da: _person_name(_officer_name(speaker)), 0x1fc7: _name("name_inline_prefix", blamed)}), force, square, 1)


static func instigation_result(actor: GameState.Person, force: int, recipient: PackedByteArray, square: Vector2i, succeeded: bool) -> Dictionary:
	var message := 0x26d4 if succeeded else 0x26d6
	return _sabotage_report(_render(message, {0x01da: _person_name(_officer_name(actor)), 0x1fc7: _name("name_inline_prefix", recipient)}), force, square, 1)


static func gift_departure(state: GameState, officer: GameState.Person, force: int, receiver: PackedByteArray) -> Dictionary:
	var ruler: GameState.Person = state.persons[state.forces[force].ruler]
	var line := 0x1672
	if officer.status == 0:
		line = 0x1670 if officer.female else 0x166e
	elif Departure.senior_relative(officer, ruler):
		line = 0x1671 if officer.female else 0x166f
	return {"type": "gift_departure", "speaker": officer.id, "force": force, "sound_id": 170,
		"text": _random_officer_line(state.rng, line, {0x1fc7: _name("name_inline_prefix", receiver)})}


static func gift_advice(state: GameState, advisor: GameState.Person, favorable: bool) -> PackedByteArray:
	var rng := RandomNumberGenerator.new()
	rng.state = state.rng.state
	var line := 0x1cba if favorable else 0x1cbe
	return _random_officer_line(rng, line + int(advisor.female), {})


static func gift_attack_warning(receiver: PackedByteArray) -> PackedByteArray:
	return _render_bytes(_source_text(0x17ea), {0x1fc7: _name("name_inline_prefix", receiver)}, [])


static func invasion_warning(state: GameState, advisor: GameState.Person, attacker: int, target: RefCounted) -> Dictionary:
	var atoms := {0x1fc7: _name("name_inline_prefix", state.force_name_bytes(attacker)),
		0x3da8: place_name(state, target, 0x3da8)}
	var line := 0x1c7e
	if target is GameState.Facility and state.cities.has(target.city):
		line = 0x1d0d
		atoms[0x3ea7] = _name("name_inline_prefix", state.cities[target.city].name_code)
	return {"type": "advisor_scouting", "force": state.player_force, "square": target.cell,
		"messages": [{"type": "officer_dialogue", "speaker": advisor.id, "force": state.player_force,
			"text": _random_officer_line(state.rng, line, atoms)}]}


static func gift_visit_notice(state: GameState, party: GameState.Army) -> PackedByteArray:
	return diplomatic_visit_notice(state, party.owner, party.gift_target)


static func diplomatic_visit_notice(state: GameState, sender: int, receiver: int) -> PackedByteArray:
	var recipient: GameState.Person = state.persons[state.forces[receiver].ruler]
	sender = state.forces[sender].parent_force
	return _render_bytes(_source_text(0x18cf), {0x01da: _person_name(_officer_name(recipient)),
		0x02da: _name("name_inline_prefix", state.force_name_bytes(sender))}, [])


static func gift_visit_speech(state: GameState, party: GameState.Army) -> Array[PackedByteArray]:
	var recipient: GameState.Person = state.persons[state.forces[party.gift_target].ruler]
	var envoy: GameState.Person = state.persons[party.officers[0]]
	var sender: GameState.Person = state.persons[state.forces[state.forces[party.owner].parent_force].ruler]
	var atoms := {0x01da: _person_name(_officer_name(envoy)), 0x02da: _person_name(_officer_name(recipient)),
		0x03da: _person_name(_officer_name(sender))}
	var rng := RandomNumberGenerator.new()
	rng.state = state.rng.state
	var greeting := 0x18d7 if Departure.senior_relative(envoy, recipient) else 0x18d3
	var offer := 0x19a6 if Departure.senior_relative(envoy, recipient) else 0x19a2
	return [_random_officer_line(rng, greeting, atoms), _random_officer_line(rng, offer, atoms)]


static func resource_increase_text(state: GameState, district: GameState.Force, amount: int, food := false) -> PackedByteArray:
	var raw := _source_text(0x1c03 if food else 0x1c01)
	var atoms := {0x1fc7: _name("name_inline_prefix", state.force_name_bytes(district.parent_force))}
	var cursor := raw.find(5, 10) + 3
	if district.parent_force != district.id:
		cursor = 9
		atoms[0x20ce] = _name("name_inline_prefix", state.force_name_bytes(district.id))
	return _render_bytes(raw, atoms, [district.food if food else district.funds, amount], cursor)


static func gift_decision(state: GameState, event: Dictionary, receiver: PackedByteArray) -> Array[Dictionary]:
	var messages: Array[Dictionary] = []
	if state.player_force not in [event["force"], event["target"]]:
		return messages
	var names := {0x1fc7: _name("name_inline_prefix", state.force_name_bytes(event["force"])),
		0x20c7: _name("name_inline_prefix", receiver)}
	var accepted: bool = event["accepted"]
	var sound := "res://imported/messages/sound_27.wav"
	messages.append({"type": "dialog", "text": _render_bytes(_source_text(0x19c2 if accepted else 0x19c3), names, []), "sound_path": sound})
	var totals: Dictionary = event["deposit"]
	if state.player_force == event["target"] and not totals.is_empty() and totals["amount"] > 0:
		var raw := _source_text(0x1c01 if totals["funds"] else 0x1c03)
		var text := _render_bytes(raw, {0x1fc7: names[0x20c7]}, [totals["total"], totals["amount"]], raw.find(5, 10) + 3)
		messages.append({"type": "dialog", "text": text, "sound_path": sound})
	var previous := mini(int(event["relation_before"]) / 20, 4)
	var current := mini(int(event["relation_after"]) / 20, 4)
	if event["relation_before"] != event["relation_after"]:
		var line := 0x1d10 if accepted else 0x1d11
		var report := 0x2735 if accepted else 0x2736
		if previous != current:
			var rules: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/original/art/scenario-ui-rules.json"))
			var relation: Dictionary = rules["selection_dialogs"]["entity_strings"]["force_relation_names"][current]
			names[0x79] = _trim(String(relation["bytes_hex"]).hex_decode())
			line = 0x1c45 if accepted else 0x1c46
			report = 0x273c if accepted else 0x26c8
		messages.append({"type": "dialog", "text": _render_bytes(_source_text(line), names, []), "sound_path": sound})
		if event["recalled"]:
			messages.append({"type": "dialog", "text": _render_bytes(_source_text(0x1d17), names, []), "sound_path": sound})
		messages.append(_sabotage_report(_render_bytes(_source_text(report), names, []), state.player_force, event["square"], 1))
	return messages


static func returned_gift(state: GameState, party: GameState.Army) -> Array[Dictionary]:
	var force: int = state.forces[party.owner].parent_force
	if force != state.player_force:
		return []
	var actor: GameState.Person = state.persons[party.officers[0]]
	var names := {0x01da: _person_name(_officer_name(actor))}
	var amount := party.gift_funds + party.gift_food
	var line := 0x1ce9 if party.gift_funds > 0 else 0x1cea
	var report := 0x2722 if party.gift_funds > 0 else 0x2723
	if party.gift_treasure >= 0:
		names[0x1543] = _trim(state.treasures[party.gift_treasure].name_code)
		line = 0x1ceb
		report = 0x2724
	var square: Vector2i = state.building(party.personnel_site).cell
	return [{"type": "dialog", "text": _render_bytes(_source_text(line), names, [amount]), "sound_path": "res://imported/messages/sound_27.wav"},
		_sabotage_report(_render_bytes(_source_text(report), names, [amount]), force, square, 1)]


static func diplomatic_interruption(state: GameState, party: GameState.Army, home: RefCounted) -> Dictionary:
	var envoy: GameState.Person = state.persons[party.officers[0]]
	var order_names: Array = JSON.parse_string(FileAccess.get_file_as_string("res://assets/original/art/person-page3-rules.json"))["tables"]["order_names"]
	var order := _trim(String(order_names[party.order_type]["bytes_hex"]).hex_decode())
	var atoms := {0x01da: _person_name(_officer_name(envoy)), 0x79: order, 0x3d9f: place_name(state, home, 0x3d9f), 0x3da8: place_name(state, home, 0x3da8)}
	# Original 7395 dispatches by sex and disposition to one of these four dialogue records.
	var line := (7396 if envoy.female else 7398) + int(envoy.disposition >= 2)
	return {"type": "diplomatic_interruption", "force": party.owner, "square": home.cell, "army": party.id, "messages": [
		{"type": "officer_dialogue", "speaker": envoy.id, "force": party.owner, "text": _random_officer_line(state.rng, line, atoms)},
		{"type": "dialog", "text": _render_bytes(_source_text(7411), atoms, []), "sound_path": ""},
		_sabotage_report(_render_bytes(_source_text(10069), atoms, []), party.owner, home.cell, 1),
	]}


static func foreign_enlistment(state: GameState, recruiter: GameState.Force, former: GameState.Force, officer: GameState.Person, square: Vector2i) -> Array[Dictionary]:
	var atoms := {
		0x01da: _person_name(_officer_name(officer)),
		0x02da: _person_name(_officer_name(state.persons[former.ruler])),
		0x1fc7: _name("name_inline_prefix", state.force_name_bytes(recruiter.id)),
		0x20c7: _name("name_inline_prefix", state.force_name_bytes(former.id)),
	}
	if not _is_controlled(state, former.id):
		return [_sabotage_report(_render(0x26c2, atoms), former.id, square, 2)]
	return [{"type": "officer_defection", "force": former.id, "square": square, "messages": [
		{"type": "dialog", "text": _render(0x1bfd, atoms), "sound_path": "res://imported/messages/sound_27.wav"},
		{"type": "report", "text": _render(0x26c1, atoms), "style": 1}]}]


static func commander_enlistment(state: GameState, recruiter: GameState.Force, former: GameState.Force,
		officer: GameState.Person, unit: RefCounted, square: Vector2i) -> Dictionary:
	var recruiting_side := _is_controlled(state, recruiter.id)
	if not recruiting_side and not _is_controlled(state, former.id):
		return {}
	var atoms := {
		0x01da: _person_name(_officer_name(officer)),
		0x1fc7: _name("name_inline_prefix", state.force_name_bytes(recruiter.id)),
		0x20c7: _name("name_inline_prefix", state.force_name_bytes(former.id)),
	}
	var report := 0x2740 if recruiting_side else 0x2741
	if not unit is GameState.Army:
		report = 0x2742 if recruiting_side else 0x2743
		atoms[0x3d9f] = place_name(state, unit, 0x3d9f)
	return _sabotage_report(_render_bytes(_source_text(report), atoms, []), recruiter.id if recruiting_side else former.id, square, 1)


static func garrison_enlistment_scene(state: GameState, recruiter: GameState.Force, former: GameState.Force, site: RefCounted) -> Dictionary:
	var atoms := {
		0x1fc7: _name("name_inline_prefix", state.force_name_bytes(recruiter.id)),
		0x20c7: _name("name_inline_prefix", state.force_name_bytes(former.id)),
		0x3d9f: place_name(state, site, 0x3d9f),
	}
	return {"type": "dialog", "text": _render_bytes(_source_text(0x1bc7), atoms, []), "still_id": 71, "sound_id": 12}


static func _officer_name(officer: GameState.Person) -> PackedByteArray:
	return _trim(officer.surname_code) + _trim(officer.given_name_code)


static func _person_name(raw: PackedByteArray) -> PackedByteArray:
	return _name("name_inline_prefix", raw)


static func _unit_name(raw: PackedByteArray) -> PackedByteArray:
	var name := _name("military_inline_prefix", raw)
	return name + _trim(String(_names["military_name_suffix"]["bytes_hex"]).hex_decode())


static func _name(key: String, raw: PackedByteArray) -> PackedByteArray:
	var names := _entity_names()
	return _trim(String(names[key]["bytes_hex"]).hex_decode()) + _trim(raw) + _trim(String(names["name_inline_suffix"]["bytes_hex"]).hex_decode())


static func _entity_names() -> Dictionary:
	if _names.is_empty():
		var rules: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/original/art/scenario-ui-rules.json"))
		_names = rules["selection_dialogs"]["entity_strings"]
	return _names


static func _load_messages() -> void:
	if _messages.is_empty():
		var source: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://imported/messages/supply.json"))
		_messages = source["messages"]
		_trap_dialogues = source.get("trap_dialogues", {})


static func _render(id: int, atoms: Dictionary, numbers: Array[int] = [], people := 0) -> PackedByteArray:
	_load_messages()
	var raw := String(_messages[str(id)]).hex_decode()
	var cursor := 0
	if people > 0:
		# The singular branch precedes the plural branches in these texts.
		cursor = 9
		if people > 1:
			cursor = raw.find(5, cursor) + 3
	return _render_bytes(raw, atoms, numbers, cursor)


static func _render_bytes(raw: PackedByteArray, atoms: Dictionary, numbers: Array[int], cursor := 0) -> PackedByteArray:
	var result := PackedByteArray()
	while cursor < raw.size() and raw[cursor] != 5:
		if raw[cursor] == 2:
			var selector := raw[cursor + 1]
			var number := selector - 0x65
			if atoms.has(selector):
				result.append_array(atoms[selector])
				cursor += 2
			elif number in range(numbers.size()):
				result.append_array(str(numbers[number]).to_ascii_buffer())
				cursor += 2
			else:
				var atom := raw[cursor + 1] * 256 + raw[cursor + 2]
				result.append_array(atoms[atom])
				cursor += 3
		else:
			result.append(raw[cursor])
			cursor += 1
	result.append(0)
	return result


static func _trim(bytes: PackedByteArray) -> PackedByteArray:
	var end := bytes.find(0)
	return bytes if end < 0 else bytes.slice(0, end)
