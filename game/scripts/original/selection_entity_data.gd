class_name San9SelectionEntityData
extends RefCounted
## Original Entity+24 byte strings for the three new-game caller pages.
## Actual initialized WorldData and native globals are inputs; source EXE is
## evidence only. Unported column branches remain unresolved, never invented.
const Calc=preload("res://scripts/original/san_calc.gd")
const Membership=preload("res://scripts/original/person_membership.gd")
const Estimates=preload("res://scripts/original/force_estimates.gd")
const Proficiency=preload("res://scripts/original/person_proficiency.gd")
const MilitaryQuery=preload("res://scripts/original/military_query.gd")
var _strings: Dictionary={}
var _metadata: Dictionary={}
var _texts
var _hud_value_formats: Dictionary={}
var _person_status_names: Array=[]
var _person_column_literals: Dictionary={}
var _person_page3_rules: Dictionary={}


func load_original(texts_source) -> Error:
	var parsed: Variant=JSON.parse_string(FileAccess.get_file_as_string("res://assets/original/art/scenario-ui-rules.json"))
	if not parsed is Dictionary:return ERR_FILE_UNRECOGNIZED
	_strings=parsed["selection_dialogs"]["entity_strings"]
	_metadata=parsed["selection_dialogs"]["entity_metadata"]
	_texts=texts_source
	var hud: Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://assets/original/art/mainmap-hud-force-controls.json"))
	_hud_value_formats=hud["value_formats"]
	var status_source: Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://assets/original/entities/person-status-strings.json"))
	_person_status_names=status_source["values"]
	var person_columns: Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://assets/original/art/person-columns-rules.json"))
	_person_column_literals=person_columns["literals"]
	_person_page3_rules=JSON.parse_string(FileAccess.get_file_as_string("res://assets/original/art/person-page3-rules.json"))
	return OK


func value_bytes(world,kind: String,reference: int,column: int,context: Dictionary) -> Dictionary:
	#Original1232484 mode and clock date are not guessed from the selected
	#entity. Caller owns the actual source controller state. Fields remain
	#live after startup; a modern presentation-phase label is not a data gate.
	assert(context.has("mode_global") and context.has("age_date_raw"))
	match kind:
		"force":return _force_bytes(world,reference&65535,column,context)
		"city":return _city_bytes(world,reference,column,context)
		"building":return prepare_building_value(world,reference,column)
		"person":return _person_bytes(world,reference,column,context)
	return _unknown(kind,column)


func row_values(world,kind: String,reference: int,columns: PackedByteArray,context: Dictionary) -> Dictionary:
	var values: Array[PackedByteArray]=[]
	for column in columns:
		var value:=value_bytes(world,kind,reference,column,context)
		if not value["resolved"]:return value
		values.append(value["raw"])
	return {"resolved":true,"values":values}


func _force_bytes(world,index: int,column: int,context: Dictionary) -> Dictionary:
	#4454E0: raw full ruler name;72 is a Tactic name, not advisor name.
	if column in [149,153]:return prepare_force_value(world,index,column)
	if column in [160,168]:
		#4454E0 A0/A8 are direct own balances with signed%d formatting.
		#Warning uses43D9B0/43EFA0 remaining-period cost, not net income
		#or a canonical-Force aggregate. Only numeric−3 is concealed here.
		var result:=force_number(world,index,column,context)
		if int(result["value"])==-3:return _number_bytes("force",column,result)
		var food: bool=column==168
		var period:=Estimates.remaining_period(world,food)
		var cost: Dictionary=Estimates.food_cost(world,index,period) if food else {"resolved":true,"value":Estimates.funds_cost(world,index,period)}
		if not bool(cost["resolved"]):return cost
		var raw:=PackedByteArray()
		if int(result["value"])<int(cost["value"]):raw.append_array(str(_hud_value_formats["warning_prefix"]["raw_hex"]).hex_decode().slice(0,-1))
		raw.append_array(str(int(result["value"])).to_ascii_buffer())
		if int(result["value"])<int(cost["value"]):raw.append_array(str(_hud_value_formats["warning_suffix"]["raw_hex"]).hex_decode())
		else:raw.append(0)
		return _bytes(raw)
	if column==6:
		#4454E0→4429E0→440E10 selects one parent, then43ED90→
		#568330 returns only the original Country name (no ruler fallback).
		var parent: int=world.forces[index]["parent_force_index"]
		var code: int=world.forces[parent]["country_title_index"]
		return _bytes(_terminated(world.countries[code]["name_bytes"]) if code>=0 and code<20 else _source("empty"))
	if column==10:
		#43FEE0→43E5D0→43E580 follows parents until self, then reads
		#actual+C0 advisor independently of the ruler and tactical name.
		var root:=index
		while int(world.forces[root]["parent_force_index"])!=root:root=int(world.forces[root]["parent_force_index"])
		var advisor: int=world.forces[root]["advisor_person_ref"]
		return _bytes(_person_name(world.persons[advisor]) if advisor>=0 and Membership.person_valid(world.persons[advisor]) else _source("empty"))
	if column in [13,14]:
		#443340 selects one parent;441280→43F9C0 looks up its own
		#rank_code in the original nine-title array453780. Identity8 is
		#deliberately blank. These are titles(kans), not77 officer ranks.
		var parent: int=world.forces[index]["parent_force_index"]
		var code: int=world.forces[parent]["rank_code"]
		var value:=code if column==13 else 9-code
		if code<0 or code>=9:value=-1
		if code<0 or code>=9 or code==8:
			var empty:=_bytes(_source("empty"));empty["value"]=value;return empty
		var source: Dictionary=_texts.literal_message(int(world.definitions.titles[code]["name_message_id"]))
		var result:=_bytes(source["display_bytes"]) if source["resolved"] else source
		result["value"]=value #444880 case0D=43F940; case0E=9−identity.
		return result
	if column in [2,154]:
		var ruler:=_ruler(world,index)
		return _bytes(_person_name(world.persons[0x20000+ruler]) if ruler>=0 and Membership.person_valid(world.persons[0x20000+ruler]) else _source("empty"))
	if column in [4,155]:
		#4454E0 cases4/9B→43FEC0→43E550 reads this+BC directly.
		#It is the OWN leader's44BC50 fullName, not reading or parent name.
		var leader: int=world.forces[index]["leader_person_index"]
		return _bytes(_person_name(world.persons[0x20000+leader]) if leader>=0 and Membership.person_valid(world.persons[0x20000+leader]) else _source("empty"))
	if column==72:
		var force: Dictionary=world.forces[int(world.forces[index]["parent_force_index"])]
		var bits: PackedByteArray=force["tactic_flags_raw"] #43DBA0 CFlag+6C→4476B0 container+4: actual+70.
		for tactic: Dictionary in world.definitions.tactics:
			var ordinal: int=tactic["identity_index"]
			if int(tactic["identity_type_code"])==10 and ordinal!=65535 and _flag(bits,ordinal):return _bytes(_terminated(tactic["name_bytes"]))
		return _bytes(_source("empty"))
	if column==76:
		var target: int=world.forces[index]["parent_force_index"]
		var state:=_force_state(world.forces[target])
		return _bytes(String(_strings["force_state_names"][state]["bytes_hex"]).hex_decode() if state!=0 else _source("empty"))
	if column==130:
		var current: int=world.current_force_index()
		#4454E0 case82 has its own unavailable/self raw token; numeric
		#−2 must not be passed through the generic numeric formatter.
		if current==index or current<0:return _bytes(_source("special_area"))
		var bucket:=_force_relation_bucket(world,index,current)
		return _bytes(String(_strings["force_relation_names"][bucket]["bytes_hex"]).hex_decode() if bucket<5 else _source("empty"))
	if column in [131,132,134]:
		#46AB30 initializes an empty CForceData list; the actual46AAD0
		#therefore returnsNULL. Read the real live queue head so this branch
		#does not remain permanentlyNULL when original turn order changes.
		if world.current_force_index()!=-1:return _unknown("force",column,"Live46AAD0 Force list and nonNULL relation branch")
		if column in [131,132]:
			var metadata: PackedByteArray=String(_metadata["force"]["bytes_hex"]).hex_decode()
			var output:=PackedByteArray()
			for unused in int(metadata[column*12+8]/2):_append_cstring(output,_source("concealed_wide"))
			output.append(0)
			return _bytes(output) #4465A0 exact bytecount/2, not446570.
	var result:=force_number(world,index,column,context)
	if column in [179,180] and result["resolved"]:
		#4454E0 B3/B4: a single source-wide concealed marker, true uses
		#568020(0), false leaves the source CString empty, not numeric0.
		if result["value"]==-3:return _bytes(_source("concealed_wide"))
		return _bytes(String(_strings["boolean_names"][0]["bytes_hex"]).hex_decode() if result["value"]>0 else _source("empty"))
	if column in [16,18] and result["resolved"] and not _force_hidden(world,int(world.forces[index]["parent_force_index"])):
		#4454E0 cases10/12 use direct signed%d after the visibility check.
		#A real negative net income must not enter the generic empty/star rule.
		return _bytes(_terminated(str(int(result["value"])).to_ascii_buffer()))
	var formatted:=_number_bytes("force",column,result) if result["resolved"] else result
	if column==0 and result["resolved"]:formatted["value"]=int(result["value"]) #444880/4454E0 case0 share own identity.
	return formatted


