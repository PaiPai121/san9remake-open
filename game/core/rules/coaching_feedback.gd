extends RefCounted
## Text for the original PK recommendation, appointment and ability report.

const Training := preload("res://core/sim/officer_training.gd")
const CourseEvents := preload("res://core/sim/officer_training_events.gd")
const Feedback := preload("res://core/rules/battle_feedback.gd")
const TRAINEE_NAME := "028c31620279028c333262"


static func introduction(profile: Dictionary, recommender: GameState.Person, ruler: GameState.Person) -> PackedByteArray:
	var raw := Feedback._source_text(0x3263)
	var next := raw.find(5, 6)
	return _expand(raw.slice(next + 3), Training.name_bytes(profile), _name(recommender), _name(ruler))


static func line(id: int, profile: Dictionary, first: GameState.Person = null, second: GameState.Person = null) -> PackedByteArray:
	return _expand(Feedback._source_text(id), Training.name_bytes(profile), _name(first), _name(second))


static func mentor_lost(profile: Dictionary, ruler: GameState.Person, mentor: GameState.Person) -> PackedByteArray:
	var raw := Feedback._source_text(0x3265)
	return _expand(raw.slice(raw.find(5, 10) + 3), Training.name_bytes(profile), _name(ruler), _name(mentor))


static func graduate(profile: Dictionary, force_name: PackedByteArray) -> PackedByteArray:
	return _expand(Feedback._source_text(0x3262), Training.name_bytes(profile), PackedByteArray(), PackedByteArray(), force_name)


static func abilities(profile: Dictionary, training := {}) -> PackedByteArray:
	var ratings: Dictionary = Training.source_data()["recommendation_ratings"]
	var progress := not training.is_empty()
	var raw := line(0x31d6 if progress else 0x3145, profile).slice(0, -1) + PackedByteArray([10])
	raw.append_array(Feedback._source_text(0x326b if progress else 0x326a).slice(0, -3))
	for index in 4:
		var current: int = profile["current"][index]
		var potential: int = profile["potential"][index]
		var current_rank := int(current >= 45) + int(current >= 55) + int(current >= 65)
		var potential_rank := int(potential >= 80) + int(potential >= 90) + int(potential >= 100)
		var label: String = ratings["abilities"][index]["bytes"]
		var present: String = ratings["current"][current_rank]["bytes"]
		var capacity: String = ratings["potential"][potential_rank]["bytes"]
		if progress:
			var delta := current - int(training["initial"][index])
			var reserve := potential - current
			present = ratings["growth"][int(delta >= 10) + int(delta >= 18) + int(delta >= 25)]["bytes"]
			capacity = ratings["reserve"][int(reserve >= 1) + int(reserve >= 15) + int(reserve >= 30)]["bytes"]
		raw.append(10)
		raw.append_array((label + "a147" + present + "a140" + capacity).hex_decode())
	raw.append(0)
	return raw


static func progress_reaction(profile: Dictionary, training: Dictionary) -> PackedByteArray:
	var lesson: Dictionary = training.get("last_lesson", {})
	var group := int(lesson.get("group", -1))
	if group < 0:
		return PackedByteArray()
	var ratings: Dictionary = Training.source_data()["recommendation_ratings"]
	var label := String(ratings["groups"][group]["bytes"]).hex_decode()
	var gain := int(lesson["gain"])
	var threshold := 120 if int(training["policy"]) == 2 else 80
	var id := 0x31d9 if gain >= 150 else (0x31dc if gain == 0 else (0x31e2 if gain > threshold else 0x31df))
	return _expand(Feedback._source_text(id), Training.name_bytes(profile), PackedByteArray(), PackedByteArray(), PackedByteArray(), label)


static func ability_verdict(profile: Dictionary) -> PackedByteArray:
	var ratings: Dictionary = Training.source_data()["recommendation_ratings"]
	var honors := PackedByteArray()
	var exceptional := 0
	for index in 4:
		var ability: int = profile["current"][index]
		if ability >= 90:
			exceptional += 1
		if ability >= 80:
			if not honors.is_empty():
				honors.append_array("a145".hex_decode())
			honors.append_array(String(ratings["abilities"][index]["bytes"]).hex_decode())
	if exceptional == 4:
		return line(0x31f0, profile)
	if honors.is_empty():
		return line(0x31ff, profile)
	if profile["current"].min() >= 80:
		return line(0x31f3, profile)
	return _expand(Feedback._source_text(0x31f6), Training.name_bytes(profile), PackedByteArray(), PackedByteArray(), PackedByteArray(), honors)


