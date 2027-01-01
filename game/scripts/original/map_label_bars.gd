class_name San9MapLabelBars
extends RefCounted
## Original5233E0/524000/523F30/523B60. All graphics are actual G_Common
## source390..397. This is the original clipped bitmap bar, not a drawn substitute.
const Calc=preload("res://scripts/original/san_calc.gd")
const LOW_FLASH := [[255,0,0],[255,0,0],[200,0,55],[55,0,200],
	[0,0,255],[0,0,255],[55,0,200],[200,0,55]]
const MID_FLASH := [0,0,55,200,255,255,200,55]
var actors: RefCounted

func _init(original_actors: RefCounted) -> void:
	actors=original_actors

func create(value: int,maximum: int,style: int,identity_word: int) -> Dictionary:
	var graphics: Dictionary=actors.rules["label_bar_graphics"]
	var state: Dictionary={"background_graphic":int(graphics["background"][style]),
		"fill_graphics":PackedInt32Array(graphics["fill"][style]),
		"fill_modes":PackedInt32Array([0,0,0]),"fill_width":0,"flash_stage":0,"phase":0}
	update(state,value,maximum,true)
	state["phase"]=Calc.i32(Calc.mul_low32(identity_word,11))
	return state

static func update(state: Dictionary,value: int,maximum: int,reset_phase: bool) -> void:
	var numerator:=Calc.i32(Calc.mul_low32(value,68)+Calc.i32(maximum)-68)
	state["fill_width"]=Calc.minmax_i32(numerator/Calc.i32(maximum),0,68) if Calc.i32(maximum)>0 else 0
	if reset_phase:state["phase"]=0
	state["flash_stage"]=2 if Calc.i32(value)<Calc.muldiv_i32(maximum,20,100) else (1 if Calc.i32(value)<Calc.muldiv_i32(maximum,40,100) else 0)

static func advance(state: Dictionary,amount: int) -> void:
	#5234B0 adds its actual caller counter; this is not a wall-clock guess.
	state["phase"]=Calc.i32(int(state["phase"])+amount)

func _command(graphic: int,position: Vector2i,draw_order: int,mode: int,width: int=-1) -> Dictionary:
	var binding: Dictionary=actors.bitmap_data.resource_ref(graphic)
	#Common390..397 use the embedded palette in the same G_Common member.
	binding["palette_member"]=binding["member"]
	var command: Dictionary={"graphic_id":graphic,"bitmap_binding":binding,"position":position,
		"draw_order":draw_order,"mode":mode,"effects":0}
	if width>=0:
		var image: Dictionary=actors.bitmap_data.image_info(str(binding["member"]),int(binding["image_index"]))
		command["source_crop_size"]=Vector2i(width,int(image["height"]))
	return command

func commands(state: Dictionary,origin: Vector2i,draw_order: int) -> Array[Dictionary]:
	#523B60 draws the base, then its three source graphics in precise order.
	var result: Array[Dictionary]=[_command(int(state["background_graphic"]),origin,draw_order,0)]
	var modes: PackedInt32Array=state["fill_modes"]
	var graphics: PackedInt32Array=state["fill_graphics"]
	var position:=origin+Vector2i(3,3)
	var phase:=int(state["phase"])&7
	var stage:=int(state["flash_stage"])
	if stage==0 or stage==1:
		modes[0]=0
		result.append(_command(graphics[0],position,draw_order,0,int(state["fill_width"])))
		if stage==1:
			modes[1]=(int(MID_FLASH[phase])<<8)|2
			#Original stage1 still calls low2 for amount0; do not skip it.
			result.append(_command(graphics[1],position,draw_order,modes[1],int(state["fill_width"])))
	elif stage==2:
		for index in 3:
			var amount:=int(LOW_FLASH[phase][index])
			if amount>0:
				modes[index]=(amount<<8)|2
				result.append(_command(graphics[index],position,draw_order,modes[index],int(state["fill_width"])))
	state["fill_modes"]=modes
	return result

func draw(surface: RefCounted,state: Dictionary,origin: Vector2i,clip: Rect2i,viewport_origin: Vector2i,use_mmx: bool) -> Error:
	for command: Dictionary in commands(state,origin,0):
		var error: Error=actors.draw_command(surface,command,clip,viewport_origin,use_mmx)
		if error!=OK:return error
	return OK
