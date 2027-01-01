class_name PatrolFeedback
extends RefCounted
## Original report text for a prepared patrol, before the city is changed.

const Forecast = preload("res://core/rules/population_forecast.gd")
const TEMPLATE := "res://imported/messages/patrol.json"
const COMMENT_GROUPS := [
	{"cities": [17, 18, 20, 19], "field": "order", "limit": 2000, "id": 0x16f2, "npc": 0x29d},
	{"cities": [24, 25, 44, 43], "field": "commerce", "limit": 2500, "id": 0x16f3, "npc": 0x2a1},
	{"cities": [1, 0, 18, 25, 43], "field": "durability", "limit": 1500, "id": 0x16f4, "npc": 0x29e},
	{"cities": [15, 29, 16, 40, 23], "field": "order", "limit": 4000, "id": 0x16f5, "npc": 0x2a2},
]


static func prepare(state: GameState, plan: Dictionary) -> Dictionary:
	if plan.get("error") != OK:
		return {"error": ERR_INVALID_PARAMETER}
	var speeches: Dictionary
	if not plan["special_pair"].is_empty():
		speeches = special_speeches(state, plan)
	elif plan["critical"]:
		speeches = critical_speeches(state, plan)
	else:
		var normal := normal_speech(state, plan)
		if normal["error"] != OK:
			return normal
		speeches = {"error": OK, "messages": [{"text": normal["text"], "speaker": normal["speaker"],
			"sound_id": normal["sound_id"], "force": plan["force"]}], "rng_after": normal["rng_after"]}
	if speeches["error"] != OK:
		return speeches
	var messages: Array = speeches["messages"].duplicate(true)
	for message: Dictionary in messages:
		message["type"] = "person"
	var result := report(state, plan)
	if result["error"] != OK:
		return result
	if not result["text"].is_empty():
		messages.append({"type": "report", "text": result["text"], "sound_id": result["sound_id"]})
	var extra := extra_comment(state, plan, int(speeches["rng_after"]))
	if extra["error"] != OK:
		return extra
	if extra["message"] != null:
		var message: Dictionary = extra["message"]
		message["type"] = "person"
		message["force"] = -1
		messages.append(message)
	return {"error": OK, "messages": messages, "rng_after": int(extra["rng_after"])}


## Prepare the ordinary (non-critical) officer line without mutating the
## campaign. Its random state is committed after the synchronous feedback.
static func normal_speech(state: GameState, plan: Dictionary) -> Dictionary:
	if plan.get("error") != OK or bool(plan.get("critical", false)) or plan.get("people", []).is_empty():
		return {"error": ERR_INVALID_PARAMETER}
	var city: GameState.City = state.cities.get(plan["city"])
	var force: GameState.Force = state.forces.get(plan["force"])
	if city == null or force == null or not state.persons.has(plan["people"][0]):
		return {"error": ERR_INVALID_PARAMETER}
	var person: GameState.Person = state.persons[plan["people"][0]]
	var ruler: GameState.Person = state.persons.get(force.ruler)
	var id := 0x15d9 if person.status == 0 else (0x15da if _senior_relative(person, ruler) else 0x15dd)
	var rng := RandomNumberGenerator.new()
	rng.state = int(plan["rng_after"])
	var variant := rng.randi_range(0, 2)
	var text := _speech_text(city, id, variant)
	if text.is_empty():
		return {"error": ERR_FILE_CORRUPT}
	return {"error": OK, "text": text, "speaker": person.id, "sound_id": 170,
		"rng_before": int(plan["rng_after"]), "rng_after": rng.state}


