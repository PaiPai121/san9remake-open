extends Control
## Original 120x80 composition card, with source name and tactic lettering.

signal drag_started
signal drag_moved
signal drag_cleared
signal drag_finished
signal tactic_requested

const ART := "res://imported/sortie/formation/%d.png"
const TAP_SLOP := 12.0
const DOUBLE_TAP_MS := 350

var _font: OriginalFont
var _background := TextureRect.new()
var _text_layers: Dictionary[bool, Control] = {}
var _name_bytes := PackedByteArray()
var _tactic_bytes := PackedByteArray()
var _atlas := AtlasTexture.new()
var _backgrounds: Dictionary = {}
var _dragging := false
var _drag_origin: Vector2
var _grab_offset: Vector2
var _tap_candidate := false
var _pressed_ms: int
var _last_tap_ms := -DOUBLE_TAP_MS
var _last_tap_at: Vector2


func _ready() -> void:
	get_viewport().size_changed.connect(_cancel_drag)


func _notification(what: int) -> void:
	if what in [NOTIFICATION_WM_WINDOW_FOCUS_OUT, NOTIFICATION_WM_MOUSE_EXIT, NOTIFICATION_PAUSED]:
		_cancel_drag()


func _cancel_drag() -> void:
	_last_tap_ms = -DOUBLE_TAP_MS
	if _dragging:
		_dragging = false
		position = _drag_origin
		drag_cleared.emit()


func setup(font: OriginalFont) -> void:
	_font = font
	size = Vector2(120, 80)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_background)
	_background.texture = _atlas
	mouse_entered.connect(_highlight.bind(true))
	mouse_exited.connect(_highlight.bind(false))


func _gui_input(event: InputEvent) -> void:
	if _dragging and event is InputEventMouse and not get_viewport_rect().has_point(get_global_transform_with_canvas() * event.position):
		_cancel_drag()
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.is_canceled():
			_cancel_drag()
		elif event.pressed:
			if event.double_click and event.device != InputEvent.DEVICE_ID_EMULATION:
				tactic_requested.emit()
			else:
				_drag_origin = position
				_grab_offset = event.position
				_tap_candidate = event.device == InputEvent.DEVICE_ID_EMULATION
				_pressed_ms = Time.get_ticks_msec()
				_dragging = true
				drag_started.emit()
		elif _dragging:
			# The final touch position may arrive without a matching motion.
			position += event.position - _grab_offset
			_dragging = false
			drag_cleared.emit()
			if _tap_candidate and position.distance_to(_drag_origin) <= TAP_SLOP:
				position = _drag_origin
				var now := Time.get_ticks_msec()
				if now - _last_tap_ms < DOUBLE_TAP_MS and _last_tap_at.distance_to(_grab_offset) <= TAP_SLOP:
					_last_tap_ms = -DOUBLE_TAP_MS
					tactic_requested.emit()
				else:
					_last_tap_ms = _pressed_ms
					_last_tap_at = _grab_offset
			else:
				_last_tap_ms = -DOUBLE_TAP_MS
				drag_finished.emit()
		accept_event()
	elif event is InputEventMouseMotion and _dragging:
		position += event.position - _grab_offset
		drag_moved.emit()
		if position.distance_to(_drag_origin) > TAP_SLOP:
			_tap_candidate = false
		accept_event()


func show_person(person: GameState.Person, tactic_name: PackedByteArray, commander: bool, highlighted: bool) -> void:
	var graphic := 967 if commander else 966
	if not _backgrounds.has(graphic):
		_backgrounds[graphic] = OriginalImage.load_keyed_texture(ART % graphic)
	_atlas.atlas = _backgrounds[graphic]
	var name := person.surname_code + person.given_name_code
	if _name_bytes != name or _tactic_bytes != tactic_name:
		for old: Control in _text_layers.values():
			old.hide()
			old.queue_free()
		_text_layers.clear()
		_name_bytes = name
		_tactic_bytes = tactic_name
	_highlight(highlighted)


func _highlight(highlighted: bool) -> void:
	_atlas.region = Rect2(120 if highlighted else 0, 0, 120, 80)
	if _text_layers.has(not highlighted):
		_text_layers[not highlighted].hide()
	if _text_layers.has(highlighted):
		_text_layers[highlighted].show()
		return
	var layer := Control.new()
	layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(layer)
	_text_layers[highlighted] = layer
	var name := _name_bytes
	var end := name.find(0)
	if end >= 0:
		name = name.slice(0, end)
	var style := 7 if highlighted else 13
	var outline := 4 if highlighted else 0
	if not name.is_empty():
		_add_text(layer, name, Rect2i(4, 40, 112, 32), style, outline)
	if not _tactic_bytes.is_empty():
		_add_text(layer, _tactic_bytes, Rect2i(4, 12, 112, 28), style, outline)


func _add_text(layer: Control, text: PackedByteArray, bounds: Rect2i, style: int, outline: int) -> void:
	var node := TextureRect.new()
	var size := 24
	if _font.measure(text, size) + 2 > bounds.size.x:
		size = 16
	if _font.measure(text, size) + 2 > bounds.size.x:
		size = 12
	var image := _font.render(text, size, style, outline)
	if image.get_width() > bounds.size.x:
		image.resize(bounds.size.x, image.get_height(), Image.INTERPOLATE_BILINEAR)
	node.texture = ImageTexture.create_from_image(image)
	node.position = Vector2(bounds.position + (bounds.size - image.get_size()) / 2)
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(node)
