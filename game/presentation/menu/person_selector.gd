class_name PersonSelector
extends CanvasLayer
## Original-art person selector used by the patrol command.

signal closed(accepted: bool)

const MessagePool = preload("res://core/data/message_pool.gd")
const CampaignButton := preload("res://presentation/hud/campaign_button.gd")
const WindowPlayback = preload("res://presentation/desktop_window.gd")
const Portraits = preload("res://presentation/campaign_portraits.gd")
const Order := preload("res://presentation/menu/selector_order.gd")
const Frame = preload("res://presentation/menu/person_selector_frame.gd")
const Rows = preload("res://presentation/menu/person_selector_rows.gd")
const Scrollbar = preload("res://presentation/menu/sortie_target_scroll.gd")
const Glossary = preload("res://presentation/menu/glossary_window.gd")
const Enlistment = preload("res://core/commands/officer_enlistment.gd")
const DIR := "res://imported/patrol/"
const COMMAND_VARIANTS := ["commerce", "agriculture", "repair", "training", "recruitment", "buy_grain", "sell_grain", "construction", "transfer", "summon", "succession", "reward", "treasure_award", "enlistment_target", "enlistment_envoy", "discord_target", "discord_envoy", "advisor", "ranks", "sabotage", "raid", "instigation", "diplomatic_gift", "diplomatic_relief", "surrender", "relief_captive", "support_false_report", "support_disruption", "support_encourage", "support_reinforce", "prisoner_captive", "prisoner_envoy", "prisoner_execution", "officer_dismissal", "companion_exploration", "companion_enlistment"]

class RosterChoice extends RefCounted:
	var state: GameState
	var city_id: int
	var selector_candidates: Array[int] = []
	var selector_selected: Array[int] = []
	var selector_open := true
	var selector_variant: String
	var columns := PackedByteArray()
	var single_selection := true
	var allow_empty := false
	var capacity := 0

	func can_add() -> bool:
		return single_selection or capacity == 0 or selector_selected.size() < capacity

	func toggle(id: int) -> void:
		if selector_selected.has(id):
			selector_selected.erase(id)
		elif can_add():
			if single_selection:
				selector_selected.clear()
			selector_selected.append(id)

	func select_all() -> void:
		if capacity == 0:
			selector_selected.assign(selector_candidates)
			return
		for id in selector_candidates:
			if not can_add():
				break
			if id not in selector_selected:
				selector_selected.append(id)

	func clear() -> void:
		selector_selected.clear()

	func move_selected_first() -> void:
		var chosen := selector_candidates.filter(selector_selected.has)
		var rest := selector_candidates.filter(func(id: int) -> bool: return not selector_selected.has(id))
		selector_candidates.assign(chosen + rest)

var selection: RefCounted
var _font: OriginalFont
var _formatter: RefCounted
var _data: Dictionary
var _root := MapView.WindowPlayback.modal_surface()
var _content: Control
var _frame := Frame.new()
var _page := 0
var _bounds := Rect2i()
var _visible := 0
var _offset := 0
var _scrollbar: Control
var _minimum_width := 510
var _bar_width := 0
var _focus := -1
var _pressed_row := -1
var _sweep_last := -1
var _sweep_add := false
var _sweep_seen := {}
var _row_backgrounds := {}
var _row_hits: Array[Dictionary] = []
var _page_rows := {}
var _headers: Array[CampaignButton] = []
var _footer: Dictionary[int, CampaignButton] = {}
var _pointer := Vector2(-1, -1)
var _portrait_frame := TextureRect.new()
var _portrait := TextureRect.new()
var _directions := Order.Directions.new()
var _sort_ordinal := -1
var _sort_descending := false
var _help: Glossary


