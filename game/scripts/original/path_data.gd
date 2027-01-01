class_name San9PathData
extends RefCounted
## Shipped PK CUnitSquareMapping, not an A* substitute.
## Original node flags/costs, four-neighbor order, mutable sorted frontier and
## native endpoint footprints are retained. See docs/grid-path-evidence.md.

const Grid = preload("res://scripts/original/grid_data.gd")
const CLASSES: Array[int] = [0, 1, 2, 2, 2, 2, 3, 4, 5, 6, 7, 7, 8, 8, 9, 9, 10]
const UNREACHED := 60001
const BLOCKED := 60002
const LIMIT := 60000
var grid: RefCounted
var forces: Array[Dictionary] = []
var locations: Array[Dictionary] = []
## Runtime military rows, in original enumeration order. Each requires
## cell_index, force_index (raw force), flags_raw (+20) and state_code (+24).
## No unit records are invented from officer or city data.
var units: Array[Dictionary] = []
var type_sizes: Array[Vector2i] = []
var _base_costs := PackedByteArray()
var _base_totals := PackedInt32Array()
var _costs := PackedByteArray()
var _totals := PackedInt32Array()
var _flags := PackedByteArray()
var _frontier: Array[int] = []
var _line_start: Vector2i
var _line_target: Vector2i


func load_scenario(scenario: RefCounted) -> Error:
	var loaded_grid := Grid.new()
	var result: Error = loaded_grid.load_squa(scenario.get_chunk_bytes("squa"), int(scenario.head["map_width"]), int(scenario.head["map_height"]))
	if result != OK:
		return result
	var fbld: PackedByteArray = scenario.get_chunk_bytes("fbld")
	if fbld.size() != 17 * 28:
		return ERR_FILE_CORRUPT
	grid = loaded_grid
	forces.clear()
	locations.clear()
	units.clear()
	type_sizes.clear()
	for i in 17:
		# 43D220 -> runtime type+38/+3C; no hand-selected footprint sizes.
		type_sizes.append(Vector2i(fbld.decode_u16(i * 28 + 12), fbld.decode_u16(i * 28 + 14)))
	for row: Dictionary in scenario.records["forc"]:
		var f: Dictionary = row["fields"]
		var ordinal := int(row["ordinal"])
		var parent := int(f["parent_force_index"])
		forces.append({"ordinal": ordinal, "parent_force_index": parent if parent < 50 else ordinal,
			"leader_person_index": int(f["leader_person_index"]) if int(f["leader_person_index"]) < 1050 else -1,
			"flags_raw": int(f["flags_raw"]), "relations_raw": PackedByteArray(f["relations_raw"]),
			# 4403C0 ->43E7C0 clears runtime+C8. D_Sce86 does not load it.
			# Subsequent runtime changes belong to this state, not serialized relations.
			"force_link_c8": -1, "source_offset": int(row["source_offset"]), "source_raw": row["raw"]})
	for tag: String in ["city", "bldg"]:
		for row: Dictionary in scenario.records[tag]:
			var f: Dictionary = row["fields"]
			var ordinal := int(row["ordinal"])
			var kind: int = 0 if tag == "city" else int(f["type_index"])
			var owner := int(f["owner_force_index"])
			locations.append({"location_index": ordinal if tag == "city" else 50 + ordinal,
				"type_index": kind if kind < 17 else -1, "durability_raw": int(f["durability_raw"]),
				"owner_force_index": owner if owner < 50 else -1,
				"parent_city_index": ordinal if tag == "city" else int(f["parent_city_index"]),
				"center": Vector2i(int(f["map_x"]), int(f["map_y"])),
				# 435D80 sets embedded military state1; 43AC90 inherits it.
				# 4377C7..D2 resets only facility ordinal>136 to state0.
				"state_code": 1 if tag == "city" or ordinal <= 136 else 0,
				"military_flags_raw": 1,
				"source_offset": int(row["source_offset"]), "source_raw": row["raw"]})
	# 454140..59 expands800 compact40-byte military records via460FF0.
	var unit_bytes: PackedByteArray = scenario.get_chunk_bytes("unit")
	if unit_bytes.size() != 800 * 40:
		return ERR_FILE_CORRUPT
	for i in 800:
		var at := i * 40
		var x := int(unit_bytes.decode_u16(at + 36))
		var y := int(unit_bytes.decode_u16(at + 38))
		var owner := int(unit_bytes.decode_u16(at + 32))
		units.append({"ordinal": i, "identity_index": i, "flags_raw": unit_bytes.decode_u32(at + 12),
			"state_code": unit_bytes.decode_u16(at + 18), "force_index": owner if owner < 50 else -1,
			"cell_index": -1 if x == 65535 or y == 65535 else y * grid.width + x,
			"source_chunk_offset": at, "source_raw": unit_bytes.slice(at, at + 40)})
	# 5FADF0 constructs850 slots; 453F04 resetsall850 via4615E0.
	# The final50 have no D_Sce record. Constructor identityFFFF remains-1.
	for i in range(800, 850):
		units.append({"ordinal": i, "identity_index": -1, "flags_raw": 0,
			"state_code": 0, "force_index": -1, "cell_index": -1,
			"source_native_reset": "5FADF0/4469A0/453F04/4615E0"})
	_rebuild_base()
	return OK


