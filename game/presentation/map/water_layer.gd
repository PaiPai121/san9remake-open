extends Node2D
## Index flat river centres once. The shader clips individual cells and
## advances all strips together, including those just entering the view.

const BLOCK := 512.0
var _blocks: Dictionary[Vector2i, Array] = {}
var _active: Dictionary[Vector2i, Array] = {}
var _spare: Array[Sprite2D] = []
var _bounds := Rect2i()
var _strips: Dictionary[int, AtlasTexture] = {}
var _frames: int


func setup(water: Dictionary, geometry: MapGeometry, sprite_path: String) -> void:
	_frames = int(water["frames"])
	var paths: Dictionary[int, String] = {}
	for index in 4:
		paths[index] = sprite_path % (int(water["graphic_base"]) + index)
	_strips = OriginalImage.load_keyed_atlas(paths)
	for pair: Array in water["cells"]:
		var cell := Vector2i(int(pair[0]), int(pair[1]))
		var point := geometry.cell_center(cell)
		var key := Vector2i((Vector2(point) / BLOCK).floor())
		_blocks.get_or_add(key, []).append(Vector3i(point.x, point.y, cell.x % 2 + 2 * (cell.y % 2)))


func _block_bounds(area: Rect2) -> Rect2i:
	# Retain edge tiles for the shader's centre test, even across a block boundary.
	var padded := area.grow(32)
	var first := Vector2i((padded.position / BLOCK).floor())
	return Rect2i(first, Vector2i((padded.end / BLOCK).ceil()) - first)


func _place(sprite: Sprite2D, tile: Vector3i, water: ShaderMaterial) -> void:
	sprite.texture = _strips[tile.z]
	sprite.hframes = _frames
	sprite.centered = false
	sprite.material = water
	sprite.position = Vector2i(tile.x - 32, tile.y - 16)


func update_area(area: Rect2, water: ShaderMaterial) -> void:
	var bounds := _block_bounds(area)
	if bounds == _bounds:
		return
	_bounds = bounds
	for key: Vector2i in _active.keys():
		if not bounds.has_point(key):
			for sprite: Sprite2D in _active[key]:
				sprite.hide()
				_spare.append(sprite)
			_active.erase(key)
	for y in range(bounds.position.y, bounds.end.y):
		for x in range(bounds.position.x, bounds.end.x):
			var key := Vector2i(x, y)
			if _active.has(key) or not _blocks.has(key):
				continue
			var sprites: Array[Sprite2D] = []
			for tile: Vector3i in _blocks[key]:
				var sprite: Sprite2D
				if _spare.is_empty():
					sprite = Sprite2D.new()
					add_child(sprite)
				else:
					sprite = _spare.pop_back()
				_place(sprite, tile, water)
				sprite.show()
				sprites.append(sprite)
			_active[key] = sprites


## A preview can be anywhere on the map and keeps its own frozen animation.
func draw_preview(viewport: SubViewport, area: Rect2i, water: ShaderMaterial) -> void:
	var bounds := _block_bounds(Rect2(area))
	for y in range(bounds.position.y, bounds.end.y):
		for x in range(bounds.position.x, bounds.end.x):
			for tile: Vector3i in _blocks.get(Vector2i(x, y), []):
				if area.has_point(Vector2i(tile.x, tile.y)):
					var sprite := Sprite2D.new()
					_place(sprite, tile, water)
					sprite.position -= Vector2(area.position)
					viewport.add_child(sprite)