## The ordinary critical branch has two speakers: the officer and the source
## civilian NPC. Special-pair dialogue is a separate branch.
static func critical_speeches(state: GameState, plan: Dictionary) -> Dictionary:
	if plan.get("error") != OK or not bool(plan.get("critical", false)) or not plan.get("special_pair", []).is_empty():
		return {"error": ERR_INVALID_PARAMETER}
	var city: GameState.City = state.cities.get(plan["city"])
	var person: GameState.Person = state.persons.get(plan.get("critical_person", -1))
	if city == null or person == null:
		return {"error": ERR_INVALID_PARAMETER}
	var npc: GameState.Person
	for candidate: GameState.Person in state.persons.values():
		if candidate.character_key == 0x2a2:
			npc = candidate
			break
	if npc == null:
		return {"error": ERR_UNAVAILABLE}
	var rng := RandomNumberGenerator.new()
	rng.state = int(plan["rng_after"])
	var first := _speech_text(city, 0x16c3 if person.status == 0 else 0x16c4, rng.randi_range(0, 2))
	var second := _speech_text(city, 0x16c8, rng.randi_range(0, 2), person)
	if first.is_empty() or second.is_empty():
		return {"error": ERR_FILE_CORRUPT}
	return {"error": OK, "messages": [{"text": first, "speaker": person.id, "sound_id": 170, "force": plan["force"]},
		{"text": second, "speaker": npc.id, "sound_id": 8, "force": -1}],
		"rng_before": int(plan["rng_after"]), "rng_after": rng.state}


static func special_speeches(state: GameState, plan: Dictionary) -> Dictionary:
	var pair: Variant = plan.get("special_pair")
	if plan.get("error") != OK or not pair is Array or pair.size() != 2:
		return {"error": ERR_INVALID_PARAMETER}
	var first: GameState.Person = state.persons.get(int(pair[0]))
	var second: GameState.Person = state.persons.get(int(pair[1]))
	if first == null or second == null:
		return {"error": ERR_INVALID_PARAMETER}
	var metadata: Variant = JSON.parse_string(FileAccess.get_file_as_string(TEMPLATE))
	if not metadata is Dictionary or not metadata.get("special_pair_lines") is Dictionary:
		return {"error": ERR_FILE_CORRUPT}
	var lines: Variant = metadata["special_pair_lines"].get("%d:%d" % [first.character_key, second.character_key])
	if not lines is Array or lines.size() != 2:
		return {"error": ERR_UNAVAILABLE}
	return {"error": OK, "messages": [{"text": String(lines[0]).hex_decode(), "speaker": first.id, "sound_id": 170, "force": plan["force"]},
		{"text": String(lines[1]).hex_decode(), "speaker": second.id, "sound_id": 170, "force": plan["force"]}],
		"rng_before": int(plan["rng_after"]), "rng_after": int(plan["rng_after"])}


## Optional civilian comment follows the report. The caller supplies the
## source command's state at this point in its execution.
static func extra_comment(state: GameState, plan: Dictionary, rng_state: int) -> Dictionary:
	if plan.get("error") != OK or plan.get("people", []).is_empty():
		return {"error": ERR_INVALID_PARAMETER}
	var force: GameState.Force = state.forces.get(plan["force"])
	var city := state.building(plan["city"])
	var person: GameState.Person = state.persons.get(plan["people"][0])
	if force == null or city == null or person == null:
		return {"error": ERR_INVALID_PARAMETER}
	var rng := RandomNumberGenerator.new()
	rng.state = rng_state
	var id := 0
	var npc_key := 0
	if rng.randi_range(0, 99) < 10:
		id = 0x16f1
		npc_key = 0x29f
	else:
		for group: Dictionary in COMMENT_GROUPS:
			if group["field"] == "durability":
				var own_hidden := _hidden_force(state, force)
				var any_hidden := _has_hidden_force(state)
				if own_hidden["error"] != OK or any_hidden["error"] != OK:
					return {"error": ERR_UNAVAILABLE, "reason": "Comment requires represented force relationships"}
				if own_hidden["value"] or not any_hidden["value"]:
					continue
			var region := _comment_region_matches(state, force, group)
			if region["error"] != OK:
				return region
			if region["value"] and rng.randi_range(0, 99) < 10:
				id = int(group["id"])
				npc_key = int(group["npc"])
				break
	if id == 0:
		return {"error": OK, "message": null, "rng_after": rng.state}
	var npc: GameState.Person
	for candidate: GameState.Person in state.persons.values():
		if candidate.character_key == npc_key:
			npc = candidate
			break
	if npc == null:
		return {"error": ERR_UNAVAILABLE}
	var metadata: Variant = JSON.parse_string(FileAccess.get_file_as_string(TEMPLATE))
	if not metadata is Dictionary or not metadata.get("normal_speech_variants") is Dictionary:
		return {"error": ERR_FILE_CORRUPT}
	var variants: Variant = metadata["normal_speech_variants"].get(str(id))
	if not variants is Array or variants.is_empty():
		return {"error": ERR_FILE_CORRUPT}
	var text := _speech_text(city, id, rng.randi_range(0, variants.size() - 1), person)
	if text.is_empty():
		return {"error": ERR_FILE_CORRUPT}
	return {"error": OK, "message": {"text": text, "speaker": npc.id, "sound_id": 170, "message_id": id}, "rng_after": rng.state}


