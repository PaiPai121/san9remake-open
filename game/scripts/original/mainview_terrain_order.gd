class_name San9MainviewTerrainOrder
extends RefCounted
##519E30: outside-map source-cloud composition and static edge VOs.
##Existing terrain/actors are not sorted or replaced by this function.
const Calc=preload("res://scripts/original/san_calc.gd")
const Surface=preload("res://scripts/original/software_surface.gd")
const RULES_PATH="res://assets/original/art/mainview-lcloud.json"
var rules: Dictionary={}
var bitmaps: RefCounted
var images: Dictionary={}
var palettes: Dictionary={}

class Decoration extends RefCounted:
	var renderer: RefCounted
	var fields:=PackedByteArray()
	var command: Dictionary={}
	var owner: Dictionary={}
	var draw_list: RefCounted
	var alive:=true
	var dirty:=false
	func _init(source: RefCounted,graphic: int,point: Vector2i) -> void:
		renderer=source
		fields.resize(0x30)
		fields.encode_u32(0,0x6257b0) #5BF040: actual CVisualObject vtable.
		fields.encode_s32(4,point.x);fields.encode_s32(8,point.y)
		fields.encode_s32(12,70000);fields.encode_s32(0x1c,0x1d)
		fields.encode_s32(0x24,1);fields.encode_u16(0x28,0x7fff)
		command={"graphic_id":graphic,"position":point,"mode":0x40}
	func read_i32(offset: int) -> int:return fields.decode_s32(offset)
	func write_i32(offset: int,value: int) -> void:fields.encode_u32(offset,Calc.u32(value))
	func position() -> Vector2i:return Vector2i(read_i32(4),read_i32(8))
	func draw_order() -> int:return read_i32(12)
	func draw(target: RefCounted,clip: Rect2i,viewport_origin: Vector2i,use_mmx: bool) -> Error:
		if not alive or draw_order()<0:return OK
		return renderer.draw_decoration_original(target,int(command["graphic_id"]),position()-viewport_origin,clip,use_mmx)
	func destroy() -> void:
		alive=false;command.clear();owner.clear();renderer=null

func load_original(original_bitmaps: RefCounted) -> Error:
	var parsed: Variant=JSON.parse_string(FileAccess.get_file_as_string(RULES_PATH))
	if not parsed is Dictionary or int(parsed.get("format_version",0))!=1:return ERR_FILE_CORRUPT
	rules=parsed;bitmaps=original_bitmaps;images.clear();palettes.clear()
	for graphic in range(10777,10794):
		var binding: Dictionary=rules["bindings"][str(graphic)]
		var image: Dictionary=bitmaps.read_indexed_image(str(binding["member"]),int(binding["image_index"]))
		if image.is_empty():return ERR_FILE_CORRUPT
		images[graphic]=image
		var palette: int=int(binding["palette_index"])
		if not palettes.has(palette):
			var quads: PackedByteArray=bitmaps.palette_quads(str(binding["palette_member"]),palette)
			if quads.size()!=1024:return ERR_FILE_CORRUPT
			palettes[palette]=quads
	if Vector2i(int(images[10783]["width"]),int(images[10783]["height"]))!=Vector2i(384,192):return ERR_FILE_CORRUPT
	return OK

static func _project(grid: RefCounted,cell: Vector2i) -> Vector2i:
	#51C8C0 is top-left, not51C930 center.
	return Vector2i((int(grid.width)-cell.y+cell.x)*32-32,(cell.x+cell.y)*16)

static func _edge_point(grid: RefCounted,cell: Vector2i,direction: int) -> Vector2i:
	#519730: actual Square+14 level and+1C variant_bits (squa bytes8/10).
	var record: Dictionary=grid.record(grid.cell_index(cell))
	var point:=_project(grid,cell)
	match direction:
		1:point+=Vector2i(32,0)
		2:point+=Vector2i(32,32)
		4:point+=Vector2i(0,16)
		8:point+=Vector2i(64,16)
	point.y+=10-10*(int(record["level"])+(1 if (int(record["variant_bits"])&direction)!=0 else 0))
	return point

