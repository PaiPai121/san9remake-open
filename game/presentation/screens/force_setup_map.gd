extends Control
## Hover and select a realm on the original opening map.

signal force_picked(force: int)

const Details = preload("res://presentation/screens/opening_force_details.gd")

var _regions: PackedByteArray
var _owners: Array
var _markers: Array[Dictionary] = []
var _details: Dictionary
var _texture: Callable
var _hover := -1
var _focus := -1
var _pressed := -1
var _press_point := Vector2.ZERO
var _swipe := preload("res://presentation/menu/list_swipe.gd").new()
var _tooltip_position := Vector2.ZERO
var _courts: Dictionary
var _court_overlay: Texture2D
var _court_selection: Texture2D
var _selected: int
var _font: OriginalFont
var _value_positions: Array
var _value_textures: Dictionary
var _tooltip_textures: Dictionary
var _option_overlays: Array[Dictionary] = []
var _selection_ring: Texture2D
var _locked_forces: Array[int]


func setup(art: Dictionary, markers: Array, texture: Callable, directory: String,
		courts: Dictionary, court_texture: Callable, court_art: Dictionary, font: OriginalFont,
		selected: int, unlocks: int, locked_forces: Array[int]) -> void:
	position = _point(art["position"])
	size = _point(art["size"])
	var map: Image = OriginalImage.load_png(directory + String(art["regions"]))
	map.convert(Image.FORMAT_L8)
	_regions = map.get_data()
	_owners = art["owners"].duplicate()
	_details = art["forces"]
	_texture = texture
	_font = font
	_courts = courts
	_selected = selected
	_locked_forces = locked_forces
	if art.has("selection_ring"):
		_selection_ring = texture.call(art["selection_ring"])
	if (unlocks & 4) == 0:
		_owners[45] = -1
	var overlays: Dictionary = art.get("option_overlays", {})
	for option: String in overlays:
		if (unlocks & int(option)) != 0:
			var region: Dictionary = overlays[option]
			_option_overlays.append({"texture": texture.call(region["image"]), "position": _point(region["position"])})
	var seats := {}
	if not courts.is_empty():
		for id: int in courts:
			var city: int = courts[id]["city"]
			_owners[city] = id
			seats[city] = id
		_court_selection = court_texture.call(court_art["court_selection"]["frames"][0])
		_prepare_court_overlay(courts)
		_value_positions = _source_rules()["value_positions"]["values"]
	var sprites := {}
	for marker: Dictionary in markers:
		var id := str(int(marker["graphic"]))
		var city := int(marker["city"])
		if city == 45 and (unlocks & 4) == 0 and not seats.has(city):
			continue
		var frame := int(marker["frame"])
		if int(_owners[city]) in _locked_forces:
			frame = 3
		if seats.has(city):
			var color: int = courts[seats[city]]["color"]
			id = str(1103 + color)
			sprites[id] = _court_sprite(court_art["court_markers"][color]["frames"].map(court_texture))
			frame = 0
		elif not sprites.has(id):
			var source: Dictionary = art["markers"][id]
			sprites[id] = {"frames": source["frames"].map(texture),
				"masks": source["masks"].map(func(mask: String) -> PackedByteArray: return mask.hex_decode())}
		var frames: Array = sprites[id]["frames"]
		_markers.append({"rect": Rect2(_point(marker["position"]) - position, frames[0].get_size()),
			"force": int(_owners[city]), "frame": frame, "sprite": sprites[id]})
	mouse_exited.connect(func() -> void: _update_hover(Vector2(-1, -1)))
	queue_redraw()


func _draw() -> void:
	for overlay: Dictionary in _option_overlays:
		draw_texture(overlay["texture"], overlay["position"])
	if _court_overlay != null:
		draw_texture(_court_overlay, Vector2.ZERO)
	for marker: Dictionary in _markers:
		if marker["force"] != _selected or _selected < 0:
			continue
		var ring := _court_selection if _courts.has(_selected) else _selection_ring
		if ring != null:
			draw_texture(ring, (marker["rect"] as Rect2).position - Vector2(4, 4))
	for marker: Dictionary in _markers:
		draw_texture(marker["sprite"]["frames"][_frame(marker)], (marker["rect"] as Rect2).position)
	var shown := _detail_force()
	if _courts.has(shown):
		_draw_court_values(shown)
	elif shown >= 0:
		var values: Dictionary = _details[str(shown)]["values"]
		draw_texture(_texture.call(values["file"]), _point(values["position"]) - position)
	if _courts.has(_hover):
		draw_texture(_court_tooltip(_hover), _tooltip_position)
	elif _hover >= 0:
		draw_texture(_texture.call(_details[str(_hover)]["tooltip"]), _tooltip_position)


# Picking rebuilds the map. Retain the selected realm's statistics when
# no pointer is hovering, without changing the next click's hit target.
func _detail_force() -> int:
	if _hover >= 0:
		return _focus
	if _courts.has(_selected) or (_selected not in _locked_forces and _details.get(str(_selected), {}).has("values")):
		return _selected
	return -1


func _notification(what: int) -> void:
	if what == NOTIFICATION_VISIBILITY_CHANGED or what == NOTIFICATION_EXIT_TREE:
		_swipe.track_visibility(what != NOTIFICATION_EXIT_TREE and is_visible_in_tree())
		_pressed = -1


func _gui_input(event: InputEvent) -> void:
	if event is InputEventScreenDrag and _pressed >= 0 and event.position.distance_to(_press_point) >= 12:
		_pressed = -1
		queue_redraw()
	if event is InputEventMouseMotion:
		_update_hover(event.position)
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		_update_hover(event.position)
		if event.pressed:
			_pressed = _focus
			_press_point = event.position
		else:
			var selected: bool = not event.canceled and _pressed == _focus and _focus >= 0
			_pressed = -1
			if selected:
				force_picked.emit(_focus)
		queue_redraw()
		accept_event()


