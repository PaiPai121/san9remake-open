extends CanvasLayer
## Original force-panel artwork and the represented campaign's three lists.
## The turn controller owns when this panel may open and its command actions.

signal opened
signal closed
signal command_selected(command: int)
signal row_selected(tab: int, id: int)
signal unavailable

const Rows = preload("res://presentation/hud/force_panel_rows.gd")
const Estimates = preload("res://core/sim/force_estimates.gd")
const CampaignButton := preload("res://presentation/hud/campaign_button.gd")
const GamePreferences := preload("res://presentation/game_preferences.gd")
const DIR := "res://imported/hud/"

var _font: OriginalFont
var _root := Control.new()
var _header_root := Control.new()
var _header_controls: Array = []
var _header_text := {}
var _rows_root := Control.new()
var _swipe := preload("res://presentation/menu/list_swipe.gd").new()
var _scroll := Control.new()
var _model: RefCounted
var _force := -1
var _tab := 8
var _bases := {8: 0, 9: 0, 10: 0}
var _body: Array = []
var _header := {}
var _buttons := {}
var _arrows := {}
var _row_states: Array[Texture2D] = []
var _frame_parts := {}
var _slide_remaining := 0
var _slide_elapsed := 0.0
var _opening := false
var _drag_y := -1
var _drag_offset := 0


func setup(font: OriginalFont) -> void:
	_font = font
	layer = 2
	var art: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(DIR + "force-panel-art.json"))
	_root.anchor_left = 1.0
	_root.anchor_right = 1.0
	_root.anchor_bottom = 1.0
	_root.offset_left = -1024.0
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)
	_header_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_header_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_header_root)
	for part: Dictionary in art["header"]:
		var image := TextureRect.new()
		image.texture = _texture(part["file"])
		image.position = _point(part["position"])
		image.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_header_root.add_child(image)
	_header_controls = art["header_controls"]
	for control: Dictionary in _header_controls:
		var text := TextureRect.new()
		text.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_header_root.add_child(text)
		_header_text[int(control["command"])] = text
	var background := TextureRect.new()
	background.texture = _texture(art["background"])
	background.position = _point(art["position"])
	background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(background)
	_scroll.position = Vector2(992, 303)
	_scroll.size = Vector2(16, 280)
	_scroll.mouse_filter = Control.MOUSE_FILTER_PASS
	_scroll.draw.connect(_draw_scroll)
	_scroll.gui_input.connect(_scroll_input)
	_root.add_child(_scroll)
	for graphic in range(6028, 6034):
		_frame_parts[graphic] = _texture(art["frame_sources"][str(graphic)]["file"])
	for source: Dictionary in art["arrows"]:
		var button := _make_button(source)
		var command: int = source["command"]
		button.activated.connect(func(_position: Vector2) -> void: _scroll_by(-1 if command == 2300 else 1))
		_arrows[command] = button
	_rows_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_rows_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rows_root.visibility_changed.connect(func() -> void:
		_swipe.track_visibility(_rows_root.is_visible_in_tree())
		_swipe.cancel())
	_root.add_child(_rows_root)
	for file: String in art["row_states"]:
		_row_states.append(_texture(file))
	for source: Dictionary in art["buttons"]:
		var button := _make_button(source)
		var command: int = source["command"]
		button.toggle_mode = command == 1006 or command in [1008, 1009, 1010]
		button.set_pressed_no_signal(command in [1006, 1008])
		button.activated.connect(func(_position: Vector2) -> void:
			if command >= 1008:
				_select_tab(command - 1000)
			elif command == 1006:
				button.set_pressed_no_signal(true)
			else:
				command_selected.emit(command))
		_buttons[command] = button
	_root.hide()
	_header_root.hide()


