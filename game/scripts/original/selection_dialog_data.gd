class_name San9SelectionDialogData
extends RefCounted
## Native Force/City/Person windows share5768C0, including original metadata.
## Raw source descriptors stay raw until their corresponding use is proven.
var rules: Dictionary = {}


func load_original() -> Error:
	var parsed: Variant=JSON.parse_string(FileAccess.get_file_as_string("res://assets/original/art/scenario-ui-rules.json"))
	if not parsed is Dictionary or not parsed.has("selection_dialogs"):
		return ERR_FILE_UNRECOGNIZED
	rules=parsed["selection_dialogs"]
	var patrol_parsed: Variant=JSON.parse_string(FileAccess.get_file_as_string("res://assets/original/art/patrol-dialog-rules.json"))
	if not patrol_parsed is Dictionary:
		return ERR_FILE_UNRECOGNIZED
	var patrol: Dictionary=patrol_parsed
	var caller: Dictionary=patrol["person_selection"]["column_descriptor"].duplicate(true)
	caller["bytes_hex"]=caller["raw_hex"]
	var columns: Dictionary=patrol["person_selection"]["raw_column_bytes"].duplicate(true)
	columns["count"]=int(columns["length"])
	columns["bytes_hex"]=columns["raw_hex"]
	caller["columns"]=columns
	var caption: Dictionary=patrol["literals"]["command_title"]["literal"].duplicate(true)
	caption["bytes_hex"]=caption["raw_hex"]
	caller["caption"]=caption
	rules["caller_columns"]["patrol_person"]=caller
	return OK


func person_mode(descriptor_pointer: int) -> int:
	#56A1C0 compares caller pointer identity, not its bytes or current list size.
	for pointer: String in rules["person_mode_selector"]["true_pointer_values"]:
		if descriptor_pointer==pointer.hex_to_int():return 1
	return 0


func constructor(kind: String,caller_descriptor_pointer: int) -> Dictionary:
	assert(kind in ["force","city","person"])
	var definition: Dictionary=rules["constructors"][kind]
	var descriptor: String
	var mode:=0
	match kind:
		"person":
			mode=person_mode(caller_descriptor_pointer)
			descriptor=definition["descriptor_by_mode"][mode]
		"force":
			mode=int(caller_descriptor_pointer==0x66c070)
			descriptor=definition["descriptor"]
		"city":
			mode=int(caller_descriptor_pointer==0x66be80 or caller_descriptor_pointer==0x66be8c)
			descriptor=definition["descriptor"]
	return {"native_entry":definition["entry"],"vtable_va":definition["vtable"],
		"capacity":int(definition["capacity"]),"native_mode_2d0":mode,
		"caller_descriptor_pointer":caller_descriptor_pointer,
		"source_descriptor":rules["descriptors"][descriptor],
		"runtime_descriptor_bytes":String(rules["descriptors"][descriptor]["crt_initializer"]["runtime_bytes_hex"]).hex_decode(),
		"title_raw":String(rules["descriptors"][descriptor]["crt_initializer"]["caption"]["bytes_hex"]).hex_decode()}


func filter_records() -> Array[Dictionary]:
	var result: Array[Dictionary]=[]
	var table: Dictionary=rules["filter_controls"]
	for index in range(18):
		var record: Array=table["values"][index]
		var size: int=record[4]
		result.append({"command_id":int(record[1]),"style_u32":int(record[0]),
			"rect":Rect2i(int(record[2]),int(record[3]),size&65535,size>>16),
			"source_va":String(table["va"]).hex_to_int()+index*36,
			"source_record":record})
	return result


