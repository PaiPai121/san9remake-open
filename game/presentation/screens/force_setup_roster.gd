extends Control
## The full opening roster reuses the original row art as the list scrolls.

signal force_picked(force: int)

const CampaignButton := preload("res://presentation/hud/campaign_button.gd")
const Scrollbar = preload("res://presentation/menu/sortie_target_scroll.gd")
const Details = preload("res://presentation/screens/opening_force_details.gd")
const SelectorData = preload("res://scripts/original/selection_dialog_data.gd")
const RowData = preload("res://scripts/original/selection_row.gd")
const VISIBLE_ROWS := 15
const ROW_HEIGHT := 24

var _pages: Array
var _nav: Dictionary
var _selected: int
var _texture: Callable
var _paper := TextureRect.new()
var _tabs := Control.new()
var _list := Control.new()
var _scroll := Scrollbar.new()
var _row_buttons: Array[TextureButton] = []
var _checks: Array[Texture2D] = []
var _courts: Dictionary
var _font: OriginalFont
var _columns := SelectorData.new()
var _row_data := RowData.new()
var _court_frames: Dictionary
var _row_backgrounds: Array[Image]
var _locked_forces: Array[int]


func setup(pages: Array, navigation: Dictionary, selected: int, texture: Callable,
		courts: Dictionary, font: OriginalFont, locked_forces: Array[int]) -> void:
	_pages = pages
	_nav = navigation
	_selected = selected
	_texture = texture
	_courts = courts
	_font = font
	_locked_forces = locked_forces
	if not courts.is_empty():
		var messages := San9TextData.new()
		messages.load_bundle()
		_columns.load_original()
		_row_data.load_original(messages)
		for index in 4:
			_row_backgrounds.append(OriginalImage.load_png("res://imported/patrol/selector_row_%d.png" % index))
	for index in 3:
		_checks.append(ImageTexture.create_from_image(OriginalImage.load_png("res://imported/patrol/selector_check_%d.png" % index)))
	if _nav.is_empty():
		var order: Array[int] = []
		order.assign(_pages[0]["order"].filter(_available))
		for id: int in courts:
			order.append(id)
		if not courts.is_empty():
			order.sort()
		_nav.merge({"page": 0, "offset": 0, "order": order, "sort": -1, "descending": false})
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	for element: Control in [_paper, _tabs, _list, _scroll]:
		add_child(element)
	_paper.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tabs.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_list.mouse_filter = Control.MOUSE_FILTER_STOP
	_list.gui_input.connect(_on_list_input)
	_scroll.changed.connect(func(offset: int) -> void:
		_nav["offset"] = offset
		_show_rows())
	_show_page()


func _show_page() -> void:
	var page: Dictionary = _pages[_nav["page"]]
	_paper.texture = _texture.call(page["image"])
	_clear(_tabs)
	for spec: Dictionary in page["tabs"]:
		var tab := _hotspot(spec)
		var ordinal := int(spec["id"]) - 0x1d11
		tab.activated.connect(func(_at: Vector2) -> void:
			_nav["page"] = ordinal
			_nav["sort"] = -1
			_show_page())
	for spec: Dictionary in page["headers"]:
		var header := _hotspot(spec)
		header.activated.connect(_sort.bind(spec).unbind(1))
	_scroll.position = _point(page["scroll"])
	_scroll.setup(maxi(0, _nav["order"].size() - VISIBLE_ROWS), _nav["offset"], 361, VISIBLE_ROWS)
	_list.position = _point(page["origin"]) - Vector2(28, 4)
	_list.size = Vector2(_scroll.position.x - _list.position.x, VISIBLE_ROWS * ROW_HEIGHT)
	_scroll.swipe_width = int(_list.size.x)
	_show_rows()


