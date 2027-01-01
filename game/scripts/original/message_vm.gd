class_name San9MessageVM
extends RefCounted
##565F60/565EB0 stream and567870 atoms over original PK bytes. Source Entity
##formatters supply byte strings; unsupported Entity/assignment branches stay
##unresolved. Preparation never changes the world or sends a notification.
const Calc=preload("res://scripts/original/san_calc.gd")
const Entities=preload("res://scripts/original/selection_entity_data.gd")
const Membership=preload("res://scripts/original/person_membership.gd")
var _texts
var _entities:=Entities.new()
var _world
var _context: Dictionary
var _buffers: Dictionary
var _source: Dictionary
var _raw: PackedByteArray
var _cursor: int
var _output: PackedByteArray
var _count: int
var _stop: bool
var _terminated: bool
var _capacity_stop: bool
var _error: String
var _return_stack: Array
var _if_depth: int
var _close_token_active: bool
var _call_count: int
var _jump_count: int
var _style_keep: int
var _style_other: int
var _random:=Calc.new()
var _random_base: int
var _random_atom_count: int
var _entity_value := Callable()
var _person_relation := Callable()

func load_original(texts) -> Error:
	_texts=texts
	return _entities.load_original(texts)

func prepare(world,message_id: int,arguments: Array,context: Dictionary={}) -> Dictionary:
	_world=world
	_context={"mode_global":world.head_mode_raw,"age_date_raw":world.calendar.date_raw}
	_context.merge(context,true)
	_entity_value=Callable()
	_person_relation=Callable()
	#567460 random atoms share the real Calc sequence, but preparation is
	#isolated. A gameplay transaction adopts the returned state in message
	#order only after each complete message resolves.
	_reset_expansion(int(context.get("random_state",world.calc.random_state)))
	for argument: Variant in arguments:
		var reference: int
		var kind: int
		if argument is Dictionary and argument["kind"]=="military":
			#The native1100 enumeration contains repeated low IDs; an explicit
			#component index preserves embedded/independent Unit identity.
			reference=int(argument["reference"])
			kind=5
			if not Membership.military_valid(world.militaries[reference]):continue
		else:
			reference=int(argument)
			if reference==-1:continue
			var type:=reference>>16
			kind={1:3,2:0,4:4,5:4,8:1}.get(type,-1)
			if type in [4,5] and not world.source_object_valid(reference):continue
			if type==2 and not Membership.person_valid(world.persons[reference]):continue
			if type==1:
				var force: Dictionary=world.forces[reference&65535]
				if int(force["identity_index"])==65535 or int(force["leader_person_index"])<0:continue
		if kind<0:
			_fail("Original message argument family is unresolved: "+str(reference))
			break
		if not _buffers.has(kind):_buffers[kind]=[]
		if _buffers[kind].size()<5:_buffers[kind].append(reference)
	return _expand(message_id)


## Expand the same source messages with values supplied by the current campaign.
func prepare_with_entities(texts, message_id: int, entity_value: Callable,
		person_relation: Callable, random_state: int, calendar_mode: int, numbers: Array[int] = [],
		event_flags: Dictionary = {}) -> Dictionary:
	_texts=texts
	_world=null
	_context={"calendar_mode":calendar_mode,"integer_buffers":numbers,"event_flags":event_flags}
	_entity_value=entity_value
	_person_relation=person_relation
	_reset_expansion(random_state)
	var message:=_expand(message_id)
	_entity_value=Callable()
	_person_relation=Callable()
	return message


func _reset_expansion(random_state: int) -> void:
	_random_base=Calc.u32(random_state)
	_random.random_state=_random_base
	_random_atom_count=0
	_buffers={}
	_output=PackedByteArray()
	_output.resize(1200)
	_output.fill(0)
	_count=0
	_stop=false
	_terminated=false
	_capacity_stop=false
	_error=""
	_return_stack=[]
	_if_depth=0
	_close_token_active=false
	_call_count=0
	_jump_count=0
	_style_keep=0
	_style_other=0


