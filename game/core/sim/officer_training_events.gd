extends RefCounted
## Events that interrupt the ordinary PK lesson schedule.

const Affinity := preload("res://core/rules/patrol.gd")
const Health := preload("res://core/rules/officer_health.gd")
const TRAINABLE_TACTICS := 31
const ADVANCED_ONLY := [2, 5, 8, 11, 14, 18, 22, 26, 29, 30]
const LESSON_ANIMATIONS := {12: 14, 13: 13, 14: 15, 26: 17, 30: 18}
const SIMPLE_TACTICS := [0, 3, 6, 9, 12, 15, 19, 23, 27]
const DIFFICULT_TACTICS := [2, 5, 8, 11, 14, 18, 22, 26, 30]
const SPECIAL_CURRICULA := {11: [19, 20, 21, 24], 12: [29], 13: [22, 23, 25, 27, 28], 14: [30, 26]}
const MENTOR_CHOICE := 15

enum Absence { PRESENT, LEFT_AFTER_ARGUMENT = 9, VISITING_HOME = 11, TRAVELLING = 12 }


static func try_return(training: Dictionary, rng: RandomNumberGenerator) -> bool:
	return rng.randi_range(0, 99) < int(training["remaining"]) * 5 or rng.randi_range(0, 99) < int(training["honor"]) * 2 + 10


static func review_schedule(record: Dictionary, mentor: GameState.Person, rng: RandomNumberGenerator) -> Dictionary:
	var course: Dictionary = record["training"]
	var history: Array = course["story_history"]
	var remaining: int = course["remaining"]
	if remaining % 3 != 2 or history.size() >= 3:
		return {}
	if remaining < 3 and not course["extended"]:
		var profile: Dictionary = record["candidate"]
		var gain := 0
		var reserves := 0
		for index in 4:
			gain += int(profile["current"][index]) - int(course["initial"][index])
			reserves += int(int(profile["potential"][index]) - int(profile["current"][index]) > 10)
		if rng.randi_range(0, 99) < maxi(0, 70 - gain) and reserves >= 2:
			course["extended"] = true
			course["remaining"] = remaining + 3
			return {"story": "extension"}
	var other_departure := history.has(9) or history.has(10) or history.has(12) or history.has(13)
	if not other_departure and remaining != 8 and int(course["attitude"]) != 4:
		var distance := mini(50, Affinity.compatibility_distance(mentor.compatibility, course["compatibility"]))
		var chance := distance / 7 + (10 if int(course["policy"]) == 1 else 0)
		if rng.randi_range(0, 99) < chance:
			var leaves := rng.randi_range(0, 99) < distance
			history.append(9 if leaves else 10)
			if leaves:
				course["absence"] = Absence.LEFT_AFTER_ARGUMENT
			return {"story": "argument", "left": leaves}
	if not history.has(11) and rng.randi_range(0, 99) < 10 - remaining:
		history.append(11)
		course["absence"] = Absence.VISITING_HOME
		return {"story": "visit_home"}
	if not other_departure and remaining != 8 and rng.randi_range(0, 99) < 10 - remaining:
		var stays := rng.randi_range(0, 99) < int(course["ambition"]) * 5
		history.append(13 if stays else 12)
		if not stays:
			course["absence"] = Absence.TRAVELLING
		return {"story": "travel", "left": not stays}
	if remaining > 2 and not history.has(14) and int(course["policy"]) == 1 and int(course["attitude"]) > 1:
		if mentor.status != 0 and mentor.intelligence < 70 and mentor.politics < 70 and mentor.disposition in [0, 1]:
			var distance := mini(50, Affinity.compatibility_distance(mentor.compatibility, course["compatibility"]))
			if _roll(rng, maxi(10, distance / 2)):
				return _resolve_clash(record, mentor)
	return {}


static func _resolve_clash(record: Dictionary, mentor: GameState.Person) -> Dictionary:
	var course: Dictionary = record["training"]
	var health := int(course.get("health", 0))
	var strength: int = record["candidate"]["current"][1]
	var effective := maxi(1, strength * (10 - health) / 10)
	var injured := ""
	if mentor.strength * 2 < effective:
		Health.set_health(mentor, mini(mentor.health + 1, 7))
		injured = "mentor"
	elif effective < mentor.strength:
		course["health"] = mini(health + 1, 7)
		injured = "trainee"
	course["story_history"].append(14)
	return {"story": "clash", "injured": injured}


