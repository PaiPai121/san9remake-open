extends CanvasLayer
## Original Information, Function, and Help menus above the campaign map.

signal command_selected(command: int)

const Art = preload("res://presentation/menu/menu_art.gd")
const DESCRIPTOR := "res://assets/original/art/hud-menus.json"
const MENU_NAMES := {1000: "information", 1001: "function", 1002: "help"}
const HELP_ART := [165, 166, 167]
const CONTEXT_INFO := -2
const CONTEXT_PROCEED := 11008
const COMPANION_SETTINGS := 11039
const EDIT_OFFICERS := 11060
const EDIT_CORPS := 11062
const BUILDING_EDITORS := {11061: &"city", 11063: &"facility", 11064: &"obstacle"}
const EDITOR_ROWS := [
	{"command": EDIT_OFFICERS, "caption": "bd73bfe8aa5ab14e", "help": 8547},
	{"command": EDIT_CORPS, "caption": "bd73bfe8ad78b9ce", "help": 8548},
	{"command": 11061, "caption": "bd73bfe8b3a3a5ab", "help": 8549},
	{"command": 11063, "caption": "bd73bfe8b35dac49", "help": 8550},
	{"command": 11064, "caption": "bd73bfe8bbd9c3aaaaab", "help": 8551},
]
const COMPANION_ROW := {"command": COMPANION_SETTINGS, "caption": "c075a4c6a6f1ab51",
	"help_text": "bdd5bee3a7d6b1b6c1e4a142a7e5b671b1b4afc1bb50bed4a7d0b357ab68a14300"}

var active: bool:
	get: return _root.visible

var _root := Control.new()
var _art := Art.new()
var _text: San9TextData
var _font: OriginalFont
var _metadata: Dictionary
var _menus: Dictionary
var _menu: Dictionary
var _context_parent := {}
var _cursor := -1
var _pressed := -1
var _pointer_down := false
var _held_key := KEY_NONE
var _enabled := Callable()


func setup(font: OriginalFont, can_select: Callable, messages: San9TextData) -> void:
	_text = messages
	get_viewport().size_changed.connect(_cancel_pointer)
	layer = 16
	_font = font
	_enabled = can_select
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_STOP
	_root.focus_mode = Control.FOCUS_ALL
	_root.draw.connect(_draw)
	_root.resized.connect(_reposition)
	_root.gui_input.connect(_input_menu)
	add_child(_root)
	_root.hide()


func open(button: int, restricted: bool, observing := false) -> Error:
	var error := _ensure_resources()
	if error != OK:
		return error
	_context_parent.clear()
	var name: String = "function_restricted" if button == 1001 and restricted else MENU_NAMES[button]
	if button == 1001 and observing:
		name = "function_observer"
	if not _menus.has(name):
		var layout: Dictionary = _metadata["menus"][name].duplicate(true)
		if name == "function":
			for i in EDITOR_ROWS.size():
				layout["rows"].insert(2 + i, EDITOR_ROWS[i])
		if button == 1001 and name != "function_observer":
			layout["rows"].append(COMPANION_ROW)
		_menus[name] = _build_menu(layout)
	var placed: Dictionary = _menus[name].duplicate()
	placed["right_aligned"] = true
	_present(placed)
	return OK


func open_context(point: Vector2, rows: Array[Dictionary], restricted: bool) -> Error:
	var error := _ensure_resources()
	if error != OK:
		return error
	_context_parent.clear()
	var at := Vector2i(point) - Vector2i(18, 18)
	if rows.is_empty():
		rows = [
			{"command": CONTEXT_PROCEED, "caption": "b669a6e6", "help": 8253, "graphics": [6001, 6002, 6003]},
			{"graphic": 6025, "inset": -4, "gap": 4},
			{"command": 11012 if restricted else CONTEXT_INFO, "caption": "a2dea2d9b35da977" if restricted else "b1a1b3f8",
				"help": 8552 if restricted else 8261, "graphics": [6004, 6005, 6006]},
		]
		rows.append_array(_metadata["menus"]["function"]["rows"].slice(0, 2))
	var layout := {"origin": [at.x, at.y], "rows": rows, "padding": [16, 16],
		"border": _metadata["menus"]["information"]["border"]}
	_present(_build_menu(layout))
	return OK


func _ensure_resources() -> Error:
	if _metadata.is_empty():
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(DESCRIPTOR))
		if not parsed is Dictionary:
			return ERR_FILE_CORRUPT
		var error := _art.bitmaps.load_bundle()
		if error != OK:
			return error
		_metadata = parsed
	return OK


func _present(menu: Dictionary) -> void:
	_menu = menu
	_reposition()
	_cursor = _row_at(_root.get_local_mouse_position())
	_cancel_press()
	_root.show()
	_root.grab_focus()
	_root.queue_redraw()


func message(id: int) -> PackedByteArray:
	return _text.literal_message(id)["display_bytes"]


