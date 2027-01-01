extends Node
## Keeps the title registry's draft separate from the campaign and disk.

signal closed

const CampaignButton := preload("res://presentation/hud/campaign_button.gd")
const View := preload("res://presentation/screens/officer_registration_view.gd")
const Registry := preload("res://core/save/officer_registry.gd")
const Registration := preload("res://core/commands/officer_registration.gd")
const Profiles := preload("res://core/save/historical_officer_edits.gd")
const Exchange := preload("res://core/save/officer_exchange.gd")
const Legacy := preload("res://core/save/legacy_officer_import.gd")
const NumberDialog := preload("res://presentation/menu/number_dialog.gd")
const Confirmation := preload("res://presentation/menu/sortie_confirmation.gd")
const Text = preload("res://core/rules/battle_feedback.gd")
const Preferences = preload("res://presentation/game_preferences.gd")
const Encoding = preload("res://core/data/original_text_encoding.gd")

var view := View.new()
var _people := PersonSelector.new()
var _number := NumberDialog.new()
var _confirmation := Confirmation.new()
var _notice := OrdinaryMessage.new()
var _file_dialog := FileDialog.new()
var _draft := Registration.new()
var _rng := RandomNumberGenerator.new()
var _world: GameState
var _records: Dictionary
var _persisted: Dictionary
var _path: String
var _slot := -1
var _creating := false
var _after_selection: Callable
var _after_number: Callable
var _after_confirmation: Callable
var _exporting: Array[int] = []
var _popup: Control
var _popup_layer := CanvasLayer.new()
var _portrait_page := 0


func setup(font: OriginalFont, path: String) -> Error:
	var profile := Registry.load_records(path)
	if profile["error"] != OK:
		return profile["error"]
	_path = path
	_persisted = profile["records"]
	_records = _persisted.duplicate(true)
	_world = CampaignLoader.load_campaign(Profiles.BASE_CAMPAIGN)
	add_child(view)
	var error := view.setup(font)
	if error != OK:
		return error
	view.command_requested.connect(_command)
	view.name_changed.connect(func(field: String, value: String) -> void:
		if _draft.set_text(field, value):
			view.refresh_creation())
	add_child(_people)
	_people.setup(font)
	_people.closed.connect(_selection_closed)
	add_child(_number)
	_number.setup(font)
	_number.closed.connect(func(accepted: bool, value: int) -> void:
		var action := _after_number
		_after_number = Callable()
		if accepted:
			action.call(value))
	add_child(_confirmation)
	_confirmation.setup(font)
	_confirmation.answered.connect(func(accepted: bool) -> void:
		var action := _after_confirmation
		_after_confirmation = Callable()
		if accepted:
			action.call())
	add_child(_notice)
	_notice.setup(font)
	_popup_layer.layer = 41
	add_child(_popup_layer)
	add_child(_file_dialog)
	_file_dialog.access = FileDialog.ACCESS_FILESYSTEM
	_file_dialog.use_native_dialog = true
	_file_dialog.files_selected.connect(_import_files)
	_file_dialog.file_selected.connect(_import_viii)
	_file_dialog.dir_selected.connect(_export_files)
	_show_menu()
	return OK


func _show_menu() -> void:
	_creating = false
	view.open_menu(_records.size(), _editable_slots().size())
	view._buttons[1005].disabled = _records.size() >= Registration.SLOT_COUNT


func _command(command: int) -> void:
	if _creating:
		_creation_command(command)
		return
	match command:
		1000:
			_slot = Registration.next_slot(_records)
			if _slot >= 0:
				_draft.start(_records, _rng)
				_show_creation()
		1001:
			var action := _edit_record
			if Input.is_key_pressed(KEY_CTRL) and Input.is_key_pressed(KEY_SHIFT):
				action = _shift_years
			_select(_editable_slots(), func(picked: Array[int]) -> void: action.call(picked[0]))
		1002:
			_select(_slots(), _confirm_delete, true)
		1003:
			_select(_slots(), _choose_export_directory, true)
		1004:
			_file_dialog.title = "載入武將資料"
			_file_dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILES
			_file_dialog.filters = PackedStringArray(["*.s9p,*.S9P ; 三國志 IX 武將"])
			_file_dialog.popup_centered_ratio()
		1005:
			_file_dialog.title = "載入三國志Ⅷ"
			_file_dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILE
			_file_dialog.filters = PackedStringArray(["*.sav,*.SAV ; 三國志Ⅷ"])
			_file_dialog.current_file = Legacy.FILE_NAME
			_file_dialog.popup_centered_ratio()
		1006:
			var error := Registry.save_records(_path, _records)
			if error == OK:
				_persisted = _records.duplicate(true)
				closed.emit()
			else:
				OS.alert(error_string(error), "登錄新武將")
		1007:
			if _records == _persisted:
				closed.emit()
			else:
				_ask(_literal(7509), func() -> void: closed.emit())


