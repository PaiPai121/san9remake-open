extends CanvasLayer
## Original version, copyright, and publisher information.

const CampaignButton := preload("res://presentation/hud/campaign_button.gd")
const Art = preload("res://presentation/menu/menu_art.gd")
const SOURCE := "res://assets/original/art/version-window.json"

var active: bool:
	get: return _root.visible

var _root := MapView.WindowPlayback.modal_surface()
var _art := Art.new()
var _font: OriginalFont
var _accept: TextureButton


func setup(font: OriginalFont) -> void:
	layer = 46
	_font = font
	_root.hide()
	add_child(_root)


func open() -> Error:
	if _accept == null:
		var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(SOURCE))
		if not data is Dictionary:
			return ERR_FILE_CORRUPT
		var error := _art.bitmaps.load_bundle()
		if error != OK:
			return error
		_build(data)
	_root.show()
	_accept.grab_focus()
	return OK


func _build(data: Dictionary) -> void:
	var base_size := _point(data["background"]["size"])
	var base := _art.graphic(116)
	_picture(base.get_region(Rect2i((base.get_width() - base_size.x) / 2, 0, base_size.x, base_size.y)),
		_point(data["background"]["position"]))
	var border: Dictionary = data["border"]
	_picture(_art.frame(border["tiles"], _point(border["size"])), _point(border["position"]))
	var title: Dictionary = data["title"]
	_picture(_art.strip([144, 145, 146], int(title["width"])), _point(title["position"]))
	_caption(title, 14, 10, 12)
	for plate: Dictionary in data["plates"]:
		_picture(_art.frame(range(134, 143), _point(plate["size"])), _point(plate["position"]))
	for logo: Dictionary in data["logos"]:
		_picture(_art.graphic(int(logo["graphic"]), logo.get("binding", [])), _point(logo["position"]))
	for line: Dictionary in data["lines"]:
		_caption(line, 7, 0, 0)
	for link: Dictionary in data["links"]:
		_link(link)
	_accept = _button(data["accept"])
	_button(data["close"])


func _caption(spec: Dictionary, style: int, outline: int, y: int) -> void:
	var image := _font.render(String(spec["caption"]).hex_decode(), 24, style, outline)
	var at := _point(spec["position"]) + Vector2i((int(spec["width"]) - image.get_width()) / 2, y)
	_picture(image, at)


func _link(spec: Dictionary) -> void:
	var position := _point(spec["position"])
	var size := _point(spec["size"])
	var address: String = spec["address"]
	var image := _font.render(address.to_ascii_buffer(), 16, 7)
	_picture(image, position + Vector2i((size.x - image.get_width()) / 2, 0))
	var button := CampaignButton.new()
	button.position = position
	button.size = size
	button.focus_mode = Control.FOCUS_NONE
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.activated.connect(func(_at: Vector2) -> void: OS.shell_open(address))
	_root.add_child(button)


func _button(spec: Dictionary) -> TextureButton:
	var button := CampaignButton.new()
	button.position = _point(spec["position"])
	var strip := _art.graphic(int(spec["graphic"]))
	var size := Vector2i(strip.get_width() / 4, strip.get_height())
	var images: Array[ImageTexture] = []
	for frame in 3:
		var image := strip.get_region(Rect2i(Vector2i(size.x * frame, 0), size))
		if spec.has("caption"):
			var label := _font.render(String(spec["caption"]).hex_decode(), 24,
				13 if frame == 0 else 7, 0 if frame == 0 else 21)
			var at := (size - label.get_size()) / 2 + (Vector2i(2, 2) if frame == 2 else Vector2i.ZERO)
			image.blend_rect(label, Rect2i(Vector2i.ZERO, label.get_size()), at)
		images.append(ImageTexture.create_from_image(image))
	button.texture_normal = images[0]
	button.texture_hover = images[1]
	button.texture_focused = images[1]
	button.texture_pressed = images[2]
	button.activated.connect(_root.hide.unbind(1))
	_root.add_child(button)
	return button


func _picture(image: Image, at: Vector2i) -> void:
	var item := TextureRect.new()
	item.texture = ImageTexture.create_from_image(image)
	item.position = at
	item.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(item)


func _unhandled_key_input(event: InputEvent) -> void:
	if active and event is InputEventKey and event.keycode == KEY_ESCAPE and not event.pressed:
		_root.hide()
		get_viewport().set_input_as_handled()


static func _point(values: Array) -> Vector2i:
	return Vector2i(int(values[0]), int(values[1]))