static func _metadata(grid: RefCounted,cell: Vector2i) -> Dictionary:
	var record: Dictionary=grid.record(grid.cell_index(cell))
	var group: int=grid.terrain_group(grid.cell_index(cell))
	return {"cell":cell,"level":int(record["level"]),"water":group==4 or group==7}

static func boundary_original(grid: RefCounted,viewport: Rect2i) -> Dictionary:
	var left: Array[Vector2i]=[];var right: Array[Vector2i]=[]
	var left_data: Array[Dictionary]=[];var right_data: Array[Dictionary]=[]
	var first:=maxi((viewport.position.y-432)/16,0)
	var last:=mini(viewport.end.y/16+4,int(grid.width)+int(grid.height)-2)
	for diagonal in range(first,last+1):
		var h:=int(grid.height)-1;var w:=int(grid.width)-1
		if diagonal<h:
			left.append(_edge_point(grid,Vector2i(0,diagonal),1))
			left_data.append(_metadata(grid,Vector2i(0,diagonal)))
		else:
			var cell:=Vector2i(diagonal-h,h)
			if diagonal==h:left.append(_edge_point(grid,cell,1))
			left.append(_edge_point(grid,cell,4))
			if diagonal==h+w:left.append(_edge_point(grid,cell,2))
			left_data.append(_metadata(grid,cell))
		if diagonal<h:
			right.append(_edge_point(grid,Vector2i(diagonal,0),1))
			right_data.append(_metadata(grid,Vector2i(diagonal,0)))
		else:
			var cell:=Vector2i(w,diagonal-w)
			if diagonal==h:right.append(_edge_point(grid,cell,1))
			right.append(_edge_point(grid,cell,8))
			if diagonal==h+w:right.append(_edge_point(grid,cell,2))
			right_data.append(_metadata(grid,cell))
	return {"error":OK,"left":left,"right":right,"left_data":left_data,"right_data":right_data,"first_diagonal":first}

func _copy_original(target: RefCounted,graphic: int,source_rect: Rect2i,destination: Vector2i,clip: Rect2i,mode: int,mmx: bool) -> Error:
	var image: Dictionary=images[graphic]
	var source_bounds:=Rect2i(0,0,int(image["width"]),int(image["height"]))
	var source_area:=source_rect.intersection(source_bounds)
	var at:=destination+source_area.position-source_rect.position
	var area:=Rect2i(at,source_area.size).intersection(clip).intersection(Rect2i(0,0,int(target.width),int(target.height)))
	if not area.has_area():return OK
	var begin:=source_area.position+area.position-at
	var pixels: PackedByteArray=image["pixels"]
	var stride: int=int(image["stride"])
	var sliced:=PackedByteArray();sliced.resize(area.size.x*area.size.y)
	for row in area.size.y:
		var start: int=(begin.y+row)*stride+begin.x
		for col in area.size.x:sliced[row*area.size.x+col]=pixels[start+col]
	var palette: int=int(rules["bindings"][str(graphic)]["palette_index"])
	if mode==0:
		#5BD2D0 no-key source descriptor: ordinary unconditional RGB555.
		target.blit_indexed(sliced,area.size.x,area.size,palettes[palette],area.position,Surface.Mode.OPAQUE,-1,false)
		return OK
	#51E1B0→625594.v10=5BBA50→5BD650 cached descriptor, key0.
	return target.blit_native(sliced,area.size.x,area.size,palettes[palette],area.position,mode,0,false,mmx)

func draw_decoration_original(target: RefCounted,graphic: int,point: Vector2i,clip: Rect2i,mmx: bool) -> Error:
	var image: Dictionary=images[graphic]
	return _copy_original(target,graphic,Rect2i(0,0,int(image["width"]),int(image["height"])),point,clip,0x40,mmx)

