class_name OrdinaryMessage
extends CanvasLayer
## Original ordinary message frame and text. The caller supplies the timer
## setting and owns the command continuation when the window closes.

signal closed
signal captured_mouse_release(button: MouseButton)

const DIR := "res://imported/messages/"
const Backdrop = preload("res://presentation/battle/closeup_backdrop.gd")
const GamePreferences = preload("res://presentation/game_preferences.gd")
const ILLUSTRATION_BLEND := preload("res://presentation/menu/illustration_blend.gdshader")
const FRAME := [[172, 173, 174], [175, 176, 177], [178, 179, 180]]
const PROMPTS := [453, 454, 455, 456, 457, 458, 459]

var _font: OriginalFont
var _stills: San9StillCache
var _audio := San9AudioData.new()
var _root := MapView.WindowPlayback.modal_surface()
var _sound := AudioStreamPlayer.new()
var _textures := {}
var _glyphs: Array[Dictionary] = []
var _pages: Array[PackedByteArray] = []
var _page := 0
var _text_rect := Rect2i()
var _frame_size := Vector2i()
var _base := Vector2i()
var _picture := Sprite2D.new()
var _picture_blend := ShaderMaterial.new()
var _picture_backdrop := BackBufferCopy.new()
var _illustration: Texture2D:
	get: return _picture.texture
	set(texture):
		_picture.texture = texture
		_picture.visible = texture != null
var _illustration_position := Vector2i()
var _page_start_ms := 0
var _elapsed := 0.0
var _wait := 0.0
var _prompt := 0
var _prompt_frames := PROMPTS
var _dialog_us := 0
var _visual_poll_ms := 0
var _prompt_tick_ms := -1
var _click_advance_ms := -1
var _ending_narration := false
var _held_inputs: Dictionary[int, bool] = {}
var _opened_frame := -1
var _resumed_us := -1


func use_illustrations(bitmaps: San9BitmapData) -> void:
	_stills = San9StillCache.new(bitmaps)


func setup(font: OriginalFont) -> void:
	_font = font
	layer = 50
	_root.focus_mode = Control.FOCUS_ALL
	_root.draw.connect(_draw_content)
	_root.gui_input.connect(_on_input)
	_root.hidden.connect(_cancel_page_presses)
	add_child(_root)
	_picture_blend.shader = ILLUSTRATION_BLEND
	_picture.centered = false
	_picture.show_behind_parent = true
	_picture.hide()
	_root.add_child(_picture)
	_picture_backdrop.copy_mode = BackBufferCopy.COPY_MODE_VIEWPORT
	_picture_backdrop.show_behind_parent = true
	_picture.add_child(_picture_backdrop)
	_sound.bus = GamePreferences.EFFECTS_BUS
	add_child(_sound)
	_root.hide()


## wait_seconds is the actual configured message speed; a negative value
## leaves the page open until input. Invalid source text is not displayed.
func open(text: PackedByteArray, wait_seconds: float, sound_path: String = DIR + "report.wav",
		sound_id := -1, illustration: Texture2D = null, palette_frame := false) -> bool:
	var cue: AudioStreamWAV
	if sound_id >= 0:
		if _audio._bundle == null and _audio.load_bundle() != OK:
			return false
		cue = _audio.open_effect(sound_id)
		if cue == null:
			return false
	elif not sound_path.is_empty():
		cue = AudioStreamWAV.load_from_buffer(FileAccess.get_file_as_bytes(sound_path))
		if cue == null:
			return false
	return _open(text, wait_seconds, cue, illustration, false, palette_frame)


func prefetch_dialog(message: Dictionary) -> void:
	var sound_id: int = message.get("sound_id", -1)
	if sound_id >= 0 and (_audio._bundle != null or _audio.load_bundle() == OK):
		Backdrop.prefetch_effect(_audio, sound_id)
	if _stills == null or not message.has("still_id"):
		return
	if _stills.rules.is_empty() and _stills.load_rules() != OK:
		return
	var id: int = message["still_id"]
	var count := int(_stills.rules["still_cache"]["base_image_count"])
	var bank := "G_Still.s9" if id < count else "G_StilPK.s9"
	var index := id if id < count else id - count
	if index >= 0 and index < _stills.bitmaps.image_count(bank):
		Backdrop.prefetch(_stills.bitmaps, bank, bank, [index])


