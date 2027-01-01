class_name San9UnitSprite
extends RefCounted
## Persistent original UnitSprite state (53C980/53D240/53D3B0), not a generic
## frame animator. The source-layout bytes retain fields not yet named. Native
## pointers are never dereferenced; owner, renderer and RNG are engine objects.
const Calc = preload("res://scripts/original/san_calc.gd")
const Crop = preload("res://scripts/original/startup_data.gd")
var actors: RefCounted
var rng: RefCounted
var owner: Dictionary
var target_owner: Dictionary={}
var fields := PackedByteArray()
var bitmap := PackedByteArray()
var positional_audio_requests: Array[Dictionary] = []
var dirty := false
var draw_list: RefCounted
var alive:=true

func draw_order() -> int:
	return read_i32(0xc)

func destroy() -> void:
	#Original owner destruction releases its adopted bitmap and ring storage;
	#engine references own those resources rather than native pool addresses.
	owner={}
	target_owner={}
	bitmap=PackedByteArray()
	alive=false

func draw(surface: RefCounted,clip: Rect2i,viewport_origin: Vector2i,use_mmx: bool) -> Error:
	#5308D0/5BF500 reaches the adopted53DEB0 bitmap with current frame/mode.
	if draw_order()<0 or not alive:return OK
	#5BF500 calls the adopted bitmap frame setter before its draw entry.
	bitmap.encode_u16(0x3c,frame()/8)
	bitmap.encode_u16(0x3e,frame()%8)
	return actors.draw_command(surface,command(),clip,viewport_origin,use_mmx)

func refresh_occlusion(actor_fields: Array[Dictionary]) -> void:
	#531E70 invokes53CB00 on each retained actual UnitSprite.
	var before:=bitmap.decode_u32(0x44)
	var mask: int=actors.occluded_sprite_mask(read_point(0x94)+read_point(0x11c),actor_fields)
	var after: int=(before&0xfffffffe)|mask
	if before!=after:
		bitmap.encode_u32(0x44,after)
		dirty=true

func _init(original_actors: RefCounted, original_rng: RefCounted) -> void:
	actors = original_actors
	rng = original_rng
	fields.resize(0x134)
	bitmap.resize(0x4c)

func restore_source_fields(sprite_bytes: PackedByteArray, bitmap_bytes: PackedByteArray,
		owner_render: Dictionary) -> void:
	assert(sprite_bytes.size() == 0x134 and bitmap_bytes.size() == 0x4c)
	fields = sprite_bytes.duplicate()
	bitmap = bitmap_bytes.duplicate()
	owner = owner_render

func create(owner_render: Dictionary, layer: int, ordinal: int, tick: int,
		actor_fields: Array[Dictionary], has_e900_pane: bool, pane_field138: int) -> void:
	# Zeroed source pool ->53C980 ->53D240 ->531136 enqueue. Source pointers
	# remain absent in the portable state; the owner is its real Dictionary.
	owner = owner_render
	fields.fill(0)
	bitmap.fill(0)
	write_i32(0x1c,0x17)
	write_i32(0x24,1) #5BEF30 default enabled state.
	write_i32(0x30,100)
	write_i32(0x34,encode_start_offset(0))
	write_i32(0x3c,1)
	write_i32(0x40,8)
	write_i32(0x44,8)
	write_i32(0x4c,-1)
	write_i32(0x64,tick) #530810/530870 initialize the embedded zero-delay clock.
	write_i32(0x80,layer)
	write_i32(0x84,ordinal)
	write_i32(0x108,0)
	clear_point_queue()
	var kind := int(owner["sprite_types"][layer])
	var selection: Dictionary = actors.unit_formation_offset(int(owner["size_index"]),layer,ordinal,kind,int(owner["sprite_types"][0]))
	assert(selection["valid"])
	write_point(0x8c,selection["offset"])
	var anchor: Array = actors.rules["unit_sprite_anchors"][kind]
	write_point(0x9c,Vector2i(int(anchor[0]),int(anchor[1])))
	write_i32(0x74,kind)
	write_i32(0x78,int(owner["initial_banks"][layer]))
	write_i32(0x7c,int(owner["facing_code"]))
	_adopt_original_bitmap()
	set_position(actors.unit_current_point(owner,has_e900_pane,pane_field138) + read_point(0x8c),actor_fields)
	initialize_bank_clock(tick)
	write_i32(0x18,0x82200400)

