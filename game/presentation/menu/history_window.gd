extends "res://presentation/menu/information_card.gd"
## The original progress log and dated court chronicle.

const SOURCE := "res://assets/original/art/history-windows.json"

var _data: Dictionary
var _mode_data: Dictionary
var _text_layout := San9TextLayout.new()
var _source_rows: Array[Array] = []
var _view_rows: Array[Array] = []
var _filters: Array[TextureButton] = []
var _row_image: TextureRect
var _help_image: TextureRect
var _colors: Array
var _messages := San9TextData.new()
var _mode := 2
var _chronology := false
var _heading_image: TextureRect
var _heading_plate: TextureRect
var _court_name := PackedByteArray()
var _export: TextureButton
var _file_dialog: FileDialog
var _use_native_files := true


func open_progress(history: Array[Array], detail: int) -> Error:
	var error := _load_window(false)
	if error != OK:
		return error
	_set_heading(String(_data["history_title"]).hex_decode())
	_source_rows = history
	_filter(detail if detail in [1, 2] else 2)
	_show_hint(0x20D4)
	_root.show()
	_close.grab_focus()
	return OK


func open_chronology(state: GameState) -> Error:
	var error := _load_window(true)
	if error != OK:
		return error
	_court_name = _trim(state.force_name_bytes(state.player_force))
	_set_heading(_court_name + PackedByteArray([32]) + String(_data["military_suffix"]).hex_decode()
		+ PackedByteArray([32]) + String(_data["chronology_title"]).hex_decode())
	_source_rows.clear()
	var year := -1
	var month := -1
	var third := -1
	var year_digits := 3
	for row: Array in state.chronicle:
		year_digits = maxi(year_digits, str(absi(int(row[0]) + state.companion_year_offset)).length())
	for row: Array in state.chronicle:
		var current_third := (int(row[2]) - 1) / 10
		var next_year: bool = year != row[0]
		var next_month: bool = next_year or month != row[1]
		var next_third: bool = next_month or third != current_third
		var prefix := ("%*d" % [year_digits, absi(int(row[0]) + state.companion_year_offset)]).to_ascii_buffer() \
			+ String(_data["year"]).hex_decode() if next_year else " ".repeat(year_digits + 2).to_ascii_buffer()
		prefix.append_array(("%2d" % row[1]).to_ascii_buffer() + String(_data["month"]).hex_decode() if next_month else "    ".to_ascii_buffer())
		prefix.append_array(String(_data["thirds"][current_third]).hex_decode() if next_third else "    ".to_ascii_buffer())
		prefix.append_array("  ".to_ascii_buffer())
		_source_rows.append([1, row[3], (prefix + String(row[4]).hex_decode()).hex_encode()])
		year = row[0]
		month = row[1]
		third = current_third
	_filter(1)
	_export.disabled = _source_rows.is_empty()
	_show_hint(0x215C)
	_root.show()
	_close.grab_focus()
	return OK


func _load_window(chronology: bool) -> Error:
	if not _data.is_empty():
		return OK
	var error := _art.bitmaps.load_bundle()
	if error != OK:
		return error
	error = _text_layout.load_rules()
	if error != OK:
		return error
	error = _messages.load_bundle()
	if error != OK:
		return error
	_chronology = chronology
	_data = JSON.parse_string(FileAccess.get_file_as_string(SOURCE))
	_mode_data = _data["chronology" if chronology else "progress"]
	_build()
	return OK


