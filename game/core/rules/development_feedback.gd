extends RefCounted
## Original synchronous development speeches and result reports.

const Development = preload("res://core/rules/development.gd")
const PatrolFeedback = preload("res://core/rules/patrol_feedback.gd")
const Repair = preload("res://core/rules/repair.gd")
const TEMPLATE := "res://imported/development/messages.json"
const SPEECH := {
	Development.COMMERCE: {"normal": 0x15df, "critical": 0x16ad, "reaction": 0x16b3, "npc": 0x29d, "sound": 20},
	Development.AGRICULTURE: {"normal": 0x15e6, "critical": 0x16a6, "reaction": 0x16ac, "npc": 0x2a1, "sound": 13},
	"repair": {"normal": 0x15ed, "critical": 0x16b4, "reaction": 0x16ba, "npc": 0x29f, "sound": 5},
}


static func prepare(state: GameState, plan: Dictionary) -> Dictionary:
	if plan.get("error") == OK and plan.get("kind") in ["buy_grain", "sell_grain"]:
		return _trade_feedback(state, plan)
	if plan.get("error") != OK or not SPEECH.has(plan.get("kind")):
		return {"error": ERR_INVALID_PARAMETER}
	var kind: String = plan["kind"]
	var repair := kind == "repair"
	var candidate := GameState.from_snapshot(state.to_snapshot())
	if candidate == null:
		return {"error": ERR_INVALID_DATA}
	var error := Repair.commit(candidate, plan) if repair else Development.commit(candidate, plan)
	if error != OK:
		return {"error": error}
	var metadata: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(TEMPLATE))
	var speech: Dictionary = SPEECH[kind]
	var city := state.building(plan["city"])
	var force: GameState.Force = state.forces[plan["force"]]
	var rng := RandomNumberGenerator.new()
	rng.state = int(plan["rng_after"])
	var messages: Array[Dictionary] = []
	var speaker: GameState.Person
	if not plan["special_pair"].is_empty():
		var first: GameState.Person = state.persons[plan["special_pair"][0]]
		var second: GameState.Person = state.persons[plan["special_pair"][1]]
		var lines: Variant = metadata["special_pair_lines"][kind].get("%d:%d" % [first.character_key, second.character_key])
		if not lines is Array or lines.size() != 2:
			return {"error": ERR_UNAVAILABLE}
		messages.append({"type": "person", "speaker": first.id, "force": force.id, "sound_id": 170, "text": String(lines[0]).hex_decode()})
		messages.append({"type": "person", "speaker": second.id, "force": force.id, "sound_id": 170, "text": String(lines[1]).hex_decode()})
	else:
		var speaker_id: int = plan["critical_person"] if plan["critical"] else plan["people"][0]
		if not state.persons.has(speaker_id):
			return {"error": ERR_UNAVAILABLE}
		speaker = state.persons[speaker_id]
		var ruler: GameState.Person = state.persons.get(force.ruler)
		var root: int = speech["critical"] if plan["critical"] else speech["normal"]
		var line := _officer_line(city, speaker, ruler, root, rng)
		if line.is_empty():
			return {"error": ERR_FILE_CORRUPT}
		messages.append({"type": "person", "speaker": speaker.id, "force": force.id, "sound_id": 170, "text": line})
		if plan["critical"]:
			var npc: GameState.Person = null
			for other: GameState.Person in state.persons.values():
				if other.character_key == speech["npc"]:
					npc = other
					break
			if npc == null:
				return {"error": ERR_UNAVAILABLE}
			var npc_line := PatrolFeedback._speech_text(city, speech["reaction"], rng.randi_range(0, 2), speaker, TEMPLATE)
			if npc_line.is_empty():
				return {"error": ERR_FILE_CORRUPT}
			messages.append({"type": "person", "speaker": npc.id, "force": -1, "sound_id": 8, "text": npc_line})
	if int(plan["gain"]) > 0:
		var report := _report(state, candidate, plan, metadata)
		if report.is_empty():
			return {"error": ERR_FILE_CORRUPT}
		messages.append({"type": "report", "sound_id": speech["sound"], "text": report})
	var extra := PatrolFeedback.extra_comment(state if repair else candidate, plan, rng.state)
	if extra["error"] != OK:
		return extra
	if extra["message"] != null:
		var message: Dictionary = extra["message"]
		message["type"] = "person"
		message["force"] = -1
		messages.append(message)
	rng.state = int(extra["rng_after"])
	if repair and candidate.building(plan["city"]).durability == city.max_durability:
		var finished := format_report(String(metadata["reports"]["repair_complete"]).hex_decode(), city, [], metadata)
		if finished.is_empty():
			return {"error": ERR_FILE_CORRUPT}
		messages.append({"type": "report", "sound_id": 23, "text": finished})
		if speaker != null:
			var line := _officer_line(city, speaker, state.persons[force.ruler], 0x15f5, rng)
			if line.is_empty():
				return {"error": ERR_FILE_CORRUPT}
			messages.append({"type": "person", "speaker": speaker.id, "force": force.id, "sound_id": 170, "text": line})
	return {"error": OK, "messages": messages, "rng_after": rng.state}


