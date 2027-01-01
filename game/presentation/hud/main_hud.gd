class_name MainHud
extends CanvasLayer
## The main-screen frame: date and season, minimap, and the top-right buttons.
## Reads GameState; reports minimap clicks and button presses as signals.

signal minimap_clicked(map_point: Vector2)
signal button_pressed(command: int)

const DIR := "res://imported/hud/"
const CampaignButton := preload("res://presentation/hud/campaign_button.gd")
const MenuArt := preload("res://presentation/menu/menu_art.gd")
const BackdropSprite := preload("res://presentation/map/map_backdrop_sprite.gd")
const LabelText := preload("res://presentation/map/map_label_text.gd")
const PALETTE_BLEND := preload("res://presentation/map/map_palette_sprite.gdshader")
const FRAME_GRAPHICS := [[6063, Vector2.ZERO], [6057, Vector2(624, 0)]]
const COMPASS_LETTERS := [[Vector2(880, 154), "aa46"], [Vector2(710, 52), "a6e8"],
	[Vector2(710, 154), "ab6e"], [Vector2(880, 52), "a55f"]]
const BOUNDARY_BUTTON := 1004
const BUTTON_HINTS := [8261, 8260, 8262, 8439, 8430, 8291, 8293, 8253, 8290, 8289, 8288]

var state: GameState
var _info: Dictionary
var _font: OriginalFont
var _map_pixels: Vector2
var _season_rect := TextureRect.new()
var _date_sprites: Array[LabelText] = []
var _minimap := TextureRect.new()
var _minimap_overlay := Control.new()
var _minimap_outline := Control.new()
var _minimap_target := CampaignButton.new()
var _view_rect := Rect2()
var _buttons: Dictionary[int, CampaignButton] = {}
var _region_nameplate: TextureRect
var _region_label: TextureRect
var _region_captions: Dictionary[PackedByteArray, Texture2D] = {}
var _hint_art := MenuArt.new()
var _hint_text: San9TextData
var _hint_background := TextureRect.new()
var _hint_shadow := TextureRect.new()
var _hint_caption := TextureRect.new()
var _hint_id := -1
var _hint_disabled := false


