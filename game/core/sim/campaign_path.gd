extends RefCounted
## Finds a route inside the campaign boundary. Dynamic penalties are supplied
## by the caller from the current locations and armies, before line bias.

const UNREACHED := CampaignTerrain.ROUTE_UNREACHED
const BLOCKED := CampaignTerrain.ROUTE_BLOCKED
const Costs = preload("res://core/sim/path_costs.gd")
const ArmyGeometry = preload("res://core/sim/army_geometry.gd")
const GarrisonCoverage = preload("res://core/rules/garrison_coverage.gd")
var terrain: RefCounted
var costs := PackedByteArray()
var totals := PackedInt32Array()
var start: Vector2i
var target: Vector2i


func _init(campaign_terrain: RefCounted) -> void:
	terrain = campaign_terrain


func between_cities(state: GameState, source_id: int, destination_id: int) -> Dictionary:
	if not state.cities.has(source_id) or not state.cities.has(destination_id):
		return {"error": ERR_INVALID_PARAMETER}
	return between_buildings(state, source_id, destination_id)


func between_buildings(state: GameState, source_id: int, destination_id: int, waypoint := -1) -> Dictionary:
	var source := state.building(source_id)
	var destination := state.building(destination_id)
	if source == null or destination == null:
		return {"error": ERR_INVALID_PARAMETER}
	var penalties: Dictionary = Costs.for_force(state, terrain, source.owner)
	if penalties["error"] != OK:
		return penalties
	return _route(source.cell, destination.cell, _footprint(source.cell_rect), _footprint(destination.cell_rect),
		penalties["penalties"], waypoint)


## The sortie confirmation estimates travel from the source building to the
## target building, excluding endpoints and cells fully inside its footprint.
func city_travel_days(state: GameState, source_id: int, destination_id: int, land_speed: int, water_speed: int) -> Dictionary:
	if not state.cities.has(source_id) or not state.cities.has(destination_id):
		return {"error": ERR_INVALID_PARAMETER}
	return building_travel_days(state, source_id, destination_id, land_speed, water_speed)


func building_travel_days(state: GameState, source_id: int, destination_id: int, land_speed: int, water_speed: int,
		waypoint := -1) -> Dictionary:
	if land_speed <= 0 or water_speed <= 0:
		return {"error": ERR_INVALID_PARAMETER}
	var route := between_buildings(state, source_id, destination_id, waypoint)
	if route["error"] != OK:
		return route
	return _travel_days(route, state.building(destination_id).cell, terrain.building_rect(state, destination_id),
		land_speed, water_speed, waypoint)


func construction_route(state: GameState, source_id: int, cell: Vector2i, waypoint := -1) -> Dictionary:
	var source := state.building(source_id)
	var penalties := Costs.for_force(state, terrain, source.owner)
	if penalties["error"] != OK:
		return penalties
	var target := cell.y * int(terrain.width) + cell.x
	var route := _route(source.cell, cell, _footprint(source.cell_rect), PackedInt32Array([target]),
		penalties["penalties"], waypoint)
	var definitions := preload("res://core/data/army_definitions.gd").new(state.scenario_id, state)
	return _travel_days(route, cell, Rect2i(), definitions.formation_parameter(13, "speed"), definitions.formation_parameter(24, "speed"))


func intercept_travel_days(state: GameState, source_id: int, target_id: int, land_speed: int, water_speed: int,
		waypoint := -1) -> Dictionary:
	var source := state.building(source_id)
	var army: GameState.Army = state.armies.get(target_id)
	if source == null or army == null or land_speed <= 0 or water_speed <= 0:
		return {"error": ERR_INVALID_PARAMETER}
	var penalties: Dictionary = Costs.for_force(state, terrain, source.owner)
	if penalties["error"] != OK:
		return penalties
	var destination := army.position / 5
	var route := _route(source.cell, destination, _footprint(source.cell_rect), ArmyGeometry.occupied_cells(army, terrain),
		penalties["penalties"], waypoint)
	return _travel_days(route, destination, ArmyGeometry.subcell_rect(army, terrain), land_speed, water_speed, waypoint)


