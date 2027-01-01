extends RefCounted
## The remaining three entries of the quarterly historical table, in order.

const Battle = preload("res://core/sim/historical_battle.gd")
const Reputation = preload("res://core/rules/reputation.gd")
const Peerage = preload("res://core/rules/peerage.gd")
const Titles = preload("res://core/rules/country_titles.gd")
const Availability = preload("res://core/rules/tactic_availability.gd")
const Text = preload("res://core/rules/battle_feedback.gd")
const Journal = preload("res://core/sim/campaign_journal.gd")
const NOTICE := "res://imported/messages/sound_27.wav"
const RISE := "res://imported/development/sound_5.wav"
const TIGERS := [2, 1, 9, 4, 23]
const YI_CITIES := [37, 38, 39, 40, 41, 42, 43]


static func settle(state: GameState, elapsed: int) -> Dictionary:
	if state.head_mode in [2, 9] or state.story_mode != GameState.StoryMode.HISTORICAL:
		return {}
	var people := {}
	for person: GameState.Person in state.persons.values():
		if not people.has(person.character_key):
			people[person.character_key] = person
	if elapsed >= 30:
		var recognition := _king(state, people.get(36))
		if not recognition.is_empty():
			return recognition
		recognition = _tigers(state, people)
		if not recognition.is_empty():
			return recognition
	return _memorial(state, people.get(45))


static func _king(state: GameState, ruler: GameState.Person) -> Dictionary:
	if "hanzhong" in state.historical_recognitions or state.han_dynasty_abolished or ruler == null or ruler.status != 0:
		return {}
	var realm := Battle.realm(state, state.person_force(ruler.id))
	var hanzhong: GameState.City = state.cities.get(38)
	if (realm == null or realm.rank < 2 or realm.reputation < 600 or hanzhong == null
			or hanzhong.military_status == 0 or Battle.realm(state, hanzhong.owner) != realm):
		return {}
	var rewarded := Peerage.grant(state, realm, 1, 20)
	var messages := _introduction(state, realm, 7528, 12)
	messages.append(Battle.dialog(9359, NOTICE, _values(state, realm)))
	_trust_messages(messages, state, realm, rewarded)
	return _event(state, realm, ruler, "hanzhong", messages)


static func _tigers(state: GameState, people: Dictionary) -> Dictionary:
	if "five_tigers" in state.historical_recognitions:
		return {}
	var members: Array[GameState.Person] = []
	for biography: int in TIGERS:
		var person: GameState.Person = people.get(biography)
		if person == null or person.status not in [1, 2, 3, 4]:
			return {}
		members.append(person)
	var realm := Battle.realm(state, state.person_force(members[0].id))
	if realm == null or not _player(state, realm):
		return {}
	if members.any(func(person: GameState.Person) -> bool: return Battle.realm(state, state.person_force(person.id)) != realm):
		return {}
	_add_trust(state, realm, 15)
	var learned := false
	for person: GameState.Person in members:
		_reward_loyalty(person, realm, 200)
		for tactic in [21, 28]:
			learned = Availability.learn(state, person, tactic) or learned
	var ruler: GameState.Person = state.persons[realm.ruler]
	var atoms := _values(state, realm)
	var messages := _introduction(state, realm, 7531, 15)
	messages.append(Battle.dialog(9368, NOTICE, atoms))
	messages.append(Battle.dialog(9324, RISE, atoms))
	messages.append(Battle.dialog(9369, RISE, atoms))
	if learned:
		messages.append(Battle.dialog(9370, RISE))
	Journal.historical_narration(state, realm, 11417)
	return _event(state, realm, ruler, "five_tigers", messages)


static func _memorial(state: GameState, author: GameState.Person) -> Dictionary:
	if "expedition_memorial" in state.historical_recognitions or author == null or author.status not in [1, 2, 3]:
		return {}
	var realm := Battle.realm(state, state.person_force(author.id))
	var luoyang: GameState.City = state.cities.get(15)
	if (realm == null or Titles.title(state, realm) != 1
			or luoyang == null or luoyang.military_status == 0 or luoyang.owner < 0 or Battle.realm(state, luoyang.owner) == realm):
		return {}
	for id: int in YI_CITIES:
		var city: GameState.City = state.cities.get(id)
		if city == null or city.military_status == 0 or Battle.realm(state, city.owner) != realm:
			return {}
	_add_trust(state, realm, 10)
	var rewarded := false
	var learned := false
	var controlled := _player(state, realm)
	for person: GameState.Person in state.persons.values():
		if person.status not in [0, 1, 2, 3] or Battle.realm(state, state.person_force(person.id)) != realm:
			continue
		if person.status != 0:
			rewarded = _reward_loyalty(person, realm, 15) or rewarded
		if controlled:
			for tactic in [11, 15]:
				learned = Availability.learn(state, person, tactic) or learned
	var messages := _introduction(state, realm, 7530, 14)
	messages.append(Battle.dialog(9366, NOTICE, _values(state, realm)))
	_trust_messages(messages, state, realm, rewarded)
	if learned:
		messages.append(Battle.dialog(9367, RISE))
	Journal.historical_narration(state, realm, 11416)
	return _event(state, realm, author, "expedition_memorial", messages)


static func _player(state: GameState, realm: GameState.Force) -> bool:
	return state.player_force == realm.id or (realm.relation_flags & 1) != 0


static func _introduction(state: GameState, realm: GameState.Force, title: int, movie: int) -> Array[Dictionary]:
	var messages: Array[Dictionary] = []
	if _player(state, realm):
		messages.append(Battle.dialog(title))
		messages.append({"type": "movie", "id": movie})
	return messages


static func _values(state: GameState, realm: GameState.Force) -> Dictionary:
	var ruler: GameState.Person = state.persons[realm.ruler]
	return {0xd5: str(state.year).to_ascii_buffer(), 0xd7: str(state.month).to_ascii_buffer(),
		0x1fc7: Text._name("name_inline_prefix", state.force_name_bytes(realm.id)),
		0x1fc9: Text._name("military_inline_prefix", Text._officer_name(ruler))}


static func _trust_messages(messages: Array[Dictionary], state: GameState, realm: GameState.Force, loyalty: bool) -> void:
	var atoms := _values(state, realm)
	messages.append(Battle.dialog(9324, RISE, atoms))
	if loyalty:
		messages.append(Battle.dialog(9325, RISE, atoms))


static func _reward_loyalty(person: GameState.Person, realm: GameState.Force, amount: int) -> bool:
	var before := int(person.force_affinity[realm.id])
	person.force_affinity[realm.id] = mini(255, before + amount)
	return person.force_affinity[realm.id] > before


static func _add_trust(state: GameState, realm: GameState.Force, amount: int) -> void:
	realm.base_reputation = mini(1000, realm.base_reputation + amount)
	realm.reputation = Reputation.calculate(state, realm.id)


static func _event(state: GameState, realm: GameState.Force, actor: GameState.Person, key: String, messages: Array[Dictionary]) -> Dictionary:
	state.historical_recognitions.append(key)
	var site := state.building(actor.location)
	var square: Vector2i = site.cell if site != null else state.armies[actor.location].position / 5
	return {"type": "historical_recognition", "force": realm.id, "square": square, "messages": messages}
