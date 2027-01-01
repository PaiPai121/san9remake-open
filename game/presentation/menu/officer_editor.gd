extends "res://presentation/menu/world_editor_panel.gd"
## The title and PK campaign editors share the original officer detail and draft.

signal closed

const AbilityChart := preload("res://presentation/menu/ability_chart.gd")
const Portraits = preload("res://presentation/campaign_portraits.gd")
const Rules = preload("res://core/commands/world_edit.gd")
const Catalog = preload("res://presentation/menu/information_catalog.gd")
const NumberDialog = preload("res://presentation/menu/number_dialog.gd")
const Confirmation = preload("res://presentation/menu/sortie_confirmation.gd")
const Definitions = preload("res://core/data/army_definitions.gd")
const HistoricalEdits = preload("res://core/save/historical_officer_edits.gd")
const BattleOfficers = preload("res://core/rules/battle_officers.gd")
const ExitOptions = preload("res://presentation/menu/exit_options.gd")
const ORIGIN := Vector2i(4, 5)
const VISIBLE_OFFICERS := 20
const LABELS := ["b2ceb276", "aa5aa44f", "b4bca44f", "ac46aa76", "b1a1b871", "b3a5a4df", "acdba9ca", "b9d8a952", "a9beb8db"]
const DISPOSITIONS := ["b2f5bcb2", "ade8c178", "a74ec052", "b756adab"]
const SKINS := [1336, 1342, 1357, 1330, 1354, 1348, 1327, 1339, 1351]
const CHOICE := [1345, 1346, 1347]
const TACTIC_GROUPS := ["a842a74c", "c34da74c", "a47dc34d", "a9b8a74c", "a4f4ad78", "a7f0abb0", "b4bcb2a4", "bfd1b2a4", "b5a6b2a4"]
const LEARNING_LIMITS := "b2dfb16fadada8ee"
const FRIENDSHIP := "bfcbb14babd7"
const RESET_FRIENDSHIP := "abecb45fadecadc8" + FRIENDSHIP

var active: bool:
	get: return _state != null

var _state: GameState
var _historical_path := ""
var _root := Control.new()
var _catalog := Catalog.new()
var _number: CanvasLayer
var _confirmation := Confirmation.new()
var _learning_choices := ExitOptions.new()
var _frame: ImageTexture
var _definitions: RefCounted
var _officers: Array[int] = []
var _baseline: Dictionary
var _restored: Dictionary
var _draft: Dictionary
var _current := -1
var _name_offset := 0
var _catalog_position := Vector2i.ZERO
var _catalog_order := -1
var _catalog_directions: Catalog.Order.Directions
var _pending_field := ""
var _pending_group := -1
var _fields: Dictionary
var _traits: Array[TextureButton] = []
var _mastery: Array[TextureButton] = []
var _tactics: Array[TextureButton] = []
var _companion_mode := false
var _tier_draft: Dictionary = {}
var _friendship_draft: Dictionary = {}
var _friend_pick := 0
var _pending_friendship := ""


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
	_catalog.officer_selected.connect(_on_list_selected)
	_catalog.editing_confirmed.connect(_commit)
	_catalog.editor_close_requested.connect(_request_close)
	add_child(_confirmation)
	_confirmation.setup(font)
	_confirmation.answered.connect(_on_discard_answered)
	add_child(_learning_choices)
	_learning_choices.setup(font)
	_learning_choices.selected.connect(_change_learning_limit)


func open(state: GameState, historical_path := "", saved_edits: Dictionary = {}, companion := false) -> Error:
	if active or (historical_path.is_empty() and not Rules.available(state)):
		return ERR_UNAVAILABLE
	_officers = Rules.officer_candidates(state) if historical_path.is_empty() else HistoricalEdits.candidates(state)
	if companion:
		_officers = _officers.filter(func(id: int) -> bool: return id < 800)
	if _officers.is_empty():
		return ERR_DOES_NOT_EXIST
	if _frame == null:
		var error := _load_art()
		if error != OK:
			return error
		_number = NumberDialog.new()
		add_child(_number)
		_number.setup(_font)
		_number.layer = layer + 1
		_number.closed.connect(_on_number_closed)
	_state = state
	_historical_path = historical_path
	_companion_mode = companion
	if _companion_mode:
		_tier_draft = state.companion_officer_tiers.duplicate(true)
		_friendship_draft = state.companion_friendships.duplicate()
	_definitions = Definitions.new(state.scenario_id)
	if not _historical_path.is_empty():
		for id in _officers:
			_restored[id] = Rules.officer_values(state, state.persons[id], false)
		HistoricalEdits.apply(state, saved_edits)
	for id in _officers:
		_baseline[id] = Rules.officer_values(state, state.persons[id], _historical_path.is_empty())
	_draft = _baseline.duplicate(true)
	_catalog_position = Vector2i.ZERO
	_catalog_order = -1
	var error := _show_catalog()
	if error != OK:
		_close()
	return error


