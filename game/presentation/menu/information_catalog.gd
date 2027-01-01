extends CanvasLayer
## Original information lists opened from 情報.

signal treasure_selected(id: int, ordered_ids: Array[int])
signal army_selected(id: int, ordered_ids: Array[int])
signal officer_selected(id: int, ordered_ids: Array[int])
signal domain_selected(kind: StringName, id: int, ordered_ids: Array[int])
signal country_title_chosen(id: int)
signal editing_confirmed
signal editor_close_requested
signal editor_map_requested
signal closed

const MessagePool = preload("res://core/data/message_pool.gd")
const CampaignButton := preload("res://presentation/hud/campaign_button.gd")
const Art = preload("res://presentation/menu/menu_art.gd")
const ArmyDefinitions = preload("res://core/data/army_definitions.gd")
const Order := preload("res://presentation/menu/selector_order.gd")
const Formatter = preload("res://presentation/menu/person_selector_rows.gd")
const Portraits = preload("res://presentation/campaign_portraits.gd")
const HOVER_ART := "res://imported/patrol/"
const TreasureRows = preload("res://presentation/menu/treasure_selector_rows.gd")
const ArmyRows = preload("res://presentation/menu/army_information_rows.gd")
const Scrollbar = preload("res://presentation/menu/sortie_target_scroll.gd")
const TITLE_SOURCE := "res://assets/original/art/title-catalog.json"
const TREASURE_SOURCE := "res://assets/original/art/treasure-catalog.json"
const ARMY_SOURCE := "res://assets/original/art/army-catalog.json"
const OFFICER_SOURCE := "res://assets/original/art/officer-catalog.json"
const TERRITORY_SOURCE := "res://assets/original/art/territory-catalogs.json"
const TerritoryRows = preload("res://presentation/menu/territory_information_rows.gd")
const COURT_SOURCE := "res://assets/original/art/court-catalogs.json"
const CourtRows = preload("res://presentation/menu/court_information_rows.gd")
const WorldEdit = preload("res://core/commands/world_edit.gd")
const CountryTitles = preload("res://core/rules/country_titles.gd")
const Feedback = preload("res://core/rules/battle_feedback.gd")
const GamePreferences = preload("res://presentation/game_preferences.gd")
const Vision = preload("res://core/rules/companion_vision.gd")
const CLOSE_STRIP := [355, 356, 357]
const COLUMN_STRIP := [332, 333, 334]
const HELP_STRIP := [165, 166, 167]

var active: bool:
	get: return _root.visible

var _body: Control
var _root := Control.new()
var _frame := PersonSelectorFrame.new()
var _canvas: Control
var _rows_control: Control
var _art := Art.new()
var _font: OriginalFont
var _meta: Dictionary
var _rows: Array[Dictionary] = []
var _officer_formatter: PersonSelectorRows
var _labels: Array[Texture2D] = []
var _column_buttons: Array[TextureButton] = []
var _tabs: Array[TextureButton] = []
var _tab_frames: Dictionary = {}
var _captions := {}
var _sort_arrows: Dictionary[bool, Texture2D] = {}
var _row_origin: Vector2i
var _row_width: int
var _visible_rows: int
var _offset: int
var _scrollbar: Control
var _details := &""
var _page := 0
var _hovered := -1
var _hover_portrait_frame: Texture2D
var _hover_portrait: Texture2D
var _hover_portrait_id := -1
var _hover_portrait_state: GameState
var _pressed := -1
var _directions := Order.Directions.new()
var _order_column := -1
var _descending := false
var _footer: TextureButton
var _editor_map_button: TextureButton
var _editor_kind: StringName
var _editor_awaiting_close := false


func setup(font: OriginalFont) -> void:
	layer = 40
	_font = font
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_STOP
	_root.gui_input.connect(_input_list)
	_root.mouse_exited.connect(func() -> void:
		if _hovered >= 0:
			_hovered = -1
			_rows_control.queue_redraw())
	add_child(_root)
	_body = MapView.WindowPlayback.centered_content(_root)
	_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_body.add_child(_frame)
	_root.hide()


func open(state: GameState) -> Error:
	var error := _read_profile(TITLE_SOURCE)
	if error != OK:
		return error
	var limits := ArmyDefinitions.new(state.scenario_id).title_limits
	var requirements: Array = CampaignLoader.region_reference(state.scenario_id)["peerage_requirements"]
	_rows.clear()
	for ordinal in limits.size():
		_append_title(state, ordinal, int(limits[ordinal]), int(requirements[ordinal]))
	_details = &""
	_show_catalog()
	return OK


