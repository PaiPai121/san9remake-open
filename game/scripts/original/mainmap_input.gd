class_name San9MainmapInput
extends RefCounted
## Original 51D0E0 ->5B9720 hover query, not the Doc7D1 click dispatcher.
## Uses each original adopted bitmap's bounds and hit virtual implementation.
## Doc click dispatch and hover UI updates remain separate source dependencies.
const Calc=preload("res://scripts/original/san_calc.gd")
const Building=preload("res://scripts/original/map_building_actor.gd")
const BitmapActor=preload("res://scripts/original/map_bitmap_actor.gd")
const FlagActor=preload("res://scripts/original/map_flag_actor.gd")
const LabelActor=preload("res://scripts/original/map_label_actor.gd")
const UnitSprite=preload("res://scripts/original/unit_sprite.gd")
const MovementActor=preload("res://scripts/original/map_unit_movement_actor.gd")
const SpeechActor=preload("res://scripts/original/map_speech_actor.gd")
const Crop=preload("res://scripts/original/startup_data.gd")
const ActorWorld=preload("res://scripts/original/actor_world.gd")
const Terrain=preload("res://scripts/original/mainview_terrain_order.gd")
var actors: RefCounted
var draw_list: RefCounted
#MainView+184/+290; cursor resource mirrors the single host GetCursor domain.
var pointer_inside:=false
var cursor_reset_pending:=false
var field_180_raw: int=0 #Original View+180; source field name kept, full purpose not guessed.
var cursor_resource: int=-1 #Original stock arrow; module resources12000..12015.

func _init(original_actors: RefCounted,original_draw_list: RefCounted) -> void:
	actors=original_actors
	draw_list=original_draw_list

func _position(child: RefCounted) -> Vector2i:
	return Vector2i(child.read_i32(4),child.read_i32(8))

func _bounds(child: RefCounted) -> Dictionary:
	#All these source owners use5BF150; the adopted bitmap decides extent.
	if child is Terrain.Decoration:
		var image: Dictionary=child.renderer.images[int(child.command["graphic_id"])]
		return {"error":OK,"rectangle":Rect2i(_position(child),Vector2i(int(image["width"]),int(image["height"])))}
	if child is LabelActor:return {"error":OK,"rectangle":Rect2i(_position(child),child.label["size"] if not child.label.is_empty() else Vector2i.ZERO)}
	if child is SpeechActor:
		var rectangle: Rect2i=child.composite.bounds_rect() if child.composite!=null else Rect2i()
		return {"error":OK,"rectangle":Rect2i(_position(child)+rectangle.position,rectangle.size)}
	if child is Building or child is FlagActor or child is MovementActor:
		return {"error":OK,"rectangle":Rect2i(_position(child),Vector2i(child.bitmap.decode_s16(4),child.bitmap.decode_s16(6)))}
	if child is BitmapActor or child is UnitSprite:
		return {"error":OK,"rectangle":Rect2i(_position(child),Vector2i(child.bitmap.decode_s16(0x42),child.bitmap.decode_s16(0x40)))}
	return {"error":ERR_UNAVAILABLE,"field":"Unrestored actor virtual bounds/hit","actor_type":child.read_i32(0x1c)}

func _indexed_hit(bitmap: PackedByteArray,local: Vector2i,animated: bool) -> Dictionary:
	var graphic: int=bitmap.decode_s32(12)
	return _resource_hit(bitmap,local,animated,actors.resource_ref(graphic) if graphic!=-1 else {})

