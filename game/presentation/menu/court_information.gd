extends "res://presentation/menu/information_card.gd"
## Original realm and corps detail, sharing the original small ruler profile.

signal related_requested(kind: StringName, ids: Array[int])
signal ruler_requested(id: int)

const Rows = preload("res://presentation/menu/court_information_rows.gd")
const SOURCE := "res://assets/original/art/court-catalogs.json"

var _rows: RefCounted
var _portrait: PatrolPersonView
var _ruler_button: TextureButton
var _actions: Dictionary
var _related: Dictionary


func open(state: GameState, kind: StringName, id: int, ordered_ids: Array[int], _map: MapView) -> Error:
	var source: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(SOURCE))
	_rows = Rows.new(state, kind, ordered_ids)
	return _open_card(state, id, ordered_ids, source[kind]["detail"])


func _item_name(id: int) -> PackedByteArray:
	return _rows.name_for(id)


func _build_card_frame() -> Error:
	for rectangle: Array in _layout["panels"]:
		var at := Vector2i(rectangle[0], rectangle[1])
		_add_image(_art.frame(_layout["border"], Vector2i(rectangle[2], rectangle[3]) - at), at)
	var title := String(_layout["title"]).hex_decode()
	_add_texture(_caption(title, 24, 7, 0), _point(_layout["title_position"]) + Vector2i(1, 2))
	_add_image(_art.strip([90, 91, 92], int(_layout["name_width"])), _name_origin())
	for field: Dictionary in _layout["fields"]:
		var left := int(field["label_width"])
		var at := _point(field["position"])
		var label_bytes := String(field["caption"]).hex_decode() if field.has("caption") else _trim(MessagePool.source.literal_message(field["column"]["caption_message"])["display_bytes"])
		var label := _caption(label_bytes, 16, 7, 0)
		var graphic: int = field["label_graphic"]
		var plate := _art.strip([graphic, graphic + 1, graphic + 2], left + 17)
		_add_image(plate, at)
		_add_texture(label, at + (Vector2i(plate.get_size()) - Vector2i(label.get_size())) / 2)
		_add_image(_art.strip([95, 96, 97], int(field["value_width"]) + 11), _value_origin(field))
	_portrait = PatrolPersonView.new()
	_portrait.position = Vector2(96, 120)
	_body.add_child(_portrait)
	_portrait.setup(_font)
	_ruler_button = CampaignButton.new()
	_ruler_button.mouse_filter = Control.MOUSE_FILTER_PASS
	_ruler_button.focus_mode = Control.FOCUS_NONE
	_ruler_button.position = _portrait.position
	_ruler_button.size = _portrait.size
	_body.add_child(_ruler_button)
	_ruler_button.activated.connect(func(_point: Vector2) -> void: ruler_requested.emit(_state.forces[_ids[_selected]].ruler))
	for spec: Dictionary in _layout["buttons"]:
		var action := StringName(spec["kind"])
		_actions[action] = _button(spec, func() -> void: related_requested.emit(action, _related[action]))
	return OK


func _build_selected_card(id: int) -> void:
	var force: GameState.Force = _state.forces[id]
	_portrait.set_person(_state, _state.persons.get(force.ruler))
	var name: PackedByteArray = _rows.name_for(id)
	_center(name, 24, _name_origin(), Vector2i(int(_layout["name_width"]), 28))
	var values: Dictionary = _rows.fields(id)
	for field: Dictionary in _layout["fields"]:
		var column: Dictionary = field["column"] if field["column"] != null else {}
		var value: Variant = values[field["name"]] if column.is_empty() else values[int(column["id"])]
		var raw: PackedByteArray = _rows.display_text(value, column)
		if raw.is_empty():
			continue
		var nameplate := _caption(raw, 16, 7, 0)
		var width := int(field["value_width"]) + 11
		var at := _value_origin(field)
		at.x += (width - nameplate.get_width()) / 2 if int(field["alignment"]) == 2 else width - nameplate.get_width() - 4
		at.y += (24 - nameplate.get_height()) / 2
		_card.append({"texture": nameplate, "at": at})
	_related = _rows.related(id)
	for action: StringName in _actions:
		_actions[action].disabled = _related[action].is_empty()


func _name_origin() -> Vector2i:
	return _point(_layout["title_position"]) + Vector2i(String(_layout["title"]).length() * 6 + 24, 0)


func _value_origin(field: Dictionary) -> Vector2i:
	return _point(field["position"]) + Vector2i(int(field["label_width"]) + 23, 0)