func choose_country_title(state: GameState, candidates: Array[int], notice: OrdinaryMessage, confirmation: CanvasLayer) -> int:
	var error := _read_profile(TITLE_SOURCE)
	if error != OK:
		return -1
	if not notice.open(Feedback._render_bytes(Feedback._source_text(6138), {}, []), GamePreferences.message_seconds(), ""):
		return -1
	await notice.closed
	_meta = {"title": _message(8267).hex_encode(), "tab": _message(5361).hex_encode(), "minimum_width": 455,
		"close": _meta["close"], "columns": [{"caption_message": 5356, "width": 4}, {"caption_message": 5361, "width": 28}]}
	_rows.clear()
	for id: int in candidates:
		var country := CountryTitles.name_bytes(state, id)
		var description := _message(7741 + id)
		var raw := Formatter._format_column(4, _message(5356).size(), country, true)
		raw.append_array(Formatter._format_column(28, _message(5361).size(), description, false))
		_rows.append({"id": id, "raw": raw, "keys": [id, description.hex_encode()]})
	_details = &"country_title"
	while true:
		_show_catalog()
		var selected: int = await country_title_chosen
		if selected < 0:
			continue
		var question := Feedback._render_bytes(Feedback._source_text(6139),
			{0x1fc7: Feedback._person_name(CountryTitles.name_bytes(state, selected))}, [])
		if not confirmation.open_question(question):
			return -1
		if await confirmation.answered:
			return selected
	return -1


func open_treasures(state: GameState, requested: Array[int] = []) -> Error:
	var error := _read_profile(TREASURE_SOURCE)
	if error != OK:
		return error
	var formatter := TreasureRows.new(state)
	_rows.clear()
	for id: int in (state.treasures.keys() if requested.is_empty() else requested):
		if Vision.active(state) and not Vision.player_owned(state, state.person_force(state.treasures[id].owner)):
			continue
		var row := formatter.row(id, 0)
		var keys: Array[int] = []
		for column: Dictionary in _meta["columns"]:
			keys.append(formatter.sort_key(id, int(column["id"])))
		_rows.append({"id": id, "raw": row["raw"], "keys": keys})
	if _rows.is_empty():
		return OK if Vision.active(state) else ERR_DOES_NOT_EXIST
	_details = &"treasure"
	_show_catalog()
	return OK


func open_armies(state: GameState, ids: Array[int] = []) -> Error:
	var error := _read_profile(ARMY_SOURCE)
	if error != OK:
		return error
	var formatter := ArmyRows.new(state, _meta)
	var pages: Array = _meta["pages"]
	for page: Dictionary in pages:
		for column: Dictionary in page["columns"]:
			column["label"] = _column_caption(column)
	_rows.clear()
	for army: GameState.Army in state.armies.values():
		if army.order_type not in range(38, 53) or (not ids.is_empty() and army.id not in ids):
			continue
		if Vision.active(state) and not Vision.player_owned(state, army.owner):
			continue
		var entries := []
		for page: Dictionary in pages:
			entries.append(formatter.row(army, page["columns"]))
		_rows.append({"id": army.id, "pages": entries})
	if _rows.is_empty():
		return OK
	_rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["pages"][0]["keys"][0] < b["pages"][0]["keys"][0])
	_details = &"army"
	_page = 0
	_show_catalog()
	return OK


func open_realm_editor(state: GameState, ids: Array[int], balances: Dictionary) -> Error:
	_editor_kind = &"realm"
	return open_domain(state, &"realm", ids, balances)


func open_building_editor(state: GameState, kind: StringName, ids: Array[int], draft: Dictionary) -> Error:
	_editor_kind = kind
	return open_domain(state, kind, ids, draft)