func open_illustrated(text: PackedByteArray, wait_seconds: float, still_id: int, sound_id := -1) -> bool:
	var illustration := _load_illustration(still_id, _stills)
	if illustration == null:
		return false
	return open(text, wait_seconds, "", sound_id, illustration, true)


func open_ending_narration(text: PackedByteArray, wait_seconds: float) -> bool:
	return _open(text, wait_seconds, null, null, true)


func _open(text: PackedByteArray, wait_seconds: float, cue: AudioStreamWAV, illustration: Texture2D = null,
		ending_narration := false, palette_frame := false) -> bool:
	var pages := _split_pages(text)
	if pages.is_empty():
		return false
	var max_columns := 0
	var max_rows := 0
	for page: PackedByteArray in pages:
		var measure := _measure(page)
		if measure.is_empty():
			return false
		max_columns = maxi(max_columns, int(measure[0]))
		max_rows = maxi(max_rows, int(measure[1]))
	_pages = pages
	_page = 0
	var extent := Vector2i(max_columns * 12, max_rows * 24)
	_ending_narration = ending_narration
	_text_rect = Rect2i(Vector2i((1024 - extent.x) / 2, (768 - extent.y) / 2), extent)
	if _ending_narration:
		_text_rect.position = Vector2i(0, 664)
	_illustration = illustration
	_picture.material = _picture_blend if palette_frame else null
	_picture_backdrop.visible = palette_frame
	if _illustration != null:
		var size := Vector2i(_illustration.get_size())
		var caption_height := (text.count(10) + 1) * 24 + 112
		_illustration_position = Vector2i((1024 - size.x) / 2, (768 - size.y - caption_height) / 2)
		_picture.position = _illustration_position
		_text_rect.position.y += (size.y + 32) / 2
	_base = _text_rect.position - Vector2i(80, 40)
	_frame_size = Vector2i(((extent.x - 32 + 23) / 24 + 8) * 24, ((extent.y - 32 + 23) / 24) * 24 + 112)
	_start_clock(wait_seconds, PROMPTS)
	if not _validate_pages():
		return false
	_sound.stream = cue
	_root.show()
	_root.grab_focus()
	if _sound.stream != null:
		_sound.play()
	_root.queue_redraw()
	return true


static func can_render(text: PackedByteArray) -> bool:
	var pages := _split_pages(text)
	if pages.is_empty():
		return false
	for page: PackedByteArray in pages:
		if _measure(page).is_empty():
			return false
		var cursor := 0
		var style := 0
		var outline := -1
		while cursor < page.size() and page[cursor] != 0:
			var byte := int(page[cursor])
			if byte == 27:
				var changed := _style(page, cursor, style, outline)
				if changed.is_empty():
					return false
				cursor = int(changed["end"])
				style = int(changed["style"])
				outline = int(changed["outline"])
			elif byte >= 0xa1 and byte <= 0xfa:
				if cursor + 1 >= page.size() or (byte == 0xfa and page[cursor + 1] >= 0xb0 and page[cursor + 1] <= 0xfc):
					return false
				cursor += 1
			cursor += 1
	return true


static func can_present(message: Dictionary) -> bool:
	var sound_path: String = message.get("sound_path", DIR + "report.wav")
	return can_render(message["text"]) and (message.has("still_id") or message.has("sound_id") or sound_path.is_empty() or FileAccess.file_exists(sound_path))


func _start_clock(wait_seconds: float, frames: Array) -> void:
	_opened_frame = Engine.get_process_frames()
	_resumed_us = -1
	_wait = wait_seconds
	_page_start_ms = 0
	_elapsed = 0.0
	_click_advance_ms = -1
	_prompt_frames = frames
	_prompt = 0
	_dialog_us = 0
	_visual_poll_ms = 0
	_prompt_tick_ms = -1