static func _trade_feedback(state: GameState, plan: Dictionary) -> Dictionary:
	var city: GameState.City = state.cities[plan["city"]]
	var force: GameState.Force = state.forces[plan["force"]]
	var speaker: GameState.Person = state.persons[plan["officers"][0]]
	var rng := RandomNumberGenerator.new()
	rng.state = state.rng.state
	var line := _officer_line(city, speaker, state.persons[force.ruler], 0x1608, rng)
	var metadata: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(TEMPLATE))
	var raw := String(metadata["reports"][plan["kind"]]).hex_decode()
	var funds: int = plan["funds"]
	var grain: int = plan["grain"]
	var report := format_report(raw, city, [force.funds + funds, absi(funds), force.food + grain, absi(grain)], metadata)
	if line.is_empty() or report.is_empty():
		return {"error": ERR_FILE_CORRUPT}
	var messages := [
		{"type": "person", "speaker": speaker.id, "force": force.id, "sound_id": 14, "text": line},
		{"type": "report", "sound_id": 5, "text": report},
	]
	return {"error": OK, "messages": messages, "rng_after": rng.state}


static func _officer_line(city: RefCounted, person: GameState.Person, ruler: GameState.Person, root: int, rng: RandomNumberGenerator) -> PackedByteArray:
	var id := root + 5
	if person.status == 0:
		id = root + (1 if person.female else 3)
	elif PatrolFeedback._senior_relative(person, ruler):
		id = root + (2 if person.female else 4)
	return PatrolFeedback._speech_text(city, id, rng.randi_range(0, 2), null, TEMPLATE)


static func _report(before: GameState, after: GameState, plan: Dictionary, metadata: Dictionary) -> PackedByteArray:
	var city := before.building(plan["city"])
	var updated := after.building(plan["city"])
	var raw: PackedByteArray = String(metadata["reports"][plan["kind"]]).hex_decode()
	if plan["kind"] == "repair":
		return format_report(raw, city, [updated.durability, plan["gain"]], metadata)
	var old_yield := Development.projected_yield(before, city, plan["kind"])
	var new_yield := Development.projected_yield(after, updated, plan["kind"])
	var value: int = updated.commerce if plan["kind"] == Development.COMMERCE else updated.agriculture
	var numbers := [value, int(plan["gain"]), new_yield, new_yield - old_yield]
	return format_report(raw, city, numbers, metadata)


static func format_report(raw: PackedByteArray, city: RefCounted, numbers: Array, metadata: Dictionary) -> PackedByteArray:
	var result := PackedByteArray()
	var cursor := 0
	while cursor < raw.size():
		if raw[cursor] == 5:
			break
		if raw[cursor] == 2:
			if cursor + 2 < raw.size() and raw[cursor + 1] == 0x3d and raw[cursor + 2] in [0x9e, 0x9f]:
				result.append_array(PatrolFeedback._without_terminator(String(metadata["city_prefix_hex"]).hex_decode()))
				result.append_array(PatrolFeedback._without_terminator(city.name_code))
				result.append_array(PatrolFeedback._without_terminator(String(metadata["city_suffix_hex"]).hex_decode()))
				cursor += 3
				continue
			if cursor + 1 < raw.size() and raw[cursor + 1] >= 0x65 and raw[cursor + 1] < 0x65 + numbers.size():
				result.append_array(str(numbers[raw[cursor + 1] - 0x65]).to_ascii_buffer())
				cursor += 2
				continue
			return PackedByteArray()
		result.append(raw[cursor])
		cursor += 1
	result.append(0)
	return result
