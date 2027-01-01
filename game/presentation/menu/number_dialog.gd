extends CanvasLayer
## Original numeric window and its before-and-after values.

signal closed(accepted: bool, value: int)

const CampaignButton := preload("res://presentation/hud/campaign_button.gd")
const Glossary = preload("res://presentation/menu/glossary_window.gd")
const Entry = preload("res://core/commands/numeric_entry.gd")
const DIM := preload("res://presentation/menu/number_dim.gdshader")
const DIR := "res://imported/number/"

var entry: RefCounted
var _font: OriginalFont
var _art_dir: String
var _root := MapView.WindowPlayback.modal_surface()
var _values: Dictionary = {}
var _buttons: Dictionary = {}
var _slider_fill := TextureRect.new()
var _slider_knob := TextureRect.new()
var _fill_region := AtlasTexture.new()
var _title := TextureRect.new()
var _title_height := 16
var _held := 0
var _dragging := false
var _help: Glossary
var _initial := 0
var _title_raw := PackedByteArray()
var _previews: Array[Dictionary] = []


func _ready() -> void:
	get_viewport().size_changed.connect(_cancel_pointer)


func setup(font: OriginalFont, battle := false) -> void:
	_font = font
	_art_dir = DIR + ("battle/" if battle else "")
	layer = 40
	add_child(_root)
	var background := BackBufferCopy.new()
	background.copy_mode = BackBufferCopy.COPY_MODE_VIEWPORT
	_root.add_child(background)
	var shade := ColorRect.new()
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var material := ShaderMaterial.new()
	material.shader = DIM
	material.set_shader_parameter("round_to_rgb8", OS.has_feature("web"))
	shade.material = material
	_root.add_child(shade)
	var metadata: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(_art_dir + "art.json"))
	for row: Dictionary in metadata["layout"]:
		var kind := String(row["kind"])
		var pos := Vector2i(int(row["position"][0]), int(row["position"][1]))
		var command := int(row["command_id"])
		if kind == "cached_bitmap":
			var graphic := int(row["graphic_id"])
			if graphic == 4:
				_slider_knob.texture = _texture("graphic_4.png")
				_slider_knob.mouse_filter = Control.MOUSE_FILTER_IGNORE
				_root.add_child(_slider_knob)
			else:
				_add_image("graphic_%d.png" % graphic, pos)
		elif kind == "plate":
			_add_image("plate_%d.png" % int(row["ordinal"]), pos)
			if row.has("font_size"):
				_title_height = int(row["font_size"])
		elif kind == "button":
			var button := CampaignButton.new()
			button.position = Vector2(pos)
			button.texture_normal = _texture("button_%d_0.png" % command)
			button.texture_hover = _texture("button_%d_1.png" % command)
			button.texture_pressed = _texture("button_%d_2.png" % command)
			button.texture_disabled = _texture("button_%d_4.png" % command)
			_root.add_child(button)
			_buttons[command] = button
			if command in [1011, 1012]:
				button.button_down.connect(func() -> void:
					_held = -1 if command == 1011 else 1
					entry.advance_hold(_held, Time.get_ticks_msec())
					_refresh())
				button.button_up.connect(_stop_hold)
			else:
				button.activated.connect(_command.bind(command).unbind(1))
		elif kind == "icon":
			var icon := CampaignButton.new()
			icon.position = Vector2(pos)
			icon.texture_normal = _texture("icon_%d_0.png" % command)
			icon.texture_hover = _texture("icon_%d_1.png" % command)
			icon.texture_pressed = _texture("icon_%d_2.png" % command)
			icon.activated.connect(_command.bind(command).unbind(1))
			_root.add_child(icon)
		elif kind == "text":
			var label := TextureRect.new()
			label.mouse_filter = Control.MOUSE_FILTER_IGNORE
			_root.add_child(label)
			_values[command] = {"node": label, "position": pos,
				"size": Vector2i(int(row["size"][0]), int(row["size"][1])),
				"font_size": int(row.get("font_size", 16))}
		elif kind == "slider":
			_fill_region.atlas = _texture("graphic_%d.png" % int(row["graphic_id"]))
	_slider_fill.texture = _fill_region
	_slider_fill.position = Vector2(452, 311)
	_slider_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_slider_fill)
	_root.move_child(_slider_fill, _slider_knob.get_index())
	var slider := Control.new()
	slider.position = Vector2(444, 303)
	slider.size = Vector2(136, 32)
	slider.mouse_filter = Control.MOUSE_FILTER_STOP
	slider.gui_input.connect(_slider_input.bind(slider))
	_root.add_child(slider)
	_title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_title)
	_root.hide()


