class_name San9AudioData
extends RefCounted
## Original PCM WAV source bytes. Playback IDs and timing come from native calls.
## No generated sound, default loop, mixing, resampling, or volume normalization.
const DEFAULT_INDEX := "res://assets/original/audio/index.json"
const NATIVE_RULES := "res://assets/original/art/audio-rules.json"
const MUSIC_INDEX := "res://assets/original/audio/music-index.json"
const Calc = preload("res://scripts/original/san_calc.gd")
var metadata: Dictionary = {}
var rules: Dictionary = {}
var music_metadata: Dictionary = {}
var _bundle: FileAccess
var _music: FileAccess

func load_bundle(path: String = DEFAULT_INDEX) -> Error:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not parsed is Dictionary or int(parsed.get("format_version",0)) != 1:
		return ERR_FILE_UNRECOGNIZED
	var file := FileAccess.open(path.get_base_dir().path_join(str(parsed.bundle)),FileAccess.READ)
	if file == null:
		return FileAccess.get_open_error()
	if file.get_length() != int(parsed.bundle_bytes):
		return ERR_FILE_CORRUPT
	metadata = parsed
	rules = JSON.parse_string(FileAccess.get_file_as_string(NATIVE_RULES))
	for entry: Dictionary in rules.tables.se.entries:
		var key := str(entry.native_filename).replace("\\","/").to_lower()
		if not metadata.members.has(key) or metadata.members[key].source_sha256 != entry.source_sha256:
			return ERR_FILE_CORRUPT
	_bundle = file
	return OK

func effect_source(original_id: int) -> Dictionary:
	assert(original_id >= 0 and original_id < rules.tables.se.entries.size())
	return rules.tables.se.entries[original_id]

func music_source(original_id: int) -> Dictionary:
	assert(original_id >= 0 and original_id < rules.tables.bgm.entries.size())
	return rules.tables.bgm.entries[original_id]

func open_effect(original_id: int) -> AudioStreamWAV:
	return open_wave(str(effect_source(original_id).native_filename))

func load_music_bundle(path: String = MUSIC_INDEX) -> Error:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not parsed is Dictionary or int(parsed.get("format_version",0)) != 1:
		return ERR_FILE_UNRECOGNIZED
	var file := FileAccess.open(path.get_base_dir().path_join(str(parsed.bundle)),FileAccess.READ)
	if file == null:
		return FileAccess.get_open_error()
	if file.get_length() != int(parsed.bundle_bytes):
		return ERR_FILE_CORRUPT
	music_metadata = parsed
	_music = file
	return OK

func open_music(original_id: int) -> AudioStreamWAV:
	assert(_music != null and music_metadata.tracks.has(str(original_id)))
	var source: Dictionary = music_metadata.tracks[str(original_id)]
	assert(music_source(original_id).source_sha256 == source.source_sha256)
	_music.seek(int(source.bundle_offset))
	var bytes := _music.get_buffer(int(source.pcm_bytes))
	var digest := HashingContext.new()
	digest.start(HashingContext.HASH_SHA256)
	digest.update(bytes)
	assert(digest.finish().hex_encode() == str(source.pcm_sha256))
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.stereo = true
	stream.mix_rate = 44100
	stream.data = bytes
	return stream

func native_volume(percent: int) -> int:
	# The original uses unsigned bounds; negative32 values therefore bound100.
	var bounded := mini(percent & 0xffffffff,100)
	return int(rules["volume_conversion"]["values"][bounded])

func native_pan(percent: int) -> int:
	var signed_percent := (percent & 0xffffffff) - (0x100000000 if percent & 0x80000000 else 0)
	return int(rules["pan_conversion"]["values"][clampi(signed_percent,-100,100)+100])

static func positional_controls(point: Vector2i,view: Rect2i=Rect2i(0,0,1024,768)) -> Dictionary:
	#416370's exact viewport margin, then415BD0. Vertical position only gates
	#the RECT; attenuation uses X displacement, not a replacement radial curve.
	var first:=Vector2i(Calc.i32(view.position.x-102),Calc.i32(view.position.y-76))
	var end:=Vector2i(Calc.i32(view.end.x+102),Calc.i32(view.end.y+76))
	return controls_in_rect(point,Rect2i(first,end-first))

static func controls_in_rect(point: Vector2i,rectangle: Rect2i) -> Dictionary:
	#Complete415BD0 arithmetic; native PtInRect excludes right/bottom edges.
	if not rectangle.has_point(point):return {"audible":false,"pan_percent":0,"volume_percent":0}
	var width:=Calc.max_i32(Calc.i32(rectangle.end.x-rectangle.position.x),1)
	var pan:=Calc.i32(Calc.i32(Calc.mul_low32(Calc.i32(point.x-rectangle.position.x),200))/width-100)
	var half:=Calc.max_i32(width/2,1)
	var center:=Calc.i32(rectangle.end.x+rectangle.position.x)/2
	var displacement:=Calc.i32(point.x-center)
	if displacement<0:displacement=Calc.i32(-displacement)
	var volume:=Calc.i32(100-Calc.i32(Calc.mul_low32(displacement,50))/half)
	return {"audible":true,"pan_percent":pan,"volume_percent":volume}

func read_wave(original_relative_filename: String) -> PackedByteArray:
	var key := original_relative_filename.replace("\\","/").to_lower()
	assert(metadata.members.has(key))
	var source: Dictionary = metadata.members[key]
	_bundle.seek(int(source.bundle_offset))
	var bytes := _bundle.get_buffer(int(source.bytes))
	var digest := HashingContext.new()
	digest.start(HashingContext.HASH_SHA256)
	digest.update(bytes)
	assert(digest.finish().hex_encode() == str(source.source_sha256))
	return bytes

func open_wave(original_relative_filename: String) -> AudioStreamWAV:
	return AudioStreamWAV.load_from_buffer(read_wave(original_relative_filename))
