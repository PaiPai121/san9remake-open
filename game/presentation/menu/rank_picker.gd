extends CanvasLayer
## Original two-page rank selector opened from an individual appointment.

signal closed(accepted: bool, rank: int)

const Order := preload("res://presentation/menu/selector_order.gd")
const CampaignButton := preload("res://presentation/hud/campaign_button.gd")
const Rows = preload("res://presentation/menu/person_selector_rows.gd")
const Definitions = preload("res://core/data/army_definitions.gd")
const Scrollbar = preload("res://presentation/menu/sortie_target_scroll.gd")
const ART := "res://imported/development/ranks_picker_"
const PATROL := "res://imported/patrol/"

var _root := MapView.WindowPlayback.modal_surface()
var _frame := PersonSelectorFrame.new()
var _content: Control
var _scroll: Control
var _rows: Array[CampaignButton] = []
var _checks: Array[CampaignButton] = []
var _headers := {}
var _labels := {}
var _font: OriginalFont
var _data: Dictionary
var _definitions: RefCounted
var _names: Array
var _state: GameState
var _holders: Dictionary
var _ranks: Array[int]
var _bounds: Rect2i
var _selected := -1
var _page := 0
var _offset := 0
var _visible := 0
var _sort := -1
var _directions := Order.Directions.new()
var _descending := false
var _read_only := false


func setup(font: OriginalFont) -> void:
	_font = font
	_data = JSON.parse_string(FileAccess.get_file_as_string("res://imported/development/rank_picker.json"))
	_names = JSON.parse_string(FileAccess.get_file_as_string(PATROL + "selector.json"))["rank_definitions"]
	layer = 42
	add_child(_root)
	_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_frame)
	_root.gui_input.connect(_input_picker)
	_root.hide()


func open(state: GameState, ranks: Array[int], holders: Dictionary, read_only := false) -> void:
	_state = state
	_definitions = Definitions.new(state.scenario_id)
	_ranks = ranks.duplicate()
	_read_only = read_only
	if not _read_only:
		_ranks.append(76)
	_holders = holders
	_page = 0
	_offset = 0
	_directions = Order.Directions.new()
	_sort = -1
	_selected = -1
	_visible = clampi(_ranks.size(), 9, 15)
	_root.show()
	_refresh()


func _refresh() -> void:
	if _content != null:
		_content.hide()
		_content.queue_free()
	_rows.clear()
	_checks.clear()
	_headers.clear()
	_labels.clear()
	_content = Control.new()
	_content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_content)
	var columns: Array = _data["pages"][_page]
	var row_width := 40
	for column: Dictionary in columns:
		row_width += int(column["width"])
	var scroll_width := 16 if _ranks.size() > _visible else 0
	var width := maxi(550, row_width + scroll_width + 80)
	var height := 226 + 24 * _visible
	_bounds = Rect2i((1024 - width) / 2, (768 - height) / 2, width, height)
	_frame.configure(_bounds, row_width + scroll_width, 460, _visible, 248, true)
	_picture(ART + "title.png", _bounds.position + Vector2i(-40, -16))
	_picture(ART + "help.png", Vector2i(0, 736))
	var tab_x := 86
	for page in _data["pages"].size():
		var tab := _button(ART + "tab_%d_" % page, _bounds.position + Vector2i(tab_x, 75), func() -> void:
			_directions.change_page()
			_page = page
			_sort = -1
			_refresh(), 3 if _page == page else 0)
		tab_x += int(tab.size.x)
	var x := 80
	for ordinal in columns.size():
		var column: Dictionary = columns[ordinal]
		var id: int = column["id"]
		_headers[id] = _button(ART + "header_%d_" % id, _bounds.position + Vector2i(x, 116), func() -> void: _sort_column(id, ordinal))
		x += int(column["width"])
	if scroll_width != 0 or OS.has_feature("web"):
		_scroll = Scrollbar.new()
		_scroll.position = Vector2(_bounds.position + Vector2i(40 + row_width, 140))
		_content.add_child(_scroll)
		_scroll.setup(maxi(0, _ranks.size() - _visible), _offset, _visible * 24, _visible)
		_scroll.swipe_width = row_width
		_scroll.changed.connect(_refresh_rows)
	else:
		_scroll = null
	for row in mini(_visible, _ranks.size()):
		var origin := _bounds.position + Vector2i(52, 146 + row * 24)
		var choose := func() -> void: _toggle(_ranks[_offset + row])
		var label := CampaignButton.new()
		label.position = Vector2(origin + Vector2i(28, 0))
		if _read_only:
			label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		else:
			_checks.append(_button(PATROL + "selector_check_", origin, choose))
			label.activated.connect(choose.unbind(1))
		_content.add_child(label)
		_rows.append(label)
	_refresh_rows(_offset)
	if not _read_only:
		_button(PATROL + "selector_button_7501_", _bounds.end - Vector2i(248, 48), func() -> void: _finish(true))
	_button(PATROL + "selector_button_7502_", _bounds.end - Vector2i(160, 48), func() -> void: _finish(false))
	_button(PATROL + "selector_icon_7508_", Vector2i(_bounds.end.x - 40, _bounds.position.y + 32), func() -> void: _finish(false))


