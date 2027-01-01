class_name San9MapLabels
extends RefCounted
## Original523520/523750/5238B0 labels,524080/524270/5242F0 setters,
## and5236A0/523820/523A50 source-child draw order. No default UI assets.
const Bars=preload("res://scripts/original/map_label_bars.gd")
const Forces=preload("res://scripts/original/force_initialization.gd")
const ActorWorld=preload("res://scripts/original/actor_world.gd")
var actors: RefCounted
var text_layout: RefCounted
var fonts: RefCounted
var bars: RefCounted

func _init(original_actors: RefCounted,original_layout: RefCounted,original_fonts: RefCounted) -> void:
	actors=original_actors
	text_layout=original_layout
	fonts=original_fonts
	bars=Bars.new(actors)

func building_name(state: Dictionary) -> PackedByteArray:
	#52E240 calls52E430, then appends only its original class suffixes.
	var result: PackedByteArray=state["name_bytes"].duplicate()
	var category: int=ActorWorld.CLASSES[int(state["type_index"])]
	if category!=0 and category!=2:result.append_array(str(actors.rules["building_class_label_hex"][category]).hex_decode())
	return result

func unit_name(state: Dictionary) -> PackedByteArray:
	#52F8F0->52EDD0, then66B434 source literal.
	var result: PackedByteArray=state["commander_surname_bytes"].duplicate()
	result.append_array(state["commander_given_name_bytes"])
	result.append_array(str(actors.rules["unit_label_suffix_hex"]).hex_decode())
	return result

func create_building(world: RefCounted,state: Dictionary) -> Dictionary:
	var kind:=int(state["type_index"])
	var identity:=0x160000|(int(state["identity_index"])&65535)
	var result: Dictionary={"kind":"building-small" if kind>=10 else "building-large",
		"size":Vector2i(76,33),"background_word":0x80808000,"text_style":7,
		"name_bytes":building_name(state),"soldiers":int(state["native_field10"]),
		"durability":bars.create(int(state["durability"]),int(state["maximum_durability"]),1,identity),
		"first_marker":-1,"second_marker":-1}
	if kind<10:
		#524080 resolves the actual live source; C8 is raw city+1E0 bit0,
		#11C is the original nine-city switch. Facilities use their own vtable.
		var reference:=int(state["source_ref"])
		var source: Dictionary=world.source_objects[reference]
		var city: bool=int(source["identity_type_code"])==5
		var emperor:=Forces.new().emperor_source(world)
		if int(emperor["error"])!=OK:return emperor
		var emperor_here: bool=reference==int(emperor["source_object_ref"])
		var flag: bool=city and (int(source["flags_raw"])&1)!=0
		var special:=false
		if city:
			for ordinal: Variant in actors.rules["city_label_special_ordinals"]:
				if int(source["identity_index"])==int(ordinal):special=true
		result["size"]=Vector2i(116 if emperor_here else (95 if flag or special else 76),55)
		result["first_marker"]=1245 if flag else (1244 if special else -1)
		result["second_marker"]=1243 if emperor_here else -1
		result["morale"]=bars.create(int(state["native_field14"]) if int(state["native_field10"])>0 else 0,100,0,identity)
	return {"error":OK,"label":result}

func create_unit(world: RefCounted,state: Dictionary,current_force_index: int) -> Dictionary:
	#Current force is the actual46AAD0 caller context, distinct from owner.
	var identity:=0x170000|(int(state["identity_index"])&65535)
	var military: Dictionary=world.militaries[250+int(state["identity_index"])]
	var marker_visible:=ActorWorld._force_valid(world,current_force_index) and (int(military["flags_raw"])&0x10000)!=0
	var flags:=int(state["flags44"])
	var name:=unit_name(state)
	return {"error":OK,"label":{"kind":"unit","size":Vector2i(76,47),"background_word":0x80808000,
		"text_style":7,"name_bytes":name,"name_byte_count":name.size(),"soldiers":int(state["native_field10"]),
		"morale":bars.create(int(state["native_field14"]) if int(state["native_field10"])>0 else 0,100,0,identity),
		"first_marker":1241 if (flags&2)!=0 else (1242 if (flags&4)!=0 else -1),
		"second_marker":1253 if marker_visible else -1}}