func setup(font: OriginalFont) -> void:
	_font = font
	_data = JSON.parse_string(FileAccess.get_file_as_string(DIR + "selector.json"))
	layer = 40
	add_child(_root)
	_frame.set_anchors_preset(Control.PRESET_FULL_RECT)
	_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_frame)
	for part: TextureRect in [_portrait_frame, _portrait]:
		part.mouse_filter = Control.MOUSE_FILTER_IGNORE
		part.z_index = 1
		part.hide()
		_root.add_child(part)
	_portrait_frame.texture = _texture("selector_portrait_frame.png")
	_root.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.pressed:
			if event.button_index == MOUSE_BUTTON_RIGHT:
				_finish(false)
				_root.accept_event()
			elif _scrollbar != null and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
				_scrollbar._set_value(_offset + (-1 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1))
				_root.accept_event())
	_root.hide()


func _notification(what: int) -> void:
	if what in [NOTIFICATION_WM_WINDOW_FOCUS_OUT, NOTIFICATION_WM_MOUSE_EXIT, NOTIFICATION_PAUSED]:
		if _root.visible:
			_pointer = Vector2(-1, -1)
			_end_sweep()
			_clear_row_feedback()


func open_successor_choice(state: GameState, candidates: Array[int]) -> bool:
	return open_single_choice(state, candidates, -1, "succession")


func open_single_choice(state: GameState, candidates: Array[int], selected: int, variant: String, city_id := -1,
		columns := PackedByteArray()) -> bool:
	var initial: Array[int] = []
	if selected >= 0:
		initial.append(selected)
	return open_roster_choice(state, candidates, initial, variant, false, city_id, columns)


func open_roster_choice(state: GameState, candidates: Array[int], selected: Array[int], variant: String, multi: bool,
		city_id := -1, columns := PackedByteArray(), allow_empty := false, capacity := 0) -> bool:
	var choice := RosterChoice.new()
	choice.state = state
	choice.city_id = city_id
	choice.selector_variant = variant
	choice.single_selection = not multi
	choice.allow_empty = allow_empty
	choice.capacity = capacity
	choice.columns = columns
	choice.selector_candidates.assign(candidates)
	choice.selector_selected.assign(selected)
	return open(choice)


func open(source: RefCounted) -> bool:
	if not source.selector_open or source.selector_candidates.is_empty():
		return false
	if source.selector_variant in ["enlistment_target", "discord_target", "summon"] and MessagePool.ensure_loaded() != OK:
		return false
	selection = source
	_end_sweep()
	_data = JSON.parse_string(FileAccess.get_file_as_string(DIR + "selector.json"))
	if selection.selector_variant in COMMAND_VARIANTS:
		_apply_command_columns(selection.selector_variant)
	elif selection is RosterChoice and not selection.columns.is_empty():
		_reorder_columns(selection.columns, selection.selector_variant)
	var arrival_days := Callable()
	if selection.selector_variant in ["enlistment_target", "discord_target"]:
		arrival_days = func(person: GameState.Person) -> int: return Enlistment.arrival_days(source.state, source.city_id, person)
	elif selection.selector_variant == "summon":
		arrival_days = source.arrival_days
	_formatter = Rows.new(source.state, _data["page_columns"], arrival_days)
	_page = 0
	_clear_row_feedback()
	_pointer = Vector2(-1, -1)
	_offset = 0
	_directions = Order.Directions.new()
	_sort_ordinal = -1
	_visible = maxi(9, mini(selection.selector_candidates.size(), 15))
	for person_id: int in selection.selector_candidates:
		if not _formatter.prepare_list_entry(selection.state.persons[person_id]):
			return false
	var first: GameState.Person = selection.state.persons[selection.selector_candidates[0]]
	var maximum := 0
	for page in 14:
		var result: Dictionary = _formatter.row(first, page)
		if result["error"] != OK:
			return false
		maximum = maxi(maximum, _font.measure(result["raw"], 16))
	if _scrollbar != null:
		_root.remove_child(_scrollbar)
		_scrollbar.queue_free()
		_scrollbar = null
	var can_scroll: bool = selection.selector_candidates.size() > _visible
	var content_width := maximum + 40 + (16 if can_scroll else 0)
	var width := maxi(content_width, _minimum_width) + 80
	var height := 258 + _visible * 24
	var left := (1024 - width) / 2
	var right_used := left + width - 248
	var left_used := left + 312
	if right_used - left_used < 32:
		width += 32 + maxi(0, left_used - right_used)
		left = (1024 - width) / 2
	_bounds = Rect2i(left, (768 - height) / 2, width, height)
	_bar_width = 348
	if can_scroll or OS.has_feature("web"):
		_scrollbar = Scrollbar.new()
		_root.add_child(_scrollbar)
		_scrollbar.setup(maxi(0, selection.selector_candidates.size() - _visible), 0, _visible * 24, _visible)
		_scrollbar.changed.connect(_set_offset)
	_root.show()
	_refresh()
	return true


