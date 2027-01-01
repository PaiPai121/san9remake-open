extends RefCounted
## Original projectile arc and its sixteen-direction arrow headings.


static func sample_path(from: Vector2i, to: Vector2i, speed: int, flat: bool, rng: RandomNumberGenerator) -> PackedVector3Array:
	var ticks := flight_ticks(to - from, speed)
	var path := PackedVector3Array([Vector3(from.x, from.y, 0)])
	for step in range(1, ticks):
		path.append(sample_arc(from, to, ticks, step, rng.randi_range(80, 120), flat))
	return path


static func flight_ticks(motion: Vector2i, speed: int) -> int:
	return maxi(4, roundi(motion.length()) / speed)


static func sample_arc(from: Vector2i, to: Vector2i, ticks: int, step: int, height_percent: int, flat := false) -> Vector3:
	var motion := to - from
	var distance := maxi(4, roundi(Vector2i(motion.x, motion.y * 2).length()))
	var arc := 1 if flat else (distance + 3) / 4
	var depth := maxi(1, arc * height_percent / 100)
	var curve := maxi(1, distance * distance / (4 * depth))
	var traveled := distance * step / ticks
	var midpoint := traveled - distance / 2
	var at := from + motion * step / ticks + Vector2i(0, (midpoint * midpoint / curve - depth) / 2)
	var pitch := (2 * traveled - distance) * motion.x / curve + motion.y / 2 * (1 if motion.x > 0 else -1)
	return Vector3(at.x, at.y, _heading(motion.x, pitch))


static func _heading(dx: int, pitch: int) -> int:
	var x := absi(dx)
	var angle := absi(pitch)
	if dx > 0:
		if pitch >= 0:
			if x <= angle:
				return 7 if x * 4 <= angle else 6 if x * 4 <= angle * 3 else 5
			return 5 if x * 3 <= angle * 4 else 4 if x <= angle * 4 else 3
		if angle <= x:
			return 3 if angle * 4 <= x else 2 if angle * 4 <= x * 3 else 1
		return int(angle * 3 <= x * 4) if angle <= x * 4 else 15
	if pitch >= 0:
		if x <= angle:
			return 15 if x * 4 <= angle else 14 if x * 4 <= angle * 3 else 13
		return 13 if x * 3 <= angle * 4 else 12 if x <= angle * 4 else 11
	if angle <= x:
		return 11 if angle * 4 <= x else 10 if angle * 4 <= x * 3 else 9
	return 9 if angle * 3 <= x * 4 else 8 if angle <= x * 4 else 7
