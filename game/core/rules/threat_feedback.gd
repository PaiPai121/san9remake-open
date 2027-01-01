extends RefCounted
## Original threat-dialogue text, prepared without consuming live RNG.

const TEMPLATE := "res://imported/messages/threat.json"
const ROOTS := [0x27a1, 0x27aa, 0x27b3, 0x27bc, 0x27fb, 0x27e9, 0x27f2]
const REPORTS := [0x2744, 0x2745, 0x2746, 0x2747, 0x274e, 0x274c, 0x274d]
static var _data := {}


static func prepare(state: GameState, speaker_id: int, target_id: int, decision: int, rng_state: int) -> Dictionary:
	if decision < 0 or decision >= ROOTS.size() or not state.persons.has(speaker_id) or not state.persons.has(target_id):
		return {"error": ERR_INVALID_PARAMETER}
	var speaker: GameState.Person = state.persons[speaker_id]
	var target: GameState.Person = state.persons[target_id]
	var rng := RandomNumberGenerator.new()
	rng.state = rng_state
	var variant := rng.randi_range(0, 2)
	var line := render_line(speaker, target, decision, variant)
	var report := render_report(speaker, decision)
	if line.is_empty() or report.is_empty():
		return {"error": ERR_FILE_CORRUPT}
	return {"error": OK, "line": line, "report": report, "speaker": speaker_id,
		"target": target_id, "decision": decision, "rng_before": rng_state, "rng_after": rng.state}


static func render_line(speaker: GameState.Person, target: GameState.Person, decision: int, variant: int) -> PackedByteArray:
	if decision < 0 or decision >= ROOTS.size() or variant < 0 or variant > 2:
		return PackedByteArray()
	var choice := speaker.disposition if speaker.disposition in [0, 1, 2] else 3
	var leaf: int = ROOTS[decision] + 1 + (0 if speaker.female else 4) + choice
	var variants: Array = _metadata()["lines"].get(str(leaf), [])
	if variants.size() != 3:
		return PackedByteArray()
	return _render(String(variants[variant]).hex_decode(), speaker, target)


static func render_report(speaker: GameState.Person, decision: int) -> PackedByteArray:
	if decision < 0 or decision >= REPORTS.size():
		return PackedByteArray()
	var raw: PackedByteArray = String(_metadata()["reports"].get(str(REPORTS[decision]), "")).hex_decode()
	return _render(raw, speaker, null)


static func _render(raw: PackedByteArray, speaker: GameState.Person, target: GameState.Person) -> PackedByteArray:
	var result := PackedByteArray()
	var prefix := _without_terminator(String(_metadata()["person_prefix_hex"]).hex_decode())
	var suffix := _without_terminator(String(_metadata()["person_suffix_hex"]).hex_decode())
	var cursor := 0
	while cursor < raw.size():
		if raw[cursor] == 5:
			break
		if raw[cursor] == 2:
			if cursor + 2 >= raw.size() or raw[cursor + 2] != 0xda:
				return PackedByteArray()
			var person: GameState.Person = speaker if raw[cursor + 1] == 1 else (target if raw[cursor + 1] == 2 else null)
			if person == null:
				return PackedByteArray()
			result.append_array(prefix)
			result.append_array(_without_terminator(person.surname_code))
			result.append_array(_without_terminator(person.given_name_code))
			result.append_array(suffix)
			cursor += 3
		else:
			result.append(raw[cursor])
			cursor += 1
	result.append(0)
	return result


static func _metadata() -> Dictionary:
	if _data.is_empty():
		_data = JSON.parse_string(FileAccess.get_file_as_string(TEMPLATE))
	return _data


static func _without_terminator(raw: PackedByteArray) -> PackedByteArray:
	var end := raw.find(0)
	return raw if end < 0 else raw.slice(0, end)
