extends RefCounted
## Seasonal investiture, self-promotion and accession to the throne.

const Court = preload("res://core/sim/imperial_court.gd")
const Titles = preload("res://core/rules/country_titles.gd")
const Peerage = preload("res://core/rules/peerage.gd")
const Reputation = preload("res://core/rules/reputation.gd")
const Journal = preload("res://core/sim/campaign_journal.gd")
const Battle = preload("res://core/sim/historical_battle.gd")
const Text = preload("res://core/rules/battle_feedback.gd")
const VM = preload("res://scripts/original/message_vm.gd")
const NOTICE := "res://imported/messages/sound_2.wav"
const RISE := "res://imported/development/sound_5.wav"


static func settle(state: GameState, elapsed: int, choice: int) -> Dictionary:
	var events: Array[Dictionary] = []
	if elapsed < 30 or state.head_mode in [2, 9]:
		return {"error": OK, "events": events}
	var former := Court.emperor(state)
	var han := not state.han_dynasty_abolished
	if han and former == null:
		return {"error": OK, "events": events}
	var seat := state.building(Court.site_id(state))
	if seat is GameState.Facility:
		seat = state.building(seat.city)
	var protector := Battle.realm(state, seat.owner) if seat != null else null
	var roots := state.forces.keys()
	roots.sort()
	for id: int in roots:
		var force: GameState.Force = state.forces[id]
		if force.parent_force != id or force.rank != 1 or (han and force != protector) or Reputation.calculate(state, id) < 1000:
			continue
		return _accession(state, force, former, choice)
	var ranks: Array = CampaignLoader.region_reference(state.scenario_id)["peerage_requirements"]
	for id: int in roots:
		var force: GameState.Force = state.forces[id]
		if (force.parent_force != id or force.rank not in range(1, 9)
				or (han and (force.rank == 1 or (force.relation_flags & 4) != 0 or Titles.title(state, force) == 9))):
			continue
		if force.rank == 8:
			if Titles.controlled_provinces(state, id).is_empty():
				continue
		elif Reputation.calculate(state, id) < int(ranks[force.rank - 1]):
			continue
		events.append(_promote(state, force, former))
	return {"error": OK, "events": events}


static func _accession(state: GameState, force: GameState.Force, former: GameState.Person, choice: int) -> Dictionary:
	var ruler: GameState.Person = state.persons[force.ruler]
	var square := _square(state, ruler)
	var title := Titles.title(state, force)
	var previous_title := title
	var messages := _accession_introduction(state, force, ruler, former) if _player(state, force) else []
	if title < 0:
		if _player(state, force):
			var candidates := Titles.manual_choices(state)
			if not candidates.is_empty():
				if choice < 0:
					return {"error": ERR_BUSY, "choice": "country_title", "candidates": candidates,
						"introduction": _event(force, square, messages), "campaign": state}
				if choice not in candidates:
					return {"error": ERR_INVALID_PARAMETER, "reason": "The country title is already in use"}
				title = choice
				messages.clear()
		else:
			title = Titles.automatic_choice(state, force, Titles.controlled_provinces(state, force.id))
	var buildings: Array[int] = []
	if title >= 0 and title != previous_title:
		buildings = Titles.assign(state, force, title)
	var abdication := former != null
	if abdication:
		state.han_dynasty_abolished = true
		state.shanyang_gong_completed = true
	var loyal := Peerage.grant(state, force, 0, 100 if abdication else 0)
	var atoms := _atoms(state, force, ruler, former, 0, force.country_name_code)
	var result := Battle.dialog(9336 if abdication else 9339, "", atoms)
	result["still_id"] = 68
	result["sound_id"] = 2
	result["restore_music"] = abdication
	messages.append(result)
	if abdication:
		messages.append(Battle.dialog(9324, RISE, atoms))
	if loyal:
		messages.append(Battle.dialog(9325, RISE, atoms))
	Journal.accession(state, force, ruler, title >= 0, abdication)
	return {"error": OK, "events": [_event(force, square, messages)], "buildings": buildings}