func setup(game_state: GameState, font: OriginalFont, map_pixel_size: Vector2i, messages: San9TextData) -> void:
	_hint_text = messages
	state = game_state
	_font = font
	_map_pixels = Vector2(map_pixel_size)
	_info = JSON.parse_string(FileAccess.get_file_as_string(DIR + "hud.json"))
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	# Draw the two original frame layers against the map before any controls.
	_add_frame(root)
	for row: Dictionary in _info["buttons"]:
		var command := int(row["command"])
		# The sliding force panel draws and owns commands 1005 through 1010.
		if command > BOUNDARY_BUTTON:
			continue
		var textures: Array[Texture2D] = []
		for file: String in row["states"]:
			textures.append(_texture(file))
		var button := CampaignButton.new()
		button.command = command
		button.position = _vec(row["position"])
		button.set_art_frames(textures)
		button.toggle_mode = command == BOUNDARY_BUTTON
		button.disabled = bool(int(row["initial_flags"]) & 4)
		button.focus_mode = Control.FOCUS_NONE
		button.activated.connect(func(_position: Vector2) -> void: button_pressed.emit(command))
		_buttons[command] = button
		root.add_child(button)
	_season_rect.position = _vec(_info["season"]["position"])
	root.add_child(_season_rect)
	var minimap: Dictionary = _info["minimap"]
	_minimap.texture = _texture(minimap["image"])
	_minimap.position = _vec(minimap["position"])
	_minimap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_minimap)
	_minimap_overlay.position = _minimap.position
	_minimap_overlay.size = _vec(minimap["size"])
	_minimap_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_minimap_overlay.draw.connect(_draw_minimap_overlay)
	root.add_child(_minimap_overlay)
	_minimap_target.position = _minimap.position
	_minimap_target.size = _minimap_overlay.size
	var minimap_mask := CampaignButton.click_mask(_minimap.texture)
	var mask_size := minimap_mask.get_size()
	# The original hit rectangle excludes the last source column and row.
	minimap_mask.set_bit_rect(Rect2i(mask_size.x - 1, 0, 1, mask_size.y), false)
	minimap_mask.set_bit_rect(Rect2i(0, mask_size.y - 1, mask_size.x, 1), false)
	_minimap_target.texture_click_mask = minimap_mask
	_minimap_target.focus_mode = Control.FOCUS_NONE
	_minimap_target.activated.connect(func(position: Vector2) -> void:
		minimap_clicked.emit((position.floor() * _map_pixels / _minimap_overlay.size).floor()))
	# Keep the minimap behind the top-right controls where their bounds overlap.
	root.add_child(_minimap_target)
	root.move_child(_minimap_target, 0)
	var date_material := LabelText.make_material(font, int(_info["date_style"]))
	for box: Dictionary in _info["date_boxes"]:
		var label := LabelText.new()
		label.centered = false
		label.material = date_material
		label.position = _vec(box["position"])
		_date_sprites.append(label)
		root.add_child(label)
	var compass_material := LabelText.make_material(font, 26, 0)
	for letter: Array in COMPASS_LETTERS:
		var label := LabelText.new()
		label.centered = false
		label.material = compass_material
		label.position = letter[0] - Vector2.ONE
		label.set_text(font, String(letter[1]).hex_decode(), 16)
		root.add_child(label)
	_minimap_outline.position = _minimap.position
	_minimap_outline.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_minimap_outline.draw.connect(_draw_minimap_outline)
	root.add_child(_minimap_outline)
	_region_nameplate = _rect(ImageTexture.create_from_image(OriginalImage.load_png("res://imported/map/region-nameplate.png")), Vector2(824, 738))
	_region_label = _rect(null, Vector2(838, 744))
	root.add_child(_region_nameplate)
	root.add_child(_region_label)
	_region_nameplate.hide()
	var hint_layer := CanvasLayer.new()
	hint_layer.layer = 3
	add_child(hint_layer)
	hint_layer.add_child(_hint_background)
	_hint_background.add_child(_hint_shadow)
	_hint_background.add_child(_hint_caption)
	for item: TextureRect in [_hint_background, _hint_shadow, _hint_caption]:
		item.mouse_filter = Control.MOUSE_FILTER_IGNORE
		item.stretch_mode = TextureRect.STRETCH_KEEP
	_hint_background.hide()
	refresh_date()
	# Right-side buttons, minimap and its hit mask move together.
	var right: Array[CanvasItem] = []
	for item in root.get_children():
		if item.position.x >= HEADER_JOIN:
			right.append(item)
	var resize := func() -> void:
		var extra := maxi(0, roundi(root.size.x) - 1024)
		if extra == _extension:
			return
		for item in right:
			item.position.x += extra - _extension
		_extension = extra
		if _hint_background.texture != null:
			_hint_background.position.x = (1024 + extra - _hint_background.texture.get_width()) / 2
		_header_span.resize_texture(ImageTexture.create_from_image(_wide_header(extra)))
	root.resized.connect(resize)
	resize.call()


var _extension := 0
const HEADER_JOIN := 624
var _header_span: BackdropSprite
var _header_art: Image


func _wide_header(extra: int) -> Image:
	if extra == 0:
		return _header_art
	# Graphic 6063 overlaps the minimap frame by 80 pixels. Preserve that
	# entire end cap and repeat only the undecorated stone before it.
	var size := _header_art.get_size()
	var result := Image.create(size.x + extra, size.y, false, _header_art.get_format())
	result.blit_rect(_header_art, Rect2i(0, 0, HEADER_JOIN, size.y), Vector2i.ZERO)
	var strip := Rect2i(HEADER_JOIN - 80, 0, 80, size.y)
	for x in range(0, extra, strip.size.x):
		result.blit_rect(_header_art, strip, Vector2i(HEADER_JOIN + x, 0))
	var end_cap := Rect2i(HEADER_JOIN, 0, size.x - HEADER_JOIN, size.y)
	result.blit_rect(_header_art, end_cap, Vector2i(HEADER_JOIN + extra, 0))
	return result