static func teach_tactic(record: Dictionary, mentor: GameState.Person, definitions: Array, rng: RandomNumberGenerator) -> Dictionary:
	var course: Dictionary = record["training"]
	var profile: Dictionary = record["candidate"]
	var attitude: int = course["attitude"]
	if attitude == 4:
		return {}
	var skills: Array = course["skills"]
	var students_choices: Array[int] = []
	var mentors_choices: Array[int] = []
	for id in TRAINABLE_TACTICS:
		if skills[id] != 0:
			continue
		if mentor.skill_levels[id] > 0:
			mentors_choices.append(id)
		elif id not in ADVANCED_ONLY:
			students_choices.append(id)
	var intelligence: int = profile["current"][2]
	var discovered := not students_choices.is_empty() and _roll(rng, maxi(0, (intelligence - 25) / 3))
	var choice := students_choices if discovered else mentors_choices
	var teaching_chances := [10, 5, 40]
	var composure := 10 if attitude == 0 else (5 if attitude == 1 else 0)
	if not discovered and (choice.is_empty() or not _roll(rng, mentor.intelligence / 10 + composure + teaching_chances[course["policy"]])):
		return {}
	var tactic: int = choice[rng.randi_range(0, choice.size() - 1)]
	var shared := discovered and _roll(rng, 50)
	var group := int(definitions[tactic][0])
	_learn_tactic(record, mentor, tactic, definitions[tactic], shared, rng)
	return {"story": "discovered_tactic" if discovered else "taught_tactic", "tactic": tactic,
		"group": group, "shared": shared, "animation": lesson_animation(tactic)}


static func lesson_animation(tactic: int) -> int:
	return tactic if tactic < 12 else int(LESSON_ANIMATIONS.get(tactic, -1))


static func consider_lesson_choice(record: Dictionary, mentor: GameState.Person, definitions: Array, rng: RandomNumberGenerator) -> Dictionary:
	var course: Dictionary = record["training"]
	var skills: Array = course["skills"]
	var policy_bonus := [5, 0, 15]
	if course["attitude"] == 4 or not skills.has(0) or not _roll(rng, 30 + policy_bonus[course["policy"]]):
		return {}
	var special: Array[int] = []
	var focused: Array[int] = []
	for option in 15:
		if not _curriculum(option, skills, mentor, definitions).is_empty():
			if option < 7:
				special.append(option)
			else:
				focused.append(option)
	var count := special.size() + focused.size()
	var delegate := mentor.status != 0 and count > 1
	var total := count + int(delegate)
	var options: Array[int] = []
	if total < 3:
		return {"options": options}
	if total == 3:
		options.assign(special + focused)
		if delegate:
			options.append(MENTOR_CHOICE)
	else:
		var remaining: Array[int] = []
		remaining.assign(special + focused)
		for choices in [special, focused]:
			if not choices.is_empty():
				var option: int = choices[rng.randi_range(0, choices.size() - 1)]
				options.append(option)
				remaining.erase(option)
		while options.size() < 4:
			var offer_delegate := delegate and options.size() == 3
			var index := rng.randi_range(0, remaining.size() - 1 + int(offer_delegate))
			if index == remaining.size():
				options.append(MENTOR_CHOICE)
			else:
				options.append(remaining.pop_at(index))
	var concrete: Array[int] = options.filter(func(option: int) -> bool: return option != MENTOR_CHOICE)
	return {"options": options, "delegated": concrete[rng.randi_range(0, concrete.size() - 1)]}


static func _curriculum(option: int, skills: Array, mentor: GameState.Person, definitions: Array) -> Array[int]:
	var group_range: Array = []
	match option:
		2: group_range = [5, 6, 7, 8]
		3: group_range = [0, 1, 2, 3, 4]
		4: group_range = [0, 1, 2, 3]
		7: group_range = [0]
		8: group_range = [3]
		9: group_range = [1]
		10: group_range = [4]
	if option in [2, 3]:
		for tactic in TRAINABLE_TACTICS:
			if definitions[tactic][0] in group_range and mentor.skill_levels[tactic] == 0:
				return []
	var available: Array[int] = []
	for tactic in TRAINABLE_TACTICS:
		if skills[tactic] != 0:
			continue
		var included := false
		match option:
			0: included = mentor.skill_levels[tactic] == 0
			1: included = mentor.skill_levels[tactic] > 0
			5: included = tactic in SIMPLE_TACTICS
			6: included = tactic in DIFFICULT_TACTICS
			11, 12, 13, 14: included = tactic in SPECIAL_CURRICULA[option]
			_: included = definitions[tactic][0] in group_range
		if included:
			available.append(tactic)
	return available


