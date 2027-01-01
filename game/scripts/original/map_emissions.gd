class_name San9MapEmissions
extends RefCounted
## Original building auxiliary3/4 creation:53B460/53B870->53B350/53B200.
## Uses source per-type rows and original reseeded RNG, not procedural effects.
## Source rows, RNG phases and real bitmap/list creation are compared with
## original instructions. The campaign scene's remaining layers are separate.
const Calc = preload("res://scripts/original/san_calc.gd")
const EmissionActor=preload("res://scripts/original/map_emission_actor.gd")
var actors: RefCounted
var rng: RefCounted

func _init(original_actors: RefCounted, original_rng: RefCounted) -> void:
	actors = original_actors
	rng = original_rng

func register_commands(commands: Array[Dictionary],state: Dictionary,tick: int,target_list: RefCounted) -> Dictionary:
	#53B350 creates/adopts/registers every successful row in its original
	#order. RNG phases were consumed by that same source row builder.
	var result: Array[RefCounted]=[]
	for command: Dictionary in commands:
		var actor:=EmissionActor.new(actors,tick,-1)
		var error:=actor.initialize_original(command,state)
		if error!=OK:return {"error":error,"actors":result}
		target_list.register_actor(actor,int(command["aux_flags"]))
		result.append(actor)
	return {"error":OK,"actors":result}

func create_building_actors(state: Dictionary,date_raw: int,layer: int,tick: int,target_list: RefCounted) -> Dictionary:
	assert(layer==3 or layer==4)
	var commands:=building_layer3(state,date_raw) if layer==3 else building_layer4(state,date_raw)
	return register_commands(commands,state,tick,target_list)

func source_seed(state: Dictionary, date_raw: int) -> int:
	#52F110 calls46A600->46A5A0: raw date /30, signed remainder12,+1.
	#The source uses month, not the unconverted1232688+14 date dword.
	var month: int = (Calc.i32(date_raw)/30)%12+1
	return Calc.i32(month+int(state["native_field14"])+int(state["identity_index"]))

func _order_bounds(state: Dictionary) -> Vector2i:
	#522CF0 starts both bounds at0, reads every source part's order_delta+18.
	var index: int = actors.building_template_index(int(state["type_index"]),int(state["flags44"])&1,int(state["durability"]),int(state["environment"]))
	var bounds := Vector2i.ZERO
	if index < 0: return bounds
	for row: Array in actors.rules["building_templates"][index]["rows"]:
		bounds.x = maxi(bounds.x,int(row[6]))
		bounds.y = mini(bounds.y,int(row[6]))
	return bounds

func emit_rows(mode: int, source: Dictionary, origin: Vector2i, order: int,
		seed: int, probability: int, owner_identity: int) -> Array[Dictionary]:
	#53B350 restores the campaign RNG after each table, including all random
	#phases consumed by successfully created53B200 children. No fixed phase.
	var previous: int = rng.game_grand()
	rng.game_srand(seed)
	var result: Array[Dictionary] = []
	for i in source["rows"].size():
		if rng.kakuritsu(probability,11,1) == 0: continue
		var row: Array = source["rows"][i]
		result.append({"graphic_id":5613 if mode == 0 else (5611 if mode == 1 else 5612),
			"position":origin+Vector2i(int(row[0]),int(row[1])),"draw_order":order,
			"rows":1,"columns":8,"frame":rng.rnd(8,11,1),"mode":0x40,"effects":0,
			"aux_flags":0x40000203 if mode == 0 else 0x40000204,"native_actor_type":0x16,
			"period_ms":100,"owner_identity_index":owner_identity,"emission_mode":mode,
			"source_row_va":str(source["source_va"]).hex_to_int()+i*8})
	rng.game_srand(previous)
	return result

static func animation_state(command: Dictionary) -> Dictionary:
	#53B1A0(0)->532160 timer0/cycles-1; callback5308E0 delegates53DA30.
	#Reuse Actors.advance_generic_bitmap_clock, preserving the random phase.
	return {"frame":int(command["frame"]),"period_ms":int(command["period_ms"]),
		"last_tick":0,"initialized":false,"total_frames":8,
		"frame_sequence":PackedInt32Array(),"sequence_cursor":0}

func building_layer3(state: Dictionary, date_raw: int) -> Array[Dictionary]:
	if (int(state["render_flags"])&2) == 0: return []
	var bounds := _order_bounds(state)
	var anchor: Vector2i = actors.actor_anchor(state["flat_position"])
	return create_layer3(state,date_raw,anchor.y+30000+bounds.y,anchor.y+30000+bounds.x)

func create_layer3(state: Dictionary,date_raw: int,minimum_order: int,maximum_order: int) -> Array[Dictionary]:
	#Complete53B460 receives its minimum/maximum order from532880's parent.
	var result: Array[Dictionary] = []
	var kind := int(state["type_index"])
	if kind < 0 or kind > 16: return result
	for source: Dictionary in actors.rules["building_emission_rules"]["layer3"][kind]:
		var side := int(source["order_side"])
		#Original wrappers use raw flat X/Y for effect positions; height-adjusted
		#anchor Y is used only in the front/back component order arguments.
		var order := maximum_order+1 if side == 1 else minimum_order-1
		result.append_array(emit_rows(0,source,state["flat_position"],order,source_seed(state,date_raw),25,int(state["identity_index"])))
	return result

func building_layer4(state: Dictionary, date_raw: int) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	#532880 case4:52EA20 damage variant and52E220 bit1/52ED50 bit2 gate it.
	var kind := int(state["type_index"])
	if kind < 0 or kind > 16: return result
	if actors.building_damage_variant(kind,int(state["durability"])) != 0: return result
	if (int(state["flags44"])&1) != 0 and (int(state["render_flags"])&2) == 0: return result
	return create_layer4(state,date_raw,actors.actor_anchor(state["flat_position"]).y+30000+_order_bounds(state).x)

func create_layer4(state: Dictionary,date_raw: int,maximum_order: int) -> Array[Dictionary]:
	#Complete53B870;532880's damage/visibility gate lives in its caller above.
	var result: Array[Dictionary] = []
	var kind := int(state["type_index"])
	if kind < 0 or kind > 16: return result
	var variant: int = actors.attribute_graphic_variant(int(state["attribute54"]),int(state["attribute58"]))
	var seed := source_seed(state,date_raw)
	var modes: Array = [1,2] if variant == 2 else [1 if seed%2 != 0 else 2]
	var order := maximum_order+1
	for mode in modes:
		var source: Dictionary = actors.rules["building_emission_rules"]["layer4_mode"+str(mode)][kind]
		result.append_array(emit_rows(mode,source,state["flat_position"],order,seed,50,int(state["identity_index"])))
	return result
