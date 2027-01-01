extends CanvasLayer
## Original nationwide map plates and four live force rankings.

signal close_requested
signal map_picked(point: Vector2)

const Art := preload("res://presentation/menu/menu_art.gd")
const CampaignButton := preload("res://presentation/hud/campaign_button.gd")
const Overview := preload("res://core/sim/realm_overview.gd")
const Vision := preload("res://core/rules/companion_vision.gd")
const Surface := preload("res://scripts/original/software_surface.gd")
const MAP_ORIGIN := Vector2i(40, 71)
const MAP_SIZE := Vector2i(800, 400)
const MAP_CENTER_X := 401
const MAP_PIXEL_SCALE := 16.0
const TILE_OFFSET := Vector2(0, 16)
const RANK_ORIGIN := Vector2i(56, 529)
const RANK_X := [31, 208, 371, 542]
const COLUMN_X := [91, 264, 432, 620]
const RANK_LABELS := ["ab48b1e6", "b3a3a5ab", "aa5ab14e", "a468a74c"]

var _root := Control.new()
var _art := Art.new()
var _font: OriginalFont
var _background: ImageTexture
var _terrain_map: ImageTexture
var _frame: ImageTexture
var _country_map: ImageTexture
var _prepared_buildings: Array[Dictionary] = []
var _unit_markers: Array[Dictionary] = []
var _rankings: Array[Dictionary] = []
var _map_buttons: Array[TextureButton] = []
var _graphic_textures: Dictionary = {}
var _small := CampaignButton.new()
var _map_pressed := false
var _camera_mark := Rect2()

var active: bool:
	get: return _root.visible


func setup(font: OriginalFont) -> void:
	_font = font
	layer = 14
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_STOP
	_root.draw.connect(_draw)
	_root.gui_input.connect(_map_input)
	_root.hide()
	add_child(_root)
	_root.add_child(_small)
	_small.activated.connect(func(_point: Vector2) -> void: close_requested.emit())
	get_viewport().size_changed.connect(_cancel_map_press)


func open(state: GameState, camera_focus: Vector2) -> Error:
	if _background == null:
		var error := _load_art()
		if error != OK:
			return error
	var reference := CampaignLoader.region_reference(state.scenario_id)
	var colors := CampaignLoader.source_force_colors(state.scenario_id)
	for force: GameState.Force in state.forces.values():
		colors[force.id] = force.color
	_prepare_ownership(state, reference, colors)
	_prepare_rankings(state, reference, colors)
	_camera_mark = Rect2(MAP_ORIGIN + Vector2i(Vector2(MAP_CENTER_X, 0) + (camera_focus - TILE_OFFSET) / MAP_PIXEL_SCALE), Vector2(64, 48))
	_camera_mark.position -= _camera_mark.size / 2.0
	_root.show()
	_root.queue_redraw()
	return OK


func close() -> void:
	_cancel_map_press()
	_root.hide()
	_country_map = null


func _load_art() -> Error:
	var error := _art.bitmaps.load_bundle()
	if error != OK:
		return error
	_background = ImageTexture.create_from_image(_art.graphic(1156))
	_frame = ImageTexture.create_from_image(_art.graphic(1160, [], false, true))
	_terrain_map = ImageTexture.create_from_image(_art.graphic(1163))
	var icons: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://imported/hud/force-panel-art.json"))
	for button: Dictionary in icons["buttons"]:
		if int(button["command"]) != 1006:
			continue
		_small.position = Vector2(float(button["position"][0]), float(button["position"][1]))
		var frames: Array[Texture2D] = []
		for file: String in button["states"]:
			frames.append(_hud_texture(file))
		_small.set_art_frames(frames)
	var panel: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/original/art/mainmap-hud-panel-controls.json"))
	for record: Dictionary in panel["hidden_visuals"]:
		var command := int(record["command_id"])
		if command in [1011, 1012, 1013]:
			_add_map_button(record, command == 1011)
	return OK


func _add_map_button(record: Dictionary, enabled: bool) -> void:
	var button := CampaignButton.new()
	var sheets := _art.graphic(int(record["graphic_id"]), [], false, true)
	var size := Vector2i(int(record["render_size"][0]), int(record["render_size"][1]))
	button.position = Vector2(float(record["position"][0]), float(record["position"][1]))
	var textures: Array[Texture2D] = []
	for index in 4:
		textures.append(ImageTexture.create_from_image(sheets.get_region(Rect2i(Vector2i(size.x * index, 0), size))))
	button.toggle_mode = true
	button.button_pressed = enabled
	button.texture_normal = textures[0]
	button.texture_click_mask = CampaignButton.click_mask(textures[0])
	button.texture_hover = textures[1]
	button.texture_pressed = textures[2]
	button.texture_disabled = textures[3]
	button.toggled.connect(func(_on: bool) -> void: _root.queue_redraw())
	_map_buttons.append(button)
	_root.add_child(button)