func _load_art() -> Error:
	var error := _art.load_editor_art()
	if error != OK:
		return error
	error = _text.load_bundle()
	if error != OK:
		return error
	var panels: Array[Rect2i] = [Rect2i(414, 108, 336, 180), Rect2i(414, 293, 336, 52), Rect2i(93, 349, 656, 308)]
	_frame = ImageTexture.create_from_image(_art.editor_frame(Vector2i(1016, 759), 324, panels, 528))
	return OK


func _show_catalog() -> Error:
	_root.hide()
	var error: Error = _catalog.open_officer_editor(_state, _officers, _changes(), _catalog_position)
	if error != OK:
		return error
	if _catalog_order >= 0:
		_catalog.restore_order(_catalog_order, _catalog_directions)
	return OK


func _on_list_selected(id: int, ordered: Array[int]) -> void:
	if _friend_pick > 0:
		_choose_friend(id)
		return
	_catalog_position = Vector2i(_catalog._page, _catalog._offset)
	_catalog_order = _catalog._order_column
	_catalog_directions = _catalog._directions
	_officers = ordered
	_open_detail(id)


func _open_detail(id: int) -> void:
	_catalog._root.hide()
	_current = id
	_name_offset = clampi(_officers.find(id) - VISIBLE_OFFICERS + 1, 0, maxi(0, _officers.size() - VISIBLE_OFFICERS))
	_draw_detail()
	_root.show()


func _draw_detail() -> void:
	_begin_detail(_root, _frame, ORIGIN)
	var person: GameState.Person = _state.persons[_current]
	var draft: Dictionary = _draft[_current]
	_label("bd73bfe8aa5ab14e".hex_decode(), Rect2i(93, 47, 96, 24), 24)
	_add_texture(ImageTexture.create_from_image(_art.graphic(1365)), Vector2i(97, 113))
	_label(person.surname_code + person.given_name_code, Rect2i(109, 119, 280, 24), 24)
	var portrait := Portraits.large(_art, _state, person.portrait)
	_add_texture(ImageTexture.create_from_image(portrait), Vector2i(107, 159))
	_add_texture(_radar(draft), Vector2i(259, 178))
	_fields.clear()
	var names := Rules.ABILITIES + Rules.PERSONAL_FIELDS
	if _historical_path.is_empty():
		names.append("loyalty")
	for i in names.size():
		var at := Vector2i(438, 120 + i * 32) if i < 4 else Vector2i(602, 120 + (i - 4) * 32)
		var key: String = names[i]
		var available := draft.has(key)
		var caption := String(LABELS[i]).hex_decode()
		_fields[key] = _button(FIELD, caption, at, 64, 16, _request_number.bind(key, caption), 8454 + i, not available)
		var value := str(mini(draft[key], 100) if key == "loyalty" else draft[key]).to_ascii_buffer() if available else PackedByteArray()
		_plate(VALUE, value, Rect2i(at + Vector2i(66, 0), Vector2i(68, 28)), true)
	_plate(CAPTION, "a9caaee6".hex_decode(), Rect2i(450, 311, 56, 28))
	_traits.clear()
	for i in 4:
		_traits.append(_button(CHOICE, String(DISPOSITIONS[i]).hex_decode(), Vector2i(502 + i * 56, 305), 56, 16,
			_set_disposition.bind(i), -1, false, draft["disposition"] == i))
	_draw_tactics(draft)
	if _companion_mode:
		_fields["learning_limit"] = _button(CLOSE, LEARNING_LIMITS.hex_decode(), Vector2i(473, 671), 120, 24, _show_learning_limits)
	var changed: bool = draft != _restored.get(_current, _baseline[_current])
	_button(CLOSE, "c3f6b3ac".hex_decode(), Vector2i(636, 671), 120, 24, _show_catalog, 8354)
	_button(RESET, "a8faaef8".hex_decode(), Vector2i(780, 671), 120, 24, _reset_current, 8481 if changed else 8482, not changed)
	_icon(1284, Vector2i(927, 60), _show_catalog)
	_icon(1293, Vector2i(893, 40), _set_hint.bind(8453))
	for row in mini(VISIBLE_OFFICERS, _officers.size() - _name_offset):
		var other: GameState.Person = _state.persons[_officers[row + _name_offset]]
		_button([290, 291, 292], other.surname_code + other.given_name_code, Vector2i(784, 136 + row * 24), 80, 16, _open_detail.bind(other.id))
	if _officers.size() > VISIBLE_OFFICERS:
		_icon(1315, Vector2i(881, 130), _scroll.bind(-1), _name_offset == 0)
		_icon(1314, Vector2i(881, 614), _scroll.bind(1), _name_offset + VISIBLE_OFFICERS >= _officers.size())
	_add_hint(8453)


