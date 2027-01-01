extends RefCounted
## Resolve the original lines before the duel changes officers or allegiances.

const MessagePool = preload("res://core/data/message_pool.gd")
const MessageVM = preload("res://scripts/original/message_vm.gd")
const Round = preload("res://core/rules/duel_round.gd")
const SortieFeedback = preload("res://core/rules/sortie_feedback.gd")
const NAMES := "res://assets/original/art/scenario-ui-rules.json"

static var _name_styles: Dictionary

var _rng := RandomNumberGenerator.new()
var _vm := MessageVM.new()
var _calendar_mode: int
var _courtesy: Dictionary
var _error := ""


func prepare(state: GameState, attacker: GameState.Army, defender: GameState.Army, bouts: Array) -> Dictionary:
	var owners := Vector2i(state.forces[attacker.owner].parent_force, state.forces[defender.owner].parent_force)
	return _prepare(state, owners, defender.officers[0], bouts, [], [])


func prepare_scripted(state: GameState, owners: Vector2i, bouts: Array, greetings: Array, victory_lines: Array) -> Dictionary:
	return _prepare(state, owners, bouts[0]["officers"].y, bouts, greetings, victory_lines)


func _prepare(state: GameState, owners: Vector2i, defending_commander: int, bouts: Array, greetings: Array, victory_lines: Array) -> Dictionary:
	_error = ""
	var error := MessagePool.ensure_loaded()
	if error != OK:
		return {"error": error, "reason": "Cannot read the original duel message pool"}
	_courtesy = CampaignLoader.officer_courtesy_names(state.scenario_id).duplicate()
	if _courtesy.is_empty():
		return {"error": ERR_FILE_CORRUPT, "reason": "Cannot read the original scenario courtesy names"}
	for id: String in state.registered_officer_texts:
		_courtesy[int(id)] = String(state.registered_officer_texts[id]["courtesy"]).hex_decode()
	if _name_styles.is_empty():
		var rules: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(NAMES))
		_name_styles = rules["selection_dialogs"]["entity_strings"]
	_calendar_mode = state.story_mode
	_rng.state = state.rng.state
	var left_force := state.force_name_bytes(owners.x)
	var right_force := state.force_name_bytes(owners.y)
	var forces := [left_force, right_force]
	var previous := Vector2i(-1, -1)
	var entries: Array[Dictionary] = []
	for bout: Dictionary in bouts:
		var ids: Vector2i = bout["officers"]
		var fighters: Array[GameState.Person] = [state.persons[ids.x], state.persons[ids.y]]
		var strengths: Vector2i = bout["strength"]
		var opening: Array[Dictionary] = []
		if not greetings.is_empty():
			for line: Array in greetings:
				var side: int = line[1]
				opening.append(_cue(line[0], side, [fighters[side], fighters[1 - side]], strengths[side], forces[side]))
		elif entries.is_empty():
			var commander: GameState.Person = state.persons[defending_commander]
			opening.append(_cue(0x1b53, 0, [fighters[0], commander], strengths.x, left_force))
			opening.append(_cue(0x1b75, 1, [fighters[1], fighters[0]], strengths.y, right_force))
		else:
			for side in 2:
				if ids[side] != previous[side]:
					opening.append(_cue(0x1b53, side, [fighters[side], state.persons[previous[side]], fighters[1 - side]], strengths[side]))
		var strikes: Array[Dictionary] = []
		for blow: Dictionary in bout["blows"]:
			var attacking := int(blow["attacking_side"])
			var defending := 1 - attacking
			var lead := _lead_message(int(blow["outcome"]))
			var before := _cue(lead, attacking, [fighters[attacking]], strengths[attacking]) if lead >= 0 else {}
			strengths[defending] = int(blow["strength_after"])
			var reply := _reply_message(int(blow["outcome"]))
			var after := _cue(reply, defending, [fighters[defending]], strengths[defending]) if reply >= 0 and int(blow["stamina_after"]) > 0 else {}
			strikes.append({"before": before, "after": after})
		var loser := int(bout["losing_side"])
		var winner := 1 - loser
		var closing: Array[Dictionary] = []
		if victory_lines.is_empty():
			closing.append(_cue(0x1b91, winner, [fighters[winner], fighters[loser]], strengths[winner], forces[loser]))
		else:
			for line: Array in victory_lines[winner]:
				var side: int = line[1]
				closing.append(_cue(line[0], side, [fighters[side], fighters[1 - side]], strengths[side], forces[side]))
		entries.append({"opening": opening, "strikes": strikes, "closing": closing})
		previous = ids
	if not _error.is_empty():
		return {"error": ERR_INVALID_DATA, "reason": _error}
	return {"error": OK, "bouts": entries}


