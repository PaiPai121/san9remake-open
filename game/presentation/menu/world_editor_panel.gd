extends CanvasLayer
## Shared drawing and input surfaces for the original PK detail windows.

const CampaignButton := preload("res://presentation/hud/campaign_button.gd")
const Art = preload("res://presentation/menu/world_editor_skin.gd")
const CAPTION := [1362, 1363, 1364]
const VALUE := [1325, 1325, 1326]
const FIELD := [1333, 1334, 1335]
const CLOSE := [1297, 1298, 1299]
const RESET := [1300, 1301, 1302]

var _font: OriginalFont
var _art := Art.new()
var _text := San9TextData.new()
var _detail_page: Control
var _body: Control
var _hint: TextureRect
var _hint_default: int


func _begin_detail(root: Control, frame: Texture2D, origin: Vector2i) -> void:
	if _detail_page == null:
		_detail_page = preload("res://presentation/desktop_window.gd").centered_content(root)
	else:
		_detail_page.remove_child(_body)
		_body.queue_free()
	_body = Control.new()
	_body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_body.position = origin
	_detail_page.add_child(_body)
	_add_texture(frame, Vector2i.ZERO)


func _add_hint(id: int) -> void:
	_hint_default = id
	_hint = TextureRect.new()
	_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_body.add_child(_hint)
	_set_hint(id)


func _label(raw: PackedByteArray, rect: Rect2i, size: int, right := false) -> void:
	if raw.is_empty():
		return
	var image := _font.render(raw, size, 7, 0)
	var x := rect.size.x - image.get_width() - 3 if right else (rect.size.x - image.get_width()) / 2
	_add_texture(ImageTexture.create_from_image(image), rect.position + Vector2i(x, (rect.size.y - image.get_height()) / 2))


func _plate(parts: Array, raw: PackedByteArray, rect: Rect2i, right := false) -> void:
	_add_texture(ImageTexture.create_from_image(_art.strip(parts, rect.size.x)), rect.position)
	_label(raw, rect, 16, right)


func _add_texture(texture: Texture2D, at: Vector2i) -> void:
	var node := TextureRect.new()
	node.position = at
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	node.texture = texture
	_body.add_child(node)


func _button(parts: Array, raw: PackedByteArray, at: Vector2i, width: int, size: int, action: Callable, hint := -1, disabled := false, selected := false) -> TextureButton:
	var frames: Array[Texture2D] = []
	for i in 4:
		var image := _art.strip(parts, width, 2 if selected and i == 0 else i, 4, true)
		var glyphs := _font.render(raw, size, 2 if i == 3 else 7, 0)
		var offset := (image.get_size() - glyphs.get_size()) / 2
		if i == 2 or (selected and i == 0):
			offset += Vector2i(2, 2)
		image.blend_rect(glyphs, Rect2i(Vector2i.ZERO, glyphs.get_size()), offset)
		frames.append(ImageTexture.create_from_image(image))
	var button := _texture_button(frames, at, action, disabled)
	if hint >= 0:
		button.mouse_entered.connect(_set_hint.bind(hint, disabled))
		button.mouse_exited.connect(_set_hint.bind(_hint_default))
	return button


func _icon(graphic: int, at: Vector2i, action: Callable, disabled := false) -> void:
	var image := _art.graphic(graphic)
	var frame_width := image.get_width() / 4
	var frames: Array[Texture2D] = []
	for i in 4:
		frames.append(ImageTexture.create_from_image(image.get_region(Rect2i(i * frame_width, 0, frame_width, image.get_height()))))
	_texture_button(frames, at, action, disabled)


func _texture_button(frames: Array[Texture2D], at: Vector2i, action: Callable, disabled: bool) -> TextureButton:
	var button := CampaignButton.new()
	button.position = at
	button.texture_normal = frames[0]
	button.texture_hover = frames[1]
	button.texture_focused = frames[1]
	button.texture_pressed = frames[2]
	button.texture_disabled = frames[3]
	button.disabled = disabled
	button.activated.connect(action.unbind(1))
	_body.add_child(button)
	return button


func _set_hint(id: int, disabled := false) -> void:
	var raw: PackedByteArray = _text.literal_message(id)["display_bytes"]
	var glyphs := _font.render(raw.slice(0, -1), 16, 2 if disabled else 7, 0)
	var image := _art.strip([165, 166, 167], glyphs.get_width() + 120)
	image.blend_rect(glyphs, Rect2i(Vector2i.ZERO, glyphs.get_size()), (image.get_size() - glyphs.get_size()) / 2)
	_hint.texture = ImageTexture.create_from_image(image)
	_hint.position = Vector2((1024 - image.get_width()) / 2 - int(_body.position.x), 736 - int(_body.position.y))