func _show_rows() -> void:
	_clear(_list)
	_row_buttons.clear()
	var page: Dictionary = _pages[_nav["page"]]
	var order: Array = _nav["order"]
	for index in mini(VISIBLE_ROWS, order.size()):
		var force := int(order[int(_nav["offset"]) + index])
		var frames: Array[Texture2D] = []
		if _courts.has(force):
			frames = _new_force_row(force, _nav["page"])
		else:
			frames.assign(page["rows"][str(force)].map(_texture))
		var line := CampaignButton.new()
		line.position = Vector2(28, 4 + index * ROW_HEIGHT)
		line.texture_normal = frames[3 if force == _selected else 0]
		line.texture_hover = frames[1]
		line.texture_focused = line.texture_hover
		line.texture_pressed = frames[2]
		line.activated.connect(func(_at: Vector2) -> void: force_picked.emit(force))
		_list.add_child(line)
		_row_buttons.append(line)
		var check := CampaignButton.new()
		check.position = Vector2(0, 4 + index * ROW_HEIGHT)
		check.texture_normal = _checks[2 if force == _selected else 0]
		check.texture_hover = _checks[1]
		check.texture_pressed = check.texture_hover
		check.focus_mode = Control.FOCUS_NONE
		check.activated.connect(func(_at: Vector2) -> void: force_picked.emit(force))
		_list.add_child(check)


func _sort(spec: Dictionary) -> void:
	var key := int(spec["id"])
	var descending: bool = key != _nav["sort"] or not _nav["descending"]
	_nav["sort"] = key
	_nav["descending"] = descending
	var order: Array[int] = _nav["order"]
	order.assign(spec["orders"][int(descending)].filter(_available))
	for id: int in _courts:
		order.append(id)
	_show_rows()


func _available(id: float) -> bool:
	return int(id) not in _locked_forces


func _new_force_row(id: int, page: int) -> Array[Texture2D]:
	var key := Vector2i(id, page)
	if _court_frames.has(key):
		return _court_frames[key]
	var columns: PackedByteArray = _columns.row_columns("force", 0x66c070, page)["row_columns"]
	var values := Details.values(_courts[id])
	var fields: Array[PackedByteArray] = []
	for column: int in columns:
		var value: PackedByteArray = values.get(column, PackedByteArray())
		fields.append(value + PackedByteArray([0]))
	var raw: PackedByteArray = _row_data.format_row("force", columns, fields)["raw"]
	var glyphs := _font.render(raw.slice(0, -1), 16, 7, 0)
	var width: int = int(_pages[page]["scroll"][0]) - int(_pages[page]["origin"][0]) - 4
	var frames: Array[Texture2D] = []
	for index in 4:
		var image := Image.create_empty(width, ROW_HEIGHT, false, Image.FORMAT_RGBA8)
		var skin := _row_backgrounds[index]
		image.blit_rect(skin, Rect2i(0, 0, 18, 16), Vector2i(0, 4))
		for x in range(18, width - 18, 4):
			image.blit_rect(skin, Rect2i(18, 0, mini(4, width - 18 - x), 16), Vector2i(x, 4))
		image.blit_rect(skin, Rect2i(110, 0, 18, 16), Vector2i(width - 18, 4))
		image.blend_rect(glyphs, Rect2i(0, 0, mini(glyphs.get_width(), width - 4), 18), Vector2i(4, 0))
		frames.append(ImageTexture.create_from_image(image))
	_court_frames[key] = frames
	return frames


func _on_list_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		_scroll._set_value(_scroll.value + (-1 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1))
		accept_event()


func _input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or event.keycode not in [KEY_UP, KEY_DOWN]:
		return
	var ordinal := _row_buttons.find(get_viewport().gui_get_focus_owner())
	if ordinal < 0:
		return
	var direction := -1 if event.keycode == KEY_UP else 1
	var next := ordinal + direction
	if next in range(_row_buttons.size()):
		_row_buttons[next].grab_focus()
	else:
		_scroll._set_value(_scroll.value + direction)
		_row_buttons[ordinal].grab_focus()
	get_viewport().set_input_as_handled()


func _hotspot(spec: Dictionary) -> CampaignButton:
	var button := CampaignButton.new()
	button.self_modulate.a = 0.0
	button.position = _point(spec["position"])
	button.size = _point(spec["size"])
	_tabs.add_child(button)
	return button


static func _clear(parent: Control) -> void:
	for child: Node in parent.get_children():
		parent.remove_child(child)
		child.queue_free()


static func _point(pair: Array) -> Vector2:
	return Vector2(pair[0], pair[1])


