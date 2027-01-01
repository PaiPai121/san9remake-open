extends RefCounted
## PK recommendations, lessons and appointment to the officer roster.

const SOURCE := "res://assets/original/art/pk-training.json"
const PORTRAITS := 50
const FIRST_GRADUATE := 800
const GRADUATE_LIMIT := 850
const FIRST_PORTRAIT := 786
const AGE_CUTOFFS := [4, 9, 21, 31, 34, 36, 40, 44, 48, 49]
const AGES := [[15, 17], [18, 20], [21, 24], [25, 29], [30, 32]]
const ADVANCED_TACTICS := [2, 5, 8, 11, 14, 18, 22, 26, 29, 30]
const PROFICIENCY_CAP_TACTICS := [2, 5, 8, 11, 14, 18, 22, 26, 30]
const FIRST_GROUP_TACTICS := [0, 3, 6, 9, 12, 15, 19, 23, 27]
const LESSON_TEMPERAMENTS := ["calm", "bold", "bold", "cautious"]
const Compatibility := preload("res://core/rules/patrol.gd")
const Commander := preload("res://core/rules/city_commander.gd")
const CourseEvents := preload("res://core/sim/officer_training_events.gd")
const Definitions := preload("res://core/data/army_definitions.gd")
enum Recommendation {WEAPON_TACTIC, CITY_CAPTURE, PRISONER_CAPTURE}
static var _source: Dictionary


static func source_data() -> Dictionary:
	if _source.is_empty():
		_source = JSON.parse_string(FileAccess.get_file_as_string(SOURCE))
	return _source


static func recommend_after_critical_tactic(state: GameState, force_id: int, officer: GameState.Person, tactic: int) -> void:
	if tactic not in range(12):
		return
	_register(state, force_id, officer, Recommendation.WEAPON_TACTIC, tactic)


static func recommend_after_city_capture(state: GameState, winner: GameState.Army) -> void:
	_register_commander(state, winner, Recommendation.CITY_CAPTURE)


static func recommend_after_prisoner_capture(state: GameState, holder: RefCounted) -> void:
	_register_commander(state, holder, Recommendation.PRISONER_CAPTURE)


static func _register_commander(state: GameState, military: RefCounted, cause: Recommendation) -> void:
	var commander: int
	if military is GameState.Army:
		if military.officers.is_empty():
			return
		commander = military.officers[0]
	else:
		commander = military.commander
	var officer: GameState.Person = state.persons.get(commander)
	if officer == null or officer.status not in [0, 1, 2, 3]:
		commander = Commander.best_officer(state, military.officers)
		officer = state.persons.get(commander)
	if officer != null and officer.status in [0, 1, 2, 3]:
		_register(state, military.owner, officer, cause)


static func _register(state: GameState, force_id: int, officer: GameState.Person, cause: Recommendation, tactic := -1) -> void:
	if not state.train_rankers or state.player_force < 0 or state.head_mode in [2, 9]:
		return
	if state.forces[force_id].parent_force != state.player_force or state.trainee_recommendation.has("training"):
		return
	var abilities := [officer.leadership, officer.strength, officer.intelligence, officer.politics]
	var candidate := _make_candidate(state, abilities)
	if candidate.is_empty():
		return
	state.trainee_recommendation = {"force": state.player_force, "recommender": officer.id, "tactic": tactic,
		"cause": cause, "abilities": abilities, "candidate": candidate}


static func open_period(state: GameState, elapsed_days: int, response: Dictionary) -> Dictionary:
	var record := state.trainee_recommendation
	if record.is_empty() or state.head_mode in [2, 9]:
		return {"error": OK}
	var force_id: int = record["force"]
	var force: GameState.Force = state.forces.get(force_id)
	if force == null or force_id != state.player_force or not state.persons.has(force.ruler):
		return {"error": OK}
	if record.has("training"):
		return _advance_training(state, record, force, response)
	if not state.train_rankers or elapsed_days < 10 or state.day > 10:
		return {"error": OK}
	return _consider_recommendation(state, record, force_id, response)


static func _available_mentors(state: GameState, force_id: int) -> Array[int]:
	var result: Array[int] = []
	for officer: GameState.Person in state.persons.values():
		if officer.status in [0, 1, 2, 3] and state.person_force(officer.id) == force_id:
			result.append(officer.id)
	result.sort()
	return result


