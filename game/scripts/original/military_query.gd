class_name San9MilitaryQuery
extends RefCounted
##Original ordered military selectors used by461D50 and464910. Physical
##range/facing, canonical-force filtering and diplomacy remain distinct.
const Calc=preload("res://scripts/original/san_calc.gd")
const Membership=preload("res://scripts/original/person_membership.gd")
const Military=preload("res://scripts/original/military_data.gd")
const Geometry=preload("res://scripts/original/unit_geometry.gd")
const WorldGrid=preload("res://scripts/original/world_grid_initialization.gd")

static func execution_master_sequence(world: RefCounted) -> Dictionary:
	#509A10→46F300(474960,0): original1100 order, no force/order filter.
	var sequence: Array[int]=[]
	for index in 1100:
		var military: Dictionary=world.militaries[index]
		if not Membership.military_valid(military):continue
		if (int(military["flags_raw"])&1)!=0:
			var reference: int=int(military["reference_64"])
			if not world.source_objects.has(reference) or not world.source_object_valid(reference):
				return {"error":ERR_UNAVAILABLE,"required_original_va":0x45def0,"military_index":index,"field":"Actual embedded outer Building required"}
			var object: Dictionary=world.source_objects[reference]
			#435380 is NULL type AND zero durability;4353A0 is rawu16 bit15.
			var kind: int=int(object["type_index"])
			var durability: int=Calc.u16(int(object["durability_raw"]))
			if (kind<0 and durability==0) or (durability&0x8000)!=0:continue
		sequence.append(index)
	return {"error":OK,"military_sequence":sequence}

static func contact_predicate(world: RefCounted,source_index: int,target_index: int) -> Dictionary:
	#508F50 resolves embedded military to462740's outer Building, then
	#v+A8(other,1):462E80 or4363B0, original InflateRect/IntersectRect.
	var objects: Array[Dictionary]=[]
	for index in [source_index,target_index]:
		var military: Dictionary=world.militaries[index]
		if (int(military["flags_raw"])&1)==0:
			if not Membership.military_valid(military):return {"error":OK,"value":false}
			objects.append(military)
		else:
			var reference:=int(military["reference_64"])
			if reference==-1:return {"error":OK,"value":false}
			if (Calc.u32(reference)>>16) not in [4,5]:return {"error":ERR_UNAVAILABLE,"required_original_va":0x462740,"field":"Actual embedded outer Building required"}
			if not world.source_object_valid(reference):return {"error":OK,"value":false}
			objects.append(world.source_objects[reference])
	var first: Rect2i=objects[0]["subcell_rect"]
	var second: Rect2i=objects[1]["subcell_rect"]
	var overlap:=first.grow(5).intersection(second)
	return {"error":OK,"value":overlap.size.x>0 and overlap.size.y>0}

static func person_action_group(world: RefCounted,reference: int) -> Dictionary:
	#44CD00; neutral numeric group, not an inferred skill/category name.
	var person: Dictionary=world.persons[reference]
	var location:=int(person["location_military_index"])
	if location<0 or not Membership.military_valid(world.militaries[location]) or int(person["status_code"]) not in [0,1,2,3]:return {"error":OK,"value":3}
	var military: Dictionary=world.militaries[location]
	var command:=int(military["order"].current_type(int(military["military_status_code"])))
	if command<38 or command>52:return {"error":OK,"value":3}
	#464710 differs from vAC4646A0: no currentSquare/secondary ship override.
	var definition_ref:=0x130000+27 if int(military["military_status_code"]) in [5,6,7] else int(military["reference_6c"])
	if definition_ref==-1:return {"error":OK,"value":3}
	var slot:=definition_ref-0x130000
	if slot<0 or slot>=world.formations.size():return {"error":ERR_UNAVAILABLE,"required_original_va":0x464710,"field":"Actual primary formation required"}
	var identity:=int(world.formations[slot]["identity_index"])
	#448A00's actual fourteen-byte switch table selects12/13/14/24/25.
	if identity==65535 or identity in [12,13,14,24,25,27]:return {"error":OK,"value":3}
	var value:=Calc.get_bit_u32(int(person["flags_raw"]),0x1f0000)
	return {"error":OK,"value":value/3 if value>=0 and value<9 else 3}

