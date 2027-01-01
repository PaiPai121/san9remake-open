class_name BushoMessage
extends "res://presentation/menu/ordinary_message.gd"
## Officer dialogue uses the same pagination as ordinary messages, with the
## original portrait, name plates, and source animation.

const BUSHO_PROMPTS := [452, 452, 452, 452, 452, 452, 452, 447, 448, 449, 450, 449, 450, 451]
const BUNDLE_SOUNDS := [4, 5, 9, 17]

var alternate_portraits: Dictionary = {}
var _portrait: Texture2D
var _name: PackedByteArray
var _force_name: PackedByteArray
var _name_texture: Texture2D
var _name_shadow: Texture2D
var _force_texture: Texture2D
var _force_shadow: Texture2D


func portrait_path(id: int) -> String:
	return DIR + "portrait_%d%s.png" % [id, "_bank_1" if alternate_portraits.has(str(id)) else ""]


func prefetch_speech(lines: Array) -> void:
	if lines.is_empty():
		return
	var web := JavaScriptBridge.get_interface("san9Backdrop")
	if web == null:
		return
	for graphic in [168, 169, 170, 171, 447, 448, 449, 450, 451, 452]:
		web.prefetchSpeech("graphic_%d.png" % graphic)
	for line: Dictionary in lines:
		web.prefetchSpeech(portrait_path(line["portrait"]).get_file())


func open_speech(text: PackedByteArray, portrait_id: int, name: PackedByteArray, force_name: PackedByteArray, sound_id: int, wait_seconds: float) -> bool:
	var pages := _split_pages(text)
	var path := portrait_path(portrait_id)
	if pages.is_empty() or not FileAccess.file_exists(path) or (sound_id not in BUNDLE_SOUNDS and sound_id not in [8, 14, 19, 150, 170]):
		return false
	_pages = pages
	_page = 0
	_base = Vector2i(168, 260)
	_text_rect = Rect2i(_base + Vector2i(264, 124), Vector2i.ZERO)
	_start_clock(wait_seconds, BUSHO_PROMPTS)
	if not _validate_pages():
		return false
	_portrait = ImageTexture.create_from_image(OriginalImage.load_png(path))
	_name = _trim(name)
	_force_name = _trim(force_name)
	_name_texture = ImageTexture.create_from_image(_font.render(_name, 24, 7))
	_name_shadow = ImageTexture.create_from_image(_font.render(_name, 24, 0))
	if not _force_name.is_empty():
		_force_texture = ImageTexture.create_from_image(_font.render(_force_name, 16, 7))
		_force_shadow = ImageTexture.create_from_image(_font.render(_force_name, 16, 0))
	if sound_id != 170:
		if sound_id in BUNDLE_SOUNDS:
			var audio := San9AudioData.new()
			if audio.load_bundle() != OK:
				return false
			_sound.stream = audio.open_effect(sound_id)
		else:
			var sound_path := "res://imported/pk-training/effect_150.wav" if sound_id == 150 else DIR + "sound_%d.wav" % sound_id
			_sound.stream = AudioStreamWAV.load_from_buffer(FileAccess.get_file_as_bytes(sound_path))
		if _sound.stream == null:
			return false
	_root.show()
	_root.grab_focus()
	if sound_id != 170:
		_sound.play()
	_root.queue_redraw()
	return true


func _draw_content() -> void:
	_root.draw_texture(_portrait, Vector2(_base + Vector2i(48, 40)))
	_root.draw_texture(_texture(168), Vector2(_base))
	for column in 7:
		_root.draw_texture(_texture(169), Vector2(_base + Vector2i(376 + column * 24, 72)))
	_root.draw_texture(_texture(170), Vector2(_base + Vector2i(544, 72)))
	if not _force_name.is_empty():
		_root.draw_texture(_texture(171), Vector2(_base + Vector2i(328, 32)))
		_draw_name(_force_texture, _force_shadow, _base + Vector2i(340, 64), Vector2i(88, 24), _font.measure(_force_name, 16), 16)
	_draw_name(_name_texture, _name_shadow, _base + Vector2i(236, 56), Vector2i(104, 32), _font.measure(_name, 24), 24)
	for glyph: Dictionary in _glyphs:
		_root.draw_texture(glyph["texture"], Vector2(_text_rect.position + glyph["position"]))
	_root.draw_texture(_texture(_prompt_frames[_prompt]), Vector2(_base + Vector2i(464, 192)))


func _draw_name(text: Texture2D, shadow: Texture2D, origin: Vector2i, box: Vector2i, width: int, height: int) -> void:
	var position := origin + Vector2i((box.x - width) / 2, (box.y - height) / 2)
	_root.draw_texture(shadow, Vector2(position + Vector2i.ONE))
	_root.draw_texture(text, Vector2(position))


static func _trim(raw: PackedByteArray) -> PackedByteArray:
	var end := raw.find(0)
	return raw if end < 0 else raw.slice(0, end)
