extends CanvasLayer
## Original forty-slot save/load screen. File-system import is a separate command.

signal chosen(saving: bool, path: String, memo: String)

const CampaignButton := preload("res://presentation/hud/campaign_button.gd")
const Art := preload("res://presentation/menu/menu_art.gd")
const Save := preload("res://core/save/campaign_save.gd")
const Autosave := preload("res://core/save/campaign_autosave.gd")
const Preferences := preload("res://presentation/game_preferences.gd")
const WindowPlayback := preload("res://presentation/desktop_window.gd")
const Text := preload("res://core/rules/battle_feedback.gd")
const InputEncoding := preload("res://core/data/original_text_encoding.gd")
const BackdropSprite := preload("res://presentation/map/map_backdrop_sprite.gd")
const DIRECTORY := "user://saves/manual"
const AUTO_PAGE := 8
const FRAME := [121, 122, 123, 125, -1, 126, 127, 128, 129]
const TITLE := [144, 145, 146]
const SCREEN := Vector2i(1024, 768)
const NOTE := Rect2i(284, 248, 456, 272)

var active: bool:
	get: return _root != null and _root.visible

var directory := DIRECTORY
var _root: Control
var _content: Control
var _button_frames: Dictionary = {}
var _rows: Control
var _note_sheet: Control
var _memo: LineEdit
var _right_pressed := false
var _tabs: Array[TextureButton] = []
var _row_buttons: Array[TextureButton] = []
var _art := Art.new()
var _font: OriginalFont
var _flags: BuildingArt
var _emblem_blend := ShaderMaterial.new()
var _saving := false
var _writing := false
var _auto_directory := ""
var _page := -1
var _panel_textures: Dictionary = {}
var _date_titles: Dictionary = {}
var _page_images: Dictionary = {}


func _ready() -> void:
	get_viewport().size_changed.connect(_cancel_right_press)


func _cancel_right_press() -> void:
	_right_pressed = false


func open(saving: bool, font: OriginalFont, auto_directory: String) -> Error:
	if active:
		return ERR_BUSY
	if _root == null:
		var error := _art.bitmaps.load_bundle()
		if error != OK:
			return error
		_font = font
		_flags = BuildingArt.new(JSON.parse_string(FileAccess.get_file_as_string(MapView.BUILDING_RULES)))
		_emblem_blend.shader = MapView.PALETTE_SHADER
		var palettes := {130: 13, 143: 13, 287: 32, 286: 32, 288: 32, 284: 31, 282: 29,
			285: 32, 117: 13, 444: 60, 251: 24}
		for id: int in FRAME + TITLE + [124]:
			if id >= 0:
				palettes[id] = 13
		for id: int in palettes:
				_art.palette_bindings[str(id)] = {"binding": ["G_Common.s9", id, palettes[id]]}
		layer = 56
		_root = Control.new()
		add_child(_root)
		_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_content = WindowPlayback.centered_content(_root)
	_saving = saving
	_auto_directory = auto_directory
	for child: Node in _content.get_children():
		_content.remove_child(child)
		child.queue_free()
	_tabs.clear()
	_place_texture(_content, _panel(SCREEN), Vector2i.ZERO)
	var heading := _art.strip(TITLE, 116)
	_paint(heading, ("c078a673" if saving else "b8fca44a").hex_decode(), Vector2i(32, 8), 24)
	_picture(_content, heading, Vector2i(24, 24))
	_picture(_content, _art.graphic(143), Vector2i(498, 631))
	_picture(_content, _art.graphic(130), Vector2i(0, 736))
	var help := "bfefbedcb1fdc078a673b8eaaec6aabac4e6a6eca143" if saving else "bdd0bfefbedcb1fdb8fca44aaabab8eaaec6a143"
	_caption(_content, help.hex_decode(), Vector2i(8, 742), 16)
	_button(_content, 251, Vector2i(980, 24)).activated.connect(close.unbind(1))
	_button(_content, 444, Vector2i(862, 680), "a4a4a4ee".hex_decode()).activated.connect(close.unbind(1))
	_rows = Control.new()
	_rows.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_content.add_child(_rows)
	for page in AUTO_PAGE:
		var caption := ("%02d-%02d" % [page * 5 + 1, page * 5 + 5]).to_ascii_buffer()
		_add_tab(512 + 60 * page, caption)
	if not saving and not _auto_directory.is_empty():
		for slot in range(Autosave.FIRST_SLOT, Autosave.FIRST_SLOT + Autosave.SLOT_COUNT):
			if FileAccess.file_exists(Autosave.slot_path(_auto_directory, slot)):
				_add_tab(436, InputEncoding.encode("自動"))
				break
	_show_page(Preferences.save_slot_page())
	_root.show()
	return OK