func _refresh() -> void:
	_clear_row_feedback()
	_page_rows.clear()
	if _content != null:
		_content.hide()
		_content.queue_free()
	_content = Control.new()
	_content.set_anchors_preset(Control.PRESET_FULL_RECT)
	_content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_content)
	var row_width: int = _page_row(selection.selector_candidates[0]).width
	if _scrollbar != null:
		_scrollbar.position = Vector2(_bounds.position + Vector2i(80 + row_width, 172))
		_scrollbar.swipe_width = row_width + 40
	_frame.configure(_bounds, row_width + 40 + (16 if selection.selector_candidates.size() > _visible else 0), _minimum_width, _visible, _bar_width)
	_add_image("selector_title.png", _bounds.position + Vector2i(-40, -16))
	_build_tabs()
	_build_headers()
	_build_rows()
	_build_footer()
	_update_rows()
	_build_icons()
	if selection.selector_variant in ["construction", "summon", "succession", "reward", "enlistment_target", "enlistment_envoy", "discord_target", "discord_envoy", "advisor", "ranks", "prisoner_captive", "prisoner_envoy", "prisoner_execution", "officer_dismissal", "support_false_report", "support_disruption", "companion_exploration", "companion_enlistment"]:
		var hint := TextureRect.new()
		hint.texture = _frame.artwork("res://imported/development/%s_help.png" % selection.selector_variant)
		hint.position = Vector2(0, 736)
		hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_content.add_child(hint)
	else:
		var help := 8038 if selection.selector_variant == "tactic_study" else 8037
		_add_image("help_%d.png" % help, Vector2i(0, 736))
	_focus_at(_pointer)


func _set_offset(value: int) -> void:
	_end_sweep()
	_cancel_row_press()
	if value != _offset:
		_offset = value
		_update_rows()
	_focus_at(_pointer)


func _cancel_row_press() -> void:
	_clear_row_feedback()
	for hit in _row_hits:
		hit.check.cancel_pointer_press()


func _build_tabs() -> void:
	for index in _data["tabs"].size():
		var tab: Dictionary = _data["tabs"][index]
		var pos := _bounds.position + Vector2i(int(tab["position"][0]), int(tab["position"][1]))
		var button := CampaignButton.new()
		button.mouse_filter = Control.MOUSE_FILTER_PASS
		var prefix := "selector_tab_%d_" % index
		var development_tab: bool = index == 0 and selection.selector_variant in COMMAND_VARIANTS
		button.texture_normal = _tab_texture(prefix, "selected" if index == _page else "0", development_tab)
		button.texture_hover = _tab_texture(prefix, "selected" if index == _page else "1", development_tab)
		button.texture_pressed = _tab_texture(prefix, "selected" if index == _page else "2", development_tab)
		button.position = Vector2(pos)
		button.activated.connect(func(_point: Vector2) -> void:
			_page = index
			_directions.change_page()
			_sort_ordinal = -1
			_refresh())
		_content.add_child(button)


