class_name San9MapSeparationEffect
extends "res://scripts/original/map_bitmap_actor.gd"
##53BEE0 exact source separation graphic/center/delay/one-shot initialization.

func _init(original_actors: RefCounted,tick: int) -> void:
	super(original_actors,tick,1)

func initialize_original(source_sprite: RefCounted,delay: int,tick: int) -> Error:
	var kind: int=source_sprite.read_i32(0x74)
	var group: int=actors.unit_effect_group(kind)
	var graphic:=5639 if group<0 else int(actors.rules["separation_effect_graphics"][group])
	var columns:=4 if group<0 else 8
	var mode:=0x40 if group<0 else 0x8004
	var binding: Dictionary=actors.resource_ref(graphic)
	if binding.is_empty():return ERR_DOES_NOT_EXIST
	var image: Dictionary=actors.bitmap_data.image_info(str(binding["member"]),int(binding["image_index"]))
	var size:=Vector2i(int(image["width"]),int(image["height"]))
	var cell:=Vector2i(size.x/columns,size.y)
	#53C6D0 centers the actual source bitmap bounds, including signed/odd
	#coordinate truncation. It does not use the logical Unit RECT center.
	var source_command: Dictionary=source_sprite.command()
	var source_ref: Dictionary=actors.resource_ref(int(source_command["graphic_id"]))
	var source_image: Dictionary=actors.bitmap_data.image_info(str(source_ref["member"]),int(source_ref["image_index"]))
	var source_crop:=Crop.request_rect(int(source_command["graphic_id"]),int(source_ref["descriptor_u32"]),Vector2i(int(source_image["width"]),int(source_image["height"])))
	var source_cell:=Crop.cell_rect(source_crop.size,1,8,0).size
	var point: Vector2i=source_command["position"]
	var center:=Vector2i(Calc.i32(Calc.i32(point.x+point.x)+source_cell.x)/2,Calc.i32(Calc.i32(point.y+point.y)+source_cell.y)/2)
	set_position(center-Vector2i(cell.x/2,cell.y/2))
	set_draw_order(Calc.i32(source_sprite.draw_order()+1))
	write_i32(0x30,125)
	write_i32(0x3c,1)
	write_i32(0x40,columns)
	write_i32(0x44,columns)
	fields.encode_u16(0x28,0)
	write_i32(0x60,delay)
	write_i32(0x64,tick)
	#530DC0's final20000100 overwrites the earlier delay flag80000.
	write_i32(0x18,0x20000100)
	bitmap.encode_u32(0,0x625660)
	bitmap.encode_u16(4,size.x)
	bitmap.encode_u16(6,size.y)
	bitmap.encode_u32(8,0xffffffff)
	bitmap.encode_u32(12,graphic)
	bitmap.encode_u32(0x10,1)
	bitmap.encode_u32(0x14,mode)
	bitmap.encode_u32(0x28,size.x)
	bitmap.encode_u32(0x2c,size.y)
	bitmap.encode_u16(0x38,1)
	bitmap.encode_u16(0x3a,columns)
	bitmap.encode_u16(0x40,cell.y)
	bitmap.encode_u16(0x42,cell.x)
	command={"graphic_id":graphic,"position":position(),"draw_order":draw_order(),
		"rows":1,"columns":columns,"frame":0,"mode":mode,"effects":0,
		"aux_flags":0x20000100,"native_actor_type":0}
	return OK

