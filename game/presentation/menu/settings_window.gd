extends CanvasLayer
## The original campaign settings windows share their frame and radio controls.

signal accepted(choices: Array[int])

const Bitmaps = preload("res://scripts/original/bitmap_data.gd")
const Surface = preload("res://scripts/original/software_surface.gd")
const Preferences = preload("res://presentation/game_preferences.gd")

var active: bool:
	get: return _root.visible

var _root := Control.new()
var _font: OriginalFont
var _art := Bitmaps.new()
var _metadata: Dictionary
var _graphics: Dictionary
var _frame: ImageTexture
var _captions: Dictionary
var _choices: Array[int] = []
var _controls: Array[Dictionary] = []
var _cursor := -1
var _pressed := -1
var _locked_group := -1
var _confirm: int
var _cancel: int
var _source: String
var _surface: Surface
var _base_words: PackedByteArray


func setup(font: OriginalFont, source: String) -> void:
	layer = 46
	_font = font
	_source = source
	_root.mouse_filter = Control.MOUSE_FILTER_STOP
	_root.focus_mode = Control.FOCUS_ALL
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.draw.connect(_draw_panel)
	_root.gui_input.connect(_on_input)
	get_viewport().size_changed.connect(_cancel_press)
	add_child(_root)
	_root.hide()


func open(choices: Array[int], locked_group := -1) -> Error:
	if _metadata.is_empty():
		var error := _load_panel()
		if error != OK:
			return error
	_choices.assign(choices)
	_locked_group = locked_group
	_cursor = _confirm
	_pressed = -1
	_root.show()
	_root.grab_focus()
	_repaint()
	return OK


func _load_panel() -> Error:
	var source: Variant = JSON.parse_string(FileAccess.get_file_as_string(_source))
	if not source is Dictionary:
		return ERR_FILE_CORRUPT
	var error := _art.load_bundle()
	if error != OK:
		return error
	_metadata = source
	for control: Dictionary in _metadata["controls"]:
		var p: Array = control["position"]
		var index := _controls.size()
		var position := Vector2i(int(p[0]), int(p[1]))
		var kind: String = control["kind"]
		var row := {"kind": kind, "graphic": int(control.get("graphic", 0)),
			"group": int(control.get("group", -1)), "value": int(control.get("value", -1))}
		_controls.append(row)
		if not control.has("caption"):
			var graphic_size: Vector2i = _graphic(row["graphic"])["size"]
			row["rect"] = Rect2i(position, Vector2i(graphic_size.x / 4, graphic_size.y))
			continue
		var size: Array = control["size"]
		var caption := String(control["caption"]).hex_decode()
		row["rect"] = Rect2i(position, Vector2i(int(size[0]), int(size[1])))
		if kind == "label":
			_captions[index] = ImageTexture.create_from_image(_font.render(caption, 24, 7, 10))
		else:
			var styles := [7, 7, 7, 15] if kind == "choice" else [13, 7, 7, 15]
			var outlines := [-1, -1, -1, -1] if kind == "choice" else [0, 12, 12, 0] if kind == "confirm" else [0, 21, 21, 0]
			for frame in 4:
				_captions[Vector2i(index, frame)] = ImageTexture.create_from_image(_font.render(caption, 24, styles[frame], outlines[frame]))
			if kind == "confirm":
				_confirm = index
			elif kind == "cancel":
				_cancel = index
	_captions[-1] = ImageTexture.create_from_image(_font.render(String(_metadata["title"]).hex_decode(), 24, 14, 10))
	var size := _panel_size()
	_surface = Surface.new(size)
	var picture := _graphic(116)
	var region := Rect2i((int(picture["size"].x) - size.x) / 2, 0, size.x, size.y)
	_stamp(116, region, Vector2i.ZERO)
	_border()
	_strip([144, 145, 146], Vector2i(13, 12), 184)
	_base_words = _surface.words
	return OK


