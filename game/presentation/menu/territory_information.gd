extends "res://presentation/menu/information_card.gd"
## The original city and regional detail sheets, including the live map inset.

signal related_requested(action: StringName, ids: Array[int])

const Rows = preload("res://presentation/menu/territory_information_rows.gd")
const SOURCE := "res://assets/original/art/territory-catalogs.json"

var _kind: StringName
var _map: MapView
var _rows: RefCounted
var _preview: SubViewport
var _actions: Array[TextureButton] = []
var _action_ids: Dictionary


func open(state: GameState, kind: StringName, id: int, ordered_ids: Array[int], map: MapView) -> Error:
	var source: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(SOURCE))
	_kind = kind
	_map = map
	_rows = Rows.new(state)
	return _open_card(state, id, ordered_ids, source[kind]["detail"])


func _item_name(id: int) -> PackedByteArray:
	return _state.building(id).name_code


func _build_card_frame() -> Error:
	for rectangle: Array in _layout["panels"]:
		var panel := _rect(rectangle)
		_add_image(_art.frame(_layout["border"], panel.size), panel.position)
	_add_image(_art.graphic(57), _point(_layout["preview_border"]))
	var inset := _rect(_layout["preview"])
	_preview = SubViewport.new()
	_preview.world_2d = World2D.new()
	_preview.size = inset.size
	_body.add_child(_preview)
	_add_texture(_preview.get_texture(), inset.position)
	var title := String(_layout["title"]).hex_decode()
	_add_texture(_caption(title, 24, 7, 0), _point(_layout["title_position"]) + Vector2i(1, 2))
	_add_image(_art.strip([90, 91, 92], int(_layout["name_width"])), _name_origin())
	for field: Dictionary in _layout["fields"]:
		var left := int(field["label_width"])
		var at := _point(field["position"])
		var label := _caption(_trim(MessagePool.source.literal_message(field["column"]["caption_message"])["display_bytes"]), 16, 7, 0)
		var plate := _art.strip([69, 70, 71], left + 17)
		_add_image(plate, at)
		_add_texture(label, at + (Vector2i(plate.get_size()) - Vector2i(label.get_size())) / 2)
		_add_image(_art.strip([95, 96, 97], int(field["value_width"]) + 11), _value_origin(field))
	for spec: Dictionary in _layout["buttons"]:
		_actions.append(_button(spec, _open_related.bind(int(spec["id"]))))
	return OK


func _build_selected_card(id: int) -> void:
	var site := _state.building(id)
	_map.draw_region_preview(_preview, site.cell, id)
	var values: Dictionary = _rows.fields(id)
	var has_city := _kind == &"city"
	var name: PackedByteArray = site.name_code
	_center(name, 24, _name_origin(), Vector2i(int(_layout["name_width"]), 28))
	values[2] = ("%6d/%6d" % [site.soldiers, GameState.garrison_capacity(site)]).to_ascii_buffer()
	values[30] = ("%6d/%6d" % [site.secondary_soldiers, GameState.garrison_capacity(site)]).to_ascii_buffer()
	values[55] = ("%4d/%4d" % [site.durability, site.max_durability]).to_ascii_buffer()
	if site.soldiers > 0:
		values[5] = ("%3d/%3d" % [site.morale, 100]).to_ascii_buffer()
	if has_city:
		values[50] = ("%4d/%4d" % [site.order, site.max_order]).to_ascii_buffer()
		values[51] = ("%4d/%4d" % [site.commerce, site.commerce_max]).to_ascii_buffer()
		values[53] = ("%4d/%4d" % [site.agriculture, site.agriculture_max]).to_ascii_buffer()
	for field: Dictionary in _layout["fields"]:
		var raw := Rows.display_text(values[int(field["column"]["id"])])
		if raw.is_empty():
			continue
		var label := _caption(raw, 16, 7, 0)
		var width := int(field["value_width"]) + 11
		var at := _value_origin(field)
		at.x += (width - label.get_width()) / 2 if int(field["alignment"]) == 2 else width - label.get_width() - 4
		at.y += (24 - label.get_height()) / 2
		_card.append({"texture": label, "at": at})

	var armies: Array[int] = []
	for army: GameState.Army in _state.armies.values():
		if army.source_city == id and army.order_type in range(38, 53):
			armies.append(army.id)
	var people: Array[int] = _rows.people(id)
	_action_ids = {1000: armies, 1001: people}
	if has_city:
		_action_ids = {1000: _rows.dependents(id), 1001: armies, 1002: people}
	for index in _actions.size():
		_actions[index].disabled = _action_ids[1000 + index].is_empty()


func _open_related(button: int) -> void:
	var action: StringName = [&"area", &"army", &"officer"][button - 1000 + (0 if _kind == &"city" else 1)]
	related_requested.emit(action, _action_ids[button])


func _name_origin() -> Vector2i:
	var raw := String(_layout["title"]).hex_decode()
	return _point(_layout["title_position"]) + Vector2i(raw.size() * 12 + 24, 0)


func _value_origin(field: Dictionary) -> Vector2i:
	return _point(field["position"]) + Vector2i(int(field["label_width"]) + 23, 0)


static func _rect(raw: Array) -> Rect2i:
	var position := Vector2i(raw[0], raw[1])
	return Rect2i(position, Vector2i(raw[2], raw[3]) - position)