func open(state: GameState, force_id: int) -> bool:
	if _root.visible:
		return false
	_model = Rows.new(state)
	_force = force_id
	_tab = 8 + GamePreferences.force_panel_tab()
	_bases = {8: 0, 9: 0, 10: 0}
	_drag_y = -1
	_refresh_tab_selection()
	if not _load_rows():
		return false
	_root.position.x = get_viewport().get_visible_rect().size.x - 1024 + 198
	_root.show()
	_refresh_header(state)
	_header_root.show()
	_rows_root.hide()
	_scroll.hide()
	for button: TextureButton in _buttons.values():
		button.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for button: TextureButton in _arrows.values():
		button.hide()
	_slide_remaining = 198
	_slide_elapsed = 0.0
	_opening = true
	return true


func close() -> void:
	if not _root.visible or _slide_remaining > 0:
		return
	cancel_pointer_presses()
	_rows_root.hide()
	_scroll.hide()
	_header_root.hide()
	for button: TextureButton in _buttons.values():
		button.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for button: TextureButton in _arrows.values():
		button.hide()
	_slide_remaining = 198
	_slide_elapsed = 0.0
	_opening = false


func cancel_pointer_presses() -> void:
	_swipe.cancel()
	for button: CampaignButton in _buttons.values():
		button.cancel_pointer_press()
	for button: CampaignButton in _arrows.values():
		button.cancel_pointer_press()
	for button: CampaignButton in _rows_root.get_children():
		button.cancel_pointer_press()
	if _drag_y >= 0:
		_drag_y = -1
		_scroll.queue_redraw()


func refresh(state: GameState) -> void:
	if not _root.visible:
		return
	if not state.forces.has(_force):
		close()
		return
	_model = Rows.new(state)
	_refresh_header(state)
	if not _load_rows():
		_rows_root.hide()
		_scroll.hide()
		for button: TextureButton in _arrows.values():
			button.hide()
		unavailable.emit()
	elif _slide_remaining == 0:
		_refresh_rows()


func _process(delta: float) -> void:
	if _slide_remaining <= 0:
		return
	_slide_elapsed += delta
	if _slide_elapsed < 0.1:
		return
	var pixels := mini(int(198 * _slide_elapsed / 0.2), _slide_remaining)
	_slide_elapsed = 0.0
	_slide_remaining -= pixels
	_root.position.x += -pixels if _opening else pixels
	if _slide_remaining == 0:
		if _opening:
			for button: TextureButton in _buttons.values():
				button.mouse_filter = Control.MOUSE_FILTER_STOP
			_refresh_rows()
			opened.emit()
		else:
			_root.hide()
			closed.emit()


func _select_tab(tab: int) -> void:
	if _slide_remaining > 0 or tab not in [8, 9, 10]:
		return
	if tab == _tab:
		_refresh_tab_selection()
		return
	var previous := _tab
	_swipe.cancel()
	_tab = tab
	_drag_y = -1
	if _load_rows():
		_refresh_rows()
		GamePreferences.remember_force_panel_tab(_tab - 8)
	else:
		_tab = previous
		unavailable.emit()
	_refresh_tab_selection()


func _refresh_tab_selection() -> void:
	for tab in [8, 9, 10]:
		_buttons[tab + 1000].set_pressed_no_signal(tab == _tab)


func _refresh_header(state: GameState) -> void:
	var force: GameState.Force = state.forces[_force]
	var parent: GameState.Force = state.forces[force.parent_force]
	var ruler: GameState.Person = state.persons[parent.ruler]
	for control: Dictionary in _header_controls:
		var command: int = int(control["command"])
		var raw := String(control["raw_hex"]).hex_decode()
		var style: int = int(control["style"])
		match command:
			1104: raw = ruler.surname_code + ruler.given_name_code
			1106: raw = str(parent.reputation).to_ascii_buffer()
			1108:
				raw = str(force.funds).to_ascii_buffer()
				if force.funds < Estimates.wages(state, _force):
					style = 2
			1110:
				raw = str(force.food).to_ascii_buffer()
				if force.food < Estimates.food(state, _force):
					style = 2
		var end := raw.find(0)
		if end >= 0:
			raw = raw.slice(0, end)
		var font_size := 24 if int(control["font_enum"]) == 0 else 16
		var image := _font.render(raw, font_size, style)
		var box := _point(control["size"])
		var natural := Vector2(image.get_size())
		var offset := (box - natural) / 2
		if int(control["alignment"]) == 0:
			offset.x = 4 if box.x > 4 else 0
		elif int(control["alignment"]) == 1:
			offset.x = maxf(0, box.x - natural.x - 4)
		var text: TextureRect = _header_text[command]
		text.texture = ImageTexture.create_from_image(image)
		text.reset_size()
		text.position = _point(control["position"]) + offset.floor()


