extends RefCounted
## Hua Tuo can heal the whole realm when met during a search of its territory.

const Health := preload("res://core/rules/officer_health.gd")
const Feedback := preload("res://core/rules/battle_feedback.gd")
const HEALER_BIOGRAPHY := 497
const CAO_CAO_BIOGRAPHY := 60


static func heal(state: GameState, party: GameState.Army) -> Dictionary:
	if state.companion_no_exploration_healing:
		return {}
	var force: GameState.Force = state.forces[party.owner]
	var realm: GameState.Force = state.forces[force.parent_force]
	var explorer: GameState.Person = state.persons[party.officers[0]]
	var site := CampaignLoader.exploration_site(state, party.exploration_site)
	var site_owner: GameState.Force = state.forces.get(site.owner)
	if state.head_mode in [2, 9] or site_owner == null or site_owner.parent_force != realm.id or explorer.character_key == CAO_CAO_BIOGRAPHY:
		return {}
	var physician: GameState.Person
	var patients: Array[GameState.Person] = []
	for officer: GameState.Person in state.persons.values():
		if officer.character_key == HEALER_BIOGRAPHY and officer.status != 8:
			physician = officer
		if officer.health > 0 and officer.status in [0, 1, 2, 3, 4]:
			var loyalty: GameState.Force = state.forces.get(state.person_force(officer.id))
			if loyalty != null and loyalty.parent_force == realm.id:
				patients.append(officer)
	if physician == null or patients.is_empty() or state.rng.randi_range(0, 99) >= explorer.effective_strength / 6:
		return {}
	var name := Feedback._person_name(Feedback._officer_name(explorer))
	var atoms := {0x01da: name, 0x02da: name, 0x3d9e: Feedback.place_name(state, site, 0x3d9e),
		0x1fc7: Feedback._name("name_inline_prefix", state.force_name_bytes(realm.id))}
	var messages: Array[Dictionary] = []
	for id in range(7873, 7878):
		var text := _line(state, id, atoms)
		if id in [7874, 7876]:
			messages.append({"type": "officer_dialogue", "text": text, "speaker": physician.id, "force": -1})
		else:
			messages.append({"type": "dialog", "text": text,
				"sound_path": "res://imported/development/sound_5.wav" if id == 7877 else ""})
	for patient: GameState.Person in patients:
		Health.set_health(patient, 0)
	return {"type": "exploration_healing", "force": realm.id, "square": site.cell, "messages": messages}


static func _line(state: GameState, id: int, atoms: Dictionary) -> PackedByteArray:
	var raw := Feedback._colored_source_text(id).hex_encode().replace("028c3162", "1b5b3162").hex_decode()
	var cursor := 0
	if id < 7877:
		cursor = 6
		for variant in state.rng.randi_range(0, raw[5] - 49):
			cursor = raw.find(5, cursor) + 3
	return Feedback._render_bytes(raw, atoms, [], cursor)