func _lead_message(outcome: int) -> int:
	match outcome:
		Round.Outcome.HEAVY_HIT: return 0x1bde
		Round.Outcome.WOUND: return 0x1bec
		Round.Outcome.GUARD:
			if _rng.randi_range(0, 99) < 8:
				return 0x1bde
			if _rng.randi_range(0, 99) < 4:
				return 0x1bec
	return -1


static func _reply_message(outcome: int) -> int:
	match outcome:
		Round.Outcome.GUARD: return 0x1bfa
		Round.Outcome.HEAVY_HIT: return 0x1be5
		Round.Outcome.WOUND: return 0x1bf3
	return -1


func _cue(id: int, side: int, people: Array, strength: int, force := PackedByteArray()) -> Dictionary:
	if not _error.is_empty():
		return {}
	var reply := _vm.prepare_with_entities(MessagePool.source, id, _atom.bind(people, strength, force),
		_relation.bind(people), _rng.randi(), _calendar_mode)
	var text: PackedByteArray = reply["display_bytes"]
	if not reply["resolved"] or text.size() <= 1:
		_error = "Original duel message %04X could not be displayed: %s" % [id, reply["error"]]
	return {"side": side, "id": id, "text": text}


func _atom(family: int, slot: int, field: int, people: Array, strength: int, force: PackedByteArray) -> Variant:
	if family == 3 and slot == 0 and field == 0xc7:
		return _styled_name("name_inline_prefix", force) if not force.is_empty() else 0
	if family != 0 or slot < 0 or slot >= people.size():
		return null
	var person: GameState.Person = people[slot]
	match field:
		0x39: return person.character_key
		0x4e: return strength if slot == 0 else person.effective_strength
		0x91: return person.disposition
		0xda: return _styled_name("military_inline_prefix", _trim(person.surname_code) + _trim(person.given_name_code))
		0xdb: return _styled_name("military_inline_prefix", person.surname_code)
		0xdd: return _styled_name("military_inline_prefix", _courtesy.get(person.id, PackedByteArray()))
		0xe3: return SortieFeedback.person_with_rank(person)
		0xf7: return int(person.female)
	return null


static func _relation(operation: int, first: int, second: int, people: Array) -> int:
	if first < 0 or second < 0 or first >= people.size() or second >= people.size():
		return 0
	var a: GameState.Person = people[first]
	var b: GameState.Person = people[second]
	match operation:
		3: return int(a.id == b.parent or b.id == a.parent)
		5: return int(a.kinship_group >= 0 and a.kinship_group == b.kinship_group)
		6: return int(SortieFeedback.senior_relative(a, b))
	return 0


static func _styled_name(key: String, raw: PackedByteArray) -> PackedByteArray:
	return _trim(String(_name_styles[key]["bytes_hex"]).hex_decode()) + _trim(raw) \
		+ _trim(String(_name_styles["name_inline_suffix"]["bytes_hex"]).hex_decode())


static func _trim(raw: PackedByteArray) -> PackedByteArray:
	var end := raw.find(0)
	return raw if end < 0 else raw.slice(0, end)