static func speech_attackers_multiple(world: RefCounted,target_index: int) -> Dictionary:
	#475480 first46F280(474170) enumerates positive-soldier state1/8/5
	#independent Units targeting the supplied military. 4626B0's flags3
	#test proves the474BA0 embedded source branch cannot occur in this chain.
	var target: Dictionary=world.militaries[target_index]
	var identity: int=(int(target["identity_type_code"])<<16)|int(target["identity_index"])
	if (int(target["flags_raw"])&1)!=0:
		var reference:=int(target["reference_64"])
		if not world.source_object_valid(reference):return {"error":ERR_UNAVAILABLE,"required_original_va":0x45def0,"field":"Actual embedded outer source identity required"}
		var object: Dictionary=world.source_objects[reference]
		identity=(int(object["identity_type_code"])<<16)|int(object["identity_index"])
	var prefix: Array[int]=[]
	for index in 1100:
		var military: Dictionary=world.militaries[index]
		if not Membership.military_valid(military) or int(military["soldiers"])<=0 or int(military["military_status_code"]) not in [1,8,5] or index==target_index:continue
		#4626B0 rejects flags3, then460900 compares45F0C0's raw target.
		if (int(military["flags_raw"])&3)!=0:continue
		if identity!=-1 and int(military["order"].target_ref_raw)==identity:prefix.append(index)
	var sequence: Array[int]=[]
	for index in prefix:
		var military: Dictionary=world.militaries[index]
		#465860 rejects either flags2, then uses462FE0's actual range.
		if (int(target["flags_raw"])&2)!=0:continue
		var distance:=_independent_attack_range(world,military,target)
		if int(distance["error"])!=OK:return distance
		var radius:=Calc.i32(Calc.mul_low32(int(distance["value"]),5))
		if radius<=0:continue
		var rectangle: Rect2i=military["subcell_rect"]
		var other: Rect2i=target["subcell_rect"]
		if (int(target["flags_raw"])&1)!=0:
			other=world.source_objects[int(target["reference_64"])]["subcell_rect"]
		var overlap:=rectangle.grow(radius).intersection(other)
		if overlap.size.x>0 and overlap.size.y>0:sequence.append(index)
	return {"error":OK,"value":sequence.size()>1,"military_sequence":sequence,"targeting_prefix":prefix}

static func _independent_attack_range(world: RefCounted,source: Dictionary,target: Dictionary) -> Dictionary:
	#462FE0 only in the independent/flags2-clear domain proven above.
	var effective:=Military.effective_definition(world,source)
	if int(effective["error"])!=OK:return effective
	if not bool(effective["valid"]):return {"error":OK,"value":0}
	var identity:=int(effective["identity_index"])
	#Actual463174 switch:10=>3,height;20/22..25=>2,noheight;
	#21/26=>1,target restrictions,noheight; remaining=>2,height.
	var base:=3 if identity==10 else(1 if identity in [21,26] else 2)
	var source_square:=int(source["current_square_index"])
	var target_square:=int(target["current_square_index"])
	if identity in [21,26]:
		if (int(target["flags_raw"])&1)!=0:
			var object: Dictionary=world.source_objects[int(target["reference_64"])]
			var kind:=int(object["type_index"])
			if kind<0 or int(world.building_types[kind]["class_code"])!=1:return {"error":OK,"value":0}
		elif target_square<0:
			return {"error":ERR_UNAVAILABLE,"required_original_va":0x45d070,"field":"Actual nonNULL21/26 target current Square required"}
		elif world.grid.terrain_group(target_square)!=4:
			#Reuse the already recovered45D070: live region association,
			#valid/nonempty outer object and449D80 map RECT PtInRect.
			var object:=WorldGrid._actual_building(world,target_square)
			if object.is_empty():return {"error":OK,"value":0}
			var kind:=int(object["type_index"])
			if kind<0 or int(world.building_types[kind]["class_code"])!=1:return {"error":OK,"value":0}
	var elevation:=identity not in [20,21,22,23,24,25,26]
	if elevation:
		var first:=int(world.grid.record(source_square)["level"]) if source_square>=0 else 0
		var second:=int(world.grid.record(target_square)["level"]) if target_square>=0 else 0
		var delta:=first-second
		base+=1 if delta==1 else(2 if delta>1 else 0)
	return {"error":OK,"value":base}

