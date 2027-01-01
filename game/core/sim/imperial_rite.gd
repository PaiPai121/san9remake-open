extends RefCounted
## The emperor's one-time ceremony at Mount Tai, resolved on exploration arrival.

const MessagePool = preload("res://core/data/message_pool.gd")
const Feedback = preload("res://core/rules/battle_feedback.gd")
const Journal = preload("res://core/sim/campaign_journal.gd")
const Reputation = preload("res://core/rules/reputation.gd")
const MessageVM = preload("res://scripts/original/message_vm.gd")
const MOUNT_TAI := 82
const ABILITIES := [&"leadership", &"strength", &"intelligence", &"politics"]
const ANNOUNCEMENT := "res://imported/messages/sound_27.wav"
const INCREASE := "res://imported/development/sound_5.wav"


static func eligible(state: GameState, party: GameState.Army) -> bool:
	if state.imperial_rite_completed or state.head_mode in [2, 9] or party.exploration_site != MOUNT_TAI:
		return false
	var realm: GameState.Force = state.forces[state.forces[party.owner].parent_force]
	var ruler: GameState.Person = state.persons[party.officers[0]]
	return (realm.id == state.player_force or (realm.relation_flags & 1) != 0) and realm.rank == 0 and realm.ruler == ruler.id and ruler.status == 0


static func celebrate(state: GameState, party: GameState.Army) -> Dictionary:
	var ruler: GameState.Person = state.persons[party.officers[0]]
	var realm: GameState.Force = state.forces[state.forces[party.owner].parent_force]
	var name := Feedback._officer_name(ruler)
	var atoms := {0x1fc7: Feedback._name("name_inline_prefix", state.force_name_bytes(realm.id)),
		0x1fc9: Feedback._name("name_inline_prefix", name),
		0xd5: str(state.year).to_ascii_buffer(), 0xd7: str(state.month).to_ascii_buffer()}
	var messages: Array[Dictionary] = [
		_report(7527, {}, ANNOUNCEMENT), {"type": "movie", "id": 11},
		_report(9358, atoms, ANNOUNCEMENT), _report(9324, atoms, INCREASE)]
	var serving := 0
	for officer: GameState.Person in state.persons.values():
		if officer.status not in [1, 2, 3]:
			continue
		var posting: GameState.Force = state.forces.get(state.person_force(officer.id))
		if posting != null and posting.parent_force == realm.id:
			officer.force_affinity[realm.id] = mini(255, officer.force_affinity[realm.id] + 10)
			serving += 1
	if serving > 0:
		messages.append(_report(9325, atoms, INCREASE))
	var error := MessagePool.ensure_loaded()
	if error != OK:
		return {"error": error}
	var vm := MessageVM.new()
	for index in ABILITIES.size():
		var ability: StringName = ABILITIES[index]
		var base := int(ruler.get(ability))
		var growth := clampi(state.ability_growth_limit() - base, 0, 5)
		if growth == 0:
			continue
		ruler.set(ability, base + growth)
		var effective := "effective_" + String(ability)
		ruler.set(effective, int(ruler.get(effective)) + growth)
		var numbers: Array[int] = [index, base + growth, growth]
		var rendered := vm.prepare_with_entities(MessagePool.source, 9417,
			func(family: int, slot: int, field: int) -> Variant:
				return Feedback._person_name(name) if family == 0 and slot == 0 and field == 0xda else null,
			Callable(), state.rng.state, state.story_mode, numbers)
		if not rendered["resolved"]:
			return {"error": ERR_INVALID_DATA, "reason": rendered["error"]}
		messages.append({"type": "dialog", "text": rendered["display_bytes"], "sound_path": INCREASE})
	state.imperial_rite_completed = true
	realm.base_reputation = mini(1000, realm.base_reputation + 50)
	realm.reputation = Reputation.calculate(state, realm.id)
	Journal.imperial_rite(state, realm, ruler)
	return {"error": OK, "event": {"type": "imperial_rite", "force": realm.id,
		"square": CampaignLoader.exploration_site(state, MOUNT_TAI).cell, "messages": messages}}


static func _report(id: int, atoms: Dictionary, sound: String) -> Dictionary:
	return {"type": "dialog", "text": Feedback._render_bytes(Feedback._colored_source_text(id), atoms, []), "sound_path": sound}
