class_name PatrolPersonView
extends Control
## Original portrait panel and ability chart for the patrol dialog.

const Portraits = preload("res://presentation/campaign_portraits.gd")
const DIR := "res://imported/patrol/"
var _font: OriginalFont
var _background := TextureRect.new()
var _portrait := TextureRect.new()
var _name := TextureRect.new()
var _batch_count := TextureRect.new()
var _radar := TextureRect.new()
var _overlay := TextureRect.new()
var _radar_source: Image


func setup(font: OriginalFont) -> void:
	_font = font
	size = Vector2(200, 120)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_background)
	add_child(_portrait)
	add_child(_name)
	_batch_count.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_batch_count)
	add_child(_radar)
	add_child(_overlay)
	_portrait.position = Vector2(7, 28)
	_radar.position = Vector2(107, 43)
	_overlay.position = _radar.position
	_overlay.texture = _texture("radar_overlay.png")
	_radar_source = OriginalImage.load_png(DIR + "radar.png")
	set_person(null, null)


static func face(state: GameState, id: int) -> Texture2D:
	var alternate := Portraits.small_override(state, id)
	return alternate if alternate != null else _texture("portrait_%d.png" % id)


func set_person(state: GameState, person: GameState.Person, count := 1) -> void:
	var present := person != null
	# Companion orders put the officer button in the column immediately to the left.
	_batch_count.texture = null
	if present and count > 1:
		var total := "a640".hex_decode() + (" %d " % count).to_ascii_buffer() + "a448".hex_decode()
		_font.set_label(_batch_count, total)
		_batch_count.position = Vector2(-104 + (96 - _batch_count.texture.get_width()) / 2, 44)
	_background.texture = _texture("person_background.png" if present else "person_empty.png")
	_portrait.visible = present
	_name.visible = present
	_radar.visible = present
	_overlay.visible = present
	if not present:
		return
	_portrait.texture = face(state, person.portrait)
	var raw := person.surname_code + person.given_name_code
	var image := _font.render(raw, 16, 7)
	_name.texture = ImageTexture.create_from_image(image)
	_name.reset_size()
	_name.position = Vector2(8 + (64 - _font.measure(raw, 16)) / 2, 7)
	_radar.texture = ImageTexture.create_from_image(_radar_image(person))


func _radar_image(person: GameState.Person) -> Image:
	var image: Image = _radar_source.duplicate()
	image.convert(Image.FORMAT_RGBA8)
	for y in 52:
		for x in 52:
			var pixel := image.get_pixel(x, y)
			if pixel.r8 == 0 and pixel.g8 == 0 and pixel.b8 == 0:
				pixel.a = 0
			image.set_pixel(x, y, pixel)
	var left := 25 - _scaled(person.effective_strength)
	var up := 25 - _scaled(person.effective_leadership)
	var right := 25 + _scaled(person.effective_politics)
	var down := 25 + _scaled(person.effective_intelligence)
	if left > 0 or up > 0:
		for y in 26:
			var end := left if y == 25 else (mini(25, _intersection(up, left, y)) if up <= y else 26)
			_clear_span(image, y, 25 - y, end)
	if right < 50 or up > 0:
		for y in 26:
			var begin := right + 1 if y == 25 else (maxi(26, _intersection(up, right, y)) if up <= y else 25)
			_clear_span(image, y, begin, 26 + y)
	if left > 0 or down < 50:
		for y in range(25, 51):
			var end := left if y == 25 else (mini(25, _intersection(down, left, y)) if y <= down else 25)
			_clear_span(image, y, y - 25, end)
	if right < 50 or down < 50:
		for y in range(25, 51):
			var begin := right + 1 if y == 25 else (maxi(26, _intersection(down, right, y)) if y <= down else 25)
			_clear_span(image, y, begin, 76 - y)
	return image


static func _scaled(value: int) -> int:
	return (25 * (value - 1) + 115) / 115


static func _intersection(vertical: int, horizontal: int, row: int) -> int:
	if horizontal == 25:
		return 0
	var slope := float(vertical - 25) / float(25 - horizontal)
	var intercept := float(vertical) - float((vertical - 25) * 25) / float(25 - horizontal)
	return int((float(row) - intercept) / slope + 0.5)


static func _clear_span(image: Image, y: int, begin: int, end: int) -> void:
	for x in range(begin, end):
		image.set_pixel(x, y, Color.TRANSPARENT)


static func _texture(file: String) -> Texture2D:
	return ImageTexture.create_from_image(OriginalImage.load_png(DIR + file))
