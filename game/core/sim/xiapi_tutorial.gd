extends RefCounted
## The final lesson gives advice each period and a deadline for taking Xiapi.

const Dialogue := preload("res://core/sim/scripted_dialogue.gd")
const XIAPI := 11
const CAO_CAO := 326
const GUO_JIA := 60
const ADVICE := [
	[0x25ed, 244], [0x25ee, 250], [0x25ef, 446], [0x25f0, 74],
	[0x262e, 626], [0x262f, 550], [0x2630, 82], [0x2631, 324], [0x2632, 6], [0x2633, 66],
	[0x2634, 279], [0x2635, 319], [0x2636, 446], [0x2637, 250], [0x2638, 244], [0x2639, 60], [0x263a, 326],
]
const COMPLETE := 18
const FAILED := 19


static func applies(state: GameState) -> bool:
	return state.campaign_id == "tutorial_05"


static func complete(state: GameState) -> bool:
	return applies(state) and state.tutorial_phase in [COMPLETE, FAILED]


static func opening(state: GameState) -> Dictionary:
	return Dialogue.prepare(state, XIAPI, [[0x25e8], [0x25eb, CAO_CAO], [0x25ec, GUO_JIA], [0x25ea]])


static func advance(state: GameState) -> Dictionary:
	if complete(state):
		return {"error": OK, "events": []}
	if state.cities[XIAPI].owner == state.player_force:
		var result := Dialogue.prepare(state, XIAPI, [[0x25f1]])
		if result["error"] == OK:
			state.tutorial_phase = COMPLETE
			result["events"][0]["xiapi_reward"] = not state.tutorial_review_extended
		return result
	if not state.forces.has(state.player_force) or state.forces[state.player_force].ruler != CAO_CAO:
		return _failure(state, [[0x24d3]])
	if not _officer_serves(state, GUO_JIA):
		return _failure(state, [[0x263d, CAO_CAO], [0x24d3]])
	var deadline := Vector3i(199, 6, 1) if state.tutorial_review_extended else Vector3i(198, 12, 1)
	var expired := state.year > deadline.x or (state.year == deadline.x and state.month >= deadline.y)
	if expired and state.tutorial_review_extended:
		return decline_extension(state)
	if expired:
		var prompt := Dialogue.prepare(state, XIAPI, [[0x263b]])
		if prompt["error"] == OK:
			var event: Dictionary = prompt["events"][0]
			var question: Dictionary = event["messages"].pop_back()
			event["xiapi_extension"] = question["text"]
		return prompt
	if state.tutorial_phase < ADVICE.size():
		var line: Array = ADVICE[state.tutorial_phase]
		var speaker: int = line[1] if _officer_serves(state, line[1]) else GUO_JIA
		var suggestion := Dialogue.prepare(state, XIAPI, [[line[0], speaker]])
		if suggestion["error"] == OK:
			state.tutorial_phase += 1
		return suggestion
	return {"error": OK, "events": []}


static func decline_extension(state: GameState) -> Dictionary:
	return _failure(state, [[0x24d4]])


static func _failure(state: GameState, lines: Array) -> Dictionary:
	var result := Dialogue.prepare(state, XIAPI, lines)
	if result["error"] == OK:
		state.tutorial_phase = FAILED
	return result


static func _officer_serves(state: GameState, id: int) -> bool:
	var officer: GameState.Person = state.persons[id]
	if officer.status not in [0, 1, 2, 3]:
		return false
	var force: GameState.Force = state.forces.get(state.person_force(id))
	return force != null and force.parent_force == state.player_force