func _repaint() -> void:
	var size := _panel_size()
	OriginalImage.restore_rgb555(_surface, _base_words)
	for i in _controls.size():
		var row: Dictionary = _controls[i]
		var rect: Rect2i = row["rect"]
		if row["kind"] == "label":
			_strip([131, 132, 133], rect.position, rect.size.x)
		elif row["kind"] == "choice":
			_strip([118, 119, 120], rect.position, rect.size.x, _control_frame(i), 4)
		else:
			_stamp(row["graphic"], Rect2i(rect.size.x * _control_frame(i), 0, rect.size.x, rect.size.y), rect.position)
	var rgb := Image.create_from_data(size.x, size.y, false, Image.FORMAT_RGB8, _surface.to_rgb8())
	if _frame == null:
		_frame = ImageTexture.create_from_image(rgb)
	else:
		_frame.update(rgb)
	_root.queue_redraw()


func _control_frame(index: int) -> int:
	var control: Dictionary = _controls[index]
	var selected: bool = control["kind"] == "choice" and _choices[control["group"]] == control["value"]
	return 3 if _disabled(index) else 2 if _pressed == index or selected else int(_cursor == index)


func _draw_panel() -> void:
	if _frame == null:
		return
	var origin := _origin()
	_root.draw_texture(_frame, Vector2(origin))
	var title: Texture2D = _captions[-1]
	_root.draw_texture(title, Vector2(origin + Vector2i(13, 12) + Vector2i((184 - title.get_width()) / 2, 12)))
	for i in _controls.size():
		var row: Dictionary = _controls[i]
		var rect: Rect2i = row["rect"]
		var key: Variant = i if row["kind"] == "label" else Vector2i(i, _control_frame(i))
		var label: Texture2D = _captions.get(key)
		if label == null:
			continue
		var offset := (rect.size - Vector2i(label.get_size())) / 2
		if row["kind"] == "label":
			offset.x = 8
		elif _pressed == i:
			offset += Vector2i(2, 2)
		_root.draw_texture(label, Vector2(origin + rect.position + offset))


func _border() -> void:
	var frame: Array = _metadata["border"]
	var size := _panel_size()
	var tl := _graphic(int(frame[0]))
	var tr := _graphic(int(frame[2]))
	var bl := _graphic(int(frame[6]))
	var br := _graphic(int(frame[8]))
	_tile(int(frame[1]), Rect2i(tl["size"].x, 0, size.x - tl["size"].x - tr["size"].x, _graphic(int(frame[1]))["size"].y))
	_tile(int(frame[7]), Rect2i(bl["size"].x, size.y - _graphic(int(frame[7]))["size"].y, size.x - bl["size"].x - br["size"].x, _graphic(int(frame[7]))["size"].y))
	_tile(int(frame[3]), Rect2i(0, tl["size"].y, _graphic(int(frame[3]))["size"].x, size.y - tl["size"].y - bl["size"].y))
	var edge: Vector2i = _graphic(int(frame[5]))["size"]
	_tile(int(frame[5]), Rect2i(size.x - edge.x, tr["size"].y, edge.x, size.y - tr["size"].y - br["size"].y))
	_stamp(int(frame[0]), Rect2i(Vector2i.ZERO, tl["size"]), Vector2i.ZERO)
	_stamp(int(frame[2]), Rect2i(Vector2i.ZERO, tr["size"]), Vector2i(size.x - tr["size"].x, 0))
	_stamp(int(frame[6]), Rect2i(Vector2i.ZERO, bl["size"]), Vector2i(0, size.y - bl["size"].y))
	_stamp(int(frame[8]), Rect2i(Vector2i.ZERO, br["size"]), size - (br["size"] as Vector2i))


func _tile(id: int, rect: Rect2i) -> void:
	var piece: Vector2i = _graphic(id)["size"]
	for y in range(rect.position.y, rect.end.y, piece.y):
		for x in range(rect.position.x, rect.end.x, piece.x):
			var at := Vector2i(x, y)
			_stamp(id, Rect2i(Vector2i.ZERO, piece.min(rect.end - at)), at)


func _strip(ids: Array, at: Vector2i, width: int, frame := 0, columns := 1) -> void:
	var left: Vector2i = _graphic(ids[0])["size"]
	var middle: Vector2i = _graphic(ids[1])["size"]
	var right: Vector2i = _graphic(ids[2])["size"]
	left.x /= columns
	middle.x /= columns
	right.x /= columns
	_stamp(ids[0], Rect2i(Vector2i(left.x * frame, 0), left), at)
	for x in range(left.x, width - right.x, middle.x):
		var count := mini(middle.x, width - right.x - x)
		_stamp(ids[1], Rect2i(middle.x * frame, 0, count, middle.y), at + Vector2i(x, 0))
	_stamp(ids[2], Rect2i(Vector2i(right.x * frame, 0), right), at + Vector2i(width - right.x, 0))


