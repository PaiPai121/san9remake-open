extends CanvasLayer
## Single-choice formation and ship list.

signal closed(accepted: bool, value: int)

const CampaignButton := preload("res://presentation/hud/campaign_button.gd")
const Order := preload("res://presentation/menu/selector_order.gd")
const Frame = preload("res://presentation/menu/person_selector_frame.gd")
const Rows = preload("res://presentation/menu/formation_selector_rows.gd")
const TacticRows = preload("res://presentation/menu/tactic_selector_rows.gd")
const Scrollbar = preload("res://presentation/menu/sortie_target_scroll.gd")
const DIR := "res://imported/sortie/"
const SHARED := "res://imported/patrol/"

var _font: OriginalFont
var _root := MapView.WindowPlayback.modal_surface()
var _frame := Frame.new()
var _content: Control
var _rows: RefCounted
var _headers: Dictionary[int, CampaignButton] = {}
var _buttons: Array[CampaignButton] = []
var _labels: Dictionary[int, ImageTexture] = {}
var _candidates: Array[int]
var _ship := false
var _current := -1
var _page := 0
var _directions := Order.Directions.new()
var _sort_column := -1
var _sort_descending := false
var _bounds: Rect2i
var _visible := 0
var _minimum_width := 254
var _tactic := false
var _read_only := false
var _scroll := 0
var _scrollbar: Scrollbar


func setup(font: OriginalFont) -> void:
	_font = font
	layer = 40
	add_child(_root)
	_frame.set_anchors_preset(Control.PRESET_FULL_RECT)
	_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_frame)
	_root.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT:
			_finish(false, _current)
			_root.accept_event()
		elif event is InputEventMouseButton and event.pressed and _scrollbar != null and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			_scrollbar._set_value(_scroll + (-1 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1))
			_root.accept_event())
	_root.hide()


func open(definitions: RefCounted, candidates: Array[int], current: int, ship: bool, read_only := false) -> bool:
	if candidates.is_empty() or candidates.size() > 15:
		return false
	_rows = Rows.new(definitions)
	_tactic = false
	_read_only = read_only
	_minimum_width = 254
	_scroll = 0
	_candidates = candidates.duplicate()
	_ship = ship
	_current = current
	_page = 0
	_directions = Order.Directions.new()
	_visible = maxi(9, candidates.size())
	var maximum := 0
	for page in 3:
		maximum = maxi(maximum, _font.measure(_rows.row(candidates[0], ship, page), 16))
	var width := maxi(maximum, _minimum_width) + 80
	var height := 226 + _visible * 24
	_bounds = Rect2i((1024 - width) / 2, (768 - height) / 2, width, height)
	_root.show()
	_refresh()
	return true


func open_tactic(definitions: RefCounted, candidates: Array[int], read_only := false, state: GameState = null) -> bool:
	if candidates.is_empty() or (not read_only and candidates.size() > 29):
		return false
	_rows = TacticRows.new(definitions, state)
	_tactic = true
	_read_only = read_only
	_minimum_width = 160
	_candidates = candidates.duplicate()
	_current = -1
	_page = 0
	_scroll = 0
	_directions = Order.Directions.new()
	_visible = maxi(9, mini(candidates.size(), 15))
	var maximum := 0
	for page in 2:
		maximum = maxi(maximum, _font.measure(_row(candidates[0], page), 16))
	var width := maxi(maximum + (16 if candidates.size() > 15 else 0), _minimum_width) + 80
	var height := 226 + _visible * 24
	_bounds = Rect2i((1024 - width) / 2, (768 - height) / 2, width, height)
	_root.show()
	_refresh()
	return true


