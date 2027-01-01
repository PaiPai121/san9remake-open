extends CanvasLayer
## Shared original full-screen information chrome and right-hand entity list.

signal closed

const MessagePool = preload("res://core/data/message_pool.gd")
const CampaignButton := preload("res://presentation/hud/campaign_button.gd")
const Art = preload("res://presentation/menu/menu_art.gd")
const Scrollbar = preload("res://presentation/menu/sortie_target_scroll.gd")

var active: bool:
	get: return _root.visible

var _body: Control
var _root := Control.new()
var _detail: Control
var _art := Art.new()
var _font: OriginalFont
var _layout: Dictionary
var _state: GameState
var _ids: Array[int] = []
var _selected := 0
var _offset := 0
var _hover := -1
var _pressed := -1
var _names: Array[Texture2D] = []
var _card: Array[Dictionary] = []
var _row_highlights: Array[Texture2D] = []
var _scroll: Control
var _previous: TextureButton
var _following: TextureButton
var _close: TextureButton


func setup(font: OriginalFont) -> void:
	layer = 41
	_font = font
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_STOP
	_root.gui_input.connect(_input_detail)
	_root.mouse_exited.connect(func() -> void:
		if _hover >= 0:
			_hover = -1
			_detail.queue_redraw())
	_root.hide()
	add_child(_root)
	_body = MapView.WindowPlayback.centered_content(_root)


func _open_card(state: GameState, id: int, ordered_ids: Array[int], profile: Dictionary) -> Error:
	_state = state
	if _layout.is_empty():
		var error := _art.bitmaps.load_bundle()
		if error != OK:
			return error
		error = MessagePool.ensure_loaded()
		if error != OK:
			return error
		_layout = profile
		error = _build_layout()
		if error != OK:
			return error
	_ids = ordered_ids
	_names.clear()
	_names.resize(_ids.size())
	_selected = _ids.find(id)
	var count := int(_layout["list_rows"])
	var maximum := maxi(0, _ids.size() - count)
	_offset = clampi(_selected - count + 1, 0, maximum)
	_scroll.setup(maximum, _offset, count * int(_layout["list_spacing"]) - 2, count)
	# Short lists draw no track, but still cancel row presses on drag or resize.
	_scroll.mouse_filter = Control.MOUSE_FILTER_PASS if maximum > 0 else Control.MOUSE_FILTER_IGNORE
	_hover = -1
	_pressed = -1
	_refresh_item()
	_root.show()
	_close.grab_focus()
	return OK


func _build_layout() -> Error:
	_add_image(_art.graphic(_layout["background"], [], true), Vector2i.ZERO)
	var error := _build_card_frame()
	if error != OK:
		return error
	_add_image(_art.graphic(_layout["list_frame"]), _point(_layout["list_frame_position"]))
	for frame in [1, 2]:
		_row_highlights.append(ImageTexture.create_from_image(_art.strip([290, 291, 292], int(_layout["list_width"]), frame, 4, true)))
	var hint: PackedByteArray = MessagePool.source.literal_message(_layout["help_message"])["display_bytes"]
	var help := _caption(_trim(hint), 16, 7, 0)
	var strip := _art.strip([165, 166, 167], help.get_width() + 118)
	var origin := Vector2i(512 - strip.get_width() / 2, 736)
	_add_image(strip, origin)
	_add_texture(help, origin + Vector2i(59, 7))
	_detail = Control.new()
	_detail.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_detail.draw.connect(_draw_detail)
	_body.add_child(_detail)
	_scroll = Scrollbar.new()
	_scroll.swipe_width = int(_layout["list_width"]) + 4
	_scroll.position = _point(_layout["list_position"]) + Vector2i(_scroll.swipe_width, 0)
	_body.add_child(_scroll)
	_scroll.changed.connect(func(value: int) -> void:
		_offset = value
		_pressed = -1
		_hover = -1
		_detail.queue_redraw())
	_previous = _button(_layout["previous"], func() -> void: _move(-1))
	_following = _button(_layout["following"], func() -> void: _move(1))
	_close = _button(_layout["close"], _dismiss)
	return OK


func _build_card_frame() -> Error:
	return OK


func _build_selected_card(_id: int) -> void:
	pass


func _item_name(_id: int) -> PackedByteArray:
	return PackedByteArray()


func _refresh_item() -> void:
	_card.clear()
	_build_selected_card(_ids[_selected])
	_previous.disabled = _selected == 0
	_following.disabled = _selected == _ids.size() - 1
	_detail.queue_redraw()


func _center(raw: PackedByteArray, font_size: int, at: Vector2i, size: Vector2i) -> void:
	if not raw.is_empty():
		var label := _caption(raw, font_size, 7, 0)
		_card.append({"texture": label, "at": at + (size - Vector2i(label.get_size())) / 2})


func _draw_detail() -> void:
	for item: Dictionary in _card:
		_detail.draw_texture(item["texture"], item["at"])
	var origin := _point(_layout["list_position"])
	for slot in mini(int(_layout["list_rows"]), _names.size() - _offset):
		var index := slot + _offset
		if _names[index] == null:
			_names[index] = _caption(_item_name(_ids[index]), 16, 7, 0)
		var label := _names[index]
		var at := origin + Vector2i((int(_layout["list_width"]) - label.get_width()) / 2, slot * int(_layout["list_spacing"]) + 1)
		if index == _hover:
			_detail.draw_texture(_row_highlights[int(index == _pressed)], origin + Vector2i(0, slot * int(_layout["list_spacing"])))
			if index == _pressed:
				at += Vector2i(2, 2)
		_detail.draw_texture(label, at)


