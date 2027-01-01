extends RefCounted
## Introductory lesson. The player tries commands, then inspects the map.

enum Phase { INTRODUCTION, COMMANDS, INFORMATION, COMPLETE }

const Instruction = preload("res://core/sim/scripted_dialogue.gd")
const Text = preload("res://core/rules/battle_feedback.gd")
const XINYE := 28
const LIU_BEI := 621
const GUAN_YU := 95
const ZHANG_FEI := 416
const OPENING := [
	[0x26a0], [0x26aa], [0x2550], [0x2556, LIU_BEI], [0x2552], [0x2557, LIU_BEI],
	[0x2554], [0x2558, LIU_BEI], [0x2555],
	[0x2559], [0x255b], [0x2564, LIU_BEI], [0x255c], [0x2565, LIU_BEI],
	[0x255e], [0x2566, LIU_BEI], [0x2562], [0x2567, LIU_BEI], [0x2563],
]
const INFORMATION := [
	[0x2568], [0x256a], [0x2573, LIU_BEI], [0x256b], [0x2574, LIU_BEI], [0x2575, LIU_BEI],
	[0x256c], [0x256d], [0x2576, LIU_BEI], [0x2577, LIU_BEI], [0x2578, LIU_BEI],
	[0x2579, LIU_BEI], [0x256e], [0x256f], [0x2570], [0x2571], [0x2572],
]
const ENDING := [
	[0x257a], [0x257c], [0x2581, LIU_BEI], [0x2582, GUAN_YU], [0x2583, ZHANG_FEI],
	[0x2584, ZHANG_FEI], [0x257d], [0x2585, LIU_BEI], [0x257e], [0x257f],
	[0x2586, LIU_BEI], [0x2587], [0x2588, LIU_BEI],
]


static func applies(state: GameState) -> bool:
	return state.campaign_id == "tutorial_00"


static func complete(state: GameState) -> bool:
	return applies(state) and state.tutorial_phase == Phase.COMPLETE


static func opening(state: GameState) -> Dictionary:
	var result := Instruction.prepare(state, XINYE, OPENING)
	if result["error"] == OK:
		state.tutorial_phase = Phase.COMMANDS
	return result


static func advance(state: GameState) -> Dictionary:
	var result: Dictionary
	match state.tutorial_phase:
		Phase.COMMANDS:
			result = Instruction.prepare(state, XINYE, INFORMATION)
			if result["error"] == OK:
				var lines: Array = result["events"][0]["messages"]
				for focus: Array in [[2, 138], [5, 99], [9, 8], [11, 43], [13, XINYE]]:
					lines[focus[0]]["focus"] = focus[1]
				lines[14]["boundary"] = true
				lines[15]["boundary"] = false
				lines[15]["overview"] = true
				lines[16]["overview"] = false
		Phase.INFORMATION:
			result = Instruction.prepare(state, XINYE, ENDING)
		_:
			return {"error": OK, "events": []}
	if result["error"] == OK:
		state.tutorial_phase += 1
	return result


static func daily_reports(state: GameState) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	if not applies(state) or state.day % 10 % 3 != 1:
		return result
	var group := state.day / 3
	var first_period := state.tutorial_phase == Phase.COMMANDS and group in range(3)
	var second_period := state.tutorial_phase == Phase.INFORMATION and group in range(3, 6)
	if not first_period and not second_period:
		return result
	var force := state.player_force if second_period and group == 3 else -1
	for offset in 3:
		var id := 0x278a + group * 3 + offset
		var text := Text._render_bytes(Text._source_text(id), {}, [])
		result.append({"type": "report", "text": text, "force": force, "style": 1, "square": state.cities[XINYE].cell})
	return result