func force_number(world,index: int,column: int,context: Dictionary={}) -> Dictionary:
	#444880 switch; only source branches needed by original66C070 page0.
	var force: Dictionary=world.forces[index]
	var target: int=force["parent_force_index"]
	if column==0:return _number(-1 if int(force["identity_index"])==65535 else int(force["identity_index"])) #444880 case0→4467E0, own identity.
	if column in [160,168]:
		#444880 A0→own+14, A8→own+18 after the original v+48
		#one-parent visibility getter. These are not15/17 sums.
		return _number(-3 if _force_hidden(world,target) else Calc.i32(int(force["food" if column==168 else "funds"])))
	if column in [154,155]:return _number(-1) #444880 aliases for43D820 source text ordering.
	if column==153:
		var identity: int=force["identity_index"]
		return _number(50-(-1 if identity==65535 else identity)) #444880 case99→4467E0 own identity,FFFF→−1.
	if column==130:
		var current: int=world.current_force_index()
		if current==index:return _number(-2)
		if current<0:return _number(-1)
		return _number(_force_relation_bucket(world,index,current))
	if column in [131,132,134]:
		if world.current_force_index()!=-1:return _unknown("force",column,"Live46AAD0 Force list and nonNULL relation branch")
		return _number(-3) #444880 NULL current Force/ruler branch.
	if column==76:return _number(_force_state(world.forces[target])) #441390→43E510→43FB00.
	if column in [6,149]:
		#444880 cases3/6/95→43ED00 use exactly one parent hop, unlike
		#the recursive name helper440DE0 used by the corresponding text.
		var code: int=world.forces[target]["country_title_index"]
		if code==-1:return _number(-2)
		if code>=4 and code<=8:return _number(8-code)
		if code==9:return _number(5)
		return _number(19-code if code<10 else 25-code)
	if column==10:
		var root:=index
		while int(world.forces[root]["parent_force_index"])!=root:root=int(world.forces[root]["parent_force_index"])
		var advisor: int=world.forces[root]["advisor_person_ref"]
		return _number(int(world.persons[advisor]["identity_index"]) if advisor>=0 and Membership.person_valid(world.persons[advisor]) else -1)
	if column==135:
		#444880 case87:43FA70/43FAD0 each select one parent with
		#43E510 then test live+34 bits4/6. Only those flags expose the
		#signed live1232490 value, loaded by446B60 fromhead+26 into+18.
		if not int(world.forces[target]["flags_raw"])&0x50:return _number(-2)
		return _number(Calc.i32(int(world.head_field_18_raw)*10))
	if column==12:return _number(-3 if _force_hidden(world,target) else int(world.forces[target]["native_field_20"])) #v+48 then43F7F0.
	if column in [13,14]:
		#444880 case0E→441260→453780,43F940. The text suppresses
		#title8, but the numeric branch still returns9−8=1.
		var code: int=world.forces[target]["rank_code"]
		return _number((code if column==13 else 9-code) if code>=0 and code<9 else -1)
	if column==137:
		#43F3E0→43DCA0 City list,435740 canonical-ruler equality.
		var count:=0
		if _force_valid(world,target):
			for city: Dictionary in world.cities:
				if world.source_object_valid(int(city["object_ref"])) and _source_ruler(world,int(city["object_ref"]))==_ruler(world,target):count+=1
		return _number(count)
	if column==136:
		#43F370→43DC00 counts the original related-Force list selected
		#by canonical one-hop ruler identity, the same source list as24.
		var count:=0
		if _force_valid(world,target):
			for related in 50:
				if _force_valid(world,related) and _ruler(world,related)==_ruler(world,target):count+=1
		return _number(count)
	if column in [138,177]:
		#43F450→43DDE0 Person list,4716B0→44C0B0.
		var count:=0
		if _force_valid(world,index):
			for person: Dictionary in world.persons.values():
				if not Membership.person_valid(person):continue
				if column==138 and not int(person["status_code"]) in [0,1,2,3]:continue #43FC40→43DE70→471030→44BEF0 mask15.
				var owner: Variant=_person_raw_force(world,person)
				if owner==null:return _unknown("person",177,"Person+EC live original force")
				if _force_valid(world,int(owner)) and _ruler(world,int(owner))==_ruler(world,index):count+=1
		return _number(count)
	if column in [16,18]:
		if _force_hidden(world,target):return _number(-3)
		var total:=0
		#443120/443280 iterate valid50 Forces using441810 source ruler
		#identity, then each original per-Force income minus cost getter.
		for related in 50:
			if not _force_valid(world,related) or _ruler(world,related)!=_ruler(world,index):continue
			var net:=Estimates.net(world,related,column==18)
			if not net["resolved"]:return net
			total=Calc.i32(total+int(net["value"]))
		return _number(total)
	if column in [161,163,165,169,171,173,179,180]:
		if _force_hidden(world,target):return _number(-3)
		var total:=0
		var estimate_column:=161 if column==179 else (169 if column==180 else column)
		for related in 50:
			if not _force_valid(world,related) or _ruler(world,related)!=_ruler(world,index):continue
			var estimate:=Estimates.page_estimate(world,related,estimate_column)
			if not estimate["resolved"]:return estimate
			total=Calc.i32(total+int(estimate["value"]))
		if column in [179,180]:
			var current:=force_number(world,index,15 if column==179 else 17)
			return _number(int(int(current["value"])<total))
		return _number(total)
	if column in [15,17,23]:
		if column in [15,17] and _force_hidden(world,target):return _number(-3)
		var total:=0
		#443010/443170/440E80 enumerate50 forces via441810, matching
		#original one-hop ruler pointer; no invented hierarchy or name match.
		for related in 50:
			if not _force_valid(world,related) or _ruler(world,related)!=_ruler(world,index):continue
			var other: Dictionary=world.forces[related]
			if column==15:total=Calc.i32(total+int(other["funds"]))
			elif column==17:total=Calc.i32(total+int(other["food"]))
			else:
				for city_ref: int in other["members_city"]:
					var city: Dictionary=world.source_objects[city_ref]
					total=Calc.i32(total+Calc.i32(int(city["population_civilian"])+int(city["population_military"])))
		return _number(total)
	if column in [25,26]:
		#43F0D0→43DD40→474460: canonical Force pointer equality, then
		#Unit+80=45E400 soldiers.473CF0→453330/470420 explicitly
		#enumerates all1100 components, including City/Facility military.
		var total:=0
		for military: Dictionary in world.militaries:
			if Membership.military_valid(military) and _canonical(world,int(military["owner_force_index"]))==target:
				total=Calc.i32(total+int(military["soldiers" if column==25 else "secondary_count_raw"])) #43F230 adds CUnit+34.
		return _number(total)
	if column==24:
		#440F20→43DC00 targets original v+30 before46E180→441810
		#compares one-hop rulers.43F080 walks each related Force+7C;
		#Cityv+E0=43A360 reads only live+1C0, not total population.
		var total:=0
		if _force_valid(world,target):
			for related in 50:
				if not _force_valid(world,related) or _ruler(world,related)!=_ruler(world,target):continue
				for city_ref: int in world.forces[related]["members_city"]:
					total=Calc.i32(total+int(world.source_objects[city_ref]["population_military"]))
		return _number(total)
	return _unknown("force",column)


func _city_bytes(world,reference: int,column: int,context: Dictionary) -> Dictionary:
	#439B80 text switch; building identity and embedded Military are distinct.
	var city: Dictionary=world.source_objects[reference]
	var military: Dictionary=world.militaries[int(city["military_index"])]
	if column in [12,109,117,118]:return prepare_building_value(world,reference,column)
	if column==19:
		var area_index: int=city["area_index"]
		if area_index<0:return _bytes(_source("empty"))
		var identity: int=world.areas[area_index]["identity_index"]
		if identity==65535:return _bytes(_source("empty"))
		if identity==14:return _bytes(_source("special_area"))
		return _bytes(_terminated(world.areas[area_index]["name_bytes"]))
	if column==27:
		var parent: int=city["parent_city_object_ref"]
		return _bytes(_terminated(world.source_objects[parent]["name_bytes"]) if world.source_object_valid(parent) else _source("empty"))
	if column==24:
		var owner:=_canonical(world,world.source_raw_force(reference))
		return _force_bytes(world,owner,2,context) if _force_valid(world,owner) else _bytes(_source("empty"))
	if column==25:
		#437490→436380 uses raw owner's own+BC, not43FDE0 parent.
		var owner: int=world.source_raw_force(reference)
		var ruler: int=world.forces[owner]["leader_person_index"] if _force_valid(world,owner) else -1
		return _bytes(_person_name(world.persons[0x20000+ruler]) if ruler>=0 and Membership.person_valid(world.persons[0x20000+ruler]) else _source("empty"))
	if column==40:
		#435730→45E280→embedded v+BC=4627A0.
		var commander: int=Membership.commander(military,world.persons)
		return _bytes(_person_name(world.persons[commander]) if commander>=0 else _source("empty"))
	var value:=0
	match column:
		29:value=int(military["soldiers"])
		31:value=Calc.i32(int(city["population_civilian"])+int(city["population_military"]))
		34:
			#437590→436C20: Person44C080 source-object equality, then
			#471030→44BEF0 status mask0F. Not embedded list length.
			for person: Dictionary in world.persons.values():
				if not Membership.person_valid(person) or not int(person["status_code"]) in [0,1,2,3]:continue
				var location: int=person["location_military_index"]
				if location>=0 and Membership.military_valid(world.militaries[location]) and int(world.militaries[location]["reference_64"])==reference:value+=1
		36:value=military["members_status5"].size() #City+128 = embedded+C4 CPtrList count+C.
		50:value=int(city["native_field_1c4"]) #43A460 v+E8.
		51:value=int(city["native_field_1cc"]) #43A4E0 v+F0.
		52:value=int(city["native_field_1d4"]) #43A530 v+F4.
		53:value=int(city["native_field_1d0"]) #43A550 v+F8.
		54:value=int(city["native_field_1d8"]) #43A5A0 v+FC.
		55:value=Calc.get_bit_u16(int(city["durability_raw"]),0x7fff) #City v+50=435630→actualSanCalc5FF304.
		56:value=int(city["native_field_1c8"]) #43A4C0 v+12C; City type0 numeric branch.
		_:return _unknown("city",column)
	#437BC0 masks34/29 when435380 says empty, but real City type0 is
	#bound by454F40. Keep the actual empty branch for explicit source state.
	if column in [29,34] and int(city["type_index"])<0 and int(city["durability_raw"])==0:value=-1
	return _number_bytes("city",column,_number(value))