func _prepare_ownership(state: GameState, reference: Dictionary, colors: Dictionary) -> void:
	_prepared_buildings.clear()
	_unit_markers.clear()
	var bitmaps := _art.bitmaps
	var source := bitmaps.resource_ref(1161)
	var palette := bitmaps.palette_quads(source["member"], source["palette_index"])
	var owners := palette.duplicate()
	var nationwide := CampaignLoader.is_nationwide(state.campaign_id)
	for id in reference["buildings"].size():
		var original: Dictionary = reference["buildings"][id]
		var live: RefCounted = state.building(id)
		var valid: bool = live.military_status != 0 if live != null else not nationwide and original["valid"]
		if not valid:
			if id < 50:
				owners.encode_u32((id + 1) * 4, 0)
			continue
		var owner: int = live.owner if live != null else int(original["owner"])
		var color := _realm_color(state, reference, colors, owner)
		if id < 50:
			owners.encode_u32((id + 1) * 4, (palette.decode_u32((color + 1) * 4) & 0xffffff) | 0x48000000)
		elif (live != null and (live.under_construction or (live.building_type < 0 and live.durability == 0))) or (live == null and not original["can_station_officers"]):
			continue
		var center: Array = original["center"]
		var cell: Vector2i = Vector2i(int(center[0]), int(center[1])) if live == null else live.cell * 5 + Vector2i(2, 2)
		var marker := _graphic_texture((1050 if id < 50 else 999) + color)
		_prepared_buildings.append({"point": MAP_ORIGIN + _position(cell), "texture": marker, "city": id < 50})
	owners[3] = 0
	var surface := Surface.new(MAP_SIZE)
	_stamp(surface, 1156, PackedByteArray(), -MAP_ORIGIN, 0xff02)
	_stamp(surface, 1163, PackedByteArray(), Vector2i.ZERO, 0xff02)
	_stamp(surface, 1161, owners, Vector2i.ZERO, 0x40)
	_stamp(surface, 1162, owners, Vector2i.ZERO, 0x40)
	_country_map = ImageTexture.create_from_image(Image.create_from_data(MAP_SIZE.x, MAP_SIZE.y, false, Image.FORMAT_RGB8, surface.to_rgb8()))
	var observers := Vision.observers(state)
	for army: GameState.Army in state.armies.values():
		if army.formation < 0 or army.soldiers <= 0 or army.order_type >= 21:
			continue
		if not Vision.visible(state, army.id, observers):
			continue
		var color := _realm_color(state, reference, colors, army.owner)
		if color < 50:
			_unit_markers.append({"point": MAP_ORIGIN + _position(army.position), "texture": _graphic_texture(1170 + color)})


func _prepare_rankings(state: GameState, reference: Dictionary, colors: Dictionary) -> void:
	_rankings.clear()
	_add_text("b6d5a44fb1c6a6e6ba5d".hex_decode(), RANK_ORIGIN + Vector2i(21, 11), 24, 6, 5)
	var realms: Array[int] = []
	var campaign := CampaignLoader.campaign_definition(state.campaign_id)
	var nationwide := bool(campaign.get("nationwide", false))
	var regional_forces: Array = campaign.get("forces", [])
	for id in reference["forces"].size():
		var original: Dictionary = reference["forces"][id]
		var live: GameState.Force = state.forces.get(id)
		var independent: bool = live != null and live.parent_force == id
		var outside: bool = not nationwide and live == null and id not in regional_forces and original["valid"] and int(original["parent"]) == id and original["ordinary"]
		if independent or outside:
			realms.append(id)
	var reports := Overview.collect(state, reference, realms)
	for id in realms:
		var realm: GameState.Force = state.forces.get(id)
		reports[id]["reputation"] = int(reference["forces"][id]["reputation"]) if realm == null else realm.reputation
	var stats := ["reputation", "cities", "officers", "soldiers"]
	for column in stats.size():
		var field: String = stats[column]
		_add_text(String(RANK_LABELS[column]).hex_decode(), RANK_ORIGIN + Vector2i(COLUMN_X[column], 46), 16, 14, 0)
		var ordered := realms.duplicate()
		if column >= 2 and Vision.active(state):
			ordered = ordered.filter(func(id: int) -> bool: return Vision.player_owned(state, id))
		ordered.sort_custom(func(a: int, b: int) -> bool:
			return reports[a][field] > reports[b][field] if reports[a][field] != reports[b][field] else a < b)
		var rank := 0
		var previous: int = -1
		for index in ordered.size():
			var id: int = ordered[index]
			var value: int = reports[id][field]
			if previous != value:
				previous = value
				rank = index + 1
			if index < 3 or id == state.player_force:
				var y := 74 + (index * 28 if index < 3 else 92)
				var at := RANK_ORIGIN + Vector2i(RANK_X[column], y)
				var color := int(colors[id])
				var name := _realm_name(state, reference, id)
				_add_text(("%2d" % rank).to_ascii_buffer(), at, 16, 7, 1)
				_rankings.append({"point": at + Vector2i(20, 0), "texture": _graphic_texture(1050 + color)})
				_add_text(name, at + Vector2i(40, 0), 16, 7, 1)
				_add_text(("%7d" % value).to_ascii_buffer(), at + Vector2i(112, 0), 16, 7, 1)


