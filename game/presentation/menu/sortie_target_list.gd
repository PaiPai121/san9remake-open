extends CanvasLayer
## Original military-object selector used by the map target picker.

signal closed(accepted: bool, target: int, back_to_map: bool)
signal subset_closed(accepted: bool, selected: Array[int])

const CampaignButton := preload("res://presentation/hud/campaign_button.gd")
const Order := preload("res://presentation/menu/selector_order.gd")
const Frame = preload("res://presentation/menu/person_selector_frame.gd")
const Rows = preload("res://presentation/menu/sortie_target_rows.gd")
const ExplorationRows = preload("res://presentation/menu/exploration_target_rows.gd")
const TransferRows = preload("res://presentation/menu/transfer_destination_rows.gd")
const SupportRows = preload("res://presentation/menu/support_target_rows.gd")
const Scrollbar = preload("res://presentation/menu/sortie_target_scroll.gd")
const DIR := "res://imported/sortie/"
const SHARED := "res://imported/patrol/"

var _font: OriginalFont
var _root := MapView.WindowPlayback.modal_surface()
var _frame := Frame.new()
var _content: Control
var _scrollbar: Control
var _buttons: Array[CampaignButton] = []
var _header_assets := ""
var _headers: Dictionary[int, CampaignButton] = {}
var _page_text: Dictionary[int, PackedByteArray] = {}
var _checks: Array[CampaignButton] = []
var _confirm: CampaignButton
var _rows: RefCounted
var _candidates: Array[int] = []
var _subset_mode := false
var _selected_ids: Array[int] = []
var _bounds := Rect2i()
var _visible := 0
var _row_width := 0
var _offset := 0
var _directions := Order.Directions.new()
var _sort_column := -1
var _sort_descending := false
var _site_assets := ""
var _support_assets := ""
var _page := 0
var _force_list := false
var _map_switch := true


func setup(font: OriginalFont) -> void:
	_font = font
	layer = 40
	add_child(_root)
	_frame.set_anchors_preset(Control.PRESET_FULL_RECT)
	_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_frame)
	_root.gui_input.connect(_input_root)
	_root.hide()


func open(selection: RefCounted, mode := "sortie", show_map := true) -> bool:
	_force_list = false
	_map_switch = show_map
	_subset_mode = false
	_candidates.clear()
	_candidates.append_array(selection.city_targets())
	_candidates.append_array(selection.facility_targets())
	_candidates.append_array(selection.army_targets())
	if _candidates.is_empty():
		return false
	_candidates.sort()
	_page = 0
	_site_assets = "res://imported/development/%s_targets_" % mode if mode in ["exploration", "transfer", "sabotage", "raid", "relief_objective"] else ""
	_support_assets = "res://imported/development/support_%s_army_" % mode if mode in ["false_report", "disruption", "encourage", "reinforce"] else ""
	if mode == "exploration":
		_rows = ExplorationRows.new(selection)
		var travel := {}
		for id in _candidates:
			travel[id] = _rows.travel_days(id)
		Order.apply(_candidates, travel, false)
	elif not _site_assets.is_empty():
		_rows = TransferRows.new(selection, mode)
		if mode == "raid":
			_candidates.sort_custom(func(a: int, b: int) -> bool: return _rows.raid_priority(a) < _rows.raid_priority(b))
	elif not _support_assets.is_empty():
		_rows = SupportRows.new(selection, _support_assets)
	else:
		_rows = Rows.new(selection.state)
	return _open_rows()


func open_realms(rows: RefCounted, candidates: Array[int], mode: String) -> bool:
	var variant := mode if mode in ["diplomatic_gift", "diplomatic_relief", "surrender"] else "instigation_" + mode
	return open_catalog(rows, candidates, variant + "_targets_", 12 if mode == "surrender" else 130)


func open_catalog(rows: RefCounted, candidates: Array[int], artwork: String, sort_column: int, selection: Variant = null, descending := false) -> bool:
	if candidates.is_empty():
		return false
	_force_list = true
	_map_switch = false
	_subset_mode = selection is Array
	_selected_ids.clear()
	if _subset_mode:
		_selected_ids.assign(selection)
	_candidates.assign(candidates)
	_candidates.sort() # Catalog ties initially follow ascending object ID.
	Order.by_column(_candidates, rows, sort_column, descending)
	_site_assets = "res://imported/development/" + artwork
	_support_assets = ""
	_page = 0
	_rows = rows
	return _open_rows()