func building_name_bytes(world,reference: int) -> PackedByteArray:
	#435EF0/435F30 plain CString, before439B80's inline style wrappers.
	var building: Dictionary=world.source_objects[reference]
	var kind: int=building["type_index"]
	var category: int=world.scenario.FACILITY_CLASSES[kind] if kind>=0 and kind<17 else 11
	var result: PackedByteArray=building["name_bytes"].duplicate()
	if category!=0 and category!=2 and kind>=0 and kind<17:
		_append_cstring(result,String(_strings["building_class_names"][category]["bytes_hex"]).hex_decode())
	return _terminated(result)

func prepare_building_value(world,reference: int,column: int) -> Dictionary:
	#Pure Engine-owned preparation for MessageVM and original Building+24.
	#City605938 andFacility605128 both bind+24 to439B80. No UI is needed.
	if not column in [12,108,109,117,118]:return _unknown("building",column)
	assert(reference>>16 in [4,5])
	var building: Dictionary=world.source_objects[reference]
	var type_index: int=building["type_index"]
	var category: int=world.scenario.FACILITY_CLASSES[type_index] if type_index>=0 and type_index<17 else 11
	if column==12:
		#439B80 case0C→v+4C=435EB0 uses TypeDef+10, without inline
		#style/category suffix.437BC0 returns11−4353D0's class (NULL11).
		#The live definition table is shared with World's original fbld loader.
		var name: PackedByteArray=world.building_types[type_index]["name_bytes"] if type_index>=0 else PackedByteArray()
		var class_code: int=world.building_types[type_index]["class_code"] if type_index>=0 else 11
		return {"resolved":true,"raw":_terminated(name),"value":Calc.i32(11-class_code)}
	#435F30→435EF0: raw+20 name, then435460→43D090→568160
	#class-table name for categories other than0/2 (not Type+10).
	var name: PackedByteArray=building["name_bytes"].duplicate()
	#439B80 table maps6D→439CBF and76→439D12; both call435F30.
	#6C→439C63 and75→439C75 use raw+20 without its category suffix.
	if column not in [108,117] and category!=0 and category!=2 and type_index>=0 and type_index<17:
		_append_cstring(name,String(_strings["building_class_names"][category]["bytes_hex"]).hex_decode())
	var output:=PackedByteArray()
	_append_cstring(output,_source("name_inline_prefix"))
	output.append_array(name)
	_append_cstring(output,_source("name_inline_suffix"))
	if column in [108,109] and category!=0:
		#4362B0 appends a separately styled parent-City name, bracketed by
		#the actual66AF10/66AF14 bytes.436280 uses parent+20 directly.
		_append_cstring(output,_source("parent_name_prefix"))
		_append_cstring(output,_source("name_inline_prefix"))
		var parent: int=building["parent_city_object_ref"]
		if world.source_object_valid(parent):output.append_array(world.source_objects[parent]["name_bytes"])
		_append_cstring(output,_source("name_inline_suffix"))
		_append_cstring(output,_source("parent_name_suffix"))
	output.append(0)
	#437BC0 column6D uses250-v+C. Cityv+C=446820→4467E0;
	#Facilityv+C=435110 adds50, preserving even invalid identity−1.
	var native_index: int=-1 if int(building["identity_index"])==65535 else int(building["identity_index"])
	if reference>>16==4:native_index+=50
	return {"resolved":true,"raw":output,"value":Calc.i32(250-native_index)}


func prepare_force_value(world,index: int,column: int) -> Dictionary:
	#Pure Force+24/18 boundary for native message substitutions. The input
	#is the actual Force array index0..49, not a guessed name/definition ID.
	if column not in [149,153]:return _unknown("force",column)
	var output:=PackedByteArray()
	_append_cstring(output,_source("name_inline_prefix"))
	if column==149:_append_cstring(output,force_name_bytes(world,index))
	else:
		#4454E0 case99→43E550 reads this+BC directly, irrespective of
		#country title or parent. Both columns use the source6053D8 style.
		var leader: int=world.forces[index]["leader_person_index"]
		_append_cstring(output,_person_name(world.persons[0x20000+leader]) if leader>=0 and Membership.person_valid(world.persons[0x20000+leader]) else _source("empty"))
	_append_cstring(output,_source("name_inline_suffix"))
	output.append(0)
	return {"resolved":true,"raw":output,"value":int(force_number(world,index,column)["value"])}


func force_name_bytes(world,index: int) -> PackedByteArray:
	#442960→442930 uses the same recursive root/name choice as440DE0,
	#returning a plain native CString without149's inline style wrapper.
	var root:=index
	#440DE0 follows source parents until self. Original input contract has
	#no cycles; do not replace it with a one-hop name or altered hierarchy.
	while int(world.forces[root]["parent_force_index"])!=root:root=int(world.forces[root]["parent_force_index"])
	var code: int=world.forces[root]["country_title_index"]
	var name:=PackedByteArray()
	if code!=-1:
		#43ED90→568330→453850 resolves Country only in0..19.
		if code>=0 and code<20:
			name=world.countries[code]["name_bytes"]
	else:
		#43E550 uses the root force's own+BC full raw Person name.
		var leader: int=world.forces[root]["leader_person_index"]
		if leader>=0 and Membership.person_valid(world.persons[0x20000+leader]):
			var full_name:=_person_name(world.persons[0x20000+leader])
			name=full_name.slice(0,full_name.size()-1)
	return _terminated(name)


func prepare_military_value(world,common_index: int,column: int) -> Dictionary:
	#Source military common enumeration0..1099 includes embedded City/Facility
	#components and independent Units.463480/469730 column47 is required by
	#originalUnitLoss messages; other columns remain explicitly unresolved.
	if column!=71:return _unknown("military",column)
	var military: Dictionary=world.militaries[common_index]
	var identity: int=-1 if int(military["identity_index"])==65535 else int(military["identity_index"])
	var value: int=Calc.i32(850-identity)
	if int(military["flags_raw"])&1:
		#Original param_1 is int*: param_1+8 is byte offset20. Exact
		#463480/469730 ASM tests+20 bit0, not native_field_08.
		#45DEF0 resolves actual+64, then Building+24/+18 column118.
		var source: int=military["reference_64"]
		return prepare_building_value(world,source,118) if world.source_object_valid(source) else {"resolved":true,"raw":_source("empty"),"value":value}
	var output:=PackedByteArray()
	_append_cstring(output,_source("military_inline_prefix"))
	var commander: int=Membership.commander(military,world.persons) #45E2B0→v+BC=4627A0→44BC50.
	if commander>=0:_append_cstring(output,_person_name(world.persons[commander]))
	_append_cstring(output,_source("name_inline_suffix"))
	_append_cstring(output,_source("military_name_suffix"))
	output.append(0)
	return {"resolved":true,"raw":output,"value":value}


