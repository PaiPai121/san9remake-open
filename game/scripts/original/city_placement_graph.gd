class_name San9CityPlacementGraph
extends RefCounted
## Original4768F0/476BE0 graph construction used by43AF60/452690.
## Directed ordered edges come from476AF0, never inferred city proximity.
const Lifecycle=preload("res://scripts/original/unit_lifecycle.gd")
var building_rows: Array=[]
var city_rows: Array=[]
var last_error: Dictionary={}

func build(world: RefCounted) -> Error:
	last_error={}
	var building: Array=[]
	var cities: Array=[]
	for index in 250:building.append([])
	for index in 50:cities.append([])
	var count:=int(world.grid.record_count)
	var width:=int(world.map_dimensions.x)
	var regions:=PackedInt32Array()
	var admitted:=PackedByteArray()
	regions.resize(count)
	admitted.resize(count)
	for index in count:
		var region:=int(world.grid.record(index)["region_building_index"])
		regions[index]=region #476A40 reads nativeSquare+28, not actual occupancy.
		if (int(world.square_flags[index])&0x1fe)==0x1fe:continue
		#45CC40 is a BOOL(category==4), not the category getter45C820.
		if world.grid.terrain_group(index)!=4:
			admitted[index]=1
			continue
		if region<0 or region>=250:return _missing(0x476a80,"Nonplain square requires its original region building",index)
		var object: Dictionary=_building(world,region)
		if object.get("type_index")==null:return _missing(0x4353d0,"Original building definition class required",region)
		var kind:=int(object["type_index"])
		var category: int=Lifecycle.FACILITY_CLASSES[kind] if kind>=0 and kind<17 else 11
		if category==1:admitted[index]=1
	#477510 scans all40000 source squares, then their exact E/S/W/N order.
	#477360 deduplicates, rejects self and out-of-range region IDs, and writes
	#the first empty column. It does not make a directed edge symmetric.
	for index in count:
		if admitted[index]==0:continue
		var x:=index%width
		var flags:=int(world.square_flags[index])
		if x+1<width and (flags&(2<<2))==0 and admitted[index+1]!=0:_edge(building,regions[index],regions[index+1])
		if index+width<count and (flags&(2<<4))==0 and admitted[index+width]!=0:_edge(building,regions[index],regions[index+width])
		if x-1>=0 and (flags&(2<<6))==0 and admitted[index-1]!=0:_edge(building,regions[index],regions[index-1])
		if index-width>=0 and (flags&2)==0 and admitted[index-width]!=0:_edge(building,regions[index],regions[index-width])
	#476BE0 scans all250 source buildings.476D90 maps each valid building to
	#its parent City ID;476CE0 queries the actual building graph row.
	for index in 250:
		var object: Dictionary=_building(world,index)
		if not world.source_object_valid(int(object["object_ref"])):continue
		var source:=_parent_ordinal(world,object)
		if source== -2:return _missing(0x476d90,"Valid building parent City pointer unresolved",index)
		for other: int in building[index]:
			var target_object: Dictionary=_building(world,other)
			# 476CE0→4775D0→46F120 在 AddTail 前检验邻接设施 v10，无效邻接项不传给 476D90。
			if not world.source_object_valid(int(target_object["object_ref"])):continue
			var target:=_parent_ordinal(world,target_object)
			if target== -2:return _missing(0x476d90,"Neighbor parent City pointer unresolved",other)
			_edge(cities,source,target)
	building_rows=building
	city_rows=cities
	return OK

func city_candidates(world: RefCounted,source_ref: int) -> Dictionary:
	if city_rows.size()!=50:return {"error":ERR_UNCONFIGURED}
	if not world.source_objects.has(source_ref) or int(world.source_objects[source_ref]["identity_type_code"])!=5:return {"error":ERR_UNAVAILABLE,"required_original_va":0x43af60}
	var ordinal:=int(world.source_objects[source_ref]["identity_index"])
	if ordinal<0 or ordinal>=50:return {"error":OK,"city_refs":[]}
	var services:=Lifecycle.new()
	services.forces=world.forces
	var result: Array[int]=[]
	for index: int in city_rows[ordinal]:
		var city: Dictionary=world.cities[index]
		var reference:=int(city["object_ref"])
		if not world.source_object_valid(reference):continue
		#46D960: city.v30, valid, then Force.v48=446920. That generic
		#object wrapper calls Force.v30 again before43FA20(self/parent flags4).
		var canonical: int=services._canonical_force_index(world.source_raw_force(reference))
		var excluded:=false
		if services._force_valid(canonical):
			var parent:=int(world.forces[canonical]["parent_force_index"])
			if services._force_valid(parent):
				var property_force:=int(world.forces[parent]["parent_force_index"])
				excluded=(int(world.forces[property_force]["flags_raw"])&4)!=0
		if not excluded:result.append(reference)
	return {"error":OK,"city_refs":result}

static func comparison_matrix_bytes(rows: Array) -> PackedByteArray:
	#477250/477410 compressed source matrix ABI, used only by verification.
	var width:=0
	for row: Array in rows:width=maxi(width,row.size())
	var output:=PackedByteArray()
	output.resize(8+rows.size()*width*4)
	output.fill(255)
	output.encode_u32(0,rows.size())
	output.encode_u32(4,width)
	for index in rows.size():
		for column in rows[index].size():output.encode_u32(8+(index*width+column)*4,int(rows[index][column]))
	return output

static func _edge(rows: Array,source: int,target: int) -> void:
	if source<0 or target<0 or source>=rows.size() or target>=rows.size() or source==target:return
	if not rows[source].has(target):rows[source].append(target)

static func _building(world: RefCounted,index: int) -> Dictionary:return world.cities[index] if index<50 else world.facilities[index-50]

static func _parent_ordinal(world: RefCounted,object: Dictionary) -> int:
	var parent:=int(object["parent_city_object_ref"])
	if parent==-1 or not world.source_objects.has(parent):return -2
	var ordinal:=int(world.source_objects[parent]["identity_index"])
	return -1 if ordinal==65535 else ordinal

func _missing(address: int,field: String,index: int) -> Error:
	last_error={"error":ERR_UNAVAILABLE,"required_original_va":address,"field":field,"index":index}
	return ERR_UNAVAILABLE
