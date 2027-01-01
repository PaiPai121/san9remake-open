extends Control
## The original soundtrack gallery, playing the track selected on its two panels.

signal closed

const CampaignButton := preload("res://presentation/hud/campaign_button.gd")
const Art := preload("res://presentation/menu/menu_art.gd")
const Music := preload("res://presentation/campaign_music.gd")
const SOURCE := "res://assets/original/art/music-gallery.json"

var _art := Art.new()
var _profile: Dictionary
var _font: OriginalFont
var _music: Music
var _tracks: Array[TextureButton] = []
var _return: TextureButton
var _note: TextureRect
var _note_frames: Array[Texture2D] = []
var _note_started := -1
var _playing := -1


func setup(music: Music, font: OriginalFont) -> Error:
	var error := _art.bitmaps.load_bundle()
	if error != OK:
		return error
	var messages := San9TextData.new()
	error = messages.load_bundle()
	if error != OK:
		return error
	_music = music
	_font = font
	_profile = JSON.parse_string(FileAccess.get_file_as_string(SOURCE))
	for layer: Dictionary in _profile["layers"]:
		var image := _graphic(int(layer["graphic"]))
		var width := image.get_width() / int(layer.get("columns", 1))
		_picture(image.get_region(Rect2i(0, 0, width, image.get_height())), _point(layer["position"]))
	var title: Dictionary = _profile["title"]
	_picture(_graphic(int(title["graphic"])), _point(title["position"]))
	_picture(_font.render(String(title["caption"]).hex_decode(), 24, 7, 8), _point(title["caption_position"]) - Vector2i.ONE)
	for spec: Dictionary in _profile["tracks"]:
		var index := int(spec["id"])
		_tracks.append(_button(spec, _profile["inactive"], _select_track.bind(index)))
	var back: Dictionary = _profile["close"]
	_return = _button(back, back, func() -> void: closed.emit())
	var note_sheet := _graphic(int(_profile["selection_graphic"]))
	for frame in 4:
		_note_frames.append(ImageTexture.create_from_image(note_sheet.get_region(Rect2i(frame * 28, 0, 28, 28))))
	_note = _picture(note_sheet.get_region(Rect2i(0, 0, 28, 28)), _point(_profile["selection_start"]))
	var message: PackedByteArray = messages.literal_message(int(_profile["help"]))["display_bytes"]
	var hint := _font.render(message.slice(0, message.find(0)), 16, 7, 0)
	var help := _art.strip([165, 166, 167], hint.get_width() + 118)
	help.blend_rect(hint, Rect2i(Vector2i.ZERO, hint.get_size()), (help.get_size() - hint.get_size()) / 2)
	_picture(help, Vector2i((1024 - help.get_width()) / 2, 731))
	_tracks[0].grab_focus()
	return OK


func _select_track(index: int) -> void:
	if _playing >= 0:
		_set_button_art(_tracks[_playing], _profile["tracks"][_playing], _profile["inactive"])
	var spec: Dictionary = _profile["tracks"][index]
	_set_button_art(_tracks[index], spec, _profile["selected"])
	_playing = index
	_note.position = Vector2i(18 if index < 12 else 762, int(spec["position"][1]) + 18)
	_note_started = Time.get_ticks_msec()
	_music.stop_track()
	_music.play_track(index)


func _process(_delta: float) -> void:
	if _note_started >= 0:
		var step := (Time.get_ticks_msec() - _note_started) / int(_profile["selection_interval_ms"])
		_note.texture = _note_frames[step % _note_frames.size()]


func _button(spec: Dictionary, styles: Dictionary, action: Callable) -> TextureButton:
	var button := CampaignButton.new()
	button.position = _point(spec["position"])
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_set_button_art(button, spec, styles)
	button.activated.connect(action.unbind(1))
	add_child(button)
	return button


func _set_button_art(button: TextureButton, spec: Dictionary, styles: Dictionary) -> void:
	var source := _graphic(int(spec["graphic"]))
	var extent := _point(spec["size"])
	var caption := String(spec["caption"]).hex_decode()
	var frames: Array[Texture2D] = []
	for frame in 4:
		var image := source.get_region(Rect2i(frame * extent.x, 0, extent.x, extent.y))
		var ink := _font.render(caption, 24, int(styles["colors"][frame]), int(styles["outlines"][frame]))
		var at := _point(spec["caption_position"]) - Vector2i.ONE if spec.has("caption_position") else (extent - ink.get_size()) / 2
		if frame == 2:
			at += Vector2i.ONE
		image.blend_rect(ink, Rect2i(Vector2i.ZERO, ink.get_size()), at)
		frames.append(ImageTexture.create_from_image(image))
	button.texture_normal = frames[0]
	button.texture_hover = frames[1]
	button.texture_focused = frames[1]
	button.texture_pressed = frames[2]
	button.texture_disabled = frames[3]
	var hit := BitMap.new()
	hit.create_from_image_alpha(frames[0].get_image())
	button.texture_click_mask = hit


func _graphic(id: int) -> Image:
	return _art.graphic(id, _profile["art"][str(id)]["source"], false, true)


func _picture(image: Image, at: Vector2i) -> TextureRect:
	var picture := TextureRect.new()
	picture.texture = ImageTexture.create_from_image(image)
	picture.position = at
	picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(picture)
	return picture


static func _point(values: Array) -> Vector2i:
	return Vector2i(int(values[0]), int(values[1]))