func _creation_command(command: int) -> void:
	if command in range(1025, 1056):
		if _draft.toggle_tactic(command - 1025):
			view.refresh_creation()
		return
	_draft.reset_tactic_streak()
	match command:
		1000, 1001, 1002, 1003:
			var index := command - 1000
			var field: String = Registration.ABILITIES[index]
			var limit := 100 if _draft.unlimited else 99
			_edit_number(1, limit, _draft.record[field], String(View.FIELD_CAPTIONS[index]).hex_decode(), func(value: int) -> void:
				_draft.record[field] = value
				view.refresh_creation())
		1004:
			_choose_portrait()
		1005, 1006:
			_draft.record["female"] = command == 1006
			view.refresh_creation()
		1007, 1008, 1009, 1010, 1011:
			_draft.choose_belief(command - 1007, _rng)
			view.refresh_creation()
		1012, 1013, 1014, 1015:
			_draft.record["disposition"] = command - 1012
			view.refresh_creation()
		1016, 1017:
			var minimum := Registration.MIN_BIRTH_YEAR
			var maximum := Registration.MAX_BIRTH_YEAR
			var parent: GameState.Person = _world.persons.get(_draft.record["parent"])
			if parent != null:
				minimum = maxi(minimum, 144 + parent.birth_year_offset)
			for child: Dictionary in _records.values():
				if child["parent"] == _slot:
					maximum = mini(maximum, child["birth_year"] - 14)
			var year: int = _draft.record["birth_year"] + (-1 if command == 1016 else 1)
			if year >= minimum and year <= maximum:
				_draft.record["birth_year"] = year
				view.refresh_creation()
		1018, 1020:
			_choose_relation("parent" if command == 1018 else "affinity_officer")
		1019, 1021:
			_draft.record["parent" if command == 1019 else "affinity_officer"] = -1
			view.refresh_creation()
		1022:
			_edit_biography()
		1023:
			var record := _draft.confirm(_rng, _records)
			if Registry.valid(record):
				_records[_slot] = record
				_show_menu()
				if record.get("template", -1) >= 0:
					var name := Encoding.encode(record["surname"] + record["given_name"])
					var raw: PackedByteArray = view._text.source_message(0x261a)["raw"]
					var notice := Text._render_bytes(raw, {0x01da: Text._person_name(name)}, [])
					_notice.open(notice, Preferences.message_seconds(), "res://imported/messages/sound_27.wav")
		1024:
			_show_menu()


func _show_creation() -> void:
	_creating = true
	_update_world_people()
	var names := {}
	for person: GameState.Person in _world.persons.values():
		names[person.id] = person.surname_code + person.given_name_code
	view.open_creation(_draft, names)


func _edit_record(id: int) -> void:
	_slot = id
	_draft.edit(_records[id])
	_show_creation()


func _select(ids: Array[int], action: Callable, multi := false, existing := -1) -> void:
	_update_world_people()
	_after_selection = action
	var selected: Array[int] = []
	if existing in ids:
		selected.append(existing)
	if not _people.open_roster_choice(_world, ids, selected, "patrol", multi):
		_after_selection = Callable()


func _selection_closed(accepted: bool) -> void:
	var action := _after_selection
	_after_selection = Callable()
	if accepted:
		action.call(_people.selection.selector_selected)


func _choose_relation(field: String) -> void:
	_update_world_people()
	var ids: Array[int] = []
	for person: GameState.Person in _world.persons.values():
		if person.id == _slot or person.status not in range(9) or person.surname_code.is_empty():
			continue
		if field == "parent" and 144 + person.birth_year_offset > _draft.record["birth_year"]:
			continue
		ids.append(person.id)
	var result := func(picked: Array[int]) -> void:
		_draft.record[field] = picked[0]
		view.refresh_creation()
	_select(ids, result, false, _draft.record[field])