func open_domain(state: GameState, kind: StringName, ids: Array[int] = [], draft: Dictionary = {}) -> Error:
	var territory := kind in [&"city", &"area", &"facility", &"obstacle"]
	var profile := &"area" if kind in [&"facility", &"obstacle"] else kind
	var error := _read_profile(TERRITORY_SOURCE if territory else COURT_SOURCE, profile)
	if error != OK:
		return error
	if not _editor_kind.is_empty():
		_configure_editor(kind)
	var formatter: RefCounted
	if territory:
		formatter = TerritoryRows.new(state)
		if ids.is_empty():
			ids = formatter.ids(kind)
	else:
		if ids.is_empty():
			ids = CourtRows.ids(state, kind)
		formatter = CourtRows.new(state, kind, ids, draft)
	_rows.clear()
	for id: int in ids:
		if _editor_kind.is_empty() and Vision.active(state):
			var owner: int = state.building(id).owner if territory else id
			if not Vision.player_owned(state, owner):
				continue
		var fields: Dictionary
		if territory and draft.has(id):
			fields = formatter.fields(id, WorldEdit.building_preview(state.building(id), draft[id]))
		else:
			fields = formatter.fields(id)
		var entries := []
		for page: Dictionary in _meta["pages"]:
			var raw := PackedByteArray()
			var keys := []
			for column: Dictionary in page["columns"]:
				var value: Variant = fields[int(column["id"])]
				var display: PackedByteArray = TerritoryRows.display_text(value) if territory else formatter.display_text(value, column)
				var caption := _column_caption(column)
				raw.append_array(Formatter._format_column(int(column["width"]), caption.size(), display, keys.is_empty()))
				keys.append(value if value is int else display.hex_encode())
			entries.append({"raw": raw, "keys": keys})
		_rows.append({"id": id, "pages": entries})
	if not _rows.is_empty():
		_details = kind
		_show_catalog()
	return OK


func _configure_editor(kind: StringName) -> void:
	var chrome: Array = {&"realm": ["b6d5a44f", 8519], &"city": ["b3a3a5ab", 8502],
		&"facility": ["a475a740aaab", 8507], &"obstacle": ["bbd9c3aaaaab", 8512]}[kind]
	_meta["title"] = chrome[0] + "a440c4fd"
	_meta["help_message"] = chrome[1]
	if kind == &"facility":
		var pages: Array = _meta["pages"]
		pages.resize(2)
		pages[0]["columns"] = _editor_columns(pages[0]["columns"], [100, 27, 24, 25, 40, 34, 35, 36], chrome[0])
		pages[1]["columns"] = _editor_columns(pages[1]["columns"], [100, 29, 30, 45, 44, 12, 55, 56, 98], chrome[0])
	elif kind == &"obstacle":
		var pages: Array = _meta["pages"]
		var columns := _editor_columns(pages[0]["columns"] + pages[1]["columns"], [100, 27, 55, 56], chrome[0])
		_meta["pages"] = [{"tab": "ad40a45b", "columns": columns}]
		_meta["minimum_width"] = 248


static func _editor_columns(columns: Array, ids: Array, title: String) -> Array:
	var ordered := []
	for id: int in ids:
		var column: Dictionary = columns[columns.find_custom(func(entry: Dictionary) -> bool: return int(entry["id"]) == id)].duplicate()
		if id == 100:
			column.erase("caption_message")
			column["caption"] = title + "00"
		ordered.append(column)
	return ordered


func open_officer_editor(state: GameState, ids: Array[int], changes: Dictionary, position := Vector2i.ZERO) -> Error:
	_editor_kind = &"officer"
	return open_officers(state, ids, changes, position)


func open_officers(state: GameState, ids: Array[int], changes: Dictionary = {}, position := Vector2i.ZERO) -> Error:
	var error := _read_profile(OFFICER_SOURCE)
	if error != OK:
		return error
	if _editor_kind == &"officer":
		_meta["title"] = "aa5ab14ea440c4fd"
		_meta["help_message"] = 8483
	_officer_formatter = Formatter.new(state)
	_rows.clear()
	for id in ids:
		if _editor_kind.is_empty() and Vision.active(state) and not Vision.player_owned(state, state.person_force(id)):
			continue
		var person: GameState.Person = state.persons[id]
		if changes.has(id):
			person = WorldEdit.officer_preview(state, person, changes[id])
		if not _officer_formatter.prepare_list_entry(person):
			return ERR_UNAVAILABLE
		_rows.append({"id": id, "person": person, "pages": {}})
	if _rows.is_empty():
		return OK
	_details = &"officer"
	_page = position.x
	_show_catalog(position.y)
	return OK


