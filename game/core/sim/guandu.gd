extends RefCounted
## The battle of Guandu is resolved immediately before Xu You joins the envoy.

const Feedback = preload("res://core/rules/battle_feedback.gd")
const Journal = preload("res://core/sim/campaign_journal.gd")
const Battle = preload("res://core/sim/historical_battle.gd")
const Terrain = preload("res://core/data/campaign_terrain.gd")
const RECRUIT := 177
const CAO_CAO := 60
const YUAN_SHAO := 5
const GUANDU := 98
const PATRON_REGIONS := [69, GUANDU]
const ENEMY_REGIONS := [69, GUANDU, 9, 65, 80]


static func prepare(state: GameState, actor: GameState.Person, target: GameState.Person, terrain: CampaignTerrain = null) -> Dictionary:
	if target.character_key != RECRUIT or state.guandu_completed or state.head_mode in [2, 9] or state.story_mode != GameState.StoryMode.HISTORICAL or target.status not in [1, 2, 3, 4]:
		return {}
	var realm := Battle.realm(state, state.person_force(actor.id))
	var rival := Battle.realm(state, state.person_force(target.id))
	if realm == null or rival == null or realm.id == rival.id or rival.ruler == target.id or rival.food == 0:
		return {}
	if (realm.id != state.player_force and (realm.relation_flags & 1) == 0) or realm.relations[rival.id] >= 20 or target.force_affinity[rival.id] >= 90:
		return {}
	if (realm.relation_flags & 0x30) != 0 and (rival.relation_flags & 0x30) != 0:
		return {}
	var guandu := state.building(GUANDU)
	if not Battle.is_garrison(guandu) or Battle.realm(state, guandu.owner) != realm:
		return {}
	var patron: GameState.Person
	var opponent: GameState.Person
	for person: GameState.Person in state.persons.values():
		if person.character_key == CAO_CAO and person.status in [0, 1, 2, 3]:
			patron = person
		elif person.character_key == YUAN_SHAO and person.status in [0, 1, 2, 3, 4]:
			opponent = person
	if patron == null or opponent == null or Battle.realm(state, state.person_force(patron.id)) != realm or Battle.realm(state, state.person_force(opponent.id)) != rival:
		return {}
	var target_site := state.building(target.location)
	var target_unit: GameState.Army = state.armies.get(target.location)
	if (target_site != null and target_site.commander == target.id) or (target_unit != null and (target_unit.military_flags & 2) == 0 and target_unit.officers[0] == target.id):
		return {}
	if terrain == null:
		terrain = Terrain.for_campaign(state.campaign_id)
	var patron_region := patron.location
	if patron_region >= 250:
		var army: GameState.Army = state.armies[patron_region]
		patron_region = terrain.region_location(Battle.square(army, terrain)) if Battle.is_field_unit(army) else -1
	elif not Battle.is_garrison(state.building(patron_region)):
		return {}
	if patron_region not in PATRON_REGIONS:
		return {}
	var garrisons: Array[int] = []
	var armies: Array[int] = []
	var soldiers := 0
	for id: int in ENEMY_REGIONS:
		var site := state.building(id)
		if Battle.is_garrison(site) and Battle.realm(state, site.owner) == rival:
			garrisons.append(id)
			soldiers += site.soldiers
	for army: GameState.Army in state.armies.values():
		if Battle.is_field_unit(army) and Battle.realm(state, army.owner) == rival and terrain.region_location(Battle.square(army, terrain)) in ENEMY_REGIONS:
			armies.append(army.id)
			soldiers += army.soldiers
	return {} if soldiers < 30000 else {"realm": realm, "rival": rival, "garrisons": garrisons, "armies": armies}


static func resolve(state: GameState, terrain: CampaignTerrain, plan: Dictionary, target: GameState.Person, square: Vector2i) -> Dictionary:
	var realm: GameState.Force = plan["realm"]
	var rival: GameState.Force = plan["rival"]
	var error := Battle.lose_troops(state, terrain, plan["garrisons"], plan["armies"])
	if error != OK:
		return {"error": error}
	rival.food -= rival.food * 70 / 100
	var subordinates := Battle.reward_victory(state, realm, rival)
	state.guandu_completed = true
	Journal.historical_battle(state, realm, rival, 11420)
	var advice := Feedback._colored_source_text(9377).hex_encode().replace("028c3162", "1b5b3162").hex_decode()
	var messages: Array[Dictionary] = [Battle.dialog(7524),
		{"type": "officer_dialogue", "text": Feedback._render_bytes(advice, {}, []), "speaker": target.id, "force": rival.id},
		{"type": "movie", "id": 8},
		Battle.dialog(9378, "res://imported/messages/sound_2.wav", {0xd5: str(state.year).to_ascii_buffer(), 0xd7: str(state.month).to_ascii_buffer()}),
		Battle.dialog(9379, "res://imported/messages/sound_8.wav"), Battle.dialog(9380, "res://imported/messages/sound_8.wav")]
	for id in range(9381, 9384 if subordinates > 0 else 9383):
		messages.append(Battle.dialog(id, "res://imported/development/sound_5.wav"))
	return {"error": OK, "event": {"type": "guandu", "force": realm.id, "square": square, "messages": messages}}