func _process(delta: float) -> void:
	# A parent can open this dialog earlier in the same frame. Its delta
	# belongs to the previous scene, before the first page was visible.
	if not _root.visible or _opened_frame == Engine.get_process_frames():
		return
	if _resumed_us >= 0:
		# WebKit can suspend refreshes while hidden. The first delta may
		# include time when the page and its prompt were not visible.
		delta = minf(delta, (Time.get_ticks_usec() - _resumed_us) * Engine.time_scale / 1000000.0)
		_resumed_us = -1
	_advance_clock(delta)


func _advance_clock(delta: float) -> void:
	# The prompt belongs to the dialog. Only the wait resets between pages.
	_dialog_us += roundi(delta * 1000000.0)
	var now := _dialog_us / 1000
	var page_ms := now - now % 50 - _page_start_ms
	_elapsed = page_ms / 1000.0
	if now > _visual_poll_ms + 50:
		_visual_poll_ms = now
		if _prompt_tick_ms < 0:
			_prompt_tick_ms = now
		elif now - _prompt_tick_ms >= 100:
			_prompt = (_prompt + (now - _prompt_tick_ms) / 100) % _prompt_frames.size()
			_prompt_tick_ms = now
			_root.queue_redraw()
	if (_click_advance_ms >= 0 and now >= _click_advance_ms) or (_wait >= 0.0 and page_ms >= maxi(50, roundi(_wait * 1000))):
		_next_page()


func _cancel_page_presses() -> void:
	# A timed page change can leave a button held over the next speaker or map.
	for code in _held_inputs:
		_held_inputs[code] = false


func _ready() -> void:
	get_viewport().size_changed.connect(_cancel_mouse_presses)


func _notification(what: int) -> void:
	if what in [NOTIFICATION_WM_WINDOW_FOCUS_OUT, NOTIFICATION_PAUSED]:
		_cancel_page_presses()
	elif what == NOTIFICATION_UNPAUSED and _root.visible:
		_resumed_us = Time.get_ticks_usec()
	elif what == NOTIFICATION_WM_MOUSE_EXIT:
		_cancel_mouse_presses()


func _cancel_mouse_presses() -> void:
	# Keep keyboard paging active while the pointer is outside.
	for button in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]:
		if _held_inputs.has(button):
			_held_inputs[button] = false


func _input(event: InputEvent) -> void:
	if _held_inputs.is_empty():
		return
	if event is InputEventMouseMotion and not get_viewport().get_visible_rect().has_point(event.position):
		_cancel_mouse_presses()
	if not (event is InputEventMouseButton or event is InputEventKey):
		return
	var code: int = event.button_index if event is InputEventMouseButton else event.keycode
	if event.is_pressed() and not event.is_echo():
		_held_inputs.erase(code)
	elif not _held_inputs.get(code, true):
		if not event.is_pressed():
			_held_inputs.erase(code)
			if event is InputEventMouseButton:
				captured_mouse_release.emit(event.button_index)
		get_viewport().set_input_as_handled()


## Returns the released button or key only when it started on the same page.
static func page_release(event: InputEvent, panel: Control, held: Dictionary[int, bool], allow_escape: bool) -> int:
	var code: int
	if event is InputEventMouseButton and event.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]:
		code = event.button_index
		# A captured release can cross the artwork edge without leaving the window.
		if not panel.get_viewport_rect().has_point(panel.get_global_transform_with_canvas() * event.position):
			held.erase(code)
			return 0
	elif event is InputEventKey and (event.keycode in [KEY_ENTER, KEY_KP_ENTER] or (allow_escape and event.keycode == KEY_ESCAPE)):
		code = event.keycode
	else:
		return 0
	panel.accept_event()
	if event.is_canceled():
		held.erase(code)
	elif event.is_pressed():
		if not event.is_echo():
			held[code] = true
	elif held.erase(code):
		return code
	return 0