func _resource_hit(bitmap: PackedByteArray,local: Vector2i,animated: bool,binding: Dictionary) -> Dictionary:
	#5BB8E0: bitmap mode/key and current source crop, not draw opacity.
	if (bitmap.decode_u32(0x14)&1)!=0:return {"error":OK,"hit":false}
	var graphic: int=bitmap.decode_s32(12)
	#5B9AA0 returns false immediately for graphicFFFFFFFF, including the
	#original625594 movement DIB; drawn DIB pixels do not change that gate.
	if graphic==-1:return {"error":OK,"hit":false}
	if binding.is_empty():return {"error":ERR_DOES_NOT_EXIST,"graphic_id":graphic}
	var image: Dictionary=actors.bitmap_data.read_indexed_image(str(binding["member"]),int(binding["image_index"]))
	if image.is_empty():return {"error":ERR_FILE_CORRUPT,"graphic_id":graphic}
	#5BB8E0 asks bitmap.v30=5B9AA0 for the current original descriptor crop.
	var crop:=Crop.request_rect(graphic,int(binding["descriptor_u32"]),Vector2i(image["width"],image["height"]))
	if animated:
		#5BBD90 reads the bitmap's last adopted/drawn frame, not owner.frame.
		var extent:=Vector2i(bitmap.decode_s16(0x42),bitmap.decode_s16(0x40))
		crop=Rect2i(crop.position+Vector2i(bitmap.decode_s16(0x3e)*extent.x,bitmap.decode_s16(0x3c)*extent.y),extent)
	if crop.size.x<=0 or crop.size.y<=0 or local.x<0 or local.y<0 or local.x>=crop.size.x or local.y>=crop.size.y:
		return {"error":OK,"hit":false}
	if bitmap.decode_u32(0x30)!=0:return {"error":OK,"hit":true}
	#The loaded KBMP source is8bpp. 5BC1E0 uses its stored row order/stride;
	#palette alpha and source index0 appearance do not replace the raw key test.
	var source_point:=crop.position+local
	var source: PackedByteArray=image["pixels"]
	var value:=int(source[source_point.y*int(image["stride"])+source_point.x])
	return {"error":OK,"hit":value!=bitmap.decode_u32(0x34)}

func _flag_hit(child: RefCounted,local: Vector2i) -> Dictionary:
	return _flag_bitmap_hit(child.bitmap,local)

func _flag_bitmap_hit(bitmap: PackedByteArray,local: Vector2i) -> Dictionary:
	#4061B0 first checks the actual compound68x52 bounds (right/bottom
	#exclusive), then shadow, then the shifted body. Emblem is not tested.
	var bounds:=Rect2i(Vector2i.ZERO,Vector2i(bitmap.decode_s16(4),bitmap.decode_s16(6)))
	if not bounds.has_point(local):return {"error":OK,"hit":false}
	var shadow_binding: Dictionary=actors.resource_ref(int(actors.rules["flag_rules"]["shadow_graphic"]))
	var shadow: Dictionary=actors.bitmap_data.read_indexed_image(str(shadow_binding["member"]),int(shadow_binding["image_index"]))
	var shadow_crop:=Crop.request_rect(int(actors.rules["flag_rules"]["shadow_graphic"]),int(shadow_binding["descriptor_u32"]),Vector2i(shadow["width"],shadow["height"]))
	var offset: Array=actors.rules["flag_rules"]["shadow_offset"]
	var shadow_point:=local-Vector2i(offset[0],offset[1])
	if shadow_point.x>=0 and shadow_point.y>=0 and shadow_point.x<shadow_crop.size.x and shadow_point.y<shadow_crop.size.y:
		var bytes: PackedByteArray=shadow["pixels"]
		var at:=shadow_crop.position+shadow_point
		if bytes[at.y*int(shadow["stride"])+at.x]!=0:return {"error":OK,"hit":true}
	var body_offset: Array=actors.rules["flag_rules"]["direction_offsets"][bitmap.decode_s16(0x3c)]
	return _indexed_hit(bitmap,local-Vector2i(body_offset[0],body_offset[1]),true)

func _hit(child: RefCounted,point: Vector2i) -> Dictionary:
	#5BF1D0 enabled gate precedes the adopted bitmap's specialized v38.
	if child.read_i32(0x24)==0:return {"error":OK,"hit":false}
	var local:=Vector2i(Calc.i32(point.x-_position(child).x),Calc.i32(point.y-_position(child).y))
	if child is Terrain.Decoration:
		#519E30 adopts625594, whose v38 is the same5BB8E0 indexed-key
		#implementation. Full image bounds do not imply an opaque hit.
		var graphic: int=int(child.command["graphic_id"])
		var bitmap:=PackedByteArray();bitmap.resize(0x38)
		bitmap.encode_u32(12,graphic);bitmap.encode_u32(0x14,0x40)
		return _resource_hit(bitmap,local,false,child.renderer.rules["bindings"][str(graphic)])
	if child is LabelActor:
		#614D78/614E18.v38=5B9DC0 genuinely uses an inclusive rectangle.
		if child.label.is_empty():return {"error":OK,"hit":false}
		var extent: Vector2i=child.label["size"]
		return {"error":OK,"hit":local.x>=0 and local.y>=0 and local.x<=extent.x and local.y<=extent.y}
	if child is SpeechActor:
		#617354.v38=5BB8E0 ->5B9AA0; all actual composite+C areFFFFFFFF,
		#so original resource-crop lookup fails.53B040 inner click is separate.
		return {"error":OK,"hit":false}
	if child is FlagActor:return _flag_hit(child,local)
	return _indexed_hit(child.bitmap,local,not child is Building)