func read_i32(offset: int) -> int:
	return fields.decode_s32(offset)

func write_i32(offset: int, value: int) -> void:
	fields.encode_u32(offset,value & 0xffffffff)

func read_point(offset: int) -> Vector2i:
	return Vector2i(read_i32(offset),read_i32(offset+4))

func write_point(offset: int, point: Vector2i) -> void:
	write_i32(offset,point.x)
	write_i32(offset+4,point.y)

func frame() -> int:
	return fields.decode_u16(0x28) & 0x7fff

func set_frame(value: int) -> void:
	#5BF2F0 writes the low16 field; getter5BEFE0 masks its high bit.
	fields.encode_u16(0x28,value & 0xffff)
	dirty = true

static func encode_start_offset(value: int) -> int:
	#53D760: signed input encoded into a sign flag and saturated16bit offset.
	var bounded := clampi(Calc.i32(value),-65535,65535)
	return (0x10000 if bounded >= 0 else 0) | absi(bounded)

static func decode_start_tick(encoded: int, tick: int) -> int:
	#53D7C0 uses unsigned saturation, not wrapping, during first initialization.
	var amount := encoded & 0xffff
	return mini((tick & 0xffffffff) + amount,0xffffffff) if (encoded >> 16) != 0 else maxi((tick & 0xffffffff) - amount,0)

func consume_cycles(amount: int) -> int:
	#53D810: a remaining value-1 stays-1 and therefore remains alive.
	var remaining := read_i32(0x4c)
	if remaining > 0:
		remaining = Calc.i32(remaining-amount) if remaining > amount else 0
		write_i32(0x4c,remaining)
	return remaining

func clear_point_queue() -> void:
	#53C090 on the embedded+C4 ring intentionally preserves write index+108.
	write_i32(0x10c,-1)
	for i in 8:
		write_point(0xc8+i*8,Vector2i(-1,-1))

func begin_owner_movement(has_e900_pane: bool,pane_field138: int) -> void:
	#531AC0 ->53C660: mark pending movement and seed the original point ring.
	write_i32(0x18,fields.decode_u32(0x18)|0x4000000)
	var delay:=mini(Calc.i32(Calc.mul_low32(rng.rnd(800,11,1),amplitude(false)))/10000,8)
	clear_point_queue()
	if owner.is_empty():return
	var point: Vector2i=actors.unit_current_point(owner,has_e900_pane,pane_field138)+read_point(0x8c)
	for index in delay:push_point(point)

func push_point(point: Vector2i) -> bool:
	#53C0D0: eight source slots, seven queued points; full push drops oldest.
	var head := read_i32(0x108)
	write_point(0xc8+head*8,point)
	if read_i32(0x10c) == -1:
		write_i32(0x10c,head)
	head = (head+1)%8
	write_i32(0x108,head)
	if head == read_i32(0x10c):
		write_i32(0x10c,(read_i32(0x10c)+1)%8)
		return false
	return true

func pop_point() -> Dictionary:
	#53C130 leaves the caller output unchanged when empty.
	var tail := read_i32(0x10c)
	if tail == -1:
		return {"valid": false}
	var point := read_point(0xc8+tail*8)
	write_point(0xc8+tail*8,Vector2i(-1,-1))
	var head := read_i32(0x108)
	var last := head-1 if head > 0 else 7
	write_i32(0x10c,-1 if tail == last else (tail+1)%8)
	return {"valid": true,"point": point}

func wave(phase: int) -> int:
	#530660 uses the original65-u16 quarter-wave, never floating-point sin.
	var source: Array = actors.rules["unit_animation_rules"]["quarter_wave"]
	var p := phase & 255
	if p <= 64: return int(source[p])
	if p <= 128: return int(source[128-p])
	if p <= 192: return -int(source[p-128])
	return -int(source[256-p])

func status_index() -> int:
	#53C8E0 ->52F070. Values are real Unit+24 display states, not inferred AI.
	return -1 if owner.is_empty() else int(actors.rules["unit_animation_rules"]["status_map"][int(owner["status_raw30"])])

func amplitude(use_single: bool) -> int:
	#53CD00; render+14 remains raw until its complete producer is established.
	var value := 100 if owner.is_empty() else int(owner["native_field14"])
	var difference := Calc.i32(100-value)
	if use_single: return clampi(difference,0,100)
	if read_i32(0x80) != 0:
		return 0 if read_i32(0x84) == 0 else clampi(difference,0,100)
	return clampi(Calc.i32(difference*2),0,100)

