class_name San9UnitGeometry
extends RefCounted
## Original Unit footprint/position operations, not a render or path substitute.
##461500/461430/45E940,44AC00/41B8B0/41B910 and45E360/453280.
const Calc = preload("res://scripts/original/san_calc.gd")
const Membership = preload("res://scripts/original/person_membership.gd")
const RULES_PATH := "res://assets/original/unit-geometry-rules.json"
var troop_thresholds := PackedInt32Array()
var heading_16_to_8 := PackedByteArray()

func load_rules() -> Error:
	var rules: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(RULES_PATH))
	if str(rules["binary_sha256"]) != "d20794aeff67301ec2bf8c3becb1e9944c68c6c0588fbfd4bf04e8597f0e5028":
		return ERR_FILE_CORRUPT
	troop_thresholds = PackedInt32Array(rules["troop_thresholds"]["values"])
	heading_16_to_8 = PackedByteArray(rules["heading_16_to_8"]["values"])
	return OK

func direction_between(first: Vector2i, second: Vector2i) -> int:
	#44A0F0→44A000 integer16-way bins→449F80 source switch. No atan2.
	return int(heading_16_to_8[direction16_between(first,second)])

static func direction16_between(first: Vector2i, second: Vector2i) -> int:
	var x:=Calc.i32(second.x-first.x)
	var y:=Calc.i32(second.y-first.y)
	if x==0 and y==0:
		return 0
	if y<=0:
		var ay:=Calc.i32(-y) if y<0 else y
		if x>=0:
			if ay==0: return 4
			if x>=Calc.i32(ay*2): return 3
			if x>=ay: return 2
			return 1 if Calc.i32(x*2)>=ay else 0
		var ax:=Calc.i32(-x)
		if ax>Calc.i32(ay*2): return 12
		if ax>ay: return 13
		return 15 if Calc.i32(ax*2)<=ay else 14
	if x>0:
		if x>Calc.i32(y*2): return 4
		if x>y: return 5
		return 7 if Calc.i32(x*2)<=y else 6
	var ax:=Calc.i32(-x)
	if ax>=Calc.i32(y*2): return 11
	if ax>=y: return 10
	return 9 if Calc.i32(ax*2)>=y else 8

static func facing_sector_contains(first: Vector2i,second: Vector2i,heading: int,sector: int) -> bool:
	#44A110 uses the original sixteen integer bins and a signed remainder.
	#Sector8 accepts immediately;1..7 include both boundary bins.
	if sector==8:return true
	if sector<1 or sector>7:return false
	var relative:=Calc.i32(direction16_between(first,second)+Calc.mul_low32(Calc.i32(8-heading),2))%16
	return (relative>=0 and relative<=sector) or (relative>=16-sector and relative<=15)

func troop_side(soldiers: int) -> int:
	#45E940's signed comparisons. The six thresholds are real PE .data bytes.
	var value := Calc.i32(soldiers)
	if value <= 0:
		return 0
	var side := 4
	for threshold: int in troop_thresholds:
		if value < threshold:
			break
		side += 1
	return side

static func category4_side(native_field_70_definition_ordinal: int) -> int:
	#461430 reads Unit+70's valid definition ID; caller passes-1 for NULL.
	match native_field_70_definition_ordinal:
		21, 26: return 6
		22: return 8
		23: return 10
	return 4

func rebuild_after_soldiers(unit: Dictionary, map_dimensions: Vector2i, current_square_category: int, native_field_70_definition_ordinal: int) -> void:
	#461500 preserves bit0 objects. It otherwise zeroes rect, even when invalid.
	#This function does not call45E360: original v+C0 leaves current_square alone.
	if (int(unit["flags_raw"]) & 1) != 0:
		return
	var center := subcell_center(unit["subcell_rect"])
	unit["subcell_rect"] = Rect2i()
	var bounds := Rect2i(Vector2i.ZERO, map_dimensions * 5)
	if not bounds.has_point(center) or not Membership.military_valid(unit):
		return
	var side := category4_side(native_field_70_definition_ordinal) if current_square_category == 4 else troop_side(int(unit["soldiers"]))
	var rectangle := _move_center(Rect2i(0, 0, side, side), center)
	#41B910(mode0) moves into bounds, or shrinks an oversized dimension.
	unit["subcell_rect"] = _contain(rectangle, bounds)

static func set_subcell_position(unit: Dictionary, target: Vector2i, map_width: int) -> void:
	#44AC00: an all-zero rect becomes a point; otherwise retain dimensions/parity.
	var previous: Rect2i = unit["subcell_rect"]
	unit["subcell_rect"] = Rect2i(target, Vector2i.ZERO) if previous == Rect2i() else _move_center(previous, target)
	#v+74=45E360 computes native current_square.453260 only checks linear0..39999.
	unit["current_square_index"] = current_square_index(unit["subcell_rect"], map_width)

static func subcell_center(rectangle: Rect2i) -> Vector2i:
	return Vector2i(Calc.i32(rectangle.position.x + rectangle.end.x) / 2,
		Calc.i32(rectangle.position.y + rectangle.end.y) / 2)

static func current_square_index(rectangle: Rect2i, map_width: int) -> int:
	#44AF20→44AC70→449D50: center followed by signed truncation /5.
	#Do not add an x/y bounds test: original453280 flattens before453260's range.
	var center := subcell_center(rectangle)
	var index := Calc.i32(Calc.mul_low32(center.y / 5, map_width) + center.x / 5)
	return index if index >= 0 and index < 40000 else -1

static func _move_center(rectangle: Rect2i, target: Vector2i) -> Rect2i:
	#41B8B0 uses odd width/height point-rect then41B800(mode15) aligns centers.
	var end := rectangle.end
	var dx := Calc.i32(Calc.i32(target.x * 2 + (rectangle.size.x & 1)) - end.x - rectangle.position.x) / 2
	var dy := Calc.i32(Calc.i32(target.y * 2 + (rectangle.size.y & 1)) - end.y - rectangle.position.y) / 2
	return Rect2i(Vector2i(Calc.i32(rectangle.position.x + dx), Calc.i32(rectangle.position.y + dy)), rectangle.size)

static func _contain(rectangle: Rect2i, bounds: Rect2i) -> Rect2i:
	var position := rectangle.position
	var size := rectangle.size
	if bounds.size.x < size.x:
		position.x = bounds.position.x
		size.x = bounds.size.x
	elif position.x < bounds.position.x:
		position.x = bounds.position.x
	elif rectangle.end.x > bounds.end.x:
		position.x = bounds.end.x - size.x
	if bounds.size.y < size.y:
		position.y = bounds.position.y
		size.y = bounds.size.y
	elif position.y < bounds.position.y:
		position.y = bounds.position.y
	elif rectangle.end.y > bounds.end.y:
		position.y = bounds.end.y - size.y
	return Rect2i(position, size)