func _read_profile(path: String, profile: StringName = &"") -> Error:
	_directions = Order.Directions.new()
	_officer_formatter = null
	_tab_frames.clear()
	_captions.clear()
	if _meta.is_empty():
		var error := _art.bitmaps.load_bundle()
		if error != OK:
			return error
		error = MessagePool.ensure_loaded()
		if error != OK:
			return error
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not data is Dictionary:
		return ERR_FILE_CORRUPT
	_meta = data[profile] if not profile.is_empty() else data
	_page = 0
	return OK


func _show_catalog(offset := 0) -> void:
	if _canvas != null:
		_body.remove_child(_canvas)
		_canvas.queue_free()
	_canvas = Control.new()
	_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_body.add_child(_canvas)
	_rows_control = Control.new()
	_rows_control.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rows_control.draw.connect(_draw_rows)
	_scrollbar = null
	_column_buttons.clear()
	_tabs.clear()
	_offset = offset
	_hovered = -1
	_pressed = -1
	_order_column = -1
	_build_frame()
	_refresh_rows()
	_root.show()
	_footer.grab_focus()


func _append_title(state: GameState, ordinal: int, command_limit: int, reputation: int) -> void:
	var holders: Array[int] = []
	for force: GameState.Force in state.forces.values():
		if force.parent_force == force.id and force.rank == ordinal and force.ruler >= 0 and force.id != 49:
			holders.append(force.id)
	holders.sort()
	var names := PackedByteArray()
	for index in mini(3, holders.size()):
		if index == 2 and holders.size() > 3:
			var phrase := String(_meta["additional_forces"])
			names.append_array(phrase.replace("2564", str(holders.size() - 2).to_ascii_buffer().hex_encode()).hex_decode())
		else:
			if index > 0:
				names.append_array(String(_meta["separator"]).hex_decode())
			var name := state.force_name_bytes(holders[index])
			var end := name.find(0)
			names.append_array(name if end < 0 else name.slice(0, end))
	var values: Array[PackedByteArray] = [_message(1652 + 2 * ordinal), str(command_limit).to_ascii_buffer(),
		str(reputation).to_ascii_buffer(), _message(0x1e51 + ordinal), names]
	var raw := PackedByteArray()
	for index in values.size():
		var column: Dictionary = _meta["columns"][index]
		var caption := _column_caption(column)
		raw.append_array(Formatter._format_column(int(column["width"]), caption.size(), values[index], index == 0))
	_rows.append({"raw": raw, "keys": [9 - ordinal, command_limit, reputation, 9 - ordinal, holders.size()]})