static func _consider_recommendation(state: GameState, record: Dictionary, force_id: int, response: Dictionary) -> Dictionary:
	var mentors := _available_mentors(state, force_id)
	var graduates := 0
	var force_graduates := 0
	for id in range(FIRST_GRADUATE, GRADUATE_LIMIT):
		if state.persons.has(id):
			graduates += 1
			force_graduates += int(state.person_force(id) == force_id)
	if mentors.is_empty() or graduates >= PORTRAITS:
		return {"error": OK}
	var chance := maxi((10 - force_graduates) * 10 - mentors.size(), 10)
	if state.rng.randi_range(0, 99) >= chance:
		return {"error": OK}
	if response.is_empty():
		return {"error": ERR_BUSY, "choice": "trainee_coaching", "campaign": state, "mentors": mentors}
	var mentor: int = response["mentor"]
	var policy: int = response["policy"]
	if not mentors.has(mentor) or policy not in range(3):
		return {"error": ERR_INVALID_PARAMETER}
	record["training"] = {"mentor": mentor, "policy": policy, "remaining": 9}
	_initialize_training(state, record)
	return {"error": OK}


static func _advance_training(state: GameState, record: Dictionary, force: GameState.Force, response: Dictionary) -> Dictionary:
	var training: Dictionary = record["training"]
	if not training.has("skills"):
		_initialize_training(state, record)
	training.merge({"story_history": [], "absence": CourseEvents.Absence.PRESENT, "extended": false})
	var events: Array[Dictionary] = []
	var returning: int = training["absence"]
	if returning != CourseEvents.Absence.PRESENT:
		if not CourseEvents.try_return(training, state.rng):
			return {"error": OK}
		training["absence"] = CourseEvents.Absence.PRESENT
	else:
		training["remaining"] = maxi(0, int(training["remaining"]) - 1)
	var mentor: GameState.Person = state.persons[training["mentor"]]
	if mentor.status not in [0, 1, 2, 3] or state.person_force(mentor.id) != force.id:
		var mentors := _available_mentors(state, force.id)
		if not response.has("mentor") and not mentors.is_empty():
			return {"error": ERR_BUSY, "choice": "trainee_coaching", "campaign": state, "mentors": mentors, "replacement": true}
		if mentors.is_empty():
			return {"error": OK}
		if not mentors.has(response["mentor"]) or int(response["policy"]) not in range(3):
			return {"error": ERR_INVALID_PARAMETER, "reason": "The replacement mentor or policy is no longer available"}
		training["mentor"] = int(response["mentor"])
		training["policy"] = int(response["policy"])
		training["attitude"] = 2 if training["policy"] == 2 else 1
		mentor = state.persons[training["mentor"]]
	if returning != CourseEvents.Absence.PRESENT:
		events.append({"type": "trainee_story", "story": "return", "origin": returning, "record": record.duplicate(true)})
	elif not response.has("mentor"):
		var story := CourseEvents.review_schedule(record, mentor, state.rng)
		if story.is_empty():
			var tactics := _training_tactics(state)
			var offer := CourseEvents.consider_lesson_choice(record, mentor, tactics, state.rng)
			if offer.is_empty():
				story = CourseEvents.teach_tactic(record, mentor, tactics, state.rng)
				if story.is_empty():
					story = CourseEvents.review_attitude(record, mentor, state.year, state.rng)
			elif not offer["options"].is_empty():
				if not response.has("lesson"):
					return {"error": ERR_BUSY, "choice": "trainee_lesson", "campaign": state, "options": offer["options"]}
				var option: int = response["lesson"]
				if option not in offer["options"]:
					return {"error": ERR_INVALID_PARAMETER, "reason": "The selected PK lesson is no longer available"}
				if option == CourseEvents.MENTOR_CHOICE:
					option = offer["delegated"]
				story = CourseEvents.resolve_lesson_choice(record, mentor, option, tactics, state.rng)
		if not story.is_empty():
			story.merge({"type": "trainee_story", "record": record.duplicate(true)})
			events.append(story)
	if training["absence"] != CourseEvents.Absence.PRESENT:
		return {"error": OK, "events": events}
	if training["remaining"] in [2, 4, 6, 8]:
		training["last_lesson"] = _practice(state, record, mentor)
	elif training["remaining"] == 5:
		events.append({"type": "trainee_progress", "record": record.duplicate(true)})
	elif training["remaining"] == 0:
		var graduate := _graduate(state, record, force)
		if graduate != null:
			events.append({"type": "trainee_graduated", "record": record, "officer": graduate.id,
				"assessment": _tactics_assessment(state, graduate, int(training["policy"]))})
			state.trainee_recommendation = {}
	return {"error": OK, "events": events}


