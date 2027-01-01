extends "res://presentation/menu/information_card.gd"
## Original treasure artwork, effects, and descriptions.

const Definitions = preload("res://core/data/army_definitions.gd")
const SOURCE := "res://assets/original/art/treasure-catalog.json"
const ITEMS := "res://imported/development/gift_treasures_targets.json"

var _items: Dictionary
var _definitions: RefCounted
var _illustrations: Dictionary = {}


func open(state: GameState, id: int, ordered_ids: Array[int]) -> Error:
	if _items.is_empty():
		_items = JSON.parse_string(FileAccess.get_file_as_string(ITEMS))
	_definitions = Definitions.new(state.scenario_id)
	var source: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(SOURCE))
	return _open_card(state, id, ordered_ids, source["detail"])


func _item_name(id: int) -> PackedByteArray:
	return _trim(_state.treasures[id].name_code)


func _build_card_frame() -> Error:
	_add_image(_art.graphic(_layout["illustration_frame_graphic"]), _point(_layout["illustration_frame"]))
	for box: Array in _layout["boxes"]:
		var at := Vector2i(box[0], box[1])
		_add_image(_art.frame(_layout["body_border"], Vector2i(box[2], box[3]) - at), at)
	_add_image(_art.graphic(_layout["description_background"]), _point(_layout["description_background_position"]))
	var title := String(_layout["title"]).hex_decode()
	var title_at := _point(_layout["title_position"])
	_add_texture(_caption(title, 24, 7), title_at + Vector2i(1, 2))
	_add_image(_art.strip([90, 91, 92], 148), title_at + Vector2i(title.size() * 12 + 24, 0))
	for field: Dictionary in _layout["fields"]:
		var column: int = field["column"]
		var header := PackedByteArray()
		for record: Dictionary in _items["pages"][0]:
			if int(record["id"]) == column:
				header = String(record["caption"]).hex_decode()
		var at := _point(field["position"])
		var plate := Image.create_empty(int(field["caption_width"]) + 17, 24, false, Image.FORMAT_RGBA8)
		Art.tile(plate, _art.graphic(int(field["label_graphic"])), Rect2i(Vector2i.ZERO, plate.get_size()))
		_add_image(plate, at)
		var label := _caption(_trim(header), 16, 7, 0)
		_add_texture(label, at + Vector2i((plate.get_width() - label.get_width()) / 2, 3))
		_add_image(_art.strip([95, 96, 97], int(field["value_width"]) + 11), at + Vector2i(plate.get_width() + 6, 0))
	_add_image(_art.strip([95, 96, 97], 75), _point(_layout["specialty_position"]))
	return OK


func _build_selected_card(id: int) -> void:
	var item: GameState.Treasure = _state.treasures[id]
	var key := str(item.id)
	var traits: Array = _items["traits"][key]
	var kind := int(traits[0])
	var tactic := int(traits[1])
	if not _illustrations.has(item.id):
		var path := "res://imported/development/treasure_still_%d.png" % int(_items["pictures"][key])
		_illustrations[item.id] = ImageTexture.create_from_image(OriginalImage.load_png(path))
	_card.append({"texture": _illustrations[item.id], "at": _point(_layout["illustration"])})
	var title_at := _point(_layout["title_position"]) + Vector2i(String(_layout["title"]).length() * 6 + 24, 0)
	_center(_trim(item.name_code), 24, title_at, Vector2i(148, 28))
	var owner: GameState.Person = _state.persons.get(item.owner)
	var owner_name := _trim(owner.surname_code) + _trim(owner.given_name_code) if owner != null else PackedByteArray()
	var bonus := PackedByteArray()
	if item.attribute >= 0:
		bonus = _table_text(_items["attributes"], item.attribute) + ("+%d" % item.bonus).to_ascii_buffer()
	var values: Array[PackedByteArray] = [owner_name, _table_text(_items["kinds"], kind), bonus]
	for index in values.size():
		var field: Dictionary = _layout["fields"][index]
		var at := _point(field["position"]) + Vector2i(int(field["caption_width"]) + 23, 0)
		_center(values[index], 16, at, Vector2i(int(field["value_width"]) + 8, 24))
	var specialty := 0 if kind == 0 else 1 if kind == 10 else -1
	_center(_table_text(_items["specialties"], specialty), 16, _point(_layout["specialty_position"]), Vector2i(72, 24))
	if tactic in range(_definitions.tactic_names.size()):
		var group: int = _definitions.tactic_groups[tactic]
		if group in range(_layout["tactic_icons"].size()):
			var at := _point(_layout["tactic_position"])
			var emblem := _art.graphic(int(_layout["tactic_icons"][group]))
			var rect := Rect2i(68, 0, 68, 24)
			_card.append({"texture": ImageTexture.create_from_image(emblem.get_region(rect)), "at": at})
			_center(_table_text(_definitions.tactic_names, tactic), 16, at, rect.size)
	var description := _trim(String(_items["descriptions"][key]).hex_decode())
	var y := 0
	var origin := _point(_layout["description_position"])
	for line: PackedByteArray in _lines(description, int(_layout["description_width"]) / 8):
		_card.append({"texture": _caption(line, 16, 7), "at": origin + Vector2i(0, y)})
		y += 16


static func _table_text(table: Array, id: int) -> PackedByteArray:
	return _trim(String(table[id]).hex_decode()) if id in range(table.size()) else PackedByteArray()