func person_number(world,person_index: int,column: int,context: Dictionary) -> Dictionary:
	#450C20 v18 only.44D8E0 v1C sort-key overrides belong to the host.
	assert(context.has("mode_global") and context.has("age_date_raw"))
	var reference:=0x20000+person_index
	var person: Dictionary=world.persons[reference]
	if column in [98,100,102,104,106,108,110,112,114]:
		var proficiency: Dictionary=Proficiency.value(person,int((column-98)/2))
		return _number(int(proficiency["value"])) if int(proficiency["error"])==OK else _unknown("person",column,String(proficiency["field"]))
	if column>=121 and column<=151:
		#This shared branch has exact2/1/0 source numeric before its two
		#constant raw symbols; it performs no text/object-name lookup.
		var skill:=_person_skill_bytes(world,reference,column)
		return _number(int(skill["value"])) if skill["resolved"] else skill
	var status:=int(person["status_code"])
	var rank:=int(person["official_rank_index"])
	var valid_rank:=rank>=0 and rank<77
	match column:
		3:
			var identity:=int(person["identity_index"])
			return _number(Calc.i32(850-(-1 if identity==65535 else identity)))
		22:return _number(Calc.i32(10-status))
		27:return _number(int(person["native_field_68"]))
		28:return _number(int(person["native_field_50"]))
		29:return _number(int(person["native_field_58"]))
		30:return _number(int(person["native_field_60"]))
		162:return _person_tactic_count(world,person)
		88:return _number(Calc.i32(8-int(person["health_code"])))
		163:return _number(person["items"].size())
		96:return _number(Calc.i32(4-int(person["native_field_78"])))
		90:return _number(int(person["native_field_94"])) #Raw text resolves4531B0; numeric does not.
		25:return _number(int(person["flags_raw"])&1)
		185:
			var identity:=int(person["identity_index"])
			return _number(int(identity>799 and identity<850))
		11:
			if status==0:return _number(0x7fffffff)
			if not status in [1,2,3]:return _number(-1)
			return _number(1 if int(context["mode_global"])==1 else Calc.i32(int(int(context["age_date_raw"])/360)+1-int(person["native_field_88"])))
		85:
			if status==0:return _number(37)
			return _number((int(world.definitions.ranks[rank]["native_field_30"]) if valid_rank else 1) if status in [1,2,3] else -1)
		84:
			if not status in [0,1,2,3]:return _number(-1)
			if status!=0:return _number(int(world.definitions.ranks[rank]["soldier_limit"]) if valid_rank else 10000)
			var owner: Variant=_person_canonical_force(world,person)
			if owner==null or not _force_valid(world,int(owner)):return _unknown("person",column,"44D700→441260 dereferences a valid canonical Force")
			var parent: int=world.forces[int(owner)]["parent_force_index"]
			if not _force_valid(world,parent):return _unknown("person",column,"441260→43F9C0 requires live Force+B8")
			var title: int=world.forces[parent]["rank_code"]
			return _number(int(world.definitions.titles[title]["soldier_limit"]) if title>=0 and title<9 else 20000)
		83:
			if status==0:return _number(78)
			var owner: Variant=_person_canonical_force(world,person)
			if owner==null:return _unknown("person",column,"Person+EC live original force")
			if _force_hidden(world,int(owner)):return _number(-3)
			return _number(-2 if status==5 else (-1 if status==4 else (Calc.i32(77-rank) if rank>=0 else 0)))
		10:
			if int(context["mode_global"])==1:return _number(-3)
			var owner: Variant=_person_canonical_force(world,person)
			if owner==null:return _unknown("person",column,"Person+EC live original force")
			return _number(-3 if _force_hidden(world,int(owner)) else Calc.i32(int(int(context["age_date_raw"])/360)+1-int(person["native_field_48"])))
		167:
			var group:=MilitaryQuery.person_action_group(world,reference)
			return _number(3-int(group["value"])) if int(group["error"])==OK else _unknown("person",column,String(group["field"]))
	#Both raw and numeric use these live objects, but numeric never expands
	#their names or visits CString-only branches to calculate a key.
	if column not in [13,14,16,18,24,81,115,117,118,119,166]:return _unknown("person",column)
	var location:=int(person["location_military_index"])
	var military: Dictionary=world.militaries[location] if location>=0 else {}
	var valid_military:=location>=0 and Membership.military_valid(military)
	if column==13:
		if not valid_military:return _number(-1)
		var building_ref: int=military["reference_64"]
		if not world.source_object_valid(building_ref):return _number(-1)
		var building: Dictionary=world.source_objects[building_ref]
		return _number(Calc.i32(250-int(building["identity_index"])-(50 if int(building["identity_type_code"])==4 else 0)))
	if column==24:
		if status==5 or not valid_military:return _number(-2)
		return _number(0 if (int(military["flags_raw"])&2)!=0 else int(Membership.commander(military,world.persons)==reference))
	if column==81 and status==0:return _number(256)
	if column in [16,18,81]:
		var owner: Variant=_person_raw_force(world,person) if column==18 else _person_canonical_force(world,person)
		if owner==null:return _unknown("person",column,"Person+EC live original force")
		if not _force_valid(world,int(owner)):return _number(-2 if column==16 else -1)
		var force: Dictionary=world.forces[int(owner)]
		if column==18:return _number(Calc.i32(50-int(force["identity_index"])))
		var parent: int=force["parent_force_index"]
		if column==81:
			var identity: int=world.forces[parent]["identity_index"]
			return _number(mini(100,int(person["force_affinity_raw"][identity]) if identity>=0 and identity<50 else 0))
		var high:=0 if _force_hidden(world,parent) else Calc.i32(int(world.forces[parent]["native_field_20"])+1)
		var value:=Calc.u32(high<<12)
		var leader: int=world.forces[parent]["leader_person_index"]
		if leader>=0 and Membership.person_valid(world.persons[0x20000+leader]):value=Calc.u32(value|Calc.u32(850-int(world.persons[0x20000+leader]["identity_index"])))
		return _number(Calc.i32(value))
	if column==115:
		#450C20 checksTactic and conceal BEFORE44CD00, unlike raw451970.
		var index:=int(person["default_tactic_index"])
		if index<0 or index>=world.definitions.tactics.size():return _number(-2)
		var tactic: Dictionary=world.definitions.tactics[index]
		if int(tactic["identity_type_code"])!=10 or int(tactic["identity_index"])==65535:return _number(-2)
	var owner: Variant=_person_raw_force(world,person)
	if owner==null:return _unknown("person",column,"Person+EC live original force")
	var current:=int(world.current_force_index())
	var visible:=_force_valid(world,current) and _force_valid(world,int(owner)) and _ruler(world,current)==_ruler(world,int(owner))
	if column==115:
		if not visible and (int(world.calendar.option_flags_74_raw)&1)==0:return _number(-2)
		var group:=MilitaryQuery.person_action_group(world,reference)
		if int(group["error"])!=OK:return _unknown("person",column,String(group["field"]))
		return _number(-1 if int(group["value"])==3 else Calc.i32(41-int(world.definitions.tactics[int(person["default_tactic_index"])]["identity_index"])))
	if column==14:
		if not visible and valid_military and (int(military["flags_raw"])&2)!=0:return _number(-3)
		if not valid_military:return _number(-1)
		var flags:=int(military["flags_raw"])
		var identity: int=(int(military["identity_type_code"])<<16)|int(military["identity_index"])
		if (flags&2)!=0:identity=(int(person["identity_type_code"])<<16)|int(person["identity_index"])
		elif (flags&1)!=0:
			var building_ref: int=military["reference_64"]
			if not world.source_object_valid(building_ref):return _unknown("person",column,"450E0A dereferences actual Military+64 Building")
			var building: Dictionary=world.source_objects[building_ref]
			identity=(int(building["identity_type_code"])<<16)|int(building["identity_index"])
		return _number(_person_location_sort_key(identity))
	if not visible:return _number(-3)
	if column==166:return _number(Calc.i32(int(military["progress_raw"])) if valid_military and (int(military["flags_raw"])&2)!=0 else -1)
	if not valid_military:return _number(-3 if column==117 else -1)
	var flags:=int(military["flags_raw"])
	if column==117:
		if (flags&1)!=0:return _number(1+int((int(person["flags_raw"])&0x1000)!=0))
		var type:=int(military["order"].current_type(int(military["military_status_code"])))
		var training:=type==37 and (int(person["flags_raw"])&0x8000)!=0
		return _number(3 if (flags&2)!=0 and training else Calc.i32(Calc.u32(71-type)|(0x100 if (flags&2)!=0 else 0x200)))
	#44F1F0 flags1 excludes118 BEFORE45F130/+64/effective payload.
	if column==118 and (flags&1)!=0:return _number(-1)
	#118/119 select IDs without entering raw-name/Square formatters.
	if column==119 and (flags&2)==0:return _number(-1)
	var source_id: int=-1
	if int(military["military_status_code"]) in [4,7]:
		var source:=int(military["reference_64"])
		if not world.source_objects.has(source):return _unknown("person",column,"45EED0 derived command requires actual nonNULL Military+64")
		var object: Dictionary=world.source_objects[source]
		source_id=Calc.i32((int(object["identity_type_code"])<<16)|int(object["identity_index"]))
	var payload: PackedInt32Array=military["order"].effective_payload(int(military["military_status_code"]),source_id)
	var type:=int(payload[2])
	var identity: int=-1
	if column==118 and (flags&1)==0:identity=payload[0] if type in [21,22,25,26,27,28,30,31] or (type>=37 and type<=52) else payload[1]
	elif column==119 and (flags&2)!=0:identity=-1 if type in [21,22,25,26,27,28,30,31,37] else payload[0]
	return _number(_person_location_sort_key(identity))


func _person_bytes(world,reference: int,column: int,context: Dictionary) -> Dictionary:
	#451970/450C20. Original raw aliases, cached attributes and enum strings.
	var person: Dictionary=world.persons[reference]
	if column in [13,14,16,18,24,81,88,163]:return _person_page2_bytes(world,reference,column)
	if column in [117,118,119,166,167,115]:return _person_page3_bytes(world,reference,column)
	if column in [83,84,85,11,25,185]:return _person_page4_bytes(world,reference,column,context)
	if column>=121 and column<=151:return _person_skill_bytes(world,reference,column)
	if column in [98,100,102,104,106,108,110,112,114]:
		#450C20→44C940: nine live+A4u16 groups;451970 numeric formatter.
		var proficiency: Dictionary=Proficiency.value(person,int((column-98)/2))
		if int(proficiency["error"])!=OK:return _unknown("person",column,String(proficiency["field"]))
		var result:=_number_bytes("person",column,_number(int(proficiency["value"])))
		result["value"]=int(proficiency["value"])
		return result
	if column in [3,168]:
		#450C20 cases3/A8 use850−v+4C identity independently of raw
		#451970. A8 wraps44BC50 in actual6053E0/6006DC style bytes.
		var identity: int=person["identity_index"]
		if identity==65535:identity=-1
		var name:=_person_name(person)
		if column==168:
			var output:=PackedByteArray()
			_append_cstring(output,_source("military_inline_prefix")) #Exact same6053E0 source bytes.
			_append_cstring(output,name)
			_append_cstring(output,_source("name_inline_suffix"))
			output.append(0)
			name=output
		return {"resolved":true,"raw":name,"value":Calc.i32(850-identity)}
	if column==90:
		var other: int=person["native_field_94"]
		#4531B0 only resolves<850; source compact field accepts<1031.
		return _bytes(_person_name(world.persons[0x20000+other]) if other>=0 and other<850 and Membership.person_valid(world.persons[0x20000+other]) else _source("empty"))
	if column in [21,22]:
		#451970→44F100→5680A0 raw enum;450C20 separately returns
		#Person+84 or10−Person+84 for expression/ordering callers.
		var status:=int(person["status_code"])
		var raw:=String(_person_status_names[status]["bytes_hex"]).hex_decode() if status>=0 and status<10 else _source("empty")
		return {"resolved":true,"raw":raw,"value":status if column==21 else Calc.i32(10-status)}
	if column in [95,96]:
		var trait_index: int=person["native_field_78"]
		#Both text branches use44EDF0→44CF10; their numeric branches
		#are different:450C20 5F=raw+78,60=4−raw+78. Do not substitute
		#decimal text for the original enum string in MessageVM expressions.
		var raw: PackedByteArray=String(_strings["person_traits"][trait_index]["bytes_hex"]).hex_decode() if trait_index>=0 and trait_index<4 else _source("empty")
		return {"resolved":true,"raw":raw,"value":trait_index if column==95 else Calc.i32(4-trait_index)}
	var value:=0
	match column:
		7:value=int(person["native_field_3c"])
		10:
			var owner: Variant=_person_canonical_force(world,person)
			if owner==null:return _unknown("person",column,"Person+EC live original force")
			if int(context["mode_global"])==1 or _force_hidden(world,int(owner)):value=-3
			else:value=Calc.i32(int(int(context["age_date_raw"])/360)+130-Calc.i32(int(person["native_field_48"])+130)+1)
		27:value=int(person["native_field_68"])
		28:value=int(person["native_field_50"])
		29:value=int(person["native_field_58"])
		30:value=int(person["native_field_60"])
		162:
			var result:=_person_tactic_count(world,person)
			if not result["resolved"]:return result
			value=result["value"]
		_:return _unknown("person",column)
	var formatted:=_number_bytes("person",column,_number(value))
	#450C20 case7 returns the same signed+3C used by451970's numeric
	#formatter. Other raw columns need their own numeric-getter evidence.
	if column==7:formatted["value"]=value
	return formatted