func _update_world_people() -> void:
	for id in range(Registration.FIRST_SLOT, Registration.FIRST_SLOT + Registration.SLOT_COUNT):
		_world.persons.erase(id)
	for id: int in _records:
		_world.persons[id] = Registration.person_from_record(id, _records[id], _world.persons)


func _slots() -> Array[int]:
	var ids: Array[int] = []
	ids.assign(_records.keys())
	ids.sort()
	return ids


func _editable_slots() -> Array[int]:
	return _slots().filter(func(id: int) -> bool: return _records[id].get("template", -1) < 0)


func _shift_years(id: int) -> void:
	var limits := Registration.birth_year_range(_records, id)
	_edit_number(limits.x, limits.y, _records[id]["birth_year"], _literal(8424), func(year: int) -> void:
		Registration.shift_birth_years(_records, id, year))


func _edit_number(low: int, high: int, current: int, title: PackedByteArray, action: Callable) -> void:
	_after_number = action
	_number.open(low, high, current, title)


func _choose_portrait() -> void:
	_portrait_page = clampi((_draft.record["portrait"] - Registration.FIRST_PORTRAIT) / 18, 0, 5)
	_draw_portrait_page()


func _draw_portrait_page() -> void:
	var board := _dialog("ae65bbaa".hex_decode())
	var first := Registration.FIRST_PORTRAIT + _portrait_page * 18
	var end := mini(first + 18, Registration.FIRST_PORTRAIT + Registration.PORTRAIT_COUNT)
	for id in range(first, end):
		var ordinal := id - first
		var button := CampaignButton.new()
		button.position = Vector2(24 + 70 * (ordinal % 6), 40 + 81 * (ordinal / 6))
		button.texture_normal = view.portrait_texture(id)
		button.texture_focused = button.texture_normal
		board.add_child(button)
		button.activated.connect(func(_at: Vector2) -> void:
			_draft.record["portrait"] = id
			_close_popup()
			view.refresh_creation())
	if _portrait_page > 0:
		_popup_button(board, Vector2i(20, 280), 3625, "a457adba".hex_decode(), func() -> void:
			_portrait_page -= 1
			_draw_portrait_page())
	if _portrait_page < 5:
		_popup_button(board, Vector2i(130, 280), 3625, "a455adba".hex_decode(), func() -> void:
			_portrait_page += 1
			_draw_portrait_page())
	_popup_button(board, Vector2i(326, 280), 3626, _menu_label(1007), _close_popup)


func _edit_biography() -> void:
	var board := _dialog("bfe9a44aa643b6c7".hex_decode())
	var entry := TextEdit.new()
	entry.position = Vector2(36, 58)
	entry.size = Vector2(392, 206)
	entry.text = _draft.record["biography"]
	entry.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	entry.add_theme_font_size_override("font_size", 18)
	board.add_child(entry)
	var accept := func() -> void:
		if _draft.set_text("biography", entry.text):
			_close_popup()
			view.refresh_creation()
	_popup_button(board, Vector2i(216, 280), 3625, _menu_label(1006), accept)
	_popup_button(board, Vector2i(326, 280), 3626, _menu_label(1007), _close_popup)
	entry.grab_focus()


func _dialog(title: PackedByteArray) -> TextureRect:
	_close_popup()
	_popup = Control.new()
	_popup_layer.add_child(_popup)
	_popup.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_popup.mouse_filter = Control.MOUSE_FILTER_STOP
	var board := TextureRect.new()
	board.texture = view._texture(view._art["creation_popup"]["frames"][0])
	board.position = (Vector2(1024, 768) - board.texture.get_size()) / 2.0
	_popup.add_child(board)
	var heading := TextureRect.new()
	heading.texture = ImageTexture.create_from_image(view._font.render(title, 24, 7, 0))
	heading.position = Vector2(24, 9)
	heading.mouse_filter = Control.MOUSE_FILTER_IGNORE
	board.add_child(heading)
	return board


func _popup_button(parent: Control, at: Vector2i, graphic: int, text: PackedByteArray, action: Callable) -> void:
	var frames: Array = view._art["sprites"][str(graphic)]["frames"]
	var button := CampaignButton.new()
	button.position = at
	button.texture_normal = view._texture(frames[0])
	button.texture_hover = view._texture(frames[1])
	button.texture_pressed = view._texture(frames[2])
	button.texture_focused = button.texture_hover
	parent.add_child(button)
	button.activated.connect(action.unbind(1))
	var caption := TextureRect.new()
	caption.texture = ImageTexture.create_from_image(view._font.render(text, 16, 7, 0))
	caption.position = (button.texture_normal.get_size() - caption.texture.get_size()) / 2.0
	caption.mouse_filter = Control.MOUSE_FILTER_IGNORE
	button.add_child(caption)