func open(low: int, high: int, initial: int, title: PackedByteArray, previews: Array[Dictionary] = []) -> void:
	entry = Entry.new(low, high, initial)
	_initial = initial
	_title_raw = title.duplicate()
	_previews = previews
	_held = 0
	_dragging = false
	_set_text(_title, _title_raw, Vector2i(310, 111), Vector2i(152, 40), _title_height, 7, 0)
	_set_field(1101, ("%7d" % low).to_ascii_buffer())
	_set_field(1102, ("%7d" % high).to_ascii_buffer())
	for index in 3:
		if index < maxi(1, previews.size()):
			_set_field(1103 + index, "a1f7".hex_decode())
		else:
			_values[1103 + index]["node"].texture = null
			_values[1106 + index]["node"].texture = null
	_root.show()
	_refresh()


func is_open() -> bool:
	return _root.visible


func _stop_hold() -> void:
	if _held != 0:
		_held = 0
		entry.advance_hold(0, Time.get_ticks_msec())


func _cancel_pointer() -> void:
	_stop_hold()
	_dragging = false


func _notification(what: int) -> void:
	if what in [NOTIFICATION_WM_WINDOW_FOCUS_OUT, NOTIFICATION_WM_MOUSE_EXIT, NOTIFICATION_PAUSED]:
		_cancel_pointer()


func _refresh() -> void:
	_set_field(1100, ("%7d" % entry.value).to_ascii_buffer())
	var bounded := clampi(entry.value, entry.minimum, entry.maximum)
	for index in 3:
		if _previews.is_empty() and index == 0:
			_set_preview(index, _title_raw, _initial, bounded)
		elif index < _previews.size():
			var row := _previews[index]
			_set_preview(index, row["label"], row["before"], row["convert"].call(bounded))
	var offset: int = entry.slider_offset()
	_slider_fill.visible = offset > 0
	if offset > 0:
		_fill_region.region = Rect2(0, 0, offset, 8)
	_slider_knob.position = Vector2(444 + offset, 319)
	_buttons[1017].disabled = not entry.can_accept()


func _set_preview(index: int, label: PackedByteArray, before: int, after: int) -> void:
	var text := PackedByteArray()
	for i in maxi(0, 8 - label.size()):
		text.append(32)
	text.append_array(label)
	text.append_array("a147".hex_decode())
	text.append_array(("%9d    %8d" % [before, after]).to_ascii_buffer())
	_set_field(1106 + index, text)


func _set_field(id: int, text: PackedByteArray) -> void:
	var field: Dictionary = _values[id]
	if field["node"].texture != null and field.get("raw") == text:
		return
	field["raw"] = text
	_set_text(field["node"], text, field["position"], field["size"], field["font_size"], 7, -1)


func _set_text(node: TextureRect, raw: PackedByteArray, pos: Vector2i, extent: Vector2i, font_size: int, style: int, outline: int) -> void:
	var image := _font.render(raw, font_size, style, outline)
	if node.texture != null and node.texture.get_size() == Vector2(image.get_size()):
		(node.texture as ImageTexture).update(image)
	else:
		node.texture = ImageTexture.create_from_image(image)
		node.reset_size()
	var pad := 1 if outline >= 0 else 0
	node.position = Vector2(pos + Vector2i((extent.x - image.get_width() + 2 * pad) / 2, (extent.y - font_size) / 2) - Vector2i(pad, pad))