func _apply_command_columns(kind: String) -> void:
	var source: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/original/art/development-dialog-rules.json"))
	var source_columns: Dictionary
	match kind:
		"transfer": source_columns = source["transfer"]["officer_list"]["columns"]
		"companion_exploration", "companion_enlistment": source_columns = source["windows"]["commerce"]["selector_columns"]
		"succession": source_columns = source["succession"]["selector_columns"]
		"construction", "reward", "treasure_award", "advisor", "ranks", "summon", "sabotage", "raid", "instigation", "diplomatic_gift", "diplomatic_relief", "surrender", "relief_captive", "prisoner_captive", "prisoner_envoy", "prisoner_execution", "officer_dismissal": source_columns = source[kind]["selector_columns"]
		"enlistment_target", "enlistment_envoy": source_columns = source["enlistment"][kind]["selector_columns"]
		"discord_target", "discord_envoy": source_columns = source["discord"][kind]["selector_columns"]
		"support_false_report", "support_disruption", "support_encourage", "support_reinforce": source_columns = source["field_support"][kind.trim_prefix("support_")]["selector_columns"]
		_: source_columns = source["windows"][kind]["selector_columns"]
	var order: PackedByteArray = String(source_columns["raw_hex"]).hex_decode()
	_reorder_columns(order, kind, source)


func _reorder_columns(order: PackedByteArray, kind: String, source: Dictionary = {}) -> void:
	var columns: Array = _data["page_columns"][0]
	var headers: Array = _data["page_headers"][0]
	var reordered_columns := [columns[0]]
	var reordered_headers := [headers[0]]
	var available := {}
	for page in _data["page_columns"].size():
		var page_columns: Array = _data["page_columns"][page]
		for index in range(1, page_columns.size()):
			available[int(page_columns[index]["id"])] = [page_columns[index], _data["page_headers"][page][index]]
	if kind in ["enlistment_target", "discord_target", "summon"]:
		var meta := String(source["enlistment"]["arrival_column"]["raw_hex"]).hex_decode()
		var heading: PackedByteArray = MessagePool.source.literal_message(meta.decode_u32(4))["display_bytes"]
		available[175] = [{"id": 175, "width": meta.decode_u32(8), "header_hex": heading.hex_encode()},
			{"key": heading.hex_encode() + "_88", "selection_column": false}]
	var x := 152
	for id: int in order:
		var entry: Array = available[id]
		reordered_columns.append(entry[0])
		var header: Dictionary = entry[1].duplicate(true)
		header["position"] = [x, 148]
		x += _texture("selector_header_%s_0.png" % header["key"]).get_width()
		reordered_headers.append(header)
	reordered_headers.append(headers[-1])
	_data["page_columns"][0] = reordered_columns
	_data["page_headers"][0] = reordered_headers


func _tab_texture(prefix: String, state_name: String, development: bool) -> Texture2D:
	if not development:
		return _texture(prefix + state_name + ".png")
	return _frame.artwork("res://imported/development/%s_tab_%s.png" % [selection.selector_variant, state_name])


func _build_headers() -> void:
	_headers.clear()
	var headers: Array = _data["page_headers"][_page]
	for ordinal in headers.size():
		var header: Dictionary = headers[ordinal]
		var key: String = header["key"]
		var pos := _bounds.position + Vector2i(int(header["position"][0]), int(header["position"][1]))
		var button := CampaignButton.new()
		button.mouse_filter = Control.MOUSE_FILTER_PASS
		var prefix := "selector_header_%s_" % key
		button.texture_normal = _texture(prefix + "0.png")
		button.texture_hover = _texture(prefix + "1.png")
		button.texture_pressed = _texture(prefix + "2.png")
		button.position = Vector2(pos)
		button.activated.connect(func(_point: Vector2) -> void: _sort_header(ordinal, bool(header["selection_column"])))
		_content.add_child(button)
		_headers.append(button)


func _sort_header(ordinal: int, selection_column: bool) -> void:
	if selection_column:
		selection.move_selected_first()
		_show_order(-1)
		return
	var column := int(_data["page_columns"][_page][ordinal]["id"])
	var keys := {}
	for id: int in selection.selector_candidates:
		var result: Dictionary = _formatter.sort_key(selection.state.persons[id], column)
		if result["error"] != OK:
			return
		keys[id] = int(result["value"])
	_sort_descending = _directions.toggle(ordinal)
	if Rows.name_order(column):
		_sort_descending = not _sort_descending
	Order.apply(selection.selector_candidates, keys, _sort_descending, true)
	_show_order(ordinal)


