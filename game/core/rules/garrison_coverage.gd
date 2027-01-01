extends RefCounted
## A finished fortified building extends the garrison's reach down slopes.
## Coverage uses the battlefield layout from the last refresh.

const BuildingTypes := preload("res://core/sim/path_costs.gd")
const RING_COUNT := 5


static func can_cover(site: RefCounted) -> bool:
	var type: int = site.building_type
	return site.military_status != 0 and not site.under_construction and type >= 0 and type < BuildingTypes.BUILDING_CLASSES.size() and (
		site.fortified_coverage or BuildingTypes.BUILDING_CLASSES[type] == 6)


static func covers(state: GameState, terrain: CampaignTerrain, location: int, square: int) -> bool:
	var rebuilt: Variant = state.garrison_coverage.get(str(location))
	if rebuilt != null:
		return rebuilt.has(square)
	var initial: PackedByteArray = terrain.building_coverage.get(location, PackedByteArray())
	return not initial.is_empty() and initial[square] != 0


static func refresh(state: GameState, terrain: CampaignTerrain) -> void:
	var coverage := {}
	for location in 250:
		var site := state.building(location)
		if site != null and can_cover(site):
			coverage[str(location)] = _surrounding_squares(state, terrain, location)
	state.garrison_coverage = coverage


static func _surrounding_squares(state: GameState, terrain: CampaignTerrain, location: int) -> Array[int]:
	var footprint := CampaignTerrain.cell_footprint(terrain.building_rect(state, location))
	var frontier := _perimeter(terrain, footprint)
	var covered: Array[int] = []
	for distance in range(1, RING_COUNT + 1):
		var next: Array[Vector2i] = []
		for cell in _perimeter(terrain, footprint.grow(distance)):
			var square := cell.y * terrain.width + cell.x
			if terrain.terrain_groups[square] == 4 or terrain.fully_blocked[square] != 0:
				continue
			if terrain.outside_buildings[square] != 0 or terrain.occupying_region_building(state, square) != null:
				continue
			for previous in frontier:
				var delta := (previous - cell).abs()
				if delta == Vector2i.ZERO or delta.x > 1 or delta.y > 1:
					continue
				var previous_square := previous.y * terrain.width + previous.x
				if distance > 1 and terrain.terrain_groups[previous_square] == 3:
					continue
				if terrain.level_at(square) <= terrain.level_at(previous_square):
					next.append(cell)
					covered.append(square)
					break
		if next.is_empty():
			break
		frontier = next
	return covered


static func _perimeter(terrain: CampaignTerrain, rect: Rect2i) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	for y in range(rect.position.y, rect.end.y):
		for x in range(rect.position.x, rect.end.x):
			if x > rect.position.x and x < rect.end.x - 1 and y > rect.position.y and y < rect.end.y - 1:
				continue
			var square := y * terrain.width + x
			if square >= 0 and square < terrain.levels.size():
				var cell := Vector2i(square % terrain.width, square / terrain.width)
				if not result.has(cell):
					result.append(cell)
	return result