func _expand(message_id: int) -> Dictionary:
	_set_message(message_id)
	var initial_source:=_source
	var iterations:=0
	while not _stop and _error.is_empty() and iterations<9999:
		var byte:=_read()
		if byte<32:_control(byte)
		else:
			_write(byte)
			if byte>0xa0 and byte<0xfb:_write(_read())
		iterations+=1
	_write(0)
	return {"resolved":_error.is_empty() and (_terminated or _capacity_stop or _stop),"error":_error,
		"display_bytes":_output.slice(0,_output.find(0)+1),"native_output_count":_count,
		"source_cursor":int(_source.get("decoded_source_offset",0))+_cursor,"source_message":initial_source,
		"terminated":_terminated,"capacity_stop":_capacity_stop,"native_entry":"San9PK.exe566ED0/565EB0",
		"unicode_conversion":false,"random_state_before":_random_base,
		"random_state_after":_random.random_state,"random_atom_count":_random_atom_count}

func _set_message(message_id: int) -> void:
	_source=_texts.source_message(message_id)
	_raw=_source["raw"]
	_cursor=0

func _read() -> int:
	if _cursor>=_raw.size():
		_fail("Original message stream ended before its return token")
		return 0
	var byte:=int(_raw[_cursor])
	_cursor+=1
	return byte

func _rewind(count: int) -> void:
	if count<=_cursor:_cursor-=count

func _write(byte: int) -> void:
	if _count>=1198:
		_stop=true
		_capacity_stop=true
	else:_output[_count]=byte&255
	_count+=1

func _write_string(raw: PackedByteArray) -> void:
	for byte in raw:
		if byte==0:break
		_write(byte)

func _control(byte: int) -> void:
	_style_keep=0 #565BF0 clears+40 on entry, while+44 persists.
	match byte:
		1:_command()
		2,0x25:
			if byte==2:_rewind(1)
			var value:=_expression()
			var raw: PackedByteArray=value["raw"]
			if not raw.is_empty() and raw[0]!=0:_write_string(raw)
			elif value["value"]!=null:_write_string(str(Calc.u32(int(value["value"]))).to_ascii_buffer())
			else:_fail("Original numeric atom value is unresolved")
		5:
			_rewind(1)
			match _token():
				0x24:_return()
				0x69:_condition_block()
				0x65,0x6c:
					if _if_depth!=0:_skip_conditional(false)
				0x7b:pass
				0x7d:
					if _if_depth!=0:_if_depth=(_if_depth-1)&65535
				_:_stop=true
		8,9,10:_write(byte)
		0x1a,0x1b:
			var subtype:=_read()
			match subtype:
				0x42,0x43,0x46:
					_write(byte)
					_write(subtype)
					_write(_read())
				0x48:
					_style_keep=0
					_style_other=0
				0x4b:_style_keep=1
				0x6b:
					_style_keep=1
					_style_other=1