func close() -> void:
	_writing = false
	_close_note()
	_root.hide()


func show_write_pending() -> void:
	# A manual save or an autosave visible to the load menu is still provisional.
	_writing = true
	_note_sheet = Control.new()
	_content.add_child(_note_sheet)
	_note_sheet.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var size := Vector2i(NOTE.size.x, 128)
	var at := (SCREEN - size) / 2
	_place_texture(_note_sheet, _panel(size), at)
	var text := InputEncoding.encode("資料儲存中，請稍候。")
	_caption(_note_sheet, text, at + (size - Vector2i(_font.measure(text, 24), 24)) / 2, 24)
	_root.show()


func finish_write() -> void:
	if _writing and _saving:
		close()


func finish_autosave(succeeded: bool) -> void:
	if not _writing or _saving:
		return
	if not succeeded:
		close()
	else:
		_writing = false
		_close_note()


func _add_tab(x: int, caption: PackedByteArray) -> void:
	var tab := _button(_content, 285, Vector2i(x, 634), caption, 16)
	tab.toggle_mode = true
	tab.activated.connect(_select_page.bind(_tabs.size()).unbind(1))
	_tabs.append(tab)


func _select_page(page: int) -> void:
	if page == _page:
		_tabs[page].set_pressed_no_signal(true)
		return
	if page != AUTO_PAGE:
		Preferences.remember_save_slot_page(page)
	_show_page(page)


func _show_page(page: int) -> void:
	_page = page
	_page_images.clear()
	for index in _tabs.size():
		_tabs[index].set_pressed_no_signal(index == page)
	for child: Node in _rows.get_children():
		_rows.remove_child(child)
		child.queue_free()
	_row_buttons.clear()
	var automatic := page == AUTO_PAGE
	var first := Autosave.FIRST_SLOT if automatic else page * 5 + 1
	for row in (Autosave.SLOT_COUNT if automatic else 5):
		var slot := first + row
		var path := Autosave.slot_path(_auto_directory, slot) if automatic else directory.path_join("save_%02d.json" % slot)
		var exists := FileAccess.file_exists(path)
		var preview := Save.slot_preview(path) if exists else {}
		var button := _button(_rows, 284 if _saving else 282, Vector2i(8, 72 + 104 * row))
		button.texture_disabled = button.texture_normal
		button.disabled = not _saving and preview.is_empty()
		button.activated.connect(_choose_row.bind(slot, path, exists, str(preview.get("memo", ""))).unbind(1))
		_row_buttons.append(button)
		_caption(button, str(slot).to_ascii_buffer(), Vector2i(24, 20), 24)
		if not preview.is_empty():
			_add_preview(button, preview)
		elif exists:
			_caption(button, "b8eaaec6b76ca5aa".hex_decode(), Vector2i(176, 24), 24, 2)


