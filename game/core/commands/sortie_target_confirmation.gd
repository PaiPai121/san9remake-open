extends RefCounted
## Diplomatic confirmations before final sortie settings.

const TEXTS := "res://imported/sortie/target_warnings.json"
static var _texts := {}


static func prepare(selection: RefCounted, target_id: int) -> Dictionary:
	var state: GameState = selection.state
	var qualified: bool = target_id in selection.army_targets() if target_id >= 250 else selection.can_target_building(target_id)
	if not qualified or not state.forces.has(selection.force_id):
		return {"error": ERR_INVALID_PARAMETER}
	var source: GameState.Force = state.forces[selection.force_id]
	var objective: RefCounted = state.armies[target_id] if target_id >= 250 else state.building(target_id)
	if objective.owner == -1:
		return {"error": OK, "warnings": []}
	if not state.forces.has(objective.owner):
		return {"error": ERR_UNAVAILABLE}
	var target_owner: GameState.Force = state.forces[objective.owner]
	if not state.forces.has(target_owner.parent_force) or not state.forces.has(source.parent_force):
		return {"error": ERR_UNAVAILABLE}
	var actor: GameState.Force = state.forces[source.parent_force]
	var target: GameState.Force = state.forces[target_owner.parent_force]
	if actor.ruler == target.ruler:
		return {"error": OK, "warnings": []}
	var already_targeting := false
	var already_special := false
	var already_linked := false
	for army: GameState.Army in state.armies.values():
		if army.military_status in [0, 4, 7] or (army.military_flags & 2) != 0 or army.order_type != 38:
			continue
		if not state.forces.has(army.owner):
			return {"error": ERR_UNAVAILABLE}
		if state.forces[army.owner].parent_force != actor.id:
			continue
		var existing: RefCounted = state.armies.get(army.target_army) if army.target_army >= 250 else state.building(army.target_building)
		if existing == null:
			return {"error": ERR_UNAVAILABLE, "reason": "Existing attack target force is not represented"}
		if existing.owner < 0:
			continue
		if not state.forces.has(existing.owner) or not state.forces.has(state.forces[existing.owner].parent_force):
			return {"error": ERR_UNAVAILABLE}
		var opponent: GameState.Force = state.forces[state.forces[existing.owner].parent_force]
		already_targeting = already_targeting or opponent.id == target.id
		already_special = already_special or ((actor.relation_flags & 0x30) != 0 and (opponent.relation_flags & 0x30) != 0)
		already_linked = already_linked or ((actor.relation_flags & 0x30) != 0 and (actor.relation_link == opponent.id or opponent.relation_link == actor.id))
	var warnings := []
	if actor.relations[target.id] >= 60 and not already_targeting:
		warnings.append({"message": 0x17e9, "target_force": target.id})
	if (actor.relation_flags & 0x30) != 0 and (target.relation_flags & 0x30) != 0 and not already_special:
		warnings.append({"message": 0x17b5, "force": actor.id})
	if (actor.relation_link == target.id or target.relation_link == actor.id) and not already_linked:
		warnings.append({"message": 0x17b6, "target_force": target.id})
	return {"error": OK, "warnings": warnings}


static func message(state: GameState, warning: Dictionary) -> Dictionary:
	if _texts.is_empty():
		_texts = JSON.parse_string(FileAccess.get_file_as_string(TEXTS))
	var id: int = warning["message"]
	var raw := String(_texts["messages"][str(id)]).hex_decode()
	var replacement := PackedByteArray()
	var atom: PackedByteArray
	if id == 0x17e9 or id == 0x17b6:
		var force_id: int = warning["target_force"]
		if not state.forces.has(force_id):
			return {"error": ERR_UNAVAILABLE}
		replacement = _trim(String(_texts["force_prefix_hex"]).hex_decode()) + _trim(state.force_name_bytes(force_id))
		atom = PackedByteArray([2, 0x1f, 0xc7])
	elif id == 0x17b5:
		var actor: GameState.Force = state.forces.get(warning["force"])
		if actor == null:
			return {"error": ERR_UNAVAILABLE}
		var emperor_force: GameState.Force
		var ids := state.forces.keys()
		ids.sort()
		for force_id: int in ids:
			var candidate: GameState.Force = state.forces[force_id]
			if candidate.parent_force == candidate.id and (candidate.relation_flags & 0x40) != 0:
				emperor_force = candidate
				break
		if emperor_force == null or not state.persons.has(emperor_force.ruler):
			return {"error": ERR_UNAVAILABLE, "reason": "The emperor's force is outside the represented campaign"}
		var person: GameState.Person = state.persons[emperor_force.ruler]
		replacement = _trim(String(_texts["person_prefix_hex"]).hex_decode()) + _trim(person.surname_code) + _trim(person.given_name_code)
		atom = PackedByteArray([2, 1, 0xda])
		var branch_marker := PackedByteArray([5, 5, 5])
		var branch_end := _find_bytes(raw, branch_marker)
		if branch_end < 0:
			return {"error": ERR_FILE_CORRUPT}
		raw = raw.slice(9, branch_end) if (actor.relation_flags & 0x20) != 0 else raw.slice(branch_end + 3)
	else:
		return {"error": ERR_INVALID_PARAMETER}
	replacement.append_array(_trim(String(_texts["name_suffix_hex"]).hex_decode()))
	var position := _find_bytes(raw, atom)
	var end := raw.find(5)
	if end < 0:
		end = raw.size()
	if position < 0 or end < position + atom.size():
		return {"error": ERR_FILE_CORRUPT}
	var text := raw.slice(0, position) + replacement + raw.slice(position + atom.size(), end)
	text.append(0)
	return {"error": OK, "text": text}


static func _find_bytes(raw: PackedByteArray, needle: PackedByteArray) -> int:
	for index in range(raw.size() - needle.size() + 1):
		if raw.slice(index, index + needle.size()) == needle:
			return index
	return -1


static func _trim(raw: PackedByteArray) -> PackedByteArray:
	var end := raw.find(0)
	return raw if end < 0 else raw.slice(0, end)