func _atom() -> Dictionary:
	var first:=_read()
	if first==2:
		var selector:=_read()
		#566440 maps byte201..255 to567460 operation0..54, by byte
		#addition55. It is a special scalar atom, not an Entity buffer slot.
		if selector>200:return _special_atom((selector+55)&255)
		if selector==140:
			#566190 calls this Message's v14=567870 with a NULL output buffer:
			#consume one nested atom, then format61C258 ESC[%d for DWORD<30.
			#The following literal 'b' belongs to the source message stream.
			var nested: Dictionary=_atom()
			if nested["value"]==null:
				_fail("Original colour atom scalar is unresolved")
				return {"value":0,"raw":PackedByteArray()}
			var colour:=Calc.u32(int(nested["value"]))
			var prefix:=PackedByteArray([27,91])
			if colour<30:prefix.append_array(str(colour).to_ascii_buffer())
			return {"value":0,"raw":prefix}
		if selector>100 and selector<110:
			#566440->566E30: integer slots have no following Entity field.
			#566F70 copies five caller DWORDs, including any caller stack tail.
			#Only explicitly supplied values are known; do not invent zeroes.
			var slot:=selector-101
			if slot>=6:return {"value":0,"raw":PackedByteArray()}
			var supplied: Array=_context.get("integer_buffers",[])
			if slot>=supplied.size():
				_fail("Original integer buffer slot is unresolved: "+str(slot))
				return {"value":null,"raw":PackedByteArray()}
			var value:=Calc.i32(int(supplied[slot]))
			#Source61C348 is %ld, while expression arithmetic uses DWORDs.
			return {"value":Calc.u32(value),"raw":str(value).to_ascii_buffer()}
		if selector>120 and selector<130:
			#566DF0 copies a source CString and returns scalar0, without a field.
			var slot:=selector-121
			if slot>=5:return {"value":0,"raw":PackedByteArray()}
			var supplied: Array=_context.get("string_buffers",[])
			if slot>=supplied.size():
				_fail("Original string buffer slot is unresolved: "+str(slot))
				return {"value":null,"raw":PackedByteArray()}
			var text: PackedByteArray=supplied[slot]
			var end:=text.find(0)
			if end<0:
				_fail("Original string buffer requires a NUL-terminated source")
				return {"value":null,"raw":PackedByteArray()}
			return {"value":0,"raw":text.slice(0,end+1)}
		var family: int=-1
		var slot: int=-1
		for group in 10:
			if selector>group*10 and selector<group*10+10:
				family=group
				slot=selector-group*10-1
				break
		#567870 routes selector61..69 through the same Building buffer.
		if family==6:family=4
		if _entity_value.is_valid():
			var field:=_read()
			var supplied: Variant=_entity_value.call(family,slot,field)
			if supplied is PackedByteArray:
				return {"value":0,"raw":supplied}
			if supplied is int:
				return {"value":supplied,"raw":PackedByteArray()}
			_fail("Original message atom is unresolved: %02x%02x" % [selector,field])
			return {"value":null,"raw":PackedByteArray()}
		if not _buffers.has(family) or slot<0 or slot>=_buffers[family].size():
			_fail("Original message object buffer is unresolved: "+str(selector))
			return {"value":null,"raw":PackedByteArray()}
		var reference: int=_buffers[family][slot]
		var field:=_read()
		if family==0 and field==0xf7:
			#567260's original special-field switch: Person+E8 bit0.
			#It is not Entity column197, and writes no formatter string.
			return {"value":int(_world.persons[reference]["flags_raw"])&1,"raw":PackedByteArray()}
		if field<0x20:
			_rewind(1)
			_fail("Original object-pointer expression has no engine scalar representation")
			return {"value":null,"raw":PackedByteArray()}
		var kind: String={0:"person",3:"force",4:"building",5:"military"}.get(family,"")
		if kind.is_empty():
			_fail("Original Entity family is unresolved: "+str(family))
			return {"value":null,"raw":PackedByteArray()}
		var column:=field-0x32
		var result: Dictionary
		if kind=="building":result=_entities.prepare_building_value(_world,reference,column)
		elif kind=="military":result=_entities.prepare_military_value(_world,reference,column)
		elif kind=="force" and column in [149,153]:result=_entities.prepare_force_value(_world,reference&65535,column)
		else:result=_entities.value_bytes(_world,kind,reference,column,_context)
		if not result["resolved"]:
			_fail("Original Entity value is unresolved: "+kind+" ref="+str(reference)+" column="+str(column)+" "+str(result.get("detail",result.get("error",""))))
			return {"value":null,"raw":PackedByteArray()}
		return {"value":result.get("value"),"raw":result["raw"]}
	if first==0x25 or (first>=0x30 and first<=0x39):
		var digits:=PackedByteArray()
		if first!=0x25:digits.append(first)
		for index in 10:
			var byte:=_read()
			if byte<0x30 or byte>0x39:
				_rewind(1)
				break
			digits.append(byte)
		#565220 calls source atol. Decimal input only, resulting32-bit LONG.
		var number: int=mini(digits.get_string_from_ascii().to_int(),2147483647)
		return {"value":number,"raw":PackedByteArray()}
	return {"value":0,"raw":PackedByteArray()}