func _build() -> void:
	var map_art: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://imported/hud/hud.json"))
	_colors = map_art["minimap"]["force_colors"]
	_add_image(_art.graphic(int(_data["background"]), [], true), Vector2i.ZERO)
	_add_image(_art.graphic(int(_data["branding"]["graphic"])), _point(_data["branding"]["position"]))
	_add_image(_art.frame(_mode_data["border"], _point(_mode_data["frame_size"])), _point(_mode_data["frame_position"]))
	_add_image(_art.frame(_mode_data["rows_skin"], _point(_mode_data["list_size"])), _point(_mode_data["list_position"]))
	_heading_plate = TextureRect.new()
	_heading_plate.position = _point(_data["title_plate_position"])
	_heading_plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_body.add_child(_heading_plate)
	_heading_image = TextureRect.new()
	_heading_image.position = _point(_data["title_position"])
	_heading_image.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_body.add_child(_heading_image)
	_row_image = TextureRect.new()
	_row_image.position = Vector2(117, 135)
	_row_image.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_body.add_child(_row_image)
	_help_image = TextureRect.new()
	_help_image.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_body.add_child(_help_image)
	_scroll = Scrollbar.new()
	_scroll.position = Vector2(_point(_mode_data["scrollbar"]))
	_scroll.swipe_width = int(_scroll.position.x) - _point(_mode_data["list_position"]).x
	_scroll.changed.connect(func(index: int) -> void:
		_offset = index
		_draw_visible_rows())
	_body.add_child(_scroll)
	var buttons: Array = _mode_data["buttons"]
	_close = _button({"graphic": 308, "position": buttons[0]["position"], "caption": _data["close_caption"]}, _dismiss)
	_close.mouse_entered.connect(_show_hint.bind(0x20A2))
	_close.mouse_exited.connect(_show_hint.bind(0x215C if _chronology else 0x20D4))
	for index in range(buttons.size() - 2, buttons.size()):
		var button: Dictionary = buttons[index]
		_button({"graphic": int(button["size"][0]), "position": button["position"]}, _dismiss)
	if _chronology:
		_add_image(_art.graphic(309), Vector2i(888, 629))
		_export = _button({"graphic": 304, "position": buttons[1]["position"], "caption": _data["export_caption"]}, _request_export)
		_export.mouse_entered.connect(_show_hint.bind(0x215D))
		_export.mouse_exited.connect(_show_hint.bind(0x215C))
		return
	for y in [585, 629]:
		_add_image(_art.graphic(309), Vector2i(888, y))
	for index in 2:
		var toggle := _button({"graphic": 303, "position": buttons[index + 1]["position"],
			"caption": _data["short" if index == 0 else "detailed"]}, _filter.bind(index + 1))
		toggle.toggle_mode = true
		toggle.mouse_entered.connect(_show_hint.bind(0x215F - index))
		toggle.mouse_exited.connect(_show_hint.bind(0x20D4))
		_filters.append(toggle)


func _set_heading(title: PackedByteArray) -> void:
	_heading_plate.texture = ImageTexture.create_from_image(_art.strip(_data["title_strip"], title.size() * 12 + 116))
	_heading_image.texture = _caption(title, 24, 7, 0)


func _filter(detail: int) -> void:
	_mode = detail
	_view_rows.assign(_source_rows.filter(func(row: Array) -> bool: return int(row[0]) <= detail))
	_offset = 0
	var capacity := int(_data["rows"])
	_scroll.setup(maxi(0, _view_rows.size() - capacity), 0, 552, capacity)
	_scroll.visible = _scroll.maximum > 0
	for index in _filters.size():
		_filters[index].set_pressed_no_signal(index + 1 == detail)
	_draw_visible_rows()


func _draw_visible_rows() -> void:
	var step := int(_data["row_spacing"])
	var number := mini(int(_data["rows"]), _view_rows.size() - _offset)
	var image := Image.create_empty(736 if _chronology else 496, maxi(1, number * step), false, Image.FORMAT_RGBA8)
	for index in number:
		var record: Array = _view_rows[index + _offset]
		var color := int(record[1])
		var y := index * step
		var marker_x := 107 if _chronology else 0
		if color in range(_colors.size()):
			var value: Array = _colors[color]
			image.fill_rect(Rect2i(marker_x, y, 12, 12), Color8(8, 8, 8))
			image.fill_rect(Rect2i(marker_x + 1, y + 1, 10, 10), Color8(int(value[0]), int(value[1]), int(value[2])))
		var raw := String(record[2]).hex_decode()
		raw.append(0)
		var layout := _text_layout.layout_bytes(raw, 1, Vector2i(0 if _chronology else 16, y - 2), 0, 7, 0)
		for glyph: Dictionary in layout["commands"]:
			var code := int(glyph["source_code"])
			var bytes := PackedByteArray([code >> 8, code & 255] if code > 255 else [code])
			var flags := int(glyph["flags"])
			var outline := (flags >> 8) & 31 if (flags & 0x4000) != 0 else -1
			var at := Vector2i(glyph["position"]) - (Vector2i.ONE if outline >= 0 else Vector2i.ZERO)
			var drawn := _font.render(bytes, 16, flags & 31, outline)
			image.blend_rect(drawn, Rect2i(Vector2i.ZERO, drawn.get_size()), at)
	_row_image.texture = ImageTexture.create_from_image(image)


