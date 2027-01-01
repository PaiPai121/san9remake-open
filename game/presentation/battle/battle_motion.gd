extends RefCounted
## Integer travel for the original charge and map projectile actors.


static func step(position: Vector2i, destination: Vector2i, speed: int) -> Vector2i:
	var delta := destination - position
	if delta.x == 0 or delta.y == 0:
		return position + delta.clamp(Vector2i(-speed, -speed), Vector2i(speed, speed))
	var span := delta.abs()
	var axes_swapped := span.y > span.x
	if axes_swapped:
		span = Vector2i(span.y, span.x)
	var previous := Vector2i.ZERO
	var stride_squared := speed * speed
	for major in range(1, span.x + 1):
		var next := Vector2i(major, (major * span.y + (span.x - 1) / 2) / span.x)
		var excess := next.length_squared() - stride_squared
		if excess >= 0:
			var offset := previous if stride_squared - previous.length_squared() < excess else next
			if axes_swapped:
				offset = Vector2i(offset.y, offset.x)
			return position + offset * delta.sign()
		previous = next
	return destination
