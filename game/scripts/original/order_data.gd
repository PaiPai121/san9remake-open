class_name San9OrderData
extends RefCounted
## The native24-byte command's five payload dwords; vtable is not serialized.
##46BB10/46B970 defaults;46B940 copy;46B7E0/46B420/46B480/46BF20 constructors.
## This is command data, without invented execution or cancellation rules.
const Calc = preload("res://scripts/original/san_calc.gd")
const LABEL_SCHEMA := "res://assets/original/scenarios/schema.json"

var subject_ref_raw: int = -1 # native+04, tagged object ID, not an assumed person.
var target_ref_raw: int = -1 # native+08
var type_code: int = -1 # native+0C
var option_raw: int = -1 # native+10
var elapsed_raw: int = 0 # native+14

func set_subject(command_type: int, tagged_object_id: int) -> void:
	#46B7E0 receives(type,object*) and copies object's ID from object+4.
	type_code = Calc.i32(command_type)
	subject_ref_raw = Calc.i32(tagged_object_id)
	target_ref_raw = -1
	option_raw = -1
	elapsed_raw = 0

func copy_from(other: San9OrderData) -> void:
	#46B940 deliberately copies payload, retaining the destination vtable.
	subject_ref_raw = other.subject_ref_raw
	target_ref_raw = other.target_ref_raw
	type_code = other.type_code
	option_raw = other.option_raw
	elapsed_raw = other.elapsed_raw

func payload_words() -> PackedInt32Array:
	return PackedInt32Array([subject_ref_raw, target_ref_raw, type_code, option_raw, elapsed_raw])

func change_type_effects(command_type: int, reinitialize_payload: bool = false) -> Dictionary:
	#45EC50, as used by the ordinary Unit loader(type,0). Invalid types force a
	#reset even when the caller's second argument is0. Valid-1 alone does not.
	var value := Calc.i32(command_type)
	var reset := reinitialize_payload
	if value < -1 or value >= 71:
		value = -1
		reset = true
	type_code = value
	if reset:
		subject_ref_raw = -1
		target_ref_raw = -1
		option_raw = -1
		elapsed_raw = 0
	return {"reference_7c": -1} if reset else {}

func effective_payload(military_status: int, reference_at_64_id: int, derive_for_status: bool = true) -> PackedInt32Array:
	#45EED0: for raw military status4(偽報)/7(潰敗), a nonzero second
	#argument builds46BF20's撤退52 from the object pointer at host+64.
	#Caller supplies that referenced object's actual tagged ID, not a person ID.
	if derive_for_status and (military_status == 4 or military_status == 7):
		return PackedInt32Array([Calc.i32(reference_at_64_id), -1, 52, -1, 0])
	return payload_words()

static func displayed_military_status(raw_status: int, combat_predicate: bool) -> int:
	#45EBF0 does not change stored state:一般1 displays交戰2 when v+90 is true.
	return 2 if raw_status == 1 and combat_predicate else raw_status

func current_type(military_status: int) -> int:
	#461C00 requests45EED0's effective command, not always stored+58.
	return 52 if military_status == 4 or military_status == 7 else type_code

func execution_sort_key(native_metric: int, military_status: int) -> int:
	#50A0E0/463B70: only effective command types38..52 contribute this key.
	#The metric must be the real45EB90 result; it is not assumed to be speed.
	var effective_type := current_type(military_status)
	if effective_type < 38 or effective_type > 52:
		return 0
	return Calc.i32((Calc.limsub_i32(255, native_metric) << 8) + effective_type)

func withdrawn_progress(current_progress: int, direct_days: int, rounded_days: int, military_status: int) -> int:
	#4632D0 arithmetic only. The caller must obtain both distances through the
	#original44A3C0/41D360 chain and preserve that routine's other side effects.
	var direct := Calc.i32(direct_days)
	var rounded := Calc.i32(rounded_days)
	var progress := Calc.i32(current_progress)
	var effective_type := current_type(military_status)
	if effective_type == 23 or (effective_type > 32 and effective_type < 37):
		if progress <= rounded:
			return Calc.limsub_i32(rounded, Calc.max_i32(progress, Calc.i32(rounded - direct)))
	elif progress <= direct:
		return Calc.limsub_i32(direct, progress)
	return direct

func assignment_effects(previous_flags: int) -> Dictionary:
	#461E40 assigns the payload, clears unit+7C via45E3B0, then52ED60 sets
	#unit flags+20 bit0x1000000 and, for native types21..37, bit0x2.
	var flags := Calc.u32(previous_flags) | 0x1000000
	if type_code >= 21 and type_code <= 37:
		flags |= 2
	return {"order_payload": payload_words(), "flags_raw": flags, "reference_7c": -1}

func personnel_countdown(current_progress: int, military_status: int) -> int:
	#50B100 selects473EB0's effective types21..37; positiveUnit+44 decreases1.
	#This is one operation inside50E8F0, not a complete day or order completion.
	var progress := Calc.i32(current_progress)
	var effective_type := current_type(military_status)
	if effective_type >= 21 and effective_type <= 37 and progress > 0:
		return Calc.limsub_i32(progress, 1)
	return progress

static func personnel_position_step(position: Vector2i, target: Vector2i, native_metric: int) -> Vector2i:
	#493060 after the actual effective command v+4 provides target,44ABB0 provides
	#position, and45EB90 provides metric. Native coordinate domain is subcells.
	#This line step belongs to personnel actions, not military pathfinding.
	var dx := Calc.i32(target.x - position.x)
	var dy := Calc.i32(target.y - position.y)
	var distance := Calc.sqr(Calc.i32(Calc.mul_low32(dx, dx) + Calc.mul_low32(dy, dy)))
	if distance <= 0:
		return position
	if distance <= Calc.i32(native_metric):
		return target
	return Vector2i(Calc.i32(position.x + Calc.muldiv_i32(dx, native_metric, distance)),
		Calc.i32(position.y + Calc.muldiv_i32(dy, native_metric, distance)))

static func original_type_ref(command_type: int) -> Dictionary:
	#461C90->568260 validates0..70 then indexes the original EXE's66AA40 table.
	if command_type < 0 or command_type >= 71:
		return {}
	var schema: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(LABEL_SCHEMA))
	return schema["order_labels"][command_type].duplicate(true)
