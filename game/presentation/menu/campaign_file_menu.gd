extends CanvasLayer
## Connects the campaign's document commands to the platform file chooser.

signal file_requested(command: int, path: String)
signal slots_requested(saving: bool)

const OPEN := 0xe101
const OPEN_AUTOSAVE := 0xe102
const SAVE := 0xe103
const SAVE_AS := 0xe104
const SLOT_OPEN := 0xe105
const SLOT_SAVE := 0xe106
const FILTER := "*.json;SAN9 戰役;application/json"
const PK_SETTINGS := 11012
const Autosave := preload("res://core/save/campaign_autosave.gd")
const Preferences := preload("res://presentation/game_preferences.gd")

var document_path := ""
var autosave_directory := Autosave.DIRECTORY if Preferences.uses_user_profile() else ""
var _menu := PopupMenu.new()
var _chooser := FileDialog.new()
var _can_request: Callable
var _pending := 0
var _use_native := true
var _bar: MenuBar
var _options_menu: PopupMenu


func setup(can_request: Callable, can_save := true) -> void:
	_can_request = can_request
	layer = 70
	var modifier := KEY_MASK_META if OS.get_name() == "macOS" else KEY_MASK_CTRL
	_menu.title = "檔案"
	_menu.add_item("載入遊戲資料", SLOT_OPEN, modifier | KEY_O)
	if can_save:
		_menu.add_item("儲存遊戲資料", SLOT_SAVE, modifier | KEY_S)
	_menu.add_item("匯入存檔…", OPEN)
	if not autosave_directory.is_empty():
		_menu.add_item("匯入自動存檔…", OPEN_AUTOSAVE)
	if can_save:
		_menu.add_item("更新外部存檔", SAVE)
		_menu.add_item("匯出存檔…", SAVE_AS)
	_menu.id_pressed.connect(_request)
	if DisplayServer.get_name() == "headless" or not DisplayServer.has_feature(DisplayServer.FEATURE_GLOBAL_MENU):
		add_child(_menu)
	else:
		_bar = MenuBar.new()
		_bar.add_child(_menu)
		add_child(_bar)
	_chooser.access = FileDialog.ACCESS_FILESYSTEM
	_chooser.filters = PackedStringArray([FILTER])
	_chooser.transient = true
	_chooser.exclusive = true
	add_child(_chooser)
	_chooser.file_selected.connect(_selected)
	_chooser.canceled.connect(func() -> void: _pending = 0)


func add_campaign_settings(open_pk_settings: Callable) -> void:
	var menu := PopupMenu.new()
	_options_menu = menu
	menu.title = "功能"
	menu.add_item("ＰＫ設定", PK_SETTINGS)
	menu.id_pressed.connect(func(_id: int) -> void: open_pk_settings.call())
	if _bar == null:
		add_child(menu)
	else:
		_bar.add_child(menu)


func add_companion_menu(open_settings: Callable) -> void:
	if _bar == null or OS.get_name() != "macOS":
		return
	var menu := PopupMenu.new()
	menu.title = "優化伴侶"
	menu.add_item("設定…")
	menu.id_pressed.connect(func(_id: int) -> void: open_settings.call_deferred())
	_bar.add_child(menu)


func is_choosing_file() -> bool:
	return _pending != 0


func request_open() -> void:
	_request(SLOT_OPEN)


func request_save() -> void:
	_request(SLOT_SAVE)


func set_opened_path(path: String) -> void:
	document_path = "" if Autosave.is_slot_path(path, autosave_directory) else path


func _unhandled_key_input(event: InputEvent) -> void:
	# Platforms without a native global menu can open these optional document
	# commands on demand; do not draw a second persistent menu over the artwork.
	if _bar == null and event is InputEventKey and event.pressed and not event.echo and event.alt_pressed and not event.ctrl_pressed and not event.meta_pressed and not event.shift_pressed:
		var popup: PopupMenu = _menu if event.keycode == KEY_F else (_options_menu if event.keycode == KEY_U else null)
		if popup != null and _can_request.call():
			popup.popup()
			get_viewport().set_input_as_handled()
			return
	if not event is InputEventKey or not event.pressed or event.echo or not (event.ctrl_pressed or event.meta_pressed) or event.alt_pressed or event.shift_pressed:
		return
	if _bar != null and (OS.get_name() != "macOS" or event.meta_pressed):
		return  # The menu already owns this platform's accelerator.
	if event.keycode in [KEY_O, KEY_S]:
		_request(SLOT_OPEN if event.keycode == KEY_O else SLOT_SAVE)
		get_viewport().set_input_as_handled()


func _request(command: int) -> void:
	if is_choosing_file() or _menu.get_item_index(command) < 0 or not _can_request.call():
		return
	if command in [SLOT_OPEN, SLOT_SAVE]:
		slots_requested.emit(command == SLOT_SAVE)
		return
	if command == SAVE and not document_path.is_empty():
		file_requested.emit(SAVE, document_path)
		return
	_pending = command
	var opening := command in [OPEN, OPEN_AUTOSAVE]
	var title := "開啟自動存檔" if command == OPEN_AUTOSAVE else ("開啟舊檔" if opening else "另存新檔")
	var directory := OS.get_system_dir(OS.SYSTEM_DIR_DOCUMENTS) if document_path.is_empty() else document_path.get_base_dir()
	var filename := "" if document_path.is_empty() else document_path.get_file()
	if command == OPEN_AUTOSAVE:
		directory = ProjectSettings.globalize_path(autosave_directory)
		if not DirAccess.dir_exists_absolute(directory):
			_pending = 0
			OS.alert("目前沒有自動存檔。", title)
			return
		filename = ""
	if _use_native and DisplayServer.has_feature(DisplayServer.FEATURE_NATIVE_DIALOG_FILE):
		var mode := DisplayServer.FILE_DIALOG_MODE_OPEN_FILE if opening else DisplayServer.FILE_DIALOG_MODE_SAVE_FILE
		var result := DisplayServer.file_dialog_show(title, directory, filename, false, mode, PackedStringArray([FILTER]), _native_result, get_window().get_window_id())
		if result != OK:
			_pending = 0
			OS.alert(error_string(result), title)
		return
	_chooser.file_mode = FileDialog.FILE_MODE_OPEN_FILE if opening else FileDialog.FILE_MODE_SAVE_FILE
	_chooser.title = title
	if DirAccess.dir_exists_absolute(directory):
		_chooser.current_dir = directory
	_chooser.current_file = filename
	_chooser.popup_centered_ratio(0.6)


func _native_result(accepted: bool, paths: PackedStringArray, _filter_index: int) -> void:
	# Opening a campaign replaces the scene and its menu. Leave the native
	# panel's completion callback before it can trigger that replacement.
	_selected.call_deferred(paths[0] if accepted and not paths.is_empty() else "")


func _selected(path: String) -> void:
	var command := _pending
	_pending = 0
	if command != 0 and not path.is_empty():
		file_requested.emit(command, path)
