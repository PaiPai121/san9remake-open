class_name San9WorldGridInitialization
extends RefCounted
## Source bootstrap436B70/459830/454EF0->438890. Live engine objects and
## original flags, ordered flood/ring lists; no rectangular city-area substitute.
const Calc=preload("res://scripts/original/san_calc.gd")
const PathData=preload("res://scripts/original/path_data.gd")
const Geometry=preload("res://scripts/original/unit_geometry.gd")
const CLASSES: Array[int]=[0,1,2,2,2,2,3,4,5,6,7,7,8,8,9,9,10]

static func _valid(world: RefCounted, object: Dictionary) -> bool:
	var military: Dictionary=world.militaries[int(object["military_index"])]
	return (int(military["identity_index"])&0xffff)!=0xffff and int(military["identity_type_code"])==3 and int(military["military_status_code"])!=0

static func _empty(object: Dictionary) -> bool:
	return int(object["type_index"])<0 and int(object["durability_raw"])==0

static func _source_building(world: RefCounted, index: int) -> Dictionary:
	#45C8A0 admits251 values, but454DF0 only resolves0..249.
	var region:=int(world.grid.record(index)["region_building_index"])
	if region<0 or region>=250:return {}
	return world.cities[region] if region<50 else world.facilities[region-50]

static func _actual_building(world: RefCounted,index: int) -> Dictionary:
	#45D070 checks the real source association, validity, empty predicate and
	#449D80 footprint; a region by itself is not a building occupancy mask.
	var object:=_source_building(world,index)
	if object.is_empty() or not _valid(world,object) or _empty(object):return {}
	var rectangle:=PathData.subcell_rect_to_grid(object["subcell_rect"])
	return object if rectangle.has_point(world.grid.cell_coordinates(index)) else {}

static func _flatten(world: RefCounted,point: Vector2i) -> int:
	#4532A0/453280 flatten before their range check; do not repair axis aliases.
	var index:=Calc.i32(point.y*int(world.map_dimensions.x)+point.x)
	return index if index>=0 and index<40000 else -1

static func _set_flag(world: RefCounted,index: int,mask: int) -> void:
	world.square_flags[index]=Calc.i32(int(world.square_flags[index])|mask)

func prepare_city_area(world: RefCounted,city: Dictionary) -> Error:
	#436B70 clears+19C, constructs4782E0(owner,0,8), flood477F70 then477B70
	#collects eligible nodes in local-array order. Call per-city after its type
	#set/footprint, preserving454F40's real interleaving across50 cities.
	city["area_squares"]=PackedInt32Array()
	var footprint:=PathData.subcell_rect_to_grid(city["subcell_rect"]) if not _empty(city) else Rect2i()
	var area:=footprint.grow(8).intersection(Rect2i(Vector2i.ZERO,world.map_dimensions))
	var count:=area.size.x*area.size.y
	var costs:=PackedByteArray()
	var totals:=PackedInt32Array()
	costs.resize(count)
	totals.resize(count)
	totals.fill(60001)
	for local_index in count:
		var point:=area.position+Vector2i(local_index%area.size.x,local_index/area.size.x)
		var index:=_flatten(world,point)
		var object:=_actual_building(world,index)
		var blocked: bool=(int(world.square_flags[index])&0x1fe)==0x1fe or (not object.is_empty() and (int(object["durability_raw"])&0x8000)==0)
		costs[local_index]=255 if blocked else 1
		if blocked:totals[local_index]=60002
	#478B10->44AB30 marks all real endpoint footprint cells cost0, including
	#source cells which478310 had blocked. The center alone starts total0.
	for y in range(footprint.position.y,footprint.end.y):
		for x in range(footprint.position.x,footprint.end.x):
			var point:=Vector2i(x,y)
			if area.has_point(point):costs[(y-area.position.y)*area.size.x+x-area.position.x]=0
	var center:=Geometry.subcell_center(city["subcell_rect"])
	center=Vector2i(center.x/5,center.y/5)
	assert(area.has_point(center))
	var start: int=(center.y-area.position.y)*area.size.x+center.x-area.position.x
	totals[start]=0
	var frontier: Array[int]=[start]
	while not frontier.is_empty():
		var current: int=frontier.pop_front()
		var x:=current%area.size.x
		var neighbors: Array[int]=[]
		if x+1<area.size.x:neighbors.append(current+1)
		if current+area.size.x<count:neighbors.append(current+area.size.x)
		if x>0:neighbors.append(current-1)
		if current-area.size.x>=0:neighbors.append(current-area.size.x)
		for candidate in neighbors:
			if costs[candidate]==255:continue
			var total:=totals[current]+int(costs[candidate])
			if total<totals[candidate]:
				totals[candidate]=total&0xffff
				_insert_frontier(frontier,totals,candidate)
	var ordered:=PackedInt32Array()
	for local_index in count:
		if totals[local_index]>8:continue
		var point:=area.position+Vector2i(local_index%area.size.x,local_index/area.size.x)
		var index:=_flatten(world,point)
		ordered.append(index)
		_set_flag(world,index,0x8000)
	city["area_squares"]=ordered
	return OK

