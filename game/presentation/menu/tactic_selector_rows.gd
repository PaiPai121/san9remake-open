extends RefCounted
## Original sortie tactic selector fields and row formatting.

const Formatter = preload("res://presentation/menu/person_selector_rows.gd")
var definitions: RefCounted
var rules: Dictionary
var _state: GameState


func _init(source: RefCounted, state: GameState = null) -> void:
	definitions = source
	_state = state
	rules = JSON.parse_string(FileAccess.get_file_as_string("res://assets/original/art/sortie-dialog-rules.json"))["tactic_picker"]


func row(tactic: int, page: int) -> PackedByteArray:
	var output := PackedByteArray()
	var columns: Array = rules["pages"][page]
	for ordinal in columns.size():
		var id := int(columns[ordinal])
		var header := String(definitions.tactic_column_names[str(id)]).hex_decode()
		output.append_array(Formatter._format_column(int(rules["columns"][id]["width"]), header.size(), value(tactic, id), ordinal == 0))
	return output


func value(tactic: int, column: int) -> PackedByteArray:
	var group := int(definitions.tactic_groups[tactic])
	match column:
		1: return String(definitions.tactic_names[tactic]).hex_decode()
		4: return String(rules["groups_hex"][group]).hex_decode() if group >= 0 and group < 9 else PackedByteArray()
		8: return "--".to_ascii_buffer() if group in [6, 7, 8] else str(definitions.tactic_power(_state, tactic)).to_ascii_buffer()
		16: return _symbol(int(definitions.tactic_chain[tactic]) != 0)
		46: return String(definitions.tactic_descriptions[tactic]).hex_decode()
		48: return _symbol(true)
		49: return _symbol(tactic < 31 and (tactic in [21, 22] or group in [7, 8]))
	return PackedByteArray()


func _symbol(enabled: bool) -> PackedByteArray:
	return String(rules["symbol_hex"]).hex_decode() if enabled else PackedByteArray()


func sort_key(tactic: int, column: int) -> int:
	var group := int(definitions.tactic_groups[tactic])
	match column:
		1, 46: return 41 - tactic
		4: return 9 - group
		8: return -1 if group in [6, 7, 8] else definitions.tactic_power(_state, tactic)
		16: return int(definitions.tactic_chain[tactic])
		48: return 1
		49: return int(tactic < 31 and (tactic in [21, 22] or group in [7, 8]))
	return 0
