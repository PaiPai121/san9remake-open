extends CanvasLayer
## Original centered selection window for campaign decisions.

enum Choice { QUIT, COMPUTER, CANCEL }
signal selected(choice: int)

const CampaignButton := preload("res://presentation/hud/campaign_button.gd")
const Art := preload("res://presentation/menu/menu_art.gd")
const PROFILE := "res://assets/original/art/hud-menus.json"

var active: bool:
	get: return _root != null and _root.visible

var _body: Control
var _root: Control
var _frame: TextureRect
var _art := Art.new()
var _text_layout := San9TextLayout.new()
var _font: OriginalFont
var _layout: Dictionary
var _buttons: Array[TextureButton] = []
var _question: TextureRect
var _cancel_index := -1


func setup(font: OriginalFont) -> void:
	_font = font
	layer = 58
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_STOP
	_root.hide()
	add_child(_root)
	_body = MapView.WindowPlayback.centered_content(_root)
	_frame = TextureRect.new()
	_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_body.add_child(_frame)
	_question = TextureRect.new()
	_question.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_body.add_child(_question)


func open(quit_caption: PackedByteArray, computer_caption: PackedByteArray) -> Error:
	var error := _load_art()
	if error != OK:
		return error
	var captions: Array[PackedByteArray] = [quit_caption, computer_caption, String(_layout["cancel"]).hex_decode()]
	captions[Choice.CANCEL].append(0)
	return open_choices(captions, PackedByteArray(), Choice.CANCEL)


func _load_art() -> Error:
	if _layout.is_empty():
		var error := _art.bitmaps.load_bundle()
		if error != OK:
			return error
		error = _text_layout.load_rules()
		if error != OK:
			return error
		var profile: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(PROFILE))
		_layout = profile["exit_options"]
	return OK


func open_choices(captions: Array[PackedByteArray], question: PackedByteArray, cancel_index := -1) -> Error:
	var error := _load_art()
	if error != OK:
		return error
	_cancel_index = cancel_index
	var heading: Dictionary = {}
	var width := 0
	var question_height := 0
	if not question.is_empty():
		heading = _text_layout.layout_bytes(question, 0, Vector2i.ZERO, 0, 7, 0)
		width = int(heading["size"].x)
		question_height = int(heading["size"].y)
	for caption in captions:
		var line := _text_layout.layout_bytes(caption, 0, Vector2i.ZERO, 0, 7, 0)
		width = maxi(width, int(line["size"].x) + 96)
	var content_height := captions.size() * 40 + (question_height if question_height > 0 else -8)
	var content := Vector2i(width, content_height)
	var origin := (Vector2i(1024, 768) - content) / 2
	var extent := Vector2i((content.x + 23) / 24 * 24 + 192, (content.y + 23) / 24 * 24 + 112)
	var chrome := _art.frame([172, 173, 174, 175, 176, 177, 178, 179, 180], extent)
	_frame.position = origin - Vector2i(96, 56)
	_frame.texture = ImageTexture.create_from_image(chrome)
	_frame.size = extent
	_question.visible = question_height > 0
	if _question.visible:
		var image := Image.create_empty(width, question_height, false, Image.FORMAT_RGBA8)
		_draw_glyphs(image, heading, Vector2i.ZERO)
		_question.texture = ImageTexture.create_from_image(image)
		_question.position = origin
	for button in _buttons:
		_body.remove_child(button)
		button.queue_free()
	_buttons.clear()
	for index in captions.size():
		var button := choice_button(captions[index], width)
		var text_offset := question_height + 16 if question_height > 0 else 0
		button.position = origin + Vector2i(0, text_offset + index * 40)
		button.activated.connect(_choose.bind(index).unbind(1))
		_body.add_child(button)
		_buttons.append(button)
	_root.show()
	_buttons[0].grab_focus()
	return OK


func choice_button(caption: PackedByteArray, width: int) -> CampaignButton:
	var button := CampaignButton.new()
	button.texture_normal = _button_texture(caption, width, 0)
	button.texture_hover = _button_texture(caption, width, 1)
	button.texture_focused = button.texture_hover
	button.texture_pressed = _button_texture(caption, width, 2)
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	return button


func _button_texture(caption: PackedByteArray, width: int, state: int) -> ImageTexture:
	var base := _art.strip(_layout["graphics"], width, state, 4)
	var row := Image.create_empty(width, 40, false, Image.FORMAT_RGBA8)
	row.blit_rect(base, Rect2i(Vector2i.ZERO, base.get_size()), Vector2i(0, 4))
	var style := int(_layout["caption_colors"][state])
	var outline := int(_layout["outlines"][state])
	var line := _text_layout.layout_bytes(caption, 0, Vector2i.ZERO, 0, style, 0x4000 | (outline << 8))
	var offset := (row.get_size() - Vector2i(line["size"])) / 2
	if state == 2:
		var shift: Array = _layout["press_offset"]
		offset += Vector2i(int(shift[0]), int(shift[1]))
	_draw_glyphs(row, line, offset)
	return ImageTexture.create_from_image(row)


func _draw_glyphs(row: Image, line: Dictionary, offset: Vector2i) -> void:
	for glyph: Dictionary in line["commands"]:
		var code := int(glyph["source_code"])
		var raw := PackedByteArray([code >> 8, code & 255] if code > 255 else [code])
		var flags := int(glyph["flags"])
		var edge := (flags >> 8) & 31 if (flags & 0x4000) != 0 else -1
		var ink := _font.render(raw, 24, flags & 31, edge)
		var at := offset + Vector2i(glyph["position"]) - (Vector2i.ONE if edge >= 0 else Vector2i.ZERO)
		row.blend_rect(ink, Rect2i(Vector2i.ZERO, ink.get_size()), at)


func _unhandled_key_input(event: InputEvent) -> void:
	if not active or not event is InputEventKey or not event.pressed:
		return
	if event.keycode == KEY_ESCAPE:
		if _cancel_index >= 0:
			_choose(_cancel_index)
		get_viewport().set_input_as_handled()
	elif event.keycode in [KEY_UP, KEY_DOWN]:
		var focus := _buttons.find(get_viewport().gui_get_focus_owner())
		var next := posmod(focus + (1 if event.keycode == KEY_DOWN else -1), _buttons.size())
		_buttons[next].grab_focus()
		get_viewport().set_input_as_handled()


func _choose(choice: int) -> void:
	_root.accept_event()
	_root.hide()
	selected.emit(choice)
