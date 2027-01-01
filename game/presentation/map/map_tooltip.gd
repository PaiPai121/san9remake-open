extends CanvasLayer
## The map's stationary information group, independent of the command picker.

const Information := preload("res://presentation/map/map_information_text.gd")
const LabelText := preload("res://presentation/map/map_label_text.gd")
const Backdrop := preload("res://presentation/map/map_backdrop_sprite.gd")
const Vision := preload("res://core/rules/companion_vision.gd")
const Definitions := preload("res://core/data/army_definitions.gd")
const BuildingNames := preload("res://core/data/building_names.gd")

var site := -1
var _panel := Node2D.new()
var _frames := {}
var _styles := {}
var _row_textures: Dictionary[PackedByteArray, Texture2D] = {}
var _information: Information
var _art: San9MainmapTooltip
var _map: MapView
var _last_point := Vector2.INF
var _last_camera := Vector2.INF
var _campaign: GameState


func setup(map: MapView, information: Information) -> void:
	_information = information
	_map = map
	_map.hover_changed.connect(_invalidate)
	layer = 3
	add_child(_panel)
	_panel.hide()


func _invalidate(refresh_values: bool) -> void:
	# Several armies can move before the next pointer poll. Hit-test once,
	# keeping the panel anchored while the same unit remains under the cursor.
	_last_point = Vector2.INF
	if refresh_values:
		_campaign = null
	# Movement and removals can finish after the last pointer poll of this frame.
	if site >= 0:
		var plate := _map._map_label(site)
		if plate == null or not plate.visible or not _map.intelligence_visible(site):
			dismiss()


func dismiss() -> void:
	_last_point = Vector2.INF
	_campaign = null
	if site >= 0:
		site = -1
		_panel.hide()
		_map.set_hovered_object(-1)


func update_pointer(point: Vector2) -> void:
	var state := _map.state
	if _last_point == point and _last_camera == _map.camera.position and _campaign == state:
		return
	_last_camera = _map.camera.position
	_last_point = point
	var changed := _campaign != state
	_campaign = state
	var id := _map.hover_owner(point)
	if id == site and not changed:
		return
	_panel.hide()
	site = id
	_map.set_hovered_object(id)
	if id < 0 or not _map.intelligence_visible(id):
		return
	var unit := Vision.military_at(state, id)
	var army := unit is GameState.Army
	if not army and unit.building_type >= 10:
		return
	if _art == null:
		_map._art._load_indexed_art()
		_art = San9MainmapTooltip.new(null, null, _map._art._indexed_art)
	for part in _panel.get_children():
		_panel.remove_child(part)
		part.queue_free()
	var force: GameState.Force = state.forces.get(unit.owner)
	var realm: GameState.Force = state.forces.get(force.parent_force) if force != null else null
	var viewer: GameState.Force = state.forces.get(state.player_force)
	var own := viewer != null and realm != null and realm.id == viewer.parent_force
	var first := 407
	if own or (viewer == null and realm != null and realm.relation_flags & 1):
		first = 398
	elif realm != null and viewer != null and realm.relations[viewer.parent_force] >= 40:
		first = 416
	var extent := Vector2i(160, 240 if army else 316 if id < 50 and viewer != null else 248)
	var extra := maxi(0, int(get_viewport().get_visible_rect().size.x) - 1024)
	var shift := Vector2i(clampi(int(point.x) - 643, 0, extra), 0)
	var placement := San9MainmapInput.tooltip_placement(Vector2i(point) - shift, extent)
	_panel.position = Vector2i(placement["position"]) + shift
	_background(first, extent, Vector2i.ZERO)
	var plate := _map._map_label(id)
	if id < 50:
		if unit.major_city or id in _map._label_rules["special_city_ordinals"]:
			_marker(1245 if unit.major_city else 1244, Vector2i(102, 26))
		if plate._emperor_marker != null:
			_marker(1243, Vector2i(124, 26))
	var color := realm.color if realm != null else BuildingArt.NEUTRAL_FLAG_COLOR
	var emblem := realm.emblem if realm != null else -1
	if army:
		var flag: Dictionary = _map._army_art.flag_identity(state, unit)
		emblem = flag["emblem"]
	for part in _map._art.flag_parts(Vector2i(-13, 12), 7, color, emblem, 22):
		_panel.add_child(_map._make_part_sprite(part))
	_text(plate._texts.back()[0], Vector2i(64, 24), 80 if army else 32 if id < 50 else 48, 0 if army else 2)
	var status := _map.displayed_status(id, unit)
	var ruler := _person(force.ruler if own else realm.ruler if realm != null else -1)
	var values := [_information.statuses[status], ruler]
	var columns: Array
	if army:
		var defs := Definitions.new(state.scenario_id, state)
		var formation := int(_map.displayed_formation(unit, defs)["formation"])
		var title := _art.unit_definition_name(formation, _information.messages)
		columns = [15, 31 if own else 33, 26, 12, 18, 41 if formation in range(20, 27) else 42, 29]
		var strength := plate.army_values()
		values.append_array([BuildingNames.departure(state, unit), str(strength.x),
			_morale(strength.x, strength.y, true), title["raw"], str(unit.officers.size())])
	else:
		columns = [4, 22 if own else 24, 40]
		values.append(_person(unit.commander))
		if viewer != null and id < 50:
			columns.append_array([50, 51, 53])
			values.append_array([str(unit.order), "%4d/%4d" % [unit.commerce, unit.commerce_max],
				"%4d/%4d" % [unit.agriculture, unit.agriculture_max]])
		columns.append_array([55, 45, 29, 34])
		var garrison := plate.building_values()
		values.append_array(["%4d/%4d" % [garrison.z, unit.max_durability], _morale(garrison.x, garrison.y, false),
			str(garrison.x), _officer_counts(unit, id, viewer)])
	for row in columns.size():
		var metadata := _art.unit_column_metadata(columns[row]) if army else _information.columns.column_metadata("city", columns[row])
		var label := _information.caption(metadata)
		var y := 64 + row * 24
		_text(label, Vector2i(16, y), 32, 2, 14)
		var raw: PackedByteArray = values[row].to_ascii_buffer() if values[row] is String else values[row]
		_text(raw, Vector2i(64, y), 80, 2 if row < 3 or (army and row == 5) else 1)
		_background(425, Vector2i(128, 4), Vector2i(16, y + 22))
	_panel.show()


