extends RefCounted
## Community encounters in a player court's territory.

const Feedback := preload("res://core/rules/battle_feedback.gd")
const Reputation := preload("res://core/rules/reputation.gd")
const VOLUNTEER_CHOICES := ["a4b9bfd5", "a9dab5b4"] # 允諾、拒絕
const ANNOUNCEMENT := ""
const ACCEPT_SOUND := "res://imported/development/sound_5.wav"
const DECLINE_SOUND := "res://imported/development/sound_6.wav"
const DISASTERS := ["a7f2e8d9", "ac78a4f4", "ba70a6ac", "bd45accc"] # 旱魃、洪水、歉收、瘟疫
const BRIBE_VISITORS := ["b0d3a448", "a978a64f"] # 商人、官吏
const BRIBE_CHOICES := ["a4b9bfd5", "ad6ea844b06ca55b", "a9dab5b4"]
const PERMIT_CHOICES := ["a4b9bfd5", "ad6ea844aaf7bffa", "a9dab5b4"]
const FESTIVAL_CHOICES := ["a4b9bfd5", "a9dab5b4", "b342b1d9"]
const TRAINING_CHOICES := ["c0b3a4b9", "a9f1b1f3"] # 應允、放棄
const TRAINING_GROUPS := {50: 4, 53: 2, 54: 4, 55: 2, 56: 2, 57: 2}
const TRAINING_NAMES := {2: "a47dc34d", 4: "a4f4ad78"} # 弓騎、水軍
const TRAINING_COST := 500
const OFFERED_BRIBE := 50
enum Relief { MONEY, FOOD, IGNORE }
enum PaymentReply { ACCEPT, ASK_FOR_MONEY, REFUSE }
enum FestivalReply { JOIN, DECLINE, PUNISH }


static func _local_court(state: GameState, party: GameState.Army) -> GameState.Force:
	var owner: GameState.Force = state.forces[party.owner]
	var court: GameState.Force = state.forces[owner.parent_force]
	var site := CampaignLoader.exploration_site(state, party.exploration_site)
	if state.head_mode in [2, 9] or site == null:
		return null
	if court.id != state.player_force and (court.relation_flags & 1) == 0:
		return null
	var destination_owner: GameState.Force = state.forces.get(site.owner)
	return court if destination_owner != null and destination_owner.parent_force == court.id else null


static func volunteers_eligible(state: GameState, party: GameState.Army) -> bool:
	var court := _local_court(state, party)
	if court == null or state.season() not in [0, 2] or court.base_reputation >= 300:
		return false
	var troops := 0
	for group in [state.cities, state.facilities, state.armies]:
		for unit: RefCounted in group.values():
			var district: GameState.Force = state.forces.get(unit.owner)
			if district != null and district.parent_force == court.id and unit.military_status != 0:
				troops += unit.soldiers
	return troops < 20000


static func prepare_volunteers(state: GameState, party: GameState.Army) -> bool:
	return volunteers_eligible(state, party) and state.rng.randi_range(0, 99) < state.persons[party.officers[0]].effective_leadership / 6


static func volunteer_proposal(state: GameState, party: GameState.Army) -> Dictionary:
	var site := CampaignLoader.exploration_site(state, party.exploration_site)
	var offered := _offered(state, party)
	var messages: Array[Dictionary] = [
		{"type": "dialog", "text": _line(state, party, 7846, offered), "sound_path": ANNOUNCEMENT},
		_speech(state, party, 7925, offered)]
	return {"type": "scripted_dialogue", "square": site.cell, "messages": messages,
		"question": _line(state, party, 8013, offered)}


static func resolve_volunteers(state: GameState, party: GameState.Army, accepted: bool) -> Dictionary:
	var home := state.building(party.personnel_site)
	if home == null or home.owner != party.owner or home.military_status == 0:
		return {"error": ERR_UNAVAILABLE, "reason": "Volunteers need the officer's receiving garrison"}
	var capacity := GameState.garrison_capacity(home)
	var recruits := mini(_offered(state, party), capacity - home.soldiers) if accepted else 0
	home.soldiers += recruits
	var display_site := home if accepted else CampaignLoader.exploration_site(state, party.exploration_site)
	var messages: Array[Dictionary] = [
		_speech(state, party, 7927 if accepted else 7928, recruits),
		{"type": "dialog", "text": _line(state, party, 7926 if accepted else 7929, recruits),
			"sound_path": ACCEPT_SOUND if accepted else ANNOUNCEMENT}]
	return {"error": OK, "event": {"type": "scripted_dialogue", "square": display_site.cell,
		"messages": messages, "volunteers": recruits}}


