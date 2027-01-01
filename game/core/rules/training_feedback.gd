extends RefCounted
## Original speeches and morale report for a controlled training order.

const Development = preload("res://core/rules/development_feedback.gd")
const Patrol = preload("res://core/rules/patrol_feedback.gd")
const Training = preload("res://core/rules/training.gd")


static func prepare(state: GameState, plan: Dictionary) -> Dictionary:
	var candidate := GameState.from_snapshot(plan["before"])
	var applied := Training.commit(candidate, plan)
	if applied != OK:
		return {"error": applied}
	var metadata: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(Development.TEMPLATE))
	var city := state.building(plan["city"])
	var force: GameState.Force = state.forces[plan["force"]]
	var rng := RandomNumberGenerator.new()
	rng.state = int(plan["rng_after"])
	var messages: Array[Dictionary] = []
	if not plan["special_pair"].is_empty():
		var first: GameState.Person = state.persons[plan["special_pair"][0]]
		var second: GameState.Person = state.persons[plan["special_pair"][1]]
		var lines: Array = metadata["special_pair_lines"]["training"]["%d:%d" % [first.character_key, second.character_key]]
		messages.append(_speech(first, force.id, 170, String(lines[0]).hex_decode()))
		messages.append(_speech(second, force.id, 170, String(lines[1]).hex_decode()))
	else:
		var speaker: GameState.Person = state.persons[plan["critical_person"] if plan["critical"] else plan["people"][0]]
		var ruler: GameState.Person = state.persons[force.ruler]
		var root := 0x16bb if plan["critical"] else 0x1601
		var id := root + 5
		if speaker.status == 0:
			id = root + (1 if speaker.female else 3)
		elif Patrol._senior_relative(speaker, ruler):
			id = root + (2 if speaker.female else 4)
		var line := Patrol._speech_text(city, id, rng.randi_range(0, 2), null, Development.TEMPLATE)
		if line.is_empty():
			return {"error": ERR_FILE_CORRUPT}
		messages.append(_speech(speaker, force.id, 170, line))
		if plan["critical"]:
			for person: GameState.Person in state.persons.values():
				if person.character_key == 0x29e:
					var reaction := Patrol._speech_text(city, 0x16c1, rng.randi_range(0, 2), speaker, Development.TEMPLATE)
					if reaction.is_empty():
						return {"error": ERR_FILE_CORRUPT}
					messages.append(_speech(person, -1, 8, reaction))
					break
	if int(plan["gain"]) > 0:
		var next_city := candidate.building(plan["city"])
		var raw := String(metadata["reports"]["training"]).hex_decode()
		var report := Development.format_report(raw, city, [next_city.morale, plan["gain"]], metadata)
		if report.is_empty():
			return {"error": ERR_FILE_CORRUPT}
		messages.append({"type": "report", "sound_id": 5, "text": report})
	var extra := Patrol.extra_comment(candidate, plan, rng.state)
	if extra["error"] != OK:
		return extra
	if extra["message"] != null:
		var message: Dictionary = extra["message"]
		message["type"] = "person"
		message["force"] = -1
		messages.append(message)
	return {"error": OK, "messages": messages, "rng_after": int(extra["rng_after"])}


static func _speech(person: GameState.Person, force: int, sound: int, text: PackedByteArray) -> Dictionary:
	return {"type": "person", "speaker": person.id, "force": force, "sound_id": sound, "text": text}
