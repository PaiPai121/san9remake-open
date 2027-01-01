extends RefCounted
## Red Cliffs is checked at the start of a command period.

const Battle = preload("res://core/sim/historical_battle.gd")
const Journal = preload("res://core/sim/campaign_journal.gd")
const Feedback = preload("res://core/rules/battle_feedback.gd")
const ZHOU_YU := 91
const LIU_BEI := 36
const XIANGYANG := 29
const LUKOU := 134
const BATTLE_REGIONS := [143, 32, LUKOU, 139, 142, 31, 149, 130]


static func settle(state: GameState, terrain: CampaignTerrain) -> Dictionary:
	if terrain == null or state.red_cliffs_completed or state.story_mode != GameState.StoryMode.HISTORICAL or state.head_mode in [2, 9]:
		return {"error": OK}
	var xiangyang: GameState.City = state.cities.get(XIANGYANG)
	if not Battle.is_garrison(xiangyang):
		return {"error": OK}
	var rival := Battle.realm(state, xiangyang.owner)
	if rival == null or state.persons[rival.ruler].character_key == LIU_BEI:
		return {"error": OK}
	var zhou: GameState.Person
	for officer: GameState.Person in state.persons.values():
		if officer.character_key == ZHOU_YU and officer.status in [0, 1, 2, 3, 4]:
			zhou = officer
			break
	if zhou == null:
		return {"error": OK}
	var realm := Battle.realm(state, state.person_force(zhou.id))
	if realm == null or realm == rival or (realm.id != state.player_force and (realm.relation_flags & 1) == 0) or realm.relations[rival.id] >= 20:
		return {"error": OK}
	var location := zhou.location
	if location >= 250:
		var attachment: GameState.Army = state.armies[location]
		location = terrain.region_location(Battle.square(attachment, terrain))
	if location != LUKOU:
		return {"error": OK}
	var garrisons: Array[int] = []
	var fleets: Array[int] = []
	var friendly_fleet := false
	var soldiers := 0
	for id: int in BATTLE_REGIONS:
		var site := state.building(id)
		if Battle.is_garrison(site) and Battle.realm(state, site.owner) == rival:
			garrisons.append(id)
			soldiers += site.soldiers
	for army: GameState.Army in state.armies.values():
		if not Battle.is_field_unit(army):
			continue
		var square := Battle.square(army, terrain)
		if terrain.terrain_groups[square] != 4 or terrain.region_location(square) not in BATTLE_REGIONS:
			continue
		var owner := Battle.realm(state, army.owner)
		if owner == realm:
			friendly_fleet = true
		elif owner == rival:
			fleets.append(army.id)
			soldiers += army.soldiers
	if not friendly_fleet or soldiers < 30000:
		return {"error": OK}
	var error := Battle.lose_troops(state, terrain, garrisons, fleets)
	if error != OK:
		return {"error": error}
	var subordinates := Battle.reward_victory(state, realm, rival)
	state.red_cliffs_completed = true
	Journal.historical_battle(state, realm, rival, 11422)
	var winner := Feedback._name("name_inline_prefix", state.force_name_bytes(realm.id))
	var loser := Feedback._name("name_inline_prefix", state.force_name_bytes(rival.id))
	var gain := "res://imported/development/sound_5.wav"
	var messages: Array[Dictionary] = [Battle.dialog(7525), {"type": "movie", "id": 9},
		Battle.dialog(9384, "res://imported/messages/sound_2.wav", {0x1fc7: winner, 0x20c7: loser,
			0xd5: str(state.year).to_ascii_buffer(), 0xd7: str(state.month).to_ascii_buffer()}),
		Battle.dialog(9385, "res://imported/messages/sound_8.wav", {0x1fc7: loser}),
		Battle.dialog(9387, gain, {0x1fc7: winner}), Battle.dialog(9388, gain, {0x1fc7: loser})]
	if subordinates > 0:
		messages.append(Battle.dialog(9389, gain, {0x1fc7: winner}))
	return {"error": OK, "buildings": garrisons, "event": {"type": "red_cliffs", "force": realm.id,
		"square": CampaignLoader.exploration_site(state, LUKOU).cell, "messages": messages}}
