class_name San9MainmapTooltip
extends RefCounted
## Original5250A0/525140/5251F0 primitives and all three source info groups.
##52B560 no-current-force lifecycle; active-Force full UI remains gated.
const Calc=preload("res://scripts/original/san_calc.gd")
const Indexed=preload("res://scripts/original/indexed_bitmap.gd")
const Crop=preload("res://scripts/original/startup_data.gd")
const Placement=preload("res://scripts/original/mainmap_input.gd")
const Forces=preload("res://scripts/original/force_initialization.gd")
const Labels=preload("res://scripts/original/map_labels.gd")
const ActorWorld=preload("res://scripts/original/actor_world.gd")
const Entities=preload("res://scripts/original/selection_entity_data.gd")
var layouts: RefCounted
var fonts: RefCounted
var bitmaps: RefCounted
var _status_labels: Array=[]
var _unit_rules: Dictionary={}
var hover_owner_slot: int=-1 #SmallUI+3588, mapped to the real1100-slot cache.
var hover_force_valid: bool=false #SmallUI+358C is validity, not Force identity.
var hover_components: Array=[]

func _init(original_layouts: RefCounted,original_fonts: RefCounted,original_bitmaps: RefCounted) -> void:
	layouts=original_layouts
	fonts=original_fonts
	bitmaps=original_bitmaps

static func _string_metrics(raw: PackedByteArray) -> Dictionary:
	#5BBB40 counts bytes, including CR/TAB, and skips ESC through b/s/u/m.
	#5BBBA0 independently counts every LF and starts at one even for empty.
	var rows:=1
	var end:=0
	while end<raw.size() and raw[end]!=0:
		if raw[end]==10:rows+=1
		end+=1
	if end==raw.size():return {"error":ERR_INVALID_DATA}
	var column:=0
	var maximum:=0
	var cursor:=0
	while cursor<end:
		if raw[cursor]==10:
			maximum=maxi(maximum,column)
			column=0
		elif raw[cursor]==27:
			while cursor<end and not raw[cursor] in [98,115,117,109]:cursor+=1
			if cursor==end:return {"error":ERR_INVALID_DATA}
		else:column+=1
		cursor+=1
	return {"error":OK,"columns":maxi(maximum,column),"rows":rows}

func text_component(raw: PackedByteArray,extent: Vector2i,style: int,alignment: int) -> Dictionary:
	var metrics:=_string_metrics(raw)
	if int(metrics["error"])!=OK:return metrics
	#All525140/5251F0 calls explicitly use font1.4276C0(font1)=4.
	var height: int=layouts.metadata["font_sizes"]["values"][1]
	var width:=Calc.i32(int(metrics["columns"])*int(height/2))
	var x:=0
	if alignment==2:x=int(Calc.i32(extent.x-width)/2)
	elif alignment==0 or alignment==3:x=4 if extent.x>4 else 0
	elif alignment==1:
		var occupied:=Calc.i32(width+4)
		x=Calc.i32(extent.x-occupied) if occupied<extent.x else 0
	var y:=int(Calc.i32(extent.y-Calc.i32(int(metrics["rows"])*height))/2)
	if alignment==3:y=4 if extent.y>=height+4 else 0
	#4274D0 starts with flags0;5BA1D0 installs the requested style before
	#layout.5BA350(0) then updates only unprotected original cache words.
	var text: Dictionary=layouts.layout_bytes(raw,1,Vector2i(x,y),0,style,style)
	if not str(text["error"]).is_empty():return {"error":ERR_INVALID_DATA}
	for command: Dictionary in text["commands"]:
		var flags:=int(command["flags"])
		if (flags&0x60)==0:
			if (flags&0x8000)==0:command["flags"]=0x4000|style
		elif (flags&0x20)==0:command["flags"]=(flags&0xe0ff)|0x4000
	#427770 restores the original fixed signed16 box after5BB7D0 layout.
	var size:=Vector2i(Calc.i16(extent.x),Calc.i16(extent.y))
	text["size"]=size
	return {"error":OK,"component":{"kind":"text","layout":text,"size":size,
		"margins":Vector2i(x,y),"font_enum":1,"style":style,"alignment":alignment}}

