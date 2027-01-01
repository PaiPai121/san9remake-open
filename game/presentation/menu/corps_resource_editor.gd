extends "res://presentation/menu/world_editor_panel.gd"
## PK's force catalog and the resource detail for its military districts.

signal committed

const Rules = preload("res://core/commands/world_edit.gd")
const Catalog = preload("res://presentation/menu/information_catalog.gd")
const MapCatalog = preload("res://presentation/menu/administrative_map.gd")
const CourtRows = preload("res://presentation/menu/court_information_rows.gd")
const NumberDialog = preload("res://presentation/menu/number_dialog.gd")
const Confirmation = preload("res://presentation/menu/sortie_confirmation.gd")
const Preferences = preload("res://presentation/game_preferences.gd")
const DETAIL_ORIGIN := Vector2i(4, 5)
const MONEY := "b8eaaaf7"
const FOOD := "a74cc2b3"

var active: bool:
	get: return _state != null

var _state: GameState
var _catalog := Catalog.new()
var _map_catalog := MapCatalog.new()
var _from_map := false
var _number: CanvasLayer
var _confirmation := Confirmation.new()
var _root := Control.new()
var _frame: ImageTexture
var _district_controls: Dictionary
var _original: Dictionary
var _balances: Dictionary
var _realms: Array[int] = []
var _realm := -1
var _realm_offset := 0
var _district_offset := 0
var _numeric_district := -1
var _numeric_grain := false
var _catalog_position := Vector2i.ZERO
var _catalog_order := -1
var _catalog_directions: Catalog.Order.Directions


func setup(font: OriginalFont) -> void:
	_font = font
	layer = 42
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_STOP
	_root.gui_input.connect(_detail_input)
	add_child(_root)
	_root.hide()
	add_child(_catalog)
	_catalog.setup(font)
	_catalog.domain_selected.connect(_select_realm)
	_catalog.editing_confirmed.connect(_commit)
	_catalog.editor_close_requested.connect(_request_close)
	_catalog.editor_map_requested.connect(_switch_to_map)
	add_child(_map_catalog)
	_map_catalog.setup(font, _art, _text)
	_map_catalog.selected.connect(_open_detail)
	_map_catalog.list_requested.connect(_switch_to_list)
	_map_catalog.confirmed.connect(_commit)
	_map_catalog.close_requested.connect(_request_close)
	add_child(_confirmation)
	_confirmation.setup(font)
	_confirmation.answered.connect(_on_discard_answered)


func open(state: GameState) -> Error:
	if active or not Rules.available(state):
		return ERR_UNAVAILABLE
	if _frame == null:
		var art_error := _load_art()
		if art_error != OK:
			return art_error
		_number = NumberDialog.new()
		add_child(_number)
		_number.setup(_font)
		_number.layer = layer + 1
		_number.closed.connect(_on_number_closed)
	_state = state
	_realms = Rules.realm_candidates(state)
	for realm: int in _realms:
		for id: int in Rules.districts(state, realm):
			var force: GameState.Force = state.forces[id]
			_original[id] = Vector2i(force.funds, force.food)
	_balances = _original.duplicate()
	_catalog_position = Vector2i.ZERO
	_catalog_order = -1
	_from_map = Preferences.catalog_map_preferred(&"realm")
	if _from_map:
		_show_map()
		return OK
	var error := _show_catalog()
	if error != OK or not _catalog.active:
		_close()
	return error


func _show_catalog() -> Error:
	_root.hide()
	_map_catalog.close()
	var error: Error = _catalog.open_realm_editor(_state, _realms, _changes())
	if error != OK or not _catalog.active:
		return error
	if _catalog_position != Vector2i.ZERO:
		_catalog._page = _catalog_position.x
		_catalog._show_catalog(_catalog_position.y)
	if _catalog_order >= 0:
		_catalog.restore_order(_catalog_order, _catalog_directions)
	return OK


func _select_realm(_kind: StringName, id: int, ordered: Array[int]) -> void:
	_remember_catalog()
	_realms = ordered
	_open_detail(id)


func _remember_catalog() -> void:
	_catalog_position = Vector2i(_catalog._page, _catalog._offset)
	_catalog_order = _catalog._order_column
	_catalog_directions = _catalog._directions