func _load_rows() -> bool:
	var result: Dictionary = _model.rows(_force, _tab)
	if result["error"] != OK:
		return false
	# Only a new roster changes the number and layout of visible buttons.
	for child: Node in _rows_root.get_children():
		_rows_root.remove_child(child)
		child.queue_free()
	_header.clear()
	_body.clear()
	for row: Dictionary in result["rows"]:
		if row["header"]:
			_header = row
		else:
			_body.append(row)
	_bases[_tab] = clampi(int(_bases[_tab]), 0, maxi(0, _body.size() - 13))
	return true


func _refresh_rows() -> void:
	var offset := int(not _header.is_empty())
	if offset == 1:
		_bind_row(0, _header, 303)
	for index in mini(13, _body.size() - int(_bases[_tab])):
		_bind_row(offset + index, _body[index + int(_bases[_tab])], 325 + 20 * index)
	_rows_root.show()
	var many := _body.size() > 13
	_scroll.visible = many
	for command: int in [2300, 2301]:
		var button: TextureButton = _arrows[command]
		button.visible = many
		button.disabled = int(_bases[_tab]) == (0 if command == 2300 else _body.size() - 13)
	_scroll.queue_redraw()


func _bind_row(slot: int, row: Dictionary, y: int) -> void:
	var button: CampaignButton
	if slot == _rows_root.get_child_count():
		button = _add_row(y)
	else:
		button = _rows_root.get_child(slot)
		# A drag must never release on the officer that moved under the finger.
		button.cancel_pointer_press()
	button.command = row["id"]
	var text: TextureRect = button.get_child(0)
	text.position = Vector2(2, 0)
	if not row.has("texture"):
		row["texture"] = ImageTexture.create_from_image(_font.render(row["text"], 16, int(row["style"])))
	text.texture = row["texture"]


func _add_row(y: int) -> CampaignButton:
	var button := CampaignButton.new()
	button.position = Vector2(891, y)
	button.texture_normal = _row_states[0]
	button.texture_hover = _row_states[1]
	button.texture_pressed = _row_states[2]
	button.clip_contents = true
	var text := TextureRect.new()
	text.stretch_mode = TextureRect.STRETCH_KEEP
	text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	button.add_child(text)
	button.button_down.connect(func() -> void: text.position = Vector2(4, 2))
	button.button_up.connect(func() -> void: text.position = Vector2(2, 0))
	# Only a row receiving the touch can start a swipe. A modal can cover
	# the panel while the underlying roster is still visible.
	button.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventScreenTouch and event.pressed:
			_swipe.begin(event.xformed_by(button.get_global_transform_with_canvas()), int(_bases[_tab])))
	button.activated.connect(func(_position: Vector2) -> void: row_selected.emit(_tab, button.command))
	_rows_root.add_child(button)
	return button


func _input(event: InputEvent) -> void:
	# Follow the same contact even after the row under it changes.
	if not _swipe.active():
		return
	var next := _swipe.update(event, 20.0, int(_bases[_tab]), maxi(0, _body.size() - 13), get_viewport().get_visible_rect())
	if next >= 0:
		_bases[_tab] = next
		_refresh_rows()