static func prepare_disaster(state: GameState, party: GameState.Army) -> bool:
	var court := _local_court(state, party)
	if court == null or court.base_reputation >= 250:
		return false
	var owner: GameState.Force = state.forces[party.owner]
	var scout: GameState.Person = state.persons[party.officers[0]]
	return (owner.funds > 3000 and owner.food > 3000
		and state.rng.randi_range(0, 99) < scout.effective_politics / 20)


static func disaster_proposal(state: GameState, party: GameState.Army) -> Dictionary:
	var site := CampaignLoader.exploration_site(state, party.exploration_site)
	var scout: GameState.Person = state.persons[party.officers[0]]
	var costs := _relief_costs(scout)
	var choices: Array[PackedByteArray] = [
		("ac49bb50aaf7bffa" + str(costs.x).to_ascii_buffer().hex_encode() + "00").hex_decode(),
		("ac49bb50a74cc2b3" + str(costs.y).to_ascii_buffer().hex_encode() + "00").hex_decode(),
		"b54cb5f800".hex_decode()]
	var messages: Array[Dictionary] = [
		{"type": "dialog", "text": _line(state, party, 7922), "sound_path": ANNOUNCEMENT},
		_speech(state, party, 7923)]
	return {"type": "scripted_dialogue", "square": site.cell, "messages": messages,
		"question": _line(state, party, 8012), "choices": choices, "cancel": Relief.IGNORE}


static func resolve_disaster(state: GameState, party: GameState.Army, choice: int) -> Dictionary:
	if choice not in Relief.values():
		return {"error": ERR_INVALID_PARAMETER, "reason": "Choose money, grain, or ignore"}
	var owner: GameState.Force = state.forces[party.owner]
	var court: GameState.Force = state.forces[owner.parent_force]
	var costs := _relief_costs(state.persons[party.officers[0]])
	var declined := choice == Relief.IGNORE
	if choice == Relief.MONEY:
		owner.funds = maxi(0, owner.funds - costs.x)
	elif choice == Relief.FOOD:
		owner.food = maxi(0, owner.food - costs.y)
	_change_reputation(state, court, -2 if declined else 2)
	var messages: Array[Dictionary] = [
		_speech(state, party, 7924 if declined else 7847),
		{"type": "dialog", "text": _line(state, party, 7858 if declined else 7857),
			"sound_path": DECLINE_SOUND if declined else ACCEPT_SOUND}]
	return {"error": OK, "event": {"type": "scripted_dialogue", "square": CampaignLoader.exploration_site(state, party.exploration_site).cell,
		"messages": messages}}


static func prepare_visitors(state: GameState, party: GameState.Army) -> int:
	var court := _local_court(state, party)
	if court == null or court.base_reputation >= 250:
		return GameState.ExplorationChoice.NONE
	var scout: GameState.Person = state.persons[party.officers[0]]
	if court.base_reputation < 70 and state.rng.randi_range(0, 99) < scout.effective_intelligence / 15:
		return GameState.ExplorationChoice.BRIBE
	if state.rng.randi_range(0, 99) < scout.effective_politics / 15:
		return GameState.ExplorationChoice.TRAVEL_PERMIT
	if state.season() in [0, 2] and state.rng.randi_range(0, 99) < scout.effective_politics / 34:
		return GameState.ExplorationChoice.FESTIVAL
	return GameState.ExplorationChoice.NONE


