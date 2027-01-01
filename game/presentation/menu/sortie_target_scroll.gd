extends Control
## The target list's original 16-pixel scrollbar, assembled from its source parts.

signal changed(value: int)

const DIR := "res://imported/sortie/"
var composed_track: Texture2D
var swipe_width := 0:
	set(width):
		swipe_width = width
		_sync_swipe_input()
var _swipe := preload("res://presentation/menu/list_swipe.gd").new()
var maximum := 0
var value := 0
var _height := 360
var _visible_rows := 15
static var _parts: Array[Texture2D] = []
static var _arrows: Array = []
var _action := 0
var _drag_offset := 0
var _held_at := 0


func _ready() -> void:
	get_viewport().size_changed.connect(_cancel_gesture)


func _enter_tree() -> void:
	_sync_swipe_input()


func _exit_tree() -> void:
	_sync_swipe_input(true)


func _sync_swipe_input(leaving := false) -> void:
	_swipe.track_visibility(not leaving and swipe_width > 0 and is_visible_in_tree())


func _cancel_gesture() -> void:
	if _action != 0:
		cancel_repeat()
	if _swipe.active():
		_swipe.cancel()
		# Clear the pressed row without scrolling to a new position.
		changed.emit(value)


func setup(maximum_value: int, initial: int, height := 360, visible_rows := 15) -> void:
	maximum = maximum_value
	value = initial
	_height = height
	_visible_rows = visible_rows
	size = Vector2(16, _height)
	# Short lists still need to cancel a tap after a swipe. Their invisible
	# scrollbar must not intercept clicks or calculate a zero-range thumb.
	mouse_filter = Control.MOUSE_FILTER_STOP if maximum > 0 else Control.MOUSE_FILTER_IGNORE
	_action = 0
	if maximum > 0 and _parts.is_empty():
		for index in 5:
			_parts.append(_texture("target_scroll_%d_0.png" % index))
		for index in [2, 3]:
			_arrows.append([_parts[index], _texture("target_scroll_%d_2.png" % index)])
	queue_redraw()


func _draw() -> void:
	if maximum <= 0:
		return
	if composed_track != null:
		draw_texture(composed_track, Vector2.ZERO)
		if _action in [1, 2]:
			draw_texture(_arrows[_action - 1][1], Vector2(0, 0 if _action == 1 else _height - 16))
		return
	var track := _parts[0]
	draw_texture(track, Vector2.ZERO)
	if _height > track.get_height():
		var extension := _height - track.get_height()
		draw_texture_rect_region(track, Rect2(0, track.get_height() - 24, 16, extension + 24), Rect2(0, 16, 16, extension + 24))
	draw_texture(_parts[1], Vector2(0, _height - 24))
	draw_texture(_arrows[0][int(_action == 1)], Vector2.ZERO)
	draw_texture(_arrows[1][int(_action == 2)], Vector2(0, _height - 16))
	var thumb := _thumb_height()
	var y := maxi(18, _thumb_top())
	var image: Texture2D = _parts[4]
	draw_texture_rect_region(image, Rect2(0, y, 16, 8), Rect2(0, 0, 16, 8))
	var remaining := thumb - 16
	var offset := 0
	while offset < remaining:
		var count := mini(16, remaining - offset)
		draw_texture_rect_region(image, Rect2(0, y + 8 + offset, 16, count), Rect2(0, 8, 16, count))
		offset += count
	draw_texture_rect_region(image, Rect2(0, y + thumb - 8, 16, 8), Rect2(0, 24, 16, 8))


func _notification(what: int) -> void:
	if what == NOTIFICATION_VISIBILITY_CHANGED:
		_sync_swipe_input()
	if what in [NOTIFICATION_WM_WINDOW_FOCUS_OUT, NOTIFICATION_WM_MOUSE_EXIT, NOTIFICATION_PAUSED] \
			or (what == NOTIFICATION_VISIBILITY_CHANGED and not is_visible_in_tree()):
		_swipe.cancel()
		if _action != 0:
			cancel_repeat()


func _input(event: InputEvent) -> void:
	if swipe_width == 0 or not is_visible_in_tree():
		return
	if event is InputEventScreenTouch and event.pressed:
		if _swipe.active():
			_cancel_gesture()
			return
		var local := get_global_transform_with_canvas().affine_inverse() * Vector2(event.position)
		if Rect2(-swipe_width, 0, swipe_width, _height).has_point(local):
			_swipe.begin(event, value)
		return
	if not _swipe.active():
		return
	var next := _swipe.update(event, float(_height) / _visible_rows, value, maximum, get_viewport_rect())
	if next == value:
		changed.emit(value)
	elif next >= 0:
		_set_value(next)


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if not event.pressed or event.is_canceled():
			if _action == 3 and event.device == InputEvent.DEVICE_ID_EMULATION and not event.is_canceled() \
					and get_viewport_rect().has_point(get_global_transform_with_canvas() * event.position):
				_drag_thumb(int(event.position.y))
			cancel_repeat()
			return
		var y := int(event.position.y)
		var top := _thumb_top()
		if y <= 16:
			_action = 1
			_set_value(value - 1)
		elif y >= _height - 16:
			_action = 2
			_set_value(value + 1)
		elif y >= top and y <= top + _thumb_height():
			_action = 3
			_drag_offset = y - top
		elif y < top:
			_set_value(value - _visible_rows)
		else:
			_set_value(value + _visible_rows)
		_held_at = Time.get_ticks_msec()
		queue_redraw()
	elif event is InputEventMouseMotion and _action == 3:
		_drag_thumb(int(event.position.y))


func _drag_thumb(y: int) -> void:
	var top := y - _drag_offset
	if top != _thumb_top():
		var travel := _height - _thumb_height() - 32
		_set_value((top - 16) * maximum / travel)


func _process(_delta: float) -> void:
	if _action in [1, 2] and Time.get_ticks_msec() - _held_at >= 200:
		_set_value(value + (-1 if _action == 1 else 1))


func _set_value(next: int) -> void:
	next = clampi(next, 0, maximum)
	if next != value:
		value = next
		changed.emit(value)
		queue_redraw()


func cancel_repeat() -> void:
	_action = 0
	queue_redraw()


func _thumb_height() -> int:
	return maxi(32, _visible_rows * (_height - 32) / (maximum + _visible_rows))


func _thumb_top() -> int:
	return (_height - _thumb_height() - 32) * value / maximum + 16


static func _texture(file: String) -> Texture2D:
	return ImageTexture.create_from_image(OriginalImage.load_png(DIR + file))