static func facing_range_predicate(world: RefCounted,source_index: int,target_index: int) -> Dictionary:
	#464800. This is physical range/facing, not45E180 enemy filtering and
	#not461D50's inflated-RECT/path candidate query.
	var target: Dictionary=world.militaries[target_index]
	if not Membership.military_valid(target):return {"error":OK,"value":false}
	var target_type:=int(target["order"].current_type(int(target["military_status_code"])))
	if (int(target["flags_raw"])&1)==0 and not (target_type>=38 and target_type<=52):return {"error":OK,"value":false}
	var source: Dictionary=world.militaries[source_index]
	if (int(source["flags_raw"])&1)!=0:return {"error":ERR_UNAVAILABLE,"required_original_va":0x45def0,"field":"Original embedded-source vAC definition required"}
	var effective:=Military.effective_definition(world,source)
	if int(effective["error"])!=OK:return effective
	if not bool(effective["valid"]) or int(effective["identity_index"])==27:return {"error":OK,"value":false}
	var definition: Dictionary=world.formations[int(effective["identity_index"])]
	var first:=Geometry.subcell_center(source["subcell_rect"])
	var second:=Geometry.subcell_center(target["subcell_rect"])
	var dx:=Calc.i32(second.x-first.x)
	var dy:=Calc.i32(second.y-first.y)
	var distance:=Calc.sqr(Calc.i32(Calc.mul_low32(dx,dx)+Calc.mul_low32(dy,dy)))
	var bound:=Calc.i32(Calc.mul_low32(int(definition["native_field_70"]),5)+world.geometry.troop_side(int(source["soldiers"])))
	if distance>bound:return {"error":OK,"value":false}
	return {"error":OK,"value":Geometry.facing_sector_contains(first,second,int(source["native_field_2c"]),int(definition["native_field_74"]))}

static func command_military(world: RefCounted,index: int,target: bool=false) -> int:
	#4643F0/464430 resolve45F050/45F0C0's EFFECTIVE subject/target.
	#Tag3 uses4532C0's850-slot bounds without adding a validity check;
	#tag4/5 requires the actual outer building before virtual+64.
	var military: Dictionary=world.militaries[index]
	var payload: PackedInt32Array=military["order"].effective_payload(int(military["military_status_code"]),int(military["reference_64"]))
	var reference:=int(payload[1 if target else 0])
	var tag:=reference>>16
	if tag==3:return 250+(reference&65535) if (reference&65535)<850 else -1
	if tag in [4,5] and world.source_objects.has(reference) and world.source_object_valid(reference):
		return int(world.source_objects[reference]["military_index"])
	return -1

static func command_building(world: RefCounted,index: int,target: bool=false) -> int:
	#461EB0/461F70 resolve only the effective subject/target's tag4/5,
	#then require405840 and CChiikiBuildingData. They do not use+64.
	var military: Dictionary=world.militaries[index]
	var payload: PackedInt32Array=military["order"].effective_payload(int(military["military_status_code"]),int(military["reference_64"]))
	var reference:=int(payload[1 if target else 0])
	if (Calc.u32(reference)>>16) not in [4,5]:return -1
	return reference if world.source_objects.has(reference) and world.source_object_valid(reference) else -1

