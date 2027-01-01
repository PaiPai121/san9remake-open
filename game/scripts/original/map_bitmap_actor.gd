class_name San9MapBitmapActor
extends RefCounted
##532160 original generic bitmap map actor, adoption, delay and53DA30 clock.
##Owner pointers become live references; original image/crop/mode stay intact.
const Calc=preload("res://scripts/original/san_calc.gd")
const Sprite=preload("res://scripts/original/unit_sprite.gd")
const Crop=preload("res://scripts/original/startup_data.gd")
var actors: RefCounted
var owner: Dictionary={}
var fields:=PackedByteArray()
var bitmap:=PackedByteArray()
var command: Dictionary={}
var draw_list: RefCounted
var alive:=true
var dirty:=false
var frame_sequence:=PackedInt32Array()

func _init(original_actors: RefCounted,tick: int,cycles: int=-1) -> void:
	actors=original_actors
	fields.resize(0x74)
	bitmap.resize(0x44)
	write_i32(0,0x615f90)
	write_i32(0x24,1)
	fields.encode_u16(0x28,0x7fff)
	write_i32(0x34,0x10000)
	write_i32(0x4c,cycles)
	write_i32(0x5c,0x615f8c)
	write_i32(0x64,tick)

func initialize_bitmap(source_command: Dictionary,period: int,cycles: int,owner_state: Dictionary={}) -> Error:
	#5309B0/53DAC0: load/crop the actual resource, adopt, then retain
	#the source actor frame count separately from the bitmap frame grid.
	var binding: Dictionary=actors.resource_ref(int(source_command["graphic_id"]))
	if binding.is_empty():return ERR_DOES_NOT_EXIST
	var image: Dictionary=actors.bitmap_data.image_info(str(binding["member"]),int(binding["image_index"]))
	var rect:=Crop.request_rect(int(source_command["graphic_id"]),int(binding["descriptor_u32"]),Vector2i(int(image["width"]),int(image["height"])))
	var rows:=int(source_command["rows"])
	var columns:=int(source_command["columns"])
	command=source_command.duplicate()
	owner=owner_state
	set_position(command["position"])
	set_draw_order(int(command["draw_order"]))
	write_i32(0x30,period)
	write_i32(0x3c,rows)
	write_i32(0x40,int(command.get("actor_columns",columns)))
	write_i32(0x44,rows*read_i32(0x40))
	write_i32(0x4c,cycles)
	fields.encode_u16(0x28,int(command["frame"]))
	write_i32(0x18,int(command["aux_flags"]))
	write_i32(0x1c,int(command["native_actor_type"]))
	bitmap.encode_u32(0,0x625660)
	bitmap.encode_u16(4,rect.size.x)
	bitmap.encode_u16(6,rect.size.y)
	bitmap.encode_u32(8,0xffffffff)
	bitmap.encode_u32(12,int(command["graphic_id"]))
	bitmap.encode_u32(0x10,1)
	bitmap.encode_u32(0x14,int(command["mode"]))
	for pair: Array in [[0x20,rect.position.x],[0x24,rect.position.y],[0x28,rect.end.x],[0x2c,rect.end.y]]:bitmap.encode_u32(int(pair[0]),int(pair[1]))
	bitmap.encode_u16(0x38,rows)
	bitmap.encode_u16(0x3a,columns)
	bitmap.encode_u16(0x40,rect.size.y/rows)
	bitmap.encode_u16(0x42,rect.size.x/columns)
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
	if value==draw_order():return
	write_i32(12,value)
	if not command.is_empty():command["draw_order"]=value
	if draw_list!=null:draw_list.reorder(self)

func set_frame_sequence(sequence: PackedInt32Array,source_va: int) -> void:
	#53D710 stores the real immutable sequence table and resets its cursor.
	frame_sequence=sequence
	write_i32(0x50,source_va)
	write_i32(0x54,sequence.size())
	write_i32(0x58,0)

