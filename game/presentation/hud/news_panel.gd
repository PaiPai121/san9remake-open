extends CanvasLayer
## Original ten-row execution news panel. The execution host filters and
## supplies the frozen report, force colour and square at the event time.

signal location_selected(square: Vector2i)
signal stop_requested
signal slide_finished

const NewsText = preload("res://presentation/hud/news_text.gd")
const WindowPlayback := preload("res://presentation/desktop_window.gd")
const CampaignButton := preload("res://presentation/hud/campaign_button.gd")
const PersonnelTasks := preload("res://presentation/hud/personnel_task_panel.gd")
const GamePreferences = preload("res://presentation/game_preferences.gd")
const DIR := "res://imported/hud/"
const ORIGIN := Vector2i(34, 585)
const ROW_SIZE := Vector2i(376, 16)
const STOP_POSITION := Vector2(600, 10)
const TASK_POSITION := Vector2(738, 610)
const SLIDE_DISTANCE := 214
const SLIDE_DURATION_MS := 500
const SLIDE_POLL_MS := 100

var _font: OriginalFont
var _glyph_textures: Dictionary[Vector3i, Texture2D] = {}
var _root := Control.new()
var _stop_button := CampaignButton.new()
var _report_target := Control.new()
var personnel_tasks := PersonnelTasks.new()
var _marker_root := Control.new()
var _sound := AudioStreamPlayer.new()
var _panels: Array[Texture2D] = []
var _lines: Array[Texture2D] = []
var _markers: Array[Texture2D] = []
var _progress_background: Texture2D
var _progress_fill: Texture2D
var _progress_width := 0
var _slide_offset := 0
var _slide_direction := 0
var _slide_elapsed_ms := 0.0
var _progress_allows_stop := true
var _stop_available := false
var _execution_paused := false
var _colors: Array = []
var _rows: Array[Dictionary] = []
var _next := 0
var _hover := -1
var _pressed := -1
var _marker_events: Array[Dictionary] = []
var _map_pixels := Vector2i.ZERO
var _map_width := 0


func setup(font: OriginalFont, map_width: int, map_pixels: Vector2i) -> void:
	_font = font
	_map_width = map_width
	_map_pixels = map_pixels
	layer = 2
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.draw.connect(_draw_panel)
	add_child(_root)
	_stop_button.command = 1003
	_stop_button.position = STOP_POSITION
	_stop_button.focus_mode = Control.FOCUS_NONE
	_stop_button.disabled = true
	_stop_button.toggle_mode = true
	_stop_button.activated.connect(func(_position: Vector2) -> void: stop_requested.emit())
	_root.add_child(_stop_button)
	_report_target.position = ORIGIN
	_report_target.size = Vector2(ROW_SIZE.x, 0)
	_report_target.mouse_exited.connect(func() -> void:
		_hover = -1
		_root.queue_redraw())
	_report_target.gui_input.connect(_report_input)
	_report_target.hide()
	_root.add_child(_report_target)
	_root.add_child(personnel_tasks)
	personnel_tasks.position = TASK_POSITION
	_root.resized.connect(func() -> void:
		personnel_tasks.position.x = TASK_POSITION.x + _root.size.x - 1024
		_root.queue_redraw())
	personnel_tasks.position.x = TASK_POSITION.x + _root.size.x - 1024
	personnel_tasks.location_selected.connect(location_selected.emit)
	_marker_root.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_marker_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_marker_root.draw.connect(_draw_markers)
	add_child(_marker_root)
	_sound.bus = GamePreferences.EFFECTS_BUS
	add_child(_sound)
	_sound.max_polyphony = 3
	for index in [131, 132]:
		_panels.append(_texture("news_panel_%d.png" % index))
	for index in 3:
		_lines.append(_texture("news_line_%d.png" % index))
	for index in 5:
		_markers.append(_texture("news_marker_%d.png" % index))
	_progress_background = _texture("news_progress_background.png")
	_progress_fill = _texture("news_progress_fill.png")
	var stop_textures: Array[Texture2D] = []
	for index in 8:
		stop_textures.append(_texture("news_stop_%d.png" % index))
	_stop_button.set_art_frames(stop_textures)
	var minimap: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(DIR + "hud.json"))["minimap"]
	_colors = minimap["force_colors"]
	_marker_root.offset_left = minimap["position"][0] - 1024
	_marker_root.offset_top = minimap["position"][1]
	_marker_root.size = Vector2(minimap["size"][0], minimap["size"][1])
	personnel_tasks.setup(_font, _colors)
	_sound.stream = AudioStreamWAV.load_from_buffer(FileAccess.get_file_as_bytes(DIR + "news.wav"))
	_root.hide()


