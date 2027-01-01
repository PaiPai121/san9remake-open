extends RefCounted
## Original progress reports and the campaign's dated history.

const Text = preload("res://core/rules/battle_feedback.gd")
const Vision = preload("res://core/rules/companion_vision.gd")


static func archive_reports(state: GameState, events: Array) -> void:
	var enforce_fog := Vision.active(state)
	var observers := Vision.observers(state)
	var in_sight := func(id: int) -> bool: return Vision.visible(state, id, observers)
	for event: Dictionary in events:
		if enforce_fog and not Vision.report_visible(event, in_sight):
			continue
		var kind: String = event.get("type", "")
		if kind == "report":
			_append_report(state, event, int(event["force"]), event["text"])
		elif kind in ["arrival_notice", "commander_notice"]:
			_append_report(state, event, int(event["force"]), event["report"])
		else:
			for line: Dictionary in event.get("messages", []):
				if line.get("type") == "report":
					_append_report(state, line, int(event["force"]), line["text"])


static func _append_report(state: GameState, source: Dictionary, force_id: int, copy: PackedByteArray) -> void:
	var force: GameState.Force = state.forces.get(force_id)
	var parent: GameState.Force = state.forces.get(force.parent_force) if force != null else null
	var color := parent.color if parent != null and (parent.relation_flags & 1) != 0 else -1
	state.progress_log.append([int(source.get("style", 1)), color, copy.hex_encode()])


static func start(state: GameState) -> void:
	var force: GameState.Force = state.forces[state.player_force]
	var ruler: GameState.Person = state.persons[force.ruler]
	var seat := state.building(ruler.location)
	if seat == null:
		return
	if seat is GameState.Facility:
		seat = state.cities.get(seat.city)
	if seat == null:
		return
	var atoms := {0x01da: _person(ruler), 0x3d9e: Text.place_name(state, seat, 0x3d9e)}
	var titles: Array = JSON.parse_string(FileAccess.get_file_as_string("res://imported/development/transport_titles.json"))
	if force.rank in range(8):
		atoms[0x79] = Text._trim(String(titles[force.rank]).hex_decode())
	_record(state, force.color, 0x2c60 if atoms.has(0x79) else 0x2c5f, atoms)
	for officer: GameState.Person in state.persons.values():
		if officer.status == 2 and state.person_force(officer.id) == force.id:
			_record(state, force.color, 0x2c61, {0x01da: _person(ruler), 0x02da: _person(officer)})
			break


static func occupation(state: GameState, attacker: GameState.Force, defender: GameState.Force, site: RefCounted) -> void:
	var city := site is GameState.City
	var atom := 0x3d9e if city else 0x3d9f
	var place := Text.place_name(state, site, atom)
	if _controlled(state, attacker):
		_record(state, attacker.color, 0x2c79 if city else 0x2c7b, {atom: place})
	elif defender != null and _controlled(state, defender):
		var ruler: GameState.Person = state.persons[attacker.ruler]
		_record(state, attacker.color, 0x2c7a if city else 0x2c7c, {atom: place,
			0x79: _person(ruler) if not attacker.has_country_name else Text._person_name(attacker.country_name_code)})


static func facility_removal(state: GameState, force: GameState.Force, site: GameState.Facility, type_name: PackedByteArray) -> void:
	_record(state, force.color, 0x2c63, {0x3d9e: Text.place_name(state, site, 0x3d9e), 0x79: Text._trim(type_name)})


static func combat_death(state: GameState, realm: GameState.Force, officer: GameState.Person, arrow: bool) -> void:
	if _controlled(state, realm):
		_record(state, realm.color, 0x2cb8 if arrow else 0x2cb7, {0x02da: _person(officer)})


static func collapse(state: GameState, realm: GameState.Force) -> void:
	if _controlled(state, realm):
		_record(state, realm.color, 0x2c81, {})
	else:
		var name := state.force_name_bytes(realm.id)
		_record(state, realm.color, 0x2c82, {0x79: Text._person_name(name)})


