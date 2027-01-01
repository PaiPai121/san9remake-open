extends RefCounted
## Plans a subcell movement without changing the campaign. The caller must
## resolve attack range and collisions before applying a prepared step.

const Paths = preload("res://core/sim/campaign_path.gd")
const Geometry = preload("res://core/sim/army_geometry.gd")
const Threat = preload("res://core/sim/army_threat.gd")
const Costs = preload("res://core/sim/path_costs.gd")
const Definitions = preload("res://core/data/army_definitions.gd")
const Orders = preload("res://core/commands/army_order.gd")
const Transport = preload("res://core/commands/troop_transport.gd")
const Construction = preload("res://core/commands/construction.gd")

var costs := PackedByteArray()
var totals := PackedInt32Array()
var width: int
var search_bounds: Rect2i


func advance(state: GameState, terrain: RefCounted, army_id: int, approach_garrison := false,
		march: Costs.March = null) -> Dictionary:
	var result := prepare(state, terrain, army_id, approach_garrison, march)
	if result["error"] != OK:
		return result
	var army: GameState.Army = state.armies[army_id]
	if int(result["collision"]) >= 0 and result["collision_building"]:
		var target_id: int = int(result["collision"])
		var target := state.building(target_id)
		result["waypoint"] = -1
		if army.order_type != 52 and army.military_status in [1, 8] and army.combat_target == -1 and can_attack_building(state, army, target):
			army.combat_target = target_id
			army.military_flags |= 0x1000000
	var previous := army.position
	var position: Vector2i = result["position"]
	if position != previous:
		army.heading = Geometry.heading_between(previous, position)
	army.position = position
	var cell := position / 5
	var at_waypoint: bool = army.waypoint == cell.y * terrain.width + cell.x
	if position != previous or at_waypoint or result.get("collision_building", false):
		army.waypoint = int(result["waypoint"])
	state.rng.state = int(result["rng_state"])
	return {"error": OK, "from": previous, "to": position, "combat_target": army.combat_target,
		"collision": int(result["collision"]), "collision_building": result.get("collision_building", false)}


static func can_attack_building(state: GameState, army: GameState.Army, site: RefCounted) -> bool:
	if site == null or site.military_status == 0 or site.under_construction:
		return false
	var force: GameState.Force = state.forces[army.owner]
	return Costs.is_unoccupied_garrison(site) or Costs.location_blocks(state, state.forces[force.parent_force], site)["value"]