func _person_skill_bytes(world,reference: int,column: int) -> Dictionary:
	#450C20:44C160 learned is2; else44F770→44E170 availability is1/0.
	#Raw451970:2=568020(1)○,1=PE66AE48→61CFEC△,0=empty.
	var person: Dictionary=world.persons[reference]
	var ordinal:=column-121
	var value:=2 if _flag(person["learned_tactics_raw"],ordinal) else 0
	if value==0:
		var tactic: Dictionary=world.definitions.tactics[ordinal]
		if int(tactic["identity_type_code"])!=10 or int(tactic["identity_index"])==65535:return _unknown("person",column,"44F770 actual453720 Tactic pointer identity")
		for item_ref: int in person["items"]:
			if not world.items.has(item_ref):return _unknown("person",column,"44E0F0→447A10 NULL ownedItem source fault domain")
			var item: Dictionary=world.items[item_ref]
			#44E0F0 invalidownedItem reaches447A10(NULL); it is not a skip.
			if int(item["identity_type_code"])!=7 or int(item["identity_index"])==65535 or int(item["native_field_4c"])==0:return _unknown("person",column,"44E0F0→447A10 invalid ownedItem source fault domain")
			if int(item["native_field_48"])==ordinal:
				value=1
				break
		if value==0:
			var owner: Variant=_person_canonical_force(world,person)
			if owner==null:return _unknown("person",column,"44E170 Person+EC live original force")
			if _force_valid(world,int(owner)):
				#441560 selects one more parent before43FC10→43DBA0.
				var grant_owner: int=world.forces[int(owner)]["parent_force_index"]
				if not _force_valid(world,grant_owner):return _unknown("person",column,"441560 requires live Force+B8")
				value=int(_flag(world.forces[grant_owner]["tactic_flags_raw"],int(tactic["identity_index"])))
	var raw:=_source("empty")
	if value==2:raw=_person_column_source("commander")
	elif value==1:raw=PackedByteArray([0xa1,0xb5,0])
	return {"resolved":true,"raw":raw,"value":value}


func _person_page4_bytes(world,reference: int,column: int,context: Dictionary) -> Dictionary:
	#450C20/451970 raw columns only;44D8E0 sort keys are separate.
	var person: Dictionary=world.persons[reference]
	var status:=int(person["status_code"])
	var rank:=int(person["official_rank_index"])
	var valid_rank:=rank>=0 and rank<77
	var value: int=-1
	var raw:=_source("empty")
	match column:
		83:
			var owner: Variant=_person_canonical_force(world,person)
			if owner==null:return _unknown("person",column,"Person+EC live original force")
			var hidden:=_force_hidden(world,int(owner)) #v48→446920.
			value=78 if status==0 else (-3 if hidden else (-2 if status==5 else (-1 if status==4 else (Calc.i32(77-rank) if rank>=0 else 0))))
			if hidden or status in [0,4,5]:
				var table: PackedByteArray=String(_metadata["person"]["bytes_hex"]).hex_decode()
				var unit:=_person_column_source("concealed_wide" if hidden else "not_applicable")
				raw=PackedByteArray()
				for unused in int(table[column*12+8]/2):_append_cstring(raw,unit)
				raw.append(0)
			elif valid_rank and rank!=76:
				var literal: Dictionary=_texts.literal_message(int(world.definitions.ranks[rank]["name_message_id"]))
				if not literal["resolved"]:return literal
				raw=literal["display_bytes"]
		84:
			if status in [0,1,2,3]:
				if status==0:
					var owner: Variant=_person_canonical_force(world,person)
					if owner==null:return _unknown("person",column,"Person+EC live original force")
					if not _force_valid(world,int(owner)):return _unknown("person",column,"44D700→441260 dereferences a valid canonical Force")
					var title_owner: int=world.forces[int(owner)]["parent_force_index"]
					if not _force_valid(world,title_owner):return _unknown("person",column,"441260→43F9C0 requires live Force+B8")
					var title: int=world.forces[title_owner]["rank_code"]
					value=int(world.definitions.titles[title]["soldier_limit"]) if title>=0 and title<9 else 20000
				else:value=int(world.definitions.ranks[rank]["soldier_limit"]) if valid_rank else 10000
			raw=_number_bytes("person",column,_number(value))["raw"]
		85:
			if status==0:value=37
			elif status in [1,2,3]:value=int(world.definitions.ranks[rank]["native_field_30"]) if valid_rank else 1
			raw=_number_bytes("person",column,_number(-1 if status==0 else value))["raw"]
		11:
			if status==0:value=0x7fffffff
			elif status in [1,2,3]:value=1 if int(context["mode_global"])==1 else Calc.i32(int(int(context["age_date_raw"])/360)+1-int(person["native_field_88"]))
			raw=_number_bytes("person",column,_number(-1 if status==0 else value))["raw"]
		25:
			value=int(person["flags_raw"])&1 #44EDB0→5680E0,66A8DC[0/1].
			raw=PackedByteArray([0xa8,0x6b,0]) if value==0 else PackedByteArray([0xa4,0x6b,0]) #PE61C94C/61C948.
		185:
			var identity:=int(person["identity_index"])
			if identity==65535:identity=-1
			value=int(identity>799 and identity<850) #44C2B0; source identity, not array slot.
			if value>0:raw=_person_column_source("commander") #568020(1)→66AE40, original○.
	return {"resolved":true,"raw":raw,"value":value}


func _person_page2_bytes(world,reference: int,column: int) -> Dictionary:
	#450C20/451970; exact parent counts and raw text differ from styled aliases.
	var person: Dictionary=world.persons[reference]
	var value:=0
	var raw:=_person_column_source("empty")
	var location: int=person["location_military_index"]
	var military: Dictionary=world.militaries[location] if location>=0 else {}
	var valid_military:=location>=0 and Membership.military_valid(military)
	match column:
		16,18:
			var owner: Variant=_person_canonical_force(world,person) if column==16 else _person_raw_force(world,person)
			if owner==null:return _unknown("person",column,"Person+EC live original force")
			value=-2 if column==16 else -1
			if _force_valid(world,int(owner)):
				var force: Dictionary=world.forces[int(owner)]
				var leader: int=force["leader_person_index"]
				if column==16:
					var parent: int=force["parent_force_index"]
					#441210 v48→446920→v30→43FA20 selects two parents;
					#43F7F0 and43FDE0 each select just one parent from owner.
					var high:=0 if _force_hidden(world,parent) else Calc.i32(int(world.forces[parent]["native_field_20"])+1)
					value=Calc.u32(high<<12)
					leader=world.forces[parent]["leader_person_index"]
					if leader>=0 and Membership.person_valid(world.persons[0x20000+leader]):value=Calc.u32(value|Calc.u32(850-int(world.persons[0x20000+leader]["identity_index"])))
					value=Calc.i32(value)
				else:value=Calc.i32(50-int(force["identity_index"]))
				if leader>=0 and Membership.person_valid(world.persons[0x20000+leader]):raw=_person_name(world.persons[0x20000+leader])
		13:
			value=-1
			if valid_military:
				var building_ref: int=military["reference_64"]
				if world.source_object_valid(building_ref):
					var building: Dictionary=world.source_objects[building_ref]
					value=Calc.i32(250-int(building["identity_index"])-(50 if int(building["identity_type_code"])==4 else 0))
					raw=building_name_bytes(world,building_ref)
		14:
			var current: int=world.current_force_index()
			var owner: Variant=_person_raw_force(world,person)
			if owner==null:return _unknown("person",column,"Person+EC live original force")
			var visible:=_force_valid(world,current) and _force_valid(world,int(owner)) and _ruler(world,current)==_ruler(world,int(owner))
			if not visible and valid_military and (int(military["flags_raw"])&2)!=0:
				value=-3
				var table: PackedByteArray=String(_metadata["person"]["bytes_hex"]).hex_decode()
				raw=PackedByteArray()
				for unused in int(table[14*12+8]/2):_append_cstring(raw,_person_column_source("concealed_wide"))
				raw.append(0)
			else:
				value=-1
				if valid_military:
					var flags: int=military["flags_raw"]
					var identity: int=(int(military["identity_type_code"])<<16)|int(military["identity_index"])
					if (flags&2)!=0:
						identity=(int(person["identity_type_code"])<<16)|int(person["identity_index"])
						raw=_person_column_source("moving")
					elif (flags&1)!=0:
						var building_ref: int=military["reference_64"]
						if not world.source_object_valid(building_ref):return _unknown("person",column,"450E0A dereferences actual Military+64 Building")
						var building: Dictionary=world.source_objects[building_ref]
						identity=(int(building["identity_type_code"])<<16)|int(building["identity_index"])
						raw=building_name_bytes(world,building_ref)
					else:
						var commander:=Membership.commander(military,world.persons)
						raw=PackedByteArray()
						if commander>=0:_append_cstring(raw,_person_name(world.persons[commander]))
						_append_cstring(raw,_person_column_source("military_name_suffix"))
						raw.append(0)
					value=_person_location_sort_key(identity)
		24:
			value=-2
			if int(person["status_code"])!=5 and valid_military:value=0 if (int(military["flags_raw"])&2)!=0 else int(Membership.commander(military,world.persons)==reference)
			if value==1:raw=_person_column_source("commander")
			elif value==-2:raw=_person_column_source("not_applicable")
		81:
			if int(person["status_code"])==0:
				value=256
				raw=_number_bytes("person",column,_number(-1))["raw"]
			else:
				var owner: Variant=_person_canonical_force(world,person)
				if owner==null:return _unknown("person",column,"Person+EC live original force")
				value=-1
				if _force_valid(world,int(owner)):
					var parent: int=world.forces[int(owner)]["parent_force_index"]
					var identity: int=world.forces[parent]["identity_index"]
					value=mini(100,int(person["force_affinity_raw"][identity]) if identity>=0 and identity<50 else 0)
				raw=_number_bytes("person",column,_number(value))["raw"]
		88:
			var health: int=person["health_code"]
			value=Calc.i32(8-health)
			raw=_person_column_source("health_%d"%(0 if health==0 else (2 if health>4 else 1)))
		163:
			value=person["items"].size() #Person+108 CPtrList count+0C=+114.
			raw=_number_bytes("person",column,_number(value))["raw"]
	return {"resolved":true,"raw":raw,"value":value}