func update_microoffset() -> void:
	#53D150 prefix, immediately before its53CF60 call.
	fields[0x124] = (int(fields[0x124])+read_i32(0x80)/2+6) & 255
	var status := status_index()
	var coefficient := 35 if status == -1 else int(actors.rules["unit_animation_rules"]["status_wave_coefficients"][status])
	var value := Calc.i32(Calc.mul_low32((wave(int(fields[0x124]))+256)/2,amplitude(false)))
	value = Calc.i32(Calc.mul_low32(value,coefficient)) / 25600
	write_point(0x11c,Vector2i(Calc.i32(Calc.mul_low32(read_i32(0x8c),value))/100,
		Calc.i32(Calc.mul_low32(read_i32(0x90),value))/100))

func initialize_bank_clock(tick: int) -> void:
	#Complete53CD80. Nonzero bank writes raw lasttick but leaves initialized+38.
	if read_i32(0x44) <= 0: return
	if read_i32(0x78) != 0:
		set_frame(0)
		write_i32(0x34,tick)
		return
	set_frame(rng.rnd(read_i32(0x44),11,1))
	var bound := amplitude(false)
	write_i32(0x30,100 if read_i32(0x80) == 0 and read_i32(0x84) == 0 else rng.rnd(bound,11,1)+100)

func set_position(point: Vector2i, actor_fields: Array[Dictionary]) -> void:
	#Complete53CF60's source position/order and bitmap-mask state effects.
	write_point(0x94,point)
	var shifted := point + read_point(0x11c)
	write_point(4,actors.actor_anchor(shifted)-read_point(0x9c))
	set_draw_order(shifted.y+30000)
	bitmap.encode_u32(0x44,(bitmap.decode_u32(0x44)&0xfffffffe) | actors.occluded_sprite_mask(shifted,actor_fields))
	dirty = true

func set_draw_order(value: int) -> void:
	#Inherited5BEFB0/5B9420 reorders an attached actor only when changed.
	if value==read_i32(0xc):return
	write_i32(0xc,value)
	if draw_list!=null:draw_list.reorder(self)

func command() -> Dictionary:
	#Persistent bitmap state; use its existing position/order/phase, not the
	#creation factory, so walking queues and crowd offsets survive each frame.
	return {"graphic_id": actors.unit_sprite_graphic(read_i32(0x74),read_i32(0x78),read_i32(0x7c)),
		"native_actor_type": read_i32(0x1c),"position": read_point(4),"draw_order": read_i32(0xc),
		"rows": 1,"columns": 8,"frame": frame(),"mode": bitmap.decode_u32(0x14),
		"effects": bitmap.decode_u32(0x48),"effects_only_when_mode_zero": true,
		"aux_flags": fields.decode_u32(0x18),"sprite_type": read_i32(0x74),
		"bank": read_i32(0x78),"direction": read_i32(0x7c),"bitmap_flags44": bitmap.decode_u32(0x44)}

func set_effect(mask: int,value: int) -> void:
	#53C350->53E050: only a changed bitmap effect word dirties the owner.
	var before:=bitmap.decode_u32(0x48)
	var after:=Calc.u32(before|mask) if value!=0 else Calc.u32(before&~mask)
	if after==before:return
	bitmap.encode_u32(0x48,after)
	dirty=true

func replace_bitmap(kind: int, bank: int, direction: int) -> void:
	#53C4D0 preserves only44/48 from the replaced bitmap. A fade or current
	#bank2 blocks replacement, even when the outer setter reports a change.
	if read_i32(0xa4) > 0 or read_i32(0x78) == 2: return
	var flags := bitmap.decode_u32(0x44)
	var effects := bitmap.decode_u32(0x48)
	assert(not actors.resource_ref(actors.unit_sprite_graphic(kind,bank,direction)).is_empty())
	bitmap.fill(0)
	bitmap.encode_u32(0x44,flags)
	bitmap.encode_u32(0x48,effects)
	write_i32(0x74,kind)
	write_i32(0x78,bank)
	write_i32(0x7c,direction)
	_adopt_original_bitmap()
	#5BF3D0 adopts the new bitmap current-frame getter (constructor frame0).
	set_frame(0)
	write_i32(0x18,Calc.set_bit_u32(fields.decode_u32(0x18),0x1000000,int(bank == 7)))
	dirty = true

