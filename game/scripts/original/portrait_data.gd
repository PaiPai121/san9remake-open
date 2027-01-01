class_name San9PortraitData
extends RefCounted
## Native423950 small portraits: actual FaceS/FacSPK records and P_Face CLUT.
## Native422DC0 clones indices/palette before key0 draw; no PNG/default face.
var rules: Dictionary = {}
var _bitmaps
var _cache: Dictionary = {}
var _order: Array[String] = []


func load_original(bitmaps) -> Error:
	var parsed: Variant=JSON.parse_string(FileAccess.get_file_as_string("res://assets/original/art/scenario-ui-rules.json"))
	if not parsed is Dictionary or not parsed.has("small_portraits"):
		return ERR_FILE_UNRECOGNIZED
	rules=parsed["small_portraits"]
	_bitmaps=bitmaps
	_cache.clear()
	_order.clear()
	return OK


func native_bank(portrait_id: int,requested_bank: int,global_1232484: int,global_1232480: int) -> int:
	assert(requested_bank==0 or requested_bank==1)
	#422F40 explicit original globals; their field meaning is not inferred.
	if global_1232484!=9:return requested_bank
	if global_1232480==27 and portrait_id==566:return 1
	if global_1232480==22 and portrait_id>=1 and portrait_id<=36:
		var selector: PackedByteArray=String(rules["force_bank_selector"]["bytes_hex"]).hex_decode()
		if selector[portrait_id-1]==0:return 1
	return requested_bank


func small_portrait(portrait_id: int,requested_bank: int,global_1232484: int,global_1232480: int) -> Dictionary:
	var bank: int=native_bank(portrait_id,requested_bank,global_1232484,global_1232480)
	var member: String=rules["pk_member"] if portrait_id>=786 else rules["regular_member"]
	var index: int=portrait_id-786 if portrait_id>=786 else portrait_id
	var source_index: int=index
	var count: int=rules["source_members"][member]["image_count"]
	if index<0 or index>=count:
		index=0 #4234E0 retries source record0 of this same file.
	var key: String=member+":"+str(index)+":"+str(bank)
	if _cache.has(key):
		_order.erase(key)
		_order.append(key)
	else:
		var image: Dictionary=_bitmaps.read_indexed_image(member,index)
		var render_quads: PackedByteArray=_bitmaps.palette_quads("P_Face.s9",bank).duplicate()
		var quads:=render_quads.duplicate()
		#5BC210 swaps source lanes0/2 and sets F8/A0. The portrait path
		#does not call427A30's additional swap used by font special icons.
		#Quantization changes which full32bit entries equal native key0.
		for entry in range(256):
			var first: int=quads[entry*4]
			quads[entry*4]=quads[entry*4+2]&248
			quads[entry*4+1]&=248
			quads[entry*4+2]=first&248
			quads[entry*4+3]=0
			# The original clone is BGR, while the port's surface takes RGB.
			render_quads[entry*4]=quads[entry*4+2]
			render_quads[entry*4+1]=quads[entry*4+1]
			render_quads[entry*4+2]=quads[entry*4]
			render_quads[entry*4+3]=0
		_cache[key]={"image":image,"quads":quads,"render_quads":render_quads,"member":member,"image_index":index,"bank":bank}
		_order.append(key)
		if _order.size()>16:
			_cache.erase(_order.pop_front())
	var output: Dictionary=_cache[key].duplicate()
	output["requested_portrait_id"]=portrait_id
	output["requested_source_index"]=source_index
	output["original_fallback"]=index!=source_index
	output["source"]=rules["source_members"][member]
	return output


func draw_small(surface,portrait_id: int,requested_bank: int,global_1232484: int,global_1232480: int,
		position: Vector2i,clip: Rect2i) -> void:
	var portrait:=small_portrait(portrait_id,requested_bank,global_1232484,global_1232480)
	var image: Dictionary=portrait["image"]
	var area:=Rect2i(position,Vector2i(image["width"],image["height"])).intersection(clip)
	if not area.has_area():return
	var delta:=area.position-position
	var stride: int=image["stride"]
	var begin: int=delta.y*stride+delta.x
	var end: int=begin+(area.size.y-1)*stride+area.size.x
	#422DC0→5B9C60 returns cloned8bpp mode0, no alpha draw branch.
	surface.blit_native(image["pixels"].slice(begin,end),stride,area.size,portrait["render_quads"],area.position,0,0)
