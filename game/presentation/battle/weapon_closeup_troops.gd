extends RefCounted
## Troop artwork and deployment coordinates inside the original close-up.

const Stage = preload("res://presentation/battle/weapon_closeup_stage.gd")
const LEFT_TOWER := [Vector2i(141, 199), Vector2i(501, 379), Vector2i(256, 360)]
const RIGHT_TOWER := [Vector2i(494, 25), Vector2i(854, 205), Vector2i(584, 196)]
const BOW_RANKS := [Vector2i(276, 278), Vector2i(328, 360), Vector2i(492, 386)]


static func family(unit: Dictionary, tactic: int, attacking: bool) -> int:
	if Stage.garrison(unit) >= 0:
		return (12 if tactic == 11 else 10) if attacking else 18
	if unit["on_water"]:
		var hull: int = unit["ship"]
		if hull in [21, 26]:
			return 14 if attacking else 20
		if hull == 22:
			return 15 if attacking else 21
		if hull == 23:
			return 16 if attacking else 22
		return 13 if attacking else 19
	if not attacking:
		return 17
	var country_title: int = unit["country_title"]
	match tactic:
		0, 1, 2:
			if unit["imperial_infantry"]:
				return 6
			if country_title == 4:
				return 5
			if country_title == 7:
				return 3
			if country_title == 8:
				return 4
			return 2
		3, 4, 5:
			return 8 if country_title == 6 else 7
		6, 7, 8:
			return 9
		9, 10:
			return 11
		11:
			return 12
	return -1


static func center(family: int) -> Vector2i:
	if family == 0 or family in range(7, 10):
		return Vector2i(36, 50)
	if family in [13, 14, 19, 20]:
		return Vector2i(47, 69)
	if family in [15, 21]:
		return Vector2i(72, 100)
	if family in [16, 22]:
		return Vector2i(96, 136)
	return Vector2i(28, 44)


static func charge_step(position: Vector2i, destination: Vector2i, speed: int) -> Vector2i:
	return preload("res://presentation/battle/battle_motion.gd").step(position, destination, speed)


static func deploy(tactic: int, kind: int, attacking: bool, scenery: int,
		rng: RandomNumberGenerator) -> Array[Dictionary]:
	var troops: Array[Dictionary] = []
	if scenery == 2:
		_tower(troops, attacking, rng)
	elif not attacking:
		var origin := Vector2i(464, 184) if scenery == 0 else Vector2i(480, 26) if scenery == 1 else Vector2i(432, 200)
		if tactic in [4, 5]:
			origin = Vector2i(384, 224)
		match kind:
			17, 18: _ranks(troops, origin, Vector2i(24, 12), Vector2i(28, -14), 15, 3, rng, false)
			19: _decks(troops, Vector2i(480, 168), Vector2i(48, 24), Vector2i(104, -28), 7, 6, rng, false)
			20: _decks(troops, Vector2i(480, 168), Vector2i(72, 36), Vector2i(116, -22), 5, 4, rng, false)
			21: _line(troops, Vector2i(488, 136), Vector2i(64, 32), 5, 0, rng)
			22: _line(troops, Vector2i(488, 104), Vector2i(112, 56), 3, 0, rng)
	else:
		match tactic:
			0, 1, 2, 9:
				var origin := Vector2i(128, 202) if scenery == 1 else Vector2i(248, 292)
				_ranks(troops, origin, Vector2i(24, 12), Vector2i(-28, 14), 15, 3 if tactic in [1, 9] else 2, rng)
			3, 4, 5:
				_ranks(troops, Vector2i(256, 280), Vector2i(32, 16), Vector2i(-32, 16), 11, 3 if tactic == 4 else 2, rng)
			6:
				_decks(troops, Vector2i(192, 248), Vector2i(32, 16), Vector2i(-7, 32), 15, 14, rng)
			10, 11:
				var offset := Vector2i(-120, -90) if scenery == 1 else Vector2i.ZERO
				for rank: int in BOW_RANKS.size():
					for row in 2:
						_line(troops, BOW_RANKS[rank] + offset + Vector2i(-28, 14) * row,
							Vector2i(24, 12), 6, rank, rng, (rank * 2 + row) * 6, rank)
			12, 13, 14, 15:
				match kind:
					13: _decks(troops, Vector2i(152, 328), Vector2i(48, 24), Vector2i(-56, 52), 7, 6, rng)
					14: _decks(troops, Vector2i(152, 328), Vector2i(72, 36), Vector2i(-44, 58), 5, 4, rng)
					15: _line(troops, Vector2i(104, 328), Vector2i(64, 32), 5, 0, rng)
					16: _line(troops, Vector2i(88, 304), Vector2i(112, 56), 3, 0, rng)
	return troops


static func draw_order(troops: Array[Dictionary]) -> Array[Dictionary]:
	var ordered := troops.duplicate()
	ordered.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["depth"] < b["depth"])
	return ordered


static func _ranks(troops: Array[Dictionary], origin: Vector2i, spacing: Vector2i,
		row_offset: Vector2i, width: int, count: int, rng: RandomNumberGenerator,
		attacking := true, first_depth := 0) -> void:
	# The rows recede on the defending side. Within every row the order is unchanged.
	var row_depth := width if attacking else -width
	for rank in count:
		_line(troops, origin + row_offset * rank, spacing, width, rank, rng, first_depth + row_depth * rank)


static func _decks(troops: Array[Dictionary], origin: Vector2i, spacing: Vector2i,
		deck_offset: Vector2i, first_count: int, second_count: int, rng: RandomNumberGenerator,
		attacking := true) -> void:
	_line(troops, origin, spacing, first_count, 0, rng)
	_line(troops, origin + deck_offset, spacing, second_count, 1, rng, first_count if attacking else -second_count)


static func _tower(troops: Array[Dictionary], attacking: bool, rng: RandomNumberGenerator) -> void:
	var platforms := LEFT_TOWER if attacking else RIGHT_TOWER
	var offset := Vector2i(-16, 8) if attacking else Vector2i(16, -8)
	for level in 2:
		for row in 2:
			var depth := (level * 2 + row) * (3 if attacking else -3)
			for column in 3:
				var point: Vector2i = platforms[level] + offset * row + Vector2i(12, 6) * column
				troops.append({"position": point, "rank": level * 2, "aim_group": level * 2, "depth": depth + column})
	var platform_offset := Vector2i(-28, 14) if attacking else Vector2i(28, -14)
	# The first defending ground row ends just behind the farthest platform row.
	var ground_depth := 12 if attacking else -18
	_ranks(troops, platforms[2], Vector2i(24, 12), platform_offset, 9, 3, rng, attacking, ground_depth)
	for index in range(12, troops.size()):
		troops[index]["rank"] = 1
		troops[index]["aim_group"] = 1


static func _line(troops: Array[Dictionary], origin: Vector2i, spacing: Vector2i,
		count: int, row: int, rng: RandomNumberGenerator, first_depth := 0, aim_group := -1) -> void:
	for index in count:
		var noise := Vector2i(rng.randi_range(-8, 8), rng.randi_range(-8, 8))
		troops.append({"position": origin + spacing * index + noise, "rank": row,
			"aim_group": aim_group if aim_group >= 0 else index / ((count + 2) / 3), "depth": first_depth + index})
