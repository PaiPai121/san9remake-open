extends CanvasLayer
## The original city and force catalogs' nationwide map and hover census.

signal selected(id: int)
signal list_requested
signal confirmed
signal close_requested

const CampaignButton := preload("res://presentation/hud/campaign_button.gd")
const Art = preload("res://presentation/menu/menu_art.gd")
const CourtRows = preload("res://presentation/menu/court_information_rows.gd")
const TerritoryRows = preload("res://presentation/menu/territory_information_rows.gd")
const WorldEdit = preload("res://core/commands/world_edit.gd")
const MAP := Rect2i(86, 86, 800, 400)
const SUMMARY_ORIGIN := Vector2i(92, 496)
const REALM_LABELS := ["b6d5a44f", "a978c0ef", "ab48b1e6", "a74caa6b", "a4cda66e", "ad78ae76", "b3a3a5ab", "a662a5f4",
	"a448a466", "a74ca7d0a448a466", "a468a74c", "b6cba74c", "b8eaaaf7", "a74cc2b3", "b8eaaaf7a6aca4e4", "a74cc2b3a6aca4e4"]
const CITY_LABELS := ["b3a3a5ab", "ad40a45b", "af53a9ca", "a67b", "a5c1a4df", "a6acaf71", "a6acc3ac", "b0d3a448",
	"a46ab14e", "a662a5f4", "ab52b8b8", "a662b3a5", "a448a466", "a74ca7d0a448a466", "a468a74c", "b6cba74c"]

var _root := Control.new()
var _page: Control
var _art: RefCounted
var _text: San9TextData
var _font: OriginalFont
var _frame: ImageTexture
var _terrain: ImageTexture
var _regions: ImageTexture
var _borders: ImageTexture
var _anchors: Array[Vector2i]
var _mask: PackedByteArray
var _stride: int
var _city_realms: PackedInt32Array
var _markers: Array[Dictionary] = []
var _marker_frames: Dictionary
var _summary := {}
var _hovered := -1
var _pressed := -1
var _paused := false
var _land: TextureRect
var _highlight: ShaderMaterial
var _foreground: Control
var _kind: StringName


func setup(font: OriginalFont, art: RefCounted, text_data: San9TextData, kind: StringName = &"realm") -> void:
	_font = font
	_art = art
	_text = text_data
	_kind = kind
	layer = 40
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_STOP
	_root.gui_input.connect(_map_input)
	add_child(_root)
	_page = preload("res://presentation/desktop_window.gd").centered_content(_root)
	_page.draw.connect(_draw)
	_root.hide()


func open(state: GameState, candidates: Array[int], drafts: Dictionary, anchors: Array[Vector2i]) -> void:
	if _frame == null:
		_anchors = anchors
		_build_frame()
	_markers.clear()
	_summary.clear()
	_city_realms.resize(_anchors.size())
	_city_realms.fill(-1)
	_prepare_territories(state, candidates)
	if _kind == &"city":
		_prepare_city_summary(state, candidates, drafts)
	else:
		_prepare_realm_summary(state, candidates, drafts)
	_pressed = -1
	_paused = false
	_root.show()
	_hover(_target(_page.get_local_mouse_position()))


func _prepare_realm_summary(state: GameState, candidates: Array[int], balances: Dictionary) -> void:
	var rows := CourtRows.new(state, &"realm", candidates, balances)
	for id in candidates:
		var fields: Dictionary = rows.fields(id)
		var entries := []
		for key in [2, 14, 12, 72, 130, 10, 137, 177, 23, 24, 25, 26, 15, 17, 161, 169]:
			var value: Variant = fields[key]
			if key in [161, 169] and value >= 0:
				var gain_key := 163 if key == 161 else 171
				var net: int = fields[gain_key] - value
				entries.append(_caption(str(net).to_ascii_buffer(), 16))
			else:
				entries.append(_caption(rows.display_text(value, {"width": 8}), 16))
		_summary[id] = entries