static func command_square(world: RefCounted,index: int) -> int:
	#461F40→4613C0(9)/4613E0→453260: subject's low16, actual40000 bound.
	var military: Dictionary=world.militaries[index]
	var payload: PackedInt32Array=military["order"].effective_payload(int(military["military_status_code"]),int(military["reference_64"]))
	var reference:=Calc.u32(int(payload[0]))
	var ordinal:=reference&65535
	return ordinal if (reference>>16)==9 and ordinal<world.grid.record_count else -1

static func square_region_building(world: RefCounted,square: int) -> int:
	#45C8A0 reads Square+28;454DF0 resolves the combined0..249 index and
	#requires actual outer-object validity. No empty/durability/footprint test.
	if square<0 or square>=world.grid.record_count:return -1
	var combined:=int(world.grid.record(square)["region_building_index"])
	if combined<0 or combined>=250:return -1
	var reference:=0x50000+combined if combined<50 else 0x40000+combined-50
	return reference if world.source_object_valid(reference) else -1

static func threat_candidates(world: RefCounted,source_index: int) -> Dictionary:
	#464910's three real ordered lists:474C00 physical;474500 canonical
	#inequality;474C50 independent same-subject/target-force OR45E180 enemy.
	var physical: Array[int]=[]
	var foreign: Array[int]=[]
	var qualified: Array[int]=[]
	for index in 1100:
		var target: Dictionary=world.militaries[index]
		if not Membership.military_valid(target) or (int(target["flags_raw"])&2)!=0 or (int(target["flags_raw"])&8)==0:continue
		var within:=facing_range_predicate(world,source_index,index)
		if int(within["error"])!=OK:return within
		if bool(within["value"]):physical.append(index)
	if not physical.is_empty():
		var canonical:=canonical_force(world,world.militaries[source_index])
		for index in physical:
			if canonical_force(world,world.militaries[index])!=canonical:foreign.append(index)
	if foreign.is_empty():return {"error":OK,"physical":physical,"foreign":foreign,"qualified":qualified}
	var subject:=command_military(world,source_index)
	var target_reference:=command_military(world,source_index,true)
	for index in foreign:
		if (int(world.militaries[index]["flags_raw"])&1)!=0:continue
		if _same_canonical(world,index,subject) or _same_canonical(world,index,target_reference):
			qualified.append(index)
			continue
		var enemy:=enemy_predicate(world,source_index,index)
		if int(enemy["error"])!=OK:return enemy
		if bool(enemy["value"]):qualified.append(index)
	return {"error":OK,"physical":physical,"foreign":foreign,"qualified":qualified,"subject_military_index":subject,"target_military_index":target_reference}

static func _same_canonical(world: RefCounted,source: int,target: int) -> bool:
	#45E1B0: a valid argument and pointer equality, includingNULL/NULL.
	return target>=0 and target<1100 and Membership.military_valid(world.militaries[target]) and canonical_force(world,world.militaries[source])==canonical_force(world,world.militaries[target])

static func execution_sequence(world: RefCounted) -> Dictionary:
	#50A140→46F300(473D70,0) reselects the real1100 enumeration, then
	#46F610(50A0E0,0) computes keys and performs stable descending order.
	var sequence: Array[int]=[]
	var metrics: Dictionary={}
	var keys: Dictionary={}
	for index in 1100:
		var military: Dictionary=world.militaries[index]
		if not Membership.military_valid(military):continue
		var command:=int(military["order"].current_type(int(military["military_status_code"])))
		if command<38 or command>52:continue
		var metric:=Military.execution_metric(world,military)
		if int(metric["error"])!=OK:return metric
		metrics[index]=int(metric["value"])
		keys[index]=int(military["order"].execution_sort_key(int(metric["value"]),int(military["military_status_code"])))
		sequence.append(index)
	var source_sequence: Array[int]=sequence.duplicate()
	for at in range(1,sequence.size()):
		var current:=at
		while current>0 and int(keys[sequence[current-1]])<int(keys[sequence[current]]):
			var previous:=sequence[current-1]
			sequence[current-1]=sequence[current]
			sequence[current]=previous
			current-=1
	return {"error":OK,"military_sequence":sequence,"source_sequence":source_sequence,"metrics":metrics,"keys":keys,"original_entry_va":0x50a140,"task_execution_applied":false}

