extends RefCounted
## The source 「特徵」 page for selecting a treasure held by the ruler.

const Formatter = preload("res://presentation/menu/person_selector_rows.gd")
const Definitions = preload("res://core/data/army_definitions.gd")
const PATH := "res://imported/development/gift_treasures_targets.json"

var _data: Dictionary
var _state: GameState
var _tactics: Array


func _init(state: GameState) -> void:
	_state = state
	_data = JSON.parse_string(FileAccess.get_file_as_string(PATH))
	_tactics = Definitions.new(state.scenario_id).tactic_names


func columns(page: int) -> Array:
	return _data["pages"][page]


func page_count() -> int:
	return _data["pages"].size()


func minimum_width() -> int:
	return int(_data["minimum_width"])


func sort_key(id: int, column: int) -> int:
	var item: GameState.Treasure = _state.treasures[id]
	var traits: Array = _data["traits"][str(id)]
	var kind := int(traits[0])
	match column:
		-1: return -((13 - kind) * 1024 + item.bonus)
		1: return 120 - id
		5: return 13 - kind
		6: return 4 - item.attribute if item.attribute >= 0 else -1
		7: return 2 - _specialty(kind) if _specialty(kind) >= 0 else -1
		9: return item.bonus
		11: return 41 - int(traits[1]) if int(traits[1]) in range(_tactics.size()) else -1
		13: return 850 - item.owner if item.owner >= 0 else -1
	return -1


func row(id: int, page: int) -> Dictionary:
	var item: GameState.Treasure = _state.treasures[id]
	var traits: Array = _data["traits"][str(id)]
	var kind := int(traits[0])
	var tactic := int(traits[1])
	var owner: GameState.Person = _state.persons.get(item.owner)
	var values := {
		1: item.name_code,
		5: _text(_data["kinds"], kind),
		6: _text(_data["attributes"], item.attribute),
		7: _text(_data["specialties"], _specialty(kind)),
		9: str(item.bonus).to_ascii_buffer(),
		11: _text(_tactics, tactic),
		13: owner.surname_code + owner.given_name_code if owner != null else PackedByteArray(),
	}
	var raw := PackedByteArray()
	for entry: Dictionary in columns(page):
		var caption := String(entry["caption"]).hex_decode()
		var value: PackedByteArray = values[int(entry["id"])]
		raw.append_array(Formatter._format_column(int(entry["width"]), caption.find(0), value, raw.is_empty()))
	return {"error": OK, "raw": raw}


static func _text(table: Array, index: int) -> PackedByteArray:
	if index not in range(table.size()):
		return PackedByteArray()
	var raw := String(table[index]).hex_decode()
	var end := raw.find(0)
	return raw if end < 0 else raw.slice(0, end)


static func _specialty(kind: int) -> int:
	return 0 if kind == 0 else (1 if kind == 10 else -1)