func _show_order(ordinal: int) -> void:
	_cancel_row_press()
	var headers: Array = _data["page_headers"][_page]
	if _sort_ordinal >= 0:
		_headers[_sort_ordinal].texture_normal = _texture("selector_header_%s_0.png" % headers[_sort_ordinal].key)
	_sort_ordinal = ordinal
	if ordinal >= 0:
		_headers[ordinal].texture_normal = _texture("selector_header_%s_sort%d.png" % [headers[ordinal].key, 2 if _sort_descending else 1])
	_update_rows()
	_focus_at(_pointer)


func _build_rows() -> void:
	_row_hits.clear()
	for index in mini(_visible, selection.selector_candidates.size()):
		var row := Control.new()
		row.position = Vector2(_bounds.position + Vector2i(80, 172 + index * 24))
		row.mouse_filter = Control.MOUSE_FILTER_PASS
		var background := TextureRect.new()
		background.position.y = 4
		background.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(background)
		var text := TextureRect.new()
		text.stretch_mode = TextureRect.STRETCH_KEEP
		text.position = Vector2(3, 3)
		text.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(text)
		row.gui_input.connect(_row_input.bind(index))
		_content.add_child(row)
		var check := CampaignButton.new()
		check.mouse_filter = Control.MOUSE_FILTER_PASS
		check.position = Vector2(_bounds.position + Vector2i(52, 176 + index * 24))
		check.texture_hover = _texture("selector_check_1.png")
		check.texture_pressed = check.texture_hover
		check.activated.connect(_toggle_row.bind(index).unbind(1))
		_content.add_child(check)
		_row_hits.append({"row": row, "background": background, "text": text, "check": check})


func _page_row(id: int) -> Dictionary:
	# The modal roster is fixed until the page changes or a new selection opens.
	if not _page_rows.has(id):
		var raw: PackedByteArray = _formatter.row(selection.state.persons[id], _page)["raw"]
		_page_rows[id] = {"raw": raw, "width": _font.measure(raw, 16)}
	return _page_rows[id]


func _update_rows() -> void:
	_row_backgrounds.clear()
	for index in _row_hits.size():
		var hit := _row_hits[index]
		var id: int = selection.selector_candidates[index + _offset]
		hit.id = id
		var data := _page_row(id)
		hit.raw = data.raw
		var width: int = data.width
		var row: Control = hit.row
		row.size = Vector2(width, 24)
		hit.background.size = Vector2(width, 16)
		if width > 92:
			_row_backgrounds[id] = hit.background
		hit.body = row.get_rect()
		hit.checkbox = Rect2(hit.check.position, hit.check.texture_hover.get_size())
	_update_selection(true)


func _update_selection(rows_changed := false) -> void:
	var can_add: bool = selection.can_add()
	for hit in _row_hits:
		var selected: bool = selection.selector_selected.has(hit.id)
		var disabled := not selected and not can_add
		var check: CampaignButton = hit.check
		if rows_changed or check.disabled != disabled:
			hit.text.texture = _frame.row_label(_font, hit.raw, 15 if disabled else 7)
			check.disabled = disabled
		if rows_changed or hit.selected != selected:
			hit.selected = selected
			check.texture_normal = _texture("selector_check_%d.png" % (2 if selected else 0))
			hit.background.texture = _frame.row_texture(int(hit.body.size.x), 3 if selected else 0)
	var empty: bool = selection.selector_selected.is_empty()
	_footer[7501].disabled = empty and not (selection is RosterChoice and selection.allow_empty)
	if not selection.single_selection:
		_footer[7505].disabled = not can_add or selection.selector_selected.size() >= selection.selector_candidates.size()
		_footer[7506].disabled = empty
	if not rows_changed:
		_focus_at(_pointer)


func _row_input(event: InputEvent, index: int) -> void:
	if not event is InputEventMouseButton or event.button_index != MOUSE_BUTTON_LEFT:
		return
	var hit := _row_hits[index]
	var row: Control = hit.row
	if event.is_canceled():
		_clear_row_feedback()
	elif event.pressed and not hit.check.disabled:
		_pressed_row = hit.id
		_focus_row(hit.id, index)
	elif not event.pressed and _pressed_row == hit.id:
		_pressed_row = -1
		if Rect2(Vector2.ZERO, row.size).has_point(event.position):
			_toggle_row(index)
		else:
			_leave_row(hit.id)
	row.accept_event()


