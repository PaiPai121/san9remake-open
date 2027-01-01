extends "res://presentation/menu/ordinary_message.gd"
## Original two-choice confirmation used by diplomatic sortie warnings.

signal answered(accepted: bool)

const BUTTON_DIR := "res://imported/sortie/"
const CampaignButton := preload("res://presentation/hud/campaign_button.gd")
var _buttons: Array[TextureButton] = []
var _focus := 0
var _drag_offset := Vector2i(-1, -1)
var _imperial_buttons: Array[Array] = []
var _standard_frames: Dictionary[Vector2i, Texture2D] = {}


func setup(font: OriginalFont) -> void:
	super.setup(font)
	layer = 60
	for index in 2:
		var button := CampaignButton.new()
		button.texture_normal = _button_texture(index, 0)
		button.texture_hover = _button_texture(index, 1)
		button.texture_pressed = _button_texture(index, 2)
		_root.add_child(button)
		button.mouse_entered.connect(func() -> void: _set_focus(index))
		button.activated.connect(func(_at: Vector2) -> void: _answer(index == 0))
		_buttons.append(button)


func open_question(text: PackedByteArray) -> bool:
	var measured := _measure(text)
	if measured.is_empty() or int(measured[1]) < 1:
		return false
	var text_size := Vector2i(int(measured[0]) * 12, int(measured[1]) * 24)
	var span := 200
	var content := Vector2i(maxi(text_size.x, span), text_size.y + 56)
	var origin := (Vector2i(1024, 768) - content) / 2
	_frame_size = Vector2i(((content.x - 80 + 23) / 24 + 8) * 24, ((content.y - 32 + 23) / 24) * 24 + 112)
	_base = (Vector2i(1024, 768) - _frame_size) / 2
	var delta := _base - (origin - Vector2i(56, 40))
	var text_offset := (span - text_size.x) / 2 if text_size.x <= span else 0
	_text_rect = Rect2i(origin + Vector2i(text_offset, 0) + delta, text_size)
	var button_x := origin.x + 4 + ((text_size.x - span) / 2 if text_size.x > span else 0) + delta.x
	for index in 2:
		_buttons[index].position = Vector2(button_x + index * 108, origin.y + text_size.y + 16 + delta.y)
	_pages.assign([text])
	_page = 0
	if not _layout_page():
		return false
	_imperial_buttons.clear()
	_open_buttons()
	return true


func open_imperial_choice(text: PackedByteArray) -> bool:
	return open_vertical_choice(text)


func open_vertical_choice(text: PackedByteArray, captions: Array = []) -> bool:
	var measured := _measure(text)
	if measured.is_empty():
		return false
	var art: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(DIR + "imperial_choice.json"))
	var labels: Array = art["captions"] if captions.is_empty() else captions
	var text_size := Vector2i(int(measured[0]) * 12, int(measured[1]) * 24)
	var content := Vector2i(maxi(text_size.x, 144), text_size.y + 96)
	var origin := (Vector2i(1024, 768) - content) / 2
	_text_rect = Rect2i(origin, text_size)
	_base = origin - Vector2i(96, 56)
	_frame_size = Vector2i((content.x + 23) / 24 * 24 + 192, (content.y + 23) / 24 * 24 + 112)
	_pages.assign([text])
	_page = 0
	if not _layout_page():
		return false
	_imperial_buttons.clear()
	var strips: Array[Image] = []
	for graphic in [386, 387, 388]:
		strips.append(OriginalImage.load_png(art["graphics"][str(graphic)]["path"]))
	for index in _buttons.size():
		var caption := String(labels[index]).hex_decode().slice(0, 4)
		var images: Array[Texture2D] = []
		for frame in 3:
			images.append(_choice_button(strips, caption, content.x, frame))
		_imperial_buttons.append(images)
		_buttons[index].position = origin + Vector2i(0, text_size.y + 16 + 40 * index)
	_open_buttons()
	return true


func _choice_button(strips: Array[Image], caption: PackedByteArray, width: int, frame: int) -> Texture2D:
	var image := Image.create_empty(width, 40, false, Image.FORMAT_RGBA8)
	var left := Rect2i(48 * frame, 0, 48, 32)
	var middle := Rect2i(24 * frame, 0, 24, 32)
	image.blit_rect(strips[0], left, Vector2i(0, 4))
	for x in range(48, width - 48, 24):
		middle.size.x = mini(24, width - 48 - x)
		image.blit_rect(strips[1], middle, Vector2i(x, 4))
	image.blit_rect(strips[2], left, Vector2i(width - 48, 4))
	var glyphs := _font.render(caption, 24, 7, 10 if frame == 2 else 0)
	var offset := Vector2i(width - glyphs.get_width(), 40 - glyphs.get_height()) / 2
	if frame == 2:
		offset += Vector2i(2, 2)
	image.blend_rect(glyphs, Rect2i(Vector2i.ZERO, glyphs.get_size()), offset)
	return ImageTexture.create_from_image(image)