func _draw_tactics(draft: Dictionary) -> void:
	var tactic := 0
	_tactics.clear()
	_mastery.clear()
	_plate(CAPTION, "a74caa6b".hex_decode(), Rect2i(129, 367, 56, 28))
	for group in 9:
		var y := 361 + group * 32
		_plate(CAPTION, String(TACTIC_GROUPS[group]).hex_decode(), Rect2i(213, y + 6, 56, 28))
		var learned := "bcf4bd6d".hex_decode()
		_fields["proficiency_%d" % group] = _button(FIELD, learned, Vector2i(269, y), 64, 16, _proficiency_number.bind(group, learned), 8463 + group)
		_plate(VALUE, str(draft["proficiency"][group]).to_ascii_buffer(), Rect2i(349, y, 68, 28), true)
		var mastered: bool = (int(draft["proficiency_talents"]) & (8 << group)) != 0
		_mastery.append(_button(CHOICE, "baebb371".hex_decode(), Vector2i(437, y), 56, 16, _toggle_mastery.bind(group), 8472 + group, false, mastered))
		for column in (3 if group < 5 else 4):
			var name := String(_definitions.tactic_names[tactic]).hex_decode()
			var first := int(SKINS[group])
			_tactics.append(_button([first, first + 1, first + 2], name, Vector2i(501 + column * 56, y), 56, 16,
				_toggle_tactic.bind(tactic), -1, false, draft["skill_levels"][tactic] == 2))
			tactic += 1


func _radar(draft: Dictionary) -> ImageTexture:
	var source := _art.graphic(1366)
	var center := source.get_size() / 2
	var image := AbilityChart.clip(source, center, center.x - 1, draft["leadership"],
		draft["politics"], draft["intelligence"], draft["strength"])
	return ImageTexture.create_from_image(image)


func _request_number(field: String, label: PackedByteArray) -> void:
	_pending_field = field
	var limits: Vector2i = Rules.OFFICER_LIMITS[field]
	var initial: int = _draft[_current][field]
	_number.open(limits.x, limits.y, mini(initial, 100) if field == "loyalty" else initial, label)


func _proficiency_number(group: int, label: PackedByteArray) -> void:
	_pending_group = group
	_number.open(0, 1000, _draft[_current]["proficiency"][group], label)


func _on_number_closed(accepted: bool, amount: int) -> void:
	if not _pending_friendship.is_empty():
		if accepted:
			_friendship_draft[_pending_friendship] = amount
		_pending_friendship = ""
		_show_learning_limits()
		return
	if accepted:
		if _pending_group >= 0:
			_draft[_current]["proficiency"][_pending_group] = amount
		else:
			_draft[_current][_pending_field] = amount
		_draw_detail()
	_pending_group = -1
	_pending_field = ""


func _show_learning_limits() -> void:
	var tiers: Array[int] = _tier_draft.get(str(_current), GameState.DEFAULT_OFFICER_TACTIC_TIERS)
	var rows: Array[PackedByteArray] = []
	for group in TACTIC_GROUPS.size():
		var level := "baebb669" if tiers[group] == 3 else str(tiers[group] + 1).to_ascii_buffer().hex_encode()
		rows.append((TACTIC_GROUPS[group] + "a15d" + level + "a15e00").hex_decode())
	for label: String in ["abecb45fadecadc8", FRIENDSHIP, RESET_FRIENDSHIP, "aaf0a65e"]:
		rows.append((label + "00").hex_decode())
	var error := _learning_choices.open_choices(rows, (LEARNING_LIMITS + "00").hex_decode(), rows.size() - 1)
	if error != OK:
		push_error("Cannot open the tactic learning limits: %s" % error_string(error))


