extends TextureRect
## Keep the original composition at native size. Only extend the outer
## margins of the stills, never the scrolling clouds, badges or lettering.


var _extend_edges: bool


func _init(graphic: int, at := Vector2.ZERO) -> void:
	_extend_edges = graphic in [-1, 3000, 3003, 3045, 3046, 3047, 3048, 3049]
	var file := "publisher" if graphic == -1 else "frame_%d" % graphic
	texture = ImageTexture.create_from_image(OriginalImage.load_png("res://imported/ending/%s.png" % file))
	position = at
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _ready() -> void:
	if _extend_edges:
		get_viewport().size_changed.connect(queue_redraw)


func _draw() -> void:
	if not _extend_edges:
		return
	var extra := get_viewport_rect().size.x - 1024
	if extra <= 0:
		return
	var margin := ceilf(extra / 2.0)
	var width := minf(48, margin)
	var height := texture.get_height()
	draw_set_transform(Vector2.ZERO, 0, Vector2(-1, 1))
	draw_texture_rect_region(texture, Rect2(0, 0, margin, height), Rect2(0, 0, width, height))
	draw_set_transform(Vector2(1024 + margin, 0), 0, Vector2(-1, 1))
	draw_texture_rect_region(texture, Rect2(0, 0, margin, height), Rect2(1024 - width, 0, width, height))


static func cloud_window(parent: Node) -> Control:
	var clouds := Control.new()
	clouds.size = Vector2(1024, 768)
	clouds.mouse_filter = Control.MOUSE_FILTER_IGNORE
	clouds.clip_contents = true
	parent.add_child(clouds)
	return clouds