static func sort_threat_candidates(world: RefCounted,references: Array) -> Dictionary:
	#474630 and46F610→46F430(mode0). Source computes all signed low32
	#keys before stable descending insertion; equal keys retain list order.
	var sequence: Array[int]=[]
	var scores: Dictionary={}
	for reference: int in references:
		var military: Dictionary=world.militaries[reference]
		var power:=Military.unit_power_rate(military,world.persons,1)
		if int(power["error"])!=OK:return power
		var rate:=int(power["value"])
		var commander:=Membership.commander(military,world.persons)
		if commander>=0 and int(world.persons[commander]["status_code"])==0:rate=rate/20
		scores[reference]=Calc.mul_low32(rate,int(military["soldiers"]))
		sequence.append(reference)
	for at in range(1,sequence.size()):
		var current:=at
		while current>0 and int(scores[sequence[current-1]])<int(scores[sequence[current]]):
			var previous:=sequence[current-1]
			sequence[current-1]=sequence[current]
			sequence[current]=previous
			current-=1
	return {"error":OK,"military_sequence":sequence,"scores":scores}

static func building_target_candidates(world: RefCounted,source_reference: int) -> Dictionary:
	#438750(0)→474370: combat,435810 directed enemy and438690 RECT
	#intersection.474560/46F610(mode1) then sorts by signed soldiers only.
	var source: Dictionary=world.source_objects[source_reference]
	var source_index:=int(source["military_index"])
	var result: Array[int]=[]
	if int(world.militaries[source_index]["soldiers"])<=0:return {"error":OK,"military_sequence":result}
	var kind:=int(source["type_index"])
	var category:=int(world.building_types[kind]["class_code"]) if kind>=0 and kind<17 else 11
	for index in 1100:
		var target: Dictionary=world.militaries[index]
		if not Membership.military_valid(target):continue
		var type:=int(target["order"].current_type(int(target["military_status_code"])))
		if type<38 or type>52:continue
		#4357C0/445490: classes7..10 accept a valid canonical Force;
		#other buildings preserve4453E0's directed relationship ordering.
		if not force_valid(world,canonical_force(world,target)):continue
		if category<7 or category>10:
			var enemy:=enemy_predicate(world,source_index,index)
			if int(enemy["error"])!=OK:return enemy
			if not bool(enemy["value"]):continue
		if (int(target["flags_raw"])&3)!=0 or (int(target["flags_raw"])&8)==0:continue
		var range_result:=_building_attack_range(world,source,target,category)
		if int(range_result["error"])!=OK:return range_result
		var radius:=int(range_result["value"])*5
		var rectangle: Rect2i=source["subcell_rect"]
		rectangle=rectangle.grow(radius)
		var other: Rect2i=target["subcell_rect"] #463190, flags1/2 already excluded.
		if rectangle.size.x<=0 or rectangle.size.y<=0 or other.size.x<=0 or other.size.y<=0:continue
		if rectangle.intersects(other):result.append(index)
	for at in range(1,result.size()):
		var current:=at
		while current>0 and int(world.militaries[result[current-1]]["soldiers"])>int(world.militaries[result[current]]["soldiers"]):
			var previous:=result[current-1]
			result[current-1]=result[current]
			result[current]=previous
			current-=1
	return {"error":OK,"military_sequence":result}