func _add_preview(row: Control, preview: Dictionary) -> void:
	var portrait := "res://imported/patrol/portrait_%d.png" % int(preview["portrait"])
	if FileAccess.file_exists(portrait):
		if not _page_images.has(portrait):
			_page_images[portrait] = ImageTexture.create_from_image(OriginalImage.load_png(portrait))
		_place_texture(row, _page_images[portrait], Vector2i(80, 16))
	var flag: Vector2i = preview["flag"]
	if flag.x in range(BuildingArt.NEUTRAL_FLAG_COLOR):
		for part: BuildingArt.Part in _flags.flag_parts(Vector2i(-7, 44), 0, flag.x, flag.y, 23):
			if part.blend == BuildingArt.Blend.ALPHA:
				# Emblem edges blend against the flag in RGB555, as on the map.
				var mark := BackdropSprite.new()
				mark.centered = false
				mark.position = part.position
				mark.texture = _flags.palette_texture(part.graphic)
				mark.hframes = part.grid.x
				mark.vframes = part.grid.y
				mark.frame = part.frame
				mark.material = _emblem_blend
				row.add_child(mark)
				continue
			var key := Vector2i(part.graphic, part.frame)
			if not _page_images.has(key):
				var sheet := OriginalImage.load_png(MapView.SPRITES % part.graphic)
				var size := sheet.get_size() / part.grid
				var cell := Vector2i(part.frame % part.grid.x, part.frame / part.grid.x)
				var part_image := OriginalImage.keyed_region(sheet, Rect2i(cell * size, size))
				_page_images[key] = ImageTexture.create_from_image(part_image)
			_place_texture(row, _page_images[key], part.position)
	_caption(row, String(preview["name"]).hex_decode(), Vector2i(176, 24), 24)
	_caption(row, "1".to_ascii_buffer() + "a448b943c0b8".hex_decode(), Vector2i(296, 32), 16)
	var historical: bool = preview["story_mode"] == GameState.StoryMode.HISTORICAL
	_picture(row, _art.graphic(287 if historical else 286), Vector2i(384, 28))
	_caption(row, ("a576b9ea" if historical else "b5eac0c0").hex_decode(), Vector2i(392, 32), 16)
	_picture(row, _art.graphic(288), Vector2i(440, 28))
	_caption(row, ("aaecafc5" if preview["difficulty"] == 0 else "a457afc5").hex_decode(), Vector2i(448, 32), 16)
	var date: Array = preview["date"]
	_caption(row, _year_month(int(date[0]), int(date[1]))
		+ ["a457a6af", "a4a4a6af", "a455a6af"][clampi((int(date[2]) - 1) / 10, 0, 2)].hex_decode(), Vector2i(568, 24), 24)
	var offset: int = int(Time.get_time_zone_from_system()["bias"]) * 60
	var modified := Time.get_datetime_dict_from_unix_time(int(preview["modified"]) + offset)
	var stamp := "%d/%d/%d %d:%02d" % [modified.year, modified.month, modified.day, modified.hour, modified.minute]
	_caption(row, stamp.to_ascii_buffer(), Vector2i(860, 20), 16)
	var scenario: int = preview["scenario"]
	var title_id := -1
	if scenario in range(20):
		title_id = 2 * scenario
	elif preview["head_mode"] == 2 and scenario in range(20, 26):
		title_id = 60 + 2 * (scenario - 20)
	elif preview["head_mode"] == 9 and scenario in range(26, 54):
		title_id = 72 + 2 * (scenario - 26)
	if title_id >= 0:
		if not _date_titles.has(scenario):
			var start := CampaignLoader.scenario_start_date(scenario)
			_date_titles[scenario] = [_year_month(start.x, start.y), Text._render_bytes(Text._source_text(title_id), {}, []).slice(0, -1)]
		_caption(row, _date_titles[scenario][0], Vector2i(176, 64), 24)
		_caption(row, _date_titles[scenario][1], Vector2i(296, 68), 16)
	_caption(row, "b3c6b5f9".hex_decode(), Vector2i(568, 68), 16, 3)
	var value: String = preview["memo"]
	if value.is_empty():
		return
	var encoded := InputEncoding.encode(value)
	if not encoded.is_empty():
		if _font.measure(encoded, 16) > 220:
			var ellipsis := "...".to_ascii_buffer()
			# Each byte occupies 8 pixels. Keep both bytes of the final Big5 glyph.
			var limit := 220 / 8 - ellipsis.size()
			var end := 0
			while end < limit:
				var next := end + (2 if OriginalFont._is_lead(encoded[end]) else 1)
				if next > limit:
					break
				end = next
			encoded.resize(end)
			encoded.append_array(ellipsis)
		_caption(row, encoded, Vector2i(648, 68), 16)
		return
	var memo := Label.new()
	memo.text = value
	memo.position = Vector2(648, 64)
	memo.size = Vector2(220, 24)
	memo.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	memo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(memo)


func _choose_row(slot: int, path: String, exists: bool, memo: String) -> void:
	_right_pressed = false
	if not _saving:
		_commit(path, "")
		return
	_note_sheet = Control.new()
	_content.add_child(_note_sheet)
	_note_sheet.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_place_texture(_note_sheet, _panel(NOTE.size, true), NOTE.position)
	var heading := _art.strip(TITLE, 184)
	_paint(heading, "b35da977b3c6b5f9".hex_decode(), Vector2i(44, 8), 24)
	_picture(_note_sheet, heading, NOTE.position + Vector2i(13, 12))
	_memo = LineEdit.new()
	_memo.text = memo
	_memo.max_length = 24
	_memo.position = NOTE.position + Vector2i(60, 90)
	_memo.size = Vector2(304, 32)
	_memo.add_theme_font_size_override("font_size", 20)
	_memo.add_theme_color_override("font_color", Color.BLACK)
	_memo.add_theme_color_override("caret_color", Color.BLACK)
	var paper := StyleBoxFlat.new()
	paper.bg_color = Color("#d4c8b4")
	paper.content_margin_left = 4
	_memo.add_theme_stylebox_override("normal", paper)
	_memo.add_theme_stylebox_override("focus", paper)
	_note_sheet.add_child(_memo)
	_memo.grab_focus()
	var prompt := Text._render_bytes(Text._source_text(8025 if exists else 8026), {}, [slot])
	var y := 148
	var start := 0
	for index in prompt.size():
		if prompt[index] in [0, 10]:
			var line := prompt.slice(start, index)
			_caption(_note_sheet, line, NOTE.position + Vector2i((NOTE.size.x - _font.measure(line, 24)) / 2, y), 24)
			y += 24
			start = index + 1
	_button(_note_sheet, 117, NOTE.position + Vector2i(180, 212), "ac4f".hex_decode()).activated.connect(func(_point: Vector2) -> void: _commit(path, _memo.text))
	_button(_note_sheet, 444, NOTE.position + Vector2i(300, 212), "a75f".hex_decode()).activated.connect(_close_note.unbind(1))
	_button(_note_sheet, 251, NOTE.position + Vector2i(412, 9)).activated.connect(_close_note.unbind(1))
	_memo.text_submitted.connect(func(value: String) -> void: _commit(path, value))