func _show_hint(id: int) -> void:
	var text: PackedByteArray
	if id in [0x215C, 0x215D]:
		var raw := String(_data["chronology_hint" if id == 0x215C else "export_hint"]).replace("0279", _court_name.hex_encode())
		text = raw.hex_decode()
	else:
		text = _trim(_messages.literal_message(id)["display_bytes"])
	var title := _font.render(text, 16, 7, 0)
	var strip := _art.strip([165, 166, 167], title.get_width() + 118)
	strip.blend_rect(title, Rect2i(Vector2i.ZERO, title.get_size()), Vector2i(59, 7))
	_help_image.texture = ImageTexture.create_from_image(strip)
	_help_image.position = Vector2(512 - strip.get_width() / 2, int(_data["footer_position"][1]))


func _request_export() -> void:
	if OS.has_feature("web") and _use_native_files:
		var exporter := JavaScriptBridge.get_interface("san9Chronicle")
		exporter.save(Marshalls.raw_to_base64(_chronicle_bytes()))
		return
	var title := "儲存年表"
	var directory := OS.get_system_dir(OS.SYSTEM_DIR_DOCUMENTS)
	var filters := PackedStringArray(["*.txt;文字檔案;text/plain"])
	if _use_native_files and DisplayServer.has_feature(DisplayServer.FEATURE_NATIVE_DIALOG_FILE):
		var error := DisplayServer.file_dialog_show(title, directory, "", false, DisplayServer.FILE_DIALOG_MODE_SAVE_FILE,
			filters, _export_selected, get_window().get_window_id())
		if error != OK:
			OS.alert(error_string(error), title)
		return
	if _file_dialog == null:
		_file_dialog = FileDialog.new()
		_file_dialog.access = FileDialog.ACCESS_FILESYSTEM
		_file_dialog.file_mode = FileDialog.FILE_MODE_SAVE_FILE
		_file_dialog.title = title
		_file_dialog.filters = filters
		_file_dialog.transient = true
		_file_dialog.exclusive = true
		add_child(_file_dialog)
		_file_dialog.file_selected.connect(_write_export)
	if DirAccess.dir_exists_absolute(directory):
		_file_dialog.current_dir = directory
	_file_dialog.popup_centered_ratio(0.6)


func _export_selected(accepted: bool, paths: PackedStringArray, _filter_index: int) -> void:
	if accepted and not paths.is_empty():
		_write_export.call_deferred(paths[0])


func _write_export(path: String) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		OS.alert(error_string(FileAccess.get_open_error()), "儲存年表")
		return
	if not file.store_buffer(_chronicle_bytes()):
		OS.alert(error_string(file.get_error()), "儲存年表")


func _chronicle_bytes() -> PackedByteArray:
	var bytes := _court_name + String(_data["military_suffix"]).hex_decode() + String(_data["chronology_title"]).hex_decode() + PackedByteArray([10])
	for record: Array in _source_rows:
		var raw := _trim(String(record[2]).hex_decode())
		bytes.append_array(_plain_text(raw))
		bytes.append(10)
	return bytes


static func _plain_text(raw: PackedByteArray) -> PackedByteArray:
	var plain := PackedByteArray()
	var offset := 0
	while offset < raw.size():
		if raw[offset] == 27:
			offset += 2
			while offset < raw.size() and raw[offset] in range(48, 58):
				offset += 1
		else:
			plain.append(raw[offset])
		offset += 1
	return plain


func _input_detail(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_RIGHT and not event.pressed:
			_dismiss()
		elif event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			_scroll._set_value(_offset + (-1 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1))


func _unhandled_key_input(event: InputEvent) -> void:
	if not active or not event is InputEventKey or not event.pressed:
		return
	match event.keycode:
		KEY_ESCAPE: _dismiss()
		KEY_UP: _scroll._set_value(_offset - 1)
		KEY_DOWN: _scroll._set_value(_offset + 1)
		KEY_PAGEUP: _scroll._set_value(_offset - int(_data["rows"]))
		KEY_PAGEDOWN: _scroll._set_value(_offset + int(_data["rows"]))
		_: return
	get_viewport().set_input_as_handled()
