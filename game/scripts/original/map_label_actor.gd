class_name San9MapLabelActor
extends RefCounted
##532270 label owner,530B60 replace/adopt,530C90 follow,530D50 select,
##530C70/53DB10 clock and530B40 destruction. Native pointers stay engine refs.
const Calc=preload("res://scripts/original/san_calc.gd")
const Sprite=preload("res://scripts/original/unit_sprite.gd")
var labels: RefCounted
var actors: RefCounted
var world: RefCounted
var owner: Dictionary
var label: Dictionary={}
var fields:=PackedByteArray()
var draw_list: RefCounted
var alive:=true
var dirty:=false

func _init(label_service: RefCounted,live_world: RefCounted,owner_state: Dictionary,actor_type: int,tick_u32: int) -> void:
	labels=label_service
	actors=labels.actors
	world=live_world
	owner=owner_state
	fields.resize(0x78)
	write_i32(0,0x616020)
	write_i32(0x1c,actor_type)
	write_i32(0x24,1)
	fields.encode_u16(0x28,0x7fff)
	write_i32(0x30,125)
	write_i32(0x34,0x10000)
	write_i32(0x48,1) #force-clock; cycles are still-1.
	write_i32(0x4c,-1)
	write_i32(0x5c,0x615f8c)
	write_i32(0x64,tick_u32)

func write_i32(offset: int,value: int) -> void:
	fields.encode_u32(offset,Calc.u32(value))

func read_i32(offset: int) -> int:
	return fields.decode_s32(offset)

func position() -> Vector2i:
	return Vector2i(read_i32(4),read_i32(8))

func draw_order() -> int:
	return read_i32(12)

func set_position(point: Vector2i) -> void:
	#5BF230 keeps position separate from ordering and flags.
	write_i32(4,point.x)
	write_i32(8,point.y)
	dirty=true

func set_draw_order(value: int) -> void:
	#5BEFB0 reorders only when the signed source order actually changes.
	value=Calc.i32(value)
	if value==draw_order():return
	write_i32(12,value)
	if draw_list!=null:draw_list.reorder(self)

func place(point: Vector2i,order: int) -> void:
	#5306E0: original initial placement, not a centering approximation.
	set_position(point)
	set_draw_order(order)

func set_follow_offset(point: Vector2i,order_offset: int) -> void:
	#530400 stores source offsets without changing the current point.
	write_i32(0x68,point.x)
	write_i32(0x6c,point.y)
	write_i32(0x70,order_offset)

func place_original(unit_label_offset: Vector2i,has_e900_pane: bool,pane_field138: int) -> void:
	#Complete532880/5322E0 layer2 placement after the actual label is built.
	var anchor: Vector2i
	var point: Vector2i
	if read_i32(0x1c)==0x17:
		anchor=actors.unit_anchor_point(owner,has_e900_pane,pane_field138)
		point=_unit_point(anchor,unit_label_offset)
	else:
		anchor=actors.actor_anchor(owner["flat_position"])
		var source: Array=actors.rules["building_label_offsets"][int(owner["type_index"])]
		point=anchor+Vector2i(int(source[0]),int(source[1]))
	place(point,Calc.i32(anchor.y+80000))
	set_follow_offset(point-anchor,80000)

func _unit_point(anchor: Vector2i,unit_label_offset: Vector2i) -> Vector2i:
	var flag: Dictionary=actors.unit_flag_anchor(anchor,0,int(owner["sprite_types"][0]),int(owner["facing_code"]),0)
	var flag_point: Vector2i=flag["position"] if flag["valid"] else anchor
	var shadow: Array=actors.rules["flag_rules"]["shadow_offset"]
	return flag_point+Vector2i(int(shadow[0]),int(shadow[1]))+unit_label_offset

func rebuild(current_force_index: int) -> Error:
	#530B60 always releases the previous label first, then creates a new one.
	#5BF420/5B9A60 native ownership becomes an engine-owned Dictionary.
	label={}
	var result: Dictionary
	if read_i32(0x1c)==0x17:result=labels.create_unit(world,owner,current_force_index)
	elif read_i32(0x1c)==0x16:result=labels.create_building(world,owner)
	else:return ERR_INVALID_DATA
	if int(result["error"])!=OK:return result["error"]
	label=result["label"]
	labels.select(label,read_i32(0x74))
	#5BF3D0 adopts the source bitmap's original sentinel frame.
	fields.encode_u16(0x28,0x7fff)
	dirty=true
	return OK

func select(value: int) -> void:
	#530D50 changes z-order at the actual90000 boundary, not relative to a
	#cached base. Repeated identical selection makes no state change.
	value=Calc.i32(value)
	if value==read_i32(0x74):return
	write_i32(0x74,value)
	labels.select(label,value)
	var order:=draw_order()
	if value!=0 and order<90000:set_draw_order(Calc.i32(order+10000))
	elif value==0 and order>=90000:set_draw_order(Calc.i32(order-10000))
	dirty=true

func follow(refresh_label: bool,current_force_index: int,unit_label_offset: Vector2i,has_e900_pane: bool,pane_field138: int) -> Error:
	#530C90 uses the actual owner, then optionally calls530B60. Unit v28
	#selects its special flag anchor; buildings use530970/530920 offsets.
	if owner.is_empty():return ERR_UNAVAILABLE
	if read_i32(0x1c)==0x17:
		var anchor: Vector2i=actors.unit_anchor_point(owner,has_e900_pane,pane_field138)
		set_position(_unit_point(anchor,unit_label_offset))
		set_draw_order(Calc.i32(anchor.y+80000))
	else:
		var anchor: Vector2i=actors.actor_anchor(owner["flat_position"])
		set_position(anchor+Vector2i(read_i32(0x68),read_i32(0x6c)))
		set_draw_order(Calc.i32(anchor.y+read_i32(0x70)))
	return rebuild(current_force_index) if refresh_label else OK

func advance_clock(tick_u32: int) -> bool:
	#Complete53DB10 with530C70. Force-clock+48 admits an unframed label;
	#the callback always adds exactly1, regardless of elapsed whole steps.
	if read_i32(0x48)==0 and read_i32(0x44)<=1:return true
	if read_i32(0x30)==0x7fffffff:return true
	var tick:=Calc.u32(tick_u32)
	if read_i32(0x38)==0:
		write_i32(0x34,Sprite.decode_start_tick(Calc.u32(read_i32(0x34)),tick))
		write_i32(0x38,1)
	var elapsed:=Calc.u32(tick-Calc.u32(read_i32(0x34)))
	if elapsed<Calc.u32(read_i32(0x30)):return true
	write_i32(0x34,tick)
	labels.advance(label,1)
	dirty=true
	return true

func draw(surface: RefCounted,clip: Rect2i,viewport_origin: Vector2i,use_mmx: bool) -> Error:
	if draw_order()<0 or label.is_empty():return OK
	return labels.draw(surface,label,position(),clip,viewport_origin,use_mmx)

func destroy() -> void:
	#530B40(0)->5304B0/5303E0->5BF090 releases the adopted label.
	#The source draw list detaches first when it owns the deletion request.
	label={}
	write_i32(0,0x601e00)
	alive=false