static func victory(state: GameState) -> void:
	var force: GameState.Force = state.forces[state.victorious_force()]
	_record(state, force.color, 0x2c6c, {0x79: Text._person_name(state.force_name_bytes(force.id))})


static func time_limit(state: GameState) -> void:
	_record(state, -1, 0x2c80, {})


static func penglai(state: GameState, realm: GameState.Force, officer: GameState.Person) -> void:
	_record(state, realm.color, 0x2c94, {0x02da: _person(officer)})


static func imperial_rite(state: GameState, realm: GameState.Force, ruler: GameState.Person) -> void:
	_record(state, realm.color, 11413, {0x01da: _person(ruler)})


static func historical_battle(state: GameState, victor: GameState.Force, defeated: GameState.Force, victory_message: int) -> void:
	_record(state, victor.color, victory_message, {0x79: Text._person_name(state.force_name_bytes(defeated.id))})
	_record(state, defeated.color, victory_message + 1, {0x79: Text._person_name(state.force_name_bytes(victor.id))})


static func historical_narration(state: GameState, realm: GameState.Force, message: int) -> void:
	var raw := Text._colored_source_text(message).hex_encode().replace("028c3162", "1b5b3162").hex_decode()
	_append_chronicle(state, realm.color, Text._render_bytes(raw, {}, []))


static func historical_succession(state: GameState, realm: GameState.Force, former: GameState.Person, heir: GameState.Person) -> void:
	_record(state, realm.color, 11389, {0x02da: _person(former), 0x03da: _person(heir)})


static func emperor_succession(state: GameState, former: GameState.Person) -> void:
	_record(state, -1, 11426 if former.character_key == 563 else 11427, {})


static func peerage(state: GameState, force: GameState.Force, ruler: GameState.Person, rank: PackedByteArray, appointed: bool) -> void:
	if _controlled(state, force):
		_record(state, force.color, 11431 if appointed else 11432, {0x01da: _person(ruler), 0x79: rank})


static func accession(state: GameState, force: GameState.Force, ruler: GameState.Person, titled: bool, abdication: bool) -> void:
	var message := (11428 if abdication else 11429) if titled else (11453 if abdication else 11454)
	_record(state, force.color, message, {0x02da: _person(ruler), 0x79: Text._trim(force.country_name_code)})


static func shanyang(state: GameState, force: GameState.Force, ruler: GameState.Person, protected: bool) -> void:
	var message := (11430 if force.has_country_name else 11454) if protected else 11415
	_record(state, force.color, message, {0x02da: _person(ruler), 0x79: Text._trim(force.country_name_code)})


static func coalition_formed(state: GameState, leader: GameState.Force, target: GameState.Force, members: Array[int]) -> void:
	var people := {0x02da: _person(state.persons[target.ruler]), 0x03da: _person(state.persons[leader.ruler])}
	for id: int in members:
		_record(state, state.forces[id].color, 11433 if id == leader.id else 11434, people)
	if state.player_force >= 0 and state.player_force not in members:
		_record(state, leader.color, 11435, people)


static func _controlled(state: GameState, force: GameState.Force) -> bool:
	return state.player_force == force.id or (force.relation_flags & 1) != 0


static func _record(state: GameState, color: int, message: int, atoms: Dictionary) -> void:
	_append_chronicle(state, color, Text._render_bytes(Text._colored_source_text(message), atoms, []))


static func _append_chronicle(state: GameState, color: int, raw: PackedByteArray) -> void:
	var row := [state.year, state.month, state.day, color, raw.hex_encode()]
	if not state.chronicle.is_empty() and state.chronicle.back() == row:
		return
	if state.chronicle.size() == 100:
		state.chronicle.pop_front()
	state.chronicle.append(row)


static func _person(person: GameState.Person) -> PackedByteArray:
	return Text._person_name(Text._officer_name(person))