func _switch_to_map() -> void:
	_remember_catalog()
	_from_map = true
	Preferences.set_catalog_map_preferred(&"realm", true)
	_show_map()


func _switch_to_list() -> void:
	_from_map = false
	Preferences.set_catalog_map_preferred(&"realm", false)
	_show_catalog()


func _show_map() -> void:
	_root.hide()
	_catalog._root.hide()
	_map_catalog.open(_state, _realms, _changes(), _art.map_anchors)


func _return_to_catalog() -> void:
	if _from_map:
		_show_map()
	else:
		_show_catalog()


func _open_detail(id: int) -> void:
	_catalog._root.hide()
	_map_catalog.close()
	_realm_offset = clampi(_realms.find(id) - 19, 0, maxi(0, _realms.size() - 20))
	_realm = id
	_district_offset = 0
	_draw_detail()
	_root.show()


func _draw_detail() -> void:
	_begin_detail(_root, _frame, DETAIL_ORIGIN)
	var rows := CourtRows.new(_state, &"realm", [_realm], _changes())
	var fields: Dictionary = rows.fields(_realm)
	_label("bd73bfe8ad78b9ce".hex_decode(), Rect2i(93, 47, 96, 24), 24)
	_plate([1321, 1322, 1323], rows.name_for(_realm), Rect2i(209, 43, 100, 32))
	_plate(CAPTION, "a767a544".hex_decode(), Rect2i(117, 126, 60, 28))
	var card := PatrolPersonView.new()
	_body.add_child(card)
	card.position = Vector2(201, 120)
	card.setup(_font)
	card.set_person(_state, _state.persons.get(_state.forces[_realm].ruler))
	var captions := ["b0eab8b9", "a978c0ef", "ab48b1e6", "a74caa6b", "ad78ae76", "ad78b9cebcc6", MONEY, FOOD]
	var keys := [6, 14, 12, 72, 10, 136, 15, 17]
	for i in keys.size():
		var at := Vector2i(437 if i < 4 else 577, 132 + (i % 4) * 32)
		_plate(CAPTION, String(captions[i]).hex_decode(), Rect2i(at, Vector2i(56, 28)))
		_plate(VALUE, rows.display_text(fields[keys[i]], {}), Rect2i(at + Vector2i(64, 0), Vector2i(68, 28)), i in [2, 5, 6, 7])
	var districts := Rules.districts(_state, _realm)
	var changed := false
	for id in districts:
		changed = changed or _balances[id] != _original[id]
	_district_controls.clear()
	for i in 8:
		var at := Vector2i(93 + (i % 2) * 337, 265 + (i / 2) * 96)
		var id := districts[i + _district_offset] if i + _district_offset < districts.size() else -1
		_add_district_card(at, id, rows)
	if districts.size() > 8:
		_icon(1315, Vector2i(738, 270), _scroll_districts.bind(-8), _district_offset == 0)
		_icon(1314, Vector2i(738, 614), _scroll_districts.bind(8), _district_offset + 8 >= districts.size())
	_button(CLOSE, "c3f6b3ac".hex_decode(), Vector2i(636, 655), 120, 24, _return_to_catalog, 8354)
	_button(RESET, "a8faaef8".hex_decode(), Vector2i(780, 655), 120, 24, _reset_realm, 8517 if changed else 8518, not changed)
	_icon(1284, Vector2i(927, 60), _return_to_catalog)
	_icon(1293, Vector2i(893, 40), _show_help)
	for i in mini(20, _realms.size() - _realm_offset):
		var id := _realms[i + _realm_offset]
		_button([290, 291, 292], _state.force_name_bytes(id), Vector2i(784, 136 + i * 24), 80, 16, _open_detail.bind(id))
	if _realms.size() > 20:
		_icon(1315, Vector2i(881, 130), _scroll_realms.bind(-1), _realm_offset == 0)
		_icon(1314, Vector2i(881, 614), _scroll_realms.bind(1), _realm_offset + 20 >= _realms.size())
	_add_hint(8514)


