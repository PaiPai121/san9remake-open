extends "res://presentation/menu/information_card.gd"
## Original officer profile, with separate biography and tactic pages.

signal treasures_requested(ids: Array[int])

const AbilityChart := preload("res://presentation/menu/ability_chart.gd")
const Portraits = preload("res://presentation/campaign_portraits.gd")
const TacticAvailability = preload("res://core/rules/tactic_availability.gd")
const Definitions := preload("res://core/data/army_definitions.gd")
const SOURCE := "res://assets/original/art/officer-catalog.json"
const FIELD_INSETS := {69: 17, 75: 8, 101: 11, 95: 12}

var _formatter: PersonSelectorRows
var _definitions: RefCounted
var _courtesy_names: Dictionary
var _radar: Image
var _field_labels: Dictionary
var _panels: Dictionary[int, Texture2D] = {}
var _strips: Dictionary[Vector2i, Texture2D] = {}
var _tactic_icons: Dictionary[Vector2i, Texture2D] = {}
var _tactic_labels: Dictionary[Vector2i, Texture2D] = {}
var _mode := 0
var _modes: Array[TextureButton] = []
var _treasures: TextureButton


func open(state: GameState, id: int, ordered_ids: Array[int]) -> Error:
	_courtesy_names = CampaignLoader.officer_courtesy_names(state.scenario_id)
	if _courtesy_names.is_empty():
		return ERR_FILE_CORRUPT
	_formatter = PersonSelectorRows.new(state)
	_definitions = Definitions.new(state.scenario_id)
	_tactic_labels.clear()
	_mode = 0
	var profile: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(SOURCE))
	return _open_card(state, id, ordered_ids, profile["detail"])


func _item_name(id: int) -> PackedByteArray:
	var person: GameState.Person = _state.persons[id]
	return _trim(person.surname_code) + _trim(person.given_name_code)


func _build_card_frame() -> Error:
	_radar = _read_radar(_art.bitmaps.read_original_member("G_RadarL.s9"))
	if _radar == null:
		return ERR_FILE_CORRUPT
	# Apply the original black transparency key once for the entire roster.
	for y in _radar.get_height():
		for x in _radar.get_width():
			var pixel := _radar.get_pixel(x, y)
			if (pixel.r8 | pixel.g8 | pixel.b8) == 0:
				_radar.set_pixel(x, y, Color.TRANSPARENT)
	_add_image(_art.graphic(88), _point(_layout["portrait_frame"]))
	_add_image(_art.graphic(89), Vector2i(380, 120))
	var title := String(_layout["title"]).hex_decode()
	var title_at := _point(_layout["title_position"])
	_add_texture(_caption(title, 24, 7), title_at + Vector2i(1, 2))
	_add_image(_art.strip([90, 91, 92], int(_layout["name_width"])), _name_origin())
	var panels: Array = _layout["panels"]
	_add_image(_panel_bitmap(panels[0]), Vector2i(panels[0][0], panels[0][1]))
	for index in 4:
		var at := _point(_layout["ability_positions"][index])
		var label := String(_layout["ability_names"][index]).hex_decode()
		_add_texture(_caption(label, 16, int([6, 2, 4, 25][index]), 0), at)
	for field: Dictionary in _layout["fields"]:
		_field_labels[int(field["column"])] = _literal(field["caption_message"])
	var buttons: Array = _layout["buttons"]
	_treasures = _button(buttons[0], _show_treasures)
	for index in 2:
		_modes.append(_button(buttons[index + 1], func() -> void:
			_mode = index
			_refresh_item()))
	return OK


func _build_selected_card(id: int) -> void:
	var person: GameState.Person = _state.persons[id]
	var name := _item_name(id)
	var registration: Dictionary = _state.registered_officer_texts.get(str(id), {})
	var courtesy := String(registration.get("courtesy", "")).hex_decode()
	if id < 700:
		courtesy = _courtesy_names[id]
	if not courtesy.is_empty():
		name += String(_layout["courtesy_left"]).hex_decode() + courtesy + String(_layout["courtesy_right"]).hex_decode()
	_center(name, 24, _name_origin(), Vector2i(int(_layout["name_width"]), 28))
	var portrait := Portraits.large(_art, _state, person.portrait)
	_append_image(portrait, _point(_layout["portrait_position"]))
	_append_image(_radar_shape(person), _point(_layout["radar_position"]))
	var values := _formatter.page_values(person, 1)
	var originals := [person.leadership, person.strength, person.intelligence, person.politics]
	var current := [person.effective_leadership, person.effective_strength, person.effective_intelligence, person.effective_politics]
	for index in 4:
		var modifier: int = current[index] - originals[index]
		if modifier != 0:
			values[27 + index] = ("%3d%s%2d" % [current[index], "+" if modifier > 0 else "-", absi(modifier)]).to_ascii_buffer()
		var field: Dictionary = _layout["fields"][index]
		_field(field, values.get(27 + index, PackedByteArray()))
	if _mode == 0:
		_build_biography(person)
	else:
		_build_tactics(person)
	_treasures.disabled = person.item_count == 0
	for index in _modes.size():
		_modes[index].disabled = _mode == index


func _build_biography(person: GameState.Person) -> void:
	_append_panel(1)
	_append_panel(2)
	var values := _formatter.page_values(person, 2)
	for page in [3, 4]:
		values.merge(_formatter.page_values(person, page), true)
	values[26] = values.get(25, PackedByteArray())
	for index in range(4, _layout["fields"].size()):
		var field: Dictionary = _layout["fields"][index]
		_field(field, _trim(values.get(int(field["column"]), PackedByteArray())))
	var registration: Dictionary = _state.registered_officer_texts.get(str(person.id), {})
	var copy := String(registration.get("biography", "")).hex_decode()
	if person.id < 700:
		var source_index := person.character_key
		var index := source_index - 7 if source_index >= 570 else source_index
		if index < 679 and source_index not in range(563, 570):
			copy = _literal(0x80000000 | index)
	var at := Vector2i(180, 640)
	for line in _lines(copy, 48):
		_card.append({"texture": _caption(line, 16, 7), "at": at})
		at.y += 16