func _commit(path: String, memo: String) -> void:
	close()
	chosen.emit(_saving, path, memo)


func _close_note() -> void:
	_right_pressed = false
	if _note_sheet != null:
		_content.remove_child(_note_sheet)
		_note_sheet.queue_free()
		_note_sheet = null
		_memo = null


func _notification(what: int) -> void:
	if what in [NOTIFICATION_WM_WINDOW_FOCUS_OUT, NOTIFICATION_WM_MOUSE_EXIT, NOTIFICATION_PAUSED]:
		_cancel_right_press()


func _input(event: InputEvent) -> void:
	if not active:
		return
	if _writing:
		get_viewport().set_input_as_handled()
		return
	if event is InputEventMouseMotion and _right_pressed and not get_viewport().get_visible_rect().has_point(event.position):
		_right_pressed = false
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT:
		get_viewport().set_input_as_handled()
		var inside := WindowPlayback.focused and WindowPlayback.pointer_inside and not event.is_canceled() \
				and get_viewport().get_visible_rect().has_point(event.position)
		var cancel: bool = _right_pressed and not event.pressed and inside
		_right_pressed = event.pressed and inside
		if not cancel:
			return
	elif event is InputEventKey and event.keycode == KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		if not WindowPlayback.focused or not event.pressed or event.echo or event.is_canceled():
			return
	else:
		return
	if _note_sheet == null:
		close()
	else:
		_close_note()


func _panel(size: Vector2i, note := false) -> Texture2D:
	if not _panel_textures.has(size):
		var image := _art.graphic(116, [], true).get_region(Rect2i(Vector2i.ZERO, size))
		var ids := FRAME.duplicate()
		if note:
			ids[2] = 124
		var border := _art.frame(ids, size)
		image.blend_rect(border, Rect2i(Vector2i.ZERO, size), Vector2i.ZERO)
		_panel_textures[size] = ImageTexture.create_from_image(image)
	return _panel_textures[size]


func _button(parent: Control, graphic: int, at: Vector2i, text := PackedByteArray(), height := 24) -> CampaignButton:
	var button := CampaignButton.new()
	button.position = at
	var key := "%d/%d/%s" % [graphic, height, text.hex_encode()]
	if not _button_frames.has(key):
		_button_frames[key] = _build_frames(graphic, text, height)
	var frames: Array[Texture2D] = _button_frames[key]
	button.texture_normal = frames[0]
	button.texture_hover = frames[1]
	button.texture_focused = frames[1]
	button.texture_pressed = frames[2]
	parent.add_child(button)
	return button


func _build_frames(graphic: int, text: PackedByteArray, height: int) -> Array[Texture2D]:
	var sheet := _art.graphic(graphic)
	var size := Vector2i(sheet.get_width() / 4, sheet.get_height())
	var frames: Array[Texture2D] = []
	for index in 3:
		var frame := sheet.get_region(Rect2i(Vector2i(index * size.x, 0), size))
		if not text.is_empty():
			var offset := Vector2i(size.x - _font.measure(text, height), size.y - height) / 2
			_paint(frame, text, offset, height)
		frames.append(ImageTexture.create_from_image(frame))
	return frames


func _caption(parent: Control, text: PackedByteArray, at: Vector2i, height: int, style := 7) -> void:
	_picture(parent, _font.render(text, height, style, 0), at)


func _paint(image: Image, text: PackedByteArray, at: Vector2i, height: int) -> void:
	var label := _font.render(text, height, 7, 0)
	image.blend_rect(label, Rect2i(Vector2i.ZERO, label.get_size()), at)


static func _picture(parent: Control, image: Image, at: Vector2i) -> void:
	_place_texture(parent, ImageTexture.create_from_image(image), at)


static func _place_texture(parent: Control, texture: Texture2D, at: Vector2i) -> void:
	var picture := TextureRect.new()
	picture.texture = texture
	picture.position = at
	picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(picture)


static func _year_month(year: int, month: int) -> PackedByteArray:
	return str(year).to_ascii_buffer() + "a67e".hex_decode() + str(month).to_ascii_buffer() + "a4eb".hex_decode()
