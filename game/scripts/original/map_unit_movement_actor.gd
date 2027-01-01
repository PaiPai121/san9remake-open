class_name San9MapUnitMovementActor
extends "res://scripts/original/map_bitmap_actor.gd"
##54E390/5321E0 Unit layer6 owner, exact source marker DIB and54EA50 follow.
const Movement=preload("res://scripts/original/map_movement_bitmap.gd")
var formations: Array
var movement_bitmap: RefCounted

func _init(original_actors: RefCounted,live_formations: Array,tick: int) -> void:
	super(original_actors,tick,-1)
	formations=live_formations
	fields.resize(0x8c)
	write_i32(0,0x618ac0)
	write_i32(0x7c,-1)
	write_i32(0x80,-1)
	bitmap.resize(0x38)

func initialize_original(owner_state: Dictionary,has_e900_pane: bool,pane_field138: int) -> Error:
	owner=owner_state
	write_i32(0x1c,0x17)
	write_i32(0x30,125)
	write_i32(0x18,0x82000206)
	var error:=_rebuild()
	if error!=OK:return error
	follow_original(has_e900_pane,pane_field138)
	return OK

func _rebuild() -> Error:
	var index:=int(owner["effective_formation_index"])
	if index<0 or index>=28:return ERR_INVALID_DATA
	var width:=int(formations[index]["native_field_74"])
	var heading:=int(owner["facing_code"])
	var result:=Movement.new(actors).compose(width,heading)
	if int(result["error"])!=OK:return result["error"]
	if result["bitmap"]==null:return ERR_INVALID_DATA
	movement_bitmap=result["bitmap"]
	write_i32(0x84,width)
	write_i32(0x88,heading)
	bitmap=result["descriptor"]
	bitmap.encode_u32(0x10,1)
	bitmap.encode_u32(0x14,0x8004)
	return OK

func follow_original(has_e900_pane: bool,pane_field138: int) -> bool:
	var index:=int(owner["effective_formation_index"])
	if index>=0 and index<28:
		if read_i32(0x84)!=int(formations[index]["native_field_74"]) or read_i32(0x88)!=int(owner["facing_code"]):
			if _rebuild()!=OK:return false
	var point: Vector2i=actors.unit_anchor_point(owner,has_e900_pane,pane_field138)
	set_position(point-Vector2i(movement_bitmap.size.x/2,movement_bitmap.size.y/2))
	set_draw_order(Calc.i32(point.y+20000))
	return true

func draw(surface: RefCounted,clip: Rect2i,viewport_origin: Vector2i,_use_mmx: bool) -> Error:
	if not alive or draw_order()<0:return OK
	#The adopted+18 DIB uses Main's scalar8->16 kernel. DLL CPU selection
	#does not select the cached+1C KBMP path for this original representation.
	return movement_bitmap.draw(surface,position()-viewport_origin,clip,bitmap.decode_u32(0x14),false)

func destroy() -> void:
	movement_bitmap=null
	super()
