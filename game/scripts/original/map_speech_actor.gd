class_name San9MapSpeechActor
extends RefCounted
## Original6172F0 CMapLiveMessageVO,53A780/53AE50/53AFC0 lifecycle.
## Composite pixels/metrics come only from the actual speech bitmap service.
const Calc=preload("res://scripts/original/san_calc.gd")
const Sprite=preload("res://scripts/original/unit_sprite.gd")
const PLACEMENT_OFFSETS: Array[Vector2i]=[Vector2i(30,0),Vector2i(30,-100),Vector2i(-54,-100),Vector2i(-54,0)] #6172B8.
const ORIGINAL_REGISTRATION_FLAGS: int=0x22400000 #536F20 ->530DC0.
const OWNER_HEADING_PLACEMENTS: Array[int]=[0,0,1,1,2,2,3,3] #617334,53A810.
var fields:=PackedByteArray()
var composite: RefCounted
var host_draw_list: RefCounted #Actual manager(largeView+F4).v+4 list, before self registration too.
var draw_list: RefCounted
var owner: Dictionary={} #Base+14 remains distinct from speech+80.
var tracked_owner: Dictionary={}
var tracked_owner_type: int=0
var alive:=true
var dirty:=false
var initialized:=false

func _init(original_host_list: RefCounted,tick_u32: int) -> void:
	host_draw_list=original_host_list
	fields.resize(0x98)
	write_i32(0,0x6172f0)
	write_i32(0x24,1)
	fields.encode_u16(0x28,0x7fff)
	write_i32(0x30,1000)
	write_i32(0x34,0x10000)
	write_i32(0x4c,-1)
	write_i32(0x5c,0x615f8c)
	write_i32(0x64,tick_u32)
	write_i32(0x78,3)
	write_i32(0x84,-1)
	#Source constructor does not initialize90/94. Factory53B080 supplies both
	#before use; fresh engine storage is not evidence of additional source writes.

func write_i32(offset: int,value: int) -> void:
	fields.encode_u32(offset,Calc.u32(value))

func read_i32(offset: int) -> int:
	return fields.decode_s32(offset)

static func owner_heading_placement(heading: int) -> int:
	return OWNER_HEADING_PLACEMENTS[heading] if heading>=0 and heading<8 else 0

func position() -> Vector2i:
	return Vector2i(read_i32(4),read_i32(8))

func draw_order() -> int:
	return read_i32(0xc)

func set_position(point: Vector2i) -> void:
	write_i32(4,point.x)
	write_i32(8,point.y)
	dirty=true

func set_draw_order(value: int) -> void:
	value=Calc.i32(value)
	if value==draw_order():return
	write_i32(0xc,value)
	if draw_list!=null:draw_list.reorder(self)

func set_owner_reference(source_owner: Dictionary,actor_type: int) -> void:
	#53A830 clears80 on NULL but deliberately retains the previous84 tag.
	tracked_owner=source_owner
	if not tracked_owner.is_empty():
		assert(actor_type==22 or actor_type==23)
		tracked_owner_type=actor_type
		write_i32(0x84,(actor_type<<16)|(int(tracked_owner["identity_index"])&65535))

func initialize_original(original_composite: RefCounted,anchor: Vector2i,placement: int,raw_delay: int) -> Error:
	#53B080 after the original composite53A970 succeeds. Nine-argument source
	#ABI: arg6 anchor*,arg7 placement,arg8 bitmapcolor,arg9 delay; not C's badarity.
	if original_composite==null or host_draw_list==null:return ERR_UNCONFIGURED
	composite=original_composite
	fields.encode_u16(0x28,0x7fff)
	write_i32(0x3c,1)
	write_i32(0x40,1)
	write_i32(0x44,1)
	write_i32(0x48,1)
	set_position(anchor)
	set_draw_order(-1)
	write_i32(0x78,placement)
	write_i32(0x94,50)
	write_i32(0x30,100)
	write_i32(0x90,Calc.i32(Calc.mul_low32(raw_delay,1000))/100)
	initialized=true
	return place_original() if is_showing() else OK