func _adopt_original_bitmap() -> void:
	#53DD10->5BBCB0, source resource load,1x8 frame grid, then5BF3D0.
	#Pointers stay engine references; every scalar used by the source virtual
	#bounds/hit methods retains the actual original bitmap layout.
	var graphic: int=actors.unit_sprite_graphic(read_i32(0x74),read_i32(0x78),read_i32(0x7c))
	var binding: Dictionary=actors.resource_ref(graphic)
	var image: Dictionary=actors.bitmap_data.image_info(str(binding["member"]),int(binding["image_index"]))
	var crop:=Crop.request_rect(graphic,int(binding["descriptor_u32"]),Vector2i(image["width"],image["height"]))
	bitmap.encode_u32(0,0x617604)
	bitmap.encode_u16(4,crop.size.x)
	bitmap.encode_u16(6,crop.size.y)
	bitmap.encode_u32(8,0xffffffff)
	bitmap.encode_u32(12,graphic)
	bitmap.encode_u32(0x10,1)
	for pair: Array in [[0x20,crop.position.x],[0x24,crop.position.y],[0x28,crop.end.x],[0x2c,crop.end.y]]:
		bitmap.encode_u32(int(pair[0]),Calc.u32(int(pair[1])))
	bitmap.encode_u16(0x38,1)
	bitmap.encode_u16(0x3a,8)
	bitmap.encode_u16(0x40,crop.size.y)
	bitmap.encode_u16(0x42,crop.size.x/8)

func change_bank(bank: int, tick: int) -> bool:
	#53CE20 still initializes the clock when53C4D0 was blocked.
	if bank == read_i32(0x78): return false
	replace_bitmap(read_i32(0x74),bank,read_i32(0x7c))
	initialize_bank_clock(tick)
	return true

func change_direction(direction: int) -> bool:
	#53C550 does not reset animation phase/clock.
	var normalized := Calc.i32(direction+8)%8
	if normalized == read_i32(0x7c): return false
	replace_bitmap(read_i32(0x74),read_i32(0x78),normalized)
	return true

func change_definition(kind: int,bank: int,direction: int) -> bool:
	#53C590 reports a change even if bank2/fade blocks53C4D0 replacement.
	if kind==read_i32(0x74) and bank==read_i32(0x78) and direction==read_i32(0x7c):return false
	replace_bitmap(kind,bank,direction)
	return true

func source_formation_valid() -> bool:
	#53CA80 is a pure owner/size/type/count predicate, separate from motion.
	if owner.is_empty():return false
	var size:=int(owner["size_index"])
	var layer:=read_i32(0x80)
	if size<0 or size>=7 or layer<0 or layer>=5:return false
	var kind:=int(owner["sprite_types"][layer])
	var primary:=int(owner["sprite_types"][0])
	if kind<0 or kind>=20 or primary<0 or primary>=20:return false
	return read_i32(0x84)<actors.unit_formation_count(size,layer,kind,primary)

func override_status_direction() -> bool:
	#Complete53C900, including the unchanged primary child and status4 branch.
	var status := status_index()
	if status == -1:
		write_i32(0x128,0)
		write_i32(0x12c,0)
		write_i32(0x130,0)
		return false
	if read_i32(0x80) != 0 or read_i32(0x84) != 0:
		if read_i32(0x130) > 0:
			write_i32(0x130,read_i32(0x130)-1)
		elif status != 4:
			var row: Array = actors.rules["unit_animation_rules"]["status_turns"][status]
			change_direction(int(row[read_i32(0x80)+1])+read_i32(0x7c))
			write_i32(0x130,int(row[0]))
	return true

func layer_random(upper: int) -> int:
	#53C390 saves/restores the actual campaign random state around layer seed.
	var previous: int = rng.game_grand()
	rng.game_srand(read_i32(0x80))
	var result: int = rng.rnd(upper,11,1)
	rng.game_srand(previous)
	return result