func query_rectangle(rectangle: Rect2i,maximum_order: Variant=null) -> Dictionary:
	#5B9720 traverses from tail to head. It does not exclude negative order.
	var hits: Array[RefCounted]=[]
	for index in range(draw_list.entries.size()-1,-1,-1):
		var child: RefCounted=draw_list.entries[index]
		if maximum_order!=null and int(maximum_order)<child.draw_order():continue
		var bounds:=_bounds(child)
		if int(bounds["error"])!=OK:return bounds
		var intersection: Rect2i=bounds["rectangle"].intersection(rectangle)
		if intersection.size.x<=0 or intersection.size.y<=0:continue
		#Source deliberately probes exclusive right/bottom coordinates too.
		for point: Vector2i in [intersection.position,intersection.end,
				Vector2i(intersection.end.x,intersection.position.y),Vector2i(intersection.position.x,intersection.end.y)]:
			var result:=_hit(child,point)
			if int(result["error"])!=OK:return result
			if bool(result["hit"]):hits.append(child);break
	return {"error":OK,"actors":hits}

func pick_hover(local_point: Vector2i,viewport_origin: Vector2i) -> Dictionary:
	#51D0E0 uses4x4 around the translated point, then5B9880(mask200000,1),
	#then only the first remaining item; an unexpected tag does not try next.
	var point:=Vector2i(Calc.i32(local_point.x+viewport_origin.x),Calc.i32(local_point.y+viewport_origin.y))
	var result:=query_rectangle(Rect2i(Vector2i(Calc.i32(point.x-2),Calc.i32(point.y-2)),Vector2i(4,4)))
	if int(result["error"])!=OK:return result
	for child: RefCounted in result["actors"]:
		if (child.read_i32(0x18)&0x200000)==0:continue
		var tag:=Calc.u32(child.read_i32(0x1c))
		if tag>=22 and tag<=23:return {"error":OK,"actor":child,"owner":child.owner,"actor_type":tag}
		break
	return {"error":OK,"actor":null,"owner":{},"actor_type":24}

func query_ui_point(original_visuals: Array,point: Vector2i,maximum_order: Variant=null) -> Dictionary:
	#5B9640 is a different source query from map5B9720: reverse list,
	#skip negative order, call the actual wrapper.v28 once, return first hit.
	for index in range(original_visuals.size()-1,-1,-1):
		var visual: Dictionary=original_visuals[index]
		if int(visual["order"])<0:continue
		if maximum_order!=null and int(maximum_order)<int(visual["order"]):continue
		var result:=hit_ui_visual(visual,point)
		if int(result["error"])!=OK:return result
		if result["hit"]:return {"error":OK,"visual":visual}
	return {"error":OK,"visual":{}}

func hit_ui_visual(visual: Dictionary,point: Vector2i) -> Dictionary:
	#The original wrapper.v28 primitive does not inspect draw_order.
	#5B9640 and the control dispatcher apply their different list gates.
	if not visual.has("field_24"):return {"error":ERR_UNAVAILABLE,"field":"Original UI wrapper enabled scalar"}
	if int(visual["wrapper_vtable"].hex_to_int())==0x6230ac:
		if not visual.has("field_30") or not visual.has("field_34"):return {"error":ERR_UNAVAILABLE,"field":"Original591120 wrapper scalars"}
		if int(visual["field_30"])>1 or int(visual["field_34"])>=3:return {"error":OK,"hit":false}
	if int(visual["field_24"])==0:return {"error":OK,"hit":false}
	return _ui_bitmap_hit(visual,point-Vector2i(visual["position"][0],visual["position"][1]))