static func resolve_lesson_choice(record: Dictionary, mentor: GameState.Person, option: int, definitions: Array, rng: RandomNumberGenerator) -> Dictionary:
	var course: Dictionary = record["training"]
	var profile: Dictionary = record["candidate"]
	var skills: Array = course["skills"]
	var available := _curriculum(option, skills, mentor, definitions)
	var known := available.filter(func(tactic: int) -> bool: return mentor.skill_levels[tactic] > 0)
	var unknown := available.filter(func(tactic: int) -> bool: return mentor.skill_levels[tactic] == 0)
	var practice_together := known.is_empty()
	if not unknown.is_empty() and not known.is_empty() and option >= 4:
		var chances := [20, 15, 10, 5]
		practice_together = _roll(rng, maxi(chances[mentor.disposition], chances[course["disposition"]]))
	var topics := unknown if practice_together else known
	var first: int = topics[rng.randi_range(0, topics.size() - 1)]
	var first_group := int(definitions[first][0])
	var lessons: Array[int] = [first]
	if option not in [5, 6, 12, 14]:
		for taught in [true, false]:
			for tactic in TRAINABLE_TACTICS:
				if tactic != first and skills[tactic] == 0 and int(definitions[tactic][0]) == first_group and (mentor.skill_levels[tactic] > 0) == taught:
					lessons.append(tactic)
	var physical := first_group < 6
	var mentor_ability := maxi(mentor.leadership, mentor.strength) if physical else maxi(mentor.intelligence, mentor.politics)
	var abilities: Array = profile["current"]
	var pupil_ability := maxi(abilities[1], abilities[0]) if physical else maxi(abilities[2], abilities[3])
	var pupil_proficiency := int(course["proficiency"][first_group])
	var mentor_proficiency := mentor.proficiency[first_group]
	var first_result := 2
	var learned: Array[int] = []
	var shared: Array[int] = []
	var assisted := mentor.skill_levels[first] > 0
	for index in lessons.size():
		if index == 0 and _roll(rng, maxi(5, (100 - mentor_ability) / 5)):
			learned.assign(lessons)
			shared.assign(lessons.filter(func(tactic: int) -> bool: return mentor.skill_levels[tactic] == 0))
			first_result = 0
			break
		var difficulty := 0 if option in [2, 3, 4] else 10 * index
		var threshold := int(definitions[lessons[index]][1])
		var teaching := mentor.skill_levels[lessons[index]] > 0
		var tutor_chance: int
		var pupil_chance: int
		if teaching:
			tutor_chance = mentor_ability + 2 * roundi(sqrt(maxi(200, mentor_proficiency))) - difficulty
			pupil_chance = pupil_ability + maxi(0, (maxi(350, pupil_proficiency) - threshold) / 10) - difficulty
		else:
			tutor_chance = maxi(10, mentor_ability - maxi(0, (threshold - maxi(200, mentor_proficiency)) / 12) - difficulty)
			pupil_chance = maxi(10, pupil_ability - maxi(0, (threshold - maxi(200, pupil_proficiency)) / 12) - difficulty)
		if not _roll(rng, tutor_chance):
			break
		if not _roll(rng, pupil_chance):
			if index == 0:
				first_result = 1
			break
		learned.append(lessons[index])
		if not teaching:
			shared.append(lessons[index])
		first_result = 0
	for tactic in learned:
		_learn_tactic(record, mentor, tactic, definitions[tactic], tactic in shared, rng)
	return {"story": "selected_lesson", "tactic": first, "group": first_group, "assisted": assisted,
		"result": first_result, "learned": learned, "shared_tactics": shared, "animation": lesson_animation(first)}


static func _learn_tactic(record: Dictionary, mentor: GameState.Person, tactic: int, definition: Array, shared: bool, rng: RandomNumberGenerator) -> void:
	var group := int(definition[0])
	var course: Dictionary = record["training"]
	var profile: Dictionary = record["candidate"]
	var proficiency: Array = course["proficiency"]
	var raise_limit := maxi(2, int(proficiency[group]) / 100)
	var strengths := [1, 1, 1, 1, 0, 1, 2, 2, 2]
	var secondary := [0, 0, 0, 0, 2, 2, 3, 3, 3]
	for index in 2:
		var ability: int = strengths[group] if index == 0 else secondary[group]
		var gain := rng.randi_range(0, raise_limit - 1) + (3 if index == 0 else 1)
		profile["current"][ability] = mini(int(profile["potential"][ability]), int(profile["current"][ability]) + gain)
	var learned := int(definition[1]) / 3 + rng.randi_range(0, 49)
	course["skills"][tactic] = 1
	proficiency[group] = mini(1000, int(proficiency[group]) + learned)
	if shared:
		mentor.skill_levels[tactic] = 2
		mentor.tactic_count += 1
		mentor.proficiency[group] = mini(1000, mentor.proficiency[group] + learned)