func _update_hover(point: Vector2) -> void:
	var force := _force_at(point)
	if force == _hover:
		return
	_hover = force
	_focus = force if _courts.has(force) or (force >= 0 and force not in _locked_forces and _details[str(force)].has("values")) else -1
	_tooltip_position = point.floor() + Vector2(4, 24)
	queue_redraw()


func _force_at(point: Vector2) -> int:
	if not Rect2(Vector2.ZERO, size).has_point(point):
		return -1
	var city_force := -1
	for marker: Dictionary in _markers:
		var rect: Rect2 = marker["rect"]
		if not rect.has_point(point):
			continue
		var local := Vector2i((point - rect.position).floor())
		var pixel := local.y * int(rect.size.x) + local.x
		var mask: PackedByteArray = marker["sprite"]["masks"][_frame(marker)]
		if (mask[pixel >> 3] & (1 << (pixel & 7))) != 0:
			city_force = int(marker["force"])
			if int(marker["frame"]) < 3:
				return city_force
			break
	var index: int = _regions[int(point.y) * int(size.x) + int(point.x)]
	return int(_owners[index - 1]) if index in range(1, 51) else city_force


func _frame(marker: Dictionary) -> int:
	if _focus >= 0 and _focus == marker["force"] and int(marker["frame"]) < 3:
		return 2 if _pressed == _focus else 1
	return marker["frame"]


static func _point(pair: Array) -> Vector2:
	return Vector2(pair[0], pair[1])


func _prepare_court_overlay(courts: Dictionary) -> void:
	var bitmaps := San9BitmapData.new()
	if bitmaps.load_bundle() != OK:
		return
	var palette_info: Dictionary = _source_rules()["force_color_palette"]
	var palette := bitmaps.palette_quads(palette_info["member"], palette_info["palette_index"])
	# The authored map already contains the neutral tint. Replace only the
	# pixels belonging to a new realm, from the original base and palette.
	var base: Dictionary = bitmaps.resource_ref(1167)
	var base_pixels := bitmaps.read_indexed_image(base["member"], base["image_index"])
	var base_colors := bitmaps.palette_quads(base["member"], base["palette_index"])
	var extent := Vector2i(size)
	if extent != Vector2i(base_pixels["width"], base_pixels["height"]):
		return
	var tints := {}
	for entry: Dictionary in courts.values():
		var tint: int = (entry["color"] + 1) * 4
		tints[entry["city"] + 1] = Color8(palette[tint] & 0xf8, palette[tint + 1] & 0xf8, palette[tint + 2] & 0xf8, 143)
	var layer := Image.create_empty(extent.x, extent.y, false, Image.FORMAT_RGBA8)
	for y in extent.y:
		for x in extent.x:
			var region: int = _regions[y * extent.x + x]
			if not tints.has(region):
				continue
			var at: int = base_pixels["pixels"][y * int(base_pixels["stride"]) + x] * 4
			var ground := Color8(base_colors[at] & 0xf8, base_colors[at + 1] & 0xf8, base_colors[at + 2] & 0xf8)
			layer.set_pixel(x, y, ground.blend(tints[region]))
	_court_overlay = ImageTexture.create_from_image(layer)


func _draw_court_values(force: int) -> void:
	if not _value_textures.has(force):
		var data := Details.values(_courts[force])
		var columns: Array = _source_rules()["columns"]["values"]
		var rendered := []
		for index in columns.size():
			var glyphs: PackedByteArray = data.get(int(columns[index]), PackedByteArray())
			if not glyphs.is_empty():
				var texture := ImageTexture.create_from_image(_font.render(glyphs, 16, 7))
				rendered.append([texture, _point(_value_positions[index]) - position + Vector2((88 - texture.get_width()) / 2.0, 4)])
		_value_textures[force] = rendered
	for rendered: Array in _value_textures[force]:
		draw_texture(rendered[0], rendered[1])


func _court_tooltip(id: int) -> Texture2D:
	if not _tooltip_textures.has(id):
		var label: PackedByteArray = _courts[id]["name"]
		var text := _font.render(label, 16, 0)
		var image := Image.create_empty(text.get_width() + 4, 20, false, Image.FORMAT_RGBA8)
		image.fill(Color.BLACK)
		image.fill_rect(Rect2i(1, 1, image.get_width() - 2, 18), Color8(240, 224, 128))
		image.blend_rect(text, Rect2i(Vector2i.ZERO, text.get_size()), Vector2i(2, 2))
		_tooltip_textures[id] = ImageTexture.create_from_image(image)
	return _tooltip_textures[id]


static func _court_sprite(frames: Array) -> Dictionary:
	var masks: Array[PackedByteArray] = []
	for frame: Texture2D in frames:
		var image := frame.get_image()
		var mask := PackedByteArray()
		mask.resize((image.get_width() * image.get_height() + 7) / 8)
		for y in image.get_height():
			for x in image.get_width():
				var pixel := y * image.get_width() + x
				if image.get_pixel(x, y).a > 0.0:
					mask[pixel >> 3] |= 1 << (pixel & 7)
		masks.append(mask)
	return {"frames": frames, "masks": masks}


static var _cached_rules: Dictionary

static func _source_rules() -> Dictionary:
	if _cached_rules.is_empty():
		var raw: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/original/art/scenario-ui-rules.json"))
		_cached_rules = raw["selection_dialogs"]["force_info"]
	return _cached_rules