func _add_district_card(at: Vector2i, id: int, rows: RefCounted) -> void:
	var district: GameState.Force = _state.forces.get(id)
	var name := PackedByteArray()
	if district != null:
		name = rows.name_for(id) if id == _realm else _state.force_name_bytes(id)
	_plate(CAPTION, name, Rect2i(at + Vector2i(24, 16), Vector2i(96, 28)))
	var balance: Vector2i = _balances.get(id, Vector2i.ZERO)
	var controls: Array[TextureButton] = []
	for i in 2:
		var label := (MONEY if i == 0 else FOOD).hex_decode()
		var field := at + Vector2i(148, 12 + i * 36)
		controls.append(_button(FIELD, label, field, 56, 16, _request_number.bind(id, i == 1, label), 8515 + i, district == null))
		var amount := str(balance[i]).to_ascii_buffer() if district != null else PackedByteArray()
		_plate(VALUE, amount, Rect2i(field + Vector2i(64, 0), Vector2i(84, 28)), true)
	if district != null:
		_district_controls[id] = controls


func _request_number(id: int, grain: bool, caption: PackedByteArray) -> void:
	_numeric_district = id
	_numeric_grain = grain
	var balance: Vector2i = _balances[id]
	_number.open(0, Rules.LIMIT, balance[int(grain)], caption)


func _on_number_closed(accepted: bool, amount: int) -> void:
	if accepted:
		var balance: Vector2i = _balances[_numeric_district]
		balance[int(_numeric_grain)] = amount
		_balances[_numeric_district] = balance
		_draw_detail()
	_numeric_district = -1


func _reset_realm() -> void:
	for id: int in Rules.districts(_state, _realm):
		_balances[id] = _original[id]
	_draw_detail()


func _changes() -> Dictionary:
	var result := {}
	for id: int in _balances:
		if _balances[id] != _original[id]:
			result[id] = _balances[id]
	return result


func _commit() -> void:
	var error := Rules.apply_corps(_state, _changes())
	if error != OK:
		push_error("Cannot commit military district resources: %s" % error_string(error))
		return
	_close()
	committed.emit()


func _request_close() -> void:
	if _changes().is_empty():
		_close()
		return
	var question: PackedByteArray = _text.literal_message(7509)["display_bytes"]
	if not _confirmation.open_question(question):
		_catalog._editor_awaiting_close = false
		_map_catalog._paused = false


func _on_discard_answered(accepted: bool) -> void:
	if accepted:
		_close()
	else:
		_catalog._editor_awaiting_close = false
		_map_catalog._paused = false
		if _catalog.active:
			_catalog._footer.grab_focus()


func _close() -> void:
	_root.hide()
	_catalog._root.hide()
	_map_catalog.close()
	_catalog._editor_awaiting_close = false
	_original.clear()
	_balances.clear()
	_state = null


func _scroll_realms(step: int) -> void:
	_realm_offset = clampi(_realm_offset + step, 0, maxi(0, _realms.size() - 20))
	_draw_detail()


func _scroll_districts(step: int) -> void:
	var count := Rules.districts(_state, _realm).size()
	_district_offset = clampi(_district_offset + step, 0, maxi(0, count - 1))
	_draw_detail()


func _detail_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and not _number.is_open():
		if event.button_index == MOUSE_BUTTON_RIGHT and not event.pressed:
			_return_to_catalog()
		elif event.pressed and event.position.x - _detail_page.position.x >= 772 and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN] and _realms.size() > 20:
			_scroll_realms(-1 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1)


func _unhandled_key_input(event: InputEvent) -> void:
	if _root.visible and not _number.is_open() and event is InputEventKey and event.keycode == KEY_ESCAPE and not event.pressed:
		_return_to_catalog()
		get_viewport().set_input_as_handled()


func _load_art() -> Error:
	var error := _art.load_editor_art()
	if error != OK:
		return error
	error = _text.load_bundle()
	if error != OK:
		return error
	var panels: Array[Rect2i] = [Rect2i(93, 108, 656, 148)]
	for i in 8:
		panels.append(Rect2i(93 + i % 2 * 337, 265 + i / 2 * 96, 320, 88))
	_frame = ImageTexture.create_from_image(_art.editor_frame(Vector2i(1016, 743), 228, panels, 528))
	return OK


func _show_help() -> void:
	_set_hint(8514)