func _change_learning_limit(index: int) -> void:
	var id := str(_current)
	if index < TACTIC_GROUPS.size():
		if not _tier_draft.has(id):
			_tier_draft[id] = GameState.DEFAULT_OFFICER_TACTIC_TIERS.duplicate()
		_tier_draft[id][index] = (int(_tier_draft[id][index]) + 1) % 4
	elif index == TACTIC_GROUPS.size():
		_tier_draft.erase(id)
	elif index >= TACTIC_GROUPS.size() + 3:
		return
	else:
		_friend_pick = index - TACTIC_GROUPS.size()
		var candidates := _officers.filter(func(other: int) -> bool: return other != _current)
		if _catalog.open_officer_editor(_state, candidates, _changes()) == OK:
			_root.hide()
			return
		_friend_pick = 0
	_show_learning_limits()


func _choose_friend(id: int) -> void:
	var mode := _friend_pick
	var key := GameState.friendship_key(_current, id)
	_close_friend_picker()
	if mode == 2:
		_friendship_draft.erase(key)
		_show_learning_limits()
		return
	if not _friendship_draft.has(key) and _friendship_draft.size() >= GameState.COMPANION_FRIENDSHIP_COUNT:
		_show_learning_limits()
		return
	var lead: GameState.Person = _state.persons[_current]
	var friend: GameState.Person = _state.persons[id]
	var original := BattleOfficers.support_bonus(lead, friend, GameState.StoryMode.HISTORICAL) - (10 if friend.character_key == 9 else 0)
	_pending_friendship = key
	_number.open(0, 60, _friendship_draft.get(key, original), FRIENDSHIP.hex_decode())


func _close_friend_picker() -> void:
	_friend_pick = 0
	_catalog._root.hide()
	_catalog._editor_awaiting_close = false
	_root.show()


func _set_disposition(disposition: int) -> void:
	_draft[_current]["disposition"] = disposition
	_draw_detail()


func _toggle_mastery(group: int) -> void:
	_draft[_current]["proficiency_talents"] ^= 8 << group
	_draw_detail()


func _toggle_tactic(tactic: int) -> void:
	var abilities: Array = _draft[_current]["skill_levels"]
	abilities[tactic] = 0 if abilities[tactic] == 2 else 2
	_draw_detail()


func _reset_current() -> void:
	_draft[_current] = _restored.get(_current, _baseline[_current]).duplicate(true)
	_draw_detail()


func _changes() -> Dictionary:
	var changes := {}
	for id: int in _draft:
		if _draft[id] != _baseline[id]:
			changes[id] = _draft[id]
	return changes


func _commit() -> void:
	if _friend_pick > 0:
		_close_friend_picker()
		_show_learning_limits()
		return
	var error := Rules.apply_officers(_state, _changes()) if _historical_path.is_empty() else HistoricalEdits.save_profile(_historical_path, _state, _draft)
	if error != OK:
		push_error("Cannot save officer edits: %s" % error_string(error))
		return
	if _companion_mode:
		_state.companion_officer_tiers = _tier_draft.duplicate(true)
		_state.companion_friendships = _friendship_draft.duplicate()
	_close()


func _request_close() -> void:
	if _friend_pick > 0:
		_close_friend_picker()
		_show_learning_limits()
		return
	var companion_changed := _companion_mode and (_tier_draft != _state.companion_officer_tiers or _friendship_draft != _state.companion_friendships)
	if _changes().is_empty() and not companion_changed:
		_close()
		return
	var question: PackedByteArray = _text.literal_message(7509)["display_bytes"]
	if not _confirmation.open_question(question):
		_catalog._editor_awaiting_close = false


func _on_discard_answered(accepted: bool) -> void:
	if accepted:
		_close()
	else:
		_catalog._editor_awaiting_close = false
		_catalog._footer.grab_focus()


func _close() -> void:
	_root.hide()
	_catalog._root.hide()
	_catalog._editor_awaiting_close = false
	_baseline.clear()
	_restored.clear()
	_draft.clear()
	_tier_draft.clear()
	_friendship_draft.clear()
	_friend_pick = 0
	_state = null
	_historical_path = ""
	closed.emit()


func _scroll(step: int) -> void:
	_name_offset = clampi(_name_offset + step, 0, maxi(0, _officers.size() - VISIBLE_OFFICERS))
	_draw_detail()


func _detail_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and not _number.is_open():
		if event.button_index == MOUSE_BUTTON_RIGHT and not event.pressed:
			_show_catalog()
		elif event.pressed and event.position.x - _detail_page.position.x >= 772 and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			if _officers.size() > VISIBLE_OFFICERS:
				_scroll(-1 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1)


func _unhandled_key_input(event: InputEvent) -> void:
	if _root.visible and not _number.is_open() and not _learning_choices.active and event is InputEventKey and event.keycode == KEY_ESCAPE and not event.pressed:
		_show_catalog()
		get_viewport().set_input_as_handled()
