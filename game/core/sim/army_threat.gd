extends RefCounted
## Physical awareness for an independent army. Diplomacy, candidate
## ordering, retargeting and player notifications are separate operations.

const Definitions = preload("res://core/data/army_definitions.gd")
const Geometry = preload("res://core/sim/army_geometry.gd")


class Facing:
	var center: Vector2i
	var heading: int
	var sector: int
	var radius: int
	var limit_squared := -1

	func prepare(definitions: Definitions, terrain: RefCounted, source: GameState.Army) -> Error:
		var cell := source.position / 5
		var square: int = cell.y * terrain.width + cell.x
		if not terrain.contains(square):
			return ERR_UNAVAILABLE
		var order := 52 if source.military_status in [4, 7] else source.order_type
		var effective := definitions.effective_formation(source.formation, source.ship, source.military_status, order, terrain.terrain_groups[square] == 4)
		if effective["error"] != OK:
			return effective["error"]
		var formation: int = effective["formation"]
		if formation == -1 or formation == 27:
			return OK
		center = Geometry.subcell_rect(source, terrain).get_center()
		heading = source.heading
		sector = definitions.formation_parameter(formation, "sector")
		radius = definitions.formation_parameter(formation, "range") * 5 + Geometry.troop_side(source.soldiers)
		# Integer squared distance below (radius + 0.5)^2 preserves nearest-unit rounding.
		limit_squared = radius * (radius + 1)
		return OK

	func contains(point: Vector2i) -> bool:
		return center.distance_squared_to(point) <= limit_squared and Geometry.facing_sector_contains(center, point, heading, sector)


static func _eligible(target: RefCounted) -> bool:
	if target.military_status == 0:
		return false
	if (target.military_flags & 1) != 0 or target.military_status in [4, 7]:
		return true
	return target.order_type >= 38 and target.order_type <= 52


static func in_facing_range(state: GameState, terrain: RefCounted, source_id: int, target_id: int) -> Dictionary:
	var target := _military(state, target_id)
	if not state.armies.has(source_id) or target == null:
		return {"error": ERR_INVALID_PARAMETER}
	if not _eligible(target):
		return {"error": OK, "value": false}
	var facing := Facing.new()
	var error := facing.prepare(Definitions.new(state.scenario_id, state), terrain, state.armies[source_id])
	if error != OK:
		return {"error": error}
	if facing.limit_squared < 0:
		return {"error": OK, "value": false}
	var point := _target_center(terrain, target, target_id)
	if point.x < 0:
		return {"error": ERR_UNAVAILABLE, "reason": "Garrison awareness position is not represented"}
	return {"error": OK, "value": facing.contains(point)}


static func _target_center(terrain: RefCounted, target: RefCounted, id: int) -> Vector2i:
	if (target.military_flags & 1) != 0:
		if not terrain.garrison_rects.has(id):
			return Vector2i(-1, -1)
		var rectangle: Rect2i = terrain.garrison_rects[id]
		return rectangle.get_center()
	if not target is GameState.Army:
		return Vector2i(-1, -1)
	return Geometry.subcell_rect(target, terrain).get_center()


# Positions and field eligibility stay fixed during the daily threat pass.
# Relationships and current orders must still be read for each decision.
class Targets:
	const SIDE := 32
	var centers: Dictionary[int, Vector2i] = {}
	var buckets: Dictionary[Vector2i, Array] = {}
	var definitions: Definitions
	var missing_position := false

	func index_centers() -> void:
		for id: int in centers:
			var point := centers[id]
			if point.x < 0:
				missing_position = true
				return
			var cell := point / SIDE
			if not buckets.has(cell):
				buckets[cell] = []
			buckets[cell].append(id)

	func nearby(facing: Facing, physical: Array[int]) -> void:
		var extent := Vector2i.ONE * facing.radius
		var first := (facing.center - extent) / SIDE
		var last := (facing.center + extent) / SIDE
		for y in range(first.y, last.y + 1):
			for x in range(first.x, last.x + 1):
				var cell := Vector2i(x, y)
				if buckets.has(cell):
					for id: int in buckets[cell]:
						if facing.contains(centers[id]):
							physical.append(id)
		# Decisions and notifications follow military slot order, not map order.
		physical.sort()


static func collect_targets(state: GameState, terrain: RefCounted, shared := true) -> Targets:
	var targets := Targets.new()
	targets.definitions = Definitions.new(state.scenario_id, state)
	for city: GameState.City in state.cities.values():
		if (city.military_flags & 10) == 8 and _eligible(city):
			targets.centers[city.id] = _target_center(terrain, city, city.id)
	for facility: GameState.Facility in state.facilities.values():
		if (facility.military_flags & 10) == 8 and _eligible(facility):
			targets.centers[facility.location_id] = _target_center(terrain, facility, facility.location_id)
	var interior := Geometry.unclipped_centers(terrain)
	for army: GameState.Army in state.armies.values():
		if (army.military_flags & 10) != 8 or not _eligible(army):
			continue
		var point := army.position
		if (army.military_flags & 1) != 0 or not interior.has_point(point):
			point = _target_center(terrain, army, army.id)
		targets.centers[army.id] = point
	if shared and state.armies.size() > 1:
		targets.index_centers()
	return targets


