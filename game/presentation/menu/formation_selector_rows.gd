extends RefCounted
## Original formation and ship selector columns, using the scenario's data.

const Formatter = preload("res://presentation/menu/person_selector_rows.gd")

var definitions: RefCounted
var rules: Dictionary


func _init(source: RefCounted) -> void:
	definitions = source
	rules = JSON.parse_string(FileAccess.get_file_as_string("res://assets/original/art/sortie-dialog-rules.json"))["picker"]


func columns(ship: bool, page: int) -> Array:
	var result := [int(rules["leading_columns"]["ship" if ship else "formation"])]
	result.append_array(rules["pages"][page])
	return result


func row(formation: int, ship: bool, page: int) -> PackedByteArray:
	var output := PackedByteArray()
	var ids := columns(ship, page)
	for ordinal in ids.size():
		var id := int(ids[ordinal])
		var header := String(definitions.formation_column_names[id]).hex_decode()
		var width := int(rules["columns"][id]["width"])
		output.append_array(Formatter._format_column(width, header.size(), value(formation, id), ordinal == 0))
	return output


func value(formation: int, column: int) -> PackedByteArray:
	match column:
		1, 19: return String(definitions.formation_names[formation]).hex_decode()
		3: return str(definitions.formation_parameter(formation, "attack")).to_ascii_buffer()
		4: return str(definitions.formation_parameter(formation, "siege")).to_ascii_buffer()
		5: return str(definitions.formation_parameter(formation, "wall")).to_ascii_buffer()
		6: return str(definitions.formation_parameter(formation, "defense")).to_ascii_buffer()
		7: return str(definitions.formation_parameter(formation, "speed")).to_ascii_buffer()
		15: return str(definitions.formation_parameter(formation, "cost")).to_ascii_buffer()
		17: return String(definitions.formation_descriptions[formation]).hex_decode()
		18:
			var effect := int(definitions.formation_effect_indices[formation])
			return String(rules["effects_hex"][effect]).hex_decode() if effect > 0 and effect < 15 else PackedByteArray()
	return PackedByteArray()


func sort_key(formation: int, column: int) -> int:
	match column:
		1, 17, 19: return 28 - formation
		18:
			var effect := int(definitions.formation_effect_indices[formation])
			return 15 - effect if effect != 0 else -1
		_: return int(value(formation, column).get_string_from_ascii())