func _route(origin: Vector2i, destination: Vector2i, origin_cells: PackedInt32Array, destination_cells: PackedInt32Array,
		penalties: Dictionary, waypoint: int) -> Dictionary:
	var source := origin.y * int(terrain.width) + origin.x
	var target := destination.y * int(terrain.width) + destination.x
	if waypoint == -1:
		return find(source, target, origin_cells, destination_cells, penalties)
	var stop := PackedInt32Array([waypoint])
	var first := find(source, waypoint, origin_cells, stop, penalties)
	if first["error"] != OK or not first["reached"]:
		return first
	var last := find(waypoint, target, stop, destination_cells, penalties)
	if last["error"] != OK or not last["reached"]:
		return last
	var cells: PackedInt32Array = first["cells"]
	var remaining: PackedInt32Array = last["cells"]
	cells.append_array(remaining.slice(1))
	return {"error": OK, "reached": true, "cells": cells}


func army_travel_days(state: GameState, army_id: int, destination_id: int, land_speed: int, water_speed: int,
		waypoint := -1) -> Dictionary:
	if land_speed <= 0 or water_speed <= 0:
		return {"error": ERR_INVALID_PARAMETER}
	var route := army_to_building(state, army_id, destination_id, waypoint)
	if route["error"] != OK:
		return route
	return _travel_days(route, state.building(destination_id).cell, terrain.building_rect(state, destination_id), land_speed, water_speed, waypoint)


func army_intercept_travel_days(state: GameState, army_id: int, target_id: int, land_speed: int, water_speed: int,
		waypoint := -1) -> Dictionary:
	if land_speed <= 0 or water_speed <= 0 or not state.armies.has(target_id):
		return {"error": ERR_INVALID_PARAMETER}
	var target_army: GameState.Army = state.armies[target_id]
	var cell := target_army.position / 5
	var route := army_to_square(state, army_id, cell.y * int(terrain.width) + cell.x, waypoint)
	return _travel_days(route, cell, ArmyGeometry.subcell_rect(target_army, terrain), land_speed, water_speed, waypoint)


func _travel_days(route: Dictionary, destination: Vector2i, target_rect: Rect2i, land_speed: int, water_speed: int,
		waypoint := -1) -> Dictionary:
	if route["error"] != OK:
		return route
	if not route["reached"]:
		return {"error": ERR_UNAVAILABLE, "unreachable": true}
	var cells: PackedInt32Array = route["cells"].duplicate()
	if not cells.is_empty():
		cells.remove_at(0)
	if not cells.is_empty() and cells[-1] == destination.y * terrain.width + destination.x:
		cells.resize(cells.size() - 1)
	if target_rect.has_area():
		for at in range(cells.size() - 1, -1, -1):
			var cell: int = cells[at]
			var square := Rect2i(Vector2i(cell % terrain.width, cell / terrain.width) * 5, Vector2i(5, 5))
			var overlap := square.intersection(target_rect)
			if not overlap.has_area():
				break
			if overlap == square:
				cells.remove_at(at)
	var land := 0
	var water := 0
	for cell: int in cells:
		if cell == waypoint:
			continue
		if terrain.terrain_groups[cell] == 4:
			water += 1
		else:
			land += 1
	return {"error": OK, "days": (land * 10 + land_speed - 1) / land_speed + (water * 10 + water_speed - 1) / water_speed,
		"cells": cells}


func army_to_city(state: GameState, army_id: int, destination_id: int) -> Dictionary:
	if not state.armies.has(army_id) or not state.cities.has(destination_id):
		return {"error": ERR_INVALID_PARAMETER}
	return army_to_building(state, army_id, destination_id)


func army_to_building(state: GameState, army_id: int, destination_id: int, waypoint := -1) -> Dictionary:
	var destination := state.building(destination_id)
	if destination == null:
		return {"error": ERR_INVALID_PARAMETER}
	return army_to_square(state, army_id, destination.cell.y * terrain.width + destination.cell.x, waypoint)


func army_to_square(state: GameState, army_id: int, destination: int, waypoint := -1, march: Costs.March = null) -> Dictionary:
	if not state.armies.has(army_id) or not terrain.contains(destination):
		return {"error": ERR_INVALID_PARAMETER}
	var army: GameState.Army = state.armies[army_id]
	var penalties: Dictionary = Costs.for_force(state, terrain, army.owner, march)
	if penalties["error"] != OK:
		return penalties
	var cell := army.position / 5
	if not terrain.contains(cell.y * terrain.width + cell.x):
		return {"error": ERR_INVALID_PARAMETER}
	return _route(cell, Vector2i(destination % terrain.width, destination / terrain.width), ArmyGeometry.occupied_cells(army, terrain),
		_square_endpoint(state, destination), penalties["penalties"], waypoint)


