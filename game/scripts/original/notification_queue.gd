class_name San9NotificationQueue
extends RefCounted
## CMainmapView+F8 ordered messages, frozen type1/7/8 and removal motions.
##App+98C history belongs only to actual message entries.
## Queueing is independent of presentation; an entry remains pending until the
## real map host consumes it. No synthetic notification text or font is used.
const Calc=preload("res://scripts/original/san_calc.gd")
var pending: Array[Dictionary]=[]
var history: Array[Dictionary]=[]

func enqueue_prepared(world,event: Dictionary) -> Error:
	var batch:=prepare_events(world,[event])
	if int(batch["error"])!=OK:return int(batch["error"]) as Error
	append_prepared_events(batch["plans"])
	return OK

static func prepare_events(world,events: Array) -> Dictionary:
	var plans: Array[Dictionary]=[]
	for event: Dictionary in events:
		var message: Dictionary=event["text"]
		if not bool(message["resolved"]):return {"error":ERR_UNAVAILABLE}
		var plan:=prepare(world,message["display_bytes"],int(event["style"]),int(event["square_index"]),int(event["force_index"]))
		if int(plan["error"])!=OK:return plan
		plans.append(plan)
	return {"error":OK,"plans":plans}

func append_prepared_events(plans: Array) -> void:
	for plan: Dictionary in plans:
		if not bool(plan["queued"]):continue
		pending.append(plan["entry"])
		if plan.has("history"):history.append(plan["history"])

func append_ui_command_original(command: int,parameter: int) -> void:
	#52CE10 ->5374E0/537520:16-byte type10, not248-byte type0 speech.
	pending.append({"type_code":10,"command_raw":Calc.i32(command),"parameter_raw":Calc.i32(parameter)})

func append_empty_execution_rows_original() -> void:
	#537230/537480: count0 reads no uninitialized+0C..FB payload.
	pending.append({"type_code":14,"count_raw":0})

func clear_application_history_original() -> void:
	#4328C0 adjusts App by98C, then4318F0 removes/frees its80h records.
	#The View+F8 pending FIFO is independent and remains untouched.
	history.clear()

func append_map_removal(source_index: int,transfer_index: int,independent_unit: bool) -> void:
	#52CF40/52D450 ->535200 ->5D06F0 share the SAME MainMap+F8 AddTail
	#flow as52DBF0 messages. These motion entries do not create history text.
	pending.append({"type_code":9 if independent_unit else 21,
		"source_index":Calc.i32(source_index),"transfer_index":Calc.i32(transfer_index)})

func append_map_unit_change(snapshot: PackedByteArray) -> void:
	#52DF80->537B30/537B70 snapshots124 actual bytes at enqueue time.
	pending.append({"type_code":8,"snapshot":snapshot.duplicate()})

static func prepare_unit_movement(world: RefCounted,actor_world: RefCounted,military_index: int,subcell_point: Vector2i) -> Dictionary:
	#52CFC0 ->449E20/536050/52F9E0. Freeze source fields at enqueue time.
	var military: Dictionary=world.militaries[military_index]
	var types: Dictionary=actor_world._unit_types(world,military)
	if int(types["error"])!=OK:return types
	var x:=Calc.i32(Calc.mul_low32(Calc.i32(subcell_point.x-subcell_point.y),64))/10
	x=Calc.i32(x+Calc.i32(Calc.mul_low32(world.map_dimensions.x,64))/2)
	var y:=Calc.i32(Calc.mul_low32(Calc.i32(subcell_point.x+subcell_point.y+1),32))/2/5
	return {"error":OK,"entry":{"type_code":1,"unit_identity":int(military["identity_index"]),
		"projected_point":Vector2i(x,y),"sprite_types":types["types"].duplicate(),
		"size_index":military["subcell_rect"].size.x-4}}

func append_map_unit_movement(entry: Dictionary) -> void:
	var frozen:=entry.duplicate()
	frozen["sprite_types"]=entry["sprite_types"].duplicate()
	pending.append(frozen)