func _open_rows() -> bool:
	_directions = Order.Directions.new()
	for id: int in _candidates:
		if _rows is Rows or _rows is TransferRows or _rows is ExplorationRows:
			if not _rows.valid_target(id):
				return false
		elif _row(id, 0)["error"] != OK:
			return false
	_offset = 0
	_visible = maxi(9, mini(_candidates.size(), 15))
	_row_width = _font.measure(_row(_candidates[0], 0)["raw"], 16)
	if not _site_assets.is_empty():
		for page in range(1, _rows.page_count()):
			_row_width = maxi(_row_width, _font.measure(_row(_candidates[0], page)["raw"], 16))
	var content_width := _row_width + (16 if _candidates.size() > 15 else 0) + (28 if _subset_mode else 0)
	var minimum_width: int = _rows.minimum_width() if _force_list or _rows is ExplorationRows else 90
	var width := maxi(content_width + (40 if _candidates.size() > 1 else 0), minimum_width) + 80
	var height := 226 + _visible * 24
	var footer_width := 248 if _subset_mode else 160
	if _map_switch:
		footer_width += 84 + _texture(DIR + "target_list_map_0.png").get_width()
		var right_used := width - footer_width
		if right_used < 32:
			width += 32 + maxi(0, -right_used)
	_bounds = Rect2i((1024 - width) / 2, (768 - height) / 2, width, height)
	_frame.configure(_bounds, content_width, minimum_width, _visible, footer_width, true)
	if _scrollbar != null:
		_scrollbar.queue_free()
		_scrollbar = null
	if _candidates.size() > _visible or OS.has_feature("web"):
		_scrollbar = Scrollbar.new()
		var list_width := _row_width + (28 if _subset_mode else 0)
		_scrollbar.position = Vector2(_bounds.position + Vector2i(40 + list_width, 140))
		_root.add_child(_scrollbar)
		_scrollbar.setup(maxi(0, _candidates.size() - _visible), 0, _visible * 24, _visible)
		_scrollbar.swipe_width = list_width
		_scrollbar.changed.connect(_set_offset)
	_root.show()
	_refresh()
	return true


func _refresh() -> void:
	_sort_column = -1
	_headers.clear()
	_page_text.clear()
	if _content != null:
		_content.hide()
		_content.queue_free()
	_content = Control.new()
	_content.set_anchors_preset(Control.PRESET_FULL_RECT)
	_content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_content)
	_add_image((_site_assets if not _site_assets.is_empty() else DIR + "target_list_") + "title.png", _bounds.position + Vector2i(-40, -16))
	if not _site_assets.is_empty():
		var tab_x := 86
		for page in _rows.page_count():
			var prefix := _site_assets + "tab_%d_" % page
			var tab := _button(prefix + ("selected.png" if _page == page else "0.png"), prefix + "1.png", prefix + "2.png", _bounds.position + Vector2i(tab_x, 75))
			tab_x += tab.texture_normal.get_width()
			tab.activated.connect(func(_at: Vector2) -> void:
				_directions.change_page()
				_page = page
				_refresh())
		_add_image(_site_assets + "help.png", Vector2i(0, 736))
	elif not _support_assets.is_empty():
		_add_image(_support_assets + "tab.png", _bounds.position + Vector2i(86, 75))
		_add_image(_support_assets + "help.png", Vector2i(0, 736))
	else:
		_add_image(DIR + "target_list_tab.png", _bounds.position + Vector2i(86, 75))
	var x := 68 if _subset_mode else 40
	var standard := _site_assets.is_empty() and _support_assets.is_empty()
	var columns: Array = Rows.COLUMN_ORDER if standard else _rows.columns(_page).map(func(item: Dictionary) -> int: return int(item["id"]))
	_header_assets = _site_assets if not _site_assets.is_empty() else (DIR + "target_list_" if standard else _support_assets)
	for column: int in columns:
		var prefix := _header_assets + "header_%d_" % column
		var header := _button(prefix + "0.png", prefix + "1.png", prefix + "2.png", _bounds.position + Vector2i(x, 116))
		_headers[column] = header
		x += header.texture_normal.get_width()
		header.activated.connect(func(_at: Vector2) -> void: _sort(column))
	_buttons.clear()
	_checks.clear()
	for index in mini(_visible, _candidates.size()):
		var row := CampaignButton.new()
		row.mouse_filter = Control.MOUSE_FILTER_PASS
		var y := 144 + index * 24
		row.position = Vector2(_bounds.position + Vector2i(68 if _subset_mode else 40, y - 4))
		row.size = Vector2(_row_width, 24)
		row.stretch_mode = TextureButton.STRETCH_KEEP_CENTERED
		row.texture_hover = _frame.row_texture(_row_width, 1)
		row.texture_pressed = _frame.row_texture(_row_width, 2)
		var label := TextureRect.new()
		label.stretch_mode = TextureRect.STRETCH_KEEP
		label.position = Vector2(0, 4)
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(label)
		if _subset_mode:
			var check := _button(SHARED + "selector_check_0.png",
				SHARED + "selector_check_1.png", SHARED + "selector_check_1.png", _bounds.position + Vector2i(40, y))
			check.activated.connect(_activate_row.bind(index).unbind(1))
			_checks.append(check)
		row.activated.connect(_activate_row.bind(index).unbind(1))
		_buttons.append(row)
		_content.add_child(row)
	_update_rows()
	_confirm = null
	if _subset_mode:
		_confirm = _button(SHARED + "selector_button_7501_0.png", SHARED + "selector_button_7501_1.png",
			SHARED + "selector_button_7501_2.png", _bounds.end - Vector2i(248, 48))
		_confirm.texture_disabled = _texture(SHARED + "selector_button_7501_4.png")
		_confirm.disabled = _selected_ids.is_empty()
		_confirm.activated.connect(func(_at: Vector2) -> void: _finish(true, -1, false))
	var cancel := _button(SHARED + "selector_button_7502_0.png", SHARED + "selector_button_7502_1.png", SHARED + "selector_button_7502_2.png", _bounds.end - Vector2i(160, 48))
	cancel.activated.connect(func(_at: Vector2) -> void: _finish(false, -1, false))
	if _map_switch:
		var switch_x := _bounds.end.x - 160 - 84 - _texture(DIR + "target_list_map_0.png").get_width()
		var switch := _button(DIR + "target_list_map_0.png", DIR + "target_list_map_1.png", DIR + "target_list_map_2.png", Vector2i(switch_x, _bounds.end.y - 64))
		switch.activated.connect(func(_at: Vector2) -> void: _finish(false, -1, true))
	var close := _button(SHARED + "selector_icon_7508_0.png", SHARED + "selector_icon_7508_1.png", SHARED + "selector_icon_7508_2.png", Vector2i(_bounds.end.x - 40, _bounds.position.y + 32))
	close.activated.connect(func(_at: Vector2) -> void: _finish(false, -1, false))