func _stamp(id: int, region: Rect2i, at: Vector2i) -> void:
	var source := _graphic(id)
	var stride: int = source["stride"]
	var offset := region.position.y * stride + region.position.x
	var pixels: PackedByteArray = source["pixels"].slice(offset, offset + stride * (region.size.y - 1) + region.size.x)
	_surface.blit_native(pixels, stride, region.size, source["palette"], at, 0x40, 0, false, false)


func _graphic(id: int) -> Dictionary:
	if not _graphics.has(id):
		var reference := _art.resource_ref(id)
		var source := _art.read_indexed_image(reference["member"], reference["image_index"])
		source["palette"] = _art.palette_quads(reference["member"], reference["palette_index"])
		source["size"] = Vector2i(source["width"], source["height"])
		_graphics[id] = source
	return _graphics[id]


func _notification(what: int) -> void:
	if what in [NOTIFICATION_WM_WINDOW_FOCUS_OUT, NOTIFICATION_WM_MOUSE_EXIT, NOTIFICATION_PAUSED]:
		_cancel_press()


func _cancel_press() -> void:
	if _pressed != -1:
		_pressed = -1
		if active:
			_repaint()


func _on_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		if not _root.get_rect().has_point(event.position):
			_cancel_press()
		var hovered := _at(Vector2i(event.position) - _origin())
		if hovered != _cursor:
			_cursor = hovered
			_repaint()
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		var index := _at(Vector2i(event.position) - _origin())
		if event.is_canceled():
			_pressed = -1
		elif event.pressed:
			_pressed = index
		elif index >= 0 and index == _pressed:
			_activate(index)
		else:
			_pressed = -1
		if active:
			_repaint()
	elif event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_ESCAPE:
			_activate(_cancel)
		elif event.keycode in [KEY_ENTER, KEY_KP_ENTER, KEY_SPACE]:
			_activate(_confirm if _cursor < 0 else _cursor)
			if active:
				_repaint()
		elif event.keycode in [KEY_TAB, KEY_LEFT, KEY_RIGHT, KEY_UP, KEY_DOWN]:
			var direction := -1 if event.shift_pressed or event.keycode in [KEY_LEFT, KEY_UP] else 1
			_cursor = posmod(_cursor + direction, _controls.size())
			while _disabled(_cursor):
				_cursor = posmod(_cursor + direction, _controls.size())
			_repaint()
	_root.accept_event()


func _at(at: Vector2i) -> int:
	for i in _controls.size():
		if not _disabled(i) and (_controls[i]["rect"] as Rect2i).has_point(at):
			return i
	return -1


func _activate(index: int) -> void:
	_pressed = -1
	var choice: Dictionary = _controls[index]
	if choice["kind"] == "choice":
		_choices[choice["group"]] = choice["value"]
		if _metadata["preview_music"] and choice["group"] == Preferences.Setting.MUSIC:
			_preview_music(choice["value"])
		return
	_root.hide()
	if _metadata["preview_music"]:
		_preview_music(Preferences.value(Preferences.Setting.MUSIC))
	if index == _confirm:
		accepted.emit(_choices.duplicate())


func _preview_music(value: int) -> void:
	AudioServer.set_bus_mute(AudioServer.get_bus_index(Preferences.MUSIC_BUS), value == 0)


func _disabled(index: int) -> bool:
	var control: Dictionary = _controls[index]
	return control["kind"] == "label" or (_locked_group >= 0 and control["group"] == _locked_group)


func _panel_size() -> Vector2i:
	return Vector2i(int(_metadata["size"][0]), int(_metadata["size"][1]))


func _origin() -> Vector2i:
	var shift := floori((_root.size.x - 1024) * 0.5)
	return Vector2i(int(_metadata["origin"][0]) + shift, int(_metadata["origin"][1]))