func _on_input(event: InputEvent) -> void:
	var code := page_release(event, _root, _held_inputs, true)
	if code == MOUSE_BUTTON_LEFT:
		if _prompt_tick_ms >= 0:
			_click_advance_ms = (_dialog_us / 50000 + 1) * 50
	elif code != 0:
		_next_page()


func _next_page() -> void:
	_cancel_page_presses()
	_page += 1
	# Immediate right-click and keyboard turns keep the dialog's 50 ms timer.
	_page_start_ms = _dialog_us / 50000 * 50
	_elapsed = 0.0
	_click_advance_ms = -1
	if _page >= _pages.size():
		_root.hide()
		_illustration = null
		closed.emit()
		return
	_layout_page()
	_root.queue_redraw()


func _validate_pages() -> bool:
	for index in _pages.size():
		_page = index
		if not _layout_page():
			_page = 0
			return false
	_page = 0
	return _layout_page()


func _draw_content() -> void:
	if _ending_narration:
		for glyph: Dictionary in _glyphs:
			_root.draw_texture(glyph["texture"], Vector2(_text_rect.position + glyph["position"]))
		return
	var columns := (_frame_size.x - 192) / 24
	var rows := (_frame_size.y - 112) / 24
	for row in 3:
		var row_count := rows if row == 1 else 1
		var y := 56 if row == 1 else (_frame_size.y - 56 if row == 2 else 0)
		for line in row_count:
			for column in 3:
				var count := columns if column == 1 else 1
				var x := 96 if column == 1 else (_frame_size.x - 96 if column == 2 else 0)
				for tile in count:
					_root.draw_texture(_texture(FRAME[row][column]), Vector2(_base + Vector2i(x + tile * 24, y + line * 24)))
	_root.draw_texture(_texture(_prompt_frames[_prompt]), Vector2(_text_rect.end + Vector2i(8, -46)))
	for glyph: Dictionary in _glyphs:
		_root.draw_texture(glyph["texture"], Vector2(_text_rect.position + glyph["position"]))


func _layout_page() -> bool:
	_glyphs.clear()
	var raw := _pages[_page]
	var pos := Vector2i.ZERO
	var default_style := 7 if _ending_narration else 0
	var style := default_style
	var outline := -1
	var index := 0
	while index < raw.size() and raw[index] != 0:
		var byte := int(raw[index])
		if byte == 10:
			pos = Vector2i(0, pos.y + 24)
		elif byte == 27:
			var escape := _style(raw, index, style, outline, default_style)
			if escape.is_empty():
				return false
			index = int(escape["end"])
			style = int(escape["style"])
			outline = int(escape["outline"])
		elif byte == 9:
			pos.x += 1
		elif byte != 13:
			var length := 2 if byte >= 0xa1 and byte <= 0xfa else 1
			if index + length > raw.size() or (length == 2 and byte == 0xfa and raw[index + 1] >= 0xb0 and raw[index + 1] <= 0xfc):
				return false
			var glyph := raw.slice(index, index + length)
			if byte != 32:
				var pad := 1 if outline >= 0 else 0
				_glyphs.append({"texture": ImageTexture.create_from_image(_font.render(glyph, 24, style, outline)), "position": pos - Vector2i(pad, pad)})
			pos.x += 24 if length == 2 else 12
			index += length - 1
		index += 1
	return true