func canonical_force(index: int) -> int:
	return int(forces[index]["parent_force_index"]) if index >= 0 and index < forces.size() else -1


func force_valid(index: int) -> bool:
	# 43ECB0 ->43DB20 tests this force's own leader pointer.
	return index >= 0 and index < forces.size() and int(forces[index]["leader_person_index"]) >= 0


func force_relation_filter(index: int, other: int) -> bool:
	# 4453E0: compare canonical leaders, bits4/5, +C8 links, directed relation.
	# Bits4/5 and C8 retain source names; no guessed diplomatic interpretation.
	if not force_valid(other):
		return false
	var a := canonical_force(index)
	var b := canonical_force(other)
	assert(a >= 0 and b >= 0)
	if int(forces[a]["leader_person_index"]) == int(forces[b]["leader_person_index"]):
		return false
	if (int(forces[a]["flags_raw"]) & 0x30) != 0 and (int(forces[b]["flags_raw"]) & 0x30) != 0:
		return false
	if int(forces[a]["force_link_c8"]) == other or int(forces[other]["force_link_c8"]) == a:
		return false
	# 443480 ->441460 ->43FB A0/43EBB0 ->43DB40. Groups0/1 mean 0..39.
	return int(forces[a]["relations_raw"][b]) < 40


func location_valid(index: int) -> bool:
	return index >= 0 and index < locations.size() and int(locations[index]["state_code"]) != 0


func location_empty(index: int) -> bool:
	return int(locations[index]["type_index"]) < 0 and int(locations[index]["durability_raw"]) == 0


func location_force(index: int) -> int:
	# 436300 returns raw owner; canonical conversion is a separate v+30 call.
	var location := locations[index]
	var category := location_class(index)
	if category != 0 and (location_empty(index) or (category >= 7 and category <= 10)):
		var parent := int(location["parent_city_index"])
		return int(locations[parent]["owner_force_index"]) if location_valid(parent) else -1
	return int(location["owner_force_index"])


func location_class(index: int) -> int:
	var kind := int(locations[index]["type_index"])
	return CLASSES[kind] if kind >= 0 else 11


func location_cost_filtered(index: int, mapping_force: int) -> bool:
	# 479D70 returns true when this location contributes no +50.
	if not location_valid(index) or location_empty(index) or (int(locations[index]["durability_raw"]) & 0x8000) != 0:
		return true
	var category := location_class(index)
	if category >= 7 and category <= 10:
		return false
	var owner := location_force(index)
	if not force_valid(owner) or not force_valid(mapping_force):
		return true
	return not force_relation_filter(mapping_force, canonical_force(owner))