func _close_popup() -> void:
	if _popup != null:
		_popup_layer.remove_child(_popup)
		_popup.queue_free()
		_popup = null


func _input(event: InputEvent) -> void:
	if _popup == null:
		return
	if (event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE
		or event is InputEventMouseButton and not event.pressed and event.button_index == MOUSE_BUTTON_RIGHT):
		_close_popup()
		get_viewport().set_input_as_handled()


func _unhandled_key_input(event: InputEvent) -> void:
	if not _notice._root.visible and event.pressed and not event.is_echo() and event.keycode == KEY_ESCAPE:
		_command(1024 if _creating else 1007)
		get_viewport().set_input_as_handled()


func _confirm_delete(ids: Array[int]) -> void:
	_ask("b17aaf75aabaad6ea752b0a3b6dca148".hex_decode(), func() -> void:
		Registry.erase(_records, ids)
		_show_menu())


func _ask(question: PackedByteArray, action: Callable) -> void:
	_after_confirmation = action
	if not question.is_empty() and question[-1] != 0:
		question = question.duplicate()
		question.append(0)
	if not _confirmation.open_question(question):
		_after_confirmation = Callable()


func _literal(id: int) -> PackedByteArray:
	return view._text.literal_message(id)["display_bytes"]


func _menu_label(id: int) -> PackedByteArray:
	return String(view._rules["menu"]["controls"][str(id)]["caption"]).hex_decode()


func _import_files(paths: PackedStringArray) -> void:
	var deferred := _records.duplicate(true)
	for path: String in paths:
		var record := Exchange.deserialize(FileAccess.get_file_as_bytes(path))
		var slot := Registration.next_slot(deferred)
		if record.is_empty() or slot < 0:
			OS.alert(path.get_file(), "無法載入武將資料")
			return
		for field: String in ["parent", "affinity_officer"]:
			if record[field] >= Registration.FIRST_SLOT and not deferred.has(record[field]):
				record[field] = -1
		deferred[slot] = record
	_records = deferred
	_show_menu()


func _import_viii(path: String) -> void:
	_offer_viii(FileAccess.get_file_as_bytes(path))


func _offer_viii(bytes: PackedByteArray) -> void:
	var converted := Legacy.read_roster(bytes, _records, _rng)
	if converted["error"] != OK or converted["records"].is_empty():
		_notice.open(_literal(0x1d5d), Preferences.message_seconds(), "res://imported/messages/sound_27.wav")
		return
	var records: Dictionary = converted["records"]
	var candidates: Array[int] = []
	candidates.assign(records.keys())
	for id: int in candidates:
		_world.persons[id] = Registration.person_from_record(id, records[id], _world.persons)
	var remaining := Registration.SLOT_COUNT - _records.size()
	_after_selection = func(picked: Array[int]) -> void:
		for id in picked:
			_records[Registration.next_slot(_records)] = records[id]
		_show_menu()
		_notice.open(_literal(0x1d88), Preferences.message_seconds(), "res://imported/messages/sound_27.wav")
	_people.open_roster_choice(_world, candidates, [], "patrol", true, -1, PackedByteArray(), false, remaining)


func _choose_export_directory(ids: Array[int]) -> void:
	_exporting = ids.duplicate()
	_file_dialog.title = "輸出武將資料"
	_file_dialog.file_mode = FileDialog.FILE_MODE_OPEN_DIR
	_file_dialog.filters = PackedStringArray()
	_file_dialog.popup_centered_ratio()


func _export_files(directory: String) -> void:
	for id: int in _exporting:
		var record: Dictionary = _records[id]
		var stem := (String(record["surname"]) + String(record["given_name"])).validate_filename()
		var path := directory.path_join(stem + ".S9P")
		if FileAccess.file_exists(path):
			path = directory.path_join("%s-%d.S9P" % [stem, id])
		if FileAccess.file_exists(path):
			OS.alert(path.get_file(), "武將資料已存在")
			continue
		var file := FileAccess.open(path, FileAccess.WRITE)
		if file == null or not file.store_buffer(Exchange.serialize(record)):
			OS.alert(path.get_file(), "無法輸出武將資料")
	_exporting.clear()