static func _accession_introduction(state: GameState, force: GameState.Force, ruler: GameState.Person, former: GameState.Person) -> Array[Dictionary]:
	var atoms := _atoms(state, force, ruler, former, 0)
	if former != null:
		var decree := {"type": "officer_dialogue", "speaker": former.id, "force": force.id,
			"text": Battle.dialog(9334, "", atoms)["text"], "music_id": 20, "music_loop": true}
		return [Battle.dialog(9333, "", atoms), decree, _speech(state, force, ruler, 9335, atoms)]
	return [Battle.dialog(9337, "", atoms), _speech(state, force, ruler, 9338, atoms)]


static func _promote(state: GameState, force: GameState.Force, emperor: GameState.Person) -> Dictionary:
	var ruler: GameState.Person = state.persons[force.ruler]
	var rank := force.rank - 1
	var atoms := _atoms(state, force, ruler, emperor, rank)
	var appointed := emperor != null
	var messages: Array[Dictionary] = []
	if _player(state, force):
		if appointed:
			var envoy := _messenger(state)
			messages.append(Battle.dialog(9340, "", atoms))
			messages.append({"type": "officer_dialogue", "speaker": envoy.id, "force": -1,
				"text": Battle.dialog(9341, "", atoms)["text"], "music_id": 20, "music_loop": true})
			messages.append({"type": "officer_dialogue", "speaker": ruler.id, "force": force.id,
				"text": Text._random_officer_line(state.rng, 9414 if ruler.honor <= 5 else 9415, atoms)})
		else:
			messages.append(Battle.dialog(9343, "", atoms))
			messages.append(_speech(state, force, ruler, 9344, atoms))
	var loyal := Peerage.grant(state, force, rank, 10)
	var result := Battle.dialog(9342 if appointed else 9345, NOTICE, atoms)
	result["restore_music"] = appointed
	messages.append(result)
	messages.append(Battle.dialog(9324, RISE, atoms))
	if loyal:
		messages.append(Battle.dialog(9325, RISE, atoms))
	Journal.peerage(state, force, ruler, _rank_name(rank), appointed)
	return _event(force, _square(state, ruler), messages)


static func _player(state: GameState, force: GameState.Force) -> bool:
	return force.id == state.player_force or (force.relation_flags & 1) != 0


static func _messenger(state: GameState) -> GameState.Person:
	for person: GameState.Person in state.persons.values():
		if person.character_key == 669:
			return person
	return null


static func _rank_name(rank: int) -> PackedByteArray:
	return Text._trim(Text._source_text(1652 + 2 * rank).slice(0, -3))


static func _atoms(state: GameState, force: GameState.Force, ruler: GameState.Person, emperor: GameState.Person, rank: int,
		country := PackedByteArray()) -> Dictionary:
	var force_name := state.force_name_bytes(force.id) if country.is_empty() else country
	return {0xd5: str(state.year).to_ascii_buffer(), 0xd7: str(state.month).to_ascii_buffer(),
		0x01da: Text._person_name(Text._officer_name(emperor if emperor != null else ruler)),
		0x1fc7: Text._name("name_inline_prefix", force_name), 0x1fc8: Text._person_name(_rank_name(rank)),
		0x1fc9: Text._name("military_inline_prefix", Text._officer_name(ruler))}


static func _speech(state: GameState, force: GameState.Force, ruler: GameState.Person, id: int, atoms: Dictionary) -> Dictionary:
	var texts := San9TextData.new()
	texts.load_bundle()
	var value := func(family: int, _slot: int, field: int) -> Variant:
		if family == 0:
			match field:
				0x91: return ruler.disposition
				0xf7: return int(ruler.female)
				0xda: return Text._person_name(Text._officer_name(ruler))
		if family == 3:
			return atoms.get(0x1f00 + field)
		return null
	var line := VM.new().prepare_with_entities(texts, id, value, Callable(), state.rng.randi(), state.story_mode)
	return {"type": "officer_dialogue", "speaker": ruler.id, "force": force.id, "text": line["display_bytes"]}


static func _square(state: GameState, ruler: GameState.Person) -> Vector2i:
	var site := state.building(ruler.location)
	return site.cell if site != null else state.armies[ruler.location].position / 5


static func _event(force: GameState.Force, square: Vector2i, messages: Array) -> Dictionary:
	return {"type": "court_peerage", "force": force.id, "square": square, "messages": messages}
