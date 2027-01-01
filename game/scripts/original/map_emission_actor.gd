class_name San9MapEmissionActor
extends "res://scripts/original/map_bitmap_actor.gd"
##53B1A0/53B200 building smoke/fire owner, using the actual532160 base.

func initialize_original(source_command: Dictionary,owner_state: Dictionary) -> Error:
	var error:=initialize_bitmap(source_command,int(source_command["period_ms"]),-1,owner_state)
	if error!=OK:return error
	write_i32(0,0x6173c0)
	return OK
