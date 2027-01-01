extends RefCounted
## Original ship frames use index 0 for water and index 1 for pure black.
## Treat flat black areas at the waterline as shadows, keeping dark ink inside the hull.

const OPACITY := 80
const MIN_SHADOW_PIXELS := 4


static func mask(indices: PackedByteArray, stride: int, rect: Rect2i) -> PackedByteArray:
	# Surround the crop with water so a flood can use linear offsets even at
	# the sheet edge. Mark visited ink in this copy, never in the source.
	var width := rect.size.x
	var pitch := width + 2
	var padded := PackedByteArray()
	padded.resize(pitch + 1)
	for y in rect.size.y:
		var row := (rect.position.y + y) * stride + rect.position.x
		padded.append_array(indices.slice(row, row + width))
		padded.append(0)
		padded.append(0)
	padded.resize(padded.size() + pitch - 1)

	var shadow := PackedByteArray()
	shadow.resize(rect.get_area())
	var offsets := PackedInt32Array([-1, 1, -pitch, pitch])
	var component := PackedInt32Array()
	var first := padded.find(1)
	while first >= 0:
		component.clear()
		component.append(first)
		padded[first] = 255
		var touches_water := false
		var cursor := 0
		while cursor < component.size():
			var pixel := component[cursor]
			cursor += 1
			for offset in offsets:
				var neighbor := pixel + offset
				if padded[neighbor] == 0:
					touches_water = true
				elif padded[neighbor] == 1:
					padded[neighbor] = 255
					component.append(neighbor)
		if touches_water and component.size() >= MIN_SHADOW_PIXELS:
			for pixel in component:
				shadow[(pixel / pitch - 1) * width + pixel % pitch - 1] = 1
		first = padded.find(1, first + 1)
	return shadow
