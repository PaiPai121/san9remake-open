class_name San9UserHeishiData
extends RefCounted
## Original CUserHeishiPersonData eight slots. Only the identity/status
## inputs needed by46A1D0 are mutable here; active training stays unresolved.
## v44=44D5B0 returns status_code==-1 (uncreated), NOT status8.
const RESET_PATH="res://assets/original/entities/user-heishi-reset.json"

static func load_initial() -> Dictionary:
	var source: Dictionary=JSON.parse_string(FileAccess.get_file_as_string(RESET_PATH))
	if source.get("format_version")!=1 or source["records"].size()!=8:return {"error":ERR_FILE_UNRECOGNIZED}
	var records: Array=[]
	for entry: Dictionary in source["records"]:
		var raw:=String(entry["raw_hex"]).hex_decode()
		var hash:=HashingContext.new();hash.start(HashingContext.HASH_SHA256);hash.update(raw)
		if raw.size()!=328 or hash.finish().hex_encode()!=entry["sha256"]:return {"error":ERR_FILE_CORRUPT}
		records.append({"identity_type_code":raw.decode_u16(6),"identity_index":raw.decode_u16(4),"status_code":raw.decode_s32(0x84)})
	return {"error":OK,"records":records}

## Original46A1D0 predicate; v44=44D5B0 marks only status_code==-1 invalid.
static func is_valid(record: Dictionary) -> bool:
	return int(record["identity_type_code"])==21 and int(record["identity_index"])!=65535 and int(record["status_code"])!=-1

static func prepare_player_start(world: RefCounted) -> Dictionary:
	#407CE0/40BE60/40F580 return immediately in these two Head modes.
	if int(world.head_mode_raw) in [2,9]:return {"error":OK}
	#The real127-call190 trace proves all8 source v10 predicates false
	#after the opening lists, so all three passes leave slots/RNG unchanged.
	#A created training person must enter its original positive branch.
	for record: Dictionary in world.heishi_people:
		if is_valid(record):return {"error":ERR_UNAVAILABLE,"required_original_va":0x407ce0,"field":"Original active UserHeishi training preparation"}
	return {"error":OK}