func register_original(aux_flags: int=ORIGINAL_REGISTRATION_FLAGS) -> void:
	#530DC0 applies the actual caller flags, then stable5B9520 source ordering.
	#536F20 supplies22400000; it is not a guessed general-message flag.
	host_draw_list.register_actor(self,aux_flags)

func is_showing() -> bool:
	#53A860 tests signed counters, not draw_order or elapsed milliseconds.
	return read_i32(0x90)<=0 and read_i32(0x94)>0

func candidate_rectangle(anchor: Vector2i,placement: int) -> Rect2i:
	#53AA90 uses BODY width+148 and fixed108, not composite's whole size.
	if composite==null:return Rect2i(anchor,Vector2i.ZERO)
	var extent:=Vector2i(Calc.i32(composite.body_size.x+148),108)
	var offset:=PLACEMENT_OFFSETS[placement]
	if placement==0 or placement==1:offset.x=Calc.i32(offset.x-extent.x)
	return Rect2i(Vector2i(Calc.i32(anchor.x+offset.x),Calc.i32(anchor.y+offset.y)),extent)

func visible_bounds() -> Dictionary:
	#53ADD0 writes no output rectangle on false; do not manufacture zero bounds.
	if not is_showing() or composite==null:return {"valid":false}
	var bounds: Rect2i=composite.bounds_rect()
	var point:=position()
	var first:=Vector2i(Calc.i32(point.x+bounds.position.x+38),Calc.i32(point.y+bounds.position.y+20))
	var last:=Vector2i(Calc.i32(point.x+bounds.end.x-16),Calc.i32(point.y+bounds.end.y-40))
	return {"valid":true,"rectangle":Rect2i(first,last-first)}

func hide_original() -> void:
	#53A880 does not remove/destroy the actor or clear its delay counter.
	set_draw_order(-1)
	write_i32(0x94,0)
	dirty=true

func hit_test(point: Vector2i) -> bool:
	#53B040 uses the same active inner rectangle and Win32 edge exclusion.
	var bounds:=visible_bounds()
	return bool(bounds["valid"]) and bounds["rectangle"].has_point(point)

func follow_original(actors: RefCounted,has_e900_pane: bool,pane_field138: int) -> bool:
	#53AD40 is a distinct v+40 owner follow, not53AFC0's clock callback.
	#Only showing, valid and noncombat owners move the already-chosen bubble.
	if not is_showing() or tracked_owner.is_empty():return true
	var flags:=int(tracked_owner["render_flags"])
	if (flags&1)==0 or (flags&2)!=0:return true
	var anchor: Vector2i=actors.unit_anchor_point(tracked_owner,has_e900_pane,pane_field138) if tracked_owner_type==23 else actors.actor_anchor(tracked_owner["flat_position"])
	set_position(anchor+Vector2i(read_i32(0x88),read_i32(0x8c)))
	set_draw_order(Calc.i32(anchor.y+110000))
	return true

func _speech_snapshot() -> Array[RefCounted]:
	#5315D0/531690/531790 use the source's copied filtered CPtrList, so a
	#hide/reorder cannot skip the next node. RTTI includes this actual class.
	var result: Array[RefCounted]=[]
	for child: RefCounted in host_draw_list.entries:
		if (child.read_i32(0x18)&0x400000)!=0 and child is San9MapSpeechActor:result.append(child)
	return result

func _hide_same_owner() -> void:
	#5315D0 only clears showing peers with the exact u32 owner tag; self excluded.
	var tag:=read_i32(0x84)
	if tag==-1:return
	for child: RefCounted in _speech_snapshot():
		if child!=self and child.is_showing() and child.read_i32(0x84)==tag:child.hide_original()

func _overlap_area(rectangle: Rect2i) -> int:
	#531690 does NOT exclude self when a delayed actor is already registered.
	var result:=0
	for child: RefCounted in _speech_snapshot():
		var bounds: Dictionary=child.visible_bounds()
		if not bool(bounds["valid"]):continue
		#Before a delayed actor's first58CA60, its zero frame produces
		#a negative inner extent. Win32 IntersectRect returns false for
		#that rectangle; Godot requires rejecting it before intersection.
		if not bounds["rectangle"].has_area():continue
		var overlap: Rect2i=rectangle.intersection(bounds["rectangle"])
		if overlap.has_area():result=Calc.limadd_u32(result,Calc.mul_low32(overlap.size.x,overlap.size.y),0xffffffff)
	return result