func draw_text(surface: RefCounted,component: Dictionary,position: Vector2i,clip: Rect2i,use_mmx: bool) -> Error:
	#427A80 only uses its ownRECT as an early rejection; outline passes
	#still receive the original external clip through5BB310/5BACC0.
	if not Rect2i(position,component["size"]).intersects(clip):return OK
	return layouts.draw(surface,component["layout"],fonts,bitmaps,position,clip,use_mmx)

func background_component(extent: Vector2i,first_graphic: int,edge_trim: Vector2i=Vector2i.ZERO) -> Dictionary:
	#41C5C0 sets+5C/+60=0. Patrol41C520(style0) sets8/8;41BEF0
	#trims the source side of each edge/corner before destination placement.
	var size:=Vector2i(Calc.i16(extent.x),Calc.i16(extent.y))
	if size.x<=0 or size.y<=0:return {"error":OK,"component":{"kind":"background","size":size,"bitmap":null}}
	var sources: Array[Dictionary]=[]
	var bindings: Array[Dictionary]=[]
	for ordinal in 9:
		var binding: Dictionary=bitmaps.resource_ref(first_graphic+ordinal)
		if binding.is_empty():return {"error":ERR_DOES_NOT_EXIST,"graphic_id":first_graphic+ordinal}
		var image: Dictionary=bitmaps.read_indexed_image(binding["member"],int(binding["image_index"]))
		if image.is_empty():return {"error":ERR_FILE_CORRUPT}
		var crop:=Crop.request_rect(first_graphic+ordinal,int(binding["descriptor_u32"]),Vector2i(image["width"],image["height"]))
		if ordinal in [0,3,6]:crop.position.x+=edge_trim.x;crop.size.x-=edge_trim.x
		elif ordinal in [2,5,8]:crop.size.x-=edge_trim.x
		if ordinal in [0,1,2]:crop.position.y+=edge_trim.y;crop.size.y-=edge_trim.y
		elif ordinal in [6,7,8]:crop.size.y-=edge_trim.y
		sources.append({"image":image,"crop":crop})
		bindings.append(binding)
	#41BEF0 ->5BED00(8,width,height,0,1), then5BEB00(0): top-down.
	var bitmap:=Indexed.new(size,true)
	var source: Dictionary=sources[4]
	var crop: Rect2i=source["crop"]
	#41BF7B center tiles cover the entire target, before all edge pieces.
	for y in range(0,size.y,crop.size.y):
		for x in range(0,size.x,crop.size.x):_copy_background(bitmap,source,Vector2i(x,y))
	#41C056/41C0F1: complete top and bottom strips; then41C1A1/248
	#left and right strips. Do not reduce these to an inferred inner region.
	for ordinal: int in [1,7]:
		source=sources[ordinal]
		crop=source["crop"]
		var y:=0 if ordinal==1 else size.y-crop.size.y
		for x in range(0,size.x,crop.size.x):_copy_background(bitmap,source,Vector2i(x,y))
	for ordinal: int in [3,5]:
		source=sources[ordinal]
		crop=source["crop"]
		var x:=0 if ordinal==3 else size.x-crop.size.x
		for y in range(0,size.y,crop.size.y):_copy_background(bitmap,source,Vector2i(x,y))
	#41C2FA/348/39F/3F4 draw TL,TR,BL,BR in that original order.
	for ordinal: int in [0,2,6,8]:
		source=sources[ordinal]
		crop=source["crop"]
		var position:=Vector2i(size.x-crop.size.x if ordinal==2 or ordinal==8 else 0,
			size.y-crop.size.y if ordinal>=6 else 0)
		_copy_background(bitmap,source,position)
	#41C456 ->5BC380 clones the last actual source palette (bottom-right).
	var last: Dictionary=bindings[8]
	bitmap.clone_original_palette(bitmaps.palette_quads(last["member"],int(last["palette_index"])))
	return {"error":OK,"component":{"kind":"background","size":size,"bitmap":bitmap,
		"mode_word":0x40,"source_bindings":bindings}}

