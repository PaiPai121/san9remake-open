extends RefCounted
## Source army columns for field officer mission target lists.

const Base = preload("res://presentation/menu/sortie_target_rows.gd")
const Formatter = preload("res://presentation/menu/person_selector_rows.gd")
const Aid = preload("res://core/commands/field_support.gd")
const Schemes = preload("res://core/commands/field_schemes.gd")
const Travel = preload("res://core/commands/personnel_return.gd")

var _base: RefCounted
var _state: GameState
var _columns: Array
var _origin: Vector2i


func _init(selection: RefCounted, asset_prefix: String) -> void:
	_state = selection.state
	_base = Base.new(_state)
	_origin = selection.origin
	_columns = JSON.parse_string(FileAccess.get_file_as_string(asset_prefix + "columns.json"))


func columns(_page: int) -> Array:
	return _columns


func row(id: int, _page: int) -> Dictionary:
	var row: Dictionary = _base.values(id)
	if row["error"] != OK:
		return row
	var base: Array = row["columns"]
	var army: GameState.Army = _state.armies[id]
	var values := {0: base[0], 12: base[2], 15: base[4], 18: base[5],
		33: _state.force_name_bytes(_state.forces[army.owner].parent_force),
		34: _state.force_name_bytes(army.owner), 49: str(Aid.capacity(_state, army)).to_ascii_buffer(),
		38: str(Schemes.defense_score(_state, army, Schemes.DISRUPTION)).to_ascii_buffer(),
		39: str(Schemes.defense_score(_state, army, Schemes.FALSE_REPORT)).to_ascii_buffer(),
		50: str(Travel.days_between(_origin, army.position)).to_ascii_buffer()}
	var raw := PackedByteArray()
	for column: Dictionary in _columns:
		var key: int = column["id"]
		var heading := String(column["caption"]).hex_decode()
		raw.append_array(Formatter._format_column(int(column["format"]), heading.find(0), values[key], key == 0))
	return {"error": OK, "raw": raw}


func sort_key(id: int, column: int) -> int:
	match column:
		0: return _base.sort_key(id, 0)
		12: return _base.sort_key(id, 2)
		15: return _base.sort_key(id, 4)
		18: return _base.sort_key(id, 5)
		33, 34: return _base.sort_key(id, 1)
		38: return Schemes.defense_score(_state, _state.armies[id], Schemes.DISRUPTION)
		39: return Schemes.defense_score(_state, _state.armies[id], Schemes.FALSE_REPORT)
		49: return Aid.capacity(_state, _state.armies[id])
		50: return -Travel.days_between(_origin, _state.armies[id].position)
	return 0