static func tactics_verdict(profile: Dictionary, assessment: Dictionary) -> PackedByteArray:
	var id: int = assessment["message"]
	if not assessment.has("groups"):
		return line(id, profile)
	var groups: Array = Training.source_data()["recommendation_ratings"]["groups"]
	var first := String(groups[assessment["groups"][0]]["bytes"]).hex_decode()
	var second := String(groups[assessment["groups"][1]]["bytes"]).hex_decode()
	return _expand(Feedback._source_text(id), Training.name_bytes(profile), PackedByteArray(), PackedByteArray(), PackedByteArray(), first, second)


static func story_lines(event: Dictionary, profile: Dictionary, mentor: GameState.Person, ruler: GameState.Person, tactic_name := PackedByteArray()) -> Array[Dictionary]:
	var story: String = event["story"]
	var steps: Array = []
	match story:
		"clear_teaching": steps = [[0x3159, "trainee"], [0x315b, "mentor"]]
		"hard_to_follow": steps = [[0x315c, "trainee"], [0x315e, "mentor"]]
		"encourage": steps = [[0x3160, "mentor"], [0x3161, "trainee"]]
		"reprimand": steps = [[0x3163, "mentor"], [0x3164, "trainee"], [0x3166, "mentor"]]
		"close_skills": steps = [[0x3168, "mentor"], [0x3169, "trainee"]]
		"doubts": steps = [[0x316a, "trainee"], [0x316c, "mentor"], [0x316d, "trainee"]]
		"admiration": steps = [[0x316f, "mentor"], [0x3170, "trainee"]]
		"unease": steps = [[0x3172, "mentor"], [0x3173, "trainee"]]
		"disagreement": steps = [[0x3175, "mentor"], [0x3176, "trainee"],
			[0x3178 if event["resolved"] else 0x317b, "mentor"], [0x3179 if event["resolved"] else 0x317c, "trainee"]]
		"praise_effort": steps = [[0x317e, "mentor"], [0x317f, "trainee"]]
		"push_harder": steps = [[0x3181, "mentor"], [0x3182, "trainee"]]
		"fatigue": steps = [[0x3183, "trainee"], [0x3185, "mentor"]]
		"illness": steps = [[0x3186, "trainee"], [0x3188, "mentor"]]
		"refocus": steps = [[0x318a, "mentor"], [0x318b, "trainee"]]
		"extension": steps = [[0x319a, "mentor"], [0x319c, "mentor"], [0x319d, "trainee"]]
		"argument":
			steps = [[0x31ad, "trainee"], [0x31af, "mentor"], [0x31b0, "trainee"]]
			steps.append_array([[0x31b1, "trainee"], [0x3222, "report"]] if event["left"] else [[0x31b3, "mentor"]])
		"visit_home": steps = [[0x31b4, "trainee"], [0x31b6, "mentor"], [0x31b7, "trainee"], [0x3223, "report"]]
		"travel":
			steps = [[0x31b8, "trainee"], [0x31ba, "mentor"], [0x31bb, "trainee"], [0x31bd, "mentor"]]
			steps.append_array([[0x31be, "trainee"], [0x31c0, "mentor"], [0x3224, "report"]] if event["left"] else [[0x31c2, "mentor"], [0x31c3, "trainee"]])
		"clash":
			steps = [[0x31c5, "mentor"], [0x31c6, "trainee"], [0x31c8, "mentor", 150]]
			match event["injured"]:
				"mentor": steps.append_array([[0x31ca, "mentor"], [0x31cb, "trainee"]])
				"trainee": steps.append_array([[0x31cc, "trainee"], [0x31ce, "mentor"], [0x31cf, "trainee"]])
				_: steps.append_array([[0x31d1, "mentor"], [0x31d2, "trainee"]])
		"return":
			steps = {9: [[0x3225, "trainee"], [0x3227, "mentor"], [0x3228, "notice"]],
				11: [[0x3229, "trainee"], [0x322b, "mentor"], [0x322c, "notice"]],
				12: [[0x322d, "trainee"], [0x322f, "mentor"], [0x3230, "notice"]]}[event["origin"]]
		"discovered_tactic":
			steps = [[0, "lesson"], [0x318c, "trainee"], [0x318e, "mentor"]]
			steps.append_array([[0x3190, "mentor"], [0x3191, "notice"]] if event["shared"] else [[0x3192, "notice"]])
		"taught_tactic": steps = [[0x3194, "mentor"], [0x3195, "trainee"], [0, "lesson"],
			[0x3197, "mentor"], [0x3198, "trainee"], [0x3192, "notice"]]
	if story != "return":
		steps.push_front([0x3231, "notice"])
	var result: Array[Dictionary] = []
	for step: Array in steps:
		if step[1] == "lesson" and int(event["animation"]) >= 0:
			result.append({"speaker": "lesson"})
			continue
		if step[1] == "lesson":
			var text := _expand(Feedback._source_text(0x3264), Training.name_bytes(profile), _name(mentor), PackedByteArray(), PackedByteArray(), tactic_name)
			result.append({"speaker": "lesson_notice", "text": text, "sound": 31 + int(event["group"])})
			continue
		var raw := Feedback._source_text(step[0])
		if raw.size() >= 6 and raw[0] == 1 and raw[1] == 0x53:
			raw = raw.slice(6)
		var first := mentor if step[0] == 0x3159 or step[1] in ["notice", "report"] else ruler
		var text := _expand(raw, Training.name_bytes(profile), _name(first), _name(mentor), PackedByteArray(), tactic_name)
		result.append({"speaker": step[1], "text": text, "sound": int(step[2]) if step.size() > 2 else 170})
	return result


