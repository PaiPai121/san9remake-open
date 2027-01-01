extends RefCounted
## Permanent ability and tactic rewards reported by exploration encounters.

const MessagePool = preload("res://core/data/message_pool.gd")
const Community := preload("res://core/sim/community_exploration.gd")
const Feedback := preload("res://core/rules/battle_feedback.gd")
const Definitions := preload("res://core/data/army_definitions.gd")
const Tactics := preload("res://core/rules/tactic_availability.gd")
const Health := preload("res://core/rules/officer_health.gd")
enum Ability { LEADERSHIP, STRENGTH, INTELLIGENCE, POLITICS }
const ABILITIES := [&"leadership", &"strength", &"intelligence", &"politics"]


static func teach_first(state: GameState, officer: GameState.Person, pool: Array) -> Dictionary:
	for tactic: int in pool:
		if Tactics.learn(state, officer, tactic):
			var name := String(Definitions.new(state.scenario_id).tactic_names[tactic]).hex_decode()
			var learned := Feedback._render_bytes(Feedback._source_text(7232),
				{0x01da: Feedback._person_name(Feedback._officer_name(officer)), 0x4761: Feedback._trim(name)}, [])
			return {"type": "dialog", "text": learned, "sound_path": Community.ACCEPT_SOUND}
	return {}


static func increase_ability(state: GameState, officer: GameState.Person, index: int, amount: int) -> Dictionary:
	var ability: StringName = ABILITIES[index]
	var base: int = officer.get(ability)
	var gain := clampi(state.ability_growth_limit() - base, 0, amount)
	if gain == 0:
		return {"error": OK}
	var error := MessagePool.ensure_loaded()
	if error != OK:
		return {"error": error}
	var name := Feedback._person_name(Feedback._officer_name(officer))
	var report := San9MessageVM.new().prepare_with_entities(MessagePool.source, 7233,
		func(family: int, slot: int, field: int) -> Variant: return name if family == 0 and slot == 0 and field == 0xda else null,
		Callable(), state.rng.state, state.story_mode, [index, gain, base + gain])
	if not report["resolved"]:
		return {"error": ERR_INVALID_DATA, "reason": report["error"]}
	officer.set(ability, base + gain)
	var effective := "effective_" + String(ability)
	var scale := 10 - officer.health
	var effective_gain := maxi(1, (base + gain) * scale / 10) - maxi(1, base * scale / 10)
	officer.set(effective, int(officer.get(effective)) + effective_gain)
	return {"error": OK, "message": {"type": "dialog", "text": report["display_bytes"], "sound_path": Community.ACCEPT_SOUND}}


static func incur_serious_injury(state: GameState, party: GameState.Army, officer: GameState.Person) -> Dictionary:
	Health.set_health(officer, 7)
	return {"type": "dialog", "text": Community._line(state, party, 7174, 0, "adabb6cb".hex_decode()),
		"sound_path": Community.DECLINE_SOUND}
