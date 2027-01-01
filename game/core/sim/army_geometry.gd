extends RefCounted
## The occupied subcells and map cells of an independent army.
const MAX_FOOTPRINT_SIDE := 10
static var _geometry_rules := {}

static func unclipped_centers(terrain: RefCounted) -> Rect2i:
	# Land and naval footprints are at most ten subcells wide. Only
	# clamping at the map edge can move their center off the army.
	var margin := MAX_FOOTPRINT_SIDE / 2
	var span := MAX_FOOTPRINT_SIDE - 1
	return Rect2i(margin, margin, maxi(0, terrain.width * 5 - span), maxi(0, terrain.height * 5 - span))


static func subcell_rect(army: GameState.Army, terrain: RefCounted) -> Rect2i:
	return subcell_rect_at(army, terrain, army.position)


static func subcell_rect_at(army: GameState.Army, terrain: RefCounted, center: Vector2i) -> Rect2i:
	var cell := center / 5
	var index: int = cell.y * terrain.width + cell.x
	var side := 0
	if terrain.terrain_groups[index] == 4:
		match army.ship:
			21, 26: side = 6
			22: side = 8
			23: side = 10
			_: side = 4
	else:
		side = troop_side(army.soldiers)
	var limit := Vector2i(terrain.width, terrain.height) * 5
	var size := Vector2i(side, side).min(limit)
	var position := center - size / 2
	position = position.clamp(Vector2i.ZERO, limit - size)
	return Rect2i(position, size)


static func occupied_cells(army: GameState.Army, terrain: RefCounted) -> PackedInt32Array:
	var rectangle := subcell_rect(army, terrain)
	var first := rectangle.position / 5
	var end := (rectangle.end + Vector2i(4, 4)) / 5
	var cells := PackedInt32Array()
	for y in range(first.y, end.y):
		for x in range(first.x, end.x):
			cells.append(y * terrain.width + x)
	return cells


static func heading_between(first: Vector2i, second: Vector2i) -> int:
	return int(_rules()["heading_16_to_8"]["values"][direction16_between(first, second)])


static func direction16_between(first: Vector2i, second: Vector2i) -> int:
	var delta := second - first
	var bin := 0
	if delta == Vector2i.ZERO:
		bin = 0
	elif delta.y <= 0:
		var y := absi(delta.y)
		if delta.x >= 0:
			if y == 0: bin = 4
			elif delta.x >= y * 2: bin = 3
			elif delta.x >= y: bin = 2
			else: bin = 1 if delta.x * 2 >= y else 0
		else:
			var x := absi(delta.x)
			if x > y * 2: bin = 12
			elif x > y: bin = 13
			else: bin = 15 if x * 2 <= y else 14
	elif delta.x > 0:
		if delta.x > delta.y * 2: bin = 4
		elif delta.x > delta.y: bin = 5
		else: bin = 7 if delta.x * 2 <= delta.y else 6
	else:
		var x := absi(delta.x)
		if x >= delta.y * 2: bin = 11
		elif x >= delta.y: bin = 10
		else: bin = 9 if x * 2 >= delta.y else 8
	return bin


static func facing_sector_contains(first: Vector2i, second: Vector2i, heading: int, sector: int) -> bool:
	if sector == 8:
		return true
	if sector < 1 or sector > 7:
		return false
	var relative := (direction16_between(first, second) + (8 - heading) * 2) % 16
	return (relative >= 0 and relative <= sector) or (relative >= 16 - sector and relative <= 15)


static func troop_side(soldiers: int) -> int:
	if soldiers <= 0:
		return 0
	var side := 4
	for threshold: Variant in _rules()["troop_thresholds"]["values"]:
		if soldiers < int(threshold):
			break
		side += 1
	return side


static func _rules() -> Dictionary:
	if _geometry_rules.is_empty():
		_geometry_rules = JSON.parse_string(FileAccess.get_file_as_string("res://assets/original/unit-geometry-rules.json"))
	return _geometry_rules