static func _graduate(state: GameState, record: Dictionary, force: GameState.Force) -> GameState.Person:
	var ruler: GameState.Person = state.persons[force.ruler]
	var army: GameState.Army = state.armies.get(ruler.location)
	var site_id := ruler.location if army == null else (army.personnel_site if army.personnel_site >= 0 else army.source_city)
	var site := state.building(site_id)
	if site == null or not state.forces.has(site.owner) or state.forces[site.owner].parent_force != force.id:
		return null
	var person := GameState.Person.new()
	person.id = FIRST_GRADUATE
	while state.persons.has(person.id):
		person.id += 1
	if person.id >= GRADUATE_LIMIT:
		return null
	var profile: Dictionary = record["candidate"]
	var training: Dictionary = record["training"]
	var source := source_data()
	var surname: Dictionary = source["surnames"]["names"][profile["surname"]]
	person.female = profile["female"]
	var given_key := "female_given_names" if person.female else "male_given_names"
	var given_name: Dictionary = source[given_key]["names"][profile["given_name"]]
	person.surname = surname["text"]
	person.given_name = given_name["text"]
	person.surname_code = String(surname["bytes"]).hex_decode()
	person.given_name_code = String(given_name["bytes"]).hex_decode()
	person.name_sort_key = int(source["surname_order"]["values"][profile["surname"]])
	person.location = site_id
	person.status = 3
	person.rank = -1
	person.parent = -1
	person.home_site = -1
	person.formation_position = 9
	person.default_tactic = -1
	person.emblem = -1
	person.portrait = int(profile["portrait"])
	person.character_key = 900 + person.id - 800
	person.birth_year_offset = int(training["birth_year"]) - 130
	person.service_year_offset = state.year - 130
	person.compatibility = int(training["compatibility"])
	person.honor = int(training["honor"])
	person.ambition = int(training["ambition"])
	person.disposition = int(training["disposition"])
	person.lifespan = int(training["lifespan"])
	person.proficiency.assign(training["proficiency"])
	person.proficiency_talents = int(training["talents"]) << 3
	person.skill_levels.assign(training["skills"].map(func(learned: int) -> int: return learned * 2))
	person.tactic_count = person.skill_levels.count(2)
	var ability_fields := ["leadership", "strength", "intelligence", "politics"]
	for ability in 4:
		var value: int = profile["current"][ability]
		person.set(ability_fields[ability], value)
		person.set("effective_" + ability_fields[ability], value)
	person.force_affinity.resize(50)
	var realm_data: Array = CampaignLoader.region_reference(state.scenario_id)["forces"]
	for id in realm_data.size():
		if realm_data[id]["valid"]:
			person.force_affinity[id] = 50
	person.force_affinity[force.id] = 75 + (50 - mini(50, Compatibility.compatibility_distance(person.compatibility, ruler.compatibility))) / 2
	state.persons[person.id] = person
	site.officers.append(person.id)
	Commander.select(state, site)
	return person


static func _tactics_assessment(state: GameState, officer: GameState.Person, policy: int) -> Dictionary:
	var full: Array[int] = []
	var advanced: Array[int] = []
	var total := 0
	for group in 9:
		var score := officer.proficiency[group]
		total += score
		var cap: int = PROFICIENCY_CAP_TACTICS[group]
		var attribute := officer.strength if group < 4 else (officer.leadership if group < 6 else officer.intelligence)
		if attribute < 80 or officer.skill_levels[cap] == 0:
			continue
		var threshold := Definitions.learning_threshold(state, cap)
		if score >= threshold / 2:
			advanced.append(group)
		if score >= threshold * 2 / 3 and not officer.skill_levels.slice(FIRST_GROUP_TACTICS[group], cap + 1).has(0):
			full.append(group)
	var complete := full.size() >= 2
	var honors := full if complete else advanced
	if honors.size() >= 2:
		var first: int = honors.pop_at(state.rng.randi_range(0, honors.size() - 1))
		var second: int = honors[state.rng.randi_range(0, honors.size() - 1)]
		return {"message": 0x3202 if complete else 0x3205, "groups": [first, second]}
	var message := 0x3208 if policy == 2 and total < 301 else (0x320b if policy != 2 and total < 151 else 0x320e)
	return {"message": message}


static func _training_tactics(state: GameState) -> Array:
	var defaults := Definitions.tactic_learning_requirements()
	if state.companion_tactic_parameters.is_empty():
		return defaults
	var tactics := defaults.duplicate()
	for key: String in state.companion_tactic_parameters:
		var id := int(key)
		tactics[id] = [defaults[id][0], Definitions.learning_threshold(state, id)]
	return tactics


