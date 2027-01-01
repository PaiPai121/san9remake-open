extends CanvasLayer
## The original compact officer card shown when an officer offers service.

signal answered(accepted: bool)

const ART := "res://imported/messages/audience/"
const CampaignButton := preload("res://presentation/hud/campaign_button.gd")

var _font: OriginalFont
var _root := MapView.WindowPlayback.modal_surface()
var _buttons: Array[TextureButton] = []
var _custom: Array[TextureRect] = []
var _art: Dictionary
var _escape_declines := true
var _person_card: PatrolPersonView


func setup(font: OriginalFont, art_path := ART, escape_declines := true) -> void:
	_font = font
	_escape_declines = escape_declines
	_art = JSON.parse_string(FileAccess.get_file_as_string(art_path + "art.json"))
	layer = 60
	add_child(_root)
	_root.gui_input.connect(_on_input)
	_picture(_audience_frame(art_path), _point(_art["position"]))
	# Older audience and captive layouts omit the card anchor. All three
	# decisions use the same layout, including the name and four-axis chart.
	var card_anchor: Array = _art.get("portrait_card", [])
	_person_card = PatrolPersonView.new()
	_person_card.position = _point(_art["origin"]) + (_point(card_anchor) if card_anchor.size()==2 else Vector2(100, 0))
	_root.add_child(_person_card)
	_person_card.setup(_font)
	for entry: Dictionary in _art["buttons"]:
		var button := CampaignButton.new()
		button.texture_normal = _texture(art_path + String(entry["files"][0]))
		button.texture_hover = _texture(art_path + String(entry["files"][1]))
		button.texture_focused = button.texture_hover
		button.texture_pressed = _texture(art_path + String(entry["files"][2]))
		button.position = _point(entry["position"])
		button.texture_click_mask = CampaignButton.click_mask(button.texture_normal)
		var accepted := _buttons.is_empty()
		button.activated.connect(_answer.bind(accepted).unbind(1))
		_root.add_child(button)
		_buttons.append(button)
	var help := _font.render(String(_art["help"]).hex_decode(), 16, 7)
	_picture(ImageTexture.create_from_image(help), Vector2(12, 738))
	_root.hide()


func _audience_frame(art_path: String) -> ImageTexture:
	var frame := OriginalImage.load_png(art_path + "frame.png")
	# Both cards share a baked-in corrupt heading. Borrow the clean part of the
	# same ribbon; discovery has its own intact title and needs no correction.
	if art_path == ART or art_path == "res://imported/messages/captive_ruler/":
		# Use the shared compact stat panel for the older flat layout.
		var layout := OriginalImage.load_png("res://imported/messages/discovery/frame.png")
		var body := Rect2i(74, 85, 422, 133)
		frame.blit_rect(layout, body, body.position)
		var ribbon := frame.get_region(Rect2i(101, 29, 42, 24))
		for x in [148, 190]:
			frame.blit_rect(ribbon, Rect2i(Vector2i.ZERO, ribbon.get_size()), Vector2i(x, 29))
		# 決定登庸 / 俘虜處置
		var title := "a84da977b56eb165" if art_path == ART else "ab52b8b8b342b86d"
		var text := _font.render(title.hex_decode(), 24, 14)
		frame.blend_rect(text, Rect2i(Vector2i.ZERO, text.get_size()), Vector2i(190 - text.get_width() / 2, 29))
	return ImageTexture.create_from_image(frame)


func open(state: GameState, person: GameState.Person) -> void:
	var origin := _point(_art["origin"])
	_person_card.set_person(state, person)
	var values := [person.effective_leadership, person.effective_strength, person.effective_intelligence, person.effective_politics]
	for index in values.size():
		var raw := str(values[index]).to_ascii_buffer()
		var point := origin + Vector2(402 - _font.measure(raw, 16), 4 + index * 32)
		if index == _custom.size():
			_custom.append(_label(raw, point, 16))
		else:
			var label := _custom[index]
			label.texture = ImageTexture.create_from_image(_font.render(raw, 16, 7))
			label.reset_size()
			label.position = point
	_root.show()
	_buttons[0].grab_focus()


func _on_input(event: InputEvent) -> void:
	if _escape_declines and event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE:
		_answer(false)
		_root.accept_event()


func _answer(accepted: bool) -> void:
	if not _root.visible: return
	_root.hide()
	answered.emit(accepted)


func _label(raw: PackedByteArray, point: Vector2, height: int) -> TextureRect:
	return _picture(ImageTexture.create_from_image(_font.render(raw, height, 7)), point)


func _picture(texture: Texture2D, point: Vector2) -> TextureRect:
	var rect := TextureRect.new()
	rect.texture = texture
	rect.position = point
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(rect)
	return rect


static func _texture(path: String) -> ImageTexture:
	return ImageTexture.create_from_image(OriginalImage.load_png(path))


static func _point(raw: Array) -> Vector2:
	return Vector2(raw[0], raw[1])