func _refresh() -> void:
	_sort_column = -1
	_headers.clear()
	_buttons.clear()
	_labels.clear()
	if _content != null:
		_content.hide()
		_content.queue_free()
	_content = Control.new()
	_content.set_anchors_preset(Control.PRESET_FULL_RECT)
	_content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_content)
	var row_width := _font.measure(_row(_candidates[0], _page), 16)
	_frame.configure(_bounds, row_width + (16 if _candidates.size() > 15 else 0), _minimum_width, _visible, 260 if _tactic else 172, true)
	_add_image(DIR + ("tactic_title.png" if _tactic else "picker_title_%s.png" % ("ship" if _ship else "formation")), _bounds.position + Vector2i(-40, -16))
	for index in (2 if _tactic else 3):
		var prefix := DIR + ("tactic_tab_%d_" if _tactic else "picker_tab_%d_") % index
		var tab := _button(prefix + ("selected.png" if index == _page else "0.png"), prefix + "1.png", prefix + "2.png", _bounds.position + Vector2i(86 + index * 62, 75))
		tab.activated.connect(func(_at: Vector2) -> void:
			_directions.change_page()
			_page = index
			_refresh())
	var x := 40
	var columns := _columns()
	for ordinal in columns.size():
		var column := int(columns[ordinal])
		var prefix := _header_prefix(column)
		var header := _button(prefix + "0.png", prefix + "1.png", prefix + "2.png", _bounds.position + Vector2i(x, 116))
		_headers[column] = header
		x += int(header.texture_normal.get_width())
		header.activated.connect(func(_at: Vector2) -> void: _sort(column))
	for index in mini(_visible, _candidates.size()):
		var row := CampaignButton.new()
		row.mouse_filter = Control.MOUSE_FILTER_PASS
		row.position = Vector2(_bounds.position + Vector2i(40, 140 + index * 24))
		row.size = Vector2(row_width, 24)
		row.stretch_mode = TextureButton.STRETCH_KEEP_CENTERED
		row.texture_normal = _frame.row_texture(row_width, 0)
		var label := TextureRect.new()
		label.stretch_mode = TextureRect.STRETCH_KEEP
		label.position = Vector2(3, 3)
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(label)
		if _read_only:
			row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		else:
			row.texture_hover = _frame.row_texture(row_width, 1)
			row.texture_pressed = _frame.row_texture(row_width, 2)
			row.activated.connect(func(_at: Vector2) -> void: _finish(true, _candidates[index + _scroll]))
		_buttons.append(row)
		_content.add_child(row)
	_update_labels()
	_scrollbar = null
	if _candidates.size() > _visible or OS.has_feature("web"):
		_scrollbar = Scrollbar.new()
		_scrollbar.position = Vector2(_bounds.position + Vector2i(40 + row_width, 140))
		_scrollbar.swipe_width = row_width
		_content.add_child(_scrollbar)
		_scrollbar.setup(maxi(0, _candidates.size() - _visible), _scroll, _visible * 24, _visible)
		if _scrollbar.maximum > 0:
			_update_scroll_art()
		_scrollbar.changed.connect(_scroll_to)
	var end := _bounds.end
	var cancel := _button(SHARED + "selector_button_7502_0.png", SHARED + "selector_button_7502_1.png", SHARED + "selector_button_7502_2.png", Vector2i(end.x - 160, end.y - 48))
	cancel.activated.connect(func(_at: Vector2) -> void: _finish(false, _current))
	if _tactic and not _read_only:
		var decide := _button(SHARED + "selector_button_7501_0.png", SHARED + "selector_button_7501_1.png", SHARED + "selector_button_7501_2.png", Vector2i(end.x - 248, end.y - 48))
		decide.activated.connect(func(_at: Vector2) -> void: _finish(true, -1))
	var close := _button(SHARED + "selector_icon_7508_0.png", SHARED + "selector_icon_7508_1.png", SHARED + "selector_icon_7508_2.png", Vector2i(end.x - 40, _bounds.position.y + 32))
	close.activated.connect(func(_at: Vector2) -> void: _finish(false, _current))


func _columns() -> Array:
	return _rows.rules["pages"][_page] if _tactic else _rows.columns(_ship, _page)


func _header_prefix(column: int) -> String:
	return DIR + ("tactic_header_%d_" if _tactic else "picker_header_%d_") % column


func _sort(column: int) -> void:
	if _sort_column != -1 and column != _sort_column:
		_headers[_sort_column].texture_normal = _texture(_header_prefix(_sort_column) + "0.png")
	_sort_descending = _directions.toggle(_headers.keys().find(column))
	_sort_column = column
	_headers[column].texture_normal = _texture(_header_prefix(column) + ("sort2.png" if _sort_descending else "sort1.png"))
	Order.by_column(_candidates, _rows, column, _sort_descending)
	_update_labels()


func _scroll_to(value: int) -> void:
	if value == _scroll:
		# Swiping past the last row still cancels the tap.
		for button in _buttons:
			button.cancel_pointer_press()
		return
	_scroll = value
	_update_scroll_art()
	_update_labels()


func _update_labels() -> void:
	# One modal page contains at most 41 tactics. Row positions change, values don't.
	for index in _buttons.size():
		var button := _buttons[index]
		button.cancel_pointer_press()
		var id := _candidates[index + _scroll]
		if not _labels.has(id):
			_labels[id] = _frame.row_label(_font, _row(id, _page))
		var label := button.get_child(0) as TextureRect
		label.texture = _labels[id]


func _row(id: int, page: int) -> PackedByteArray:
	return _rows.row(id, page) if _tactic else _rows.row(id, _ship, page)


func _update_scroll_art() -> void:
	if not _read_only:
		_scrollbar.composed_track = _texture(DIR + "tactic_scroll_%d_%d.png" % [_scrollbar.maximum, _scroll])


func _finish(accepted: bool, value: int) -> void:
	_labels.clear()
	_root.hide()
	closed.emit(accepted, value)


func _button(normal: String, hover: String, pressed: String, pos: Vector2i) -> CampaignButton:
	var button := CampaignButton.new()
	button.mouse_filter = Control.MOUSE_FILTER_PASS
	button.position = Vector2(pos)
	button.texture_normal = _texture(normal)
	button.texture_hover = _texture(hover)
	button.texture_pressed = _texture(pressed)
	_content.add_child(button)
	return button


func _add_image(path: String, pos: Vector2i) -> void:
	var item := TextureRect.new()
	item.texture = _texture(path)
	item.position = Vector2(pos)
	item.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_content.add_child(item)


func _texture(path: String) -> Texture2D:
	return _frame.artwork(path)
