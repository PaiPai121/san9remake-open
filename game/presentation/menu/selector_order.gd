extends RefCounted
## Sort distinct values only. Equal rows keep their order from the previous column.


## A header remembers its direction even when another column is selected.
## Only the leading column is shared between pages.
class Directions:
	var _bits := 0

	func change_page() -> void:
		_bits &= 1

	func toggle(ordinal: int) -> bool:
		_bits ^= 1 << ordinal
		return descending(ordinal)

	func descending(ordinal: int) -> bool:
		return (_bits & (1 << ordinal)) != 0


static func by_column(ids: Array[int], rows: RefCounted, column: int, descending: bool) -> void:
	var keys := {}
	for id: int in ids:
		keys[id] = rows.sort_key(id, column)
	apply(ids, keys, descending)


static func apply(ids: Array[int], keys: Dictionary, descending: bool, unknown_last := false) -> void:
	var groups := {}
	for id: int in ids:
		var value: int = keys[id]
		if not groups.has(value):
			groups[value] = []
		groups[value].append(id)
	var values := groups.keys()
	values.sort()
	if descending:
		values.reverse()
	if unknown_last and groups.has(-3):
		values.erase(-3)
		values.append(-3)
	ids.clear()
	for value: int in values:
		ids.append_array(groups[value])
