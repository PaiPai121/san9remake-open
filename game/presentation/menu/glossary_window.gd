extends CanvasLayer
## Original glossary, manual and contextual help with their shared page controls.

const CampaignButton := preload("res://presentation/hud/campaign_button.gd")
const Art := preload("res://presentation/menu/menu_art.gd")
const TOPIC_COUNT := 12

var active: bool:
	get: return _root.visible

var _root := MapView.WindowPlayback.modal_surface()
var _panel := Control.new()
var _art := Art.new()
var _layout := San9TextLayout.new()
var _font: OriginalFont
var _source: String
var _data: Dictionary
var _topics: Array[TextureButton] = []
var _navigation: Array[TextureButton] = []
var _close_button: TextureButton
var _page_caption: TextureRect
var _body: TextureRect
var _context_heading: TextureRect
var _context := {}
var _group := -1
var _page := 0
var _article := -1


func setup(font: OriginalFont, source: String) -> void:
	layer = 46
	_font = font
	_source = source
	_root.hide()
	add_child(_root)
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_panel)


func open(context_id := -1) -> Error:
	if _data.is_empty():
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(_source))
		if not parsed is Dictionary:
			return ERR_FILE_CORRUPT
		var error := _art.bitmaps.load_bundle()
		if error != OK:
			return error
		error = _layout.load_rules()
		if error != OK:
			return error
		_data = parsed
		_build()
	_context = _data.get("contexts", {}).get(str(context_id), {})
	if context_id >= 0 and _context.is_empty():
		return ERR_INVALID_PARAMETER
	_group = -1
	_page = 0
	_article = -1
	_root.show()
	_refresh()
	if _topics[0].visible:
		_topics[0].grab_focus()
	else:
		_close_button.grab_focus()
	return OK


func _build() -> void:
	_panel.position = _point(_data["position"])
	var extent := _point(_data["size"])
	var base := _art.graphic(int(_data["background"]))
	var crop := Rect2i(Vector2i((base.get_width() - extent.x) / 2, 0), extent)
	_picture(base.get_region(crop), Vector2i.ZERO)
	_picture(_art.frame(_data["frame"], extent), Vector2i.ZERO)
	var contextual := _data.has("contexts")
	if contextual:
		_picture(_art.frame(_data["inset"], Vector2i(288, 264)), Vector2i(24, 104))
		_picture(_art.strip([159, 160, 161], 272), Vector2i(32, 112))
		_picture(_art.strip([156, 157, 158], 120), Vector2i(328, 80))
		_context_heading = TextureRect.new()
		_place_texture(_context_heading, Vector2i(24, 80))
		_picture(_font.render(_bytes(_data["related"]), 16, 7), Vector2i(344, 89))
		_root.gui_input.connect(func(event: InputEvent) -> void:
			if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT and event.pressed:
				_root.accept_event()
				_root.hide())
	else:
		_picture(_art.frame(_data["inset"], Vector2i(424, 264)), Vector2i(24, 104))
		_picture(_art.strip([159, 160, 161], 120), Vector2i(32, 112))
		_picture(_art.strip([159, 160, 161], 272), Vector2i(168, 112))
	_picture(_art.frame(_data["inset"], Vector2i(56, 32)), Vector2i(91, 376))
	var title: Dictionary = _data["title"]
	var title_bar := _art.strip(title["graphics"], int(title["width"]))
	_caption(title_bar, _bytes(title["caption"]), 24, 14, 10)
	_picture(title_bar, _point(title["position"]))
	_page_caption = TextureRect.new()
	_body = TextureRect.new()
	_place_texture(_page_caption, Vector2i(91, 376))
	_place_texture(_body, Vector2i(32 if contextual else 168, 112))
	for index in TOPIC_COUNT:
		var position := Vector2i(336, 118) if contextual else Vector2i(40, 116)
		position.y += index * 20
		var button := _button(position, Vector2i(104, 20), _select_topic.bind(index))
		_topics.append(button)
	for index in 3:
		var nav: Dictionary = _data["navigation"][index]
		var action := _show_index if index == 0 else _move_page.bind(-1 if index == 1 else 1)
		var button := _button(_point(nav["position"]), Vector2i(64, 40), action)
		var graphics: Array = nav["graphics"]
		_set_frames(button, _bytes(nav["caption"]), 16, [13, 7, 7, 15], [0, 9, 9, 0],
			func(frame: int) -> Image: return _art.strip(graphics, 64, frame, 4))
		_navigation.append(button)
	for spec: Dictionary in [_data["close"], _data["corner"]]:
		var artmap := _art.graphic(int(spec["graphic"]))
		var button_size := Vector2i(artmap.get_width() / 4, artmap.get_height())
		var button := _button(_point(spec["position"]), button_size, _root.hide)
		if spec == _data["close"]:
			_close_button = button
		_set_frames(button, _bytes(spec.get("caption", "")), 24, [13, 7, 7, 15], [0, 21, 21, 0],
			func(frame: int) -> Image: return artmap.get_region(Rect2i(Vector2i(frame * button_size.x, 0), button_size)))


func _select_topic(index: int) -> void:
	if not _context.is_empty():
		_article = index
	elif _group == -1:
		_group = index
		_page = 0
	else:
		_article = index
		if _data["tutorial"]:
			_page = 0
	_refresh()


func _move_page(delta: int) -> void:
	_page += delta
	if not _data["tutorial"]:
		_article = -1
	_refresh()
	if _navigation[1].disabled and _navigation[2].disabled and not _navigation[0].disabled:
		_navigation[0].grab_focus()