func append_map_building_change(snapshot: PackedByteArray) -> void:
	#52D4D0->534F10/534E40 freezes the actual78h building snapshot.
	pending.append({"type_code":7,"snapshot":snapshot.duplicate()})

static func prepare(world,text: PackedByteArray,style: int,square_index: int,force_index: int) -> Dictionary:
	#52DBF0 skips a null/invalid source square before allocating or logging.
	if square_index<0 or square_index>=world.grid.record_count:return {"error":OK,"queued":false}
	var color: int=-1
	if force_index>=0:
		var force: Dictionary=world.forces[force_index]
		if int(force["identity_type_code"])==1 and int(force["identity_index"])!=65535 and int(force["leader_person_index"])>=0:
			#43F9D0 and43F920 each use the source one-hop canonical Force.
			var parent: Dictionary=world.forces[int(force["parent_force_index"])]
			if (int(parent["flags_raw"])&1)!=0:color=int(parent["color_index"])
	var position:=Vector2i(square_index%world.map_dimensions.x,square_index/world.map_dimensions.x)
	var entry: Dictionary={"type_code":12,"text_bytes":normalize_text(text),"style_raw":Calc.i32(style),
		"square_position":position,"color_index":color}
	#536970 writes fields after536850. The history gets the resulting C string,
	#not the pre-conversion VM output.431840 copies120 bytes and forces byte119=0.
	var record:=comparison_record_bytes(entry)
	var source:=record.slice(8,record.find(0,8)+1)
	var fixed:=PackedByteArray()
	fixed.resize(120)
	fixed.fill(0)
	for index in mini(source.size(),119):fixed[index]=source[index]
	return {"error":OK,"queued":true,"entry":entry,
		"history":{"text_buffer":fixed,"style_raw":Calc.i32(style),"color_index":color}}

static func normalize_text(raw: PackedByteArray) -> PackedByteArray:
	#536850 preserves literal bytes and converts the original inline escapes.
	#In particular name4b becomes27m +0b; an unnumbered b becomes m +b.
	var output:=PackedByteArray()
	var cursor:=0
	while raw[cursor]!=0 and output.size()<=118:
		if raw[cursor]!=0x1b:
			output.append(raw[cursor])
			cursor+=1
			continue
		output.append(0x1b)
		output.append(raw[cursor+1])
		cursor+=2
		var byte:=int(raw[cursor])
		var numbered:=not byte in [0x6d,0x62,0x73,0x75]
		if numbered:
			var number:=0
			while not byte in [0x6d,0x62,0x73,0x75]:
				number=(number*10+byte-0x30)&255
				cursor+=1
				byte=raw[cursor]
			if number==1:number=28
			elif number==4:number=27
			var tens: int=(number%100)/10
			if tens!=0:output.append(tens+0x30)
			output.append(number%10+0x30)
		if byte in [0x62,0x73]:
			output.append(0x6d)
			cursor+=1
			output.append_array(PackedByteArray([0x1b,0x5b]))
			if numbered:output.append(0x30)
			output.append(0x62)
		else:
			output.append(byte)
			cursor+=1
	output.append(0)
	return output