static func _copy_background(bitmap: RefCounted,source: Dictionary,position: Vector2i) -> void:
	#Native5BD2D0 clips source copy at the destination DIB, including
	#negative corner destinations when a requested frame is smaller than caps.
	var crop: Rect2i=source["crop"]
	var area:=Rect2i(position,crop.size).intersection(Rect2i(Vector2i.ZERO,bitmap.size))
	if not area.has_area():return
	bitmap.copy_original(source["image"],Rect2i(crop.position+area.position-position,area.size),area.position)

func draw_background(surface: RefCounted,component: Dictionary,position: Vector2i,clip: Rect2i) -> Error:
	if component["bitmap"]==null:return OK
	#41C480 adopts its nested DIB drawable and sets mode40; this is the
	#EXE DIB palette-alpha path, separately from cachedKBMP DLL blending.
	return component["bitmap"].draw(surface,position,clip,0x40,false)

func separator_component(width: int) -> Dictionary:
	#5252A0 ->5BDD50(425) ->5C30F0 tiles the real8x4 source across
	#the requested DIB. The caller uses128; no scaling or replacement line.
	var binding: Dictionary=bitmaps.resource_ref(425)
	if binding.is_empty():return {"error":ERR_DOES_NOT_EXIST}
	var image: Dictionary=bitmaps.read_indexed_image(binding["member"],int(binding["image_index"]))
	if image.is_empty():return {"error":ERR_FILE_CORRUPT}
	var size:=Vector2i(Calc.i16(width),int(image["height"]))
	if size.x<=0:return {"error":ERR_INVALID_DATA}
	var bitmap:=Indexed.new(size,true)
	var source: Dictionary={"image":image,"crop":Rect2i(0,0,int(image["width"]),int(image["height"]))}
	for x in range(0,size.x,int(image["width"])):_copy_background(bitmap,source,Vector2i(x,0))
	bitmap.clone_original_palette(bitmaps.palette_quads(binding["member"],int(binding["palette_index"])))
	return {"error":OK,"component":{"kind":"separator","size":size,"bitmap":bitmap,
		"mode_word":0x40,"source_bindings":[binding]}}

static func _nul(raw: PackedByteArray) -> PackedByteArray:
	var result:=raw.duplicate()
	if result.find(0)<0:result.append(0)
	return result

static func _register_component(components: Array,component: Dictionary,position: Vector2i,order: int) -> void:
	#5250A0/525140/5251F0/5252A0 preserve creation order.5B6A20 later
	#inserts each into the active UI list after existing equal draw orders.
	component["position"]=position
	component["draw_order"]=order
	component["group_flags"]=0x400
	components.append(component)

func city_components(world: RefCounted,actors: RefCounted,state: Dictionary,point: Vector2i,
		current_force_valid: bool,texts: RefCounted,formatter: RefCounted,ui_force_index: int=-1) -> Dictionary:
	return _building_components(world,actors,state,point,current_force_valid,texts,formatter,false,ui_force_index)

func facility_components(world: RefCounted,actors: RefCounted,state: Dictionary,point: Vector2i,
		current_force_valid: bool,texts: RefCounted,formatter: RefCounted,ui_force_index: int=-1) -> Dictionary:
	return _building_components(world,actors,state,point,current_force_valid,texts,formatter,true,ui_force_index)