static func _initialize_training(state: GameState, record: Dictionary) -> void:
	var training: Dictionary = record["training"]
	var profile: Dictionary = record["candidate"]
	var ruler: GameState.Person = state.persons[state.forces[record["force"]].ruler]
	var sponsor: GameState.Person = state.persons[record["recommender"]]
	var rng := state.rng
	var abilities: Array = profile["current"]
	var tactics := _training_tactics(state)
	var skills: Array[int] = []
	var proficiency: Array[int] = []
	skills.resize(tactics.size())
	skills.fill(0)
	proficiency.resize(9)
	proficiency.fill(0)
	var first_tactic: int = record["tactic"]
	if first_tactic >= 0:
		var tier := first_tactic % 3
		var aptitude: int = abilities[0] + abilities[2]
		if tier >= 1 and aptitude > 119:
			if tier == 2 and aptitude >= 150:
				skills[first_tactic - 2] = 1
				skills[first_tactic - 1] = 1
			else:
				skills[first_tactic - tier] = 1
				first_tactic = first_tactic - tier + 1
		else:
			first_tactic -= tier
		skills[first_tactic] = 1
	elif record.get("cause") == Recommendation.CITY_CAPTURE and rng.randi_range(0, 99) < 30:
		skills[19] = 1
	for id in 31:
		var chance := mini(50, int(abilities[2])) if sponsor.skill_levels[id] > 0 else 10
		if skills[id] == 0 and id not in ADVANCED_TACTICS and rng.randi_range(0, 99) < chance:
			skills[id] = 1
	var talents := 0
	for id in tactics.size():
		if skills[id] > 0:
			var group := int(tactics[id][0])
			proficiency[group] = mini(1000, proficiency[group] + int(tactics[id][1]) / 3 + rng.randi_range(0, 49))
			talents |= 1 << group
	var martial := clampi((int(abilities[0]) + int(abilities[1]) - 100) / 20 + 2, 0, 5)
	var civil := clampi((int(abilities[2]) + int(abilities[3]) - 80) / 20, 0, 3)
	for _index in martial:
		talents |= 1 << rng.randi_range(0, 5)
	for _index in civil:
		talents |= 1 << rng.randi_range(6, 8)
	training.merge({"initial": abilities.duplicate(), "proficiency": proficiency, "skills": skills,
		"talents": talents, "attitude": 2 if training["policy"] == 2 else 1,
		"compatibility": posmod(ruler.compatibility + rng.randi_range(-10, 10), 150) if rng.randi_range(0, 99) < 80 else rng.randi_range(0, 149),
		"honor": _inherit_trait(rng, sponsor.honor), "ambition": _inherit_trait(rng, sponsor.ambition),
		"disposition": sponsor.disposition if rng.randi_range(0, 99) < 50 else rng.randi_range(0, 3),
		"lifespan": rng.randi_range(2, 7), "birth_year": profile.get("birth_year", state.year - int(profile["age"]) + 1),
		"story_history": [], "absence": CourseEvents.Absence.PRESENT, "extended": false})


static func _inherit_trait(rng: RandomNumberGenerator, original: int) -> int:
	return clampi(original + rng.randi_range(-2, 2), 0, 15) if rng.randi_range(0, 99) < 50 else rng.randi_range(0, 15)


static func _practice(state: GameState, record: Dictionary, mentor: GameState.Person) -> Dictionary:
	var training: Dictionary = record["training"]
	var profile: Dictionary = record["candidate"]
	var mentor_values: Array[int] = [mentor.leadership, mentor.strength, mentor.intelligence, mentor.politics]
	var yields: Dictionary = source_data()["lesson_yields"]
	var index := int(training["policy"]) + int(training["attitude"]) * 3
	var scale := int(yields[LESSON_TEMPERAMENTS[training["disposition"]]]["values"][index])
	var base := 3
	for value in mentor_values:
		base += maxi(1, value / 24)
	var spread := maxi(0, 11 - base) + 26 - base
	var growth := base + state.rng.randi_range(0, spread - 1) * scale / 100
	var total := mentor.leadership + mentor.strength + mentor.intelligence + mentor.politics
	var gains: Array[int] = []
	var distributed := 0
	for value in mentor_values:
		var gain := growth * value / total
		gains.append(gain)
		distributed += gain
	for ability in 4:
		var potential: int = profile["potential"][ability]
		profile["current"][ability] = mini(potential, int(profile["current"][ability]) + gains[ability] + int(distributed != growth))
	return _practice_proficiency(state, training, mentor, int(yields["proficiency"]["values"][index]))