func _prepare_city_summary(state: GameState, candidates: Array[int], drafts: Dictionary) -> void:
	var rows := TerritoryRows.new(state)
	for id in candidates:
		var fields := rows.fields(id, WorldEdit.building_preview(state.cities[id], drafts[id]) if drafts.has(id) else null)
		var entries := []
		for key in [27, 55, 124, 19, 50, 51, 53, 17, 40, 34, 35, 36, 31, 33, 29, 30]:
			if key in [55, 51, 53]:
				entries.append(_caption(("%d/%d" % [fields[key], fields[key + 1]]).to_ascii_buffer(), 16))
			else:
				entries.append(_caption(rows.display_text(fields[key]), 16))
		_summary[id] = entries


func close() -> void:
	_root.hide()
	_paused = false


func _prepare_territories(state: GameState, candidates: Array[int]) -> void:
	var bits: San9BitmapData = _art.bitmaps
	var data := bits.read_indexed_image("G_MMap.s9", 162)
	_mask = data["pixels"]
	_stride = data["stride"]
	var palette := bits.palette_quads("G_MMap.s9", 8)
	var owners := palette.duplicate()
	var references := CampaignLoader.region_reference(state.scenario_id)
	var colors := CampaignLoader.source_force_colors(state.scenario_id)
	var nationwide := CampaignLoader.is_nationwide(state.campaign_id)
	for city_id in _anchors.size():
		var source: Dictionary = references["buildings"][city_id]
		var city: GameState.City = state.cities.get(city_id)
		if (city != null and city.military_status == 0) or (city == null and (nationwide or not source["valid"])):
			owners.encode_u32((city_id + 1) * 4, 0)
			continue
		var owner_id: int = city.owner if city != null else int(source["owner"])
		var owner: GameState.Force = state.forces.get(owner_id)
		var realm_id: int = owner.parent_force if owner != null else int(references["forces"][owner_id]["parent"]) if owner_id >= 0 else -1
		var realm: GameState.Force = state.forces.get(realm_id)
		var color: int = realm.color if realm != null else int(colors.get(realm_id, 50))
		var quad := palette.decode_u32((color + 1) * 4)
		owners.encode_u32((city_id + 1) * 4, (quad & 0xffffff) | 0x48000000)
		var selection := realm_id if _kind == &"realm" else city_id
		var candidate: int = selection if selection in candidates else -1
		_city_realms[city_id] = candidate
		var point := MAP.position + _anchors[city_id]
		var icon := 1154 if _kind == &"city" else 1103 + (color if candidate >= 0 else 50)
		_markers.append({"at": point, "realm": candidate, "frames": _city_icon(icon)})
	var rect := Rect2i(Vector2i.ZERO, MAP.size)
	_regions = ImageTexture.create_from_image(OriginalImage.indexed_to_rgba(_mask, _stride, rect, owners, true))
	var border := bits.read_indexed_image("G_MMap.s9", 163)
	_borders = ImageTexture.create_from_image(OriginalImage.indexed_to_rgba(border["pixels"], border["stride"], rect, owners, true))
	var ids := PackedByteArray()
	ids.resize(MAP.size.x * MAP.size.y)
	for y in MAP.size.y:
		for x in MAP.size.x:
			var city_index := int(_mask[y * _stride + x]) - 1
			if city_index in range(_city_realms.size()):
				ids[y * MAP.size.x + x] = _city_realms[city_index] + 1
	var target_mask := Image.create_from_data(MAP.size.x, MAP.size.y, false, Image.FORMAT_L8, ids)
	_highlight.set_shader_parameter("targets", ImageTexture.create_from_image(target_mask))
	_land.texture = _regions


