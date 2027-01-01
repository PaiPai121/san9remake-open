class_name San9MapMovementBitmap
extends RefCounted
##517D10 exact composition of original G_Marker1222..1237 into an8bpp DIB.
##No generated geometry, replacement artwork or exported duplicate sprites.
const Indexed=preload("res://scripts/original/indexed_bitmap.gd")
var actors: RefCounted

func _init(original_actors: RefCounted) -> void:
	actors=original_actors

func compose(width: int,heading: int) -> Dictionary:
	if width<=0 or width>=9 or heading<0 or heading>=8:return {"error":OK,"bitmap":null}
	var first: int=(heading*2-width+17)%16
	var graphic: int=int(actors.rules["movement_marker_first"])+first
	var binding: Dictionary=actors.resource_ref(graphic)
	if binding.is_empty():return {"error":ERR_DOES_NOT_EXIST}
	var source: Dictionary=actors.bitmap_data.read_indexed_image(str(binding["member"]),int(binding["image_index"]))
	var size:=Vector2i(int(source["width"]),int(source["height"]))
	#517D10->5BED00 creates a negative-height top-down DIB;5BE840
	#therefore uses positive rows, unlike the existing bottom-up UI clone.
	var bitmap:=Indexed.new(size,true)
	bitmap.copy_original(source,Rect2i(Vector2i.ZERO,size),Vector2i.ZERO)
	bitmap.clone_original_palette(actors.bitmap_data.palette_quads(str(binding["palette_member"]),int(binding["palette_index"])))
	#5BD2D0 first copies the complete source. Subsequent5BD650 calls use
	#the real8->8 key0 path, preserving existing pixels wherever source is0.
	for ordinal in range(1,width*2):
		graphic=int(actors.rules["movement_marker_first"])+(first+ordinal)%16
		binding=actors.resource_ref(graphic)
		if binding.is_empty():return {"error":ERR_DOES_NOT_EXIST}
		source=actors.bitmap_data.read_indexed_image(str(binding["member"]),int(binding["image_index"]))
		var input: PackedByteArray=source["pixels"]
		var stride:=int(source["stride"])
		for y in size.y:
			var output: int=y*bitmap.stride
			for x in size.x:
				var value: int=input[y*stride+x]
				if value!=0:bitmap.pixels[output+x]=value
	#5BB830/5B9C60 source descriptor; native DIB pointer becomes the actual
	#IndexedBitmap reference. The caller separately increments/adopts it.
	var descriptor:=PackedByteArray()
	descriptor.resize(0x38)
	descriptor.encode_u32(0,0x625594)
	descriptor.encode_u16(4,size.x)
	descriptor.encode_u16(6,size.y)
	descriptor.encode_u32(8,0xffffffff)
	descriptor.encode_u32(12,0xffffffff)
	descriptor.encode_u32(0x14,0x40)
	descriptor.encode_u32(0x28,size.x)
	descriptor.encode_u32(0x2c,size.y)
	return {"error":OK,"bitmap":bitmap,"descriptor":descriptor}