static func select(label: Dictionary,selected_value: int) -> void:
	#523A00/523870 only change the original name/number text styles.
	label["text_style"]=6 if selected_value!=0 else 7

func advance(label: Dictionary,amount: int) -> void:
	if label.has("durability"):bars.advance(label["durability"],amount)
	if label.has("morale"):bars.advance(label["morale"],amount)

func _text(raw: PackedByteArray,style: int,position: Vector2i) -> Dictionary:
	var terminated:=raw.duplicate()
	terminated.append(0)
	return {"kind":"text","layout":text_layout.layout_bytes(terminated,1,Vector2i.ZERO,0,style,0x4000|style),"position":position}

static func _marker(graphic: int,position: Vector2i) -> Dictionary:
	return {"kind":"bitmap","graphic_id":graphic,"position":position,"draw_order":0,"mode":0,"effects":0}

func commands(label: Dictionary,origin: Vector2i) -> Array[Dictionary]:
	var result: Array[Dictionary]=[]
	var style:=int(label["text_style"])
	var kind:=str(label["kind"])
	if kind=="building-small":
		result.append_array(bars.commands(label["durability"],origin,0))
		result.append(_text(label["name_bytes"],style,origin+Vector2i(0,17)))
		return result
	result.append(_text((str(actors.rules["label_number_format"])%int(label["soldiers"])).to_ascii_buffer(),style,origin+Vector2i(16,4 if kind=="unit" else 0)))
	if kind=="unit":
		result.append_array(bars.commands(label["morale"],origin+Vector2i(0,20),0))
		result.append(_text(label["name_bytes"],style,origin+Vector2i(0,31)))
		if int(label["first_marker"])>=0:result.append(_marker(int(label["first_marker"]),origin+Vector2i(2,0)))
		#523ABB reloads the stack local saved at523A9B: name Y+31.
		#Ghidra's reused temporary incorrectly reports the earlier bar Y+20.
		if int(label["second_marker"])>=0:result.append(_marker(int(label["second_marker"]),origin+Vector2i(int(label["name_byte_count"])*8,31)))
	else:
		result.append(_text(label["name_bytes"],style,origin+Vector2i(0,39)))
		result.append_array(bars.commands(label["durability"],origin+Vector2i(0,16),0))
		result.append_array(bars.commands(label["morale"],origin+Vector2i(0,29),0))
		if int(label["first_marker"])>=0:result.append(_marker(int(label["first_marker"]),origin+Vector2i(75,17)))
		if int(label["second_marker"])>=0:result.append(_marker(int(label["second_marker"]),origin+Vector2i(96,17)))
	return result

func draw(surface: RefCounted,label: Dictionary,origin: Vector2i,clip: Rect2i,viewport_origin: Vector2i,use_mmx: bool) -> Error:
	#The derived original draw entry draws children only.5B9A30's80808000
	#metadata is not a separate rectangular background in5236A0/523820/523A50.
	for command: Dictionary in commands(label,origin):
		var error: Error
		if command.get("kind","")=="text":
			#427A80 checks its own natural RECT once, then still forwards the
			#original external clip. Outline passes may cross the helper RECT.
			var natural:=Rect2i(command["position"]-viewport_origin,command["layout"]["size"])
			if not natural.intersection(clip).has_area():continue
			error=text_layout.draw(surface,command["layout"],fonts,actors.bitmap_data,command["position"]-viewport_origin,clip,use_mmx)
		else:error=actors.draw_command(surface,command,clip,viewport_origin,use_mmx)
		if error!=OK:return error
	return OK