func _hide_overlapping(rectangle: Rect2i) -> void:
	#531790 excludes self; delayed/expired peers fail53ADD0 themselves.
	for child: RefCounted in _speech_snapshot():
		if child==self:continue
		var bounds: Dictionary=child.visible_bounds()
		if bool(bounds["valid"]) and bounds["rectangle"].has_area() and rectangle.intersection(bounds["rectangle"]).has_area():child.hide_original()

func place_original() -> Error:
	#53AE50 preserves strict unsigned improvement and initial placement on ties.
	if composite==null or host_draw_list==null:return ERR_UNCONFIGURED
	_hide_same_owner()
	var anchor:=position()
	var selected:=read_i32(0x78)
	var best:=_overlap_area(candidate_rectangle(anchor,selected))
	for placement in 4:
		if placement==read_i32(0x78):continue
		var score:=_overlap_area(candidate_rectangle(anchor,placement))
		if score<best:
			write_i32(0x78,placement)
			best=score
	selected=read_i32(0x78)
	#Actual58CA60 border/arrow configuration is supplied by the source bitmap
	#service before its whole width/bounds are read; never draw a substitute.
	var error: Error=composite.configure_placement(selected)
	if error!=OK:return error
	var offset:=PLACEMENT_OFFSETS[selected]
	if selected==0 or selected==1:offset.x=Calc.i32(offset.x-composite.size.x)
	write_i32(0x88,offset.x)
	write_i32(0x8c,offset.y)
	set_position(Vector2i(Calc.i32(anchor.x+offset.x),Calc.i32(anchor.y+offset.y)))
	set_draw_order(Calc.i32(anchor.y+110000))
	var bounds:=visible_bounds()
	if bool(bounds["valid"]):_hide_overlapping(bounds["rectangle"])
	dirty=true
	return OK

func advance_callback() -> Dictionary:
	#53AFC0 ignores whole-step count: each admitted callback consumes one tick.
	if read_i32(0x90)>0:
		write_i32(0x90,read_i32(0x90)-1)
		if read_i32(0x90)==0:
			var error:=place_original()
			if error!=OK:return {"error":error}
		return {"error":OK,"keepalive":true}
	if read_i32(0x94)>0:
		write_i32(0x94,read_i32(0x94)-1)
		return {"error":OK,"keepalive":true}
	return {"error":OK,"keepalive":false}

func advance_clock(tick_u32: int) -> Dictionary:
	#53DB10->53AFC0, including first-tick encoding, unsigned wrap and lost
	#elapsed periods. The separate53AD40 follow is not invoked by this callback.
	if (read_i32(0x48)==0 and read_i32(0x44)<=1) or read_i32(0x30)==0x7fffffff:return {"error":OK,"keepalive":true}
	var now:=Calc.u32(tick_u32)
	if read_i32(0x38)==0:
		write_i32(0x34,Sprite.decode_start_tick(Calc.u32(read_i32(0x34)),now))
		write_i32(0x38,1)
	if Calc.u32(now-Calc.u32(read_i32(0x34)))<Calc.u32(read_i32(0x30)):return {"error":OK,"keepalive":true}
	write_i32(0x34,now)
	return advance_callback()

func draw(surface: RefCounted,clip: Rect2i,viewport_origin: Vector2i,use_mmx: bool) -> Error:
	#53AD20 calls the actual composite, gated by source active/rawdelay checks.
	if not alive or draw_order()<0 or not is_showing() or read_i32(0x60)!=0:return OK
	if composite==null:return ERR_UNCONFIGURED
	return composite.draw(surface,position()-viewport_origin,clip,use_mmx)

func destroy() -> void:
	#53A800->5303E0 frees the actual adopted composite through base ownership.
	composite=null
	tracked_owner={}
	owner={}
	write_i32(0,0x601e00)
	alive=false
