extends Node2D
## Draw the original city and region boundary fragments above the terrain layers.

const DIRECTORY := "res://imported/map/boundaries/"

var _source: Dictionary
var _textures: Dictionary[int, AtlasTexture] = {}
var _chunks: Dictionary[Vector2i, Array] = {}
var _draw_chunks := Rect2i()


func update_area(area: Rect2) -> void:
	if not visible:
		return
	if _source.is_empty():
		_source = JSON.parse_string(FileAccess.get_file_as_string(DIRECTORY + "layout.json"))
		var paths: Dictionary[int, String] = {}
		for id: String in _source["images"]:
			paths[int(id)] = DIRECTORY + id + ".png"
		_textures = OriginalImage.load_keyed_atlas(paths)
	var chunk_size := float(_source["chunk_size"])
	var expanded := area.grow(64)
	var first := Vector2i((expanded.position / chunk_size).floor())
	var last := Vector2i((expanded.end / chunk_size).floor())
	var visible_chunks := Rect2i(first, last - first + Vector2i.ONE)
	if visible_chunks != _draw_chunks:
		_draw_chunks = visible_chunks
		queue_redraw()


func _fragments(cell: Vector2i) -> Array:
	if not _chunks.has(cell):
		# Both neighbouring squares describe the same edge. The original
		# alpha is binary, so only the last draw contributes at crossings.
		var raw: Array = _source["chunks"].get("%d,%d" % [cell.x, cell.y], [])
		var seen := {}
		var fragments: Array[Vector3i] = []
		for index in range(raw.size() - 3, -1, -3):
			var part := Vector3i(raw[index], raw[index + 1], raw[index + 2])
			if not seen.has(part):
				seen[part] = true
				fragments.append(part)
		fragments.reverse()
		_chunks[cell] = fragments
	return _chunks[cell]


func _draw() -> void:
	if _source.is_empty():
		return
	for y in range(_draw_chunks.position.y, _draw_chunks.end.y):
		for x in range(_draw_chunks.position.x, _draw_chunks.end.x):
			for part: Vector3i in _fragments(Vector2i(x, y)):
				draw_texture(_textures[part.z], Vector2(part.x, part.y))