static func formation_heading(point: Vector2i) -> int:
	#449E90 is the original screen-vector classifier; it is distinct from the
	#16-way subcell heading44A0F0 service used by moving logical Units.
	var triple_x := Calc.i32(point.x*3)
	var double_y := Calc.i32(point.y*2)
	var six_y := Calc.i32(point.y*6)
	if Calc.i32(triple_x-double_y) >= 0:
		if Calc.i32(point.x-six_y) < 0: return 2
		if Calc.i32(six_y+point.x) >= 0: return 1
		return 0 if Calc.i32(triple_x+double_y) >= 0 else 7
	if Calc.i32(triple_x+double_y) > 0: return 3
	if Calc.i32(six_y+point.x) > 0: return 4
	return 6 if Calc.i32(point.x-six_y) > 0 else 5

static func direction_distance(first: int, second: int) -> int:
	#53C410 receives ECX/EAX and calls the real integer min export.
	var distance := absi(first-second)
	return mini(distance,8-distance)

func _owner_direction_target() -> int:
	#53C770 literally returns0 for a present owner. A NULL owner reads address
	#4C in the source; valid constructor-created sprites always retain owner.
	assert(not owner.is_empty())
	return 0

func advance_turn() -> void:
	#Complete53C7C0; preserve strict tie choice toward minus direction.
	if read_i32(0x118) > 0:
		write_i32(0x118,read_i32(0x118)-1)
		return
	if read_i32(0x80) == 0: return
	var tolerance := 1 if not owner.is_empty() and (int(owner["render_flags"])&2) != 0 else 3
	if read_i32(0x110) == 0 or read_i32(0x7c) == read_i32(0x114):
		write_i32(0x118,layer_random(5)+10)
		var target := formation_heading(read_point(0x8c))
		if target == read_i32(0x7c): target = _owner_direction_target()
		write_i32(0x114,target)
		write_i32(0x110,1)
	elif read_i32(0x110) > tolerance:
		write_i32(0x118,layer_random(15)+10)
		write_i32(0x114,_owner_direction_target())
		write_i32(0x110,1)
	if read_i32(0x118) <= 0 and read_i32(0x114) != read_i32(0x7c):
		var plus := (read_i32(0x7c)+1+8)%8
		var minus := (read_i32(0x7c)-1+8)%8
		var direction := plus if direction_distance(read_i32(0x114),plus) < direction_distance(read_i32(0x114),minus) else minus
		change_direction(direction)
		write_i32(0x118,3)
		write_i32(0x110,read_i32(0x110)+1)

func begin_activity(raw_a8: int, count: int, bank: int, original_se_id: int,
		minimum: int, maximum: int, tick: int) -> void:
	#53D0E0 argument order; it may consume an initial waiting step immediately.
	write_i32(0xa8,raw_a8)
	write_i32(0xac,count)
	write_i32(0xb4,bank)
	write_i32(0xb8,minimum)
	write_i32(0xbc,maximum)
	write_i32(0xb0,Calc.i32(rng.rnd(Calc.i32(maximum-minimum),11,1)+minimum))
	write_i32(0xc0,original_se_id)
	if count > 0: advance_activity(tick)

func _request_positional_audio(original_se_id: int, point: Vector2i) -> void:
	#416720 is the positional audio dispatcher (app+68). Preserve its exact
	#request; the caller must dispatch it, not discard it or draw a substitute.
	positional_audio_requests.append({"native_dispatch_va": 0x416720,"original_se_id": original_se_id,
		"point": point,"argument3": -1,"argument4": 0})

func advance_activity(tick: int) -> bool:
	#Complete53CE60 state/RNG contract and original positional-audio dispatch arguments.
	if read_i32(0xb0) > 0:
		write_i32(0xb0,read_i32(0xb0)-1)
		return false
	write_i32(0xb0,Calc.i32(rng.rnd(Calc.i32(read_i32(0xbc)-read_i32(0xb8)),11,1)+read_i32(0xb8)+8))
	write_i32(0xac,read_i32(0xac)-1)
	change_bank(read_i32(0xb4),tick)
	if (read_i32(0x80) == 0 and read_i32(0x84) == 0) or rng.rnd(20,11,1) == 0:
		if read_i32(0xc0) != -1: _request_positional_audio(read_i32(0xc0),read_point(0x94))
	write_i32(0x18,Calc.set_bit_u32(fields.decode_u32(0x18),0x800000,int(read_i32(0xac)>0)))
	return true

