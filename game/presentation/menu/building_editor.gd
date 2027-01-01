extends "res://presentation/menu/world_editor_panel.gd"
## The original PK city, facility and obstacle editors share a building preview.

signal committed(ids: Array[int])

const Rules = preload("res://core/commands/world_edit.gd")
const Catalog = preload("res://presentation/menu/information_catalog.gd")
const MapCatalog = preload("res://presentation/menu/administrative_map.gd")
const TerritoryRows = preload("res://presentation/menu/territory_information_rows.gd")
const NumberDialog = preload("res://presentation/menu/number_dialog.gd")
const Confirmation = preload("res://presentation/menu/sortie_confirmation.gd")
const Preferences = preload("res://presentation/game_preferences.gd")
const WINDOWS := {
	&"city": [Vector2i(4, 5), Vector2i(1016, 759), 348, 528, 20, "bd73bfe8b3a3a5ab", 8487, 8500],
	&"facility": [Vector2i(48, 69), Vector2i(928, 603), 252, 384, 14, "bd73bfe8b35dac49", 8504, 8505],
	&"obstacle": [Vector2i(48, 69), Vector2i(928, 567), 276, 356, 13, "bd73bfe8bbd9c3aaaaab", 8509, 8510],
}
const FIELDS := {
	"population": ["ab44a74ca7d0a448a466", 8488], "military_population": ["a74ca7d0a448a466", 8489],
	"soldiers": ["a468a74c", 8490], "order": ["a5c1a4df", 8491],
	"commerce": ["a6acaf71", 8492], "agriculture": ["a6acc3ac", 8493],
	"durability": ["ad40a45b", 8494], "morale": ["a468aef0", 8496],
	"commerce_max": ["b3cca46aa6acaf71", 8497], "agriculture_max": ["b3cca46aa6acc3ac", 8498],
	"max_durability": ["b3cca46aad40a45b", 8499],
}

var active: bool:
	get: return _state != null

var _state: GameState
var _map_view: MapView
var _kind: StringName
var _window: Array
var _catalog := Catalog.new()
var _map_catalog := MapCatalog.new()
var _number: CanvasLayer
var _confirmation := Confirmation.new()
var _root := Control.new()
var _preview := SubViewport.new()
var _frames: Dictionary
var _baseline: Dictionary
var _draft: Dictionary
var _candidates: Array[int] = []
var _current := -1
var _name_offset := 0
var _pending_number := ""
var _catalog_position := Vector2i.ZERO
var _catalog_order := -1
var _catalog_directions: Catalog.Order.Directions
var _from_map := false
var _tactics: Array
var _rows: RefCounted
var _fields: Dictionary
var _tactic_controls: Dictionary


func setup(font: OriginalFont, map_view: MapView) -> void:
	_font = font
	_map_view = map_view
	layer = 42
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_STOP
	_root.gui_input.connect(_detail_input)
	add_child(_root)
	_root.hide()
	_preview.size = Vector2i(512, 256)
	_root.add_child(_preview)
	add_child(_catalog)
	_catalog.setup(font)
	_catalog.domain_selected.connect(_on_list_selected)
	_catalog.editing_confirmed.connect(_commit)
	_catalog.editor_close_requested.connect(_request_close)
	_catalog.editor_map_requested.connect(_switch_to_map)
	add_child(_map_catalog)
	_map_catalog.setup(font, _art, _text, &"city")
	_map_catalog.selected.connect(_open_detail)
	_map_catalog.list_requested.connect(_switch_to_list)
	_map_catalog.confirmed.connect(_commit)
	_map_catalog.close_requested.connect(_request_close)
	add_child(_confirmation)
	_confirmation.setup(font)
	_confirmation.answered.connect(_on_discard_answered)


