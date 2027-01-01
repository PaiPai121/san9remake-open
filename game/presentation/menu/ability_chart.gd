extends RefCounted
## Clip the original ability chart to its four stat axes.


static func clip(source: Image, center: Vector2i, radius: int, leadership: int, politics: int,
		intelligence: int, strength: int) -> Image:
	var top := _length(leadership, radius)
	var bottom := _length(intelligence, radius)
	var left := _length(strength, radius)
	var right := _length(politics, radius)
	var corners := PackedVector2Array([center + Vector2i.UP * top, center + Vector2i.RIGHT * right,
		center + Vector2i.DOWN * bottom, center + Vector2i.LEFT * left])
	var image := Image.create_empty(source.get_width(), source.get_height(), false, source.get_format())
	image.fill(Color.TRANSPARENT)
	for dy in range(-top, bottom + 1):
		var height := top if dy < 0 else bottom
		var remaining := height - absi(dy)
		var start := center.x - left * remaining / height
		var end := center.x + right * remaining / height
		var y := center.y + dy
		# Preserve the engine's boundary decision only for points exactly on an edge.
		if left * remaining % height == 0 and not Geometry2D.is_point_in_polygon(Vector2(start, y), corners):
			start += 1
		if right * remaining % height == 0 and not Geometry2D.is_point_in_polygon(Vector2(end, y), corners):
			end -= 1
		if end < start:
			continue
		var pos := Vector2i(start, y)
		image.blit_rect(source, Rect2i(pos, Vector2i(end - start + 1, 1)), pos)
	return image


static func _length(value: int, radius: int) -> int:
	return 1 + (clampi(value, 1, 100) - 1) * radius / 100
