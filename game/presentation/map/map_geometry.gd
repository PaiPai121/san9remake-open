class_name MapGeometry
extends RefCounted
## Isometric projection of the original main map. Pixel space is the original
## "flat" map space: each cell is a 64x32 diamond, and every terrain level
## raises what stands on it by 10 pixels.

const CELL_SIZE := Vector2i(64, 32)
const LEVEL_HEIGHT := 10

var cells: Vector2i
var pixel_size: Vector2i
var _levels: PackedByteArray


func _init(map_info: Dictionary) -> void:
	cells = Vector2i(int(map_info["cells"][0]), int(map_info["cells"][1]))
	pixel_size = Vector2i(int(map_info["pixel_size"][0]), int(map_info["pixel_size"][1]))
	_levels = Marshalls.base64_to_raw(map_info["cell_levels_base64"])


func contains(cell: Vector2i) -> bool:
	return cell.x >= 0 and cell.y >= 0 and cell.x < cells.x and cell.y < cells.y


func level(cell: Vector2i) -> int:
	return _levels[cell.y * cells.x + cell.x] if contains(cell) else 0


## Centre of a cell's diamond on flat ground.
func cell_center(cell: Vector2i) -> Vector2i:
	return Vector2i((cells.x - cell.y + cell.x) * 32, (cell.x + cell.y) * 16 + 16)


## Ground point of an object standing on the cell, raised by terrain height.
func ground_point(cell: Vector2i) -> Vector2i:
	return cell_center(cell) - Vector2i(0, level(cell) * LEVEL_HEIGHT - LEVEL_HEIGHT)


## Cell under a map pixel, accounting for terrain height.
func cell_at(point: Vector2) -> Vector2i:
	var cell := _flat_cell_at(point)
	for attempt in 3:
		var raised := _flat_cell_at(point + Vector2(0, level(cell) * LEVEL_HEIGHT - LEVEL_HEIGHT))
		if raised == cell:
			break
		cell = raised
	return cell


func _flat_cell_at(point: Vector2) -> Vector2i:
	var diff := point.x / 32.0 - cells.x  # x - y
	var sum := (point.y - 16.0) / 16.0  # x + y
	return Vector2i(roundi((sum + diff) / 2.0), roundi((sum - diff) / 2.0))
