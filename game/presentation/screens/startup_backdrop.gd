extends Control
## The sky is a single panorama assembled from four adjoining animated panels.
## Extend the gold bands between the original corner ornaments at native height.

var sky := Control.new()
var _title: Texture2D


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	sky.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(sky)
	resized.connect(func() -> void: sky.scale.x = size.x / 1024.0)


func add_border(texture: Texture2D, y: float, heading_in_page: bool) -> void:
	var border := NinePatchRect.new()
	border.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if y == 0 and heading_in_page:
		# Setup pages already contain the header, dragon and corner controls.
		var band := AtlasTexture.new()
		band.atlas = texture
		band.region = Rect2(304, 0, 412, texture.get_height())
		border.texture = band
	else:
		border.texture = texture
		border.patch_margin_left = 304 if y == 0 else 396
		border.patch_margin_right = 308 if y == 0 else 96
	border.axis_stretch_horizontal = NinePatchRect.AXIS_STRETCH_MODE_TILE_FIT
	add_child(border)
	border.anchor_right = 1.0
	border.offset_right = 0
	border.offset_top = y
	border.offset_bottom = y + texture.get_height()


func set_title(texture: Texture2D) -> void:
	_title = texture
	queue_redraw()


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color.BLACK)
	if _title == null or size.x <= 1024:
		return
	# These outer strips contain only the dark sky outside the lettering.
	var left := -position.x
	var right := size.x - 1024 - left
	draw_set_transform(Vector2(left, 0), 0.0, Vector2(-1, 1))
	draw_texture_rect_region(_title, Rect2(0, 0, left, 768), Rect2(0, 0, minf(80, left), 768))
	draw_set_transform(Vector2(size.x, 0), 0.0, Vector2(-1, 1))
	var sample := minf(80, right)
	draw_texture_rect_region(_title, Rect2(0, 0, right, 768), Rect2(1024 - sample, 0, sample, 768))
