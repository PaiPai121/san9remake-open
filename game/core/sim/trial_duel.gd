extends RefCounted
## A one-on-one duel initiated by a scripted trial encounter.

const Dialogue := preload("res://core/rules/duel_dialogue.gd")
const Round := preload("res://core/rules/duel_round.gd")
const Feedback := preload("res://core/rules/battle_feedback.gd")
const Geometry := preload("res://core/sim/army_geometry.gd")
const Naval := preload("res://core/rules/naval_tactics.gd")
const Lifecycle := preload("res://core/sim/officer_lifecycle.gd")


static func armies_in_contact(terrain: RefCounted, left: GameState.Army, right: GameState.Army) -> bool:
	return left != null and right != null and left.order_type in range(38, 53) and right.order_type in range(38, 53) \
		and left.military_status != 0 and right.military_status != 0 and (left.military_flags & 3) == 0 and (right.military_flags & 3) == 0 \
		and not Naval.on_water(terrain, left) and not Naval.on_water(terrain, right) \
		and Geometry.subcell_rect(left, terrain).grow(5).intersects(Geometry.subcell_rect(right, terrain))


static func prepare(state: GameState, square: Vector2i, officers: Vector2i, owners: Vector2i, greetings: Array, endings: Array) -> Dictionary:
	var left: GameState.Person = state.persons[officers.x]
	var right: GameState.Person = state.persons[officers.y]
	var duel := Round.fight([left], [right], state.rng.randi_range)
	var speech := Dialogue.new().prepare_scripted(state, owners, duel["bouts"], greetings, endings)
	if speech["error"] != OK:
		return speech
	duel["dialogue"] = speech["bouts"]
	var loser: int = duel["bouts"][0]["losing_side"]
	var battlefield: Vector2i = state.armies[right.location].position / 5
	return {"error": OK, "loser": loser, "stamina": duel["stamina"], "events": [
		Feedback.scripted_duel_notice(state, square, officers, owners), {"type": "duel_closeup", "square": battlefield, "duel": duel}]}


static func resolve_deaths(state: GameState, terrain: RefCounted, result: Dictionary,
		officers: Vector2i, owners: Vector2i, square: Vector2i, historical_death := -1) -> Error:
	var loser: int = result["loser"]
	var casualties: Array[int] = [officers[loser]]
	if historical_death >= 0 and historical_death != officers[loser]:
		casualties.append(historical_death)
	for id: int in casualties:
		var person: GameState.Person = state.persons[id]
		var military := person.location
		var death := Lifecycle.resolve_death(state, terrain, person)
		if death["error"] != OK:
			return death["error"]
		if id == officers[loser]:
			result["events"].append_array(Feedback.duel_death(person, owners[loser], square))
		result["events"].append_array(death["events"])
		if military >= 250 and not state.armies.has(military) and not death["events"].any(func(event: Dictionary) -> bool:
				return event["type"] == "actor_removal" and event["army"] == military):
			result["events"].append({"type": "actor_removal", "army": military})
	return OK
