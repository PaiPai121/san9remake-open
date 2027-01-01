extends RefCounted
## Prepare reciprocal combat-flag cleanup when an independent army leaves an
## engagement. Other attackers keep the target's combat flag alive.

const Geometry = preload("res://core/sim/army_geometry.gd")

static func prepare_clear(state: GameState, terrain: RefCounted, army_id: int) -> Dictionary:
	if not state.armies.has(army_id):
		return {"error": ERR_INVALID_PARAMETER}
	var army: GameState.Army = state.armies[army_id]
	var updates := {army_id: army.military_flags & ~4}
	var id := army.combat_target
	var target: RefCounted
	if id >= 0 and id < 50:
		target = state.cities.get(id)
	elif id >= 50 and id < 250:
		target = state.facilities.get(id - 50)
	elif id >= 250:
		target = state.armies.get(id)
	if target != null and target.military_status != 0:
		var remaining := false
		if (target.military_flags & 2) == 0:
			var target_rect: Rect2i = Geometry.subcell_rect(target, terrain) if target is GameState.Army else terrain.building_rect(state, id)
			for other: GameState.Army in state.armies.values():
				if other.id == army_id or other.id == id or (other.military_flags & 3) != 0:
					continue
				var order := 52 if other.military_status in [4, 7] else other.order_type
				if order < 38 or order > 52 or other.combat_target != id:
					continue
				var target_root: int = state.forces[target.owner].parent_force if state.forces.has(target.owner) else -1
				if state.forces[other.owner].parent_force == target_root:
					continue
				if Geometry.subcell_rect(other, terrain).grow(5).intersects(target_rect):
					remaining = true
					break
		if not remaining:
			updates[id] = target.military_flags & ~0x400000
	return {"error": OK, "flags": updates}


static func apply(state: GameState, plan: Dictionary) -> void:
	for id: int in plan["flags"]:
		var military: RefCounted = state.cities.get(id) if id < 50 else (state.facilities.get(id - 50) if id < 250 else state.armies.get(id))
		military.military_flags = int(plan["flags"][id])