static func _insert_frontier(frontier: Array[int],totals: PackedInt32Array,index: int) -> void:
	#Original477D50's mutable-node insertion and tie direction.
	if frontier.is_empty() or totals[index]>=totals[frontier[-1]]:
		frontier.append(index)
		return
	var total:=int(totals[index])
	if total-totals[frontier[0]]<=totals[frontier[-1]]-total:
		for i in frontier.size():
			if total<totals[frontier[i]]:
				frontier.insert(i,index)
				return
	else:
		for i in range(frontier.size()-1,-1,-1):
			if total>=totals[frontier[i]]:
				frontier.insert(i+1,index)
				return

func prepare_square_buildings(world: RefCounted) -> Error:
	#459830 tests only resolved pointer, appends to+17C and increments+40;
	#it does not run the virtual valid predicate or clear either field.
	for index in 40000:
		var object:=_source_building(world,index)
		if object.is_empty():continue
		var flags:=int(world.square_flags[index])
		if (flags&0x4000)!=0:
			var ordered: PackedInt32Array=object.get("region_squares",PackedInt32Array())
			ordered.append(index)
			object["region_squares"]=ordered
		if (flags&0x400)==0:object["native_field_40"]=Calc.limadd_i32(int(object["native_field_40"]),1,40000)

	return OK

func prepare_building_coverage(world: RefCounted) -> Error:
	#454EF0 first clears only mask800 across all40000 actual flags dwords.
	for index in 40000:world.square_flags[index]=Calc.i32(int(world.square_flags[index])&~0x800)
	for ordinal in 250:
		var object: Dictionary=world.cities[ordinal] if ordinal<50 else world.facilities[ordinal-50]
		if _valid(world,object):_prepare_coverage(world,object)
	return OK

static func _force_valid(world: RefCounted,index: int) -> bool:
	if index<0 or index>=50:return false
	var force: Dictionary=world.forces[index]
	return int(force["identity_type_code"])==1 and (int(force["identity_index"])&65535)!=65535 and int(force["leader_person_index"])>=0

static func _leader_pointer(world: RefCounted,index: int) -> int:
	#43FDE0's43E510 branch: self-parent reads self, otherwise one parent.
	return int(world.forces[int(world.forces[index]["parent_force_index"])]["leader_person_index"])

static func military_in_controlled_city_area(world: RefCounted,military: Dictionary) -> Dictionary:
	#464170->43DCA0/46D7E0->435740, then45C8E0->4359F0(+19C).
	#The displayed command is45EED0's effective type, not always stored+58.
	var command_type: int=military["order"].current_type(int(military["military_status_code"]))
	if command_type<38 or command_type>52:return {"error":OK,"value":false}
	var raw_owner:=int(military["owner_force_index"])
	if not _force_valid(world,raw_owner):return {"error":OK,"value":false}
	var canonical:=int(world.forces[raw_owner]["parent_force_index"])
	if not _force_valid(world,canonical):return {"error":OK,"value":false}
	var square:=int(military["current_square_index"])
	if square<0 or (int(world.square_flags[square])&0x8000)==0:return {"error":OK,"value":false}
	#43DCA0 calls this Force's v30 before the50-city predicate.435740 compares
	#canonical leader POINTERS, never a guessed single owner-number equality.
	var query_force:=int(world.forces[canonical]["parent_force_index"])
	if not _force_valid(world,query_force):return {"error":OK,"value":false}
	var leader:=_leader_pointer(world,query_force)
	for city: Dictionary in world.cities:
		var reference:=int(city["object_ref"])
		if not world.source_object_valid(reference):continue
		var city_raw_owner: int=world.source_raw_force(reference)
		var city_leader: int=-1
		if _force_valid(world,city_raw_owner):
			var city_canonical:=int(world.forces[city_raw_owner]["parent_force_index"])
			if _force_valid(world,city_canonical):city_leader=_leader_pointer(world,city_canonical)
		if city_leader!=leader:continue
		if not city.has("area_squares"):return {"error":ERR_UNAVAILABLE,"required_native_field":"city+19C area_squares","source_ref":reference}
		if city["area_squares"].has(square):return {"error":OK,"value":true}
	return {"error":OK,"value":false}

