extends RefCounted
## The five objectives of the Xinye sortie lesson.

enum Phase { DEPLOY, DEFEAT_LU_KUANG, RETURN, DEFEND, PRISONERS, COMPLETE, FAILED }
enum PrisonerChoice { EXECUTE = 1, RELEASE = 2 }

const Dialogue := preload("res://core/sim/scripted_dialogue.gd")
const XINYE := 28
const LIU_BEI := 621
const XU_SHU := 281
const LU_KUANG := 638
const CAO_REN := 324
const LI_DIAN := 597
const MESSENGER := 695
const OPENING := [[0x26a3], [0x269e], [0x2519], [0x251e, LIU_BEI], [0x251f, XU_SHU], [0x251c]]
const RETURN_BRIEFING := [[0x252c], [0x252e]]
const DEFENSE_BRIEFING := [[0x2535], [0x2537, MESSENGER], [0x2538, LIU_BEI], [0x2539, XU_SHU], [0x253a]]
const PRISONER_BRIEFING := [[0x2541], [0x2544, LIU_BEI], [0x2545, XU_SHU], [0x2546, LIU_BEI], [0x2547, XU_SHU], [0x2543]]


static func applies(state: GameState) -> bool:
	return state.campaign_id == "tutorial_03"


static func complete(state: GameState) -> bool:
	return applies(state) and state.tutorial_phase in [Phase.COMPLETE, Phase.FAILED]


static func opening(state: GameState) -> Dictionary:
	return Dialogue.prepare(state, XINYE, OPENING)


static func record_prisoner_choice(state: GameState, location: int, choice: PrisonerChoice) -> void:
	if applies(state) and state.tutorial_phase == Phase.PRISONERS and location == XINYE:
		state.tutorial_prisoner_choices |= choice


static func advance(state: GameState) -> Dictionary:
	if complete(state):
		return {"error": OK, "events": []}
	var city: GameState.City = state.cities[XINYE]
	if city.owner != state.player_force:
		return _advance_to(state, Phase.FAILED, [[0x24d3]])
	if state.year > 207 or (state.year == 207 and state.month >= 7):
		return _advance_to(state, Phase.FAILED, [[0x24d4]])
	var lu := _attacking(state, LU_KUANG)
	match state.tutorial_phase:
		Phase.DEPLOY:
			if not _has_field_army(state) and lu != null:
				return Dialogue.repeat_help(state, XINYE, [0x2524, XU_SHU], 0x251c)
			var lines := [[0x26ab], [0x2522, LIU_BEI], [0x2523, XU_SHU]] if lu != null else [[0x2525, XU_SHU]]
			return _advance_to(state, Phase.DEFEAT_LU_KUANG, lines)
		Phase.DEFEAT_LU_KUANG:
			if lu == null:
				return _advance_to(state, Phase.RETURN, [[0x26ac], [0x2526, LIU_BEI], [0x2527, XU_SHU]] + RETURN_BRIEFING)
			if not _has_field_army(state):
				return _advance_to(state, Phase.FAILED, [[0x24d3]])
			var line := 0x2528 if lu.soldiers > 5000 else (0x2529 if lu.soldiers > 3000 else (0x252a if lu.soldiers > 1000 else 0x252b))
			return Dialogue.prepare(state, XINYE, [[line, XU_SHU]])
		Phase.RETURN:
			if _has_field_army(state):
				return Dialogue.prepare(state, XINYE, [[0x2533, LIU_BEI], [0x2534, XU_SHU]])
			return _advance_to(state, Phase.DEFEND, [[0x26ad]] + DEFENSE_BRIEFING)
		Phase.DEFEND:
			var cao := _attacking(state, CAO_REN)
			if cao == null and _attacking(state, LI_DIAN) == null:
				return _advance_to(state, Phase.PRISONERS, [[0x26ae], [0x253b, LIU_BEI], [0x253c, XU_SHU]] + PRISONER_BRIEFING)
			if cao != null and cao.soldiers > 5000 and city.soldiers < 3000:
				return Dialogue.prepare(state, XINYE, [[0x253f, LIU_BEI], [0x2540, XU_SHU]])
			return {"error": OK, "events": []}
		Phase.PRISONERS:
			for officer: GameState.Person in state.persons.values():
				if officer.status == 4 and officer.location == XINYE:
					return Dialogue.repeat_help(state, XINYE, [0x254e, XU_SHU], 0x2543)
			var lines := [[0x26af]]
			if (state.tutorial_prisoner_choices & PrisonerChoice.EXECUTE) != 0:
				lines.append_array([[0x2548, LIU_BEI], [0x2549, XU_SHU]])
			elif (state.tutorial_prisoner_choices & PrisonerChoice.RELEASE) != 0:
				lines.append_array([[0x254a, LIU_BEI], [0x254b, XU_SHU]])
			else:
				lines.append_array([[0x254c, LIU_BEI], [0x254d, XU_SHU]])
			lines.append_array([[0x254f], [0x26a7, CAO_REN, 0]])
			return _advance_to(state, Phase.COMPLETE, lines)
	return {"error": OK, "events": []}


static func _advance_to(state: GameState, phase: Phase, lines: Array) -> Dictionary:
	var result := Dialogue.prepare(state, XINYE, lines)
	if result["error"] == OK:
		state.tutorial_phase = phase
	return result


static func _attacking(state: GameState, officer: int) -> GameState.Army:
	var army: GameState.Army = state.armies.get(state.persons[officer].location)
	return army if army != null and army.owner != state.player_force and army.order_type == 38 and army.military_status not in [0, 4, 7] else null


static func _has_field_army(state: GameState) -> bool:
	for army: GameState.Army in state.armies.values():
		if army.owner == state.player_force and army.military_status != 0 and (army.military_flags & 2) == 0:
			return true
	return false