func column_page(kind: String,caller_descriptor_pointer: int,page: int) -> Dictionary:
	#573330/573390: descriptor+18 is an array of12-byte page records.
	#An actual caller descriptor, when present, adds a separate page0.
	var definition:=constructor(kind,caller_descriptor_pointer)
	var descriptor: Dictionary=definition["source_descriptor"]
	var selected: Dictionary={}
	if caller_descriptor_pointer!=0:
		var caller: Dictionary={}
		for item: Dictionary in rules["caller_columns"].values():
			if String(item["va"]).hex_to_int()==caller_descriptor_pointer:
				caller=item
				break
		if caller.is_empty():
			return {"resolved":false,"error":"Original caller column descriptor not yet recovered","pointer":caller_descriptor_pointer}
		if page==0:selected=caller
		page-=1
	if selected.is_empty() and page>=0 and page<int(descriptor["pages"]["count"]):
		selected=descriptor["page_items"][page]
	if selected.is_empty():
		return {"resolved":true,"column_pointer":0,"column_count":0,"columns":PackedByteArray()}
	return {"resolved":true,"column_pointer":String(selected["columns"]["va"]).hex_to_int(),
		"column_count":int(selected["columns"]["count"]),
		"columns":String(selected["columns"]["bytes_hex"]).hex_decode(),"source_page":selected}


func row_columns(kind: String,caller_descriptor_pointer: int,page: int) -> Dictionary:
	#571800→56A910 copies descriptor+C/+10/+14 into the current column view.
	#56A930/56A940 prepend the nonnegative +14 field before page byte columns.
	var result:=column_page(kind,caller_descriptor_pointer,page)
	if not result["resolved"]:return result
	var native: PackedByteArray=constructor(kind,caller_descriptor_pointer)["runtime_descriptor_bytes"]
	var leading_column: int=native.decode_s32(0x14)
	var columns:=PackedByteArray()
	if leading_column>=0:columns.append(leading_column)
	columns.append_array(result["columns"])
	result["row_columns"]=columns
	result["leading_column_id"]=leading_column
	return result


static func visible_rows(populated_count: int) -> int:
	#570560 deliberately allocates at least9 rows, at most15.
	return maxi(9,mini(populated_count,15))


func minimum_page_content_width(kind: String,caller_pointer: int) -> int:
	#5734B0: min(page count,7), then the original5FDF50 paired widths.
	#Its signed half precedes multiplication by2; retain that order.
	var descriptor: Dictionary=constructor(kind,caller_pointer)["source_descriptor"]
	var count: int=mini(int(descriptor["pages"]["count"])+(1 if caller_pointer!=0 else 0),7)
	var geometry: Array=rules["frame"]["inner_geometry"]["values"]
	var half: int=int(int(geometry[1][0])*count/2)
	return int(geometry[2][0])+2*(half+count*31)+int(geometry[0][0])


func maximum_row_width_bound(kind: String,caller_pointer: int,formatter) -> Dictionary:
	var descriptor: Dictionary=constructor(kind,caller_pointer)["source_descriptor"]
	var count: int=int(descriptor["pages"]["count"])+(1 if caller_pointer!=0 else 0)
	var width:=0
	for page in count:
		var columns:=row_columns(kind,caller_pointer,page)
		if not columns["resolved"]:return columns
		var span: Dictionary=formatter.row_width_bound(kind,columns["row_columns"])
		if not span["resolved"]:return span
		width=maxi(width,int(span["width"]))
	return {"resolved":true,"width":width,"page_count":count,"boundary":"Original formatter upper bound only; no entity values rendered or supplied"}


static func selection_mode(max_selected: int,caller_flags: int) -> int:
	#572A0B..572A4A source constructor flag word; this is not array capacity.
	if max_selected<=0:return caller_flags&65535
	return (caller_flags&4)|0x10000|(0x20000 if max_selected==1 and caller_flags&2 else 0)


static func row_activation(mode: int,row_flags: int,selected_count: int,max_selected: int) -> Dictionary:
	#5726C0 mutates the copied native slot before56AAD0 commits its flags.
	#Auto mode emits native5CE1C0(1); the host must complete its real modal path.
	var result: Variant=null
	if mode&0x10000 and not row_flags&4:
		if mode&0x20000:
			row_flags|=3
			result=1
		elif row_flags&2:
			if max_selected>1 and selected_count<=max_selected:row_flags^=2
		elif selected_count<max_selected:
			row_flags^=2
	return {"row_flags":row_flags&0xffffffff,"dialog_result":result}