func _person_argument() -> int:
	#5665C0 consumes prefix/1-based Person selector, then validates pointer.
	_read()
	var slot:=_read()-1
	if slot<0 or slot>=5:
		_fail("Original Person selector outside the current five-slot domain")
		return -1
	if _person_relation.is_valid():return slot
	if not _buffers.has(0) or slot>=_buffers[0].size():return -1
	var ref: int=_buffers[0][slot]
	return ref if Membership.person_valid(_world.persons[ref]) else -1

func _special_atom(operation: int) -> Dictionary:
	if operation in [0,1]:
		#567460 calls the same full expression evaluator for its argument.
		#Nativekakuritsu/rnd use kind11,salt1; small rnd bounds do not draw.
		var argument: Variant=_expression()["value"]
		if argument==null or not _error.is_empty():
			_fail("Original random atom argument is unresolved")
			return {"value":null,"raw":PackedByteArray()}
		_random_atom_count+=1
		var result: int=_random.kakuritsu(int(argument),11,1) if operation==0 else _random.rnd(int(argument),11,1)
		return {"value":result,"raw":PackedByteArray()}
	if _person_relation.is_valid() and operation in [3,5,6]:
		var first:=_person_argument()
		var second:=_person_argument()
		return {"value":int(_person_relation.call(operation,first,second)),"raw":PackedByteArray()}
	if operation==6:
		#567460→5665C0 twice→44D100. Original+3C special key1,
		#older parent/child or older shared nonNULL+94 parent; no affinity rule.
		var first:=_person_argument()
		var second:=_person_argument()
		var value:=0
		if first>=0 and second>=0:
			var a: Dictionary=_world.persons[first]
			var b: Dictionary=_world.persons[second]
			var year:=int(_world.calendar.date()["year"])
			var age_a:=Calc.i32(year+1-Calc.i32(int(a["native_field_48"])+130))
			var age_b:=Calc.i32(year+1-Calc.i32(int(b["native_field_48"])+130))
			var related:=int(a["identity_index"])==int(b["native_field_94"]) or int(a["native_field_94"])==int(b["identity_index"]) or (int(a["native_field_94"])!=-1 and int(a["native_field_94"])==int(b["native_field_94"]))
			value=int(int(a["native_field_3c"])==1 or (related and age_a>age_b))
		return {"value":value,"raw":PackedByteArray()}
	if operation==11:
		if _entity_value.is_valid():return {"value":int(_context.get("head_state",0)),"raw":PackedByteArray()}
		return {"value":Calc.u32(int(_world.head_state_raw)),"raw":PackedByteArray()} #567460 case0B→Head1232478+8.
	if operation==19:
		if _entity_value.is_valid():
			return {"value":int(_context["calendar_mode"]),"raw":PackedByteArray()}
		return {"value":Calc.u32(int(_world.calendar.mode_raw)),"raw":PackedByteArray()}
	if operation==20:
		var flag: Variant=_expression()["value"]
		var flags: Dictionary=_context.get("event_flags",{})
		if flags.has(flag):return {"value":int(flags[flag]),"raw":PackedByteArray()}
		if _world!=null and flag is int and flag in range(128):
			return {"value":int((_world.clock_flags[flag/32] & (1<<(flag%32)))!=0),"raw":PackedByteArray()}
	#Other567460 fields have distinct source contracts, not zero defaults.
	_fail("Original special scalar atom is unresolved: "+str(operation))
	return {"value":null,"raw":PackedByteArray()}

func _expression() -> Dictionary:
	var value:=_atom()
	for index in 9999:
		if _read()!=3:
			_rewind(1)
			break
		var operation:=_read()
		var right:=_atom()
		#Both atoms use the same native output scratch string; an empty second
		#string leaves the first string in place.
		if not right["raw"].is_empty():value["raw"]=right["raw"]
		if value["value"]==null or right["value"]==null:
			_fail("Original arithmetic requires an unresolved numeric Entity getter")
			break
		var a:=Calc.u32(int(value["value"]))
		var b:=Calc.u32(int(right["value"]))
		match operation:
			0x2b:a=Calc.u32(a+b)
			0x2d:a=Calc.u32(a-b)
			0x2a:a=Calc.u32(a*b)
			0x2f:
				if b!=0:a=a/b
			0x25:
				if b!=0:a=a%b
		value["value"]=a
	return value

