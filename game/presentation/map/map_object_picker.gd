extends CanvasLayer
## Resolves overlapping map objects before opening their commands or information.

signal hovered(site: int)

const Art := preload("res://presentation/menu/menu_art.gd")
const BORDER := [475, 476, 477, 478, 479, 480, 481, 482, 483]
const ROW_ART := [484, 485, 486]
const PADDING := Vector2i(12, 12)
const ROW_HEIGHT := 20
const ORIGINAL_ROWS := 5
const COMPANION_SHORT_ROWS := 11
const MAX_VISIBLE_ROWS := 16
const OTHER := -1
const OTHER_NAME := "a8e4a54c" # 其他

var active: bool:
	get: return _root.visible
var _root := Control.new()
var _art := Art.new()
var _font: OriginalFont
var _colors: Array
var _state: GameState
var _ids: Array[int] = []
var _rows: Array[int] = []
var _labels: Dictionary
var _row_frames: Array[ImageTexture] = []
var _frame: ImageTexture
var _position: Vector2i
var _at: Vector2
var _offset := 0
var _visible := 0
var _width := 96
var _hover := -1
var _pressed := -1
var _held_key := KEY_NONE
var _pointer_down := false
var _swipe := preload("res://presentation/menu/list_swipe.gd").new()
var _selected := Callable()


func setup(font: OriginalFont, colors: Array) -> void:
	get_viewport().size_changed.connect(_resize_picker)
	_root.visibility_changed.connect(func() -> void: _swipe.track_visibility(_root.is_visible_in_tree()))
	_font = font
	_colors = colors
	layer = 46
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_STOP
	_root.focus_mode = Control.FOCUS_ALL
	_root.gui_input.connect(_input_picker)
	_root.draw.connect(_draw_picker)
	add_child(_root)
	_root.hide()


func open(state: GameState, candidates: Array[int], point: Vector2, choose: Callable, compact_rows := 0) -> Error:
	if _row_frames.is_empty():
		var error := _art.bitmaps.load_bundle()
		if error != OK:
			return error
	_state = state
	_ids.assign(candidates)
	_at = point
	_selected = choose
	_layout(compact_rows)
	_root.show()
	_root.grab_focus()
	return OK


func close() -> void:
	_cancel_press()
	_root.hide()
	_state = null
	_selected = Callable()
	hovered.emit(-1)


func _layout(compact_rows: int) -> void:
	_rows.assign(_ids.slice(0, compact_rows) if compact_rows > 0 else _ids)
	if compact_rows > 0 and _ids.size() > compact_rows:
		_rows.append(OTHER)
	_offset = 0
	_visible = mini(_rows.size(), MAX_VISIBLE_ROWS)
	_hover = -1
	_cancel_press()
	_labels.clear()
	_width = 96
	for id: int in _rows:
		var text := _name(id)
		_width = maxi(_width, 18 + _font.measure(text, 16))
		_labels[id] = [ImageTexture.create_from_image(_font.render(text, 16, 7, 0)),
			ImageTexture.create_from_image(_font.render(text, 16, 6, 12))]
	_row_frames.clear()
	for index in 3:
		_row_frames.append(ImageTexture.create_from_image(_art.strip(ROW_ART, _width, index, 4, true)))
	var extent := Vector2i(_width, _visible * ROW_HEIGHT) + 2 * PADDING
	_frame = ImageTexture.create_from_image(_art.frame(BORDER, extent, true))
	_place_frame()
	_root.queue_redraw()


func _place_frame() -> void:
	var limit := Vector2i(get_viewport().get_visible_rect().size.x, 736)
	_position = Vector2i(_at).clamp(Vector2i.ZERO, limit - Vector2i(_frame.get_size()))


func _resize_picker() -> void:
	if active:
		_cancel_gesture()
		_place_frame()


func _exit_tree() -> void:
	_swipe.track_visibility(false)


func _name(id: int) -> PackedByteArray:
	if id == OTHER:
		return OTHER_NAME.hex_decode()
	if id < 250:
		return _state.building(id).name_code
	var commander: GameState.Person = _state.persons[_state.armies[id].officers[0]]
	return commander.surname_code + commander.given_name_code + "b6a4".hex_decode() # 隊