static func visitor_proposal(state: GameState, party: GameState.Army) -> Dictionary:
	var notice := 7939
	var question := 8016
	var offer := 0
	var captions := PERMIT_CHOICES
	var cancel: int = PaymentReply.REFUSE
	match party.exploration_choice:
		GameState.ExplorationChoice.BRIBE:
			notice = 7934
			question = 8015
			captions = BRIBE_CHOICES
			offer = OFFERED_BRIBE
		GameState.ExplorationChoice.FESTIVAL:
			notice = 7944
			question = 8017
			captions = FESTIVAL_CHOICES
			cancel = FestivalReply.DECLINE
	var intro := {"type": "dialog", "text": _line(state, party, notice), "sound_path": ANNOUNCEMENT}
	if party.exploration_choice == GameState.ExplorationChoice.FESTIVAL:
		intro["still_id"] = 61
		intro["sound_id"] = -1
	var choices: Array[PackedByteArray] = []
	for caption: String in captions:
		choices.append((caption + "00").hex_decode())
	return {"type": "scripted_dialogue", "square": CampaignLoader.exploration_site(state, party.exploration_site).cell,
		"messages": [intro, _speech(state, party, notice + 1, offer)], "question": _line(state, party, question, offer),
		"choices": choices, "cancel": cancel}


static func resolve_visitors(state: GameState, party: GameState.Army, choice: int) -> Dictionary:
	if choice not in PaymentReply.values():
		return {"error": ERR_INVALID_PARAMETER, "reason": "Choose one of the three visitor replies"}
	var owner: GameState.Force = state.forces[party.owner]
	var court: GameState.Force = state.forces[owner.parent_force]
	var messages: Array[Dictionary] = []
	var delta: int
	if party.exploration_choice == GameState.ExplorationChoice.FESTIVAL:
		delta = [2, 0, -4][choice]
		messages.append(_speech(state, party, [7946, 7947, 7949][choice]))
		if choice == FestivalReply.DECLINE:
			messages.append({"type": "dialog", "text": _line(state, party, 7948), "sound_path": ANNOUNCEMENT})
		elif choice == FestivalReply.PUNISH:
			messages.append({"type": "dialog", "text": _line(state, party, 7950), "sound_id": 3})
	else:
		var bribe := party.exploration_choice == GameState.ExplorationChoice.BRIBE
		var scout: GameState.Person = state.persons[party.officers[0]]
		var payment := OFFERED_BRIBE if bribe and choice == PaymentReply.ACCEPT else 0
		if choice == PaymentReply.ASK_FOR_MONEY:
			payment = scout.effective_politics * 2 + (OFFERED_BRIBE if bribe else 10)
		var approved := choice == (PaymentReply.REFUSE if bribe else PaymentReply.ACCEPT)
		delta = 2 if approved else -2
		messages.append(_speech(state, party, (7936 if bribe else 7941) + choice, payment))
		var received := mini(payment, 1000000 - owner.funds)
		if received > 0:
			owner.funds += received
			messages.append({"type": "dialog",
				"text": Feedback.resource_increase_text(state, owner, received), "sound_path": ACCEPT_SOUND})
	if delta != 0:
		_change_reputation(state, court, delta)
		messages.append({"type": "dialog", "text": _line(state, party, 7857 if delta > 0 else 7858),
			"sound_path": ACCEPT_SOUND if delta > 0 else DECLINE_SOUND})
	return {"error": OK, "event": {"type": "scripted_dialogue", "square": CampaignLoader.exploration_site(state, party.exploration_site).cell,
		"messages": messages}}


static func training_eligible(state: GameState, party: GameState.Army) -> bool:
	var group: int = TRAINING_GROUPS.get(party.exploration_site, -1)
	if group < 0 or state.head_mode in [2, 9]:
		return false
	var district: GameState.Force = state.forces[party.owner]
	var scout: GameState.Person = state.persons[party.officers[0]]
	if district.funds <= 2500 or scout.proficiency[group] >= 600:
		return false
	var troops := 0
	for units: Dictionary in [state.cities, state.facilities, state.armies]:
		for unit: RefCounted in units.values():
			if unit.owner == district.id:
				troops += unit.soldiers
	return troops > 10000


static func prepare_training(state: GameState, party: GameState.Army) -> bool:
	return training_eligible(state, party) and state.rng.randi_range(0, 99) < state.persons[party.officers[0]].effective_leadership / 5


static func training_proposal(state: GameState, party: GameState.Army) -> Dictionary:
	var subject := String(TRAINING_NAMES[TRAINING_GROUPS[party.exploration_site]]).hex_decode()
	return {"type": "scripted_dialogue", "square": CampaignLoader.exploration_site(state, party.exploration_site).cell,
		"messages": [{"type": "dialog", "text": _line(state, party, 7989, 0, subject), "sound_path": ANNOUNCEMENT}],
		"question": _line(state, party, 7990, TRAINING_COST, subject)}