static func review_attitude(record: Dictionary, mentor: GameState.Person, year: int, rng: RandomNumberGenerator) -> Dictionary:
	var course: Dictionary = record["training"]
	var profile: Dictionary = record["candidate"]
	var numbers: Array = profile["current"]
	var attitude: int = course["attitude"]
	var policy: int = course["policy"]
	var distance := mini(50, Affinity.compatibility_distance(mentor.compatibility, course["compatibility"]))
	var mentor_numbers: Array[int] = [mentor.leadership, mentor.strength, mentor.intelligence, mentor.politics]
	var gap := 0
	var close := 0
	var far := 0
	var advanced := 0
	for index in 4:
		var difference := mentor_numbers[index] - int(numbers[index])
		gap += difference
		close += int(absi(difference) < 10)
		far += int(difference > 40)
		advanced += maxi(0, mentor_numbers[index] - 85)
	if attitude >= 2 and _roll(rng, gap / 4) and _roll(rng, maxi(5, (mentor.intelligence - 70) / 3 + 5)):
		return _attitude_event(course, "clear_teaching", -1)
	if attitude < 3 and mentor.strength < 30 and _roll(rng, (50 - mentor.intelligence) / 3):
		return _attitude_event(course, "hard_to_follow", 1)
	if policy != 1 and attitude > 1 and _roll(rng, 85 - distance / 8):
		return _attitude_event(course, "encourage", -1)
	if attitude < 3 and _roll(rng, maxi(1, distance / 7)):
		return _attitude_event(course, "reprimand", 1)
	if int(course["ambition"]) > 10 and close >= 2 and _roll(rng, 20):
		return _attitude_event(course, "close_skills", -1)
	if _roll(rng, advanced / 4) and far >= 2:
		return _attitude_event(course, "doubts", 1)
	var history: Array = course["story_history"]
	if history.size() < 3:
		var mentor_age := year - 129 - mentor.birth_year_offset
		var threshold := maxi(75 - distance, (35 - mentor_age) * 3)
		var opposite_sex: bool = profile["female"] != mentor.female
		if opposite_sex and attitude != 0 and not history.has(1) and _roll(rng, threshold) and _roll(rng, 25):
			history.append(1)
			course["attitude"] = 0
			return {"story": "admiration"}
		if opposite_sex and attitude != 4 and not history.has(2) and _roll(rng, threshold) and _roll(rng, 25):
			history.append(2)
			course["attitude"] = 4
			return {"story": "unease"}
		var confidence_chance := mini(5, distance / 7 + (10 if policy == 1 else 0))
		if int(course["remaining"]) > 0 and attitude not in [0, 4] and not history.has(3) and _roll(rng, confidence_chance):
			var resolved := _roll(rng, 50)
			history.append(3)
			course["attitude"] = 0 if resolved else 4
			return {"story": "disagreement", "resolved": resolved}
	if policy == 1 and attitude != 0 and _roll(rng, 10):
		return _attitude_event(course, "praise_effort", -1)
	if policy == 1 and attitude != 4 and _roll(rng, 10):
		return _attitude_event(course, "push_harder", 1)
	if attitude < 2 and _roll(rng, 10):
		return _attitude_event(course, "fatigue", 1)
	if history.size() < 3 and attitude <= 2 and not history.has(4) and _roll(rng, 10):
		history.append(4)
		course["attitude"] = 3
		return {"story": "illness"}
	if attitude >= 2 and _roll(rng, 10):
		return _attitude_event(course, "refocus", -1)
	return {}


static func _attitude_event(course: Dictionary, story: String, direction: int) -> Dictionary:
	var attitude: int = course["attitude"]
	if (direction == 1 and attitude < 3) or (direction == -1 and attitude >= 2):
		course["attitude"] = attitude + direction
	return {"story": story}


static func _roll(rng: RandomNumberGenerator, chance: int) -> bool:
	return rng.randi_range(0, 99) < chance