func _add_frame(root: Control) -> void:
	var art := San9BitmapData.new()
	var error := art.load_bundle()
	assert(error == OK, "Cannot load the original HUD frame")
	var blend := ShaderMaterial.new()
	blend.shader = PALETTE_BLEND
	for row: Array in FRAME_GRAPHICS:
		var binding := art.resource_ref(row[0])
		var bitmap := art.read_indexed_image(binding["member"], binding["image_index"])
		var palette := art.palette_quads(binding["member"], binding["palette_index"])
		var crop := Rect2i(0, 0, int(bitmap["width"]), int(bitmap["height"]))
		var layer := BackdropSprite.new()
		layer.centered = false
		layer.position = row[1]
		layer.material = blend
		var image := OriginalImage.palette_alpha_image(bitmap["pixels"], int(bitmap["stride"]), crop, palette)
		layer.texture = ImageTexture.create_from_image(image)
		if row[0] == 6063:
			_header_span = layer
			_header_art = image
		root.add_child(layer)


## Enables or disables a HUD button. Buttons start in their original states
## (情報/功能/? are disabled until the player's turn).
func set_button_enabled(command: int, enabled: bool) -> void:
	_buttons[command].disabled = not enabled


func set_boundaries_selected(selected: bool) -> void:
	_buttons[BOUNDARY_BUTTON].set_pressed_no_signal(selected)


func cancel_pointer_presses() -> void:
	for button: CampaignButton in _buttons.values():
		button.cancel_pointer_press()
	_minimap_target.cancel_pointer_press()
	set_hovered_button(null)


func set_hovered_button(control: Control) -> void:
	if not control is CampaignButton or control.command < 1000 or control.command >= 1000 + BUTTON_HINTS.size():
		_hint_background.hide()
		return
	var message: int = BUTTON_HINTS[control.command - 1000]
	if message != _hint_id or control.disabled != _hint_disabled:
		if _hint_id < 0 and _hint_art.bitmaps.load_bundle() != OK:
			push_error("Cannot open original campaign button help")
			return
		var raw: PackedByteArray = _hint_text.literal_message(message)["display_bytes"]
		var line := raw.slice(0, -1)
		var line_width := _font.measure(line, 16)
		# The original help footer adds 8 pixels of padding and two 56-pixel end caps.
		var width := line_width + 8 + 112
		if message != _hint_id:
			_hint_background.texture = ImageTexture.create_from_image(_hint_art.strip([165, 166, 167], width, 0, 1, true))
			_hint_background.position = Vector2((1024 + _extension - width) / 2, 736)
			_hint_shadow.texture = ImageTexture.create_from_image(_font.render(line, 16, 0))
			_hint_caption.position = Vector2((width - line_width) / 2, 8)
			_hint_shadow.position = _hint_caption.position + Vector2.ONE
		_hint_caption.texture = ImageTexture.create_from_image(_font.render(line, 16, 2 if control.disabled else 7))
		_hint_id = message
		_hint_disabled = control.disabled
	_hint_background.show()


func set_hovered_region(visible_region: bool, name := PackedByteArray(), city := PackedByteArray()) -> void:
	_region_nameplate.visible = visible_region
	_region_label.visible = visible_region
	if not visible_region:
		return
	var title := name if not name.is_empty() else "a1d0a1d0a1d0".hex_decode()
	var parent := city if not city.is_empty() else "a1d0a1d0".hex_decode()
	var caption := "a661b0eca147".hex_decode() + title + "a15d".hex_decode() + parent + "a15e".hex_decode()
	if not _region_captions.has(caption):
		_region_captions[caption] = ImageTexture.create_from_image(_font.render(caption, 16, 7, 0))
	_region_label.texture = _region_captions[caption]


func season_emblem() -> Texture2D:
	return _season_rect.texture