func location_subcell_rect(index: int) -> Rect2i:
	# 44ACD0/449CE0: integer map centers become x*5+2/y*5+2.
	# 437310/436240/449D00/449F10: original type dimensions become *5.
	var location := locations[index]
	var center: Vector2i = location["center"] * 5 + Vector2i(2, 2)
	var kind := int(location["type_index"])
	if not location_valid(index) or location_empty(index):
		return Rect2i(center, Vector2i.ZERO)
	var size: Vector2i = type_sizes[kind] * 5 if kind >= 0 else Vector2i(5, 5)
	return Rect2i(center - Vector2i(size.x / 2, size.y / 2), size)


static func subcell_rect_to_grid(rect: Rect2i) -> Rect2i:
	# 449D80: signed integer truncation, right/bottom rounded by +4.
	var first := Vector2i(rect.position.x / 5, rect.position.y / 5)
	var end := Vector2i((rect.end.x + 4) / 5, (rect.end.y + 4) / 5)
	return Rect2i(first, end - first)


func location_cells(index: int) -> PackedInt32Array:
	return _rect_cells(subcell_rect_to_grid(location_subcell_rect(index)))


func square_endpoint(index: int) -> Dictionary:
	# 47A8A0 ->45D070: a square expands to its actual nonempty building's
	# footprint only when the square center lies inside that building rect.
	var cells := PackedInt32Array([index])
	var location := square_location(index)
	if location >= 0:
		cells = location_cells(location)
	return {"cell_index": index, "cells": cells}


func square_location(index: int) -> int:
	# 45D070 keeps the grid's region association separate from an actual footprint.
	var location := int(grid.record(index)["region_building_index"])
	if location_valid(location) and not location_empty(location):
		var rect := subcell_rect_to_grid(location_subcell_rect(location))
		if rect.has_point(grid.cell_coordinates(index)):
			return location
	return -1


func location_endpoint(index: int) -> Dictionary:
	return {"cell_index": grid.cell_index(locations[index]["center"]), "cells": location_cells(index)}


func path_between_cells(source: int, target: int) -> Dictionary:
	# Original 47A370 explicitly supplies NULL force, even for owned source cells.
	return find_path(square_endpoint(source), square_endpoint(target), -1)


func path_from_location(source: int, target: int) -> Dictionary:
	# 47A330/479F30 gets v+30 canonical force from the source map object.
	assert(location_valid(source))
	var owner := location_force(source)
	return find_path(location_endpoint(source), square_endpoint(target), canonical_force(owner) if force_valid(owner) else -1)


func path_excluding_location(mapping_force: int, excluded: int, source: int, target: int) -> Dictionary:
	# 47A3C0 supplies the actor's canonical force plus two original squares;
	# its47AA20 override blocks cells whose actual building matches excluded.
	return find_path(square_endpoint(source), square_endpoint(target), mapping_force, excluded)


func find_path(source: Dictionary, target: Dictionary, mapping_force: int, excluded_location: int = -1) -> Dictionary:
	# CUnitSquareMapping target-present call domain (47A330/47A370).
	# Unit callers supply their native rectangle's cells, center cell, and force.
	_line_start = grid.cell_coordinates(int(source["cell_index"]))
	_line_target = grid.cell_coordinates(int(target["cell_index"]))
	_costs = _base_costs.duplicate()
	_totals = _base_totals.duplicate()
	_flags.resize(grid.record_count)
	_flags.fill(0x80)
	_initialize_dynamic_costs(mapping_force)
	if location_valid(excluded_location):
		for index in grid.record_count:
			if square_location(index) == excluded_location:
				_totals[index] = BLOCKED
				_costs[index] = 255
	_mark_endpoint(source, 1)
	_mark_endpoint(target, 2)
	var target_index := int(target["cell_index"])
	_totals[target_index] = 0
	_frontier.clear()
	_insert_frontier(target_index)
	_relax()
	var path := _backtrace(int(source["cell_index"]))
	var reached := not path.is_empty() and (_flags[path[-1]] & 2) != 0
	return {"cells": path, "reached_target": reached,
		"source_cell": int(source["cell_index"]), "target_cell": target_index,
		"source_total": _totals[int(source["cell_index"])]}