static func _person_location_sort_key(identity: int) -> int:
	#446950 branches on the full tagged identity, not modern array enumeration.
	identity=Calc.u32(identity)
	if identity==0xffffffff:return -1
	var kind:=identity>>20
	var ordinal:=identity&0xfffff
	if not kind in [100,101,102,7]:
		kind=identity>>16
		ordinal=identity&65535
	return Calc.i32(Calc.u32((102-kind)*0x100000)|((-ordinal-1)&0xfffff))


func _person_column_source(name: String) -> PackedByteArray:
	return String(_person_column_literals[name]["bytes"]).hex_decode()


func _person_page3_bytes(world,reference: int,column: int) -> Dictionary:
	#450C20/451970; typed command columns retain distinct numeric/text paths.
	var person: Dictionary=world.persons[reference]
	var literals: Dictionary=_person_page3_rules["literals"]
	var tables: Dictionary=_person_page3_rules["tables"]
	var raw:=String(literals["empty"]["bytes_hex"]).hex_decode()
	var value:=0
	if column==167:
		#44CD00 has no current-Force conceal gate in either167 branch.
		var group:=MilitaryQuery.person_action_group(world,reference)
		if int(group["error"])!=OK:return _unknown("person",column,String(group["field"]))
		value=3-int(group["value"])
		raw=String(literals["not_applicable2"]["bytes_hex"]).hex_decode() if int(group["value"])==3 else String(tables["action_group"][int(group["value"])]["bytes_hex"]).hex_decode()
		return {"resolved":true,"raw":raw,"value":value}
	var tactic: Dictionary={}
	if column==115:
		#Person+F8 points to TacticData, independently of its+F0 Building.
		#446E80: type10/identity!=-1; its v44=4024D0 returnsfalse.
		var index: int=person["default_tactic_index"]
		if index>=0 and index<world.definitions.tactics.size():tactic=world.definitions.tactics[index]
		if tactic.is_empty() or int(tactic["identity_type_code"])!=10 or int(tactic["identity_index"])==65535:return {"resolved":true,"raw":raw,"value":-2}
	var owner: Variant=_person_raw_force(world,person)
	if owner==null:return _unknown("person",column,"Person+EC live original force")
	var current: int=world.current_force_index()
	var visible:=_force_valid(world,current) and _force_valid(world,int(owner)) and _ruler(world,current)==_ruler(world,int(owner))
	if column==115:
		#451970 case73 queries44CD00 before its later conceal override.
		#An unresolved formation remains an error even if text would be hidden.
		var group:=MilitaryQuery.person_action_group(world,reference)
		if int(group["error"])!=OK:return _unknown("person",column,String(group["field"]))
		if not visible and (int(world.calendar.option_flags_74_raw)&1)==0:
			value=-2
			raw=PackedByteArray()
			for unused in 2:_append_cstring(raw,String(literals["concealed_wide"]["bytes_hex"]).hex_decode())
			raw.append(0)
		else:
			value=-1 if int(group["value"])==3 else Calc.i32(41-int(tactic["identity_index"]))
			raw=String(literals["not_applicable2"]["bytes_hex"]).hex_decode() if int(group["value"])==3 else _terminated(tactic["name_bytes"])
		return {"resolved":true,"raw":raw,"value":value}
	var location: int=person["location_military_index"]
	var military: Dictionary=world.militaries[location] if location>=0 else {}
	var valid_military:=location>=0 and Membership.military_valid(military)
	if column in [118,119]:return _person_command_column(world,military,valid_military,column,visible)
	if column==166:
		value=-3 if not visible else (Calc.i32(int(military["progress_raw"])) if valid_military and (int(military["flags_raw"])&2)!=0 else -1)
		raw=_number_bytes("person",column,_number(value))["raw"] #ASCII*×2, not wide conceal.
	else: #117: acted text and numeric sort key are deliberately distinct.
		value=-3
		if not visible:
			raw=PackedByteArray()
			for unused in 2:_append_cstring(raw,String(literals["concealed_wide"]["bytes_hex"]).hex_decode())
			raw.append(0)
		elif valid_military:
			var flags: int=military["flags_raw"]
			if (flags&1)!=0:
				var acted: bool=(int(person["flags_raw"])&0x1000)!=0
				value=1+int(acted)
				if acted:raw=String(tables["completed"][1]["bytes_hex"]).hex_decode()
			else:
				var type: int=military["order"].current_type(int(military["military_status_code"]))
				var training: bool=type==37 and (int(person["flags_raw"])&0x8000)!=0
				value=3 if (flags&2)!=0 and training else Calc.i32(Calc.u32(71-type)|(0x100 if (flags&2)!=0 else 0x200))
				if training:raw=String(literals["training"]["bytes_hex"]).hex_decode()
				elif type>=0 and type<71:raw=String(tables["order_names"][type]["bytes_hex"]).hex_decode()
	return {"resolved":true,"raw":raw,"value":value}


func _person_command_column(world,military: Dictionary,valid: bool,column: int,visible: bool) -> Dictionary:
	#44F1F0/44F220 select IDs independently of44D7F0/44F250's text.
	if not visible:
		var concealed:=PackedByteArray()
		for unused in (5 if column==118 else 4):_append_cstring(concealed,_page3_literal("concealed_wide"))
		concealed.append(0)
		return {"resolved":true,"raw":concealed,"value":-3}
	if not valid:return {"resolved":true,"raw":_page3_literal("empty" if column==118 else "not_applicable4"),"value":-1}
	var flags: int=military["flags_raw"]
	if column==119 and (flags&2)==0:return {"resolved":true,"raw":_page3_literal("not_applicable4"),"value":-1}
	var source_id: int=-1
	var status: int=military["military_status_code"]
	if status in [4,7]:
		#45EED0(derive=1) dereferences the real+64 object's+4 in46BF20.
		var source: int=military["reference_64"]
		if not world.source_objects.has(source):return _unknown("person",column,"45EED0 derived command requires actual nonNULL Military+64")
		var object: Dictionary=world.source_objects[source]
		source_id=Calc.i32((int(object["identity_type_code"])<<16)|int(object["identity_index"]))
	var payload: PackedInt32Array=military["order"].effective_payload(status,source_id)
	var subject: int=payload[0]
	var target: int=payload[1]
	var type: int=payload[2]
	var id: int=-1
	if column==118 and (flags&1)==0:
		id=subject if type in [21,22,25,26,27,28,30,31] or (type>=37 and type<=52) else target
	elif column==119 and (flags&2)!=0:
		#45F4C0's typed46ACB0 getters deliberately return-1 for these types.
		id=-1 if type in [21,22,25,26,27,28,30,31,37] else subject
	var text: Dictionary
	if column==119:
		if (flags&2)==0:text=_bytes(_page3_literal("not_applicable4"))
		elif type==23:text=_command_building_name(world,subject,true)
		elif type in [24,29]:text=_command_person_name(world,subject)
		elif type>=32 and type<=36:text=_command_force_name(world,subject,column)
		else:text=_bytes(_page3_literal("not_applicable4"))
	else:
		match type:
			21,22,30,31,37,39,52:text=_command_building_name(world,subject)
			25,26,27,28:text=_command_military_name(world,subject)
			32:text=_command_force_name(world,target)
			33:text=_command_item_name(world,target)
			34:text=_command_building_name(world,target)
			35:text=_command_person_name(world,target)
			38:
				#46B5A0 first tries454E70; only its failed branch tries tag3.
				text=_command_building_name(world,subject) if _command_building_ref(world,subject)!=-1 else _command_military_name(world,subject)
			40,41,42,43,44,45,46,47,48,49,50:text=_command_region_name(world,subject,column)
			51:text=_command_building_name(world,target if _command_building_ref(world,target)!=-1 else subject)
			_:text=_bytes(_page3_literal("not_applicable5"))
	if not text["resolved"]:return text
	return {"resolved":true,"raw":text["raw"],"value":_person_location_sort_key(id)}


