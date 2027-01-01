extends RefCounted
## Order military actions for the execution phase; this does not execute them.

const Definitions = preload("res://core/data/army_definitions.gd")


static func select(state: GameState, terrain: RefCounted) -> Dictionary:
	var definitions := Definitions.new(state.scenario_id, state)
	var priorities: Array[Vector2i] = []
	for group: Dictionary in [state.cities, state.facilities, state.armies]:
		for military: RefCounted in group.values():
			if military.military_status == 0:
				continue
			var order: int = 52 if military.military_status in [4, 7] else military.order_type
			if order < 38 or order > 52:
				continue
			if military is GameState.Facility:
				return {"error": ERR_UNAVAILABLE, "reason": "Facility formation is not yet represented"}
			var cell: Vector2i = military.position / 5 if military is GameState.Army else military.cell
			var square: int = cell.y * terrain.width + cell.x
			if not terrain.contains(square):
				return {"error": ERR_UNAVAILABLE, "reason": "Military is outside the campaign region"}
			var metric: Dictionary = definitions.execution_metric(military.formation, military.ship if military is GameState.Army else -1,
				military.military_status, order, terrain.terrain_groups[square] == 4)
			if metric["error"] != OK:
				return metric
			# Sort higher priority first, then lower military slot. Explicit
			# tie-breaking preserves the original order even after a reload.
			var priority := (maxi(0, 255 - int(metric["value"])) << 8) + order
			priorities.append(Vector2i(-priority, military.id))
	priorities.sort()
	var sequence: Array[int] = []
	for entry: Vector2i in priorities:
		sequence.append(entry.y)
	return {"error": OK, "sequence": sequence}
