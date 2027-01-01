extends CanvasLayer
## The original four-frame banners preceding the two campaign phases.

signal finished

enum Phase { COMMAND, EXECUTION }

const ART := {Phase.COMMAND: "res://imported/hud/turn-transition/",
	Phase.EXECUTION: "res://imported/hud/execution-transition/"}
const COMPOSITE := preload("res://presentation/hud/phase_transition.gdshader")
const GamePreferences := preload("res://presentation/game_preferences.gd")
const SOUND_CHANNELS := 3

var active := false
var _art: Dictionary[Phase, Dictionary] = {}
var _scene: Array = []
var _textures: Array[Texture2D] = []
var _backdrop := BackBufferCopy.new()
var _image := TextureRect.new()
var _sound_players: Array[AudioStreamPlayer] = []
var _material := ShaderMaterial.new()
var _frame := 0
var _elapsed_ms := 0.0


func _ready() -> void:
	layer = 5
	_backdrop.copy_mode = BackBufferCopy.COPY_MODE_VIEWPORT
	add_child(_backdrop)
	_image.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_material.shader = COMPOSITE
	_material.set_shader_parameter("round_to_rgb8", OS.has_feature("web"))
	_image.material = _material
	add_child(_image)
	for _channel in SOUND_CHANNELS:
		var player := AudioStreamPlayer.new()
		player.bus = GamePreferences.EFFECTS_BUS
		add_child(player)
		_sound_players.append(player)
	hide()


func play(phase: Phase) -> Error:
	if not _art.has(phase):
		var error := _load_art(phase)
		if error != OK:
			return error
	var art := _art[phase]
	_scene = art["frames"]
	_textures = art["textures"]
	active = true
	_frame = 0
	_elapsed_ms = 0.0
	_show_frame()
	show()
	# Keep the previous banner cue when an idle effects channel is available.
	var player := _sound_players[0]
	for candidate: AudioStreamPlayer in _sound_players:
		if not candidate.playing:
			player = candidate
			break
	player.stream = art["sound"]
	player.play()
	return OK


func advance(delta: float) -> void:
	_elapsed_ms += delta * 1000.0
	if floori(_elapsed_ms) <= int(_scene[_frame]["duration_ms"]):
		return
	_elapsed_ms -= floorf(_elapsed_ms)
	_frame += 1
	if _frame == _textures.size():
		finish()
	else:
		_show_frame()


func finish() -> void:
	active = false
	hide()
	finished.emit()


func _load_art(phase: Phase) -> Error:
	var directory: String = ART[phase]
	var manifest: Variant = JSON.parse_string(FileAccess.get_file_as_string(directory + "art.json"))
	if not manifest is Dictionary:
		return ERR_FILE_CORRUPT
	var textures: Array[Texture2D] = []
	for frame: Dictionary in manifest["frames"]:
		var image := OriginalImage.load_png(directory + String(frame["image"]))
		if image.is_empty():
			return ERR_FILE_CORRUPT
		textures.append(ImageTexture.create_from_image(image))
	var sound := AudioStreamWAV.load_from_buffer(FileAccess.get_file_as_bytes(directory + "entrance.wav"))
	if sound == null or textures.is_empty():
		return ERR_FILE_CORRUPT
	_art[phase] = {"frames": manifest["frames"], "textures": textures, "sound": sound}
	return OK


func _show_frame() -> void:
	_image.texture = _textures[_frame]
	_image.size = _image.texture.get_size()
	_image.position = (get_viewport().get_visible_rect().size - _image.size) / 2.0
	_material.set_shader_parameter("additive", _scene[_frame]["additive"])