func _building_components(world: RefCounted,actors: RefCounted,state: Dictionary,point: Vector2i,
		current_force_valid: bool,texts: RefCounted,formatter: RefCounted,facility: bool,ui_force_index: int) -> Dictionary:
	#UI+1360 is its actual Force pointer, distinct from Clock's turn head.
	if current_force_valid and not ActorWorld._force_valid(world,ui_force_index):return {"error":ERR_UNAVAILABLE,"field":"Actual valid SmallUI+1360 Force identity"}
	var identity:=int(state["identity_index"])
	var city: Dictionary=world.source_objects[int(state["source_ref"])]
	var components: Array=[]
	var extent:=Vector2i(160,316 if current_force_valid and not facility else 248)
	var placed:=Placement.tooltip_placement(point,extent)
	point=placed["position"] #Native caller ignores the helper's BOOL result.
	var first:=398 if (int(state["render_flags"])&0x10)!=0 else 407 #524F80.
	var canonical:=ActorWorld._canonical_force(world,world.source_raw_force(int(state["source_ref"]))) if current_force_valid else -1
	if ActorWorld._force_valid(world,canonical):
		first=398 if canonical==ui_force_index else (407 if Entities._force_relation_bucket(world,canonical,ui_force_index)<2 else 416) #5273E0.
	var background:=background_component(extent,first)
	if int(background["error"])!=OK:return background
	_register_component(components,background["component"],point,6)
	_register_component(components,{"kind":"flag","color":int(state["flag_color"]),
		"emblem":int(state["flag_emblem"]),"frame":22},point+Vector2i(-13,12),7)
	#Both528110 and528D60 call52E880->52E240, including the original
	#class suffix for facilities; their fixed name boxes differ32/48.
	var name:=text_component(_nul(Labels.new(actors,layouts,fonts).building_name(state)),Vector2i(48 if facility else 32,24),7,2)
	if int(name["error"])!=OK:return name
	_register_component(components,name["component"],point+Vector2i(64,24),8)
	#City vC8=43B2B0 reads live flags+1E0 bit0; v11C=43B200 is the
	#same original nine-city switch already recovered for map labels.
	if not facility:
		var flag: bool=(int(city["flags_raw"])&1)!=0
		var special:=false
		for ordinal: Variant in actors.rules["city_label_special_ordinals"]:
			if identity==int(ordinal):special=true
		if flag or special:
			_register_component(components,{"kind":"cached","graphic_id":1245 if flag else 1244,"mode_word":0},point+Vector2i(102,26),6)
		var emperor:=Forces.new().emperor_source(world)
		if int(emperor["error"])!=OK:return emperor
		if int(emperor["source_object_ref"])==int(city["object_ref"]):
			_register_component(components,{"kind":"cached","graphic_id":1243,"mode_word":0},point+Vector2i(124,26),6)
	if _status_labels.is_empty():
		var schema: Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://assets/original/scenarios/schema.json"))
		_status_labels=schema["military_status_labels"]
	var status:=int(state["status_raw30"])
	if status==1 and (int(state["render_flags"])&2)!=0:status=2 #52EE00.
	if status<0 or status>=_status_labels.size():return {"error":ERR_INVALID_DATA,"field":"568240 status enum"}
	var morale:=PackedByteArray()
	if int(state["native_field10"])>0:morale=("%3d/%3d"%[int(state["native_field14"]),100]).to_ascii_buffer()
	else:
		var record: PackedByteArray=formatter.column_metadata("city",45)
		for unused in int(record[8]):morale.append(45) #446850→446510 source'-'.
	var commander: PackedByteArray=state["commander_surname_bytes"].duplicate()
	commander.append_array(state["commander_given_name_bytes"]) #52EDD0.
	var values: Array=[str(_status_labels[status]["raw_hex"]).hex_decode(),state["owner_leader_name_bytes"],commander,
		("%4d/%4d"%[int(state["durability"]),int(state["maximum_durability"])]).to_ascii_buffer(),morale,
		str(int(state["native_field10"])).to_ascii_buffer(),
		("%3d/%3d"%[int(state["main_member_count"]),int(state["person_count"])]).to_ascii_buffer()]
	var columns: Array[int]=[4,24,40,55,45,29,34]
	if current_force_valid:
		var entities:=Entities.new()
		var error:=entities.load_original(texts)
		if error!=OK:return {"error":error}
		var context: Dictionary={"mode_global":world.head_mode_raw,"age_date_raw":world.calendar.date_raw}
		if canonical==ui_force_index:
			#439B80 aliases22/25 to the same437490 raw-owner name getter.
			var owner_name: Dictionary=entities.value_bytes(world,"city",int(state["source_ref"]),25,context)
			if not owner_name["resolved"]:return {"error":ERR_UNAVAILABLE,"field":"437490 raw-owner ruler name"}
			columns[1]=22
			values[1]=owner_name["raw"]
		#436D60→436CC0 copies only embedded Military+84, then46F330
		#filters with472D30: actualPerson.flags_E8 bit12 must be clear.
		var available:=0
		for person_ref: int in world.militaries[int(city["military_index"])]["members_main"]:
			if (int(world.persons[person_ref]["flags_raw"])&0x1000)==0:available+=1
		values[6]="%3d/%3d"%[available,int(state["person_count"])]
		values[6]=str(values[6]).to_ascii_buffer()
		if not facility:
			var funds: Dictionary=entities.value_bytes(world,"city",int(state["source_ref"]),50,context)
			if not funds["resolved"]:return {"error":ERR_UNAVAILABLE,"field":"439B80 city column50"}
			columns.insert(3,50);values.insert(3,funds["raw"])
			columns.insert(4,51);values.insert(4,("%4d/%4d"%[int(city["native_field_1cc"]),int(city["native_field_1d4"])]).to_ascii_buffer())
			columns.insert(5,53);values.insert(5,("%4d/%4d"%[int(city["native_field_1d0"]),int(city["native_field_1d8"])]).to_ascii_buffer())
	for row in columns.size():
		var metadata: PackedByteArray=formatter.column_metadata("city",columns[row])
		var label: Dictionary=texts.literal_message(metadata.decode_u32(4)) #4469C0→566ED0.
		if not label["resolved"]:return {"error":ERR_INVALID_DATA,"field":"Original city column label"}
		var left:=text_component(label["display_bytes"],Vector2i(32,24),14,2)
		var value:=text_component(_nul(values[row]),Vector2i(80,24),7,2 if row<3 else 1)
		var separator:=separator_component(128)
		for result: Dictionary in [left,value,separator]:
			if int(result["error"])!=OK:return result
		_register_component(components,left["component"],point+Vector2i(16,64+row*24),8)
		_register_component(components,value["component"],point+Vector2i(64,64+row*24),8)
		_register_component(components,separator["component"],point+Vector2i(16,86+row*24),8)
	return {"error":OK,"created":true,"components":components,"source_entry":0x528d60 if facility else 0x528110,"current_force_valid":current_force_valid}

