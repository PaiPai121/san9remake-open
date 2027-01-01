extends RefCounted
## Original captions shared by the map tooltip and the city command panel.

var messages := San9TextData.new()
var columns := San9SelectionRow.new()
var statuses: Array[PackedByteArray] = []
var _captions: Dictionary[int, PackedByteArray] = {}


func _init() -> void:
	var error := messages.load_bundle()
	if error == OK:
		error = columns.load_original(messages)
	assert(error == OK, "Cannot read original map information columns")
	var schema: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/original/scenarios/schema.json"))
	for status: Dictionary in schema["military_status_labels"]:
		statuses.append(String(status["raw_hex"]).hex_decode())


func caption(metadata: PackedByteArray) -> PackedByteArray:
	var id := metadata.decode_u32(4)
	if not _captions.has(id):
		_captions[id] = messages.literal_message(id)["display_bytes"]
	return _captions[id]