func _command(id: int) -> void:
	var result: String = entry.command(id)
	if result == "accept" or result == "cancel":
		_cancel_pointer()
		_root.accept_event()
		_root.hide()
		closed.emit(result == "accept", entry.value)
	elif result == "help":
		_cancel_pointer()
		if _help == null:
			_help = Glossary.new()
			add_child(_help)
			_help.setup(_font, "res://assets/original/art/sortie-help.json")
		_help.layer = layer + 1
		var error := _help.open(18)
		if error != OK:
			push_error("Cannot open numeric entry help: %s" % error_string(error))
	else:
		_refresh()


func _slider_input(event: InputEvent, slider: Control) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		var was_dragging := _dragging
		_dragging = event.pressed and not event.is_canceled()
		if event.is_canceled():
			return
		if not event.pressed and (not was_dragging or event.device != InputEvent.DEVICE_ID_EMULATION \
				or not slider.get_viewport_rect().has_point(slider.get_global_transform_with_canvas() * event.position)):
			return
	elif not event is InputEventMouseMotion or not _dragging:
		return
	var previous: int = entry.value
	entry.set_slider(roundi(event.position.x) - 8)
	if previous != entry.value:
		_refresh()


func _process(_delta: float) -> void:
	if _root.visible and _held != 0 and entry.advance_hold(_held, Time.get_ticks_msec()):
		_refresh()


func _input(event: InputEvent) -> void:
	# A release outside the button can clear BaseButton capture without button_up.
	if _held != 0 and event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed:
		_stop_hold()
	# Handle number keys before a focused button can use arrows for GUI navigation.
	if not _root.visible or not event is InputEventKey or not event.pressed:
		return
	if _help != null and _help.active:
		# The help window closes on Escape release. Keep its press out of the parent.
		if event.keycode == KEY_ESCAPE:
			get_viewport().set_input_as_handled()
		return
	if _held != 0 or _dragging or event.keycode == KEY_TAB:
		get_viewport().set_input_as_handled()
		return
	var key: int = event.keycode
	if key >= KEY_0 and key <= KEY_9:
		_command(1000 + key - KEY_0)
	elif key >= KEY_KP_0 and key <= KEY_KP_9:
		_command(1000 + key - KEY_KP_0)
	elif key == KEY_BACKSPACE:
		_command(1015)
	elif key == KEY_DELETE:
		_command(1016)
	elif key == KEY_HOME or key == KEY_DOWN:
		_command(1013)
	elif key == KEY_END or key == KEY_UP:
		_command(1014)
	elif key == KEY_ENTER or key == KEY_KP_ENTER:
		_command(1017)
	elif key == KEY_SPACE:
		_command(1013 if entry.value == entry.maximum else 1014)
	elif key == KEY_F1:
		_command(1019)
	elif key == KEY_ESCAPE:
		_command(1018)
	elif key in [KEY_LEFT, KEY_MINUS, KEY_KP_SUBTRACT, KEY_RIGHT, KEY_PLUS, KEY_KP_ADD]:
		entry.keyboard_step(-1 if key in [KEY_LEFT, KEY_MINUS, KEY_KP_SUBTRACT] else 1, event.echo)
		_refresh()
	else:
		return
	get_viewport().set_input_as_handled()


func _add_image(file: String, pos: Vector2i) -> void:
	var image := TextureRect.new()
	image.texture = _texture(file)
	image.position = Vector2(pos)
	image.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(image)


func _texture(file: String) -> Texture2D:
	var image := OriginalImage.load_png(_art_dir + file)
	assert(image != null, "missing original numeric window art")
	return ImageTexture.create_from_image(image)