func _build_menu(layout: Dictionary) -> Dictionary:
	var width := 0
	for record: Dictionary in layout["rows"]:
		if record.has("caption"):
			width = maxi(width, String(record["caption"]).length() / 2 * 8 + 8)
	var skin: Dictionary = _metadata["button"]
	var padding := _point(layout["padding"])
	var rows: Array[Dictionary] = []
	var dividers: Array[Dictionary] = []
	var y := padding.y
	for record: Dictionary in layout["rows"]:
		if record.has("graphic"):
			var part := _art.graphic(int(record["graphic"]))
			var x := int(record["inset"])
			var gap := int(record["gap"])
			var span := (width + absi(x) * 2) / part.get_width() * part.get_width()
			var strip := Image.create_empty(span, part.get_height(), false, Image.FORMAT_RGBA8)
			Art.tile(strip, part, Rect2i(0, 0, span, part.get_height()))
			dividers.append({"part": strip, "at": Vector2i(padding.x + x, y + gap)})
			y += part.get_height() + gap * 2
			continue
		var height := int(skin["height"])
		var caption := String(record["caption"]).hex_decode()
		var rect := Rect2i(padding.x, y, width, height)
		var help := String(record["help_text"]).hex_decode() if record.has("help_text") else message(int(record["help"]))
		var row_skin := skin
		if record.has("graphics"):
			row_skin = skin.duplicate()
			row_skin["graphics"] = record["graphics"]
		rows.append({"command": int(record["command"]), "rect": rect,
			"skin": row_skin, "caption": caption, "help": help, "frames": {},
			"enabled": record.get("enabled", true)})
		y += height
	var size := Vector2i(width + padding.x * 2, y + padding.y)
	var frame := _art.frame(layout["border"], size) if layout.has("border") else Image.create_empty(size.x, size.y, false, Image.FORMAT_RGBA8)
	for divider: Dictionary in dividers:
		var strip: Image = divider["part"]
		frame.blit_rect_mask(strip, strip, Rect2i(Vector2i.ZERO, strip.get_size()), divider["at"])
	return {"anchor": _point(layout["origin"]), "frame": ImageTexture.create_from_image(frame), "rows": rows}


# Each menu owns its textures. Only rasterize states the player actually sees.
func _button_frame(row: Dictionary, state: int) -> ImageTexture:
	var frames: Dictionary = row["frames"]
	if frames.has(state):
		return frames[state]
	var skin: Dictionary = row["skin"]
	var size: Vector2i = row["rect"].size
	var font_size: int = OriginalFont.SIZES[int(skin["font"])]
	var ordinal := (int(skin["frame_map"]) >> (state * 4)) & 15
	var image := _art.strip(skin["graphics"], size.x, ordinal, int(skin["columns"]))
	var label := _font.render(row["caption"], font_size, int(skin["styles"][state]), int(skin["outlines"][state]))
	var offset := (size - label.get_size()) / 2
	if state == 2:
		offset += _point(skin["pressed_offset"])
	image.blend_rect(label, Rect2i(Vector2i.ZERO, label.get_size()), offset)
	frames[state] = ImageTexture.create_from_image(image)
	return frames[state]


func _help_frame(row: Dictionary, enabled: bool) -> ImageTexture:
	var key := "help_enabled" if enabled else "help_disabled"
	if row.has(key):
		return row[key]
	var raw: PackedByteArray = row["help"]
	var line := raw.slice(0, raw.size() - 1)
	var width := _font.measure(line, 16) + 8 + _art.graphic(HELP_ART[0]).get_width() + _art.graphic(HELP_ART[2]).get_width()
	var image := _art.strip(HELP_ART, width)
	var label := _font.render(line, 16, 7 if enabled else 2, 0)
	image.blend_rect(label, Rect2i(Vector2i.ZERO, label.get_size()), (image.get_size() - label.get_size()) / 2)
	row[key] = ImageTexture.create_from_image(image)
	return row[key]


func _draw() -> void:
	if not _context_parent.is_empty():
		_draw_menu(_context_parent, -1, -1)
	_draw_menu(_menu, _cursor, _pressed)


func _draw_menu(menu: Dictionary, cursor: int, pressed: int) -> void:
	var origin: Vector2i = menu["origin"]
	_root.draw_texture(menu["frame"], origin)
	var rows: Array = menu["rows"]
	for index in rows.size():
		var row: Dictionary = rows[index]
		var enabled := _row_enabled(row)
		var frame := 4 if not enabled else 2 if index == pressed and index == cursor else int(index == cursor)
		_root.draw_texture(_button_frame(row, frame), origin + (row["rect"] as Rect2i).position)
		if cursor == index:
			var help := _help_frame(row, enabled)
			_root.draw_texture(help, Vector2((_root.size.x - help.get_width()) / 2, 736))


func dismiss() -> void:
	_context_parent = {}
	_root.hide()


func _cancel_press() -> void:
	_pressed = -1
	_pointer_down = false
	_held_key = KEY_NONE