func open(state: GameState, kind: StringName) -> Error:
	if active or not Rules.available(state):
		return ERR_UNAVAILABLE
	_candidates = Rules.building_candidates(state, kind)
	if _candidates.is_empty():
		return ERR_DOES_NOT_EXIST
	if _number == null:
		var error := _art.load_editor_art()
		if error != OK:
			return error
		error = _text.load_bundle()
		if error != OK:
			return error
		_number = NumberDialog.new()
		add_child(_number)
		_number.setup(_font)
		_number.layer = layer + 1
		_number.closed.connect(_on_number_closed)
	_state = state
	_kind = kind
	_window = WINDOWS[kind]
	_rows = TerritoryRows.new(state)
	for id in _candidates:
		_baseline[id] = Rules.building_values(state.building(id), kind)
	_draft = _baseline.duplicate(true)
	if kind == &"city":
		_tactics = CampaignLoader.scenario_info(state.scenario_id).tactics
	_catalog_position = Vector2i.ZERO
	_catalog_order = -1
	_from_map = kind == &"city" and Preferences.catalog_map_preferred(kind)
	if _from_map:
		_show_map()
		return OK
	var error := _show_catalog()
	if error != OK:
		_close()
	return error


func _show_catalog() -> Error:
	_root.hide()
	_map_catalog.close()
	var error := _catalog.open_building_editor(_state, _kind, _candidates, _changes())
	if error != OK:
		return error
	if _catalog_position != Vector2i.ZERO:
		_catalog._page = _catalog_position.x
		_catalog._show_catalog(_catalog_position.y)
	if _catalog_order >= 0:
		_catalog.restore_order(_catalog_order, _catalog_directions)
	return OK


func _remember_catalog() -> void:
	_catalog_position = Vector2i(_catalog._page, _catalog._offset)
	_catalog_order = _catalog._order_column
	_catalog_directions = _catalog._directions


func _switch_to_map() -> void:
	_remember_catalog()
	_from_map = true
	Preferences.set_catalog_map_preferred(&"city", true)
	_show_map()


func _switch_to_list() -> void:
	_from_map = false
	Preferences.set_catalog_map_preferred(&"city", false)
	_show_catalog()


func _show_map() -> void:
	_root.hide()
	_catalog._root.hide()
	_map_catalog.open(_state, _candidates, _changes(), _art.map_anchors)


func _on_list_selected(_category: StringName, id: int, ordered: Array[int]) -> void:
	_remember_catalog()
	_candidates = ordered
	_open_detail(id)


func _open_detail(id: int) -> void:
	_catalog._root.hide()
	_map_catalog.close()
	_current = id
	_name_offset = clampi(_candidates.find(id) - int(_window[4]) + 1, 0, maxi(0, _candidates.size() - int(_window[4])))
	_root.show()
	_draw_detail(true)


func _return_to_catalog() -> void:
	if _from_map:
		_show_map()
	else:
		_show_catalog()