func _build_frame() -> void:
	var content_width := 0
	var widths: Array[int] = []
	var columns: Array = _meta["pages"][_page]["columns"] if _meta.has("pages") else _meta["columns"]
	for column: Dictionary in columns:
		var caption := _column_caption(column)
		var width := Formatter._format_column(int(column["width"]), caption.size(), PackedByteArray(), widths.is_empty()).size() * 8
		widths.append(width)
		content_width += width
	_visible_rows = clampi(_rows.size(), 9, 15)
	_row_width = content_width
	var scroll_width := 16 if _rows.size() > _visible_rows else 0
	var minimum := int(_meta["minimum_width"])
	var tabs: Array = _meta.get("pages", [_meta])
	var tab_rows := 32 if tabs.size() > 7 else 0
	minimum = maxi(minimum, mini(tabs.size(), 7) * 62 + 40)
	var size := Vector2i(maxi(minimum, content_width + scroll_width) + 80, 226 + _visible_rows * 24 + tab_rows)
	var position := (Vector2i(1024, 768) - size) / 2
	var bounds := Rect2i(position, size)
	_frame.configure(bounds, content_width + scroll_width, minimum, _visible_rows, 160, tab_rows == 0)
	var title := String(_meta["title"]).hex_decode()
	var title_size := Vector2i(title.size() * 12 + 168, 72)
	var banner := _art.strip([361, 362, 363], title_size.x)
	_label(banner, title, 24, 7, 0, Vector2i(80, 26))
	_add_picture(banner, position - Vector2i(40, 16))
	_build_tabs(position + Vector2i(86, 75))
	if _meta.has("help_message"):
		_add_help()
	var x := 40
	for index in widths.size():
		var column: Dictionary = columns[index]
		var caption := _column_caption(column)
		var header := _add_button(COLUMN_STRIP, caption, widths[index], 16, position + Vector2i(x, 116 + tab_rows))
		header.activated.connect(_sort_column.bind(index).unbind(1))
		_column_buttons.append(header)
		x += widths[index]
	_row_origin = position + Vector2i(40, 140 + tab_rows)
	_canvas.add_child(_rows_control)
	if scroll_width > 0 or OS.has_feature("web"):
		_scrollbar = Scrollbar.new()
		_scrollbar.position = Vector2(_row_origin + Vector2i(content_width, 0))
		_canvas.add_child(_scrollbar)
		_scrollbar.setup(maxi(0, _rows.size() - _visible_rows), _offset, _visible_rows * 24, _visible_rows)
		_scrollbar.swipe_width = content_width
		_scrollbar.mouse_filter = Control.MOUSE_FILTER_PASS if scroll_width > 0 else Control.MOUSE_FILTER_IGNORE
		_scrollbar.changed.connect(func(value: int) -> void:
			_hovered = _row_at(_root.get_local_mouse_position())
			if value == _offset:
				# A swipe at either limit cancels the tap without changing labels.
				_pressed = -1
				_rows_control.queue_redraw()
				return
			_offset = value
			_refresh_rows())
	var close := String(_meta["close"]).hex_decode()
	_footer = _add_button(CLOSE_STRIP, close, close.size() * 12 + 32, 24, bounds.end - Vector2i(160, 48))
	_footer.activated.connect(_dismiss.unbind(1))
	if not _editor_kind.is_empty():
		var decide := _add_button(CLOSE_STRIP, "a84da977".hex_decode(), 80, 24, bounds.end - Vector2i(256, 48))
		decide.activated.connect(func(_point: Vector2) -> void:
			if not _editor_awaiting_close:
				editing_confirmed.emit())
		if _editor_kind in [&"realm", &"city"]:
			_editor_map_button = _add_button([358, 359, 360], "a661b9cf".hex_decode(), 108, 16, bounds.end - Vector2i(374, 64))
			_editor_map_button.activated.connect(func(_point: Vector2) -> void:
				if not _editor_awaiting_close:
					editor_map_requested.emit())
	var corner := CampaignButton.new()
	corner.mouse_filter = Control.MOUSE_FILTER_PASS
	corner.position = Vector2(bounds.end.x - 40, position.y + 32)
	var icon := "res://imported/patrol/selector_icon_7508_%d.png"
	corner.texture_normal = _frame.artwork(icon % 0)
	corner.texture_hover = _frame.artwork(icon % 1)
	corner.texture_pressed = _frame.artwork(icon % 2)
	corner.activated.connect(_dismiss.unbind(1))
	_canvas.add_child(corner)


func _build_tabs(origin: Vector2i) -> void:
	var pages: Array = _meta.get("pages", [_meta])
	var art: Image
	for index in pages.size():
		var caption := String(pages[index]["tab"]).hex_decode()
		var button := CampaignButton.new()
		var frames: Array[ImageTexture] = []
		for state in 3:
			var ordinal := 3 if index == _page or pages.size() == 1 else state
			var key := Vector2i(index, ordinal)
			if not _tab_frames.has(key):
				if art == null:
					art = _art.graphic(380)
				var tile := art.get_region(Rect2i(ordinal * 60, 0, 58, 26))
				var style := 13 if index == _page or state == 0 else 7
				_label(tile, caption, 16, style, 5, Vector2i((58 - _font.measure(caption, 16)) / 2 + 1, 6))
				_tab_frames[key] = ImageTexture.create_from_image(tile)
			frames.append(_tab_frames[key])
		button.texture_normal = frames[0]
		button.texture_hover = frames[1]
		button.texture_pressed = frames[2]
		button.position = origin + Vector2i(index % 7 * 62, index / 7 * 32)
		button.mouse_filter = Control.MOUSE_FILTER_PASS if pages.size() > 1 else Control.MOUSE_FILTER_IGNORE
		button.focus_mode = Control.FOCUS_NONE
		button.activated.connect(func(_point: Vector2) -> void:
			if _page != index:
				_directions.change_page()
				_page = index
				_show_catalog(_offset))
		_canvas.add_child(button)
		_tabs.append(button)


func _add_help() -> void:
	var help := _message(_meta["help_message"])
	var width := _font.measure(help, 16) + 120
	var strip := _art.strip(HELP_STRIP, width)
	_label(strip, help, 16, 7, 0)
	_add_picture(strip, Vector2i(512 - width / 2, 736))