func set_owner_offset(offset: Vector2i,order_offset: int) -> void:
	write_i32(0x68,offset.x)
	write_i32(0x6c,offset.y)
	write_i32(0x70,order_offset)

func follow_owner_point(anchor: Vector2i) -> void:
	#530920 receives the actual owner v+18 point; it neither samples terrain
	#again nor substitutes a logical cell center for an interpolated Unit.
	set_position(anchor+Vector2i(read_i32(0x68),read_i32(0x6c)))
	set_draw_order(Calc.i32(anchor.y+read_i32(0x70)))

static func _delay_finished(start: int,delay: int,tick: int) -> bool:
	#530330 preserves its unsigned wrap branch rather than assuming elapsed
	#is a signed wall-clock difference.
	return Calc.u32(tick-start)>=Calc.u32(delay) if Calc.u32(start)<Calc.u32(tick) else Calc.u32(start+delay)<=Calc.u32(tick)

func advance_clock(tick: int,delay_clock: Callable=Callable()) -> bool:
	#53DB10->5308E0. The delay callback consumes the expiry tick itself;
	#frame progression begins on the next admitted source clock call.
	if (read_i32(0x48)==0 and read_i32(0x44)<=1) or read_i32(0x30)==0x7fffffff:return true
	var now:=Calc.u32(tick)
	if read_i32(0x38)==0:
		write_i32(0x34,Sprite.decode_start_tick(Calc.u32(read_i32(0x34)),now))
		write_i32(0x38,1)
	var elapsed:=Calc.u32(now-Calc.u32(read_i32(0x34)))
	if elapsed<Calc.u32(read_i32(0x30)):return true
	write_i32(0x34,now)
	if Calc.u32(read_i32(0x60))>0:
		#5308A0→5303A0→530330 has its own timeGetTime sample, after
		#53DB10 has already admitted the callback using the actor's tick.
		var delay_tick: int=Calc.u32(delay_clock.call()) if delay_clock.is_valid() else now
		if _delay_finished(read_i32(0x64),read_i32(0x60),delay_tick):write_i32(0x60,0)
		return true
	write_i32(0x18,Calc.u32(read_i32(0x18))&0xfff7ffff)
	var next: int=(int(fields.decode_u16(0x28)) if frame_sequence.is_empty() else read_i32(0x58))+int(elapsed/Calc.u32(read_i32(0x30)))
	var total:=read_i32(0x44) if frame_sequence.is_empty() else read_i32(0x54)
	var loops: int=next/total
	if loops>0:
		next%=total
		if not frame_sequence.is_empty():write_i32(0x58,next)
		var cycles:=read_i32(0x4c)
		if cycles>0:
			cycles=maxi(cycles-loops,0)
			write_i32(0x4c,cycles)
		if cycles==0:return false
	if not frame_sequence.is_empty():
		write_i32(0x58,next)
		next=int(frame_sequence[next])
		if next<0 or next>=read_i32(0x44):return true
	fields.encode_u16(0x28,next)
	command["frame"]=next
	dirty=true
	return true

func draw(surface: RefCounted,clip: Rect2i,viewport_origin: Vector2i,use_mmx: bool) -> Error:
	#5308D0's raw positive delay hides the complete adopted bitmap.
	if draw_order()<0 or Calc.u32(read_i32(0x60))>0 or not alive:return OK
	var frame:=int(fields.decode_u16(0x28))&0x7fff
	bitmap.encode_u16(0x3c,frame/int(command["columns"]))
	bitmap.encode_u16(0x3e,frame%int(command["columns"]))
	command["frame"]=frame
	return actors.draw_command(surface,command,clip,viewport_origin,use_mmx)

func destroy() -> void:
	command={}
	owner={}
	frame_sequence=PackedInt32Array()
	bitmap=PackedByteArray()
	write_i32(0,0x601e00)
	alive=false
