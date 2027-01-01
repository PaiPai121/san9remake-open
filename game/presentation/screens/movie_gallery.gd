extends Control
## The original three-page exhibition of unlocked event and ending movies.

signal play_requested(movie: int)
signal closed

const CampaignButton := preload("res://presentation/hud/campaign_button.gd")
const Art := preload("res://presentation/menu/menu_art.gd")
const Preferences := preload("res://presentation/game_preferences.gd")
const SOURCE := "res://assets/original/art/movie-gallery.json"

var _art := Art.new()
var _text := San9TextData.new()
var _profile: Dictionary
var _font: OriginalFont
var _page := 0
var _rows: Array[TextureButton] = []
var _tabs: Array[TextureButton] = []
var _return: TextureButton
var _preview: TextureRect
var _help: TextureRect


func setup(font: OriginalFont, index: int) -> Error:
	var error := _art.bitmaps.load_bundle()
	if error != OK:
		return error
	error = _text.load_bundle()
	if error != OK:
		return error
	_profile = JSON.parse_string(FileAccess.get_file_as_string(SOURCE))
	_font = font
	for layer: Dictionary in _profile["layers"]:
		_picture(_graphic(int(layer["graphic"])), _point(layer["position"]))
	var title: Dictionary = _profile["title"]
	_picture(_graphic(int(title["graphic"])), _point(title["position"]))
	_picture(_font.render(String(title["caption"]).hex_decode(), 24, 7, 8), _point(title["caption_position"]) - Vector2i.ONE)
	_preview = _picture(null, _point(_profile["preview_position"]))
	move_child(_preview, 1)
	var label: Dictionary = _profile["page_caption"]
	_picture(_font.render(String(label["bytes"]).hex_decode(), 16, 18), _point(label["position"]))
	for row in 5:
		var spec: Dictionary = _profile["pages"][0][row]
		var button := _button(spec, _play.bind(row))
		button.mouse_entered.connect(_point_at.bind(row))
		button.focus_entered.connect(_point_at.bind(row))
		button.mouse_exited.connect(_show_hint.bind(false))
		_rows.append(button)
	for tab in 3:
		var spec: Dictionary = _profile["tabs"][tab]
		var button := _button(spec, _show_page.bind(tab))
		button.toggle_mode = true
		_skin(button, spec, _profile["tab_styles"], 24, true)
		button.focus_entered.connect(_show_hint.bind(false))
		_tabs.append(button)
	var back: Dictionary = _profile["close"]
	_return = _button(back, func() -> void: closed.emit())
	_skin(_return, back, back, 24, true)
	_help = _picture(null, Vector2i(0, 731))
	_show_page(index)
	return OK


func _show_page(index: int) -> void:
	_page = index
	var entries: Array = _profile["pages"][_page]
	var first := -1
	for row in _rows.size():
		var entry: Dictionary = entries[row]
		var enabled := Preferences.movie_seen(int(entry["id"]))
		_skin(_rows[row], entry, _profile["row_styles"], 24, enabled)
		_rows[row].disabled = not enabled
		if enabled and first < 0:
			first = row
	for tab in _tabs.size():
		_tabs[tab].set_pressed_no_signal(tab == _page)
	_point_at(first)
	if first >= 0:
		_rows[first].grab_focus()
	else:
		_tabs[_page].grab_focus()


func _point_at(row: int) -> void:
	var available := row >= 0 and not _rows[row].disabled
	_preview.texture = ImageTexture.create_from_image(_graphic(int(_profile["pages"][_page][row]["preview"]))) if available else null
	_show_hint(available)


func _show_hint(available: bool) -> void:
	var raw: PackedByteArray = _text.literal_message(int(_profile["help"][int(available)]))["display_bytes"]
	var ink := _font.render(raw.slice(0, raw.find(0)), 16, 7, 0)
	var plate := _art.strip([165, 166, 167], ink.get_width() + 118)
	plate.blend_rect(ink, Rect2i(Vector2i.ZERO, ink.get_size()), (plate.get_size() - ink.get_size()) / 2)
	_help.position.x = (1024 - plate.get_width()) / 2
	_help.texture = ImageTexture.create_from_image(plate)


func _play(row: int) -> void:
	play_requested.emit(int(_profile["pages"][_page][row]["id"]))


func _button(spec: Dictionary, action: Callable) -> TextureButton:
	var button := CampaignButton.new()
	button.position = _point(spec["position"])
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.activated.connect(action.unbind(1))
	add_child(button)
	return button


func _skin(button: TextureButton, spec: Dictionary, styles: Dictionary, font_size: int, labelled: bool) -> void:
	var sheet := _graphic(int(spec["graphic"]))
	var extent := _point(spec["size"])
	var frames: Array[Texture2D] = []
	for frame in 4:
		var image := sheet.get_region(Rect2i(frame * extent.x, 0, extent.x, extent.y))
		if labelled:
			var color := int(styles["colors"][frame])
			var outline := int(styles["outlines"][frame])
			var ink := _font.render(String(spec["caption"]).hex_decode(), font_size, color, outline)
			var at := Vector2i(127, 47) if spec.has("preview") else (extent - ink.get_size()) / 2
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
	if image != null:
		picture.texture = ImageTexture.create_from_image(image)
	picture.position = at
	picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(picture)
	return picture


static func _point(values: Array) -> Vector2i:
	return Vector2i(int(values[0]), int(values[1]))