func _pattern_original(target: RefCounted,viewport: Rect2i,x: int,y: int,width: int,height: int,source_y: int,fix_negative_x: bool) -> Error:
	var cursor:=0
	while cursor<width:
		var sx: int=(viewport.position.x+x+cursor)%384
		if fix_negative_x and sx<0:sx+=384
		var count:=mini(width-cursor,384-sx)
		var error:=_copy_original(target,10783,Rect2i(sx,source_y,count,height),Vector2i(x+cursor,y),Rect2i(Vector2i.ZERO,viewport.size),0,false)
		if error!=OK:return error
		cursor+=count
	return OK

func _outside_original(target: RefCounted,viewport: Rect2i,boundary: Dictionary) -> Error:
	var left: Array=boundary["left"];var right: Array=boundary["right"]
	for side in 2:
		var points: Array=left if side==0 else right
		for index in range(1,points.size()):
			var a: Vector2i=points[index-1];var b: Vector2i=points[index]
			if (maxi(a.x,b.x)<=viewport.position.x if side==0 else viewport.end.x<mini(a.x,b.x)) or b.y<viewport.position.y:continue
			var dy:=b.y-a.y
			if dy<=0:continue
			for row in dy:
				var y:=a.y-viewport.position.y+row
				if y<0 or y>=viewport.size.y:continue
				var x: int=a.x-((a.x-b.x)*row)/dy if side==0 else a.x+((b.x-a.x)*row)/dy
				var at:=0 if side==0 else maxi(x-viewport.position.x,0)
				var count:=mini(x-viewport.position.x,viewport.size.x-1) if side==0 else viewport.size.x-at
				if count<=0:continue
				var error:=_pattern_original(target,viewport,at,y,count,1,(a.y+row+192)%192,side==0)
				if error!=OK:return error
	#Original array initialization leaves first points=(0,0) when no rows;
	#the bounded source map viewport always has actual boundary samples.
	var top:=mini((left[0] as Vector2i).y,(right[0] as Vector2i).y) if not left.is_empty() and not right.is_empty() else 0
	var bottom:=maxi((left[-1] as Vector2i).y,(right[-1] as Vector2i).y) if not left.is_empty() or not right.is_empty() else viewport.end.y
	for band: Vector2i in [Vector2i(viewport.position.y,top),Vector2i(bottom,viewport.end.y)]:
		var world_y:=band.x
		while world_y<band.y:
			var sy:=world_y%192
			if sy<0:sy+=192
			var height:=mini(band.y-world_y,192-sy)
			var error:=_pattern_original(target,viewport,0,world_y-viewport.position.y,viewport.size.x,height,sy,false)
			if error!=OK:return error
			world_y+=height
	return OK

