class_name San9PersonStats
extends RefCounted
## Original44EF70 cache recomputation; source bases and runtime caches differ.
## Call with actual person+108 ordered Item refs and native rank definitions.
const Calc = preload("res://scripts/original/san_calc.gd")
const BASE_FIELDS := ["strength","intelligence","politics","leadership"]
const CACHE_FIELDS := ["native_field_50","native_field_58","native_field_60","native_field_68"]
const RANK_MASKS := [2,4,8,1]
#447D90's exact nine-entry jump table at447DBC, native item+38 values1..9.
const ITEM_ATTRIBUTE_TYPES := [1,0,3,3,2,3,-1,-1,2]

static func scaled_base(base: int, native_field_80: int) -> int:
	#44ED80: signed original muldiv and max(1), including x86 low32 product.
	var factor:=Calc.i32(Calc.mul_low32(Calc.i32(10-native_field_80),10))
	return Calc.max_i32(1,Calc.muldiv_i32(base,factor,100))

static func item_attribute_type(native_field_38: int) -> int:
	var value:=Calc.i32(native_field_38)
	return ITEM_ATTRIBUTE_TYPES[value-1] if value>=1 and value<=9 else -1

static func item_bonuses(person: Dictionary, items: Dictionary) -> Dictionary:
	#44D3B0: max per native attribute class, starting0; never sum duplicates.
	if not person.has("items") or person["items"]==null:
		return {"error":ERR_UNAVAILABLE,"required_native_field":"person+0x108 Item list"}
	var bonuses:=PackedInt32Array([0,0,0,0])
	for item_ref: int in person["items"]:
		if not items.has(item_ref):
			return {"error":ERR_UNAVAILABLE,"required_native_item_ref":item_ref}
		var item: Dictionary=items[item_ref]
		#Original checks447CE0 (type7/id/owner+4C), then actual CItemData RTTI.
		#No unknown/invalid list element may silently become a zero bonus.
		if not item.has("native_field_4c") or item["native_field_4c"]==null:
			return {"error":ERR_UNAVAILABLE,"required_native_field":"Item+0x4C validity operand","item_ref":item_ref}
		if int(item["native_field_4c"])==0 or int(item["identity_type_code"])!=7 or (int(item["identity_index"]) & 65535)==65535:
			return {"error":ERR_INVALID_DATA,"invalid_native_item_ref":item_ref}
		for field: String in ["native_field_38","native_field_44"]:
			if not item.has(field) or item[field]==null:
				return {"error":ERR_UNAVAILABLE,"required_native_field":field,"item_ref":item_ref}
		var native_type:=item_attribute_type(int(item["native_field_38"]))
		#Nativeclass0→leadership,1→strength,2→intelligence,3→politics.
		var attribute:=3 if native_type==0 else native_type-1
		if attribute>=0:
			bonuses[attribute]=Calc.max_i32(bonuses[attribute],int(item["native_field_44"]))
	return {"error":OK,"bonuses":bonuses}

static func attribute_value(person: Dictionary, native_attribute_type: int, mode: int, items: Dictionary, definitions: RefCounted) -> Dictionary:
	#44EF20/44EE30/44EE80/44EED0 respectively native attributes0/1/2/3.
	if native_attribute_type<0 or native_attribute_type>3:return {"error":ERR_INVALID_PARAMETER}
	var index:=3 if native_attribute_type==0 else native_attribute_type-1
	var field: String=CACHE_FIELDS[index] if mode==4 else BASE_FIELDS[index]
	if not person.has(field) or person[field]==null:return {"error":ERR_UNAVAILABLE,"required_native_field":field}
	var value:=Calc.i32(int(person[field]))
	if mode==1:
		var result:=item_bonuses(person,items)
		if int(result["error"])!=OK:return result
		value=Calc.i32(value+int(result["bonuses"][index]))
	elif mode==2:
		if not person.has("health_code") or person["health_code"]==null:
			return {"error":ERR_UNAVAILABLE,"required_native_field":"health_code"}
		value=scaled_base(value,int(person["health_code"]))
	elif mode==3:
		if not person.has("official_rank_index") or person["official_rank_index"]==null:
			return {"error":ERR_UNAVAILABLE,"required_native_field":"official_rank_index"}
		var rank_index:=int(person["official_rank_index"])
		if rank_index>=0 and rank_index<77:
			var rank: Dictionary=definitions.ranks[rank_index]
			if not rank.has("native_field_38") or rank["native_field_38"]==null:
				return {"error":ERR_UNAVAILABLE,"required_native_field":"rank+0x38"}
			if (int(rank["native_field_38"]) & (1<<native_attribute_type))!=0:
				if not rank.has("native_field_3c") or rank["native_field_3c"]==null:
					return {"error":ERR_UNAVAILABLE,"required_native_field":"rank+0x3C"}
				#44D790 mode3 includes a negative bonus;44EF70 refresh does not.
				value=Calc.i32(value+int(rank["native_field_3c"]))
	return {"error":OK,"value":value}

static func refresh(person: Dictionary, items: Dictionary, definitions: RefCounted) -> Dictionary:
	#44EF70 requires base4C/54/5C/64 and80. Cache is written only after all
	#operands are available, preventing partial writes from erasing an unknown.
	for field: String in BASE_FIELDS+["health_code","official_rank_index"]:
		if not person.has(field) or person[field]==null:
			return {"error":ERR_UNAVAILABLE,"required_native_field":field}
	var result:=item_bonuses(person,items)
	if int(result["error"])!=OK:return result
	var bonuses: PackedInt32Array=result["bonuses"]
	var rank_index:=int(person["official_rank_index"])
	var rank_bonus:=0
	var rank_mask:=0
	if rank_index>=0 and rank_index<77:
		var rank: Dictionary=definitions.ranks[rank_index]
		if not rank.has("native_field_3c") or rank["native_field_3c"]==null:
			return {"error":ERR_UNAVAILABLE,"required_native_field":"rank+0x3C"}
		rank_bonus=Calc.i32(int(rank["native_field_3c"]))
		if rank_bonus>0:
			if not rank.has("native_field_38") or rank["native_field_38"]==null:
				return {"error":ERR_UNAVAILABLE,"required_native_field":"rank+0x38"}
			rank_mask=int(rank["native_field_38"])
	var values:=PackedInt32Array()
	for index in 4:
		var value:=Calc.i32(scaled_base(int(person[BASE_FIELDS[index]]),int(person["health_code"]))+bonuses[index])
		if rank_bonus>0 and (rank_mask & RANK_MASKS[index])!=0:
			value=Calc.i32(value+rank_bonus)
		values.append(value)
	for index in 4:person[CACHE_FIELDS[index]]=values[index]
	return {"error":OK,"values":values}