func _build_frame() -> void:
	var frame := Image.create_empty(1024, 768, false, Image.FORMAT_RGBA8)
	frame.blit_rect(_art.graphic(337), Rect2i(56, 24, 896, 720), Vector2i(56, 24))
	for edge: Array in [[341, 96, 24, 816, 16], [338, 96, 736, 816, 24], [339, 48, 160, 24, 440], [340, 948, 160, 16, 440]]:
		Art.tile(frame, _art.graphic(edge[0], [], false, true), Rect2i(edge[1], edge[2], edge[3], edge[4]))
	for corner: Array in [[343, 8, 8], [345, 728, 8], [342, 8, 544], [344, 728, 544]]:
		_paint(frame, _art.graphic(corner[0], [], false, true), Vector2i(corner[1], corner[2]))
	_paint(frame, _art.strip([361, 362, 363], 264, 0, 1, true), Vector2i(16, 8))
	_paint(frame, _art.graphic(346, [], false, true), Vector2i(0, 8))
	_paint(frame, _art.strip([382, 383, 384], 348, 0, 1, true), Vector2i(644, 680))
	_paint(frame, _art.graphic(381), SUMMARY_ORIGIN)
	var title := "b3a3a5aba440c4fd" if _kind == &"city" else "b6d5a44fa440c4fd"
	_paint(frame, _font.render(title.hex_decode(), 24, 7, 0), Vector2i(96, 36))
	var labels := CITY_LABELS if _kind == &"city" else REALM_LABELS
	for i in labels.size():
		var center := _summary_position(i) + Vector2i(40 if i < 8 else 48, 12)
		var label := _font.render(String(labels[i]).hex_decode(), 16, 7, 0)
		_paint(frame, label, center - label.get_size() / 2)
	var hint: PackedByteArray = _text.literal_message(8502 if _kind == &"city" else 8519)["display_bytes"]
	var glyphs := _font.render(hint.slice(0, -1), 16, 7, 0)
	var bar: Image = _art.strip([165, 166, 167], glyphs.get_width() + 120)
	_paint(bar, glyphs, (bar.get_size() - glyphs.get_size()) / 2)
	_paint(frame, bar, Vector2i((1024 - bar.get_width()) / 2, 736))
	_frame = ImageTexture.create_from_image(frame)
	_terrain = ImageTexture.create_from_image(_art.graphic(1163))
	_land = TextureRect.new()
	_land.position = MAP.position
	_land.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_highlight = ShaderMaterial.new()
	_highlight.shader = preload("res://presentation/menu/realm_map_highlight.gdshader")
	_land.material = _highlight
	_page.add_child(_land)
	_foreground = Control.new()
	_foreground.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_foreground.draw.connect(_draw_targets.bind(_foreground))
	_page.add_child(_foreground)
	_action([358, 359, 360], "a440c4fd", Vector2i(528, 680), 108, 16, list_requested.emit)
	_action([355, 356, 357], "a84da977", Vector2i(720, 696), 80, 24, confirmed.emit)
	_action([350, 351, 352], "c3f6b3ac", Vector2i(808, 696), 80, 24, _request_close)
	_create_button(_four_states(353), Vector2i(932, 56), _request_close)


func _draw() -> void:
	if _frame != null:
		_page.draw_texture(_frame, Vector2.ZERO)
		_page.draw_texture(_terrain, MAP.position)


func _draw_targets(canvas: Control) -> void:
	if _borders == null:
		return
	canvas.draw_texture(_borders, MAP.position)
	for marker: Dictionary in _markers:
		var id: int = marker["realm"]
		var frame := 3 if id < 0 else (2 if id == _pressed else 1) if id == _hovered else 0
		var texture: Texture2D = marker["frames"][frame]
		canvas.draw_texture(texture, Vector2(marker["at"]) - texture.get_size() / 2.0)
	if _summary.has(_hovered):
		for i in _summary[_hovered].size():
			var texture: Texture2D = _summary[_hovered][i]
			var label_width := 80 if i < 8 else 96
			var value_position := _summary_position(i) + Vector2i(label_width + 8, 12)
			var centered := [0, 2, 3, 7, 8] if _kind == &"city" else [0, 1, 3, 4, 5]
			if i in centered:
				value_position.x += (88 - int(texture.get_width())) / 2
			else:
				value_position.x += 88 - int(texture.get_width())
			value_position.y -= int(texture.get_height()) / 2
			canvas.draw_texture(texture, value_position)