func advance_callback(input_frame: int, tick: int, global1545ed8: int,
		actor_fields: Array[Dictionary]) -> Dictionary:
	#53D3B0 ignores the clock's elapsed-step argument and advances once.
	var output := {"alive": true,"frame": input_frame}
	if consume_cycles(1) == 0:
		output["alive"] = false
		return output
	if read_i32(0xa4) > 0:
		write_i32(0xa4,read_i32(0xa4)+1)
		if read_i32(0xa4) > 10:
			output["alive"] = false
			return output
		bitmap.encode_u32(0x14,((255-(read_i32(0xa4)*255)/10)<<8)|2)
		dirty = true
		return output
	if read_i32(0x88) == 0:
		var changed := global1545ed8 != 0
		if not changed:
			if (fields.decode_u32(0x18)&0x4000000) == 0 and (fields.decode_u32(0x18)&0x100000) != 0:
				var next := pop_point()
				if next["valid"]: set_position(next["point"],actor_fields)
				else: write_i32(0x18,fields.decode_u32(0x18)&0xffefffff)
				changed = true
			else:
				update_microoffset()
				set_position(read_point(0x94),actor_fields)
		if override_status_direction(): changed = true
		if read_i32(0xac) > 0:
			if advance_activity(tick): return output
		elif not changed and read_i32(0x78) == 0:
			advance_turn()
			return _advance_frame(output,input_frame,tick)
		write_i32(0x110,0)
		write_i32(0x114,0)
		write_i32(0x118,0)
	return _advance_frame(output,input_frame,tick)

func _advance_frame(output: Dictionary, input_frame: int, tick: int) -> Dictionary:
	if read_i32(0x44) <= input_frame+1:
		if read_i32(0x88) != 0:
			write_i32(0xa4,read_i32(0xa4)+1)
			write_i32(0x30,100)
			if read_i32(0x80) == 0 and read_i32(0x84) == 0:
				_request_positional_audio(0x5c,read_point(4)+read_point(0x9c))
			return output
		if read_i32(0x78) != 0 and read_i32(0x78) != 1:
			change_bank(0,tick)
			return output
	if read_i32(0x44) > 0: output["frame"] = (input_frame+1)%read_i32(0x44)
	return output

func advance_clock(tick: int, global1545ed8: int, actor_fields: Array[Dictionary]) -> bool:
	#Complete53DB10 for the actual UnitSprite virtual callback. Direct position
	#changes survive, while the saved old order is reapplied after callback.
	if (read_i32(0x48) == 0 and read_i32(0x44) <= 1) or read_i32(0x30) == 0x7fffffff: return true
	var now := tick & 0xffffffff
	if read_i32(0x38) == 0:
		write_i32(0x34,decode_start_tick(fields.decode_u32(0x34),now))
		write_i32(0x38,1)
	if ((now-fields.decode_u32(0x34))&0xffffffff) < fields.decode_u32(0x30): return true
	write_i32(0x34,now)
	var old_frame := frame()
	var old_order := read_i32(0xc)
	var output := advance_callback(old_frame,now,global1545ed8,actor_fields)
	if not output["alive"]: return false
	if old_frame != int(output["frame"]): set_frame(int(output["frame"]))
	set_draw_order(old_order)
	return true

func update_owner_position(has_e900_pane: bool, pane_field138: int,
		actor_fields: Array[Dictionary]) -> bool:
	#53CFF0 ->53CA80. A source-invalid formation removes the child; no clamp.
	if read_i32(0x88) != 0: return true
	if not source_formation_valid():return false
	var point: Vector2i = actors.unit_current_point(owner,has_e900_pane,pane_field138)+read_point(0x8c)
	if point == read_point(0x94): return true
	if read_i32(0x80) == 0 and read_i32(0x84) == 0:
		set_position(point,actor_fields)
		return true
	var previous := pop_point()
	if previous["valid"]: set_position(previous["point"],actor_fields)
	write_i32(0x18,fields.decode_u32(0x18)|0x100000)
	push_point(point)
	return true

func detach_with_substate(value: int) -> void:
	#Complete53CCC0: owner/type removal is distinct from deleting the sprite.
	#The original bank2 animation continues, then enters the A4 fade lifecycle.
	write_i32(0x88,value)
	var direction := formation_heading(read_point(0x8c)) if value == 2 else read_i32(0x7c)
	replace_bitmap(read_i32(0x74),2,direction)
	owner = {}
	write_i32(0x14,0)
	write_i32(0x1c,0)
	write_i32(0x18,0x20000000)
