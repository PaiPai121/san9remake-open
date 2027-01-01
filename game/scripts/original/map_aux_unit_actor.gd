class_name San9MapAuxUnitActor
extends "res://scripts/original/map_bitmap_actor.gd"
##53DDA0/53E180 building layer6 actor and real53DD10 UnitS bitmap.

func _init(original_actors: RefCounted,tick: int) -> void:
	super(original_actors,tick,-1)
	fields.resize(0x80)
	write_i32(0,0x617640)

func initialize_original(source_command: Dictionary,owner_state: Dictionary) -> Error:
	var error:=initialize_bitmap(source_command,100,-1,owner_state)
	if error!=OK:return error
	write_i32(0x74,int(source_command["sprite_type"]))
	write_i32(0x78,int(source_command["bank"]))
	write_i32(0x7c,int(source_command["direction"]))
	bitmap.resize(0x4c)
	bitmap.encode_u32(0,0x617604)
	return OK