func _load_unit_rules() -> Error:
	if not _unit_rules.is_empty():return OK
	var value: Variant=JSON.parse_string(FileAccess.get_file_as_string("res://assets/original/map/tooltip-rules.json"))
	if not value is Dictionary:return ERR_FILE_UNRECOGNIZED
	_unit_rules=value
	return OK

func unit_column_metadata(column: int) -> PackedByteArray:
	return str(_unit_rules["unit_columns"][str(column)]["raw_hex"]).hex_decode()

func unit_definition_name(index: int,texts: RefCounted) -> Dictionary:
	var error:=_load_unit_rules()
	if error!=OK:return {"error":error}
	if index<0 or index>=28:return {"error":OK,"raw":PackedByteArray([0])}
	for ordinal: Variant in _unit_rules["definition_alias_ordinals"]:
		if index==int(ordinal):return {"error":OK,"raw":str(_unit_rules["definition_alias_bytes_hex"]).hex_decode()}
	#448AF0 calls567F80, whose actual binding is14F3+3*ordinal/type19.
	var binding: Dictionary=_unit_rules["definition_name_binding"]
	var name: Dictionary=texts.literal_message(int(binding["base_message_id"])+index*int(binding["stride"]))
	return {"error":OK,"raw":name["display_bytes"]} if name["resolved"] else {"error":ERR_UNAVAILABLE}