func _draw() -> void:
	if _country_map == null:
		return
	_root.draw_texture(_background, Vector2.ZERO)
	_root.draw_texture(_frame, RANK_ORIGIN)
	var borders := _map_buttons[0].button_pressed
	if borders:
		_root.draw_texture(_country_map, MAP_ORIGIN)
	else:
		_root.draw_texture(_terrain_map, MAP_ORIGIN)
	for mark in _prepared_buildings:
		if mark["city"] or _map_buttons[1].button_pressed:
			_draw_marker(mark)
	if _map_buttons[2].button_pressed:
		for mark in _unit_markers:
			_draw_marker(mark)
	_root.draw_rect(_camera_mark, Color.WHITE, false, 1)
	for item in _rankings:
		_root.draw_texture(item["texture"], item["point"])


func _draw_marker(mark: Dictionary) -> void:
	var texture: Texture2D = mark["texture"]
	_root.draw_texture(texture, Vector2(mark["point"]) - texture.get_size() / 2.0)


func _add_text(bytes: PackedByteArray, at: Vector2i, size: int, style: int, outline: int) -> void:
	var img := _font.render(bytes, size, style, outline)
	_rankings.append({"point": at, "texture": ImageTexture.create_from_image(img)})


func _stamp(surface: RefCounted, id: int, colors: PackedByteArray, at: Vector2i, mode: int) -> void:
	var bits := _art.bitmaps
	var b := bits.resource_ref(id)
	var art := bits.read_indexed_image(b["member"], b["image_index"])
	var palette := bits.palette_quads(b["member"], b["palette_index"]) if colors.is_empty() else colors
	surface.blit_native(art["pixels"], art["stride"], Vector2i(art["width"], art["height"]), palette, at, mode)


func _graphic_texture(id: int) -> Texture2D:
	if not _graphic_textures.has(id):
		_graphic_textures[id] = ImageTexture.create_from_image(_art.graphic(id))
	return _graphic_textures[id]


func _cancel_map_press() -> void:
	_map_pressed = false


func _notification(what: int) -> void:
	if what in [NOTIFICATION_WM_WINDOW_FOCUS_OUT, NOTIFICATION_WM_MOUSE_EXIT, NOTIFICATION_PAUSED]:
		_cancel_map_press()


func _map_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and _map_pressed and not get_viewport().get_visible_rect().has_point(event.position):
		_cancel_map_press()
		return
	if not event is InputEventMouseButton or event.button_index != MOUSE_BUTTON_LEFT:
		return
	var local := Vector2(event.position) - Vector2(MAP_ORIGIN)
	var on_map := not event.is_canceled() and Rect2(Vector2.ZERO, MAP_SIZE).has_point(local) \
			and _art.graphic(1163).get_pixelv(Vector2i(local)).a > 0.0
	var pick: bool = _map_pressed and not event.pressed and on_map
	_map_pressed = event.pressed and on_map
	if pick:
		map_picked.emit(Vector2(local.x - MAP_CENTER_X, local.y) * MAP_PIXEL_SCALE + TILE_OFFSET)
		_camera_mark.position = Vector2(event.position) - _camera_mark.size / 2.0
		_root.queue_redraw()


static func _position(subcell: Vector2i) -> Vector2i:
	var cell := subcell / 5
	return Vector2i(MAP_CENTER_X + (cell.x - cell.y) * 2, cell.x + cell.y)


static func _realm_color(state: GameState, reference: Dictionary, colors: Dictionary, id: int) -> int:
	if id < 0:
		return 50
	var force: GameState.Force = state.forces.get(id)
	var realm: int = force.parent_force if force != null else int(reference["forces"][id]["parent"])
	return int(colors.get(realm, 50))


static func _realm_name(state: GameState, reference: Dictionary, id: int) -> PackedByteArray:
	if state.forces.has(id):
		return state.force_name_bytes(id)
	var realm: Dictionary = reference["forces"][id]
	var title := String(realm["country_name_hex"]).hex_decode()
	if not title.is_empty():
		return title
	var ruler: GameState.Person = state.persons[int(realm["ruler"])]
	return ruler.surname_code + ruler.given_name_code


static func _hud_texture(file: String) -> Texture2D:
	return ImageTexture.create_from_image(OriginalImage.load_png("res://imported/hud/" + file))