func _input_menu(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		if _pointer_down and not Rect2(Vector2.ZERO, _root.size).has_point(event.position):
			_cancel_press()
		_cursor = _row_at(event.position)
	elif event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_LEFT:
			_cursor = _row_at(event.position)
			if event.is_canceled() or not Rect2(Vector2.ZERO, _root.size).has_point(event.position):
				_cancel_press()
			elif event.pressed:
				_held_key = KEY_NONE
				_pointer_down = true
				_pressed = _cursor
			elif _pointer_down:
				_pointer_down = false
				if _cursor == _pressed and _cursor >= 0:
					_select(_cursor)
				elif not Rect2(Vector2(_menu["origin"]), (_menu["frame"] as Texture2D).get_size()).has_point(event.position):
					_close_level()
				_pressed = -1
	elif event is InputEventKey:
		if event.pressed and event.keycode in [KEY_UP, KEY_DOWN]:
			var last: int = _menu["rows"].size() - 1
			_cursor = clampi(_cursor + 1, 0, last) if event.keycode == KEY_DOWN else last if _cursor < 0 else maxi(_cursor - 1, 0)
		elif event.keycode in [KEY_ENTER, KEY_KP_ENTER, KEY_ESCAPE]:
			_root.accept_event()
			if event.is_canceled():
				_cancel_press()
			elif event.pressed and not event.echo:
				_pointer_down = false
				_held_key = event.keycode
				_pressed = -1 if event.keycode == KEY_ESCAPE else _cursor
			elif not event.pressed and _held_key == event.keycode:
				var same_row := _cursor >= 0 and _cursor == _pressed
				_cancel_press()
				if event.keycode == KEY_ESCAPE:
					_close_level()
				elif same_row:
					_select(_cursor)
	_root.queue_redraw()


func _cancel_pointer() -> void:
	if active and _held_key == KEY_NONE:
		_cursor = -1
		_cancel_press()
		_root.queue_redraw()


func _notification(what: int) -> void:
	if what in [NOTIFICATION_WM_WINDOW_FOCUS_OUT, NOTIFICATION_PAUSED]:
		_held_key = KEY_NONE
		_cancel_pointer()
	elif what == NOTIFICATION_WM_MOUSE_EXIT:
		_cancel_pointer()


func _select(index: int) -> void:
	var row: Dictionary = _menu["rows"][index]
	if not _row_enabled(row):
		return
	var command: int = row["command"]
	if command == CONTEXT_INFO:
		_open_context_information(row["rect"])
	else:
		_root.hide()
		command_selected.emit(command)


func _row_enabled(row: Dictionary) -> bool:
	var command: int = row["command"]
	return row["enabled"] and (command == CONTEXT_INFO or (command >= 11040 and command <= 11053) or _enabled.call(command))


func _open_context_information(rect: Rect2i) -> void:
	var rows: Array = _metadata["menus"]["information"]["rows"]
	var menu := _build_menu({"rows": rows, "origin": [0, 0], "padding": [0, 0]})
	menu["parent_row"] = rect
	_context_parent = _menu
	_present(menu)


func _reposition() -> void:
	if _menu.is_empty():
		return
	# Resolve the original HUD anchor against the current canvas before clipping.
	# A map context menu stays at its click point, even on a wider canvas.
	var base := _menu if _context_parent.is_empty() else _context_parent
	var limits: Array = _metadata["bounds"]
	var anchor: Vector2i = base["anchor"]
	if base.get("right_aligned", false):
		anchor.x += int(_root.size.x) - int(limits[2])
	var end := Vector2i(int(_root.size.x), limits[3])
	var extent := Vector2i((base["frame"] as Texture2D).get_size())
	anchor = anchor.clamp(Vector2i(limits[0], limits[1]), end - extent)
	base["origin"] = anchor
	_root.queue_redraw()
	if _context_parent.is_empty():
		return
	var rect: Rect2i = _menu["parent_row"]
	var bounds := Rect2i(Vector2i.ZERO, end)
	var size := Vector2i((_menu["frame"] as Texture2D).get_size())
	var button := Rect2i(anchor + rect.position, rect.size)
	var options := [Vector2i(button.end.x, button.position.y), button.end - Vector2i(0, size.y),
		button.position - Vector2i(size.x, 0), Vector2i(button.position.x - size.x, button.end.y - size.y)]
	_menu["origin"] = (options[0] as Vector2i).clamp(Vector2i.ZERO, bounds.end - size)
	for point: Vector2i in options:
		if bounds.encloses(Rect2i(point, size)):
			_menu["origin"] = point
			break


func _close_level() -> void:
	if _context_parent.is_empty():
		_root.hide()
	else:
		var parent := _context_parent
		_context_parent = {}
		_present(parent)


func _row_at(point: Vector2) -> int:
	var local := Vector2i(point) - (_menu["origin"] as Vector2i)
	var rows: Array = _menu["rows"]
	for index in rows.size():
		if (rows[index]["rect"] as Rect2i).has_point(local):
			return index
	return -1


static func _point(row: Array) -> Vector2i:
	return Vector2i(int(row[0]), int(row[1]))