func _place_original(grid: RefCounted,viewport: Rect2i,boundary: Dictionary,original_entries: Array,body_bounds: Callable) -> Dictionary:
	var commands: Array[Dictionary]=[]
	var h:=int(grid.height);var w:=int(grid.width)
	var extent_y: int=(w+h)*16 #Actual51E6E0→View+168.
	var extent_x: int=(w+h)*32 #Actual51E6E0→View+164.
	for side in 4:
		if side==0 and (viewport.position.y>h*16 or viewport.position.x>h*32):continue
		if side==1 and (viewport.position.y>w*16 or h*32>viewport.end.x):continue
		if side==2 and (h*16>viewport.end.y or viewport.position.x>w*32):continue
		if side==3 and (w*16>viewport.end.y or w*32>viewport.end.x):continue
		var rows: Array=rules["edge_tables"][side]["rows"]
		var metadata: Array=boundary["left_data"] if side in [0,2] else boundary["right_data"]
		var points: Array=boundary["left"] if side in [0,2] else boundary["right"]
		if metadata.is_empty() or points.is_empty():return {"error":ERR_UNAVAILABLE,"required_original_va":0x519e30,"field":"Original boundary sample domain"}
		var first_y: int=(points[0] as Vector2i).y
		var low:=maxi(viewport.position.y,first_y)-200 if side<2 else maxi(viewport.position.y,h*16 if side==2 else w*16)-200
		var high:=mini(viewport.end.y,(h*16 if side==0 else w*16) if side<2 else extent_y)
		var block: int=low/768 if side<2 else (low-(h*16 if side==2 else w*16))/768
		if side<2 and viewport.position.y<0:block-=1
		var anchor:=Vector2i((h*32 if side<2 else 0)+(-1536 if side in [0,3] else 1536)*block,(0 if side<2 else (h*16 if side==2 else w*16))+768*block)
		if side==3:anchor.x=extent_x-1536*block
		while anchor.y<viewport.end.y:
			for row: Array in rows:
				var point:=anchor+Vector2i(int(row[1]),int(row[2]))
				if point.y<low or point.y>=high:continue
				var first: int=(point.y-viewport.position.y+(400 if side<2 else 0))/16
				var last:=mini(first+15,metadata.size()-1)
				if side==3:first=maxi(first,0) #51B692..51B69D only this side clamps start.
				var divisor:=maxi(last-first+1,1)
				var sum:=0
				for index in range(first,last):
					if index<0:
						#Side2 does not clamp first. Its source+1158 metadata
						#negative rows alias the preceding+958 right Point[256].
						var prior_point:=256+index*2+1
						if side!=2 or prior_point<0:return {"error":ERR_UNAVAILABLE,"required_original_va":0x519e30,"field":"Source local-array access outside restored domain"}
						var right_points: Array=boundary["right"]
						sum+=(right_points[prior_point] as Vector2i).x if prior_point<right_points.size() else 0
					else:
						if index>=metadata.size():return {"error":ERR_UNAVAILABLE,"required_original_va":0x519e30,"field":"Original metadata window index"}
						sum+=int(metadata[index]["level"])
				point.y-=((sum+divisor)*10)/divisor
				var graphic:=int(row[0])
				#The fixed original four tables contain only2A24..2A29.
				#The source2A20..2A23 water variant branch is unreachable.
				if graphic<0x2a24 or graphic>0x2a29:return {"error":ERR_FILE_CORRUPT}
				var info: Dictionary=images[graphic]
				#50F240 uses width/height MINUS ONE before Win32 IntersectRect.
				var decoration_bounds:=Rect2i(point,Vector2i(int(info["width"])-1,int(info["height"])-1))
				for actor: RefCounted in original_entries:
					if actor.read_i32(12)>30000 or actor.read_i32(0x1c) not in [0x16,0x17]:continue
					if not body_bounds.is_valid():return {"error":ERR_UNCONFIGURED,"required_original_va":0x5b96a0,"field":"Actual CVisualObject.v1C rectangle getter required"}
					var got: Dictionary=body_bounds.call(actor)
					if int(got["error"])!=OK:return got
					var actor_bounds: Rect2i=got["rect"]
					if decoration_bounds.intersects(actor_bounds):graphic-=11;break
				commands.append({"graphic_id":graphic,"position":point,"draw_order":70000,"mode":0x40,"type":0x1d,"flags":0})
			anchor+=Vector2i(-1536 if side in [0,3] else 1536,768)
	return {"error":OK,"commands":commands}

func compose_original(grid: RefCounted,target: RefCounted,draw_list: RefCounted,viewport: Rect2i,body_bounds: Callable=Callable()) -> Dictionary:
	if rules.is_empty() or bitmaps==null:return {"error":ERR_UNCONFIGURED}
	if viewport.size.x<=0 or viewport.size.y<=0:return {"error":ERR_INVALID_PARAMETER}
	var boundary:=boundary_original(grid,viewport)
	var placed:=_place_original(grid,viewport,boundary,draw_list.entries.duplicate(),body_bounds)
	if int(placed["error"])!=OK:return placed
	var error:=_outside_original(target,viewport,boundary)
	if error!=OK:return {"error":error}
	var made: Array[RefCounted]=[]
	for command: Dictionary in placed["commands"]:
		var actor:=Decoration.new(self,int(command["graphic_id"]),command["position"])
		draw_list.register_actor(actor,0)
		made.append(actor)
	return {"error":OK,"boundary":boundary,"commands":placed["commands"],"actors":made}