func query_command_objects(world: RefCounted,local_point: Vector2i,viewport_origin: Vector2i,mask: int) -> Dictionary:
	#51D440 is the distinct world-object list used by5135F0, not hover's
	#first render-cache pointer. Its caller constructs an empty CDataList.
	var point:=Vector2i(Calc.i32(local_point.x+viewport_origin.x),Calc.i32(local_point.y+viewport_origin.y))
	var queried:=query_rectangle(Rect2i(point-Vector2i(2,2),Vector2i(4,4)))
	if int(queried["error"])!=OK:return queried
	var result: Array[int]=[]
	var current: int=world.current_force_index() #46AAD0; not SmallUI+1360.
	if current<0:return {"error":OK,"references":result}
	for child: RefCounted in queried["actors"]:
		if (child.read_i32(0x18)&0x200000)==0:continue
		var tag: int=child.read_i32(0x1c)
		var reference:=0
		var independent:=false
		if tag==22:
			#52EAB0→454DF0 uses the real common250 building ordinal.
			var ordinal:=int(child.owner["identity_index"])
			reference=int((world.cities[ordinal] if ordinal<50 else world.facilities[ordinal-50])["object_ref"])
		elif tag==23:
			#52FDF0→4532C0 resolves independent Unit by its own ordinal.
			reference=0x30000+int(child.owner["identity_index"])
			independent=true
		elif tag==36:return {"error":ERR_UNAVAILABLE,"field":"51D440 direct-world-owner tag36 actor"}
		else:continue
		#46EB60 Find suppresses duplicates before any ownership branch.
		if reference in result:continue
		var raw: int=world.source_raw_force(reference)
		var canonical:=ActorWorld._canonical_force(world,raw)
		var required:=0x20 if independent else 0x10
		if ActorWorld._force_valid(world,canonical) and canonical==current:
			required=(2 if independent else 1) if raw==current else (8 if independent else 4)
		if (mask&required)==0:continue
		if independent:result.append(reference) #46EF70 AddTail.
		else:result.push_front(reference) #46EF20 AddHead, not a new sort.
	return {"error":OK,"references":result}

func pick_command_target(world: RefCounted,local_point: Vector2i,viewport_origin: Vector2i) -> Dictionary:
	#5135F0 adds command eligibility to51D440(mask3), then418600. The
	#zero/single branches are noninteractive; multiple objects require the
	#original popup, not an arbitrary first item or a distance comparison.
	var queried:=query_command_objects(world,local_point,viewport_origin,3)
	if int(queried["error"])!=OK:return queried
	var eligible: Array[int]=[]
	for reference: int in queried["references"]:
		if not world.source_object_valid(reference):continue
		var object: Dictionary=world.source_objects[reference]
		var type:=int(object["identity_type_code"])
		if type in [4,5]:
			var kind:=int(object["type_index"])
			var packed:=int(object["durability_raw"])
			if kind<0 and packed==0:continue #435380 complete packedword.
			if (packed&0x8000)!=0:continue #4353A0.
			var category: int=world.scenario.FACILITY_CLASSES[kind] if kind>=0 and kind<17 else 11
			if category<0 or category>6:continue #4353D0.
		elif type==3:
			if (int(world.militaries[int(object["military_index"])]["flags_raw"])&8)==0:continue
		else:continue
		eligible.append(reference) #46EF70 preserves this filtered order.
	if eligible.size()>1:return {"error":ERR_UNAVAILABLE,"field":"418600 interactive multiple-object popup","references":eligible}
	return {"error":OK,"reference":eligible[0] if not eligible.is_empty() else -1}

static func command_operation_code(world: RefCounted,reference: int) -> int:
	#5137B0: source object's real class/flags select a task operation number.
	#These numbers are kept raw; they are not an invented menu or command.
	if not world.source_object_valid(reference):return -1
	var object: Dictionary=world.source_objects[reference]
	if int(object["identity_type_code"]) in [4,5]:
		var kind:=int(object["type_index"])
		var category: int=world.scenario.FACILITY_CLASSES[kind] if kind>=0 and kind<17 else 11
		if category<0 or category>6:return -1
		return 0 if category==0 else (1 if category<=2 else 2)
	var flags:=int(world.militaries[int(object["military_index"])]["flags_raw"])
	if (flags&0x200000)!=0:return 5
	return 4 if (flags&0x100000)!=0 else 3