func _show_index() -> void:
	_group = -1
	if _context.is_empty():
		_page = 0
	_article = -1
	_refresh()
	if _topics[0].visible:
		_topics[0].grab_focus()


func _refresh() -> void:
	var contents: Array = _data["contents"]
	var choices: Array = contents
	var page_count := 1
	var body := ""
	var contextual := not _context.is_empty()
	if contextual:
		var pages: Array = _context["pages"]
		var page: Dictionary = pages[_page]
		page_count = pages.size()
		choices = page["links"]
		body = page["body"]
		var heading: String = _context["caption"]
		if _article >= 0:
			body = choices[_article]["body"]
			heading = choices[_article]["caption"]
			choices = []
		var raw := _bytes(heading)
		var bar := _art.strip(_data["context_title_art"], (raw.size() + 1) * 16)
		_caption(bar, raw, 16, 7, -1)
		_context_heading.texture = ImageTexture.create_from_image(bar)
	elif _group >= 0:
		if _data["tutorial"]:
			choices = contents[_group]["articles"]
			if _article >= 0:
				var pages: Array = choices[_article]["pages"]
				page_count = pages.size()
				body = pages[_page]["body"]
		else:
			var pages: Array = contents[_group]["pages"]
			page_count = pages.size()
			choices = pages[_page]
			if _article >= 0:
				body = choices[_article]["body"]
	_navigation[0].disabled = _article < 0 if contextual else _group < 0
	_navigation[1].disabled = _page == 0 or (contextual and _article >= 0)
	_navigation[2].disabled = _page + 1 == page_count or (contextual and _article >= 0)
	for index in _topics.size():
		var button := _topics[index]
		button.visible = index < choices.size()
		if not button.visible:
			continue
		var styles := [7, 7, 7, 0] if index == _article else [13, 29, 7, 15]
		var outlines := [9, 9, 9, 0] if index == _article else [0, 9, 9, 0]
		_set_frames(button, _bytes(choices[index]["caption"]), 16, styles, outlines,
			func(_frame: int) -> Image: return Image.create_empty(104, 20, false, Image.FORMAT_RGBA8))
	var page_label := Image.create_empty(56, 32, false, Image.FORMAT_RGBA8)
	var page_number := Vector2i(1, 1) if contextual and _article >= 0 else Vector2i(_page + 1, page_count)
	_caption(page_label, ("%d/%d" % [page_number.x, page_number.y]).to_ascii_buffer(), 16, 7, -1)
	_page_caption.texture = ImageTexture.create_from_image(page_label)
	_body.texture = null if body.is_empty() else _article_texture(_bytes(body))


func _article_texture(raw: PackedByteArray) -> ImageTexture:
	var rows := raw.count(10) + 1
	for row in range(rows, 13):
		raw.append(10)
	raw.append(0)
	var text := _layout.layout_bytes(raw, 1, Vector2i(4, (240 - maxi(rows, 13) * 16) / 2), 0, 7, 0)
	var body := Image.create_empty(264, 240, false, Image.FORMAT_RGBA8)
	for glyph: Dictionary in text["commands"]:
		var code := int(glyph["source_code"])
		var bytes := PackedByteArray([code >> 8, code & 255] if code > 255 else [code])
		var flags := int(glyph["flags"])
		var at := Vector2i(glyph["position"])
		var outline := (flags >> 8) & 31 if flags & 0x4000 else -1
		var image := _font.render(bytes, 16, flags & 31, outline)
		if outline >= 0:
			at -= Vector2i.ONE
		body.blend_rect(image, Rect2i(Vector2i.ZERO, image.get_size()), at)
	return ImageTexture.create_from_image(body)


func _button(at: Vector2i, extent: Vector2i, action: Callable) -> TextureButton:
	var button := CampaignButton.new()
	button.position = at
	button.size = extent
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.activated.connect(action.unbind(1))
	_panel.add_child(button)
	return button


func _set_frames(button: TextureButton, raw: PackedByteArray, height: int,
		styles: Array, outlines: Array, build: Callable) -> void:
	var frames: Array[Texture2D] = []
	for state in 4:
		var image: Image = build.call(state)
		if not raw.is_empty():
			_caption(image, raw, height, styles[state], outlines[state], Vector2i.ONE if state == 2 else Vector2i.ZERO)
		frames.append(ImageTexture.create_from_image(image))
	button.texture_normal = frames[0]
	button.texture_hover = frames[1]
	button.texture_focused = frames[1]
	button.texture_pressed = frames[2]
	button.texture_disabled = frames[3]


func _caption(target: Image, raw: PackedByteArray, size: int, style: int, outline: int, offset := Vector2i.ZERO) -> void:
	var ink := _font.render(raw, size, style, outline)
	target.blend_rect(ink, Rect2i(Vector2i.ZERO, ink.get_size()), (target.get_size() - ink.get_size()) / 2 + offset)


func _picture(image: Image, at: Vector2i) -> void:
	var item := TextureRect.new()
	item.texture = ImageTexture.create_from_image(image)
	_place_texture(item, at)


func _place_texture(item: TextureRect, at: Vector2i) -> void:
	item.position = at
	item.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.add_child(item)


func _unhandled_key_input(event: InputEvent) -> void:
	if active and event is InputEventKey and event.keycode == KEY_ESCAPE and not event.pressed:
		_root.hide()
		get_viewport().set_input_as_handled()


static func _bytes(value: String) -> PackedByteArray:
	return value.hex_decode()


static func _point(value: Array) -> Vector2i:
	return Vector2i(int(value[0]), int(value[1]))
