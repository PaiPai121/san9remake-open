class_name San9MapFlagActor
extends RefCounted
##5388F0/538960 original compound flag owner, bitmap and specialized clock.
##The source shadow/body/emblem remain separate original draw calls.
const Calc=preload("res://scripts/original/san_calc.gd")
const Sprite=preload("res://scripts/original/unit_sprite.gd")
var actors: RefCounted
var owner: Dictionary
var fields:=PackedByteArray()
var bitmap:=PackedByteArray()
var draw_list: RefCounted
var alive:=true
var dirty:=false
var independent:=false
var color:=0
var emblem:=-1

func _init(original_actors: RefCounted,owner_state: Dictionary,is_unit: bool) -> void:
	actors=original_actors
	owner=owner_state
	independent=is_unit
	fields.resize(0x64 if independent else 0x5c)
	bitmap.resize(0x50)
	write_i32(0,0x616b98 if independent else 0x616b58)
	write_i32(0x24,1)
	fields.encode_u16(0x28,0x7fff)
	write_i32(0x34,0x10000)
	write_i32(0x4c,-1)

func initialize_original(facing: int,ordinal: int,original_rng: RefCounted) -> Error:
	#5389E0 always creates the body, optional emblem and shadow before adoption,
	#even when the current direction suppresses the emblem's actual draw.
	color=int(owner["flag_color"])
	emblem=int(owner["flag_emblem"])
	var rules: Dictionary=actors.rules["flag_rules"]
	var body:=int(rules["body_graphic_base"])+color
	var required: Array[int]=[int(rules["shadow_graphic"]),body]
	if emblem>=0 and emblem<int(rules["emblem_count"]):required.append(int(rules["emblem_graphic_bases"][int(rules["emblem_bank_by_color"][color])])+emblem)
	for graphic in required:
		if actors.resource_ref(graphic).is_empty():return ERR_DOES_NOT_EXIST
	var binding: Dictionary=actors.resource_ref(body)
	var image: Dictionary=actors.bitmap_data.image_info(str(binding["member"]),int(binding["image_index"]))
	var width:=int(image["width"])
	var height:=int(image["height"])
	bitmap.encode_u32(0,0x6001c0)
	bitmap.encode_u16(4,int(rules["map_bitmap_size"][0]))
	bitmap.encode_u16(6,int(rules["map_bitmap_size"][1]))
	bitmap.encode_u32(8,0xffffffff)
	bitmap.encode_u32(0xc,body)
	bitmap.encode_u32(0x10,1)
	bitmap.encode_u32(0x28,width)
	bitmap.encode_u32(0x2c,height)
	bitmap.encode_u16(0x38,8)
	bitmap.encode_u16(0x3a,4)
	bitmap.encode_u16(0x40,height/8)
	bitmap.encode_u16(0x42,width/4)
	write_i32(0x30,142)
	write_i32(0x3c,8)
	write_i32(0x40,4)
	write_i32(0x44,32)
	fields.encode_u16(0x28,facing*4+original_rng.rnd(4,11,1))
	write_i32(0x1c,0x17 if independent else 0x16)
	if independent:write_i32(0x60,ordinal)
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
	dirty=true

func set_draw_order(value: int) -> void:
	value=Calc.i32(value)
	if value==draw_order():return
	write_i32(12,value)
	if draw_list!=null:draw_list.reorder(self)

func place_unit(has_e900_pane: bool,pane_field138: int) -> bool:
	#538B00/538990 dispatch actual owner v+24->52F170->5245A0.
	var anchor: Vector2i=actors.unit_anchor_point(owner,has_e900_pane,pane_field138)
	var selected: Dictionary=actors.unit_flag_anchor(anchor,anchor.y+30100,int(owner["sprite_types"][0]),int(owner["facing_code"]),read_i32(0x60))
	if not selected["valid"]:return false
	set_position(selected["position"])
	set_draw_order(int(selected["draw_order"]))
	return true

func follow_unit(has_e900_pane: bool,pane_field138: int) -> bool:
	#538BA0 refreshes point/order and writes direction*columns. It retains
	#the previous clock fields and discards the old random frame phase.
	if not place_unit(has_e900_pane,pane_field138):return false
	fields.encode_u16(0x28,int(owner["facing_code"])*read_i32(0x40))
	return true

func advance_clock(tick: int) -> bool:
	#Whole53DB10 plus538920 advances once, regardless of elapsed steps.
	var now:=Calc.u32(tick)
	if read_i32(0x38)==0:
		write_i32(0x34,Sprite.decode_start_tick(fields.decode_u32(0x34),now))
		write_i32(0x38,1)
	if Calc.u32(now-fields.decode_u32(0x34))<fields.decode_u32(0x30):return true
	write_i32(0x34,now)
	fields.encode_u16(0x28,actors.next_flag_frame(int(fields.decode_u16(0x28))))
	dirty=true
	return true

func draw(surface: RefCounted,clip: Rect2i,viewport_origin: Vector2i,use_mmx: bool) -> Error:
	if not alive or draw_order()<0 or (bitmap.decode_u32(0x14)&1)!=0:return OK
	var frame:=int(fields.decode_u16(0x28))&0x7fff
	bitmap.encode_u16(0x3c,frame/4)
	bitmap.encode_u16(0x3e,frame%4)
	for command: Dictionary in actors.flag_frame_components(color,emblem,frame,position(),draw_order()):
		var error: Error=actors.draw_command(surface,command,clip,viewport_origin,use_mmx)
		if error!=OK:return error
	return OK

func destroy() -> void:
	#538910->53D5E0->5BF090 destroys the adopted compound bitmap and parts.
	owner={}
	bitmap=PackedByteArray()
	write_i32(0,0x601e00)
	alive=false
