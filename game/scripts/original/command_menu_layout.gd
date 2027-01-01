class_name San9CommandMenuLayout
extends RefCounted
##Original417630/4C9270→417760 and417BA0. Geometry only, no Doc selection.
var _data: RefCounted

func _init(source_data: RefCounted) -> void:
	_data=source_data

func place_main(point: Vector2i,operation_code: int,bounds: Rect2i) -> Dictionary:
	var operation: Dictionary=_data.operation(operation_code)
	if operation.is_empty():return {"error":ERR_INVALID_PARAMETER}
	var categories: Array=[]
	var content_size:=Vector2i.ZERO
	for item: Dictionary in operation["category_records"]:
		#This package's six operation tables contain only source kind0.
		var category: Dictionary=_data.category(item["category_key"])
		var kind:=str(int(category["field_00_raw"]))
		if not _data.rules["button_skins"].has(kind) or int(category["field_04_raw"])!=0:return {"error":ERR_UNAVAILABLE}
		var raw_size: Array=_data.rules["button_skins"][kind]["size"]
		var size:=Vector2i(raw_size[0],raw_size[1])
		categories.append({"size":size,"local_position":Vector2i(0,content_size.y)})
		content_size.x=maxi(content_size.x,size.x)
		content_size.y+=size.y
	var source_layout: PackedByteArray=_data.layout(operation["layout_key"])
	var padding:=Vector2i(source_layout.decode_s32(8),source_layout.decode_s32(12))
	var extent:=content_size+padding*2
	#4C9270 uses a local expanded size for placement; the caller's actual
	#frame extent remains unchanged. The reserved278 is not bitmap height.
	var reserved_extent:=Vector2i(extent.x,maxi(extent.y,0x116))
	var limited_bounds:=Rect2i(Vector2i(maxi(bounds.position.x,0x10c),bounds.position.y),Vector2i.ZERO)
	limited_bounds.size=bounds.end-limited_bounds.position
	var origin:=point-padding-Vector2i(2,2)
	var constrained:=_constrain(origin,reserved_extent,limited_bounds)
	origin=constrained["position"]
	for category: Dictionary in categories:category["position"]=origin+padding+category["local_position"]
	return {"error":OK,"fits":constrained["fits"],"position":origin,"frame_size":extent,
		"reserved_size":reserved_extent,"content_size":content_size,"content_position":origin+padding,"categories":categories}

func _constrain(position: Vector2i,size: Vector2i,bounds: Rect2i) -> Dictionary:
	#417760 keeps the input unchanged when it cannot fit; it never shrinks.
	if size.x>bounds.size.x or size.y>bounds.size.y:return {"fits":false,"position":position}
	if position.x<bounds.position.x:position.x=bounds.position.x
	if position.x+size.x>bounds.end.x:position.x=bounds.end.x-size.x
	if position.y<bounds.position.y:position.y=bounds.position.y
	if position.y+size.y>bounds.end.y:position.y=bounds.end.y-size.y
	return {"fits":true,"position":position}

func submenu_origin(target: Rect2i,size: Vector2i,bounds: Rect2i) -> Dictionary:
	#417BA0 tries right/top, right/bottom, left/top, left/bottom in this
	#source order. No modern flip/clamp/nearest policy is supplied.
	var points: Array[Vector2i]=[Vector2i(target.end.x,target.position.y),Vector2i(target.end.x,target.end.y-size.y),
		Vector2i(target.position.x-size.x,target.position.y),Vector2i(target.position.x-size.x,target.end.y-size.y)]
	for point: Vector2i in points:
		if bounds.encloses(Rect2i(point,size)):return {"fits":true,"position":point}
	return {"fits":false}

func side_positions(main_position: Vector2i,frame_size: Vector2i,bounds: Rect2i) -> Dictionary:
	var picture_x: int=main_position.x+0x90
	var description_x: int=main_position.x+0x98
	var picture_y: int=main_position.y
	var description_y: int=main_position.y+0xa2
	if bounds.end.x<main_position.x+0x14c or bounds.end.x<main_position.x+0x144:
		var right: int=frame_size.x+main_position.x
		picture_x=right-0x14c
		description_x=right-0x144
		if right+0x3a<=bounds.end.x:
			picture_x=right-0x112
			description_x=right-0x10a
	return {"picture_position":Vector2i(picture_x,picture_y),"description_position":Vector2i(description_x,description_y)}
