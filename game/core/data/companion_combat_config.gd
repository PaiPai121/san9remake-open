extends RefCounted
## Text exchange with San9PKHardSkill.txt and San9PKHardArray.txt (2014).

const Definitions := preload("res://core/data/army_definitions.gd")
const TACTIC := {"tactic_power": Vector2i(0, 8), "tactic_interval": Vector2i(8, 8), "tactic_learning": Vector2i(16, 16)}
const COMBAT := {"attack": Vector2i(0, 6), "siege": Vector2i(6, 6), "wall": Vector2i(12, 6),
	"defense": Vector2i(18, 6), "speed": Vector2i(24, 6)}
const FIELD := {"attack_range": Vector2i(0, 4), "range": Vector2i(4, 4), "sector": Vector2i(8, 4), "cost": Vector2i(16, 16)}


static func decode(text: String, formations: bool) -> Dictionary:
	var count := GameState.EDITABLE_FORMATION_COUNT if formations else GameState.EDITABLE_TACTIC_COUNT
	var stride := 2 if formations else 1
	var lines := text.strip_edges().split("\n")
	if lines.size() != count * stride:
		return {}
	var words := PackedInt32Array()
	for line in lines:
		var number := line.strip_edges()
		if not number.is_valid_int():
			return {}
		var value := number.to_int()
		if value < -2147483648 or value > 2147483647:
			return {}
		words.append(value)
	var records := {}
	for id in count:
		var row := {}
		if formations:
			_unpack(row, words[2 * id], COMBAT)
			_unpack(row, words[2 * id + 1], FIELD)
			for field: String in row:
				var bounds: Vector2i = GameState.FORMATION_PARAMETER_BOUNDS[field]
				if row[field] < bounds.x or row[field] > bounds.y:
					return {}
		else:
			_unpack(row, words[id], TACTIC)
			for field: String in row:
				if row[field] > GameState.TACTIC_PARAMETER_LIMITS[field]:
					return {}
		records[str(id)] = row
	return records


static func encode(records: Dictionary, formations: bool) -> String:
	var lines := PackedStringArray()
	var count := GameState.EDITABLE_FORMATION_COUNT if formations else GameState.EDITABLE_TACTIC_COUNT
	for id in count:
		var row: Dictionary = records[str(id)]
		if formations:
			lines.append(str(_pack(row, COMBAT)))
			lines.append(str(_pack(row, FIELD)))
		else:
			lines.append(str(_pack(row, TACTIC)))
	return "\n".join(lines) + "\n"


static func from_campaign(state: GameState, formations: bool) -> Dictionary:
	var definitions := Definitions.new(state.scenario_id, state)
	var records := {}
	var count := GameState.EDITABLE_FORMATION_COUNT if formations else GameState.EDITABLE_TACTIC_COUNT
	var fields := COMBAT.keys() + FIELD.keys() if formations else TACTIC.keys()
	for id in count:
		var row := {}
		for field: String in fields:
			row[field] = definitions.formation_parameter(id, field) if formations else definitions.tactic_parameter(state, id, field)
		records[str(id)] = row
	return records


static func apply(state: GameState, records: Dictionary, formations: bool) -> void:
	var parameters := state.companion_formation_parameters if formations else state.companion_tactic_parameters
	parameters.clear()
	parameters.merge(records)


static func _unpack(row: Dictionary, word: int, layout: Dictionary) -> void:
	for field: String in layout:
		var bits: Vector2i = layout[field]
		row[field] = (word >> bits.x) & ((1 << bits.y) - 1)


static func _pack(row: Dictionary, layout: Dictionary) -> int:
	var word := 0
	for field: String in layout:
		var bits: Vector2i = layout[field]
		word |= int(row[field]) << bits.x
	return word
