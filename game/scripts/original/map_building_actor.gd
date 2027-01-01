class_name San9MapBuildingActor
extends RefCounted
##522970/522C00 source building component owner and522930/522A20 bitmap.
##Original pointers become actual engine references; pixels stay in art.bin.
const Calc=preload("res://scripts/original/san_calc.gd")
const Crop=preload("res://scripts/original/startup_data.gd")
var actors: RefCounted
var owner: Dictionary
var command: Dictionary={}
var fields:=PackedByteArray()
var bitmap:=PackedByteArray()
var draw_list: RefCounted
var alive:=true
var dirty:=false

func _init(original_actors: RefCounted,owner_state: Dictionary) -> void:
	actors=original_actors
	owner=owner_state
	fields.resize(0x30)
	bitmap.resize(0x3c)
	write_i32(0,0x611440)
	write_i32(0x24,1)
	fields.encode_u16(0x28,0x7fff)
	bitmap.encode_u32(0,0x611404)
	bitmap.encode_u32(8,0xffffffff)
	bitmap.encode_u32(12,0xffffffff)

func initialize_component(source_command: Dictionary) -> Error:
	#522C00 loads the exact original image/crop before adoption/placement.
	var binding: Dictionary=actors.resource_ref(int(source_command["graphic_id"]))
	if binding.is_empty():return ERR_DOES_NOT_EXIST
	var source: Dictionary=actors.bitmap_data.image_info(str(binding["member"]),int(binding["image_index"]))
	var crop:=Crop.request_rect(int(source_command["graphic_id"]),int(binding["descriptor_u32"]),Vector2i(int(source["width"]),int(source["height"])))
	command=source_command.duplicate()
	bitmap.encode_u16(4,Calc.u16(crop.size.x))
	bitmap.encode_u16(6,Calc.u16(crop.size.y))
	bitmap.encode_u32(12,Calc.u32(int(command["graphic_id"])))
	bitmap.encode_u32(0x10,1)
	bitmap.encode_u32(0x14,Calc.u32(int(command["mode"])))
	for row: Array in [[0x20,crop.position.x],[0x24,crop.position.y],[0x28,crop.end.x],[0x2c,crop.end.y]]:
		bitmap.encode_u32(int(row[0]),Calc.u32(int(row[1])))
	bitmap.encode_u32(0x38,Calc.u32(int(command["effects"])))
	set_position(command["position"])
	set_draw_order(int(command["draw_order"]))
	write_i32(0x1c,0x16)
	write_i32(0x18,int(command["aux_flags"]))
	return OK

func write_i32(offset: int,value: int) -> void:
	fields.encode_u32(offset,Calc.u32(value))

func read_i32(offset: int) -> int:
	return fields.decode_s32(offset)

func position() -> Vector2i:
	return Vector2i(read_i32(4),read_i32(8))

func draw_order() -> int:
	return read_i32(12)

func set_position(point: Vector2i) -> void:
	write_i32(4,point.x)
	write_i32(8,point.y)
	if not command.is_empty():command["position"]=point
	dirty=true

func set_draw_order(value: int) -> void:
	value=Calc.i32(value)
	if value==draw_order():return
	write_i32(12,value)
	if not command.is_empty():command["draw_order"]=value
	if draw_list!=null:draw_list.reorder(self)

func set_effect(mask: int,value: int) -> void:
	#522BC0->522AF0 only marks the owner dirty when the bitmap bits change.
	var before:=bitmap.decode_u32(0x38)
	var after:=Calc.u32(before|mask) if value!=0 else Calc.u32(before&~mask)
	if before==after:return
	bitmap.encode_u32(0x38,after)
	command["effects"]=after
	dirty=true

func draw(surface: RefCounted,clip: Rect2i,viewport_origin: Vector2i,use_mmx: bool) -> Error:
	#5BF500 invokes the adopted522A20 bitmap at the original owner point.
	if draw_order()<0 or command.is_empty():return OK
	return actors.draw_command(surface,command,clip,viewport_origin,use_mmx)

func destroy() -> void:
	#522990->5BF090 releases its adopted bitmap through5B9A60.
	command={}
	bitmap.encode_u32(0,0x601e00)
	bitmap.encode_u32(0x10,0)
	write_i32(0,0x601e00)
	alive=false