func _toggle_row(index: int) -> void:
	var id: int = _row_hits[index].id
	selection.toggle(id)
	_update_selection()


func _build_footer() -> void:
	var end := _bounds.end
	var cancel := Vector2i(end.x - 160, end.y - 48)
	var decide := cancel - Vector2i(88, 0)
	_footer.clear()
	_add_button(7501, decide, func() -> void: _finish(true))
	_add_button(7502, cancel, func() -> void: _finish(false))
	if not selection.single_selection:
		_add_button(7505, Vector2i(_bounds.position.x + 80, end.y - 64), func() -> void:
			selection.select_all()
			_update_selection())
		_add_button(7506, Vector2i(_bounds.position.x + 200, end.y - 64), func() -> void:
			selection.clear()
			_update_selection())


func _build_icons() -> void:
	var help := CampaignButton.new()
	help.mouse_filter = Control.MOUSE_FILTER_PASS
	_icon(help, 7507, Vector2i(_bounds.end.x - 72, _bounds.position.y + 8))
	help.activated.connect(_open_help.unbind(1))
	var close := CampaignButton.new()
	close.mouse_filter = Control.MOUSE_FILTER_PASS
	_icon(close, 7508, Vector2i(_bounds.end.x - 40, _bounds.position.y + 32))
	close.activated.connect(func(_point: Vector2) -> void: _finish(false))


func _open_help() -> void:
	_end_sweep()
	if _help == null:
		_help = Glossary.new()
		add_child(_help)
		_help.setup(_font, "res://assets/original/art/sortie-help.json")
		_help._root.visibility_changed.connect(func() -> void:
			if _scrollbar != null:
				if _help.active:
					_scrollbar._cancel_gesture()
				_scrollbar.set_process_input(not _help.active))
	_help.layer = layer + 1
	_clear_row_feedback()
	var error := _help.open(45)
	if error != OK:
		push_error("Cannot open list help: %s" % error_string(error))


func _icon(button: TextureButton, id: int, pos: Vector2i) -> void:
	button.position = Vector2(pos)
	button.texture_normal = _texture("selector_icon_%d_0.png" % id)
	button.texture_hover = _texture("selector_icon_%d_1.png" % id)
	button.texture_pressed = _texture("selector_icon_%d_2.png" % id)
	_content.add_child(button)


func _input(event: InputEvent) -> void:
	if not _root.visible or (_help != null and _help.active) or not event is InputEventMouse:
		return
	if not WindowPlayback.focused or not WindowPlayback.pointer_inside:
		return
	# A delayed release after suspension is not a new hover or touch.
	if event is InputEventMouseButton and not event.pressed and _pointer == Vector2(-1, -1):
		return
	_pointer = _root.get_global_transform_with_canvas().affine_inverse() * event.position
	_focus_at(_pointer)
	if event.device != InputEvent.DEVICE_ID_EMULATION and not selection.single_selection:
		_sweep_input(event)


# Physical mouse sweeps are separate from touch scrolling. Press captures
# only officer rows; the first row decides whether every crossed row is
# added or removed. Selection rules still enforce the command's limit.
func _sweep_input(event: InputEventMouse) -> void:
	var index := -1
	for i in _row_hits.size():
		var hit := _row_hits[i]
		if hit.body.has_point(_pointer) or hit.checkbox.has_point(_pointer):
			index = i
			break
	if event is InputEventMouseButton:
		if event.button_index != MOUSE_BUTTON_LEFT:
			_end_sweep()
			return
		if event.pressed and not event.is_canceled():
			_end_sweep()
			if index < 0:
				return
			var id: int = _row_hits[index].id
			_sweep_add = not selection.selector_selected.has(id)
			if _sweep_add and not selection.can_add():
				return
			_sweep_last = index
			_pressed_row = id
			_refresh_row_background(id)
			get_viewport().set_input_as_handled()
		elif _sweep_last >= 0:
			if not event.is_canceled() and index >= 0:
				_sweep_to(index)
			_end_sweep()
			_focus_at(_pointer)
			get_viewport().set_input_as_handled()
	elif event is InputEventMouseMotion and _sweep_last >= 0:
		if not (event.button_mask & MOUSE_BUTTON_MASK_LEFT):
			_end_sweep()
			return
		if index >= 0 and index != _sweep_last:
			_sweep_to(index)
		get_viewport().set_input_as_handled()