func can_present(text: PackedByteArray) -> bool:
	return _valid_glyphs(NewsText.glyphs(text))


func _valid_glyphs(glyphs: Array[Dictionary]) -> bool:
	if glyphs.is_empty() or _sound.stream == null:
		return false
	for glyph: Dictionary in glyphs:
		if (int(glyph["flags"]) & 0x2000) != 0:
			return false
	return true


func present(text: PackedByteArray, color_index: int, square: Vector2i) -> bool:
	var glyphs := NewsText.glyphs(text)
	if not _valid_glyphs(glyphs):
		return false
	var height := 12
	for glyph: Dictionary in glyphs:
		height = maxi(height, int(glyph["position"].y) + 12)
		var raw: PackedByteArray = glyph["bytes"]
		var code := raw[0] if raw.size() == 1 else (raw[0] << 8) | raw[1]
		var textures: Array[Texture2D] = []
		for flag in 2:
			var source_flags: int = glyph["flags"]
			var style: int = glyph["style"] if (source_flags & 0x40) != 0 else (7 if flag == 0 else 6)
			var outline := (0 if flag == 0 else 5) if (source_flags & 0x20) == 0 else (((source_flags >> 8) & 31) if (source_flags & 0x4000) != 0 else -1)
			var key := Vector3i(code, style, outline)
			if not _glyph_textures.has(key):
				if _glyph_textures.size() >= 512:
					_glyph_textures.clear()
				_glyph_textures[key] = ImageTexture.create_from_image(_font.render(raw, 12, style, outline))
			textures.append(_glyph_textures[key])
		glyph["textures"] = textures
		glyph["pad"] = [1 if textures[0].get_height() > 12 else 0, 1 if textures[1].get_height() > 12 else 0]
	if not _root.visible:
		open_panel()
	for row: Dictionary in _rows:
		row["y"] = int(row["y"]) - 16
	var item := {"slot": _next, "y": ORIGIN.y + 144, "square": square,
		"color": color_index, "glyphs": glyphs, "text_y": (16 - height) / 2}
	var replaced := false
	for index in _rows.size():
		if int(_rows[index]["slot"]) == _next:
			_rows[index] = item
			replaced = true
			break
	if not replaced:
		_rows.append(item)
	_next = (_next + 1) % 10
	_pressed = -1
	_refresh_report_target()
	flash_location(square)
	_sound.play()
	_root.queue_redraw()
	return true


func flash_location(square: Vector2i) -> void:
	_marker_events.append({"square": square, "elapsed": 0.0, "start_frame": Engine.get_process_frames()})
	_marker_root.queue_redraw()


func fade_map_audio(volume_db: float, covered: bool) -> void:
	_sound.volume_db = volume_db
	if covered:
		_sound.stop()


## Immediate endpoint for a restored campaign or the first report on its own.
func open_panel() -> void:
	_slide_direction = 0
	_slide_offset = 0
	_reset()
	personnel_tasks.position.y = TASK_POSITION.y
	personnel_tasks.clear_orders()
	_stop_button.show()
	_root.show()
	_root.queue_redraw()


func close_panel() -> void:
	_slide_direction = 0
	_slide_offset = 0
	_root.hide()
	_reset()
	personnel_tasks.clear_orders()


func is_sliding() -> bool:
	return _slide_direction != 0


func slide_open() -> void:
	open_panel()
	_slide_offset = SLIDE_DISTANCE
	personnel_tasks.position.y = TASK_POSITION.y + _slide_offset
	_slide_direction = -1
	_slide_elapsed_ms = 0.0
	_refresh_stop()