func _map_input(event: InputEvent) -> void:
	if _paused:
		return
	if event is InputEventMouseMotion:
		_hover(_target(event.position - _page.position))
	elif event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_RIGHT and not event.pressed:
			_request_close()
		elif event.button_index == MOUSE_BUTTON_LEFT:
			var id := _target(event.position - _page.position)
			if event.pressed:
				_pressed = id
			else:
				var activated := id >= 0 and id == _pressed
				_pressed = -1
				if activated:
					selected.emit(id)
			_foreground.queue_redraw()


func _target(point: Vector2) -> int:
	var pixel := Vector2i(point)
	for i in range(_markers.size() - 1, -1, -1):
		var marker: Dictionary = _markers[i]
		if Rect2i(marker["at"] - Vector2i(12, 12), Vector2i(24, 24)).has_point(pixel):
			return marker["realm"]
	if not MAP.has_point(pixel):
		return -1
	var local := pixel - MAP.position
	var index := int(_mask[local.y * _stride + local.x]) - 1
	return _city_realms[index] if index in range(_city_realms.size()) else -1


func _hover(id: int) -> void:
	_hovered = id
	_highlight.set_shader_parameter("hovered", id + 1)
	_foreground.queue_redraw()


func _request_close() -> void:
	if not _paused:
		_paused = true
		close_requested.emit()


func _unhandled_key_input(event: InputEvent) -> void:
	if _root.visible and not _paused and event is InputEventKey and event.keycode == KEY_ESCAPE and not event.pressed:
		_request_close()
		get_viewport().set_input_as_handled()


func _city_icon(graphic: int) -> Array:
	if not _marker_frames.has(graphic):
		_marker_frames[graphic] = _four_states(graphic, true)
	return _marker_frames[graphic]


func _four_states(graphic: int, alpha := false) -> Array:
	var image: Image = _art.graphic(graphic, [], false, alpha)
	var width := image.get_width() / 4
	var states := []
	for index in 4:
		states.append(ImageTexture.create_from_image(image.get_region(Rect2i(index * width, 0, width, image.get_height()))))
	return states


func _action(parts: Array, title: String, at: Vector2i, width: int, size: int, action: Callable) -> void:
	var states := []
	for index in 4:
		var image: Image = _art.strip(parts, width, index, 4, true)
		var label := _font.render(title.hex_decode(), size, 7, 0)
		var position := (image.get_size() - label.get_size()) / 2
		_paint(image, label, position + Vector2i(2, 2) if index == 2 else position)
		states.append(ImageTexture.create_from_image(image))
	_create_button(states, at, action)


func _create_button(states: Array, at: Vector2i, action: Callable) -> void:
	var button := CampaignButton.new()
	button.position = at
	button.texture_normal = states[0]
	button.texture_hover = states[1]
	button.texture_pressed = states[2]
	button.texture_disabled = states[3]
	button.activated.connect(func(_at: Vector2) -> void:
		if not _paused:
			action.call())
	_page.add_child(button)


func _caption(raw: PackedByteArray, size: int) -> ImageTexture:
	return ImageTexture.create_from_image(_font.render(raw if not raw.is_empty() else " ".to_ascii_buffer(), size, 7, 0))


static func _summary_position(index: int) -> Vector2i:
	var x: Array[int] = [16, 196, 376, 572]
	return SUMMARY_ORIGIN + Vector2i(x[index / 4], 20 + (index % 4) * 32)


static func _paint(target: Image, part: Image, at: Vector2i) -> void:
	target.blend_rect(part, Rect2i(Vector2i.ZERO, part.get_size()), at)
