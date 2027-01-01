extends "res://presentation/menu/information_card.gd"
## Original military card, showing the selected unit's live formation and orders.

signal officers_requested(ids: Array[int])

const Rows = preload("res://presentation/menu/army_information_rows.gd")
const OfficerCard = preload("res://presentation/menu/sortie_officer_card.gd")
const SOURCE := "res://assets/original/art/army-catalog.json"
const FORMATION_ART := "res://imported/sortie/formation/%d.png"

var _rows: RefCounted
var _tiles: Dictionary
var _officers: Array[Control] = []
var _officer_button: TextureButton


func open(state: GameState, id: int, ordered_ids: Array[int]) -> Error:
	var source: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(SOURCE))
	_rows = Rows.new(state, source)
	return _open_card(state, id, ordered_ids, source["detail"])


func _item_name(id: int) -> PackedByteArray:
	return Rows.value_text(_rows.values(_state.armies[id])[11])


func _build_card_frame() -> Error:
	var box: Array = _layout["main_panel"]
	var corner := Vector2i(box[0], box[1])
	_add_image(_art.frame([60, 61, 62, 63, 59, 64, 65, 66, 67], Vector2i(box[2], box[3]) - corner), corner)
	_add_image(_art.graphic(68), Vector2i(76, 100))
	_add_texture(_formation_art(982), Vector2i(78, 103))
	var title := String(_layout["title"]).hex_decode()
	var title_at := _point(_layout["title_position"])
	_add_texture(_caption(title, 24, 7), title_at + Vector2i(1, 2))
	_add_image(_art.strip([90, 91, 92], int(_layout["name_width"])), _unit_name_origin())
	for field: Dictionary in _layout["fields"]:
		var x := int(field["label_width"])
		var width := int(field["value_width"])
		var at := _point(field["position"])
		var plate := Image.create_empty(x + 17, 24, false, Image.FORMAT_RGBA8)
		Art.tile(plate, _art.graphic(int(field["label_graphic"])), Rect2i(Vector2i.ZERO, plate.get_size()))
		var label: PackedByteArray = MessagePool.source.literal_message(field["column"]["caption_message"])["display_bytes"]
		_add_image(plate, at)
		_add_centered_label(_trim(label), at, plate.get_size())
		_add_image(_art.strip([95, 96, 97], width + 11), _field_value_origin(field))
	for index in 3:
		_add_image(_art.strip([78, 79, 80], 222), Vector2i(620, [184, 292, 496][index]))
	for spec: Dictionary in _layout["formation_labels"]:
		_add_texture(_caption(String(spec["caption"]).hex_decode(), 16, 7, 0), _point(spec["position"]))
	var labels: Array = _layout["stat_labels"]
	for index in 2:
		_add_centered_label(String(labels[index]).hex_decode(), Vector2i(728 + 62 * index, 508), Vector2i(16, 24))
	for index in 5:
		var at := Vector2i(624, 540 + index * 32)
		_add_centered_label(String(labels[index + 2]).hex_decode(), at, Vector2i(72, 24))
		for side in 2:
			_add_image(_art.strip([95, 96, 97], 35), Vector2i(728 + 62 * side, at.y))
	_officer_button = _button(_layout["officers"], _show_officers)
	return OK


func _build_selected_card(id: int) -> void:
	var army: GameState.Army = _state.armies[id]
	var values: Dictionary = _rows.values(army)
	var definitions: RefCounted = _rows.definitions
	_center(Rows.value_text(values[11]), 24, _unit_name_origin(), Vector2i(int(_layout["name_width"]), 28))
	for field: Dictionary in _layout["fields"]:
		var column := int(field["column"]["id"])
		var text := Rows.value_text(values[column])
		if column == 2 and not army.officers.is_empty():
			var leader: GameState.Person = _state.persons[army.officers[0]]
			var realm: GameState.Force = _state.forces[_state.forces[army.owner].parent_force]
			var limit: int = definitions.soldier_limit(leader, realm)
			text = ("%5d/%5d" % [army.soldiers, limit]).to_ascii_buffer()
		_center(text, 16, _field_value_origin(field), Vector2i(int(field["value_width"]) + 11, 24))
	var land: int = _rows.formation_for(army, false)
	var water: int = _rows.formation_for(army, true)
	var navies := [land, water]
	for index in 2:
		var formation: int = navies[index]
		if formation >= 0:
			_show_art(int(_layout["awareness_graphics"][formation]), _point(_layout["awareness_positions"][index]))
		var name: PackedByteArray = _rows.formation_name(formation)
		_center(name, 16, _point(_layout["formation_names"][index]), Vector2i(32, 16))
		for row in 5:
			_center(Rows.value_text(values[(65 if index == 1 else 60) + row]), 16,
				Vector2i(728 + index * 62, 540 + row * 32), Vector2i(35, 24))
	var diagram := army.formation if army.formation >= 0 else 27
	_show_art(int(_layout["formation_bases"][diagram]), Vector2i(137, 117))
	_show_formation_officers(army, diagram)
	var copy_at := Vector2i(154, 397)
	for line in _lines(String(definitions.formation_descriptions[diagram]).hex_decode(), 54):
		_card.append({"texture": _caption(line, 16, 7), "at": copy_at})
		copy_at.y += 16
	if (army.military_flags & 0x300000) == 0:
		_center(String(_layout["rank_hint"]).hex_decode(), 16, Vector2i(180, 639), Vector2i(380, 24))
	_officer_button.disabled = army.officers.is_empty()


func _show_formation_officers(army: GameState.Army, formation: int) -> void:
	for detail: Control in _officers:
		detail.hide()
		detail.queue_free()
	_officers.clear()
	for index in mini(5, army.officers.size()):
		var person: GameState.Person = _state.persons[army.officers[index]]
		var slot := person.formation_position
		if formation == 27 or slot not in range(9):
			slot = int(_layout["position_fallback"][index])
		var tactic := PackedByteArray()
		if person.default_tactic in range(_rows.definitions.tactic_names.size()):
			tactic = String(_rows.definitions.tactic_names[person.default_tactic]).hex_decode()
		var officer := OfficerCard.new()
		_body.add_child(officer)
		officer.setup(_font)
		officer.mouse_filter = Control.MOUSE_FILTER_IGNORE
		officer.position = Vector2i(149 + slot % 3 * 144, 121 + slot / 3 * 88)
		officer.show_person(person, tactic, index == 0, false)
		_officers.append(officer)


func _show_officers() -> void:
	var ids: Array[int] = []
	ids.assign(_state.armies[_ids[_selected]].officers)
	officers_requested.emit(ids)


func _show_art(graphic: int, at: Vector2i) -> void:
	_card.append({"texture": _formation_art(graphic), "at": at})


func _formation_art(graphic: int) -> Texture2D:
	if not _tiles.has(graphic):
		_tiles[graphic] = OriginalImage.load_keyed_texture(FORMATION_ART % graphic)
	return _tiles[graphic]


func _add_centered_label(raw: PackedByteArray, at: Vector2i, extent: Vector2i) -> void:
	var texture := _caption(raw, 16, 7, 0)
	_add_texture(texture, at + (extent - Vector2i(texture.get_size())) / 2)


func _unit_name_origin() -> Vector2i:
	return _point(_layout["title_position"]) + Vector2i(String(_layout["title"]).length() * 6 + 24, 0)


func _field_value_origin(field: Dictionary) -> Vector2i:
	return _point(field["position"]) + Vector2i(int(field["label_width"]) + 23, 0)