func slide_closed() -> void:
	_slide_direction = 1
	_slide_elapsed_ms = 0.0
	_stop_button.hide()
	_reset()
	personnel_tasks.clear_orders()


func advance_slide(delta: float) -> void:
	_slide_elapsed_ms += delta * 1000.0
	var elapsed := floori(_slide_elapsed_ms)
	if elapsed < SLIDE_POLL_MS:
		return
	_slide_elapsed_ms -= elapsed
	var distance := SLIDE_DISTANCE * elapsed / SLIDE_DURATION_MS
	_slide_offset = clampi(_slide_offset + distance * _slide_direction, 0, SLIDE_DISTANCE)
	personnel_tasks.position.y = TASK_POSITION.y + _slide_offset
	_root.queue_redraw()
	if _slide_offset != (0 if _slide_direction < 0 else SLIDE_DISTANCE):
		return
	if _slide_direction > 0:
		close_panel()
	else:
		_slide_direction = 0
		_refresh_stop()
	slide_finished.emit()


func set_progress(completed: int, total: int) -> void:
	var denominator := maxi(total, 1)
	_progress_width = 304 * mini(maxi(completed, 0), denominator) / denominator
	_progress_allows_stop = completed > 0 and completed < denominator
	_refresh_stop()
	_root.queue_redraw()


func set_stop_available(available: bool) -> void:
	_stop_available = available
	_refresh_stop()


func set_execution_paused(paused: bool) -> void:
	_execution_paused = paused
	_stop_button.set_pressed_no_signal(paused)
	_refresh_stop()


func _refresh_stop() -> void:
	var enabled := _stop_available and (_progress_allows_stop or _execution_paused)
	if not enabled:
		_stop_button.cancel_pointer_press()
	_stop_button.disabled = not enabled


func report_checkpoint() -> Dictionary:
	return {"rows": _rows.duplicate(true), "next": _next, "visible": _root.visible,
		"progress": _progress_width, "progress_allows_stop": _progress_allows_stop}


func restore_reports(checkpoint: Dictionary) -> void:
	_reset()
	_rows.assign(checkpoint["rows"])
	_next = checkpoint["next"]
	_progress_width = checkpoint["progress"]
	_progress_allows_stop = checkpoint["progress_allows_stop"]
	_refresh_stop()
	_stop_button.show()
	_root.visible = checkpoint["visible"]
	_refresh_report_target()
	_marker_events.clear()
	_sound.stop()
	_root.queue_redraw()
	_marker_root.queue_redraw()


func _reset() -> void:
	_rows.clear()
	_next = 0
	_progress_width = 0
	# Opening the report panel enables its control before the next progress update.
	_progress_allows_stop = true
	cancel_pointer_presses()
	_refresh_stop()
	_report_target.hide()


func cancel_pointer_presses() -> void:
	_hover = -1
	_pressed = -1
	_stop_button.cancel_pointer_press()
	personnel_tasks.cancel_pointer_presses()
	_root.queue_redraw()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_WINDOW_FOCUS_OUT or what == NOTIFICATION_WM_MOUSE_EXIT:
		cancel_pointer_presses()
	elif what == NOTIFICATION_WM_WINDOW_FOCUS_IN or what == NOTIFICATION_WM_MOUSE_ENTER:
		if _report_target.is_visible_in_tree():
			_refresh_report_target()
			_root.queue_redraw()
		personnel_tasks.queue_redraw()


func _refresh_report_target() -> void:
	var height := _rows.size() * ROW_SIZE.y
	_report_target.position.y = ORIGIN.y + ROW_SIZE.y * 10 - height
	_report_target.size.y = height
	_report_target.visible = height > 0 and GamePreferences.value(GamePreferences.Setting.REPORT) != 0
	_hover = _row_at(Vector2i(_report_target.get_local_mouse_position() + _report_target.position)) if _report_target.visible else -1