func _refresh_rows(offset: int) -> void:
	_offset = offset
	for row in _rows.size():
		var id := _ranks[row + offset]
		# Even a swipe against the scroll limit must cancel the pending tap.
		_rows[row].cancel_pointer_press()
		if not _read_only:
			_checks[row].cancel_pointer_press()
		if not _labels.has(id):
			_labels[id] = _rank_label(id)
		_rows[row].texture_normal = _labels[id]
		_rows[row].size = _labels[id].get_size()
	_refresh_checks()


func _refresh_checks() -> void:
	for row in _checks.size():
		var selected := _ranks[row + _offset] == _selected
		_checks[row].texture_normal = _texture(PATROL + ("selector_check_2.png" if selected else "selector_check_0.png"))


func _rank_label(id: int) -> ImageTexture:
	var text := PackedByteArray()
	for column: Dictionary in _data["pages"][_page]:
		var heading := String(column["heading_hex"]).hex_decode()
		var data := _field(id, int(column["id"]))
		text.append_array(Rows._format_column(int(column["format"]), heading.find(0), data, text.is_empty()))
	return ImageTexture.create_from_image(_font.render(text, 16, 7))


func _field(rank: int, column: int) -> PackedByteArray:
	match column:
		1: return _trim(String(_names[rank]["name_hex"]).hex_decode())
		8: return _trim(String(_data["descriptions"][rank]).hex_decode()) if rank < 76 else PackedByteArray()
		9:
			var holder: GameState.Person = _state.persons.get(_holders.get(rank, -1))
			return holder.surname_code + holder.given_name_code if holder != null else PackedByteArray()
		_: return str(_numeric_field(rank, column)).to_ascii_buffer()


func _numeric_field(rank: int, column: int) -> int:
	match column:
		4: return int(_definitions.rank_limits[rank])
		5: return int(_state.rank_wages[rank])
		9: return int(_holders.has(rank))
		14: return int(_state.rank_wages[rank]) / 2
		10, 11, 12, 13:
			var bonus: Array = _definitions.rank_attribute_bonuses[rank]
			return int(bonus[1]) if int(bonus[0]) & (1 << (column - 10)) else 0
		_: return 77 - rank


func _sort_column(column: int, ordinal: int) -> void:
	if _sort != -1 and _sort != column:
		_headers[_sort].texture_normal = _texture(ART + "header_%d_0.png" % _sort)
	_descending = _directions.toggle(ordinal)
	_headers[column].texture_normal = _texture(ART + "header_%d_%d.png" % [column, 4 if _descending else 3])
	_sort = column
	var keys := {}
	for rank in _ranks:
		keys[rank] = _numeric_field(rank, column)
	Order.apply(_ranks, keys, _descending)
	if _offset != 0:
		_scroll._set_value(0)
	else:
		_refresh_rows(0)


func _toggle(rank: int) -> void:
	_selected = -1 if _selected == rank else rank
	_refresh_checks()


func _input_picker(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_RIGHT:
			_finish(false)
		elif _scroll != null and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			_scroll._set_value(_offset + (-1 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1))
		_root.accept_event()


func _finish(accepted: bool) -> void:
	_labels.clear()
	_root.hide()
	closed.emit(accepted, -1 if _selected == 76 else _selected)


func _picture(path: String, point: Vector2i) -> void:
	var picture := TextureRect.new()
	picture.position = Vector2(point)
	picture.texture = _texture(path)
	picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_content.add_child(picture)


func _button(prefix: String, point: Vector2i, callback: Callable, normal := 0) -> CampaignButton:
	var button := CampaignButton.new()
	button.position = Vector2(point)
	button.texture_normal = _texture(prefix + "%d.png" % normal)
	button.texture_hover = _texture(prefix + "1.png")
	button.texture_pressed = _texture(prefix + "2.png")
	button.activated.connect(callback.unbind(1))
	_content.add_child(button)
	return button


func _texture(path: String) -> ImageTexture:
	return _frame.artwork(path)


static func _trim(raw: PackedByteArray) -> PackedByteArray:
	var zero := raw.find(0)
	return raw if zero < 0 else raw.slice(0, zero)
