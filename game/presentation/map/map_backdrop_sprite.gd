extends Sprite2D
## Captures the world pixels directly beneath an original map sprite.

@export var capture_enabled := true:
	set(enabled):
		if capture_enabled == enabled:
			return
		capture_enabled = enabled
		if is_node_ready():
			_configure_capture()

# Camera culling is local to this map, never inherited by a duplicated preview.
var capture_in_view := true:
	set(active):
		if capture_in_view == active:
			return
		capture_in_view = active
		if is_node_ready() and capture_enabled:
			_configure_capture()

var _backdrop: BackBufferCopy


func _ready() -> void:
	_configure_capture()


func resize_texture(image: Texture2D) -> void:
	texture = image
	if _backdrop != null:
		_backdrop.rect = get_rect().grow(1.0)


func _configure_capture() -> void:
	if not capture_enabled or not capture_in_view:
		if _backdrop != null:
			_backdrop.hide()
		_disconnect_capture()
		return
	if _backdrop == null:
		_backdrop = BackBufferCopy.new()
		_backdrop.show_behind_parent = true
		_backdrop.rect = get_rect().grow(1.0)
		add_child(_backdrop, false, Node.INTERNAL_MODE_BACK)
	_backdrop.show()
	if RenderingServer.get_current_rendering_method() == "gl_compatibility":
		var viewport := get_viewport()
		if viewport is SubViewport and viewport.render_target_update_mode == SubViewport.UPDATE_ONCE:
			copy_render_target_area(self, _backdrop)
		else:
			RenderingServer.frame_pre_draw.connect(_copy_render_target_area)


func _exit_tree() -> void:
	_disconnect_capture()


func _disconnect_capture() -> void:
	if RenderingServer.frame_pre_draw.is_connected(_copy_render_target_area):
		RenderingServer.frame_pre_draw.disconnect(_copy_render_target_area)


func _copy_render_target_area() -> void:
	if is_visible_in_tree():
		copy_render_target_area(self, _backdrop)


static func copy_render_target_area(sprite: Sprite2D, copy: BackBufferCopy) -> void:
	# Compatibility addresses partial copies in the render target's space.
	var viewport := sprite.get_viewport()
	var stretch := viewport.get_stretch_transform()
	var to_target := stretch * viewport.get_global_canvas_transform() * sprite.get_global_transform_with_canvas()
	# In canvas_items mode the texture's reported size can include stretch
	# twice. Project the logical viewport once, just like the sprite.
	var target_bounds := stretch * viewport.get_visible_rect()
	var area := to_target * sprite.get_rect()
	copy.visible = area.intersects(target_bounds)
	if not copy.visible:
		return
	var scaled := not to_target.get_scale().is_equal_approx(Vector2.ONE)
	var edge_margin := 64.0 if scaled else 2.0
	if target_bounds.encloses(area.grow(edge_margin)):
		copy.copy_mode = BackBufferCopy.COPY_MODE_RECT
		copy.rect = area.grow(2.0)
	else:
		# A partial Compatibility copy near a scaled edge can leave stale samples.
		copy.copy_mode = BackBufferCopy.COPY_MODE_VIEWPORT