func _page3_literal(name: String) -> PackedByteArray:
	return String(_person_page3_rules["literals"][name]["bytes_hex"]).hex_decode()


static func _command_building_ref(world,identity: int) -> int:
	#454E70 accepts only actual valid typed City/Facility objects.
	var id:=Calc.u32(identity)
	return id if id>>16 in [4,5] and world.source_objects.has(id) and world.source_object_valid(id) else -1


func _command_building_name(world,identity: int,raw_name: bool=false) -> Dictionary:
	var reference:=_command_building_ref(world,identity)
	if reference==-1:return _bytes(_page3_literal("empty"))
	return _bytes(_terminated(world.source_objects[reference]["name_bytes"]) if raw_name else building_name_bytes(world,reference))


func _command_person_name(world,identity: int) -> Dictionary:
	var id:=Calc.u32(identity)
	if id>>16!=2 or not world.persons.has(id) or not Membership.person_valid(world.persons[id]):return _bytes(_page3_literal("empty"))
	return _bytes(_person_name(world.persons[id]))


func _command_force_name(world,identity: int,column: int=118) -> Dictionary:
	var id:=Calc.u32(identity)
	var index:=id&65535
	if id>>16!=1 or not _force_valid(world,index):return _bytes(_page3_literal("empty"))
	#4428F0→43FE00 follows exactly one parent, then validates its leader.
	var parent: int=world.forces[index]["parent_force_index"]
	if parent<0 or parent>=50:return _unknown("person",column,"43FE00 actual Force+B8 pointer required")
	var leader: int=world.forces[parent]["leader_person_index"]
	return _bytes(_person_name(world.persons[0x20000+leader]) if leader>=0 and Membership.person_valid(world.persons[0x20000+leader]) else _page3_literal("empty"))


func _command_military_name(world,identity: int) -> Dictionary:
	var id:=Calc.u32(identity)
	var index:=id&65535
	#4532C0 is the850 independent array, not the1100 common enumeration.
	if id>>16!=3 or index>=850:return _bytes(_page3_literal("empty"))
	var military: Dictionary=world.militaries[250+index]
	if not Membership.military_valid(military):return _bytes(_page3_literal("empty"))
	if not military["members_main"].is_empty():
		var first: int=military["members_main"][0]
		if not world.persons.has(first) or not Membership.person_valid(world.persons[first]):return _unknown("person",118,"4627A0 invalid first Person is a pointer-fault domain")
	var commander:=Membership.commander(military,world.persons)
	var raw:=PackedByteArray()
	if commander!=-1:_append_cstring(raw,_person_name(world.persons[commander]))
	_append_cstring(raw,_person_column_source("military_name_suffix"))
	raw.append(0)
	return _bytes(raw)


func _command_item_name(world,identity: int) -> Dictionary:
	#46C640 uses wide kind>>20 and low20 amount/Item index, not type<<16.
	var id:=Calc.u32(identity)
	var kind:=id>>20
	var ordinal:=id&0xfffff
	if kind in [100,101]:
		var raw:=_page3_literal("order_item%d_prefix"%kind)
		raw=raw.slice(0,-1)
		raw.append_array(str(ordinal).to_ascii_buffer());raw.append(0)
		return _bytes(raw)
	if kind!=7 or ordinal>=120:return _bytes(_page3_literal("empty"))
	var item: Dictionary=world.items[0x70000+ordinal]
	#447CE0/v44=447D10: Item+4C must be nonzero.
	if int(item["identity_type_code"])!=7 or int(item["identity_index"])==65535 or int(item["native_field_4c"])==0:return _bytes(_page3_literal("empty"))
	return _bytes(_terminated(item["name_bytes"]))


func _command_region_name(world,identity: int,column: int) -> Dictionary:
	#46B8A0 dereferences45C8A0's result without a fallback name.
	var id:=Calc.u32(identity)
	var square:=id&65535
	if id>>16!=9 or square>=world.grid.record_count:return _unknown("person",column,"46B8A0 actual Square subject required")
	var region: int=world.grid.record(square)["region_building_index"]
	if region<0 or region>=250:return _unknown("person",column,"45C8A0→454DF0 region requires valid0..249 Building;250 is not empty land")
	var reference: int=0x50000+region if region<50 else 0x40000+region-50
	if not world.source_object_valid(reference):return _unknown("person",column,"46B8A0 region Building is an invalid pointer domain")
	var raw:=PackedByteArray()
	_append_cstring(raw,_terminated(world.source_objects[reference]["name_bytes"]))
	_append_cstring(raw,_page3_literal("region_suffix"));raw.append(0)
	return _bytes(raw)


func _person_tactic_count(world,person: Dictionary) -> Dictionary:
	#450930→44F720→44F6A0→44E170: learned OR Item-granted OR
	#canonical Force-granted. Count41 valid definitions, not arbitrary bits.
	var count:=0
	for tactic: Dictionary in world.definitions.tactics:
		var ordinal: int=tactic["identity_index"]
		if int(tactic["identity_type_code"])!=10 or ordinal==65535:continue
		var available:=_flag(person["learned_tactics_raw"],ordinal)
		if not available:
			for item_ref: int in person["items"]:
				if not world.items.has(item_ref):return _unknown("person",162,"44E0F0→447A10 NULL ownedItem source fault domain")
				var item: Dictionary=world.items[item_ref]
				if int(item["identity_type_code"])!=7 or int(item["identity_index"])==65535 or int(item["native_field_4c"])==0:return _unknown("person",162,"44E0F0→447A10 invalid ownedItem source fault domain")
				if int(item["native_field_48"])==ordinal:
					available=true
					break
		if not available:
			#44E170 asksv30 Force only after learned/Item both fail.
			var owner: Variant=_person_canonical_force(world,person)
			if owner==null:return _unknown("person",162,"Person+EC live original force")
			if _force_valid(world,int(owner)):
				#441560 performs another one-hop parent before43FC10.
				var grant_owner: int=world.forces[int(owner)]["parent_force_index"]
				if not _force_valid(world,grant_owner):return _unknown("person",162,"441560 requires live Force+B8")
				available=_flag(world.forces[grant_owner]["tactic_flags_raw"],ordinal)
		if available:count+=1
	return _number(count)


func _number_bytes(kind: String,column: int,result: Dictionary) -> Dictionary:
	var value: int=result["value"]
	if value>=0:return _bytes(_terminated(str(value).to_ascii_buffer())) #Source66AEE0 is%d.
	if value in [-1,-3]:
		var table: PackedByteArray=String(_metadata[kind]["bytes_hex"]).hex_decode()
		var count: int=table[column*12+8] #446850 reads original metadata+8 lowbyte.
		var unit:=_source("unknown_unit" if value==-1 else "concealed_unit")
		var output:=PackedByteArray()
		for unused in count:output.append_array(unit.slice(0,unit.size()-1))
		output.append(0)
		return _bytes(output)
	return _bytes(_source("empty")) #Original cleared CString; other negative values append nothing.


static func _person_raw_force(world,person: Dictionary) -> Variant:
	#44DEE0: status4 direct+EC; only statuses0..3 follow+F4 v+34.
	if int(person["status_code"])==4:return person.get("prisoner_force_index")
	if not int(person["status_code"]) in [0,1,2,3]:return -1
	var location: int=person["location_military_index"]
	if location<0 or not Membership.military_valid(world.militaries[location]):return -1
	return int(world.militaries[location]["owner_force_index"])


static func _person_canonical_force(world,person: Dictionary) -> Variant:
	var raw: Variant=_person_raw_force(world,person)
	return null if raw==null else _canonical(world,int(raw))


static func _canonical(world,index: int) -> int:
	return int(world.forces[index]["parent_force_index"]) if _force_valid(world,index) else -1


static func _ruler(world,index: int) -> int:
	return int(world.forces[int(world.forces[index]["parent_force_index"])]["leader_person_index"]) if index>=0 else -1


static func _source_ruler(world,reference: int) -> int:
	var owner:=_canonical(world,world.source_raw_force(reference))
	return _ruler(world,owner) if _force_valid(world,owner) else -1


static func _force_valid(world,index: int) -> bool:
	if index<0 or index>=50:return false
	var force: Dictionary=world.forces[index]
	return int(force["identity_type_code"])==1 and int(force["identity_index"])!=65535 and int(force["leader_person_index"])>=0


static func _force_state(force: Dictionary) -> int:
	#43FB00 priority is bit6,bit5,thenbit4.441390/4413B0 make
	#exactly one43E510 parent selection before the numeric/string helper.
	var flags: int=force["flags_raw"]
	if flags&0x40:return 1
	if flags&0x20:return 3
	return ((flags>>4)&1)*2


static func _force_relation_bucket(world,index: int,other: int) -> int:
	#444240 selects this parent once;441460 selects it once again.
	#43FBA0 calls43ECE0 on OTHER, which selects its parent once and
	#4467E0 reads its identity+4 lowword (not leader+BC).43EBB0 uses
	#that0..49 index in thisForce's live+38 byte array.43DB40 buckets.
	var first: int=world.forces[index]["parent_force_index"]
	var owner: int=world.forces[first]["parent_force_index"]
	var other_parent: int=world.forces[other]["parent_force_index"]
	var identity: int=world.forces[other_parent]["identity_index"]
	var relation: int=int(world.forces[owner]["relations"][identity]) if identity>=0 and identity<50 else 0
	return mini(int(relation/20),4) if relation>=0 and relation<=100 else 5