func _process(delta: float) -> void:
	if _marker_events.is_empty():
		return
	var frame := Engine.get_process_frames()
	var changed := false
	for index in range(_marker_events.size() - 1, -1, -1):
		var marker := _marker_events[index]
		if marker["start_frame"] == frame:
			continue
		var elapsed: float = marker["elapsed"]
		marker["elapsed"] = elapsed + delta
		if elapsed + delta >= 0.5:
			_marker_events.remove_at(index)
			changed = true
		elif int(elapsed / 0.1) != int((elapsed + delta) / 0.1):
			changed = true
	if changed:
		_marker_root.queue_redraw()


func _draw_panel() -> void:
	var show_report := GamePreferences.value(GamePreferences.Setting.REPORT) != 0
	if show_report:
		_root.draw_texture(_panels[0], Vector2(13, 564 + _slide_offset))
	_root.draw_texture(_panels[1], personnel_tasks.position)
	if _slide_direction > 0:
		return
	_root.draw_texture(_progress_background, Vector2(285, 19))
	if _progress_width > 0:
		var progress_rect := Rect2(0, 0, _progress_width, 16)
		_root.draw_texture_rect_region(_progress_fill, Rect2(285, 19, _progress_width, 16), progress_rect)
	if not show_report:
		return
	for row: Dictionary in _rows:
		var slot: int = row["slot"]
		var point := Vector2i(ORIGIN.x, int(row["y"]))
		var flag := 0 if _hover != slot else (2 if _pressed == slot else 1)
		_root.draw_texture(_lines[flag], Vector2(point))
		var color_index: int = row["color"] + 1
		if color_index > 0 and color_index < _colors.size():
			var c: Array = _colors[color_index]
			_root.draw_rect(Rect2(Vector2(point + Vector2i(2, 2)), Vector2(12, 12)), Color8(8, 8, 8))
			_root.draw_rect(Rect2(Vector2(point + Vector2i(3, 3)), Vector2(10, 10)), Color8(int(c[0]), int(c[1]), int(c[2])))
		for glyph: Dictionary in row["glyphs"]:
			var texture: Texture2D = glyph["textures"][mini(flag, 1)]
			var pad: int = glyph["pad"][mini(flag, 1)]
			var origin: Vector2i = point + Vector2i(0, int(row["text_y"])) + glyph["position"] - Vector2i(pad, pad)
			var area := Rect2i(origin, Vector2i(texture.get_size())).intersection(Rect2i(point, ROW_SIZE))
			if area.has_area():
				_root.draw_texture_rect_region(texture, Rect2(area), Rect2(Rect2i(area.position - origin, area.size)))


func _draw_markers() -> void:
	for marker: Dictionary in _marker_events:
		var square: Vector2i = marker["square"]
		var flat := Vector2i((_map_width - square.y + square.x) * 32, (square.x + square.y) * 16 + 16)
		var frame := mini(4, int(float(marker["elapsed"]) / 0.1))
		var texture := _markers[frame]
		var point := Vector2i(flat.x * int(_marker_root.size.x) / _map_pixels.x, flat.y * int(_marker_root.size.y) / _map_pixels.y) - Vector2i(texture.get_size()) / 2
		_marker_root.draw_texture(texture, Vector2(point))


func _report_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		var next := _row_at(Vector2i(event.position + _report_target.position))
		if next != _hover:
			_hover = next
			_root.queue_redraw()
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		var slot := _row_at(Vector2i(event.position + _report_target.position))
		var activate: bool = not event.pressed and not event.is_canceled() and slot >= 0 and slot == _pressed
		_hover = slot
		_pressed = slot if event.pressed else -1
		if activate:
			for row: Dictionary in _rows:
				if int(row["slot"]) == slot:
					location_selected.emit(row["square"])
					break
		_root.queue_redraw()


func _row_at(point: Vector2i) -> int:
	if not WindowPlayback.focused or not WindowPlayback.pointer_inside or GamePreferences.value(GamePreferences.Setting.REPORT) == 0:
		return -1
	for row: Dictionary in _rows:
		if Rect2i(Vector2i(ORIGIN.x, int(row["y"])), ROW_SIZE).has_point(point):
			return int(row["slot"])
	return -1


static func _texture(name: String) -> Texture2D:
	return ImageTexture.create_from_image(OriginalImage.load_png(DIR + name))