func _sweep_to(index: int) -> void:
	var step := 1 if index >= _sweep_last else -1
	var changed := false
	for row in range(_sweep_last, index + step, step):
		var id: int = _row_hits[row].id
		if _sweep_seen.has(id):
			continue
		_sweep_seen[id] = true
		var selected: bool = selection.selector_selected.has(id)
		if selected != _sweep_add and (selected or selection.can_add()):
			selection.toggle(id)
			changed = true
	_sweep_last = index
	if changed:
		_update_selection()


func _end_sweep() -> void:
	_sweep_last = -1
	_sweep_seen.clear()
	_pressed_row = -1


func _focus_at(point: Vector2) -> void:
	for index in _row_hits.size():
		var hit: Dictionary = _row_hits[index]
		if hit["body"].has_point(point) or hit["checkbox"].has_point(point):
			_focus_row(hit["id"], index)
			return
	_leave_row(_focus)


func _focus_row(id: int, index: int) -> void:
	var previous := _focus
	_focus = id
	if previous >= 0 and previous != id:
		_refresh_row_background(previous)
	_refresh_row_background(id)
	var y := mini(_bounds.position.y + 176 + index * 24, 600)
	if previous != id:
		var person: GameState.Person = selection.state.persons[id]
		var alternate := Portraits.small_override(selection.state, person.portrait, true)
		_portrait.texture = alternate if alternate != null else _texture("selector_portrait_%d.png" % person.portrait)
	_portrait_frame.position = Vector2(_bounds.position.x - 48, y)
	_portrait.position = _portrait_frame.position + Vector2(12, 12)
	_portrait_frame.show()
	_portrait.show()


func _leave_row(id: int) -> void:
	if _focus != id:
		return
	_focus = -1
	_refresh_row_background(id)
	_portrait_frame.hide()
	_portrait.hide()


func _clear_row_feedback() -> void:
	_pressed_row = -1
	_leave_row(_focus)


func _refresh_row_background(id: int) -> void:
	var background: TextureRect = _row_backgrounds.get(id)
	if background == null:
		return
	var frame := 2 if _focus == id and _pressed_row == id else 1 if _focus == id else 3 if selection.selector_selected.has(id) else 0
	background.texture = _frame.row_texture(int(background.size.x), frame)


func _add_button(id: int, pos: Vector2i, callback: Callable) -> void:
	var button := CampaignButton.new()
	button.mouse_filter = Control.MOUSE_FILTER_PASS
	button.position = Vector2(pos)
	button.texture_normal = _texture("selector_button_%d_0.png" % id)
	button.texture_hover = _texture("selector_button_%d_1.png" % id)
	button.texture_pressed = _texture("selector_button_%d_2.png" % id)
	button.texture_disabled = _texture("selector_button_%d_4.png" % id)
	_footer[id] = button
	button.activated.connect(callback.unbind(1))
	_content.add_child(button)


func _add_image(filename: String, pos: Vector2i) -> TextureRect:
	var result := TextureRect.new()
	result.position = Vector2(pos)
	result.texture = _texture(filename)
	result.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_content.add_child(result)
	return result


func _finish(accepted: bool) -> void:
	_end_sweep()
	if _scrollbar != null:
		_scrollbar.cancel_repeat()
	_clear_row_feedback()
	_page_rows.clear()
	_root.hide()
	closed.emit(accepted)


func _texture(filename: String) -> Texture2D:
	return _frame.artwork(DIR + filename)