static func _load_illustration(still_id: int, stills: San9StillCache = null) -> Texture2D:
	if stills == null:
		stills = San9StillCache.new(San9BitmapData.new())
		if stills.bitmaps.load_bundle() != OK:
			return null
	var bitmaps: San9BitmapData = stills.bitmaps
	if stills.rules.is_empty() and stills.load_rules() != OK:
		return null
	var still := stills.request_still(still_id)
	if still["error"] != OK:
		return null
	var source: Dictionary = still["image"]
	var picture_size := Vector2i(source["width"], source["height"])
	var picture := OriginalImage.indexed_to_rgba(source["pixels"], source["stride"], Rect2i(Vector2i.ZERO, picture_size), still["palette"], false)
	var size := picture_size + Vector2i(64, 64)
	var image := Image.create_empty(size.x, size.y, false, Image.FORMAT_RGBA8)
	for graphic in [427, 432, 429, 430, 426, 428, 431, 433]:
		var binding := bitmaps.resource_ref(graphic)
		var trim := bitmaps.read_indexed_image(binding["member"], binding["image_index"])
		var palette := bitmaps.palette_quads(binding["member"], binding["palette_index"])
		if trim.is_empty() or palette.is_empty():
			return null
		var bounds := Rect2i(0, 0, trim["width"], trim["height"])
		var tile := OriginalImage.palette_alpha_image(trim["pixels"], trim["stride"], bounds, palette)
		var far_edge := size - bounds.size
		if graphic in [427, 432]:
			var count := ((bounds.size.x - 177 + size.x) / bounds.size.x) | 1
			var start := (size.x - count * bounds.size.x) / 2
			for column in count:
				image.blit_rect(tile, bounds, Vector2i(start + column * bounds.size.x, far_edge.y if graphic == 432 else 0))
		elif graphic in [429, 430]:
			for row in (bounds.size.y - 177 + size.y) / bounds.size.y:
				image.blit_rect(tile, bounds, Vector2i(far_edge.x if graphic == 430 else 0, 88 + row * bounds.size.y))
		else:
			image.blit_rect(tile, bounds, Vector2i(far_edge.x if graphic in [428, 433] else 0, far_edge.y if graphic in [431, 433] else 0))
	image.blit_rect(picture, Rect2i(Vector2i.ZERO, picture_size), Vector2i(32, 32))
	return ImageTexture.create_from_image(image)


static func _style(raw: PackedByteArray, start: int, current: int, outline: int, default_style := 0) -> Dictionary:
	if start + 2 >= raw.size() or raw[start + 1] != 91:
		return {}
	var cursor := start + 2
	var digits := ""
	while cursor < raw.size() and raw[cursor] >= 48 and raw[cursor] <= 57:
		digits += char(raw[cursor])
		cursor += 1
	if cursor >= raw.size():
		return {}
	var op := int(raw[cursor])
	if op == 98:
		outline = -1 if digits.is_empty() else digits.to_int()
	elif op == 109 or op == 117:
		current = default_style if digits.is_empty() or digits.to_int() >= 32 or op == 117 else digits.to_int()
		outline = -1
	else:
		return {}
	if outline >= 32:
		return {}
	return {"end": cursor, "style": current, "outline": outline}


static func _split_pages(raw: PackedByteArray) -> Array[PackedByteArray]:
	var pages: Array[PackedByteArray] = []
	if raw.is_empty() or raw[0] == 0:
		return pages
	var page := PackedByteArray()
	var lines := 0
	for byte: int in raw:
		if byte == 10:
			lines += 1
			if lines == 3:
				page.append(0)
				pages.append(page)
				if pages.size() == 16:
					return pages
				page = PackedByteArray()
				lines = 0
				continue
		page.append(byte)
		if byte == 0:
			pages.append(page)
			return pages
	return []


static func _measure(raw: PackedByteArray) -> Array[int]:
	var columns := 0
	var maximum := 0
	var rows := 1
	var index := 0
	while index < raw.size() and raw[index] != 0:
		if raw[index] == 10:
			maximum = maxi(maximum, columns)
			columns = 0
			rows += 1
		elif raw[index] == 27:
			while index < raw.size() and raw[index] not in [98, 115, 117, 109]:
				index += 1
			if index >= raw.size():
				return []
		else:
			columns += 1
		index += 1
	var result: Array[int] = []
	if index < raw.size():
		result.assign([maxi(maximum, columns), rows])
	return result


func _texture(graphic: int) -> Texture2D:
	if not _textures.has(graphic):
		_textures[graphic] = ImageTexture.create_from_image(OriginalImage.load_png(DIR + "graphic_%d.png" % graphic))
	return _textures[graphic]
