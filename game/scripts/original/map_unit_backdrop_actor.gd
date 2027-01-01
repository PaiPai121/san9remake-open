class_name San9MapUnitBackdropActor
extends "res://scripts/original/map_bitmap_actor.gd"
##54E3D0/54EB60 Unit layer7 original bitmap and54EBD0 owner follow.

func _init(original_actors: RefCounted,tick: int) -> void:
	super(original_actors,tick,-1)
	write_i32(0,0x618b08)

func initialize_original(owner_state: Dictionary,has_e900_pane: bool,pane_field138: int) -> Error:
	var source: Dictionary=actors.rules["unit_backdrop"]
	var group: int=actors.unit_effect_group(int(owner_state["sprite_types"][0]))
	var command: Dictionary={"graphic_id":int(source["graphic_base"])+group,
		"position":Vector2i.ZERO,"draw_order":0,"rows":1,"columns":8,"frame":0,
		"mode":0x5304,"effects":0,"aux_flags":0x82000207,"native_actor_type":0x17}
	var error:=initialize_bitmap(command,125,-1,owner_state)
	if error!=OK:return error
	#54EB60 retains successful bitmap adoption even if its follow returns0.
	follow_original(has_e900_pane,pane_field138)
	return OK

func follow_original(has_e900_pane: bool,pane_field138: int) -> bool:
	var group: int=actors.unit_effect_group(int(owner["sprite_types"][0]))
	if group<0 or group>=3:return false
	var point: Vector2i=actors.unit_anchor_point(owner,has_e900_pane,pane_field138)
	var offset: Array=actors.rules["unit_backdrop"]["offsets"][group]
	#54EBD0 first computes point-half-cell, but401B80 copies a later point
	#over it before5BF230. Final placement is point+618B4C, without half-cell.
	set_position(Vector2i(Calc.i32(point.x+int(offset[0])),Calc.i32(point.y+int(offset[1]))))
	set_draw_order(Calc.i32(point.y+20000))
	return true