func _add_button(ids: Array, caption: PackedByteArray, width: int, font_size: int, at: Vector2i) -> TextureButton:
	var frames: Array[Texture2D] = []
	for frame in 3:
		var plate := _art.strip(ids, width, frame, 4)
		var label := _caption(caption, font_size, 13 if frame == 0 else 7, 0 if frame == 0 else 12)
		var margin := (plate.get_size() - label.get_size()) / 2 + (Vector2i(2, 2) if frame == 2 else Vector2i.ZERO)
		plate.blend_rect(label, Rect2i(Vector2i.ZERO, label.get_size()), margin)
		frames.append(ImageTexture.create_from_image(plate))
	var button := CampaignButton.new()
	button.mouse_filter = Control.MOUSE_FILTER_PASS
	button.position = at
	button.texture_normal = frames[0]
	button.texture_hover = frames[1]
	button.texture_pressed = frames[2]
	button.texture_focused = frames[1]
	_canvas.add_child(button)
	return button


func _add_picture(image: Image, at: Vector2i) -> void:
	var picture := TextureRect.new()
	picture.position = at
	picture.texture = ImageTexture.create_from_image(image)
	picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_canvas.add_child(picture)


# Tab and button states share ink even when their plates and offsets differ.
func _caption(raw: PackedByteArray, size: int, style: int, outline: int) -> Image:
	var key := [raw, size, style, outline]
	if not _captions.has(key):
		_captions[key] = _font.render(raw, size, style, outline)
	return _captions[key]


func _label(target: Image, raw: PackedByteArray, font_size: int, style: int, outline: int, at := Vector2i(-1, -1)) -> void:
	var label := _caption(raw, font_size, style, outline)
	var origin := at if at.x >= 0 else (target.get_size() - label.get_size()) / 2
	target.blend_rect(label, Rect2i(Vector2i.ZERO, label.get_size()), origin)


func _sort_column(index: int) -> void:
	_directions.toggle(index)
	_apply_order(index)


func restore_order(index: int, directions: Order.Directions) -> void:
	_directions = directions
	_apply_order(index)


func _apply_order(index: int) -> void:
	var descending := _directions.descending(index)
	var order: Array[int] = []
	order.assign(range(_rows.size()))
	if _details == &"officer":
		# Sorting needs only the selected field, even for off-screen officers.
		var column := int(_meta["pages"][_page]["columns"][index]["id"])
		if Formatter.name_order(column):
			descending = not descending
		var keys := {}
		for i in order:
			var result := _officer_formatter.sort_key(_rows[i]["person"], column)
			if result["error"] != OK:
				push_error("Cannot sort officer column %d" % column)
				return
			keys[i] = result["value"]
		Order.apply(order, keys, descending, true)
	else:
		var keys := []
		for i in order:
			keys.append(_row_values(i)["keys"][index])
		order.sort_custom(func(a: int, b: int) -> bool:
			if keys[a] == keys[b]:
				return a < b
			return keys[a] > keys[b] if descending else keys[a] < keys[b])
	_descending = descending
	_order_column = index
	var original := _rows.duplicate()
	for i in order.size():
		_rows[i] = original[order[i]]
	_refresh_rows()


func _refresh_rows() -> void:
	_pressed = -1
	_labels.clear()
	for slot in mini(_visible_rows, _rows.size() - _offset):
		var raw: PackedByteArray = _row_values(slot + _offset)["raw"]
		_labels.append(_frame.row_label(_font, raw))
	_rows_control.queue_redraw()


func _draw_rows() -> void:
	for index in _labels.size():
		var at := _row_origin + Vector2i(0, 4 + index * 24)
		if not _details.is_empty() and index == _hovered:
			var highlight := _frame.row_texture(_row_width, 2 if index == _pressed else 1)
			if highlight != null:
				_rows_control.draw_texture(highlight, at)
		# Keep the glyph outline outside the 16-pixel background strip.
		_rows_control.draw_texture(_labels[index], at + Vector2i(3, -1))
	if _order_column >= 0:
		var header := _column_buttons[_order_column]
		if not _sort_arrows.has(_descending):
			_sort_arrows[_descending] = ImageTexture.create_from_image(_art.graphic(336 if _descending else 335))
		_rows_control.draw_texture(_sort_arrows[_descending], header.position + Vector2(header.size.x - 12, 8))

	_draw_hover_portrait()