static func _can_cover(object: Dictionary) -> bool:
	#436B30: actual CF bit39 or class6; no assumption about building labels.
	if _empty(object) or (int(object["durability_raw"])&0x8000)!=0:return false
	var flags: PackedByteArray=object["native_six_bytes"]
	var kind:=int(object["type_index"])
	return (int(flags[4])&0x80)!=0 or (kind>=0 and CLASSES[kind]==6)

static func _perimeter(world: RefCounted,rectangle: Rect2i) -> Array[int]:
	#455840 top/bottom interleaved by X, then left/right by Y. Only its
	#vertical edges perform46EB60 Find dedup; horizontal appends are literal.
	var result: Array[int]=[]
	for x in range(rectangle.position.x,rectangle.end.x):
		var index:=_flatten(world,Vector2i(x,rectangle.position.y))
		if index>=0:result.append(index)
		if rectangle.position.y<rectangle.end.y-1:
			index=_flatten(world,Vector2i(x,rectangle.end.y-1))
			if index>=0:result.append(index)
	for y in range(rectangle.position.y+1,rectangle.end.y):
		var index:=_flatten(world,Vector2i(rectangle.position.x,y))
		if index>=0 and not result.has(index):result.append(index)
		if rectangle.position.x<rectangle.end.x-1:
			index=_flatten(world,Vector2i(rectangle.end.x-1,y))
			if index>=0 and not result.has(index):result.append(index)
	return result

static func _coverage_candidate(world: RefCounted,candidate: int,frontier: int) -> bool:
	#45CC50 height,45CD70 eight-neighbor geometry,45D0E0 target filter.
	if int(world.grid.record(candidate)["level"])>int(world.grid.record(frontier)["level"]):return false
	var delta: Vector2i=world.grid.cell_coordinates(candidate)-world.grid.cell_coordinates(frontier)
	if absi(delta.x)>=2 or absi(delta.y)>=2 or delta==Vector2i.ZERO:return false
	if world.grid.terrain_group(candidate)==4 or (int(world.square_flags[candidate])&0x1fe)==0x1fe:return false
	return _actual_building(world,candidate).is_empty()

func _prepare_coverage(world: RefCounted,object: Dictionary) -> void:
	#438890 four source CLists: inner perimeter, candidates, accepted frontier,
	#rejected candidates. Acceptance removes a candidate before the next inner
	#point; keep this precise order rather than filling a radius or rectangle.
	var output:=PackedInt32Array()
	object["coverage_squares"]=output
	if not _can_cover(object):return
	var rectangle:=PathData.subcell_rect_to_grid(object["subcell_rect"])
	var inner:=_perimeter(world,rectangle)
	if inner.is_empty():return
	rectangle=rectangle.grow(1)
	var candidates:=_perimeter(world,rectangle)
	if candidates.is_empty():return
	var accepted: Array[int]=[]
	for round_index in 5:
		if round_index>0:
			if accepted.is_empty():break
			inner=accepted.duplicate()
			accepted.clear()
			rectangle=rectangle.grow(1)
			candidates=_perimeter(world,rectangle)
			if candidates.is_empty():break
		for frontier in inner:
			if candidates.is_empty():break
			if round_index>0 and world.grid.terrain_group(frontier)==3:continue
			var rejected: Array[int]=[]
			for candidate in candidates:
				if _coverage_candidate(world,candidate,frontier):
					_set_flag(world,candidate,0x800)
					accepted.append(candidate)
					output.append(candidate)
				else:rejected.append(candidate)
			candidates=rejected
	object["coverage_squares"]=output
