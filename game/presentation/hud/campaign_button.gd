extends TextureButton
## A captured pointer must deliver a real release before it can run a command.

signal activated(position: Vector2)

const WindowPlayback := preload("res://presentation/desktop_window.gd")

var command := -1
var _art_frames: Array[Texture2D] = []
var _left_down := false
var _release_position := Vector2.ZERO


func cancel_pointer_press() -> void:
	if not _left_down:
		return
	_left_down = false
	if not disabled:
		# BaseButton clears any outstanding press attempt when disabled.
		disabled = true
		disabled = false


func set_art_frames(frames: Array[Texture2D]) -> void:
	_art_frames = frames
	size = frames[0].get_size()
	texture_click_mask = click_mask(frames[0])
	queue_redraw()


static func click_mask(texture: Texture2D) -> BitMap:
	var mask := BitMap.new()
	mask.create_from_image_alpha(texture.get_image())
	return mask


func _art_frame_index() -> int:
	var mode := get_draw_mode()
	var down := mode == DRAW_PRESSED or mode == DRAW_HOVER_PRESSED
	var hover := WindowPlayback.focused and WindowPlayback.pointer_inside and is_hovered()
	return int(hover) | (int(button_pressed or down) << 1) | (int(disabled) << 2)


func _draw() -> void:
	if not _art_frames.is_empty():
		draw_texture(_art_frames[_art_frame_index()], Vector2.ZERO)


func _ready() -> void:
	get_viewport().size_changed.connect(cancel_pointer_press)
	pressed.connect(_activate)
	button_up.connect(func() -> void: _left_down = false)


func _gui_input(event: InputEvent) -> void:
	if _left_down and event is InputEventMouseMotion:
		var point: Vector2 = get_global_transform_with_canvas() * event.position
		if not get_viewport_rect().has_point(point):
			cancel_pointer_press()
		return
	if not event is InputEventMouseButton or event.button_index != MOUSE_BUTTON_LEFT:
		return
	# A release can arrive at a different position without a preceding
	# motion event. Check the delivered coordinates against the same mask.
	var inside := Rect2(Vector2.ZERO, size).has_point(event.position)
	if inside and texture_click_mask != null:
		inside = texture_click_mask.get_bitv(Vector2i(event.position))
	if event.is_canceled() or not inside:
		cancel_pointer_press()
	else:
		_left_down = event.pressed
		if not event.pressed:
			_release_position = event.position


func _activate() -> void:
	# The viewport can release BaseButton capture internally, bypassing _gui_input.
	if _left_down:
		if toggle_mode:
			set_pressed_no_signal(not button_pressed)
		return
	activated.emit(_release_position)


func _notification(what: int) -> void:
	if what in [NOTIFICATION_WM_WINDOW_FOCUS_OUT, NOTIFICATION_WM_MOUSE_EXIT, NOTIFICATION_PAUSED]:
		cancel_pointer_press()
		queue_redraw()
	elif what == NOTIFICATION_WM_WINDOW_FOCUS_IN or what == NOTIFICATION_WM_MOUSE_ENTER:
		queue_redraw()
	elif what == NOTIFICATION_VISIBILITY_CHANGED and not is_visible_in_tree():
		_left_down = false
