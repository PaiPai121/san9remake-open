extends RefCounted
## From building a forward garrison to taking Wan in the Xinye siege lesson.

enum Phase { BUILD, SABOTAGE, DEPLOY, BESIEGE, COMPLETE, FAILED }
enum Sabotage { PENDING, FAILED, SUCCEEDED }

const Dialogue := preload("res://core/sim/scripted_dialogue.gd")
const XINYE := 28
const WAN := 27
const BUILDING_SITES := [136, 135, 90]
const LIU_BEI := 621
const XU_SHU := 281
const ZHANG_FEI := 416
const LIU_BIAO := 622
const OPENING := [[0x26a4], [0x269f], [0x25c3], [0x25c6, LIU_BEI], [0x25c7, XU_SHU], [0x25c5]]
const SABOTAGE_BRIEFING := [[0x25cd], [0x25d0, LIU_BEI], [0x25d1, XU_SHU], [0x25cf]]
const SIEGE_BRIEFING := [[0x25d6], [0x25db, LIU_BEI], [0x25dc, ZHANG_FEI], [0x25d9]]


static func applies(state: GameState) -> bool:
	return state.campaign_id == "tutorial_04"


static func complete(state: GameState) -> bool:
	return applies(state) and state.tutorial_phase in [Phase.COMPLETE, Phase.FAILED]


static func opening(state: GameState) -> Dictionary:
	return Dialogue.prepare(state, XINYE, OPENING)


static func record_sabotage(state: GameState, owner: int, target: int, succeeded: bool) -> void:
	if applies(state) and state.tutorial_phase == Phase.SABOTAGE and owner == state.player_force and target == WAN:
		state.tutorial_sabotage_result = Sabotage.SUCCEEDED if succeeded else maxi(state.tutorial_sabotage_result, Sabotage.FAILED)


static func advance(state: GameState) -> Dictionary:
	if complete(state):
		return {"error": OK, "events": []}
	var wan: GameState.City = state.cities[WAN]
	if wan.owner == state.player_force:
		return _advance_to(state, Phase.COMPLETE, WAN, [[0x2657], [0x25e1, LIU_BEI], [0x25e2, XU_SHU], [0x25e7], [0x26a8, LIU_BIAO, 6]])
	if state.cities[XINYE].owner != state.player_force:
		return _advance_to(state, Phase.FAILED, XINYE, [[0x24d3]])
	if state.year > 207 or (state.year == 207 and state.month >= 7):
		return _advance_to(state, Phase.FAILED, XINYE, [[0x24d4]])
	match state.tutorial_phase:
		Phase.BUILD:
			for location: int in BUILDING_SITES:
				var site: GameState.Facility = state.facilities.get(location - 50)
				if site != null and site.owner == state.player_force and not site.under_construction:
					return _advance_to(state, Phase.SABOTAGE, location, [[0x2652], [0x25c8, LIU_BEI], [0x25c9, XU_SHU]] + SABOTAGE_BRIEFING)
			for army: GameState.Army in state.armies.values():
				if army.owner == state.player_force and army.order_type in range(40, 51):
					return {"error": OK, "events": []}
			return Dialogue.repeat_help(state, XINYE, [0x25cc, XU_SHU], 0x25c5)
		Phase.SABOTAGE:
			if state.tutorial_sabotage_result == Sabotage.SUCCEEDED:
				return _advance_to(state, Phase.DEPLOY, WAN, [[0x2655], [0x25d2, LIU_BEI], [0x25d3, XU_SHU]] + SIEGE_BRIEFING)
			if state.tutorial_sabotage_result == Sabotage.FAILED:
				var retry := Dialogue.repeat_help(state, WAN, [0x25d5, XU_SHU], 0x25cf)
				if retry["error"] == OK:
					state.tutorial_sabotage_result = Sabotage.PENDING
				return retry
		Phase.DEPLOY:
			for army: GameState.Army in state.armies.values():
				if army.owner == state.player_force and army.order_type == 38 and army.target_building == WAN:
					return _advance_to(state, Phase.BESIEGE, WAN, [[0x2656], [0x25dd, LIU_BEI], [0x25de, ZHANG_FEI]])
			return Dialogue.repeat_help(state, XINYE, [0x25e0, XU_SHU], 0x25d9)
		Phase.BESIEGE:
			if wan.durability > 150:
				return Dialogue.prepare(state, WAN, [[0x25e3, XU_SHU], [0x25da]])
			var advice := 0x25e4 if wan.durability > 100 else (0x25e5 if wan.durability > 50 else 0x25e6)
			return Dialogue.prepare(state, WAN, [[advice, XU_SHU]])
	return {"error": OK, "events": []}


static func _advance_to(state: GameState, phase: Phase, location: int, lines: Array) -> Dictionary:
	var result := Dialogue.prepare(state, location, lines)
	if result["error"] == OK:
		state.tutorial_phase = phase
	return result