func _ui_bitmap_hit(visual: Dictionary,local: Vector2i) -> Dictionary:
	var bitmap:=str(visual["source_drawable_header_hex"]).hex_decode()
	var kind:=bitmap.decode_u32(0)
	if kind==0x6254dc:
		#5B9DC0 is a genuine inclusive rectangle virtual override.
		return {"error":OK,"hit":(bitmap.decode_u32(0x14)&1)==0 and local.x>=0 and local.y>=0 and local.x<=bitmap.decode_s16(4) and local.y<=bitmap.decode_s16(6)}
	if kind==0x6001c0:return _flag_bitmap_hit(bitmap,local)
	var graphic:=bitmap.decode_s32(12)
	var animated:=kind==0x625660
	if kind in [0x603ad0,0x603b58]:
		#428020 ->428340 creates a real temporary animated bitmap. It
		#uses the current button-state nibble, not the whole source strip.
		if graphic==-1:
			#428020's separate5BBC60 branch calls v20=5B9E10 and tests
			#its inclusive RECT. Unlike5B9DC0, it does not read modebit1.
			return {"error":OK,"hit":local.x>=0 and local.y>=0 and local.x<=bitmap.decode_s16(4) and local.y<=bitmap.decode_s16(6)}
		var binding: Dictionary=actors.bitmap_data.resource_ref(graphic)
		if binding.is_empty():return {"error":ERR_DOES_NOT_EXIST,"graphic_id":graphic}
		var image: Dictionary=actors.bitmap_data.image_info(binding["member"],int(binding["image_index"]))
		var mode:=bitmap.decode_u32(0x14)
		bitmap=PackedByteArray()
		bitmap.resize(0x44)
		bitmap.encode_u32(12,Calc.u32(graphic))
		bitmap.encode_u32(0x14,mode)
		bitmap.encode_u16(0x38,1)
		bitmap.encode_u16(0x3a,int(visual["columns"]))
		bitmap.encode_u16(0x3e,(int(visual["frame_map"])>>(Crop.button_state(int(visual["flags"]))*4))&15)
		bitmap.encode_u16(0x40,int(image["height"]))
		bitmap.encode_u16(0x42,int(image["width"])/int(visual["columns"]))
		return _resource_hit(bitmap,local,true,binding)
	if not kind in [0x625594,0x625660,0x6036c0,0x603320,0x602904]:return {"error":ERR_UNAVAILABLE,"field":"Original UI bitmap hit virtual","vtable":kind}
	return _resource_hit(bitmap,local,animated,actors.bitmap_data.resource_ref(graphic) if graphic!=-1 else {})

static func tooltip_placement(point: Vector2i,extent: Vector2i) -> Dictionary:
	#524FA0 is the shared original528110/528D60/5295D0 placement helper.
	#Its643 threshold and1024x736 bounds are source constants, not HUD guesses.
	var x:=point.x
	var y:=point.y
	var right:=Calc.i32(x+extent.x)
	var bottom:=Calc.i32(y+extent.y)
	if Calc.i32(right-x)>1024 or Calc.i32(bottom-y)>736:
		return {"accepted":false,"position":point}
	if x>643:
		x=Calc.i32(x-extent.x)
		right=Calc.i32(right-extent.x)
	if x<0:
		right=Calc.i32(right-x)
		x=0
	if right>1024:x=Calc.i32(x+Calc.i32(1024-right))
	if y<0:
		bottom=Calc.i32(bottom-y)
		y=0
	if bottom>736:y=Calc.i32(y+Calc.i32(736-bottom))
	return {"accepted":true,"position":Vector2i(x,y)}

func left_button_up(flags: int,local_point: Vector2i,source_gates: Dictionary={}) -> Dictionary:
	#5207E0's decision after the caller has supplied the actual51CA50 and
	#51EF70 service results. This does not simulate those services or send
	#Doc messages. An unbound live host remains an explicit dependency.
	if source_gates.is_empty():return {"error":ERR_UNAVAILABLE,"required_original_va":0x5207e0,"field":"Actual MainView UI/cursor and Doc host required"}
	var mode:=int(source_gates["mode_raw"])
	var result: Dictionary={"error":OK,"cursor_update":mode==1,"mark_inside":false,"dispatch_doc":false}
	if mode==1:
		if flags==0x3039:return result
		result["mark_inside"]=true
	if bool(source_gates["ui_consumed"]) or not bool(source_gates["cursor_is_arrow"]):return result
	result["dispatch_doc"]=true
	result["message"]=0x7d1
	result["parameter"]=Calc.u32((local_point.x&65535)|((local_point.y&65535)<<16))
	result["flags"]=flags
	return result