func _draw_detail(update_preview: bool) -> void:
	var dims: Vector2i = _window[1]
	if not _frames.has(_kind):
		var panels: Array[Rect2i] = [Rect2i(93, 108, 572, 296)]
		match _kind:
			&"city": panels.append(Rect2i(93, 413, 655, 244))
			&"facility": panels.append(Rect2i(93, 413, 568, 88))
			&"obstacle": panels.append(Rect2i(93, 413, 264, 52))
		_frames[_kind] = ImageTexture.create_from_image(_art.editor_frame(dims, _window[2], panels, _window[3]))
	_begin_detail(_root, _frames[_kind], _window[0])
	var site := _state.building(_current)
	var title := String(_window[5]).hex_decode()
	_label(title, Rect2i(93, 47, title.size() * 12, 24), 24)
	_header(site)
	_add_texture(ImageTexture.create_from_image(_art.graphic(1361)), Vector2i(117, 124))
	_add_texture(_preview.get_texture(), Vector2i(122, 129))
	if update_preview:
		_map_view.draw_region_preview(_preview, site.cell, _current, _changes().get(_current, {}))
	_fields.clear()
	_tactic_controls.clear()
	if _kind == &"city":
		_city_fields()
	else:
		_number_field("durability", Vector2i(117, 425), 120)
		if _kind == &"facility":
			_number_field("soldiers", Vector2i(372, 425), 168)
			_number_field("morale", Vector2i(372, 461), 168)
	var changed: bool = _baseline[_current] != _draft[_current]
	_button(CLOSE, "c3f6b3ac".hex_decode(), dims - Vector2i(380, 88), 120, 24, _return_to_catalog, 8354)
	_button(RESET, "a8faaef8".hex_decode(), dims - Vector2i(236, 88), 120, 24, _reset_current, int(_window[7]) + int(not changed), not changed)
	_icon(1284, Vector2i(dims.x - 89, 60), _return_to_catalog)
	_icon(1293, Vector2i(dims.x - 123, 40), _set_hint.bind(int(_window[6])))
	var visible_rows: int = _window[4]
	for row in mini(visible_rows, _candidates.size() - _name_offset):
		var id := _candidates[row + _name_offset]
		var name: PackedByteArray = _state.building(id).name_code
		_button([290, 291, 292], name, Vector2i(dims.x - 232, 136 + row * 24), 80, 16, _open_detail.bind(id))
	if _candidates.size() > visible_rows:
		_icon(1315, Vector2i(dims.x - 135, 130), _scroll.bind(-1), _name_offset == 0)
		_icon(1314, Vector2i(dims.x - 135, 134 + visible_rows * 24), _scroll.bind(1), _name_offset + visible_rows >= _candidates.size())
	_add_hint(_window[6])


func _header(site: RefCounted) -> void:
	var title := [1321, 1322, 1323]
	if _kind != &"city":
		_plate(title, site.name_code, Rect2i(233 if _kind == &"obstacle" else 209, 43, 124, 32))
		return
	_plate(title, site.name_code, Rect2i(209, 43, 52, 32))
	var current: PackedByteArray = _rows._military.values(_current)["columns"][4]
	_plate(title, current, Rect2i(269, 43, 52, 32))
	var study: PackedByteArray = _rows.fields(_current)[124]
	if not study.is_empty():
		_plate(title, study + "add7a6e6".hex_decode(), Rect2i(333, 43, 100, 32))


func _city_fields() -> void:
	var left := ["order", "commerce", "agriculture", "durability"]
	var right := ["population", "military_population", "soldiers", "morale"]
	for row in 4:
		_number_field(left[row], Vector2i(121, 425 + row * 36), 120)
		_number_field(right[row], Vector2i(461, 424 + row * 36), 168)
	var maximum := ["commerce_max", "agriculture_max", "max_durability"]
	for row in 3:
		_number_field(maximum[row], Vector2i(341, 460 + row * 36), 0)
	_plate(CAPTION, "a74caa6b".hex_decode(), Rect2i(127, 587, 88, 28))
	_plate(CAPTION, "af53a9ca".hex_decode(), Rect2i(467, 587, 88, 28))
	for i in 3:
		_tactic(9 + i, Vector2i(212 + i * 56, 581), [1348, 1349, 1350])
	_tactic(30, Vector2i(380, 581), [1351, 1352, 1353])
	for i in 4:
		_tactic(23 + i, Vector2i(212 + i * 56, 617), [1339, 1340, 1341])
	_tactic(39, Vector2i(557, 581), [1330, 1331, 1332])
	_tactic(40, Vector2i(613, 581), [1330, 1331, 1332])


func _tactic(tactic: int, at: Vector2i, skin: Array) -> void:
	var draft: Dictionary = _draft[_current]
	var selected: bool
	match tactic:
		39: selected = draft["fortified_coverage"]
		40: selected = draft["extended_attack_range"]
		_: selected = draft["defense_tactic"] == tactic
	var name := String(_tactics[tactic]).hex_decode()
	_tactic_controls[tactic] = _button(skin, name, at, 56, 16, _select_tactic.bind(tactic), -1, false, selected)