static func comparison_record_bytes(entry: Dictionary) -> PackedByteArray:
	#Native ABI encoding for source comparisons only; no source vtable is
	#dereferenced or executed by the modern runtime.
	var raw:=PackedByteArray()
	var kind:=int(entry["type_code"])
	if kind==10:
		raw.resize(16)
		raw.encode_u32(0,0x6167fc);raw.encode_u32(4,10)
		raw.encode_s32(8,int(entry["command_raw"]));raw.encode_s32(12,int(entry["parameter_raw"]))
		return raw
	if kind==1:
		raw.resize(0x2c)
		raw.encode_u32(0,0x6164f4)
		raw.encode_u32(4,1)
		raw.encode_s32(8,int(entry["unit_identity"]))
		var point: Vector2i=entry["projected_point"]
		raw.encode_s32(12,point.x)
		raw.encode_s32(16,point.y)
		for index in 5:raw.encode_s32(0x14+index*4,int(entry["sprite_types"][index]))
		raw.encode_s32(0x28,int(entry["size_index"]))
		return raw
	if kind==0:
		#537070/5370C0. NULL names define only their first byte; unused
		#name tails andF7 padding here are zero storage, not source evidence.
		raw.resize(0xf8)
		raw.fill(0)
		raw.encode_u32(0,0x61677c)
		for field: Array in [[8,"field_08_raw"],[12,"field_0c_raw"],[16,"field_10_raw"],[20,"field_14_raw"],[24,"field_18_raw"]]:
			raw.encode_s32(int(field[0]),int(entry[field[1]]))
		_copy_fixed(raw,0x1c,entry["text_bytes"],201)
		_copy_fixed(raw,0xe5,entry["name1_bytes"],9)
		_copy_fixed(raw,0xee,entry["name2_bytes"],9)
		return raw
	if kind==13:
		raw.resize(0xfc)
		raw.fill(0)
		raw.encode_u32(0,0x61673c)
		raw.encode_u32(4,13)
		raw.encode_u32(8,Calc.u32(int(entry["trait_raw"])))
		raw.encode_u32(12,Calc.u32(int(entry["portrait_index"])))
		raw.encode_u32(16,Calc.u32(int(entry["field_10_raw"])))
		_copy_fixed(raw,0x14,entry["text_bytes"],0xc9)
		_copy_fixed(raw,0xdd,entry["name_bytes"],9)
		raw.encode_u32(0xe8,Calc.u32(int(entry["color_index"])))
		var point: Vector2i=entry["map_position"]
		raw.encode_u32(0xec,Calc.u32(point.x))
		raw.encode_u32(0xf0,Calc.u32(point.y))
		raw.encode_u32(0xf4,Calc.u32(int(entry["follow_military_index"])))
		raw.encode_u32(0xf8,Calc.u32(int(entry["field_f8_raw"])))
		return raw
	if kind==7 or kind==8:
		raw.resize(8)
		raw.encode_u32(0,0x61632c if kind==7 else 0x61698c)
		raw.encode_u32(4,kind)
		raw.append_array(entry["snapshot"])
		return raw
	if kind==9 or kind==21:
		raw.resize(16)
		raw.encode_u32(0,0x6169a0 if kind==9 else 0x616340)
		raw.encode_u32(4,kind)
		raw.encode_u32(8,Calc.u32(int(entry["source_index"])))
		raw.encode_u32(12,Calc.u32(int(entry["transfer_index"])))
		return raw
	raw.resize(0x90)
	raw.fill(0)
	raw.encode_u32(0,0x616634)
	raw.encode_u32(4,int(entry["type_code"]))
	var text: PackedByteArray=entry["text_bytes"]
	for index in text.size():raw[8+index]=text[index]
	raw.encode_u32(0x80,Calc.u32(int(entry["color_index"])))
	raw.encode_u32(0x84,Calc.u32(int(entry["style_raw"])))
	var position: Vector2i=entry["square_position"]
	raw.encode_u32(0x88,Calc.u32(position.x))
	raw.encode_u32(0x8c,Calc.u32(position.y))
	return raw

static func _copy_fixed(destination: PackedByteArray,offset: int,source: PackedByteArray,count: int) -> void:
	#5350F0 copies bytes and NUL-pads the complete count, then forces the
	#last byte NUL. Type13 uses this directly; it does not use536850 escapes.
	var end:=source.find(0)
	assert(end>=0)
	for index in mini(end,count-1):destination[offset+index]=source[index]

static func fixed_cstring(source: PackedByteArray,count: int) -> PackedByteArray:
	var end:=source.find(0)
	assert(end>=0)
	var result:=source.slice(0,mini(end,count-1))
	result.append(0)
	return result

static func comparison_history_bytes(entry: Dictionary) -> PackedByteArray:
	var raw: PackedByteArray=entry["text_buffer"].duplicate()
	raw.resize(128)
	raw.encode_u32(120,Calc.u32(int(entry["style_raw"])))
	raw.encode_u32(124,Calc.u32(int(entry["color_index"])))
	return raw