func _activate_row(index: int) -> void:
	var id := _candidates[index + _offset]
	if not _subset_mode:
		_finish(true, id, false)
		return
	if id in _selected_ids:
		_selected_ids.erase(id)
	else:
		_selected_ids.append(id)
	_update_selection(index)
	_confirm.disabled = _selected_ids.is_empty()


func _cancel_row_presses() -> void:
	for button in _buttons:
		button.cancel_pointer_press()
	for check in _checks:
		check.cancel_pointer_press()


func _set_offset(value: int) -> void:
	# A swipe cancels the original press, even at the scroll limit.
	_cancel_row_presses()
	if _offset != value:
		var overlap := _visible_labels()
		_offset = value
		_update_rows(overlap)


func _visible_labels() -> Dictionary:
	var labels := {}
	for index in _buttons.size():
		labels[_candidates[_offset + index]] = _buttons[index].get_child(0).texture
	return labels


func _update_rows(visible_labels := {}) -> void:
	for index in _buttons.size():
		var id := _candidates[index + _offset]
		var row := _buttons[index]
		_update_selection(index)
		var label := row.get_child(0) as TextureRect
		if visible_labels.has(id):
			label.texture = visible_labels[id]
			continue
		if not _page_text.has(id):
			_page_text[id] = _row(id, _page)["raw"]
		label.texture = _frame.row_label(_font, _page_text[id])


func _update_selection(index: int) -> void:
	var selected := _subset_mode and _candidates[index + _offset] in _selected_ids
	_buttons[index].texture_normal = _frame.row_texture(_row_width, 3 if selected else 0)
	if _subset_mode:
		_checks[index].texture_normal = _texture(SHARED + "selector_check_%d.png" % (2 if selected else 0))


func _row(id: int, page: int) -> Dictionary:
	return _rows.row(id) if _site_assets.is_empty() and _support_assets.is_empty() else _rows.row(id, page)


func _sort(column: int) -> void:
	_cancel_row_presses()
	if _sort_column != -1 and column != _sort_column:
		_headers[_sort_column].texture_normal = _texture(_header_assets + "header_%d_0.png" % _sort_column)
	_sort_descending = _directions.toggle(_headers.keys().find(column))
	_sort_column = column
	_headers[column].texture_normal = _texture(_header_assets + "header_%d_sort%d.png" % [column, 2 if _sort_descending else 1])
	var overlap := _visible_labels()
	Order.by_column(_candidates, _rows, column, _sort_descending)
	_update_rows(overlap)


func _input_root(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_RIGHT:
			_finish(false, -1, false)
			_root.accept_event()
		elif _scrollbar != null and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			_scrollbar._set_value(_offset + (-1 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1))
			_root.accept_event()


func _finish(accepted: bool, id: int, back_to_map: bool) -> void:
	_page_text.clear()
	if _scrollbar != null:
		_scrollbar.cancel_repeat()
	_root.hide()
	if _subset_mode:
		subset_closed.emit(accepted, _selected_ids.duplicate())
	else:
		closed.emit(accepted, id, back_to_map)


func _button(normal: String, hover: String, pressed: String, position: Vector2i) -> CampaignButton:
	var button := CampaignButton.new()
	button.mouse_filter = Control.MOUSE_FILTER_PASS
	button.position = Vector2(position)
	button.texture_normal = _texture(normal)
	button.texture_hover = _texture(hover)
	button.texture_pressed = _texture(pressed)
	_content.add_child(button)
	return button


func _add_image(path: String, position: Vector2i) -> void:
	var item := TextureRect.new()
	item.texture = _texture(path)
	item.position = Vector2(position)
	item.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_content.add_child(item)


func _texture(path: String) -> Texture2D:
	return _frame.artwork(path)