static func selected_lesson_lines(event: Dictionary, profile: Dictionary, mentor: GameState.Person, names: Array) -> Array[Dictionary]:
	var tactic: int = event["tactic"]
	var first := String(names[tactic]).hex_decode()
	var trainee := Training.name_bytes(profile)
	var mentor_name := _name(mentor)
	var lines: Array[Dictionary] = [
		{"speaker": "mentor", "text": line(0x323c, profile)},
		{"speaker": "mentor", "text": line(0x3240, profile)},
	]
	var learned: Array = event["learned"]
	var shared: Array = event["shared_tactics"]
	if not learned.is_empty():
		for skill: int in learned:
			var animation := CourseEvents.lesson_animation(skill)
			if animation >= 0:
				lines.append({"speaker": "lesson", "animation": animation})
			else:
				var cue := 31 + int(event["group"])
				var id := 0x3264 if skill == tactic else 0x3267
				var name := String(names[skill]).hex_decode()
				lines.append({"speaker": "lesson_notice", "sound": cue,
					"text": _expand(Feedback._source_text(id), trainee, mentor_name, PackedByteArray(), PackedByteArray(), name)})
	var result: int = event["result"]
	var assisted: bool = event["assisted"]
	var reaction := (0x3242 if assisted else 0x3241) + 2 * result
	var reply := 0x3248 + 4 * result + (2 if assisted else 0)
	for step in [[reaction, "trainee"], [reply, "mentor"]]:
		var raw := Feedback._source_text(step[0]).slice(6)
		lines.append({"speaker": step[1], "text": _expand(raw, trainee, mentor_name, mentor_name, PackedByteArray(), first)})
	if learned.size() <= 1:
		var id := 0x325d if learned.is_empty() else (0x325b if tactic in shared else 0x325c)
		lines.append({"speaker": "notice", "text": _expand(Feedback._source_text(id), trainee, mentor_name, PackedByteArray(), PackedByteArray(), first)})
	else:
		lines.append({"speaker": "notice", "text": _lesson_report(0x3252 + learned.size(), learned, trainee, mentor_name, names)})
		if not shared.is_empty():
			lines.append({"speaker": "notice", "text": _lesson_report(0x3256 + shared.size(), shared, trainee, mentor_name, names)})
	return lines


static func _lesson_report(id: int, tactics: Array, trainee: PackedByteArray, mentor: PackedByteArray, names: Array) -> PackedByteArray:
	var labels: Array[PackedByteArray] = []
	for tactic: int in tactics:
		labels.append(String(names[tactic]).hex_decode())
	return _expand(Feedback._source_text(id), trainee, mentor, PackedByteArray(), PackedByteArray(), PackedByteArray(), PackedByteArray(), labels)


static func _expand(source: PackedByteArray, trainee: PackedByteArray, first: PackedByteArray, second: PackedByteArray, force := PackedByteArray(), label := PackedByteArray(), other_label := PackedByteArray(), labels: Array[PackedByteArray] = []) -> PackedByteArray:
	var substitutions := {TRAINEE_NAME.hex_decode(): trainee, "0201da".hex_decode(): first,
		"0202da".hex_decode(): second, "021fc7".hex_decode(): force, "027a".hex_decode(): label,
		"027b".hex_decode(): other_label, "028c3462027a028c333262".hex_decode(): label,
		"028c3462027b028c333262".hex_decode(): other_label}
	for index in labels.size():
		substitutions["028c3462".hex_decode() + PackedByteArray([2, 0x7a + index]) + "028c333262".hex_decode()] = labels[index]
	var result := PackedByteArray()
	var cursor := 0
	while cursor < source.size() and source[cursor] != 5:
		if source[cursor] != 2:
			result.append(source[cursor])
			cursor += 1
			continue
		var matched := false
		for token: PackedByteArray in substitutions:
			if source.slice(cursor, cursor + token.size()) == token:
				result.append_array(substitutions[token])
				cursor += token.size()
				matched = true
				break
		if not matched:
			return PackedByteArray()
	result.append(0)
	return result


static func _name(person: GameState.Person) -> PackedByteArray:
	return person.surname_code + person.given_name_code if person != null else PackedByteArray()
