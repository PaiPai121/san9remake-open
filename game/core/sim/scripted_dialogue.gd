extends RefCounted
## Prepares a map conversation from the original PK messages.

const MessagePool = preload("res://core/data/message_pool.gd")


static func insert_feedback(scene: Dictionary, after_lines: int, feedback: Array[Dictionary]) -> void:
	var events: Array = scene["events"]
	var dialogue: Dictionary = events.pop_front()
	var lines: Array = dialogue["messages"]
	dialogue["during_execution"] = true
	var sequence: Array[Dictionary] = []
	if after_lines > 0:
		var opening := dialogue.duplicate()
		opening["messages"] = lines.slice(0, after_lines)
		sequence.append(opening)
	sequence.append_array(feedback)
	if after_lines < lines.size():
		dialogue["messages"] = lines.slice(after_lines)
		sequence.append(dialogue)
	scene["events"] = sequence + events


static func insert_treasure(result: Dictionary, state: GameState, position: int, treasure: int, still: int) -> void:
	var caption: PackedByteArray = state.treasures[treasure].name_code + PackedByteArray([0])
	result["events"][0]["messages"].insert(position, {"type": "dialog", "text": caption, "still_id": still})


static func repeat_help(state: GameState, location: int, reminder: Array, instructions: int, question := 0x24d0) -> Dictionary:
	var result := prepare(state, location, [reminder, [question], [instructions]])
	if result["error"] == OK:
		var lines: Array = result["events"][0]["messages"]
		var review: Dictionary = lines.pop_back()
		lines[1]["repeat_help"] = review["text"]
	return result


static func prepare(state: GameState, location: int, lines: Array) -> Dictionary:
	var error := MessagePool.ensure_loaded()
	if error != OK:
		return {"error": error}
	var vm := San9MessageVM.new()
	var messages: Array[Dictionary] = []
	for line: Array in lines:
		var cue := vm.prepare_with_entities(MessagePool.source, line[0], Callable(), Callable(), 0, state.story_mode)
		if not cue["resolved"]:
			return {"error": ERR_INVALID_DATA, "message": line[0], "reason": cue["error"]}
		var text: PackedByteArray = cue["display_bytes"]
		if line.size() == 1:
			messages.append({"type": "dialog", "text": text, "sound_path": "res://imported/messages/sound_27.wav"})
		else:
			messages.append({"type": "officer_dialogue", "text": text, "speaker": line[1],
				"force": line[2] if line.size() > 2 else state.player_force, "sound_id": 170})
	return {"error": OK, "events": [{"type": "scripted_dialogue", "square": state.building(location).cell, "messages": messages}]}
