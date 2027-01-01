class_name San9IndexedBitmap
extends RefCounted
## Original5BED00/5BEB00 temporary8bpp DIB and5BC510 raw source copy.
## Only actual source indices/CLUT are copied; this is not replacement art.
var size: Vector2i
var stride: int
var pixels:=PackedByteArray()
var quads:=PackedByteArray()
var render_quads:=PackedByteArray()
var top_down: bool


func _init(extent: Vector2i,source_top_down: bool=false) -> void:
	size=extent
	top_down=source_top_down
	stride=(size.x+3)&~3
	pixels.resize(stride*size.y)
	pixels.fill(0) #Original5BEB00(0) includes padding, before source copy.


func copy_original(source: Dictionary,source_rect: Rect2i,destination: Vector2i) -> void:
	#5BC510→5BC1E0 has positive source stride.5BE840 withDIB+18=0
	#starts at logical bottom-up row and returns a negative destination stride;
	#the actual+18=1 top-down form retains positive stride.
	#The native caller supplies in-range regions; there is no scaling/filtering.
	assert(Rect2i(Vector2i.ZERO,Vector2i(source["width"],source["height"])).encloses(source_rect))
	assert(Rect2i(Vector2i.ZERO,size).encloses(Rect2i(destination,source_rect.size)))
	var input: PackedByteArray=source["pixels"]
	var input_stride: int=source["stride"]
	for row in range(source_rect.size.y):
		var begin: int=(source_rect.position.y+row)*input_stride+source_rect.position.x
		var output: int=((destination.y+row) if top_down else(size.y-1-destination.y-row))*stride+destination.x
		#PackedByteArray has no native span assignment; preserve source bytes.
		for column in range(source_rect.size.x):pixels[output+column]=input[begin+column]


func clone_original_palette(source_quads: PackedByteArray) -> void:
	#5BC380 copies all256 quads into the DIB header, swapping lanes0/2.
	#Unlike5BC210 portrait clone, noF8 quantization or fourth-byte clearing.
	assert(source_quads.size()==1024)
	quads=source_quads.duplicate()
	#Native DIB storage is B,G,R,A; the shared pixel surface takes R,G,B,A.
	#Retain both explicit views so ABI comparisons do not become draw colours.
	render_quads=source_quads.duplicate()
	for index in range(256):
		var first: int=source_quads[index*4]
		quads[index*4]=source_quads[index*4+2]
		quads[index*4+2]=first


func draw(surface,position: Vector2i,clip: Rect2i,mode_word: int,use_mmx: bool,key_index: int=0) -> Error:
	assert(quads.size()==1024)
	var area:=Rect2i(position,size).intersection(clip).intersection(Rect2i(0,0,surface.width,surface.height))
	if not area.has_area():return OK
	var delta:=area.position-position
	var begin: int=(delta.y if top_down else(size.y-delta.y-area.size.y))*stride+delta.x
	var end: int=begin+(area.size.y-1)*stride+area.size.x
	if (mode_word&255) in [0,0x40]:
		#5BBEE0 passes CBitmapDrawable+34, default0 from5BB830; this is
		#separate from CBitmap+08=-1. EXE5C0670/06D0/0E80 compare indices,
		#independently of cachedKBMP DLL colour-key dispatch.
		var mode=surface.Mode.DIB_HIGH_COLOR if (mode_word&255)==0 else surface.Mode.DIB_PALETTE_ALPHA
		surface.blit_indexed(pixels.slice(begin,end),stride,area.size,render_quads,area.position,mode,key_index,not top_down)
		return OK
	#5B9C60 retains the original8bpp DIB representation; bottom_up is explicit.
	#5BBEE0 temporary DIB+18 ->5C25F0/5C1F10; its8->16 palette-alpha
	#kernel is the EXE scalar5C0E80, independent of the DLL MMX flag.
	#Cached KBMP+1C uses a distinct DLL path and is not this representation.
	if (mode_word&255)==4:
		#5C1F10→5BD040→5C0F80 is another EXE scalar path. Its key is
		#index0, with independent raw RGB additions, regardless of DLL CPU.
		var amount: int=(mode_word&0xffffffff)>>8
		#5BD040 only selects additive for amount<=255. Higher amounts
		#select5C0D00 with the5C1F10-clamped interpolation weight255.
		var mode=surface.Mode.DIB_ADD_SCALAR if amount<=255 else surface.Mode.DIB_UNIFORM_SCALAR
		surface.blit_indexed(pixels.slice(begin,end),stride,area.size,render_quads,area.position,
			mode,key_index,not top_down,mini(amount,255),mode_word)
		return OK
	#Other5C1F10 DIB flags have their own dispatch. The cachedKBMP DLL
	#mode2/8 paths are not substitutes for those unverified branches.
	return ERR_UNAVAILABLE