static func _building_attack_range(world: RefCounted,source: Dictionary,target: Dictionary,category: int) -> Dictionary:
	#4385A0/436A40/436B30. CFlag+4's six bytes are live, not the type
	#definition's flags. Source/target Square+14 is the original level.
	var flags: PackedByteArray=source["native_six_bytes"]
	var base_range:=3 if (int(flags[5])&1)!=0 or category==5 else 2
	var source_square:=int(world.militaries[int(source["military_index"])]["current_square_index"])
	var target_square:=int(target["current_square_index"])
	if source_square< -1 or source_square>=40000 or target_square< -1 or target_square>=40000:return {"error":ERR_UNAVAILABLE,"required_original_va":0x4385a0,"field":"Actual current Square operands required"}
	if (int(flags[4])&0x80)!=0 or category==6:
		#437550 checks target flags800 and the actual ordered+15C coverage.
		if target_square>=0 and (int(world.square_flags[target_square])&0x800)!=0:
			if not source.has("coverage_squares"):return {"error":ERR_UNAVAILABLE,"required_original_va":0x437550,"field":"Actual Building+15C coverage list required"}
			if source["coverage_squares"].has(target_square):return {"error":OK,"value":5}
	var source_level:=int(world.grid.record(source_square)["level"]) if source_square>=0 else 0
	var target_level:=int(world.grid.record(target_square)["level"]) if target_square>=0 else 0
	var delta:=source_level-target_level
	return {"error":OK,"value":base_range+(1 if delta==1 else(2 if delta>1 else 0))}

static func spatial_candidates(world: RefCounted,source_index: int,subcell_range: int) -> Array[int]:
	#473060 records source at+0C and range at+08; InflateRect precedes
	#IntersectRect. Win32 rejects empty/reversed rectangles and edge-only touch.
	var result: Array[int]=[]
	var source: Rect2i=world.militaries[source_index]["subcell_rect"]
	var left:=Calc.i32(source.position.x-subcell_range)
	var top:=Calc.i32(source.position.y-subcell_range)
	var right:=Calc.i32(source.end.x+subcell_range)
	var bottom:=Calc.i32(source.end.y+subcell_range)
	if right<=left or bottom<=top:return result
	#473CC0 v10=470420, v0C=453330: fifty embedded cities, two hundred
	#embedded facilities, then850 independent slots. Do not truncate to850.
	for index in 1100:
		var military: Dictionary=world.militaries[index]
		if not Membership.military_valid(military):continue
		var target: Rect2i=military["subcell_rect"]
		if target.end.x<=target.position.x or target.end.y<=target.position.y:continue
		if mini(right,target.end.x)>maxi(left,target.position.x) and mini(bottom,target.end.y)>maxi(top,target.position.y):
			result.append(index)
	return result

static func nearby_enemy_candidates(world: RefCounted,source_index: int,map_range: int,excluded_force: int) -> Dictionary:
	#461CA0: the same473060/4740C0 physical list as461D50, but without
	#the latter's route metric. Original removals traverse tail to head.
	var candidates:=spatial_candidates(world,source_index,Calc.mul_low32(map_range,5))
	candidates.erase(source_index)
	for at in range(candidates.size()-1,-1,-1):
		var index:=candidates[at]
		var unit: Dictionary=world.militaries[index]
		if (int(unit["flags_raw"])&8)==0 or canonical_force(world,unit)==excluded_force:
			candidates.remove_at(at)
			continue
		var enemy:=enemy_predicate(world,source_index,index)
		if int(enemy["error"])!=OK:return enemy
		if not bool(enemy["value"]):candidates.remove_at(at)
	return {"error":OK,"military_sequence":candidates,"native_count":candidates.size()}