func _rebuild_base() -> void:
	_base_costs.resize(grid.record_count)
	_base_totals.resize(grid.record_count)
	for i in grid.record_count:
		if grid.any_directional_flags(i):
			_base_costs[i] = 255
			_base_totals[i] = BLOCKED
		else:
			_base_costs[i] = 12 if grid.terrain_group(i) == 4 else 10
			_base_totals[i] = UNREACHED


func military_record(index: int) -> Dictionary:
	# 473CC0/606D70 ->470420 count1100; 473CF0 ->453330 splits
	# city embedded0..49, facility embedded50..249, independent slots250..1099.
	if index < 250:
		var location := locations[index]
		return {"identity_index": index if index < 50 else index - 50,
			"state_code": location["state_code"], "flags_raw": location["military_flags_raw"],
			"force_index": location["owner_force_index"],
			"cell_index": grid.cell_index(location["center"]) if location_valid(index) else -1}
	return units[index - 250]


func _initialize_dynamic_costs(mapping_force: int) -> void:
	for i in locations.size():
		if not location_cost_filtered(i, mapping_force):
			for cell in location_cells(i):
				if _costs[cell] != 255:
					_costs[cell] = mini(250, int(_costs[cell]) + 50)
	for index in 1100:
		var unit := military_record(index)
		# 46F300 list predicate474AC0 reads military flags+20 bit3.
		if int(unit["identity_index"]) < 0 or int(unit["state_code"]) == 0 or (int(unit["flags_raw"]) & 8) == 0:
			continue
		var cell := int(unit["cell_index"])
		if _costs[cell] != 255:
			var owner := int(unit["force_index"])
			var same := force_valid(mapping_force) and force_valid(owner) and canonical_force(owner) == canonical_force(mapping_force)
			_costs[cell] = mini(250, int(_costs[cell]) + (5 if same else 40))
	var left := maxi(0, mini(_line_start.x, _line_target.x) - 5)
	var top := maxi(0, mini(_line_start.y, _line_target.y) - 5)
	var right := mini(grid.width, maxi(_line_start.x, _line_target.x) + 5)
	var bottom := mini(grid.height, maxi(_line_start.y, _line_target.y) + 5)
	for x in range(left, right):
		for y in range(top, bottom):
			var distance := line_distance(_line_start, _line_target, Vector2i(x, y))
			# x87 FIST invalid on NaN produces 0x8000000000000000; its low
			# 32 bits are0 in the supplied CRT helper, then subtraction yields5.
			var bias := 5 - (0 if is_nan(distance) else int(distance))
			var cell: int = y * grid.width + x
			if bias > 0 and _costs[cell] != 255 and _costs[cell] >= 1:
				_costs[cell] = maxi(1, int(_costs[cell]) - bias)


func _mark_endpoint(endpoint: Dictionary, flag: int) -> void:
	var center := int(endpoint["cell_index"])
	_flags[center] |= flag
	if _costs[center] == 255:
		_costs[center] = 1
	for cell: int in endpoint["cells"]:
		if _costs[cell] == 255:
			_costs[cell] = 251