func _exit_tree() -> void:
	_swipe.track_visibility(false)


func _scroll_by(amount: int) -> void:
	_bases[_tab] = clampi(int(_bases[_tab]) + amount, 0, maxi(0, _body.size() - 13))
	_refresh_rows()


func _scroll_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if not event.pressed or event.is_canceled():
			if _drag_y >= 0:
				if event.device == InputEvent.DEVICE_ID_EMULATION and not event.is_canceled() \
						and _scroll.get_viewport_rect().has_point(_scroll.get_global_transform_with_canvas() * event.position):
					_drag_thumb(int(event.position.y))
				_drag_y = -1
				_scroll.queue_redraw()
				_scroll.accept_event()
			return
		if not Rect2(3, 14, 12, 252).has_point(event.position):
			return
		var top := _thumb_y()
		var y := int(event.position.y)
		if y >= top and y <= top + _thumb_height():
			_drag_y = top
			_drag_offset = y - top
		else:
			_scroll_by(-13 if y < top else 13)
		_scroll.accept_event()
	elif event is InputEventMouseMotion and _drag_y >= 0:
		_drag_thumb(int(event.position.y))
		_scroll.queue_redraw()
		_scroll.accept_event()


func _drag_thumb(y: int) -> void:
	var travel := 252 - _thumb_height()
	var top := clampi(y - _drag_offset, 14, 14 + travel)
	if top == _drag_y:
		return
	_drag_y = top
	var next := (top - 14) * (_body.size() - 13) / travel if travel > 0 else 0
	if next != int(_bases[_tab]):
		_bases[_tab] = next
		_refresh_rows()


func _draw_scroll() -> void:
	if _body.size() <= 13:
		return
	_draw_frame(6028, Vector2i.ZERO, 280)
	_draw_frame(6031, Vector2i(3, _drag_y if _drag_y >= 0 else _thumb_y()), _thumb_height())


func _thumb_height() -> int:
	return maxi(252 * 13 / _body.size(), 16)


func _thumb_y() -> int:
	return 14 + (252 - _thumb_height()) * int(_bases[_tab]) / (_body.size() - 13)


func _draw_frame(first: int, position: Vector2i, height: int) -> void:
	var top: Texture2D = _frame_parts[first]
	var middle: Texture2D = _frame_parts[first + 1]
	var bottom: Texture2D = _frame_parts[first + 2]
	for y in range(0, height, int(middle.get_height())):
		var part_height := mini(int(middle.get_height()), height - y)
		_scroll.draw_texture_rect_region(middle, Rect2(Vector2(position + Vector2i(0, y)), Vector2(middle.get_width(), part_height)), Rect2(0, 0, middle.get_width(), part_height))
	_scroll.draw_texture(top, Vector2(position))
	_scroll.draw_texture(bottom, Vector2(position + Vector2i(0, height - int(bottom.get_height()))))


func _notification(what: int) -> void:
	if what in [NOTIFICATION_WM_WINDOW_FOCUS_OUT, NOTIFICATION_WM_MOUSE_EXIT, NOTIFICATION_PAUSED]:
		_swipe.cancel()
	if _drag_y >= 0 and (what == NOTIFICATION_WM_WINDOW_FOCUS_OUT or what == NOTIFICATION_WM_MOUSE_EXIT):
		_drag_y = -1
		_scroll.queue_redraw()


func _make_button(source: Dictionary) -> CampaignButton:
	var button := CampaignButton.new()
	button.command = int(source["command"])
	button.position = _point(source["position"])
	var frames: Array[Texture2D] = []
	for file: String in source["states"]:
		frames.append(_texture(file))
	button.set_art_frames(frames)
	_root.add_child(button)
	return button


static func _point(value: Array) -> Vector2:
	return Vector2(int(value[0]), int(value[1]))


static func _texture(file: String) -> Texture2D:
	return ImageTexture.create_from_image(OriginalImage.load_png(DIR + file))
