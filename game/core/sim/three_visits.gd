extends RefCounted
## Xu Shu's recommendation and Liu Bei's two searches at Longzhong.

const Battle = preload("res://core/sim/historical_battle.gd")
const Feedback = preload("res://core/rules/battle_feedback.gd")
const Journal = preload("res://core/sim/campaign_journal.gd")
const Definitions = preload("res://core/data/army_definitions.gd")
const Reputation = preload("res://core/rules/reputation.gd")
const Stage = GameState.ThreeVisitsStage
const LIU_BEI := 36
const ZHUGE_LIANG := 45
const XU_SHU := 39
const COMPANIONS := [2, 1]
const LONGZHONG := 138


static func recommend(state: GameState) -> Dictionary:
	if not _historical(state) or state.three_visits_stage != Stage.UNSTARTED:
		return {}
	var realm: GameState.Force = state.forces.get(state.player_force)
	var site := CampaignLoader.exploration_site(state, LONGZHONG)
	if realm == null or state.persons[realm.ruler].character_key != LIU_BEI or site == null or Battle.realm(state, site.owner) != realm:
		return {}
	var people := _participants(state)
	var recruit: GameState.Person = people.get(ZHUGE_LIANG)
	var adviser: GameState.Person = people.get(XU_SHU)
	if recruit == null or recruit.status != 6 or not _is_serving(state, adviser, realm) or adviser.force_affinity[realm.id] <= 95 or not _has_companions(state, people, realm):
		return {}
	recruit.status = 9
	state.three_visits_stage = Stage.RECOMMENDED
	state.three_visits_started = _day(state)
	Journal.historical_narration(state, realm, 11409)
	return _event(state, realm.id, [{"type": "officer_dialogue", "speaker": adviser.id, "force": realm.id, "text": Battle.dialog(9352)["text"]}])


static func visit(state: GameState, party: GameState.Army) -> Dictionary:
	if not _historical(state) or party.exploration_site != LONGZHONG or state.three_visits_stage not in [Stage.RECOMMENDED, Stage.VISITED]:
		return {}
	var ruler: GameState.Person = state.persons[party.officers[0]]
	if ruler.status != 0 or ruler.character_key != LIU_BEI:
		return {}
	var realm := Battle.realm(state, party.owner)
	var people := _participants(state)
	var recruit: GameState.Person = people.get(ZHUGE_LIANG)
	if recruit == null or recruit.status != 9 or not _has_companions(state, people, realm):
		return {}
	if state.three_visits_stage == Stage.RECOMMENDED:
		state.three_visits_stage = Stage.VISITED
		Journal.historical_narration(state, realm, 11410)
		return _event(state, realm.id, [Battle.dialog(7522), {"type": "movie", "id": 6}])
	state.three_visits_stage = Stage.CLOSED
	state.three_visits_started = -1
	recruit.status = 3
	recruit.location = party.id
	recruit.service_year_offset = maxi(state.year - 130, 0)
	recruit.home_site = -1
	recruit.force_affinity[realm.id] = 150
	Definitions.new(state.scenario_id).remove_rank(recruit)
	party.officers.append(recruit.id)
	realm.base_reputation = mini(1000, realm.base_reputation + 10)
	realm.reputation = Reputation.calculate(state, realm.id)
	Journal.historical_narration(state, realm, 11411)
	var name := Feedback._name("name_inline_prefix", state.force_name_bytes(realm.id))
	return _event(state, realm.id, [Battle.dialog(7523), {"type": "movie", "id": 7},
		Battle.dialog(9353, "res://imported/messages/sound_2.wav"), Battle.dialog(9324, "res://imported/development/sound_5.wav", {0x1fc7: name})])


static func expire(state: GameState) -> Dictionary:
	if not _historical(state) or state.three_visits_stage not in [Stage.RECOMMENDED, Stage.VISITED]:
		return {}
	if state.three_visits_started >= 0 and _day(state) - state.three_visits_started < 360:
		return {}
	var people := _participants(state)
	var recruit: GameState.Person = people.get(ZHUGE_LIANG)
	if recruit == null or recruit.status != 9:
		return {}
	recruit.status = 6
	state.three_visits_stage = Stage.CLOSED
	state.three_visits_started = -1
	var messages: Array[Dictionary] = []
	var ruler: GameState.Person = people.get(LIU_BEI)
	if ruler != null and ruler.status == 0 and state.person_force(ruler.id) == state.player_force:
		messages.append({"type": "officer_dialogue", "speaker": ruler.id, "force": state.player_force, "text": Battle.dialog(9354)["text"]})
	messages.append(Battle.dialog(9355, "res://imported/messages/sound_2.wav"))
	return _event(state, state.player_force, messages)


static func _historical(state: GameState) -> bool:
	return state.story_mode == GameState.StoryMode.HISTORICAL and state.head_mode not in [2, 9]


static func _participants(state: GameState) -> Dictionary:
	var result := {}
	for officer: GameState.Person in state.persons.values():
		if officer.character_key in [LIU_BEI, ZHUGE_LIANG, XU_SHU, COMPANIONS[0], COMPANIONS[1]]:
			result[officer.character_key] = officer
	return result


static func _is_serving(state: GameState, officer: GameState.Person, realm: GameState.Force) -> bool:
	return officer != null and officer.status in [0, 1, 2, 3] and Battle.realm(state, state.person_force(officer.id)) == realm


static func _has_companions(state: GameState, people: Dictionary, realm: GameState.Force) -> bool:
	return COMPANIONS.all(func(biography: int) -> bool: return _is_serving(state, people.get(biography), realm))


static func _day(state: GameState) -> int:
	return state.year * 360 + (state.month - 1) * 30 + state.day - 1


static func _event(state: GameState, force: int, messages: Array[Dictionary]) -> Dictionary:
	return {"type": "three_visits", "force": force, "square": CampaignLoader.exploration_site(state, LONGZHONG).cell, "messages": messages}
