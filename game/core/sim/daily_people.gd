class_name DailyPeople
extends RefCounted
## The original per-person day counter. Its downstream uses are still being
## restored, so it is kept distinct from health and command progress.

const Definitions = preload("res://core/data/army_definitions.gd")
const Proficiency = preload("res://core/rules/proficiency.gd")


static func decrement_timers(state: GameState) -> void:
	for person: GameState.Person in state.persons.values():
		if person.timer_days == 0 or person.status == -1:
			continue
		var location: RefCounted = state.armies.get(person.location) if person.location >= 250 else state.building(person.location)
		if location != null:
			person.timer_days = maxi(0, person.timer_days - 1)


static func award_military_proficiency(state: GameState, terrain: RefCounted) -> Dictionary:
	if state.companion_proficiency_daily_off:
		return {"error": OK}
	var definitions := Definitions.new(state.scenario_id)
	var awards := []
	for group: Dictionary in [state.cities, state.facilities, state.armies]:
		for military: RefCounted in group.values():
			if military.military_status == 0:
				continue
			var order: int = 52 if military.military_status in [4, 7] else military.order_type
			if order < 38 or order > 52:
				continue
			var flags: int = military.military_flags
			if (flags & 0x400000) == 0 and ((flags & 1) != 0 or (flags & 4) == 0):
				continue
			var point: Vector2i = military.position / 5 if military is GameState.Army else military.cell
			var square: int = point.y * terrain.width + point.x
			if not terrain.contains(square):
				return {"error": ERR_UNAVAILABLE, "reason": "Military is outside the campaign region"}
			var water: bool = terrain.terrain_groups[square] == 4
			var formation: Dictionary = definitions.effective_formation(military.formation, military.ship if military is GameState.Army else -1, military.military_status, order, water)
			if formation["error"] != OK:
				return formation
			if int(formation["formation"]) in [13, 14]:
				continue
			for id: int in military.officers:
				var person: GameState.Person = state.persons[id]
				var skill_group := 4 if (flags & 3) == 0 and water else -1
				if skill_group == -1 and person.default_tactic >= 0:
					if person.default_tactic >= definitions.tactic_groups.size():
						return {"error": ERR_UNAVAILABLE, "reason": "Unknown default tactic"}
					skill_group = int(definitions.tactic_groups[person.default_tactic])
				if skill_group >= 0 and skill_group < 9:
					awards.append([person, skill_group])
	for award: Array in awards:
		Proficiency.award(state, award[0], award[1], 1)
	return {"error": OK}