static func retarget_candidates(world: RefCounted,source_index: int,map_range: int,route_limit: int,excluded_force: int,path_service: RefCounted=null) -> Dictionary:
	#461D50 removes the source, then visits tail-to-head. Deleting candidates
	#preserves the original enumeration order. Native range multiplication is
	#signed low32. No arbitrary distance substitutes for461490/44A680.
	var candidates:=spatial_candidates(world,source_index,Calc.mul_low32(map_range,5))
	candidates.erase(source_index)
	for at in range(candidates.size()-1,-1,-1):
		var index:=candidates[at]
		var target: Dictionary=world.militaries[index]
		if (int(target["flags_raw"])&8)==0 or canonical_force(world,target)==excluded_force:
			candidates.remove_at(at)
			continue
		var enemy:=enemy_predicate(world,source_index,index)
		if int(enemy["error"])!=OK:return enemy
		if not bool(enemy["value"]):
			candidates.remove_at(at)
			continue
		var metric:=military_route_metric(world,source_index,index,2147483647,path_service)
		if int(metric["error"])!=OK:return metric
		if route_limit<int(metric["value"]):candidates.remove_at(at)
	return {"error":OK,"candidates":candidates,"native_count":candidates.size()}

static func military_route_metric(world: RefCounted,source_index: int,target_index: int,fallback: int,path_service: RefCounted=null) -> Dictionary:
	#461490 checks target, source.vAC effective definition and the source's
	#raw+70 ship definition before calling44A680. NULL is the original caller
	#fallback, not a route failure or guessed large distance.
	var source: Dictionary=world.militaries[source_index]
	var effective:=Military.effective_definition(world,source)
	if int(effective["error"])!=OK:return effective
	var ship_ref:=int(source["reference_70"])
	var ordinal:=ship_ref-0x130000
	if target_index<0 or target_index>=1100 or not Membership.military_valid(world.militaries[target_index]) or not bool(effective["valid"]) or ship_ref==-1 or ordinal<0 or ordinal>=world.formations.size():
		return {"error":OK,"value":fallback,"used_original_fallback":true}
	var ship: Dictionary=world.formations[ordinal]
	if (int(ship["identity_index"])&65535)==65535:return {"error":OK,"value":fallback,"used_original_fallback":true}
	if path_service==null:return {"error":ERR_UNAVAILABLE,"required_original_va":0x44a680,"field":"Original live route/endpoint metric required"}
	var definition: Dictionary=world.formations[int(effective["identity_index"])]
	return path_service.route_metric(source_index,{"kind":"military","reference":target_index},int(definition["native_field_5c"]),int(ship["native_field_5c"]))

static func canonical_force(world: RefCounted,military: Dictionary) -> int:
	#v30=45E0B0 checks its raw owner by43ECB0 before one43E4C0 parent hop.
	var owner:=int(military["owner_force_index"])
	return int(world.forces[owner]["parent_force_index"]) if force_valid(world,owner) else -1

static func force_valid(world: RefCounted,index: int) -> bool:
	return index>=0 and index<50 and int(world.forces[index]["identity_type_code"])==1 and (int(world.forces[index]["identity_index"])&65535)!=65535 and int(world.forces[index]["leader_person_index"])>=0