static func physical_candidates(state: GameState, terrain: RefCounted, source_id: int, targets: Targets = null) -> Dictionary:
	if not state.armies.has(source_id):
		return {"error": ERR_INVALID_PARAMETER}
	if targets == null:
		targets = collect_targets(state, terrain, false)
	var physical: Array[int] = []
	if not targets.centers.is_empty():
		var facing := Facing.new()
		var error := facing.prepare(targets.definitions, terrain, state.armies[source_id])
		if error != OK:
			return {"error": error}
		if facing.limit_squared >= 0:
			if targets.missing_position:
				return {"error": ERR_UNAVAILABLE, "reason": "Garrison awareness position is not represented"}
			if not targets.buckets.is_empty():
				targets.nearby(facing, physical)
				return {"error": OK, "militaries": physical}
			for id: int in targets.centers:
				var point := targets.centers[id]
				if point.x < 0:
					return {"error": ERR_UNAVAILABLE, "reason": "Garrison awareness position is not represented"}
				if facing.contains(point):
					physical.append(id)
			physical.sort()
	return {"error": OK, "militaries": physical}


static func player_garrison(state: GameState, site: int) -> bool:
	var building := state.building(site)
	if building == null or building.military_status == 0 or not state.forces.has(building.owner):
		return false
	return building.owner == state.player_force or (state.forces[building.owner].relation_flags & 1) != 0


static func group_attack_realm(state: GameState, source: GameState.Army) -> int:
	if not state.companion_ai_group_attack or source.order_type != 38 or source.target_army >= 0 or source.military_status in [4, 7]:
		return -1
	if not player_garrison(state, source.target_building):
		return -1
	return _root(state, state.building(source.target_building))


static func candidates(state: GameState, terrain: RefCounted, source_id: int, targets: Targets = null) -> Dictionary:
	var seen := physical_candidates(state, terrain, source_id, targets)
	if seen["error"] != OK:
		return seen
	var source: GameState.Army = state.armies[source_id]
	var root := _root(state, source)
	if root < 0:
		return {"error": ERR_UNAVAILABLE, "reason": "Source force relationship is outside the campaign"}
	var subject_id := source.source_city if source.military_status in [4, 7] else source.target_building
	if source.military_status not in [4, 7] and source.target_army >= 0:
		subject_id = source.target_army
	var subject := _military(state, subject_id)
	var target: RefCounted = null if source.military_status in [4, 7] else _military(state, source.combat_target)
	var foreign: Array[int] = []
	var qualified: Array[int] = []
	var defending_realm := group_attack_realm(state, source)
	for id: int in seen["militaries"]:
		var other := _military(state, id)
		var other_root := _root(state, other)
		if other_root == root:
			continue
		foreign.append(id)
		if id >= 250 and defending_realm >= 0 and other_root != defending_realm:
			continue
		if (other.military_flags & 1) != 0:
			continue
		if (subject != null and subject.military_status != 0 and other_root == _root(state, subject)) or (target != null and target.military_status != 0 and other_root == _root(state, target)):
			qualified.append(id)
			continue
		if other_root < 0:
			continue
		var relationship := enemy(state, source.owner, other.owner)
		if relationship["error"] != OK:
			return relationship
		if relationship["value"]:
			qualified.append(id)
	return {"error": OK, "physical": seen["militaries"], "foreign": foreign, "qualified": qualified}


static func enemy(state: GameState, source_owner: int, target_owner: int) -> Dictionary:
	if not state.forces.has(source_owner) or not state.forces.has(target_owner):
		return {"error": OK, "value": false}
	var source_root: int = state.forces[source_owner].parent_force
	var target_root: int = state.forces[target_owner].parent_force
	if not state.forces.has(source_root) or not state.forces.has(target_root):
		return {"error": ERR_UNAVAILABLE, "reason": "Force relationship is outside the campaign"}
	var source_force: GameState.Force = state.forces[source_root]
	var target_force: GameState.Force = state.forces[target_root]
	if not state.forces.has(source_force.parent_force) or not state.forces.has(target_force.parent_force):
		return {"error": ERR_UNAVAILABLE, "reason": "Force relationship is outside the campaign"}
	var a: GameState.Force = state.forces[target_force.parent_force]
	var b: GameState.Force = state.forces[source_force.parent_force]
	if a.ruler == b.ruler or ((a.relation_flags & 0x30) != 0 and (b.relation_flags & 0x30) != 0):
		return {"error": OK, "value": false}
	if a.relation_link == source_force.id or source_force.relation_link == a.id:
		return {"error": OK, "value": false}
	return {"error": OK, "value": a.relations[b.id] < 40}


static func _military(state: GameState, id: int) -> RefCounted:
	if id >= 0 and id < 50:
		return state.cities.get(id)
	if id >= 50 and id < 250:
		return state.facilities.get(id - 50)
	return state.armies.get(id)


static func _root(state: GameState, military: RefCounted) -> int:
	if military == null or military.military_status == 0 or not state.forces.has(military.owner):
		return -1
	return state.forces[military.owner].parent_force