static func _hidden_force(state: GameState, force: GameState.Force) -> Dictionary:
	var parent: GameState.Force = state.forces.get(force.parent_force)
	if parent == null or not state.forces.has(parent.parent_force):
		return {"error": ERR_UNAVAILABLE}
	return {"error": OK, "value": not state.forces[parent.parent_force].ai_orders_enabled}


static func _has_hidden_force(state: GameState) -> Dictionary:
	if state.patrol_comment_hidden_outside:
		return {"error": OK, "value": true}
	for force: GameState.Force in state.forces.values():
		var hidden := _hidden_force(state, force)
		if hidden["error"] != OK:
			return hidden
		if hidden["value"]:
			return {"error": OK, "value": true}
	return {"error": OK, "value": false}


static func _comment_region_matches(state: GameState, force: GameState.Force, group: Dictionary) -> Dictionary:
	var parent: GameState.Force = state.forces.get(force.parent_force)
	if parent == null:
		return {"error": ERR_UNAVAILABLE, "reason": "Comment requires the force's parent"}
	var ruler := parent.ruler
	var total := 0
	var owned := false
	for id: int in group["cities"]:
		var city: GameState.City = state.cities.get(id)
		if city != null:
			if city.military_status == 0:
				continue
			total += int(city.get(group["field"]))
			var owner: GameState.Force = state.forces.get(city.owner)
			if city.owner >= 0:
				if owner == null or not state.forces.has(owner.parent_force):
					return {"error": ERR_UNAVAILABLE, "reason": "Comment requires the city's force relationship"}
				var city_parent: GameState.Force = state.forces[owner.parent_force]
				if not state.forces.has(city_parent.parent_force):
					return {"error": ERR_UNAVAILABLE, "reason": "Comment requires the city's force relationship"}
				if state.forces[city_parent.parent_force].ruler == ruler:
					owned = true
		else:
			var row: Variant = state.patrol_comment_outside.get(str(id))
			if row is Dictionary:
				total += int(row[group["field"]])
				if int(row["ruler"]) == ruler:
					owned = true
	return {"error": OK, "value": owned and total < int(group["limit"])}


static func _senior_relative(person: GameState.Person, ruler: GameState.Person) -> bool:
	if ruler == null:
		return false
	var related := person.id == ruler.parent or person.parent == ruler.id or (person.parent >= 0 and person.parent == ruler.parent)
	return person.character_key == 1 or (related and person.birth_year_offset < ruler.birth_year_offset)