func _notification(what: int) -> void:
	if what in [NOTIFICATION_WM_WINDOW_FOCUS_OUT, NOTIFICATION_WM_MOUSE_EXIT, NOTIFICATION_PAUSED]:
		if _pressed >= 0 or _hover >= 0:
			_pressed = -1
			_hover = -1
			_detail.queue_redraw()


func _input_detail(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		var at := _item_at(event.position)
		if at != _hover:
			_hover = at
			_detail.queue_redraw()
	elif event is InputEventMouseButton:
		if event.is_canceled():
			_pressed = -1
			_hover = -1
			_detail.queue_redraw()
		elif event.button_index == MOUSE_BUTTON_RIGHT and not event.pressed:
			_dismiss()
		elif event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			_scroll._set_value(_offset + (-1 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1))
			_hover = _item_at(event.position)
			_detail.queue_redraw()
		elif event.button_index == MOUSE_BUTTON_LEFT:
			var index := _item_at(event.position)
			_hover = index
			if event.pressed:
				_pressed = index
				_detail.queue_redraw()
			else:
				if index >= 0 and index == _pressed:
					_move(index - _selected)
				_pressed = -1
				_detail.queue_redraw()


func _item_at(point: Vector2) -> int:
	var local := Vector2i(point - _body.position) - _point(_layout["list_position"])
	var slot := local.y / int(_layout["list_spacing"])
	if local.x >= 0 and local.x < int(_layout["list_width"]) and local.y >= 0 and slot < int(_layout["list_rows"]):
		return slot + _offset if slot + _offset < _ids.size() else -1
	return -1


func _move(amount: int) -> void:
	_pressed = -1
	_selected = clampi(_selected + amount, 0, _ids.size() - 1)
	var last := _offset + int(_layout["list_rows"]) - 1
	if _selected < _offset or _selected > last:
		_scroll._set_value(_selected if _selected < _offset else _offset + _selected - last)
	_refresh_item()


func _input(event: InputEvent) -> void:
	# Handle list navigation before Godot moves focus between the card buttons.
	if not active or not event is InputEventKey or not event.pressed:
		return
	if event.keycode in [KEY_UP, KEY_DOWN]:
		_move(-1 if event.keycode == KEY_UP else 1)
		get_viewport().set_input_as_handled()


func _unhandled_key_input(event: InputEvent) -> void:
	if active and event.keycode == KEY_ESCAPE and not event.pressed:
		_dismiss()
		get_viewport().set_input_as_handled()


func _dismiss() -> void:
	_scroll.cancel_repeat()
	_root.hide()
	closed.emit()


func _button(spec: Dictionary, press: Callable) -> TextureButton:
	var strip := _art.graphic(int(spec["graphic"]))
	var size := Vector2i(strip.get_width() / 4, strip.get_height())
	var images: Array[Texture2D] = []
	for index in 4:
		var graphic := strip.get_region(Rect2i(index * size.x, 0, size.x, size.y))
		if spec.has("caption"):
			var label := _font.render(String(spec["caption"]).hex_decode(), 24, 7, 0)
			graphic.blend_rect(label, Rect2i(Vector2i.ZERO, label.get_size()), (size - label.get_size()) / 2)
		if spec.has("plate"):
			var plate := _art.graphic(int(spec["plate"])).duplicate() as Image
			plate.blend_rect(graphic, Rect2i(Vector2i.ZERO, size), (plate.get_size() - size) / 2)
			graphic = plate
		images.append(ImageTexture.create_from_image(graphic))
	var button := CampaignButton.new()
	button.mouse_filter = Control.MOUSE_FILTER_PASS
	button.position = _point(spec["position"])
	button.texture_normal = images[0]
	button.texture_hover = images[1]
	button.texture_focused = images[1]
	button.texture_pressed = images[2]
	button.texture_disabled = images[3]
	button.activated.connect(press.unbind(1))
	_body.add_child(button)
	return button


func _add_image(image: Image, at: Vector2i) -> void:
	_add_texture(ImageTexture.create_from_image(image), at)


func _add_texture(texture: Texture2D, at: Vector2i) -> void:
	var picture := TextureRect.new()
	picture.texture = texture
	picture.position = at
	picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_body.add_child(picture)


func _caption(raw: PackedByteArray, font_size: int, style: int, outline := -1) -> Texture2D:
	return ImageTexture.create_from_image(_font.render(raw, font_size, style, outline))


static func _point(row: Array) -> Vector2i:
	return Vector2i(int(row[0]), int(row[1]))


static func _trim(raw: PackedByteArray) -> PackedByteArray:
	var end := raw.find(0)
	return raw if end < 0 else raw.slice(0, end)


static func _lines(raw: PackedByteArray, width: int) -> Array[PackedByteArray]:
	var rows: Array[PackedByteArray] = []
	var start := 0
	var end := 0
	while end < raw.size():
		var lead := raw[end]
		var length := 2 if lead >= 0xa1 and lead <= 0xfa else 1
		if lead == 10 or end - start + length > width:
			rows.append(raw.slice(start, end))
			start = end + int(lead == 10)
		end += length
	if start < end:
		rows.append(raw.slice(start, end))
	return rows
