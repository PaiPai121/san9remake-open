extends CanvasLayer
## The original fixed-building list used by the construction order.

signal chosen(type: int)

const Order := preload("res://presentation/menu/selector_order.gd")
const CampaignButton := preload("res://presentation/hud/campaign_button.gd")
const Frame = preload("res://presentation/menu/person_selector_frame.gd")
const Rows = preload("res://presentation/menu/person_selector_rows.gd")
const ART := "res://imported/development/construction_type_"
const SHARED := "res://imported/patrol/"

var _font: OriginalFont
var _body: Control
var _root := Control.new()
var _frame := Frame.new()
var _content: Control
var _spec: Dictionary
var _direction: Array
var _tactics: Array
var _types: Array[int] = []
var _rows: Dictionary = {}
var _headers := {}
var _buttons: Array[CampaignButton] = []
var _sort_column := -1
var _directions := Order.Directions.new()
var _descending := true


func setup(font: OriginalFont, spec: Dictionary) -> void:
	_font = font
	_spec = JSON.parse_string(FileAccess.get_file_as_string(ART + "columns.json"))
	_direction = spec["direction"]
	_tactics = []
	for type in range(6, 17):
		_tactics.append(int(spec["tactic"].get(str(type), -1)))
	layer = 40
	add_child(_root)
	_body = MapView.WindowPlayback.centered_content(_root)
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_STOP
	_body.add_child(_frame)
	_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT:
			_root.hide()
			_root.accept_event())
	_root.hide()


func open(state: GameState, terrain: CampaignTerrain, types: Array[int]) -> void:
	if types.is_empty():
		return
	_types.assign(types)
	_rows.clear()
	var tactics := preload("res://core/data/army_definitions.gd").new(state.scenario_id).tactic_names
	for type: int in _types:
		var data: Dictionary = terrain.construction_types[type - 6]
		var direction := ""
		if type in range(10, 16):
			direction = _direction[type % 2]["text"]["raw_hex"]
		var tactic := int(_tactics[type - 6])
		_rows[type] = {
			1: data["name_hex"], 53: direction, 4: _number(data["durability"]),
			9: _number(data["recovery"]), 3: _number(data["cost"]),
			54: "" if tactic < 0 else String(tactics[tactic]), 55: _spec["effects"].get(str(type), ""),
		}
	_directions = Order.Directions.new()
	_sort_column = -1
	_refresh()
	_root.show()


func _refresh() -> void:
	if _content != null:
		_body.remove_child(_content)
		_content.queue_free()
	_headers.clear()
	_buttons.clear()
	_content = Control.new()
	_content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_body.add_child(_content)
	var visible_rows := maxi(9, _types.size())
	var width := 0
	for column: Dictionary in _spec["columns"]:
		width += int(_texture(ART + "header_%d_0.png" % int(column["id"])).get_width())
	var window := Vector2i(width + 80, 226 + visible_rows * 24)
	var bounds := Rect2i((Vector2i(1024, 768) - window) / 2, window)
	_frame.configure(bounds, width, width, visible_rows, 172, true)
	_picture(ART + "title.png", bounds.position + Vector2i(-40, -16))
	_picture(ART + "tab.png", bounds.position + Vector2i(86, 75))
	var x := 40
	for ordinal in _spec["columns"].size():
		var id := int(_spec["columns"][ordinal]["id"])
		var prefix := ART + "header_%d_" % id
		var header := _button(prefix, bounds.position + Vector2i(x, 116))
		_headers[id] = header
		header.activated.connect(_sort.bind(id, ordinal).unbind(1))
		x += int(header.texture_normal.get_width())
	for index in _types.size():
		var type := _types[index]
		var text := PackedByteArray()
		for column: Dictionary in _spec["columns"]:
			var id := int(column["id"])
			var caption := _raw(column["caption"])
			text.append_array(Rows._format_column(int(column["width"]), caption.size(), _raw(_rows[type][id]), id == 1))
		var row := CampaignButton.new()
		row.position = bounds.position + Vector2i(40, 144 + index * 24)
		_rows[type]["normal"] = ImageTexture.create_from_image(_font.render(text, 16, 7))
		_rows[type]["hover"] = ImageTexture.create_from_image(_font.render(text, 16, 13))
		row.activated.connect(func(_at: Vector2) -> void:
			var selected := _types[index]
			_root.hide()
			chosen.emit(selected))
		_buttons.append(row)
		_content.add_child(row)
	_update_rows()
	_button(SHARED + "selector_button_7502_", bounds.end - Vector2i(160, 48)).activated.connect(_root.hide.unbind(1))
	_button(SHARED + "selector_icon_7508_", Vector2i(bounds.end.x - 40, bounds.position.y + 32)).activated.connect(_root.hide.unbind(1))
	_picture("res://imported/development/construction_help_1fe4.png", Vector2i(0, 736))


func _sort(column: int, ordinal: int) -> void:
	if _sort_column != -1 and _sort_column != column:
		_headers[_sort_column].texture_normal = _texture(ART + "header_%d_0.png" % _sort_column)
	_descending = _directions.toggle(ordinal)
	_headers[column].texture_normal = _texture(ART + "header_%d_sort%d.png" % [column, 2 if _descending else 1])
	_sort_column = column
	var keys := {}
	for type in _types:
		keys[type] = _key(type, column)
	Order.apply(_types, keys, _descending)
	_update_rows()


func _update_rows() -> void:
	for index in _types.size():
		var type := _types[index]
		var row := _buttons[index]
		row.cancel_pointer_press()
		row.set_meta("building_type", type)
		row.texture_normal = _rows[type]["normal"]
		row.texture_hover = _rows[type]["hover"]
		row.size = row.texture_normal.get_size()


func _key(type: int, column: int) -> int:
	match column:
		1: return 17 - type
		53: return 2 - type % 2 if type in range(10, 16) else 0
		54: return 41 - int(_tactics[type - 6]) if int(_tactics[type - 6]) >= 0 else -1
		55: return int({8: 2, 9: 0, 16: 1}.get(type, -1))
		_: return _raw(_rows[type][column]).get_string_from_ascii().to_int()


func _picture(path: String, at: Vector2i) -> void:
	var image := TextureRect.new()
	image.texture = _texture(path)
	image.position = at
	image.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_content.add_child(image)


func _button(prefix: String, at: Vector2i) -> CampaignButton:
	var button := CampaignButton.new()
	button.texture_normal = _texture(prefix + "0.png")
	button.texture_hover = _texture(prefix + "1.png")
	button.texture_pressed = _texture(prefix + "2.png")
	button.position = at
	_content.add_child(button)
	return button


static func _raw(value: String) -> PackedByteArray:
	return value.trim_suffix("00").hex_decode()


static func _number(value: int) -> String:
	return str(value).to_ascii_buffer().hex_encode()


func _texture(path: String) -> Texture2D:
	return _frame.artwork(path)