func prepare(state: GameState, terrain: RefCounted, army_id: int, approach_garrison := false,
		march: Costs.March = null) -> Dictionary:
	if not state.armies.has(army_id):
		return {"error": ERR_INVALID_PARAMETER}
	var army: GameState.Army = state.armies[army_id]
	var stationary := {"error": OK, "position": army.position, "waypoint": army.waypoint,
		"rng_state": state.rng.state, "collision": -1}
	if army.military_status in [5, 6] or army.movement_delay > 0:
		return stationary
	var approaching_garrison := approach_garrison and state.building(army.combat_target) != null
	if army.combat_target != -1 and not approaching_garrison and army.military_status not in [4, 7]:
		return {"error": ERR_UNAVAILABLE, "reason": "Acquired combat target requires attack resolution"}
	var target_id := army.combat_target if approaching_garrison else army.target_building
	if army.military_status in [4, 7]:
		target_id = army.source_city
	var building_project := Construction.is_order(army.order_type) and army.military_status not in [4, 7]
	if army.order_type not in [38, 39, Transport.ORDER, 52] and army.military_status not in [4, 7] and not building_project:
		return {"error": ERR_UNAVAILABLE}
	var field_target: GameState.Army = state.armies.get(army.target_army) if army.military_status not in [4, 7] else null
	var target_cell: Vector2i
	if approaching_garrison:
		target_cell = state.building(target_id).cell
	elif field_target != null:
		target_cell = field_target.position / 5
	elif building_project:
		target_cell = army.construction_cell
	else:
		var destination := state.building(target_id)
		if destination == null:
			return {"error": ERR_UNAVAILABLE}
		if army.order_type == 39 and army.military_status not in [4, 7] and not Orders.can_advance_to(state, army.owner, destination):
			return {"error": ERR_UNAVAILABLE, "reason": "Advance destination requires a friendly reception city"}
		target_cell = destination.cell
	var destination_square: int = target_cell.y * terrain.width + target_cell.x
	if army.route_waypoint >= 0 and army.combat_target == -1 and army.military_status not in [4, 7] and army.order_type != 52:
		destination_square = army.route_waypoint
	if army.waypoint >= 0 and field_target == null:
		destination_square = army.waypoint
	if march == null:
		march = Costs.March.new(state)
	var path: Dictionary = Paths.new(terrain).army_to_square(state, army_id, destination_square, -1, march)
	if path["error"] != OK:
		return path
	if not path["reached"]:
		return stationary
	var coarse: PackedInt32Array = path["cells"]
	var waypoint := army.waypoint if field_target == null else -1
	if coarse.size() < 6:
		waypoint = -1
	elif waypoint == -1 and coarse.size() > 25 and field_target == null:
		waypoint = coarse[25]
	var source := Geometry.subcell_rect(army, terrain)
	var source_square: int = (army.position.y / 5) * terrain.width + army.position.x / 5
	var effective_order := 52 if army.military_status in [4, 7] else army.order_type
	var metric: Dictionary = Definitions.new(state.scenario_id, state).execution_metric(army.formation, army.ship, army.military_status, effective_order, terrain.terrain_groups[source_square] == 4)
	if metric["error"] != OK:
		return metric
	var speed: int = metric["value"]
	var count := mini(coarse.size(), maxi((source.size.x + speed + 4) / 5, 3))
	var target_square: int = coarse[count - 1]
	var target := _square_rect(state, terrain, target_square)
	var bounds := target
	for i in range(count - 1):
		var cell: int = coarse[i]
		bounds = bounds.merge(Rect2i(Vector2i(cell % terrain.width, cell / terrain.width) * 5, Vector2i(5, 5)))
	bounds = bounds.grow((source.size.x + 1) / 2 + 2).intersection(Rect2i(Vector2i.ZERO, Vector2i(terrain.width, terrain.height) * 5))
	search_bounds = bounds
	width = bounds.size.x
	var count_nodes := bounds.size.x * bounds.size.y
	costs.resize(count_nodes)
	totals.resize(count_nodes)
	costs.fill(5)
	totals.fill(60001)
	var obstacles: Array[Dictionary] = []
	var seen := {}
	var owner: GameState.Force = state.forces[army.owner]
	if not state.forces.has(owner.parent_force):
		return {"error": ERR_UNAVAILABLE}
	var root: GameState.Force = state.forces[owner.parent_force]
	# A terrain cell covers 5x5 subcells. Visit cells in first-contact order
	# and clip the blocked spans on all four sides of the search window.
	var first := bounds.position / 5
	var last := (bounds.end - Vector2i.ONE) / 5
	for y in range(first.y, last.y + 1):
		for x in range(first.x, last.x + 1):
			var square: int = y * terrain.width + x
			if not terrain.contains(square) or terrain.blocked[square] != 0:
				var span := Rect2i(x * 5, y * 5, 5, 5).intersection(bounds)
				for row in range(span.position.y, span.end.y):
					var start_index := _index(Vector2i(span.position.x, row), bounds)
					for node in range(start_index, start_index + span.size.x):
						costs[node] = 255
						totals[node] = 60002
				continue
			var site: RefCounted = terrain.occupying_region_building(state, square)
			if site == null or seen.has(site):
				continue
			seen[site] = true
			var blocked: Dictionary = Costs.location_blocks(state, root, site)
			if blocked["error"] != OK:
				return blocked
			if blocked["value"]:
				var location: int = terrain.region_location(square)
				obstacles.append({"id": location, "building": true, "rect": terrain.building_rect(state, location)})
	for building: RefCounted in march.embedded:
		var index: int = building.id if building is GameState.City else 50 + building.id
		if not terrain.garrison_rects.has(index):
			return {"error": ERR_UNAVAILABLE, "reason": "Embedded military obstacle position"}
		var rectangle: Rect2i = terrain.garrison_rects[index]
		if rectangle.size.x > 0 and rectangle.size.y > 0 and rectangle.intersects(bounds):
			return {"error": ERR_UNAVAILABLE, "reason": "Embedded military obstacle"}
	# Land and ship footprints span at most ten subcells. At a map edge
	# clamping can put all nine other subcells on one side of the center.
	var possible_centers := bounds.grow(Geometry.MAX_FOOTPRINT_SIDE - 1)
	for other: GameState.Army in state.armies.values():
		if other.id == army.id or other.military_status == 0 or (other.military_flags & 8) == 0:
			continue
		if not possible_centers.has_point(other.position):
			continue
		var rect := Geometry.subcell_rect(other, terrain)
		if rect.size.x > 0 and rect.size.y > 0 and rect.intersects(bounds):
			obstacles.append({"id": other.id, "building": false, "rect": rect})
	var colliding: Array[Dictionary] = []
	var defending_realm := Threat.group_attack_realm(state, army)
	for obstacle: Dictionary in obstacles:
		var rect: Rect2i = obstacle["rect"]
		if not rect.intersects(bounds):
			continue
		var other_owner := -1
		var special := false
		if obstacle["building"]:
			var location: int = obstacle["id"]
			var building: RefCounted = state.cities.get(location) if location < 50 else state.facilities.get(location - 50)
			other_owner = building.owner
			var category: int = Costs.BUILDING_CLASSES[building.building_type]
			special = category >= 7 and category <= 10
		else:
			other_owner = state.armies[obstacle["id"]].owner
		var other_root := -1
		if state.forces.has(other_owner):
			other_root = state.forces[other_owner].parent_force
		var engage_nearby := (army.military_flags & 0x1000) != 0 and (defending_realm < 0 or other_root == defending_realm)
		var collision: bool = special or (other_root != root.id and (obstacle["building"] or obstacle["id"] == army.target_army or engage_nearby))
		if collision:
			colliding.append(obstacle)
			_raise_cost(rect, speed + 75, 5, bounds)
		else:
			_raise_cost(rect.grow(source.size.x / 2 + 1), 25, 10, bounds)
	var start := _index(army.position, bounds)
	var end_point := Vector2i(target_square % terrain.width, target_square / terrain.width) * 5 + Vector2i(2, 2)
	var end := _index(end_point, bounds)
	_mark(start, source, bounds, terrain)
	_mark(end, target, bounds, terrain)
	Paths.fill_distances(start, end, width, costs, totals)
	var rng := RandomNumberGenerator.new()
	rng.state = state.rng.state
	var route := PackedInt32Array([start])
	var current := start
	while current != end:
		var neighbors := Paths.neighbors(current, width, costs)
		if neighbors.is_empty():
			break
		var chosen := neighbors[0]
		for i in range(1, neighbors.size()):
			var candidate := neighbors[i]
			if totals[candidate] < totals[chosen] or (totals[candidate] == totals[chosen] and rng.randi_range(0, 1) == 0):
				chosen = candidate
		if route.has(chosen):
			break
		route.append(chosen)
		current = chosen
	var extra := rng.randi_range(0, 1) if speed % 2 != 0 else 0
	var budget := (speed + extra) * 5
	if (army.military_flags & (4 | 0x400000)) != 0:
		budget = (budget + 1) / 2
	budget = ((budget + 9) / 10) * 10
	var output := source
	var collision_id := -1
	var collision_building := false
	for node: int in route:
		var point := bounds.position + Vector2i(node % width, node / width)
		var proposed := Rect2i(point - output.size / 2, output.size)
		var largest := -1
		for obstacle: Dictionary in colliding:
			var rect: Rect2i = obstacle["rect"]
			if proposed.intersects(rect) and rect.get_area() > largest:
				largest = rect.get_area()
				collision_id = int(obstacle["id"])
				collision_building = bool(obstacle["building"])
		if collision_id >= 0:
			break
		output = proposed
		budget -= 10
		if budget < 0:
			break
	return {"error": OK, "position": output.position + output.size / 2, "waypoint": waypoint,
		"rng_state": rng.state, "collision": collision_id, "collision_building": collision_building}