func _relax() -> void:
	# 477F70: reverse relaxation stops before assigning a flag1 neighbor.
	while not _frontier.is_empty():
		var current: int = _frontier.pop_front()
		var total := int(_totals[current])
		for candidate in _neighbors(current):
			if (_flags[candidate] & 1) != 0:
				return
			if (_flags[candidate] & 8) == 0 and (_flags[candidate] & 4) != 0:
				_totals[candidate] = mini(LIMIT, _totals[candidate])
			else:
				var cost := total + int(_costs[candidate])
				if cost < _totals[candidate]:
					_totals[candidate] = cost & 0xffff
					_insert_frontier(candidate)


func _insert_frontier(index: int) -> void:
	# 477D50 stores pointers to mutable nodes, including repeat insertions.
	# Preserve its two-direction scan; a heap with copied priorities differs.
	if _frontier.is_empty() or _totals[index] >= _totals[_frontier[-1]]:
		_frontier.append(index)
		return
	var total := int(_totals[index])
	if total - _totals[_frontier[0]] <= _totals[_frontier[-1]] - total:
		for i in _frontier.size():
			if total < _totals[_frontier[i]]:
				_frontier.insert(i, index)
				return
	else:
		for i in range(_frontier.size() - 1, -1, -1):
			if total >= _totals[_frontier[i]]:
				_frontier.insert(i + 1, index)
				return


func _neighbors(index: int) -> PackedInt32Array:
	var result := PackedInt32Array()
	var x: int = index % grid.width
	if x + 1 < grid.width and _costs[index + 1] != 255:
		result.append(index + 1)
	if index + grid.width < grid.record_count and _costs[index + grid.width] != 255:
		result.append(index + grid.width)
	if x - 1 >= 0 and _costs[index - 1] != 255:
		result.append(index - 1)
	if index - grid.width >= 0 and _costs[index - grid.width] != 255:
		result.append(index - grid.width)
	return result


func _backtrace(source: int) -> PackedInt32Array:
	var path := PackedInt32Array([source])
	var current := source
	while (_flags[current] & 2) == 0:
		var candidates := _neighbors(current)
		if candidates.is_empty():
			break
		var chosen := select_backtrace_candidate(candidates, _totals, _line_start, _line_target, grid.width, grid.record_count)
		if path.has(chosen):
			break
		path.append(chosen)
		current = chosen
	return path


static func select_backtrace_candidate(candidates: PackedInt32Array, totals: PackedInt32Array, start: Vector2i, target: Vector2i, width: int, count: int) -> int:
	# 47A1F0 intentionally does not measure the first candidate. Initial best
	# distance is mapping node count; equal distances preserve the chosen node.
	var chosen := candidates[0]
	var best_distance := float(count)
	for i in range(1, candidates.size()):
		var index := candidates[i]
		if totals[index] > totals[chosen]:
			continue
		var distance := line_distance(start, target, Vector2i(index % width, index / width))
		if totals[index] != totals[chosen] or distance < best_distance or is_nan(distance) or is_nan(best_distance):
			chosen = index
			best_distance = distance
	return chosen


static func line_distance(start: Vector2i, target: Vector2i, point: Vector2i) -> float:
	# 479E90 projects onto the unbounded line. It stores projected x/y as
	# doubles before subtracting the point delta and applying x87 FSQRT.
	var dx := float(target.x - start.x)
	var dy := float(target.y - start.y)
	var px := float(point.x - start.x)
	var py := float(point.y - start.y)
	var denominator := dx * dx + dy * dy
	if denominator == 0.0:
		return NAN
	var t := (py * dy + px * dx) / denominator
	var rx := t * dx - px
	var ry := t * dy - py
	return sqrt(ry * ry + rx * rx)


func _rect_cells(rect: Rect2i) -> PackedInt32Array:
	# 44AB30 uses bottom/right exclusive, row-major order.
	var cells := PackedInt32Array()
	for y in range(rect.position.y, rect.end.y):
		for x in range(rect.position.x, rect.end.x):
			assert(grid.contains_cell(Vector2i(x, y)))
			cells.append(y * grid.width + x)
	return cells