func unit_components(world: RefCounted,actors: RefCounted,state: Dictionary,point: Vector2i,
		current_force_valid: bool,texts: RefCounted,ui_force_index: int=-1) -> Dictionary:
	var error:=_load_unit_rules()
	if error!=OK:return {"error":error}
	if current_force_valid and not ActorWorld._force_valid(world,ui_force_index):return {"error":ERR_UNAVAILABLE,"field":"Actual valid SmallUI+1360 Force identity"}
	var military: Dictionary=world.militaries[250+int(state["identity_index"])]
	var canonical:=ActorWorld._canonical_force(world,int(military["owner_force_index"])) if current_force_valid else -1
	var first:=398 if (int(state["render_flags"])&0x10)!=0 else 407
	if ActorWorld._force_valid(world,canonical):first=398 if canonical==ui_force_index else (407 if Entities._force_relation_bucket(world,canonical,ui_force_index)<2 else 416)
	point=Placement.tooltip_placement(point,Vector2i(160,240))["position"]
	var background:=background_component(Vector2i(160,240),first)
	if int(background["error"])!=OK:return background
	var components: Array=[]
	_register_component(components,background["component"],point,6)
	_register_component(components,{"kind":"flag","color":int(state["flag_color"]),"emblem":int(state["flag_emblem"]),"frame":22},point+Vector2i(-13,12),7)
	var name:=text_component(_nul(Labels.new(actors,layouts,fonts).unit_name(state)),Vector2i(80,24),7,0)
	if int(name["error"])!=OK:return name
	_register_component(components,name["component"],point+Vector2i(64,24),8)
	if _status_labels.is_empty():
		var schema: Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://assets/original/scenarios/schema.json"))
		_status_labels=schema["military_status_labels"]
	var status:=int(state["status_raw30"])
	if status==1 and (int(state["render_flags"])&2)!=0:status=2
	var owner_name: PackedByteArray=state["owner_leader_name_bytes"]
	var owner_column:=33
	if current_force_valid and canonical==ui_force_index:
		#463480 case1F reads v34 raw Force, then43E550 own leader name;
		#the already restored Force Entity column4 uses that same getter.
		var entities:=Entities.new()
		error=entities.load_original(texts)
		if error!=OK:return {"error":error}
		var value: Dictionary=entities.value_bytes(world,"force",int(military["owner_force_index"]),4,{"mode_global":world.head_mode_raw,"age_date_raw":world.calendar.date_raw})
		if not value["resolved"]:return {"error":ERR_UNAVAILABLE,"field":"463480 column31 raw-force name"}
		owner_name=value["raw"]
		owner_column=31
	var morale:=PackedByteArray()
	if int(state["native_field10"])>0:morale=("%3d/%3d"%[int(state["native_field14"]),100]).to_ascii_buffer()
	else:
		var metadata:=unit_column_metadata(18)
		for unused in int(metadata[8]):morale.append(45)
	var definition:=int(state["effective_formation_index"])
	var displayed:=unit_definition_name(definition,texts)
	if int(displayed["error"])!=OK:return displayed
	var columns: Array[int]=[15,owner_column,26,12,18,41 if definition>=20 and definition<=26 else 42,29]
	var values: Array=[str(_status_labels[status]["raw_hex"]).hex_decode(),owner_name,state["source_building_name_bytes"],str(int(state["native_field10"])).to_ascii_buffer(),morale,displayed["raw"],str(int(state["member_count"])).to_ascii_buffer()]
	for row in columns.size():
		var metadata:=unit_column_metadata(columns[row])
		var label: Dictionary=texts.literal_message(metadata.decode_u32(4))
		if not label["resolved"]:return {"error":ERR_UNAVAILABLE,"field":"Original Unit column label"}
		var left:=text_component(label["display_bytes"],Vector2i(32,24),14,2)
		var value:=text_component(_nul(values[row]),Vector2i(80,24),7,2 if row<3 or row==5 else 1)
		var separator:=separator_component(128)
		for result: Dictionary in [left,value,separator]:
			if int(result["error"])!=OK:return result
		_register_component(components,left["component"],point+Vector2i(16,64+row*24),8)
		_register_component(components,value["component"],point+Vector2i(64,64+row*24),8)
		_register_component(components,separator["component"],point+Vector2i(16,86+row*24),8)
	return {"error":OK,"created":true,"components":components,"source_entry":0x5295d0,"current_force_valid":current_force_valid}