func _select_tactic(tactic: int) -> void:
	Rules.select_city_defense(_draft[_current], tactic)
	_draw_detail(false)


func _number_field(field: String, at: Vector2i, value_width: int) -> void:
	var spec: Array = FIELDS[field]
	var label := String(spec[0]).hex_decode()
	var draft: Dictionary = _draft[_current]
	var unavailable: bool = field == "morale" and draft["soldiers"] == 0
	_fields[field] = _button(FIELD, label, at, 88, 16, _open_number.bind(field, label), 8495 if unavailable else spec[1], unavailable)
	if value_width <= 0:
		return
	var limits := Rules.building_limits(_state.building(_current), draft, field)
	var value := PackedByteArray() if unavailable else ("%d/%d" % [draft[field], limits.y]).to_ascii_buffer()
	_plate(VALUE, value, Rect2i(at + Vector2i(96, 0), Vector2i(value_width, 28)), true)


func _open_number(field: String, label: PackedByteArray) -> void:
	_pending_number = field
	var draft: Dictionary = _draft[_current]
	var limits := Rules.building_limits(_state.building(_current), draft, field)
	_number.open(limits.x, limits.y, draft[field], label)


func _on_number_closed(accepted: bool, amount: int) -> void:
	if accepted:
		Rules.edit_building_number(_draft[_current], _pending_number, amount)
		_draw_detail(_pending_number in ["durability", "max_durability", "commerce", "commerce_max",
			"agriculture", "agriculture_max", "soldiers", "morale"])
	_pending_number = ""


func _reset_current() -> void:
	_draft[_current] = _baseline[_current].duplicate()
	_draw_detail(true)


func _changes() -> Dictionary:
	var changes := {}
	for id: int in _draft:
		if _draft[id] != _baseline[id]:
			changes[id] = _draft[id]
	return changes


func _commit() -> void:
	var changes := _changes()
	var error := Rules.apply_buildings(_state, _map_view._terrain, _kind, changes)
	if error != OK:
		push_error("Cannot update the campaign buildings: %s" % error_string(error))
		return
	var ids: Array[int] = []
	ids.assign(changes.keys())
	_close()
	committed.emit(ids)


func _request_close() -> void:
	if _changes().is_empty():
		_close()
		return
	var question: PackedByteArray = _text.literal_message(7509)["display_bytes"]
	if not _confirmation.open_question(question):
		_resume_catalog()


func _on_discard_answered(accepted: bool) -> void:
	if accepted:
		_close()
	else:
		_resume_catalog()


func _resume_catalog() -> void:
	_catalog._editor_awaiting_close = false
	_map_catalog._paused = false
	if _catalog.active:
		_catalog._footer.grab_focus()


func _close() -> void:
	_root.hide()
	_catalog._root.hide()
	_catalog._editor_awaiting_close = false
	_map_catalog.close()
	_baseline.clear()
	_draft.clear()
	_rows = null
	_state = null


func _scroll(step: int) -> void:
	_name_offset = clampi(_name_offset + step, 0, maxi(0, _candidates.size() - int(_window[4])))
	_draw_detail(false)


func _detail_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and not _number.is_open():
		if event.button_index == MOUSE_BUTTON_RIGHT and not event.pressed:
			_return_to_catalog()
		elif event.pressed and event.position.x - _detail_page.position.x >= _window[0].x + _window[1].x - 248 and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			if _candidates.size() > int(_window[4]):
				_scroll(-1 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1)


func _unhandled_key_input(event: InputEvent) -> void:
	if _root.visible and not _number.is_open() and event is InputEventKey and event.keycode == KEY_ESCAPE and not event.pressed:
		_return_to_catalog()
		get_viewport().set_input_as_handled()