func _square_endpoint(state: GameState, square: int) -> PackedInt32Array:
	# An adjacent district's project may block this square without being the target.
	var building: RefCounted = terrain.occupying_region_building(state, square)
	return _footprint(building.cell_rect) if building != null else PackedInt32Array([square])


func _footprint(rectangle: Rect2i) -> PackedInt32Array:
	var cells := PackedInt32Array()
	for y in range(rectangle.position.y, rectangle.end.y):
		for x in range(rectangle.position.x, rectangle.end.x):
			cells.append(y * terrain.width + x)
	return cells


## Covered rocks follow a short terrain route from the garrison footprint.
## The order is rejected if a standing formation or finished building crosses it.
func rock_route(state: GameState, location: int, destination: int) -> PackedInt32Array:
	if not GarrisonCoverage.covers(state, terrain, location, destination):
		return PackedInt32Array()
	var garrison := state.building(location)
	var footprint := CampaignTerrain.cell_footprint(terrain.building_rect(state, location))
	var area := footprint.grow(10).intersection(Rect2i(0, 0, terrain.width, terrain.height))
	var source: int = garrison.cell.y * terrain.width + garrison.cell.x
	var height: int = terrain.level_at(source)
	costs.resize(terrain.levels.size())
	costs.fill(255)
	totals.resize(costs.size())
	totals.fill(BLOCKED)
	for square in _footprint(area):
		var level: int = terrain.level_at(square)
		if level > height or terrain.fully_blocked[square] != 0 or terrain.outside_buildings[square] != 0:
			continue
		var building: RefCounted = terrain.occupying_region_building(state, square)
		if building != null and not building.under_construction:
			continue
		costs[square] = maxi(0, 10 - level)
		totals[square] = UNREACHED
	for endpoint in [source, destination]:
		if costs[endpoint] == 255:
			costs[endpoint] = 1
	for square in _footprint(footprint):
		if costs[square] == 255:
			costs[square] = 251
	fill_distances(source, destination, terrain.width, costs, totals)
	var path := PackedInt32Array([source])
	var current := source
	while current != destination:
		var chosen := -1
		for candidate in neighbors(current, terrain.width, costs):
			if chosen == -1 or totals[candidate] < totals[chosen]:
				chosen = candidate
		if chosen == -1 or path.has(chosen):
			break
		path.append(chosen)
		current = chosen
	var result := PackedInt32Array()
	for square in path:
		var cell := Vector2i(square % terrain.width, square / terrain.width)
		if not footprint.has_point(cell):
			result.append(square)
	if result.is_empty() or _rock_path_crosses_a_unit(state, result):
		return PackedInt32Array()
	for sites: Dictionary in [state.cities, state.facilities]:
		for building: RefCounted in sites.values():
			if building.military_status != 0 and not building.under_construction:
				for square in result:
					if building.cell_rect.has_point(Vector2i(square % terrain.width, square / terrain.width)):
						return PackedInt32Array()
	return result


func _rock_path_crosses_a_unit(state: GameState, path: PackedInt32Array) -> bool:
	for army: GameState.Army in state.armies.values():
		if army.military_status == 0 or (army.military_flags & 8) == 0:
			continue
		var cell := army.position / 5
		if path.has(cell.y * terrain.width + cell.x):
			return true
	return false