func _officer_counts(unit: RefCounted, id: int, viewer: GameState.Force) -> String:
	var observer: int = _map._site_observers.get(id, -1)
	if observer >= 0:
		# Scouting estimates officers present, never their action or assignment totals.
		var present := Vision.estimate(_campaign, id, observer, unit.officers.size(), true)
		return "%3d/%3d" % [present, 0]
	var available := 0
	for officer in unit.officers:
		if viewer == null or not _campaign.persons[officer].acted:
			available += 1
	var total := 0
	for person: GameState.Person in _campaign.persons.values():
		if person.status < 0 or person.status > 3:
			continue
		var field: GameState.Army = _campaign.armies.get(person.location)
		if (field.source_city if field != null else person.location) == id:
			total += 1
	return "%3d/%3d" % [available, total]


func _person(id: int) -> PackedByteArray:
	var person: GameState.Person = _campaign.persons.get(id)
	return person.surname_code + person.given_name_code if person != null else PackedByteArray()


func _morale(soldiers: int, morale: int, army: bool) -> String:
	if soldiers > 0:
		return "%3d/%3d" % [morale, 100]
	var metadata := _art.unit_column_metadata(18) if army else _information.columns.column_metadata("city", 45)
	return "-".repeat(metadata[8])


func _background(first: int, extent: Vector2i, at: Vector2i) -> void:
	var key := Vector2i(first, extent.y)
	if not _frames.has(key):
		var result := _art.separator_component(extent.x) if first == 425 else _art.background_component(extent, first)
		var bitmap: RefCounted = result["component"]["bitmap"]
		_frames[key] = ImageTexture.create_from_image(OriginalImage.palette_alpha_image(
			bitmap.pixels, bitmap.stride, Rect2i(Vector2i.ZERO, extent), bitmap.render_quads))
	var sprite := Backdrop.new()
	sprite.centered = false
	sprite.position = at
	sprite.material = _map._palette_material
	sprite.texture = _frames[key]
	_panel.add_child(sprite)


func _marker(graphic: int, at: Vector2i) -> void:
	var sprite := Sprite2D.new()
	sprite.centered = false
	sprite.position = at
	sprite.texture = _map._sprite_texture(graphic)
	_panel.add_child(sprite)


func _text(raw: PackedByteArray, at: Vector2i, width: int, alignment: int, style := 7) -> void:
	var end := raw.find(0)
	if end >= 0:
		raw = raw.slice(0, end)
	if raw.is_empty():
		return
	var spare := width - _map.font.measure(raw, 16)
	var x := spare / 2 if alignment == 2 else maxi(0, spare - 4) if alignment == 1 else 4
	if not _styles.has(style):
		_styles[style] = LabelText.make_material(_map.font, style)
	var text := LabelText.new()
	text.centered = false
	text.position = at + Vector2i(x - 1, 3)
	text.material = _styles[style]
	# The atlas holds shade operations only. The material supplies the row colour.
	if _row_textures.has(raw):
		text.texture = _row_textures[raw]
	else:
		text.set_text(_map.font, raw, 16)
		if _row_textures.size() >= 128:
			_row_textures.erase(_row_textures.keys()[0])
		_row_textures[raw] = text.texture
	_panel.add_child(text)