static func _practice_proficiency(state: GameState, training: Dictionary, mentor: GameState.Person, value: int) -> Dictionary:
	var learned: Array = training["skills"]
	var proficiency: Array = training["proficiency"]
	var groups: Array[int] = []
	for group in 9:
		if mentor.disposition == 0:
			groups.append(group)
			continue
		if proficiency[group] >= 1000:
			continue
		var mastered: bool = learned[PROFICIENCY_CAP_TACTICS[group]] > 0
		var gifted := (int(training["talents"]) & (1 << group)) != 0
		if mentor.disposition == 2 and gifted and not mastered:
			groups.append(group)
		elif mentor.disposition == 3 and not mastered and _has_tactic_in_group(mentor.skill_levels, learned, group):
			groups.append(group)
		elif mentor.disposition == 1 and not learned.has(1):
			groups.append(group)
	var count := mini(groups.size(), clampi((value + 39) / 40, 0, 4))
	var best := {"group": -1, "gain": -1}
	for _index in count:
		var pick := state.rng.randi_range(0, groups.size() - 1)
		var group: int = groups.pop_at(pick)
		var average := (mentor.leadership + mentor.strength) / 2 if group < 6 else (mentor.intelligence + mentor.politics) / 2
		var root := roundi(sqrt(float(proficiency[group])))
		var gifted := (int(training["talents"]) & (1 << group)) != 0
		var gain := (average + state.rng.randi_range(0, 19)) * (50 - root) / 100 * (2 + int(gifted)) / 2
		proficiency[group] = mini(1000, int(proficiency[group]) + gain)
		if gain > best["gain"]:
			best = {"group": group, "gain": gain}
	return best


static func _has_tactic_in_group(mentor: Array[int], trainee: Array, group: int) -> bool:
	var tactics := Definitions.tactic_learning_requirements()
	for id in tactics.size():
		if int(tactics[id][0]) == group and (mentor[id] > 0 or trainee[id] > 0):
			return true
	return false


static func name_bytes(profile: Dictionary) -> PackedByteArray:
	var source := source_data()
	var given_key := "female_given_names" if profile["female"] else "male_given_names"
	var surname := String(source["surnames"]["names"][profile["surname"]]["bytes"])
	var given_name := String(source[given_key]["names"][profile["given_name"]]["bytes"])
	return (surname + given_name).hex_decode()


static func _make_candidate(state: GameState, recommender_abilities: Array) -> Dictionary:
	var source := source_data()
	var available := range(FIRST_PORTRAIT, FIRST_PORTRAIT + PORTRAITS)
	for id in range(FIRST_GRADUATE, GRADUATE_LIMIT):
		var person: GameState.Person = state.persons.get(id)
		if person != null:
			available.erase(person.portrait)
	if available.is_empty():
		return {}
	# The battlefield roll already committed. Use its campaign RNG state to
	# choose this officer's particulars independently of subsequent combat rolls.
	var rng := RandomNumberGenerator.new()
	rng.seed = state.rng.state
	var portrait: int = available[rng.randi_range(0, available.size() - 1)]
	var face := portrait - FIRST_PORTRAIT
	var group := 0
	while face > AGE_CUTOFFS[group]:
		group += 1
	var ages: Array = [30, 30] if group == 9 else AGES[group % 5]
	var age := rng.randi_range(ages[0], ages[1])
	var female := face >= state.ranker_male_cutoff
	var surnames: Array = source["surnames"]["names"]
	var given_names: Array = source["female_given_names" if female else "male_given_names"]["names"]
	var surname := rng.randi_range(0, surnames.size() - 1)
	var given_name := rng.randi_range(0, given_names.size() - 1)
	while _name_exists(state, surnames[surname]["text"], given_names[given_name]["text"]):
		surname = rng.randi_range(0, surnames.size() - 1)
		given_name = rng.randi_range(0, given_names.size() - 1)
	var current: Array[int] = []
	var potential: Array[int] = []
	var reduction := 3 * state.ranker_ability_reduction
	for index in 4:
		var ability: int = recommender_abilities[index]
		var martial := index < 2
		var width := (ability - 50) / 3 + (20 if martial else 25)
		current.append((35 if martial else 30) + rng.randi_range(0, width - 1) - reduction)
		potential.append(mini(100, 70 + maxi(0, (ability - 74) / 6) + rng.randi_range(0, 29)) - reduction)
	return {"portrait": portrait, "surname": surname, "given_name": given_name, "age": age,
		"birth_year": state.year + 1 - age, "female": female, "current": current, "potential": potential}


static func _name_exists(state: GameState, surname: String, given_name: String) -> bool:
	for person: GameState.Person in state.persons.values():
		if person.surname == surname and person.given_name == given_name:
			return true
	return false
