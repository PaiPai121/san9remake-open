class_name TurnOrder
extends RefCounted
## Order the represented forces at the start of a command period.

const TURN_MESSAGES := "res://imported/messages/turn.json"


static func end_confirmation(state: GameState, force_id: int) -> PackedByteArray:
	if not state.forces.has(force_id):
		return PackedByteArray()
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(TURN_MESSAGES))
	var raw := String(data["end_confirmation"]).hex_decode()
	var atom := PackedByteArray([2, 0x1f, 0xc7])
	var at := -1
	for index in range(raw.size() - atom.size() + 1):
		if raw.slice(index, index + atom.size()) == atom:
			at = index
			break
	var end := raw.find(5)
	if at < 0 or end < at + atom.size():
		return PackedByteArray()
	var prefix := String(data["force_prefix"]).hex_decode()
	var suffix := String(data["name_suffix"]).hex_decode()
	var name := state.force_name_bytes(force_id)
	var text := raw.slice(0, at) + _trim(prefix) + _trim(name) + _trim(suffix) + raw.slice(at + atom.size(), end)
	text.append(0)
	return text


static func _trim(raw: PackedByteArray) -> PackedByteArray:
	var end := raw.find(0)
	return raw if end < 0 else raw.slice(0, end)


static func for_campaign(state: GameState) -> Array[int]:
	var ordered: Array[int] = []
	for id: int in state.forces:
		if not state.forces.has(state.forces[id].parent_force):
			return []
		ordered.append(id)
	ordered.sort()
	for index in range(1, ordered.size()):
		var at := index
		while at > 0 and _priority(state, ordered[at]) > _priority(state, ordered[at - 1]):
			var previous := ordered[at - 1]
			ordered[at - 1] = ordered[at]
			ordered[at] = previous
			at -= 1
	return ordered


## Resolve the remaining AI forces in the frozen command order.
static func remaining_after_player(state: GameState, player: int) -> Dictionary:
	if player != state.player_force or not state.forces.has(player):
		return {"error": ERR_INVALID_PARAMETER}
	var order := state.command_force_order
	if order.is_empty() or order[0] != player:
		return {"error": ERR_UNAVAILABLE, "reason": "The player's position in the force order is unresolved"}
	var forces: Array[int] = []
	for index in range(1, order.size()):
		var id: int = order[index]
		if (state.forces[id].relation_flags & 1) != 0:
			return {"error": ERR_UNAVAILABLE, "force": id, "reason": "Another force is waiting for player commands"}
		forces.append(id)
	return {"error": OK, "forces": forces}


static func _priority(state: GameState, force_id: int) -> int:
	var force: GameState.Force = state.forces[force_id]
	var parent: GameState.Force = state.forces[force.parent_force]
	return maxi(1000 - parent.reputation, 0) + (2000 if force_id == parent.id else 0) + (4000 if force_id == state.player_force or (force.relation_flags & 1) != 0 else 0)