func update_hover(world: RefCounted,actors: RefCounted,registry: RefCounted,input: RefCounted,
		hud: RefCounted,point: Vector2i,owner_slot: int,owner_type: int,current_force_valid: bool,
		texts: RefCounted,formatter: RefCounted,ui_force_index: int=-1) -> Dictionary:
	#52B560 compares only the cache pointer and current-force validity.
	#Moving over the UI while the same cache remains picked is an early
	#return too; the new screen point alone does not rebuild this group.
	if owner_slot==hover_owner_slot and current_force_valid==hover_force_valid:
		return {"error":OK,"changed":false,"redraw":false}
	#The valid-Force query requires the caller's real52C280 list domain.
	#refresh_force alone is only525DA0; it does not prepare the16 row/scroll
	#controls or52BF20's panel endpoint. Do not silently rebuild them here.
	if owner_slot!=-1 and current_force_valid:
		if ui_force_index!=29 and not(ui_force_index==5 and world.scenario.source_metadata["sha256"]=="5aa2f94bf2ccc2bb11d4d33281397ca98da13bd6a1eec1d84bd73edf6dc29609"):return {"error":ERR_UNAVAILABLE,"field":"52B560 other-Force full UI lifecycle"}
		if int(hud.force_building_force_index)!=ui_force_index or not hud.force_panel_visible:
			return {"error":ERR_UNAVAILABLE,"field":"52C280 active Force building-list/panel state"}
	var next: Array=[]
	var selected:=owner_slot
	var redraw:=false
	if owner_slot!=-1:
		#524A10 removes the old400 group before5B9640. This service owns
		#that group; HUD.source_visuals contains the remaining real UI list.
		var hit: Dictionary=input.query_ui_point(hud.source_visuals(),point)
		if int(hit["error"])!=OK:return hit
		if not hit["visual"].is_empty():selected=-1
		else:
			var state: Dictionary=registry.slots[owner_slot]["state"]
			var made: Dictionary={"error":OK,"components":[]}
			if owner_type==22:
				var kind:=int(state["type_index"])
				if kind==0:made=city_components(world,actors,state,point,current_force_valid,texts,formatter,ui_force_index)
				elif kind>=1 and kind<=9:made=facility_components(world,actors,state,point,current_force_valid,texts,formatter,ui_force_index)
			elif owner_type==23:made=unit_components(world,actors,state,point,current_force_valid,texts,ui_force_index)
			if int(made["error"])!=OK:return made
			next=made["components"]
			redraw=true #52B670→5B88C0 dirty fullRECT;5B86E0 unfreezes.
	#Unavailable branches above leave the service untouched. A source
	#transition is committed only when its actual dependencies are present.
	hover_components=next
	hover_owner_slot=selected
	hover_force_valid=current_force_valid
	var error: Error=registry.select_slot(selected) #525AE0→51C8B0/533960.
	return {"error":error,"changed":true,"redraw":redraw}