static func enemy_predicate(world: RefCounted,source_index: int,target_index: int) -> Dictionary:
	#45E180→45E100→445460: target canonical Force receives the source
	#military's canonical Force as4453E0 argument. Preserve directed relations.
	if not Membership.military_valid(world.militaries[target_index]):return {"error":OK,"value":false}
	var target:=canonical_force(world,world.militaries[target_index])
	if not force_valid(world,target):return {"error":OK,"value":false}
	var source:=canonical_force(world,world.militaries[source_index])
	if not force_valid(world,source):return {"error":OK,"value":false}
	#441810 compares rulers via one parent hop, not raw Force identities.
	var a:=int(world.forces[target]["parent_force_index"])
	var b:=int(world.forces[source]["parent_force_index"])
	if not force_valid(world,a) or not force_valid(world,b):return {"error":ERR_UNAVAILABLE,"required_original_va":0x441810,"field":"Canonical force parent validity"}
	if int(world.forces[a]["leader_person_index"])==int(world.forces[b]["leader_person_index"]):return {"error":OK,"value":false}
	if (int(world.forces[a]["flags_raw"])&0x30)!=0 and (int(world.forces[b]["flags_raw"])&0x30)!=0:return {"error":OK,"value":false}
	#The live+C8 model retains source raw pointer spelling. Its nonNULL
	#diplomacy graph has no fabricated empty substitute.
	if int(world.forces[a]["native_field_c8"])!=0 or int(world.forces[source]["native_field_c8"])!=0:
		return {"error":ERR_UNAVAILABLE,"required_original_va":0x441ea0,"field":"Original live Force+C8 relationship required"}
	return {"error":OK,"value":int(world.forces[a]["relations"][b])<40}

static func region_parent_city_ref(world: RefCounted,index: int) -> int:
	var military: Dictionary=world.militaries[index]
	if (int(military["flags_raw"])&1)==0:
		var square:=int(military["current_square_index"])
		if square<0 or square>=int(world.grid.record_count):return -1
		var building:=WorldGrid._source_building(world,square)
		if building.is_empty():return -1
		return int(building["parent_city_object_ref"])
	var reference:=int(military["reference_64"])
	if not world.source_object_valid(reference):return -1
	return int(world.source_objects[reference]["parent_city_object_ref"])

static func ai_building_order_predicate_original(flags_raw: int,effective_subject_ref: int,effective_target_ref: int,effective_type: int,context_building_ref: int,selected_building_valid: bool) -> bool:
	#4B07B1–4B0833: flags, effective target/subject fallback, old type38,
	#selected tag4/5 validity, then exact original-object equality.
	var flags: int=Calc.u32(flags_raw)
	if (flags&8)==0 or (flags&2)!=0:return false
	var selected: int=Calc.i32(effective_target_ref)
	if selected==-1:selected=Calc.i32(effective_subject_ref)
	if Calc.i32(effective_type)!=38:return false
	if (Calc.u32(selected)>>16) not in [4,5]:return false
	return selected_building_valid and selected==Calc.i32(context_building_ref)

static func ai_training_building_predicate_original(native_field_3e: int,morale: int,soldiers: int,main_person_count: int) -> bool:
	if (Calc.u16(native_field_3e)&2)!=0:return false
	return Calc.i32(morale)<100 and Calc.i32(soldiers)>0 and Calc.i32(main_person_count)>0

static func ai_training_person_selection_original(people: Array[Dictionary],calc: RefCounted) -> Array[int]:
	var proposals: Array[int]=[]
	var count: int=people.size()
	if count==0:return proposals
	var sequence: Array[int]=[]
	var keys: Array[int]=[]
	for index: int in range(count):
		sequence.append(index)
		if count>1:
			var person: Dictionary=people[index]
			var total: int=Calc.i32(int(person["field68"])+int(person["field60"]))
			total=Calc.i32(total+int(person["field58"]))
			total=Calc.i32(total+int(person["field50"]))
			var quotient: int=total/46
			var penalty: int=Calc.min_i32(quotient,10)
			keys.append(Calc.i32(int(person["field50"])-penalty))
	for at: int in range(1,count):
		var current: int=at
		while current>0 and keys[sequence[current-1]]<keys[sequence[current]]:
			var previous: int=sequence[current-1]
			sequence[current-1]=sequence[current]
			sequence[current]=previous
			current-=1
	var attempt_limit: int=maxi(1,count/2)
	for at: int in range(attempt_limit):
		var person: Dictionary=people[sequence[at]]
		if int(calc.kakuritsu(Calc.i32(int(person["field50"])),11,1))!=0:
			proposals.append(Calc.i32(int(person["reference"])))
			if proposals.size()==5:break
	return proposals
