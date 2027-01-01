class_name San9CommandMenuData
extends RefCounted
##4C9150/416D20/4C97C0/4C9880 static source descriptors.
##Runtime eligibility/reason text belongs to4C9320/514300, not this table.
const DEFAULT_RULES:="res://assets/original/art/command-menu-rules.json"
var rules: Dictionary={}
var caption_rules: Dictionary={}

func load_original_captions() -> Error:
	caption_rules=JSON.parse_string(FileAccess.get_file_as_string("res://assets/original/art/command-menu-captions.json"))
	return OK if caption_rules["source_sha256"]==rules["source_sha256"] else ERR_FILE_CORRUPT

func caption_text(key: String) -> PackedByteArray:
	return String(caption_rules["records"][key]["raw_hex"]).hex_decode()

func city_entries(world: RefCounted,force_index: int,city_reference: int,qualification: RefCounted,texts: RefCounted) -> Dictionary:
	#416D20→417840/4179D0: operation0 runtime category/child information.
	#Negative category commands retain416D10's available=1 and literal help.
	var categories: Array=[]
	for wrapper: Dictionary in operation(0)["category_records"]:
		var key: String=wrapper["category_key"]
		var source: Dictionary=category(key)
		var help: Dictionary=texts.literal_message(int(source["caption_message_id"]))
		if not help["resolved"]:return {"error":ERR_UNAVAILABLE,"required_original_va":0x566ed0,"message_id":source["caption_message_id"]}
		var row: Dictionary={"key":key,"command_id":int(source["command_id"]),"available":true,"reason_bytes":help["display_bytes"],"caption_bytes":caption_text(key),"children":[]}
		for child_key: String in source["children"]:
			var child_source: Dictionary=child(child_key)
			var state: Dictionary=qualification.query(world,force_index,city_reference,int(child_source["command_id"]))
			if int(state["error"])!=OK:return state
			row["children"].append({"key":child_key,"command_id":int(child_source["command_id"]),"available":bool(state["available"]),"reason_bytes":state["reason_bytes"],"caption_bytes":caption_text(child_key)})
		categories.append(row)
	return {"error":OK,"categories":categories}

func load_original(path: String=DEFAULT_RULES) -> Error:
	var parsed: Variant=JSON.parse_string(FileAccess.get_file_as_string(path))
	if not parsed is Dictionary or int(parsed.get("format_version",0))!=1:return ERR_FILE_UNRECOGNIZED
	rules=parsed
	return OK

func operation(code: int) -> Dictionary:
	return rules["operations"].get(str(code),{}).duplicate(true)

func category(key: String) -> Dictionary:
	return rules["categories"][key].duplicate(true)

func child(key: String) -> Dictionary:
	return rules["children"][key].duplicate(true)

func layout(key: String) -> PackedByteArray:
	return str(rules["layouts"][key]["raw_hex"]).hex_decode()

func qualification_literal(source_va: String) -> PackedByteArray:
	return str(rules["qualification_literals"][source_va]["raw_hex"]).hex_decode()

func control_action(operation_code: int,opened_category: int,raw_wparam: int) -> Dictionary:
	#419670 only decodes LOWORD here. The original control dispatcher
	#already owns enabled/focus/press gates; this function adds none.
	var control_id:=raw_wparam&65535
	var source:=operation(operation_code)
	if source.is_empty():return {"error":ERR_INVALID_PARAMETER}
	var records: Array=source["category_records"]
	if control_id>=2000 and control_id<=2019:
		var ordinal:=control_id-2000
		if ordinal>=records.size():return {"error":OK,"kind":"none"}
		var item:=category(records[ordinal]["category_key"])
		if int(item["child_count"])>0:return {"error":OK,"kind":"open_submenu","category_ordinal":ordinal}
		return {"error":OK,"kind":"close","result":int(item["command_id"])}
	if control_id>=2025 and control_id<=2038:
		if opened_category<0 or opened_category>=records.size():return {"error":OK,"kind":"none"}
		var item:=category(records[opened_category]["category_key"])
		var ordinal:=control_id-2025
		if ordinal>=mini(int(item["child_count"]),14):return {"error":OK,"kind":"none"}
		return {"error":OK,"kind":"close","result":int(child(item["children"][ordinal])["command_id"])}
	return {"error":ERR_UNAVAILABLE,"required_original_va":0x419720,"control_id":control_id}

func initial_control_metadata() -> PackedByteArray:
	return String(rules["control_metadata"]["raw_hex"]).hex_decode()

func source_bounds() -> Rect2i:
	var raw: PackedByteArray=String(rules["menu_bounds"]["raw_hex"]).hex_decode()
	var left: int=raw.decode_s32(0)
	var top: int=raw.decode_s32(4)
	var right: int=raw.decode_s32(8)
	var bottom: int=raw.decode_s32(12)
	return Rect2i(left,top,right-left,bottom-top)