func _open_buttons() -> void:
	for index in _buttons.size():
		_buttons[index].texture_hover = _button_texture(index, 1)
		_buttons[index].texture_pressed = _button_texture(index, 2)
	_drag_offset = Vector2i(-1, -1)
	_set_focus(0)
	for button in _buttons:
		button.reset_size()
	_root.show()
	if _root.is_inside_tree():
		_root.grab_focus()
	_root.queue_redraw()


func _process(_delta: float) -> void:
	pass


func _on_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode in [KEY_LEFT, KEY_RIGHT, KEY_UP, KEY_DOWN, KEY_TAB]:
			_set_focus(1 - _focus)
			_root.accept_event()
		elif event.keycode in [KEY_ENTER, KEY_KP_ENTER]:
			_answer(_focus == 0)
			_root.accept_event()
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed and not event.is_canceled() and Rect2i(_base, _frame_size).has_point(Vector2i(event.position)):
			_drag_offset = Vector2i(event.position) - _base
		elif not event.pressed:
			_drag_offset = Vector2i(-1, -1)


func _cancel_mouse_presses() -> void:
	super._cancel_mouse_presses()
	_drag_offset = Vector2i(-1, -1)
	if _root.visible:
		_move_frame(_base)


func _notification(what: int) -> void:
	if what in [NOTIFICATION_WM_WINDOW_FOCUS_OUT, NOTIFICATION_WM_MOUSE_EXIT, NOTIFICATION_PAUSED]:
		_drag_offset = Vector2i(-1, -1)


func _input(event: InputEvent) -> void:
	if not _root.visible or _drag_offset.x < 0:
		return
	var offset := _drag_offset
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed:
		_drag_offset = Vector2i(-1, -1)
		if event.device != InputEvent.DEVICE_ID_EMULATION or event.is_canceled() \
				or not get_viewport().get_visible_rect().has_point(event.position):
			return
	elif not event is InputEventMouseMotion:
		return
	var local: Vector2 = _root.get_global_transform_with_canvas().affine_inverse() * event.position
	_move_frame(Vector2i(local) - offset)


func _move_frame(origin: Vector2i) -> void:
	# Artwork stays centered. A dragged frame can use either margin until
	# a narrower viewport brings it back within reach.
	var margin := floori((get_viewport().get_visible_rect().size.x - 1024) / 2) if is_inside_tree() else 0
	var next := origin.clamp(Vector2i(-margin, 0), Vector2i(1024 + margin, 768) - _frame_size)
	var delta := next - _base
	if delta == Vector2i.ZERO:
		return
	_base = next
	_text_rect.position += delta
	for button in _buttons:
		button.position += Vector2(delta)
	_root.queue_redraw()


func _draw_content() -> void:
	var columns := (_frame_size.x - 192) / 24
	var rows := (_frame_size.y - 112) / 24
	for row in 3:
		var row_count := rows if row == 1 else 1
		var y := 56 if row == 1 else (_frame_size.y - 56 if row == 2 else 0)
		for line in row_count:
			for column in 3:
				var count := columns if column == 1 else 1
				var x := 96 if column == 1 else (_frame_size.x - 96 if column == 2 else 0)
				for tile in count:
					_root.draw_texture(_texture(FRAME[row][column]), Vector2(_base + Vector2i(x + tile * 24, y + line * 24)))
	for glyph: Dictionary in _glyphs:
		_root.draw_texture(glyph["texture"], Vector2(_text_rect.position + glyph["position"]))


func _set_focus(index: int) -> void:
	_focus = index
	for i in _buttons.size():
		_buttons[i].texture_normal = _button_texture(i, 1 if i == _focus else 0)


func _answer(accepted: bool) -> void:
	_drag_offset = Vector2i(-1, -1)
	_root.hide()
	answered.emit(accepted)


func _button_texture(index: int, state: int) -> Texture2D:
	if not _imperial_buttons.is_empty():
		return _imperial_buttons[index][state]
	var key := Vector2i(index, state)
	if not _standard_frames.has(key):
		_standard_frames[key] = ImageTexture.create_from_image(OriginalImage.load_png(BUTTON_DIR + "target_confirm_%d_%d.png" % [index, state]))
	return _standard_frames[key]