func find(source: int, destination: int, source_footprint: PackedInt32Array, target_footprint: PackedInt32Array, penalties: Dictionary) -> Dictionary:
	if not terrain.contains(source) or not terrain.contains(destination):
		return {"error": ERR_INVALID_PARAMETER}
	var base: Dictionary = terrain.route_base()
	costs = base["costs"]
	totals = base["totals"]
	var count := costs.size()
	for i: int in penalties:
		if costs[i] != 255:
			costs[i] = mini(250, costs[i] + int(penalties[i]))
	start = Vector2i(source % terrain.width, source / terrain.width)
	target = Vector2i(destination % terrain.width, destination / terrain.width)
	var delta := target - start
	var top := maxi(0, mini(start.y, target.y) - 5)
	var bottom := mini(terrain.height, maxi(start.y, target.y) + 5)
	# Only cells within five perpendicular units receive a bias. Round the
	# column span outward and keep the original distance calculation for ties.
	var radius := ceili(5.0 * delta.length() / absi(delta.x)) if delta.x != 0 else 0
	for x in range(maxi(0, mini(start.x, target.x) - 5), mini(terrain.width, maxi(start.x, target.x) + 5)):
		var first := top
		var end := bottom
		if delta.x != 0:
			var center := start.y + (x - start.x) * delta.y / delta.x
			first = maxi(top, center - radius)
			end = mini(bottom, center + radius + 1)
		for y in range(first, end):
			var i: int = y * terrain.width + x
			if costs[i] == 255:
				continue
			var distance := _line_distance(Vector2i(x, y))
			var bias := 5 - (0 if is_nan(distance) else int(distance))
			if bias > 0:
				costs[i] = maxi(1, int(costs[i]) - bias)
	for endpoint in [source, destination]:
		if costs[endpoint] == 255:
			costs[endpoint] = 1
	for footprint: PackedInt32Array in [source_footprint, target_footprint]:
		for i: int in footprint:
			if terrain.contains(i) and costs[i] == 255:
				costs[i] = 251
	fill_distances(source, destination, terrain.width, costs, totals)
	var path := PackedInt32Array([source])
	var current := source
	while current != destination:
		var candidates := neighbors(current, terrain.width, costs)
		if candidates.is_empty():
			break
		var chosen := candidates[0]
		var best := float(count)
		for j in range(1, candidates.size()):
			var candidate := candidates[j]
			if totals[candidate] > totals[chosen]:
				continue
			var distance := _line_distance(Vector2i(candidate % terrain.width, candidate / terrain.width))
			if totals[candidate] != totals[chosen] or distance < best or is_nan(distance) or is_nan(best):
				chosen = candidate
				best = distance
		if path.has(chosen):
			break
		path.append(chosen)
		current = chosen
	return {"error": OK, "reached": current == destination, "cells": path}


static func neighbors(index: int, width: int, costs: PackedByteArray) -> PackedInt32Array:
	var result := PackedInt32Array()
	if index % width + 1 < width and costs[index + 1] != 255: result.append(index + 1)
	if index + width < costs.size() and costs[index + width] != 255: result.append(index + width)
	if index % width > 0 and costs[index - 1] != 255: result.append(index - 1)
	if index >= width and costs[index - width] != 255: result.append(index - width)
	return result


static func fill_distances(start: int, end: int, width: int, costs: PackedByteArray, totals: PackedInt32Array) -> void:
	totals[end] = 0
	# Entry cost depends only on the destination and is nonnegative.
	# Process equal distances in discovery order, including the final partial layer.
	var layers := {0: [end]}
	var distance := 0
	var count := costs.size()
	var adjacent := PackedInt32Array([0, 0, 0, 0])
	while not layers.is_empty():
		# Costs are bytes. A zero-cost step may add another layer at this distance.
		while not layers.has(distance):
			distance += 1
		var layer: Array = layers[distance]
		layers.erase(distance)
		for current: int in layer:
			# Reuse four slots in the same east, south, west, north order as neighbors().
			var column := current % width
			adjacent[0] = current + 1 if column + 1 < width else -1
			adjacent[1] = current + width
			adjacent[2] = current - 1 if column > 0 else -1
			adjacent[3] = current - width
			for node in adjacent:
				if node < 0 or node >= count or costs[node] == 255:
					continue
				if node == start:
					return
				var value := distance + costs[node]
				if value < totals[node]:
					totals[node] = value
					if not layers.has(value):
						layers[value] = []
					layers[value].append(node)


func _line_distance(point: Vector2i) -> float:
	var dx := float(target.x - start.x)
	var dy := float(target.y - start.y)
	var px := float(point.x - start.x)
	var py := float(point.y - start.y)
	var denominator := dx * dx + dy * dy
	if denominator == 0.0: return NAN
	var t := (py * dy + px * dx) / denominator
	var rx := t * dx - px
	var ry := t * dy - py
	return sqrt(ry * ry + rx * rx)