static func scroll_cursor_resource(point: Vector2i,view: Rect2i,bounds: Rect2i,inside: bool,mode: int,fast_global: int,pressed: bool) -> int:
	#51E2A0 pure resource selection; the caller still performs LoadCursorA.
	var threshold:=4 if mode==0 and fast_global!=0 else 32
	if not inside:return -1
	var left:=false
	var right:=false
	var top:=false
	var bottom:=false
	if point.x<threshold:
		if bounds.position.x<view.position.x:left=true
	elif view.size.x-point.x<=threshold and view.end.x<bounds.end.x:
		right=true
	if point.y<threshold:
		if bounds.position.y<view.position.y:top=true
	elif view.size.y-point.y<=threshold and view.end.y<bounds.end.y:
		bottom=true
	var direction:=-1
	if top:
		if left:direction=7
		elif right:direction=4
		else:direction=0
	elif bottom:
		if left:direction=6
		elif right:direction=5
		else:direction=2
	elif left:direction=3
	elif right:direction=1
	if direction==-1:return -1
	return 12000+direction+(8 if pressed else 0)

static func update_scroll_cursor(point: Vector2i,view: Rect2i,bounds: Rect2i,inside: bool,mode: int,fast_global: int,pressed: bool,current_resource: int) -> Dictionary:
	if not inside:
		return {"resource":current_resource,"changed":false}
	var next_resource: int=scroll_cursor_resource(point,view,bounds,inside,mode,fast_global,pressed)
	return {"resource":next_resource,"changed":next_resource!=current_resource}

func update_view_cursor(point: Vector2i,view: Rect2i,bounds: Rect2i,mode: int,fast_global: int,pressed: bool) -> Dictionary:
	var result:=update_scroll_cursor(point,view,bounds,pointer_inside,mode,fast_global,pressed,cursor_resource)
	cursor_resource=int(result["resource"])
	return result

func reset_view_cursor(view: Rect2i,bounds: Rect2i,mode: int,fast_global: int) -> void:
	#51EF20 sets stock arrow BEFORE51E400(center,1), then51CCB0(0).
	cursor_resource=-1
	update_view_cursor(Vector2i(512,384),view,bounds,mode,fast_global,true)
	pointer_inside=false
	cursor_reset_pending=true

func mouse_move(flags: int,point: Vector2i,view: Rect2i,bounds: Rect2i,mode: int,fast_global: int,minimap_hit: bool) -> Dictionary:
	#5208C0 ordered cursor/hover gates. The host executes the named source
	#services below; this decision must not silently replace those effects.
	if cursor_reset_pending:
		cursor_reset_pending=false
		pointer_inside=true #51CCB0(1), before the mode/sentinel checks.
	var result: Dictionary={"hover_query":false,"construction_refresh":false,
		"region_refresh":false,"cell_notice":false,"speech_move":false,"early_return":false}
	if mode==0:
		update_view_cursor(point,view,bounds,mode,fast_global,true)
		if flags==0x3039:
			result["early_return"]=true
			return result
		pointer_inside=true
	if minimap_hit:reset_view_cursor(view,bounds,mode,fast_global)
	if mode==1:update_view_cursor(point,view,bounds,mode,fast_global,(flags&1)!=0)
	result["hover_query"]=cursor_resource==-1 and not minimap_hit
	result["construction_refresh"]=true #51F680; actual source2F0 gate is in service.
	result["region_refresh"]=true #5204E0; actual source308 gate is in service.
	result["cell_notice"]=true #51F9F0; not an optional hover tooltip.
	result["speech_move"]=true #534000 calls531870 only whenflags&1.
	return result

func left_button_down(point: Vector2i,view: Rect2i,bounds: Rect2i,mode: int,fast_global: int) -> void:
	#51EEE0: mode gate cursor update (51E400 pressed=1) first, then View+180 unconditional clear.
	if mode==1:
		update_view_cursor(point,view,bounds,mode,fast_global,true)
	field_180_raw=0

func right_button_up(flags: int,local_point: Vector2i) -> Dictionary:
	return {"error":OK,"message":0x7d3,"parameter":Calc.u32((local_point.x&65535)|((local_point.y&65535)<<16)),"flags":flags}