func _build_tactics(person: GameState.Person) -> void:
	_append_panel(3)
	_append_image(_art.graphic(93), Vector2i(168, 404))
	_field_strip(69, Vector2i(96, 404), 32, String(_layout["tactic_title"]).hex_decode())
	var available := TacticAvailability.levels(_state, person)
	for group in 9:
		var y := 412 + group * 32
		var name := String(_layout["tactic_labels"][group]).hex_decode()
		_field_strip(101, Vector2i(176, y), 32, name)
		_field_strip(95, Vector2i(234, y), 24, str(person.proficiency[group]).to_ascii_buffer(), true)
		var limits: Array = _layout["tactic_ranges"][group]
		for tactic in range(int(limits[0]), int(limits[1]) + 1):
			var learned := available[tactic] > 0
			var at := Vector2i(298 + (tactic - int(limits[0])) * 72, y)
			var icon := Vector2i(int(_layout["tactic_icons"][group]), int(learned))
			if not _tactic_icons.has(icon):
				var pixels := _art.graphic(icon.x).get_region(Rect2i(68 * icon.y, 0, 68, 24))
				_tactic_icons[icon] = ImageTexture.create_from_image(pixels)
			_card.append({"texture": _tactic_icons[icon], "at": at})
			var key := Vector2i(tactic, 7 if learned else 15)
			if not _tactic_labels.has(key):
				_tactic_labels[key] = _caption(String(_definitions.tactic_names[tactic]).hex_decode(), 16, key.y, 0)
			var label := _tactic_labels[key]
			_card.append({"texture": label, "at": at + (Vector2i(68, 24) - Vector2i(label.get_size())) / 2})


func _field(field: Dictionary, value: PackedByteArray) -> void:
	var at := _point(field["position"])
	var label: PackedByteArray = _field_labels[int(field["column"])]
	at.x += _field_strip(int(field["label_graphic"]), at, int(field["label_width"]), label) + 6
	_field_strip(95, at, int(field["value_width"]), value, int(field["style"]) == 1)


func _field_strip(graphic: int, at: Vector2i, content_width: int, value: PackedByteArray, align_right := false) -> int:
	var inset := int(FIELD_INSETS[graphic])
	var width := content_width + 2 * inset
	var key := Vector2i(graphic, width)
	if not _strips.has(key):
		_strips[key] = ImageTexture.create_from_image(_art.strip([graphic, graphic + 1, graphic + 2], width))
	_card.append({"texture": _strips[key], "at": at})
	if align_right and not value.is_empty():
		var label := _caption(value, 16, 7, 0)
		_card.append({"texture": label, "at": at + Vector2i(width - inset - label.get_width(), (24 - label.get_height()) / 2)})
	else:
		_center(value, 16, at, Vector2i(width, 24))
	return width


func _append_panel(index: int) -> void:
	var box: Array = _layout["panels"][index]
	if not _panels.has(index):
		_panels[index] = ImageTexture.create_from_image(_panel_bitmap(box))
	_card.append({"texture": _panels[index], "at": Vector2i(box[0], box[1])})


func _panel_bitmap(box: Array) -> Image:
	return _art.frame([60, 61, 62, 63, 59, 64, 65, 66, 67], Vector2i(box[2] - box[0], box[3] - box[1]))


static func _read_radar(source: PackedByteArray) -> Image:
	# G_RadarL stores bottom-up BGR rows without row padding, then two
	# trailing bytes. Read the original pixels even in builds without BMP.
	const SIDE := 164
	const START := 54
	if source.size() != START + SIDE * SIDE * 3 + 2 or source.decode_u16(0) != 0x4d42 \
			or source.decode_u32(10) != START or source.decode_s32(18) != SIDE or source.decode_s32(22) != SIDE \
			or source.decode_u16(28) != 24 or source.decode_u32(30) != 0:
		return null
	var rgb := source.slice(START, START + SIDE * SIDE * 3)
	for i in range(0, rgb.size(), 3):
		var blue := rgb[i]
		rgb[i] = rgb[i + 2]
		rgb[i + 2] = blue
	var image := Image.create_from_data(SIDE, SIDE, false, Image.FORMAT_RGB8, rgb)
	image.flip_y()
	image.convert(Image.FORMAT_RGBA8)
	return image


func _radar_shape(person: GameState.Person) -> Image:
	var center := int(_layout["radar_center"])
	return AbilityChart.clip(_radar, Vector2i(center, center), center, person.effective_leadership,
		person.effective_politics, person.effective_intelligence, person.effective_strength)


func _show_treasures() -> void:
	var ids: Array[int] = []
	for item: GameState.Treasure in _state.treasures.values():
		if item.owner == _ids[_selected]:
			ids.append(item.id)
	if not ids.is_empty():
		treasures_requested.emit(ids)


func _literal(message: int) -> PackedByteArray:
	return _trim(MessagePool.source.literal_message(message)["display_bytes"])


func _name_origin() -> Vector2i:
	return _point(_layout["title_position"]) + Vector2i(String(_layout["title"]).length() * 6 + 24, 0)


func _append_image(image: Image, at: Vector2i) -> void:
	_card.append({"texture": ImageTexture.create_from_image(image), "at": at})