static func _speech_text(city: RefCounted, id: int, variant: int, person: GameState.Person = null, template_path: String = TEMPLATE) -> PackedByteArray:
	var metadata: Variant = JSON.parse_string(FileAccess.get_file_as_string(template_path))
	if not metadata is Dictionary or not metadata.get("normal_speech_variants") is Dictionary:
		return PackedByteArray()
	var variants: Variant = metadata["normal_speech_variants"].get(str(id))
	if not variants is Array or variant < 0 or variant >= variants.size():
		return PackedByteArray()
	var raw: PackedByteArray = String(variants[variant]).hex_decode()
	var prefix: PackedByteArray = _without_terminator(String(metadata["city_prefix_hex"]).hex_decode())
	var suffix: PackedByteArray = _without_terminator(String(metadata["city_suffix_hex"]).hex_decode())
	var person_prefix: PackedByteArray = _without_terminator(String(metadata["person_prefix_hex"]).hex_decode())
	var result := PackedByteArray()
	var cursor := 0
	while cursor < raw.size():
		if raw[cursor] == 2:
			if cursor + 2 >= raw.size():
				return PackedByteArray()
			if raw[cursor + 1] == 0x8c:
				var end := cursor + 2
				while end < raw.size() and raw[end] >= 48 and raw[end] <= 57:
					end += 1
				if end >= raw.size() or raw[end] != 98:
					return PackedByteArray()
				var digits := raw.slice(cursor + 2, end)
				result.append_array(PackedByteArray([27, 91]))
				if digits.get_string_from_ascii().to_int() < 30:
					result.append_array(digits)
				result.append(98)
				cursor = end + 1
				continue
			if raw[cursor + 1] == 0x3d and raw[cursor + 2] in [0xa7, 0xa8]:
				result.append_array(prefix)
				result.append_array(_without_terminator(city.name_code))
				result.append_array(suffix)
			elif raw[cursor + 1] == 2 and raw[cursor + 2] == 0xda and person != null:
				result.append_array(person_prefix)
				result.append_array(_without_terminator(person.surname_code))
				result.append_array(_without_terminator(person.given_name_code))
				result.append_array(suffix)
			else:
				return PackedByteArray()
			cursor += 3
		else:
			result.append(raw[cursor])
			cursor += 1
	result.append(0)
	return result


static func report(state: GameState, plan: Dictionary) -> Dictionary:
	if plan.get("error") != OK or not state.cities.has(plan.get("city", -1)):
		return {"error": ERR_INVALID_PARAMETER}
	var city: GameState.City = state.cities[plan["city"]]
	if city.order != int(plan["order_before"]):
		return {"error": ERR_BUSY}
	var gain: int = plan["gain"]
	if gain <= 0:
		return {"error": OK, "text": PackedByteArray()}
	var metadata: Variant = JSON.parse_string(FileAccess.get_file_as_string(TEMPLATE))
	if not metadata is Dictionary:
		return {"error": ERR_FILE_CORRUPT}
	var raw: PackedByteArray = String(metadata["report_hex"]).hex_decode()
	var prefix: PackedByteArray = _without_terminator(String(metadata["city_prefix_hex"]).hex_decode())
	var suffix: PackedByteArray = _without_terminator(String(metadata["city_suffix_hex"]).hex_decode())
	var new_order := city.order + gain
	var old_forecast := Forecast.city_growth(state, city.id)
	var new_forecast := Forecast.city_growth(state, city.id, new_order)
	var numbers := [new_order, gain, new_forecast, new_forecast - old_forecast]
	var result := PackedByteArray()
	var cursor := 0
	while cursor < raw.size():
		var byte := int(raw[cursor])
		if byte == 5:
			break
		if byte == 2:
			if cursor + 1 >= raw.size():
				return {"error": ERR_FILE_CORRUPT}
			var token := int(raw[cursor + 1])
			if token == 0x3d and cursor + 2 < raw.size() and raw[cursor + 2] == 0x9e:
				result.append_array(prefix)
				result.append_array(_without_terminator(city.name_code))
				result.append_array(suffix)
				cursor += 3
				continue
			if token >= 0x65 and token <= 0x68:
				result.append_array(str(numbers[token - 0x65]).to_ascii_buffer())
				cursor += 2
				continue
			return {"error": ERR_FILE_UNRECOGNIZED}
		result.append(byte)
		cursor += 1
	result.append(0)
	return {"error": OK, "text": result, "sound_id": 18, "music_id": 27,
		"new_order": new_order, "gain": gain, "old_forecast": old_forecast, "new_forecast": new_forecast}


static func _without_terminator(raw: PackedByteArray) -> PackedByteArray:
	var end := raw.find(0)
	return raw if end < 0 else raw.slice(0, end)