func _square_rect(state: GameState, terrain: RefCounted, square: int) -> Rect2i:
	if terrain.occupying_region_building(state, square) != null:
		return terrain.building_rect(state, terrain.region_location(square))
	return Rect2i(Vector2i(square % terrain.width, square / terrain.width) * 5, Vector2i(5, 5))


func _index(point: Vector2i, bounds: Rect2i) -> int:
	return (point.y - bounds.position.y) * width + point.x - bounds.position.x


func _mark(center: int, rectangle: Rect2i, bounds: Rect2i, terrain: RefCounted) -> void:
	if costs[center] == 255:
		costs[center] = 1
	var clipped := rectangle.intersection(bounds)
	for y in range(clipped.position.y, clipped.end.y):
		for x in range(clipped.position.x, clipped.end.x):
			var node := _index(Vector2i(x, y), bounds)
			var square: int = (y / 5) * terrain.width + x / 5
			if terrain.contains(square) and costs[node] == 255:
				costs[node] = 251


func _raise_cost(rectangle: Rect2i, value: int, increment: int, bounds: Rect2i) -> void:
	var left := rectangle.position.x
	var right := rectangle.end.x
	var top := rectangle.position.y
	var bottom := rectangle.end.y
	while left < right and top < bottom:
		for x in range(left, right):
			_raise_point(Vector2i(x, top), value, bounds)
			_raise_point(Vector2i(x, bottom), value, bounds)
		top += 1
		bottom -= 1
		for y in range(top, bottom):
			_raise_point(Vector2i(left, y), value, bounds)
			_raise_point(Vector2i(right, y), value, bounds)
		left += 1
		right -= 1
		value = mini(value + increment, 250)


func _raise_point(point: Vector2i, value: int, bounds: Rect2i) -> void:
	if bounds.has_point(point):
		var node := _index(point, bounds)
		if costs[node] != 255:
			costs[node] = maxi(costs[node], value)