func _draw_picker() -> void:
	if not active:
		return
	_root.draw_texture(_frame, Vector2(_position))
	for index in _visible:
		var row := _offset + index
		var id := _rows[row]
		var at := Vector2(_position + PADDING + Vector2i(0, index * ROW_HEIGHT))
		var highlighted := row == _hover
		var frame := 2 if highlighted and row == _pressed else int(highlighted)
		_root.draw_texture(_row_frames[frame], at)
		_root.draw_texture(_labels[id][int(highlighted)], at + Vector2(16, 1))
		if id == OTHER:
			continue
		var item: RefCounted = _state.armies[id] if id >= 250 else _state.building(id)
		var force: GameState.Force = _state.forces.get(item.owner)
		var colors: Array = _colors[force.color + 1 if force != null else 0]
		_root.draw_rect(Rect2(at + Vector2(2, 4), Vector2(12, 12)), Color.BLACK)
		_root.draw_rect(Rect2(at + Vector2(3, 5), Vector2(10, 10)), MainHud._color(colors))


func _cancel_press() -> void:
	_pressed = -1
	_held_key = KEY_NONE
	_pointer_down = false
	_swipe.cancel()


func _cancel_gesture() -> void:
	if not active:
		return
	_cancel_press()
	_set_hover(-1)
	_root.queue_redraw()


func _notification(what: int) -> void:
	if what in [NOTIFICATION_WM_WINDOW_FOCUS_OUT, NOTIFICATION_PAUSED] or (what == NOTIFICATION_WM_MOUSE_EXIT and _held_key == KEY_NONE):
		_cancel_gesture()


func _input_picker(event: InputEvent) -> void:
	if not active:
		return
	var viewport := get_viewport().get_visible_rect()
	if event is InputEventScreenTouch and event.pressed:
		if _swipe.active():
			_cancel_gesture()
		elif _pointer_down and _pressed >= 0:
			_swipe.begin(event, _offset)
	elif _swipe.active():
		var next := _swipe.update(event, ROW_HEIGHT, _offset, _rows.size() - _visible, viewport)
		if next >= 0:
			_pointer_down = false
			_pressed = -1
			_offset = next
			_set_hover(-1)
	if event is InputEventMouseMotion:
		if (_pointer_down or _swipe.active()) and not viewport.has_point(event.position):
			_cancel_press()
		_set_hover(_row_at(event.position))
	elif event is InputEventMouseButton:
		if event.is_canceled() or not viewport.has_point(event.position):
			_cancel_gesture()
		elif event.button_index == MOUSE_BUTTON_RIGHT and not event.pressed:
			close()
		elif event.button_index == MOUSE_BUTTON_LEFT:
			var row := _row_at(event.position)
			if event.pressed:
				_cancel_press()
				_pointer_down = true
				_pressed = row
			elif _pointer_down:
				var same_row := row == _pressed and row >= 0
				_cancel_press()
				if same_row:
					_choose(row)
				elif not Rect2(Vector2(_position), _frame.get_size()).has_point(event.position):
					close()
		elif event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			_cancel_press()
			_scroll(1 if event.button_index == MOUSE_BUTTON_WHEEL_DOWN else -1)
			_set_hover(_row_at(event.position))
	elif event is InputEventKey:
		if event.keycode in [KEY_UP, KEY_DOWN]:
			# Ignore repeats inherited from a close-up or a previous picker.
			if not event.pressed or event.is_canceled():
				if _held_key == event.keycode:
					_held_key = KEY_NONE
			elif not event.echo or _held_key == event.keycode:
				_cancel_press()
				_held_key = event.keycode
				var row := clampi(_hover + (1 if event.keycode == KEY_DOWN else -1), 0, _rows.size() - 1)
				_offset = clampi(_offset, maxi(0, row - _visible + 1), mini(row, _rows.size() - _visible))
				_set_hover(row)
		elif event.keycode in [KEY_ESCAPE, KEY_ENTER, KEY_KP_ENTER] and not event.echo:
			if event.is_canceled():
				_cancel_press()
			elif event.pressed:
				_cancel_press()
				_held_key = event.keycode
				_pressed = -1 if event.keycode == KEY_ESCAPE else _hover
			elif _held_key == event.keycode:
				var same_row := _hover == _pressed and _hover >= 0
				_cancel_press()
				if event.keycode == KEY_ESCAPE:
					close()
				elif same_row:
					_choose(_hover)
	_root.queue_redraw()
	_root.accept_event()


func _row_at(point: Vector2) -> int:
	var local := Vector2i(point) - _position - PADDING
	return _offset + local.y / ROW_HEIGHT if Rect2i(0, 0, _width, _visible * ROW_HEIGHT).has_point(local) else -1


func _scroll(rows: int) -> void:
	_offset = clampi(_offset + rows, 0, _rows.size() - _visible)


func _set_hover(row: int) -> void:
	if _hover == row:
		return
	_hover = row
	hovered.emit(_rows[row] if row >= 0 else -1)


func _choose(row: int) -> void:
	var id := _rows[row]
	if id == OTHER:
		_layout(0)
		return
	var choose := _selected
	close()
	choose.call(id)