func _draw_hover_portrait() -> void:
	if _details != &"officer" or _hovered < 0 or _hovered >= _labels.size():
		return
	var person: GameState.Person = _rows[_hovered + _offset]["person"]
	var state: GameState = _officer_formatter._state
	if _hover_portrait_frame == null:
		_hover_portrait_frame = ImageTexture.create_from_image(OriginalImage.load_png(HOVER_ART + "selector_portrait_frame.png"))
	if _hover_portrait_id != person.portrait or _hover_portrait_state != state:
		_hover_portrait_id = person.portrait
		_hover_portrait_state = state
		_hover_portrait = Portraits.small_override(state, person.portrait, true)
		if _hover_portrait == null:
			_hover_portrait = ImageTexture.create_from_image(OriginalImage.load_png(HOVER_ART + "selector_portrait_%d.png" % person.portrait))
	var at := Vector2(maxi(0, _row_origin.x - 88), mini(600, _row_origin.y + 4 + _hovered * 24))
	_rows_control.draw_texture(_hover_portrait_frame, at)
	_rows_control.draw_texture(_hover_portrait, at + Vector2(12, 12))


func _notification(what: int) -> void:
	if what in [NOTIFICATION_WM_WINDOW_FOCUS_OUT, NOTIFICATION_WM_MOUSE_EXIT, NOTIFICATION_PAUSED]:
		if _pressed >= 0 or _hovered >= 0:
			_pressed = -1
			_hovered = -1
			_rows_control.queue_redraw()


func _input_list(event: InputEvent) -> void:
	if event is InputEventMouseMotion and not _details.is_empty():
		var slot := _row_at(event.position)
		if slot != _hovered:
			_hovered = slot
			_rows_control.queue_redraw()
	elif event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_RIGHT and not event.pressed and not event.is_canceled():
			_dismiss()
		elif _scrollbar != null and event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			_scrollbar._set_value(_offset + (-1 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1))
		elif not _details.is_empty() and event.button_index == MOUSE_BUTTON_LEFT:
			var slot := _row_at(event.position)
			var pressed := _pressed
			_hovered = -1 if event.is_canceled() else slot
			_pressed = _hovered if event.pressed else -1
			_rows_control.queue_redraw()
			if not event.pressed and not event.is_canceled() and slot >= 0 and slot == pressed:
				var ordered: Array[int] = []
				ordered.assign(_rows.map(func(row: Dictionary) -> int: return row["id"]))
				var id := ordered[slot + _offset]
				match _details:
					&"treasure": treasure_selected.emit(id, ordered)
					&"army": army_selected.emit(id, ordered)
					&"officer": officer_selected.emit(id, ordered)
					&"city", &"area", &"realm", &"corps", &"facility", &"obstacle": domain_selected.emit(_details, id, ordered)
					&"country_title":
						_root.hide()
						country_title_chosen.emit(id)


func _row_at(point: Vector2) -> int:
	var local := Vector2i(point - _body.position) - _row_origin
	var slot := local.y / 24
	return slot if local.y >= 0 and local.x >= 0 and local.x < _row_width and slot < _labels.size() else -1


func _unhandled_key_input(event: InputEvent) -> void:
	if active and event is InputEventKey and event.keycode == KEY_ESCAPE and not event.pressed:
		_dismiss()
		get_viewport().set_input_as_handled()


func _dismiss() -> void:
	if not _editor_kind.is_empty():
		if not _editor_awaiting_close:
			_editor_awaiting_close = true
			editor_close_requested.emit()
		return
	_root.hide()
	if _details == &"country_title":
		country_title_chosen.emit(-1)
	else:
		closed.emit()


func _message(id: int) -> PackedByteArray:
	var bytes: PackedByteArray = MessagePool.source.literal_message(id)["display_bytes"]
	return bytes.slice(0, bytes.size() - 1)


func _column_caption(column: Dictionary) -> PackedByteArray:
	return String(column["caption"]).hex_decode().slice(0, -1) if column.has("caption") else _message(column["caption_message"])


func _row_values(index: int) -> Dictionary:
	var row := _rows[index]
	if _details == &"officer" and not row["pages"].has(_page):
		row["pages"][_page] = _officer_formatter.row(row["person"], _page + 1)
	return row["pages"][_page] if _meta.has("pages") else row