func _command() -> void:
	match _read():
		0x43:
			_call_count+=1
			if _call_count<1001:
				if _return_stack.size()<128:_return_stack.append({"id":_source["requested_message_id"],"cursor":_cursor+2})
				_jump_message()
		0x4a:
			_jump_count+=1
			if _jump_count<1001:_jump_message()
		0x52:
			_expression()
			_return()
		0x53:
			var count: Variant=_expression()["value"]
			if count==null:_fail("Original skip count is unresolved")
			else:
				for index in int(count):_skip_statement()
		_:
			_fail("Original message virtual assignment branch is unresolved")

func _jump_message() -> void:
	var low:=_read()
	var high:=_read()
	_set_message((int(_source["requested_message_id"])&0x80000000)|low|(high<<8))

func _return() -> void:
	if _return_stack.is_empty():
		_stop=true
		_terminated=true
	else:
		var previous: Dictionary=_return_stack.pop_back()
		_set_message(int(previous["id"]))
		_cursor=int(previous["cursor"])

func _token() -> int:
	if _read()!=5:
		_rewind(1)
		return 255
	if _read()!=5:
		_rewind(2)
		return 255
	match _read():
		4:return 0x69
		5:return 0x24
		6:return 0x7b
		7:
			if _close_token_active:
				_close_token_active=false
				return 0x7d
			_close_token_active=true
			var next:=_token()
			_close_token_active=false
			if next!=0x65:
				if next!=255:_rewind(3)
				return 0x7d
		8:
			var next:=_token()
			if next==0x69:return 0x6c
			if next!=0x7b and next!=255:_rewind(3)
		9:return 0x6c
		_:
			_rewind(3)
			return 255
	return 0x65

func _comparison() -> bool:
	var left: Variant=_expression()["value"]
	if left==null:
		_fail("Original condition value is unresolved")
		return false
	if _read()!=4:
		_rewind(1)
		return int(left)!=0
	var operation:=_read()
	var right: Variant=_expression()["value"]
	if right==null:
		_fail("Original condition operand is unresolved")
		return false
	var a:=Calc.u32(int(left))
	var b:=Calc.u32(int(right))
	match operation:
		0x21:return a!=b
		0x3c:return a<b
		0x3d:return a==b
		0x3e:return a>b
		0x7b:return a<=b
		0x7d:return a>=b
	return false

func _condition() -> bool:
	var result:=_comparison()
	for index in 9999:
		if _read()!=6:
			_rewind(1)
			break
		var operation:=_read()
		var other:=_comparison()
		if operation==0x26:result=result and other
		elif operation==0x7c:result=result or other
	return result

func _condition_block() -> void:
	if _condition():
		if _token()==0x69:_condition_block()
		_if_depth=(_if_depth+1)&65535
	else:
		_if_depth=0
		_skip_statement()

func _skip_statement() -> void:
	for index in 9999:
		if not _error.is_empty():return
		var token:=_token()
		if token==0x24:return
		if token==0x69:_skip_statement()
		elif _read()==1:
			var command:=_read()
			if command==0x4a or command==0x43:
				_read()
				_read()

func _skip_conditional(enter_else: bool) -> void:
	var depth:=1
	for index in 9999:
		if not _error.is_empty():return
		var token:=_token()
		while token==255 and _error.is_empty():
			_read()
			token=_token()
		match token:
			0x65:
				if depth==1 and enter_else:
					_if_depth=(_if_depth+1)&65535
					return
			0x69:
				var next:=_token()
				while next==255 and _error.is_empty():
					_read()
					next=_token()
				if next==0x7b:depth+=1
				else:
					_skip_statement()
					_skip_statement()
			0x6c:
				if depth==1 and enter_else:return
			0x7d:depth-=1
		if depth==0:return

func _fail(message: String) -> void:
	if _error.is_empty():_error=message