func hit_visuals(actors: RefCounted) -> Dictionary:
	#Only flag/cached icons can hit in this original info group. Text,
	#frame and separator DIBs have graphicFFFFFFFF and5B9AA0 returnsfalse.
	#These headers reconstruct just the original v28 operands, not art.
	var visuals: Array=[]
	for index in hover_components.size():
		var component: Dictionary=hover_components[index]
		var kind:=str(component["kind"])
		if kind in ["text","background","separator"]:continue
		var header:=PackedByteArray();header.resize(0x44)
		var type: int
		if kind=="flag":
			type=0x6001c0
			var rules: Dictionary=actors.rules["flag_rules"]
			var graphic:=int(rules["body_graphic_base"])+int(component["color"])
			var binding: Dictionary=actors.resource_ref(graphic)
			if binding.is_empty():return {"error":ERR_DOES_NOT_EXIST,"graphic_id":graphic}
			var image: Dictionary=bitmaps.image_info(binding["member"],int(binding["image_index"]))
			header.encode_u16(4,int(rules["map_bitmap_size"][0]));header.encode_u16(6,int(rules["map_bitmap_size"][1]))
			header.encode_u32(12,graphic)
			header.encode_u16(0x38,8);header.encode_u16(0x3a,4)
			header.encode_u16(0x3c,int(component["frame"])/4);header.encode_u16(0x3e,int(component["frame"])%4)
			header.encode_u16(0x40,int(image["height"])/8);header.encode_u16(0x42,int(image["width"])/4)
		elif kind=="cached":
			type=0x6254dc
			var graphic:=int(component["graphic_id"])
			var binding: Dictionary=actors.resource_ref(graphic)
			if binding.is_empty():return {"error":ERR_DOES_NOT_EXIST,"graphic_id":graphic}
			var image: Dictionary=bitmaps.image_info(binding["member"],int(binding["image_index"]))
			var crop:=Crop.request_rect(graphic,int(binding["descriptor_u32"]),Vector2i(image["width"],image["height"]))
			header.encode_u16(4,crop.size.x);header.encode_u16(6,crop.size.y);header.encode_u32(12,graphic)
		else:return {"error":ERR_UNAVAILABLE,"field":"Original tooltip UI hit primitive","kind":kind}
		header.encode_u32(0,type);header.encode_u32(8,0xffffffff);header.encode_u32(0x10,1)
		var point: Vector2i=component["position"]
		visuals.append({"wrapper_vtable":"0x6257b0","drawable_vtable":"0x%x"%type,"field_24":1,
			"source_drawable_header_hex":header.hex_encode(),"position":[point.x,point.y],
			"order":int(component["draw_order"]),"aux_flags":0x400,"original_type_code":0,
			"command_id":-1,"source_sequence":"tooltip/"+str(index),"tooltip_component_index":index})
	return {"error":OK,"visuals":visuals}

func draw_components(surface: RefCounted,components: Array,clip: Rect2i,use_mmx: bool,actors: RefCounted) -> Error:
	var ordered: Array=[]
	for component: Dictionary in components:
		var at:=ordered.size()
		while at>0 and int(ordered[at-1]["draw_order"])>int(component["draw_order"]):at-=1
		ordered.insert(at,component)
	for component: Dictionary in ordered:
		var error: Error
		var position: Vector2i=component["position"]
		match str(component["kind"]):
			"text":error=draw_text(surface,component,position,clip,use_mmx)
			"background","separator":error=draw_background(surface,component,position,clip)
			"flag":
				error=OK
				for command: Dictionary in actors.flag_frame_components(component["color"],component["emblem"],component["frame"],position,component["draw_order"]):
					error=actors.draw_command(surface,command,clip,Vector2i.ZERO,use_mmx)
					if error!=OK:return error
			"cached":error=actors.draw_command(surface,{"graphic_id":component["graphic_id"],"mode":0,"effects":0,"position":position,"draw_order":component["draw_order"]},clip,Vector2i.ZERO,use_mmx)
			_:return ERR_UNAVAILABLE
		if error!=OK:return error
	return OK