## Redraws the date plate and season emblem from the game date.
func refresh_date() -> void:
	var season := state.season()
	_season_rect.texture = _texture(_info["season"]["images"][season])
	var period := clampi((state.day - 1) / 10, 0, 2)
	var shown_year := state.year + state.companion_year_offset
	var year_line := ("%3d" % absi(shown_year)).to_ascii_buffer() + "a67e".hex_decode()
	if shown_year < 0:
		year_line = "ab65".hex_decode() + year_line  # 前
	var texts: Array[PackedByteArray] = [
		year_line,
		("%2d" % state.month).to_ascii_buffer() + "a4eb".hex_decode(),  # 月
		["a457a6af", "a4a4a6af", "a455a6af"][period].hex_decode(),  # 上旬/中旬/下旬
	]
	for i in texts.size():
		var size := int(_info["date_font_sizes"][i])
		var box: Dictionary = _info["date_boxes"][i]
		if i == 0 and state.companion_year_offset != 0:
			for font_size: int in OriginalFont.SIZES:
				size = font_size
				if _font.measure(texts[i], size) <= box["size"][0]:
					break
		var extent := Vector2(_font.measure(texts[i], size), size)
		_date_sprites[i].set_text(_font, texts[i], size, false)
		_date_sprites[i].position = _vec(box["position"]) + ((_vec(box["size"]) - extent) / 2).floor() - Vector2.ONE


## Marks the map area currently on screen (top-left and size in map pixels).
func set_view(top_left: Vector2, size: Vector2) -> void:
	var scale := Vector2(_minimap_overlay.size) / _map_pixels
	var rect := Rect2((top_left * scale).floor(), (size * scale).floor())
	if rect != _view_rect:
		_view_rect = rect
		_minimap_outline.queue_redraw()


func refresh_cities() -> void:
	_minimap_overlay.queue_redraw()


func _draw_minimap_overlay() -> void:
	var minimap: Dictionary = _info["minimap"]
	var scale := Vector2(_minimap_overlay.size) / _map_pixels
	var outer := _color(minimap["city_outer"])
	for city: GameState.City in state.cities.values():
		var center := Vector2(state_city_flat(city.cell)) * scale
		center = center.floor()
		var force: GameState.Force = state.forces.get(city.owner)
		var color_index := (force.color if force != null else BuildingArt.NEUTRAL_FLAG_COLOR) + 1
		_minimap_overlay.draw_rect(Rect2(center - Vector2(4, 4), Vector2(8, 8)), outer)
		_minimap_overlay.draw_rect(Rect2(center - Vector2(3, 3), Vector2(6, 6)), _color(minimap["force_colors"][color_index]))


func _draw_minimap_outline() -> void:
	# The original draws the view frame as four one-pixel white lines.
	var frame := _view_rect
	var white := _color(_info["minimap"]["view_frame_color"])
	_minimap_outline.draw_rect(Rect2(frame.position, Vector2(frame.size.x, 1)), white)
	_minimap_outline.draw_rect(Rect2(frame.position + Vector2(0, frame.size.y - 1), Vector2(frame.size.x, 1)), white)
	_minimap_outline.draw_rect(Rect2(frame.position, Vector2(1, frame.size.y)), white)
	_minimap_outline.draw_rect(Rect2(frame.position + Vector2(frame.size.x - 1, 0), Vector2(1, frame.size.y)), white)


## Flat map position of a cell centre, as the minimap uses it.
func state_city_flat(cell: Vector2i) -> Vector2i:
	var cells_x := int(_map_pixels.x) / 64
	return Vector2i((cells_x - cell.y + cell.x) * 32, (cell.x + cell.y) * 16 + 16)


static func _texture(file: String) -> Texture2D:
	return ImageTexture.create_from_image(OriginalImage.load_png(DIR + file))


static func _rect(texture: Texture2D, at: Vector2) -> TextureRect:
	var rect := TextureRect.new()
	rect.texture = texture
	rect.position = at
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return rect


static func _vec(value: Array) -> Vector2:
	return Vector2(float(value[0]), float(value[1]))


static func _color(value: Array) -> Color:
	return Color8(int(value[0]), int(value[1]), int(value[2]))