static func resolve_training(state: GameState, party: GameState.Army, accepted: bool) -> Dictionary:
	var group: int = TRAINING_GROUPS[party.exploration_site]
	var subject := String(TRAINING_NAMES[group]).hex_decode()
	var messages: Array[Dictionary] = []
	if accepted:
		var scout: GameState.Person = state.persons[party.officers[0]]
		var study := scout.effective_leadership / 4
		scout.proficiency[group] = mini(scout.proficiency[group] + study, 1000)
		var district: GameState.Force = state.forces[party.owner]
		district.funds = maxi(0, district.funds - TRAINING_COST)
		messages.append({"type": "dialog", "text": _line(state, party, 7991, 0, subject),
			"still_id": 48 if group == 4 else 47, "sound_id": 8})
		var gain_text := 7992 if study > 18 else (7993 if study > 8 else 7994)
		messages.append({"type": "dialog", "text": _line(state, party, gain_text, 0, subject), "sound_path": ACCEPT_SOUND})
	else:
		messages.append({"type": "dialog", "text": _line(state, party, 7995, 0, subject), "sound_path": ANNOUNCEMENT})
	return {"error": OK, "event": {"type": "scripted_dialogue", "square": CampaignLoader.exploration_site(state, party.exploration_site).cell,
		"messages": messages}}


static func _change_reputation(state: GameState, court: GameState.Force, delta: int) -> void:
	court.base_reputation = clampi(court.base_reputation + delta, 0, 1000)
	court.reputation = Reputation.calculate(state, court.id)


static func _relief_costs(scout: GameState.Person) -> Vector2i:
	return Vector2i(4 * maxi(0, 120 - scout.politics), 6 * maxi(0, 120 - scout.intelligence))


static func _offered(state: GameState, party: GameState.Army) -> int:
	return state.persons[party.officers[0]].effective_leadership * 20


static func _speech(state: GameState, party: GameState.Army, message: int, amount := 0,
		subject: PackedByteArray = PackedByteArray()) -> Dictionary:
	return resident_speech(state, _line(state, party, message, amount, subject))


static func resident_speech(state: GameState, text: PackedByteArray, character_key := 671) -> Dictionary:
	# The original looks up this narrative figure by character key.
	var speaker := -1
	for person: GameState.Person in state.persons.values():
		if person.character_key == character_key:
			speaker = person.id
			break
	return {"type": "officer_dialogue", "speaker": speaker, "force": -1, "sound_id": 170, "text": text}


static func _line(state: GameState, party: GameState.Army, message: int, amount := 0,
		subject: PackedByteArray = PackedByteArray(), item: GameState.Treasure = null) -> PackedByteArray:
	var scout: GameState.Person = state.persons[party.officers[0]]
	var court: int = state.forces[party.owner].parent_force
	var location: int = party.personnel_site if message in [7855, 7926] else party.exploration_site
	var place := CampaignLoader.exploration_site(state, location)
	var scout_name := Feedback._person_name(Feedback._officer_name(scout))
	if subject.is_empty():
		var label: String = BRIBE_VISITORS[party.exploration_roll % 2] if message == 7934 else DISASTERS[state.season()]
		subject = label.hex_decode()
	var atoms := {0x01da: scout_name, 0x02da: scout_name,
		0x3d9e: Feedback.place_name(state, place, 0x3d9e),
		0x1fc7: Feedback._name("name_inline_prefix", state.force_name_bytes(court)),
		0x79: subject}
	if item != null:
		atoms[0x1543] = Feedback._name("name_inline_prefix", item.name_code)
	var raw := Feedback._source_text(message)
	if raw[0] == 1 and raw[1] == 0x53:
		var variants := raw.slice(6).hex_encode().split("050505", false)
		var presentation_rng := RandomNumberGenerator.new()
		presentation_rng.state = state.rng.state ^ message
		raw = variants[presentation_rng.randi_range(0, variants.size() - 1)].hex_decode()
	return Feedback._render_bytes(raw, atoms, [amount])