static func _force_hidden(world,index: int) -> bool:
	#446920 checks canonical source validity before43FA20 one-hop flags bit2.
	return _force_valid(world,index) and (int(world.forces[int(world.forces[index]["parent_force_index"])]["flags_raw"])&4)!=0


static func _person_name(person: Dictionary) -> PackedByteArray:
	var output: PackedByteArray=person["surname_bytes"].duplicate()
	output.append_array(person["given_name_bytes"])
	output.append(0)
	return output


static func _terminated(raw: PackedByteArray) -> PackedByteArray:
	var output:=raw.duplicate()
	output.append(0)
	return output


static func _append_cstring(output: PackedByteArray,raw: PackedByteArray) -> void:
	assert(raw.find(0)>=0)
	output.append_array(raw.slice(0,raw.find(0)))


static func _flag(raw: PackedByteArray,index: int) -> bool:return (int(raw[index>>3])&(1<<(index&7)))!=0
static func _number(value: int) -> Dictionary:return {"resolved":true,"value":value}
static func _bytes(raw: PackedByteArray) -> Dictionary:return {"resolved":true,"raw":raw}
func _source(name: String) -> PackedByteArray:return String(_strings[name]["bytes_hex"]).hex_decode()
static func _unknown(kind: String,column: int,required: String="Original Entity+24 branch") -> Dictionary:return {"resolved":false,"error":ERR_UNAVAILABLE,"kind":kind,"column_id":column,"required_native_field":required}

static func canonical_building_refs(world: RefCounted,index: int) -> Array[int]:
	#43DF00→46CC80/435740: all250 geographic buildings in native order,
	#matching canonical ruler. This is distinct from sidebar raw-owner rows.
	var result: Array[int]=[]
	for slot in 250:
		var reference:=0x50000+slot if slot<50 else 0x40000+slot-50
		if not world.source_object_valid(reference):continue
		var building: Dictionary=world.source_objects[reference]
		var kind:=int(building["type_index"])
		var category: int=world.scenario.FACILITY_CLASSES[kind] if kind>=0 and kind<17 else 11
		var durability:=int(building["durability_raw"])
		if (kind<0 and durability==0) or (durability&0x8000)!=0 or (category>=7 and category<=10):continue
		if _source_ruler(world,reference)==_ruler(world,index):result.append(reference)
	return result


static func foreign_root_force_indices(world: RefCounted,index: int) -> Array[int]:
	#46E1D0 excludes same ruler;46E3D0 requires an independent root force.
	var result: Array[int]=[]
	for slot in 50:
		if _force_valid(world,slot) and int(world.forces[slot]["parent_force_index"])==slot and _ruler(world,slot)!=_ruler(world,index):
			result.append(slot)
	return result


static func force_linked_to(world: RefCounted,index: int,target: int) -> bool:
	if not _force_valid(world,target):return false
	var root:=_canonical(world,index)
	return int(world.forces[root]["native_field_c8"])==0x1253c38+target*0xd4 or int(world.forces[target]["native_field_c8"])==0x1253c38+root*0xd4


static func foreign_occupied_building_refs(world: RefCounted,index: int) -> Array[int]:
	#46CE70→435740/435380/4353A0/435840 verified conditions; foreign
	#occupants only, without canonical_building_refs category7..10 or diplomacy flags.
	var result: Array[int]=[]
	for slot in 250:
		var reference:=0x50000+slot if slot<50 else 0x40000+slot-50
		if not world.source_object_valid(reference):continue
		var building: Dictionary=world.source_objects[reference]
		var type_index:=int(building["type_index"])
		var durability_raw:=int(building["durability_raw"])
		if type_index<0 and durability_raw==0:continue
		if durability_raw&0x8000:continue
		var raw:=int(world.source_raw_force(reference))
		if not _force_valid(world,raw):continue
		if _source_ruler(world,reference)==_ruler(world,index):continue
		result.append(reference)
	return result


static func advisor_candidate_refs(world: RefCounted,index: int) -> Array[int]:
	#4C0280: 4716B0 validity, 470EF0 status3, 471480 native_field_58 range.
	var result: Array[int]=[]
	for ordinal in 850:
		var reference:=0x20000+ordinal
		var person: Dictionary=world.persons[reference]
		if not Membership.person_valid(person):continue
		if int(person["status_code"])!=3:continue
		var native_field_58:=int(person["native_field_58"])
		if native_field_58<70 or native_field_58>115:continue
		var owner:=int(_person_raw_force(world,person))
		if _force_valid(world,owner) and _ruler(world,owner)==_ruler(world,index):result.append(reference)
	return result


static func rank_candidate_indices(world: RefCounted,index: int,people: Array[int]) -> Array[int]:
	var result: Array[int]=[]
	var minimum:=int(world.forces[_canonical(world,index)]["rank_code"])
	for ordinal in 77:
		var rank: Dictionary=world.definitions.ranks[ordinal]
		var title:=int(rank["title_index"])
		if title==-1 or title<minimum or title>8:continue
		var holder: int=-1
		for person_ordinal in 850:
			var reference:=0x20000+person_ordinal
			var person: Dictionary=world.persons[reference]
			if not Membership.person_valid(person):continue
			var owner: Variant=_person_raw_force(world,person)
			if owner==null or not _force_valid(world,int(owner)):continue
			if _ruler(world,int(owner))!=_ruler(world,index):continue
			if int(person["official_rank_index"])!=ordinal:continue
			holder=reference
			break
		if holder<0 or people.has(holder):result.append(ordinal)
	return result


static func exploration_building_refs(world: RefCounted,source_ref: int) -> Array[int]:
	#46D410/46CEE0 use the selected Building's canonical owner as context.
	#A foreign occupied building is excluded; an empty/unowned one uses
	#its parent City's ownership. Same-ruler buildings always qualify.
	var owner:=_canonical(world,int(world.source_raw_force(source_ref)))
	var result: Array[int]=[]
	for slot in 250:
		var reference:=0x50000+slot if slot<50 else 0x40000+slot-50
		if not world.source_object_valid(reference):continue
		if _force_valid(world,owner) and _source_ruler(world,reference)==_ruler(world,owner):result.append(reference);continue
		var building: Dictionary=world.source_objects[reference]
		var other:=_canonical(world,int(world.source_raw_force(reference)))
		if not (int(building["type_index"])<0 and int(building["durability_raw"])==0) and _force_valid(world,other):continue
		var parent:=int(building["parent_city_object_ref"])
		if _force_valid(world,owner) and _source_ruler(world,parent)==_ruler(world,owner):result.append(reference);continue
		if _force_valid(world,_canonical(world,int(world.source_raw_force(parent)))):continue
		result.append(reference)
	return result


static func foreign_serving_person_refs(world: RefCounted,index: int) -> Array[int]:
	var own_flags:=int(world.forces[_canonical(world,index)]["flags_raw"])
	var result: Array[int]=[]
	for ordinal in 850:
		var reference:=0x20000+ordinal
		var person: Dictionary=world.persons[reference]
		if not Membership.person_valid(person):continue
		if not int(person["status_code"]) in [1,2,3]:continue
		var owner:=_canonical(world,int(_person_raw_force(world,person)))
		if not _force_valid(world,owner):continue
		if _force_hidden(world,owner):continue
		if _ruler(world,owner)==_ruler(world,index):continue
		var target_flags:=int(world.forces[_canonical(world,owner)]["flags_raw"])
		if (own_flags&0x30)!=0 and (target_flags&0x30)!=0:continue
		if force_linked_to(world,index,owner):continue
		result.append(reference)
	return result


static func item_reclaim_person_refs(world: RefCounted,index: int) -> Array[int]:
	#472DB0 item-holding roster; military busy is applied by472C60 consumers.
	#Ruler status0 is never admitted, and no rank/ability/hidden/funds gate
	#is part of this source-person selection.
	var result: Array[int]=[]
	for ordinal in 850:
		var reference:=0x20000+ordinal
		var person: Dictionary=world.persons[reference]
		if not Membership.person_valid(person):continue
		if person["items"].is_empty():continue
		var status:=int(person["status_code"])
		if status in [1,2,3]:
			#44DEE0 active personnel: canonical one-hop Force owner, then
			#441810 source ruler identity equality.
			var owner:=_canonical(world,int(_person_raw_force(world,person)))
			if _force_valid(world,owner) and _ruler(world,owner)==_ruler(world,index):result.append(reference)
		elif status==4:
			#44C080 prisoner: actual holding Military+64 reference, then the
			#Facility/City source ruler must match.
			var location:=int(person["location_military_index"])
			if location<0 or not Membership.military_valid(world.militaries[location]):continue
			var outer:=int(world.militaries[location]["reference_64"])
			if world.source_object_valid(outer) and _source_ruler(world,outer)==_ruler(world,index):result.append(reference)
	return result


static func mobility_building_refs(world: RefCounted,index: int,canonical: bool) -> Array[int]:
	#46CC30/46CCF0 ownership selection, then46CAC0 categories0..6.
	var result: Array[int]=[]
	for slot in 250:
		var reference:=0x50000+slot if slot<50 else 0x40000+slot-50
		if not world.source_object_valid(reference):continue
		var building: Dictionary=world.source_objects[reference]
		var kind:=int(building["type_index"])
		var durability:=int(building["durability_raw"])
		var category: int=world.scenario.FACILITY_CLASSES[kind] if kind>=0 and kind<17 else 11
		if (kind<0 and durability==0) or (durability&0x8000)!=0 or category<0 or category>=7:continue
		if canonical:
			if _source_ruler(world,reference)==_ruler(world,index):result.append(reference)
		elif int(world.source_raw_force(reference))==index:result.append(reference)
	return result
