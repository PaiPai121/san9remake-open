extends CanvasLayer
## The full policy dialog for a city sortie or a deployed army. Values stay
## local until accepted.

signal closed(accepted: bool)
signal help_requested

const CampaignButton := preload("res://presentation/hud/campaign_button.gd")
const BuildingNames = preload("res://core/data/building_names.gd")
const NumberDialog = preload("res://presentation/menu/number_dialog.gd")
const DIR := "res://imported/sortie/"
const SHARED := "res://imported/patrol/"
const FIELD_DIR := "res://imported/field_order/"

var selection: RefCounted
var target_id := -1
var _font: OriginalFont
var _terrain: RefCounted
var _rules: Dictionary
var _field_literals: Dictionary
var _unit_suffix: PackedByteArray
var _field := false
var _origin: Vector2i
var _root := MapView.WindowPlayback.modal_surface()
var _number: NumberDialog
var _header := TextureRect.new()
var _header_text: TextureRect
var _execute: CampaignButton
var _help: CampaignButton
var _values: Dictionary = {}
var _toggles: Array[TextureButton] = []
var _toggle_text: Array[TextureRect] = []
const TOGGLE_NAMES := ["attack", "ignore", "allow", "forbid", "allow", "forbid", "attack", "withdraw"]
var _toggle_faces: Array[Texture2D] = []
var _captions: Dictionary[String, Texture2D] = {}
var _toggle_hover: Array[bool] = []
var _options: Array[bool] = []
var _delay := 0


func setup(font: OriginalFont, terrain: RefCounted, deployed_army := false) -> void:
	_font = font
	_terrain = terrain
	_field = deployed_army
	var descriptors: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/original/art/sortie-dialog-rules.json"))
	_rules = descriptors["final_settings"]
	_unit_suffix = String(descriptors["target_picker"]["military_list"]["unit_suffix_hex"]).hex_decode()
	var bounds: Array = descriptors["field_order_settings"]["content_bounds"] if _field else _rules["content_bounds"]
	var hidden: Array = descriptors["field_order_settings"]["hidden_controls"] if _field else []
	_origin = Vector2i(int(bounds[0]), int(bounds[1]))
	var footer := int(bounds[3]) - _origin.y + 20
	layer = 30
	add_child(_root)
	_root.hide()
	_add_image(FIELD_DIR + "advance_settings.png" if _field else DIR + "settings_frame.png", _origin - Vector2i(64, 80))
	_add_image(DIR + "settings_title.png", _origin + Vector2i(16, -60))
	_add_image(DIR + "settings_separator.png", _origin + Vector2i(0, 40))
	for control: Dictionary in _rules["controls"]:
		var id := int(control["id"])
		if id in hidden:
			continue
		var position := _origin + Vector2i(int(control["position"][0]), int(control["position"][1]))
		if id >= 1101 and id <= 1106:
			_add_image(DIR + "settings_label_%d.png" % id, position)
		elif id == 1107:
			_add_image(DIR + "settings_force_label.png", position)
			_add_text(position, Vector2i(48, 24), _literal("force"))
		elif id >= 1108 and id <= 1112:
			_add_image(DIR + "settings_value_%d.png" % id, position)
			var text := TextureRect.new()
			text.mouse_filter = Control.MOUSE_FILTER_IGNORE
			_root.add_child(text)
			_values[id] = text
		elif id >= 1000 and id <= 1007:
			_add_toggle(id, position)
	_header.position = Vector2(_origin)
	_header.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_header)
	if _field:
		_field_literals = descriptors["field_return_settings"]["literals_hex"]
		_header_text = TextureRect.new()
		_header_text.position = Vector2(16, 8)
		_header_text.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_header.add_child(_header_text)
	else:
		_number = NumberDialog.new()
		add_child(_number)
		_number.setup(font)
		_number.closed.connect(func(accepted: bool, value: int) -> void:
			if accepted:
				_delay = value
				_refresh_delay())
		var delay_button := _button(DIR + "settings_button_1008_", _origin + Vector2i(0, 288))
		delay_button.activated.connect(func(_at: Vector2) -> void: _number.open(0, 9, _delay, _literal("delay")))
	_execute = _button(SHARED + "button_3001_", _origin + Vector2i(206, footer))
	_execute.texture_disabled = _texture(SHARED + "button_3001_4.png")
	_execute.activated.connect(_confirm.unbind(1))
	var cancel := _button(SHARED + "button_3002_", _origin + Vector2i(294, footer))
	cancel.activated.connect(func(_at: Vector2) -> void: _finish(false))
	var close := _button(DIR + "settings_icon_3004_", _origin + Vector2i(408, -36))
	close.activated.connect(func(_at: Vector2) -> void: _finish(false))
	_help = _button(DIR + "settings_icon_3003_", _origin + Vector2i(376, -56))
	_help.activated.connect(func(_at: Vector2) -> void: help_requested.emit())
	_root.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton and not event.is_canceled() and event.button_index == MOUSE_BUTTON_RIGHT and event.pressed == _field:
			get_viewport().set_input_as_handled()
			_finish(false))
	_root.hide()


func open(source: RefCounted, objective: int) -> bool:
	var travel: Dictionary = source.travel_days(_terrain, objective)
	if travel["error"] != OK:
		return false
	selection = source
	target_id = objective
	_options.assign([source.attack_nearby, source.allow_retreat, source.pursue, source.attack_after])
	_delay = source.departure_delay
	if _field:
		var text: PackedByteArray = source.heading(String(_field_literals["header"]).hex_decode(), String(_field_literals["unit_suffix"]).hex_decode())
		_header.texture = _texture(FIELD_DIR + "header_%d.png" % (text.size() * 8 + 32))
		_font.set_label(_header_text, text)
	else:
		_header.texture = _texture(DIR + "settings_city_%d.png" % source.city_id)
		_refresh_delay()
	_header.reset_size()
	var target: RefCounted = source.state.armies[objective] if objective >= 250 else source.state.building(objective)
	var target_name: PackedByteArray
	if target is GameState.Army:
		var leader: GameState.Person = source.state.persons[target.officers[0]]
		target_name = leader.surname_code + leader.given_name_code + _unit_suffix
	else:
		target_name = BuildingNames.full_name(source.state, target)
	var same := objective < 250 and preload("res://core/commands/army_order.gd").can_advance_to(source.state, source.force_id, target)
	_set_value(1108, _format("eta", int(travel["days"])))
	_set_value(1109, _literal("advance_command" if same else "attack_command"))
	_set_value(1110, target_name)
	_set_value(1111, source.state.force_name_bytes(target.owner) if source.state.forces.has(target.owner) else PackedByteArray())
	for index in _toggles.size():
		_toggle_hover[index] = false
		_refresh_toggle(index)
	_refresh_execute()
	_root.show()
	return true


func _refresh_delay() -> void:
	_set_value(1112, _format("delay_format", _delay))


func _refresh_toggle(index: int) -> void:
	var selected := _options[index / 2] == (index % 2 == 0)
	var button := _toggles[index]
	button.texture_normal = _toggle_faces[0 if selected else 1]
	button.texture_hover = _toggle_faces[0 if selected else 2]
	var hovered := _toggle_hover[index]
	var style := (7 if hovered else 13) if selected else (13 if hovered else 15)
	var name_key: String = TOGGLE_NAMES[index]
	var key := "%s_%d" % [name_key, style]
	if not _captions.has(key):
		var outline := 0 if style == 15 else 5
		_captions[key] = ImageTexture.create_from_image(_font.render(_literal(name_key), 16, style, outline))
	var text := _toggle_text[index]
	text.texture = _captions[key]
	text.reset_size()
	var width := _font.measure(_literal(name_key), 16)
	text.position = Vector2((Vector2i(80, 32) - Vector2i(width, 16)) / 2 + (Vector2i(2, 2) if selected else Vector2i.ZERO) - Vector2i.ONE)


func _refresh_execute() -> void:
	if _field:
		_execute.disabled = not selection.changes_order(target_id, _options[0], _options[1], _options[2], _options[3])


func _add_toggle(id: int, position: Vector2i) -> void:
	if _toggle_faces.is_empty():
		for face in 3:
			_toggle_faces.append(_texture(DIR + "settings_toggle_%d.png" % face))
	var index := id - 1000
	var button := CampaignButton.new()
	button.mouse_filter = Control.MOUSE_FILTER_PASS
	button.position = Vector2(position)
	_root.add_child(button)
	button.texture_pressed = _toggle_faces[0]
	_toggles.append(button)
	_toggle_hover.append(false)
	var text := TextureRect.new()
	text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	button.add_child(text)
	_toggle_text.append(text)
	button.mouse_entered.connect(func() -> void: _toggle_hover[index] = true; _refresh_toggle(index))
	button.mouse_exited.connect(func() -> void: _toggle_hover[index] = false; _refresh_toggle(index))
	button.activated.connect(func(_at: Vector2) -> void:
		_options[index / 2] = index % 2 == 0
		_refresh_toggle(index)
		_refresh_toggle(index ^ 1)
		_refresh_execute())


func _confirm() -> void:
	if selection.set_orders(_options[0], _options[1], _options[2], _options[3], _delay) == OK:
		_finish(true)


func _finish(accepted: bool) -> void:
	_root.hide()
	closed.emit(accepted)


func _set_value(id: int, raw: PackedByteArray) -> void:
	var control := _control(id)
	var operand := int(control["operand"])
	var size := Vector2i(operand & 65535, operand >> 16)
	var position := _origin + Vector2i(int(control["position"][0]), int(control["position"][1]))
	var node: TextureRect = _values[id]
	var glyph_size := 16 if _font.measure(raw, 16) <= size.x else 12
	_font.set_label(node, raw, glyph_size)
	node.position = Vector2(position + (size - Vector2i(node.texture.get_size() if node.texture != null else Vector2.ZERO)) / 2)


func _control(id: int) -> Dictionary:
	for control: Dictionary in _rules["controls"]:
		if int(control["id"]) == id:
			return control
	return {}


func _format(key: String, number: int) -> PackedByteArray:
	var raw := _literal(key)
	var marker := raw.find(37)
	var end := marker + 1
	while end < raw.size() and raw[end] != 100:
		end += 1
	assert(marker >= 0 and end < raw.size())
	var value := ("%3d" % number if key == "eta" else str(number)).to_ascii_buffer()
	return raw.slice(0, marker) + value + raw.slice(end + 1)


func _literal(key: String) -> PackedByteArray:
	return String(_rules["literals_hex"][key]).hex_decode()


func _button(prefix: String, position: Vector2i) -> CampaignButton:
	var button := CampaignButton.new()
	button.mouse_filter = Control.MOUSE_FILTER_PASS
	button.position = Vector2(position)
	button.texture_normal = _texture(prefix + "0.png")
	button.texture_hover = _texture(prefix + "1.png")
	button.texture_pressed = _texture(prefix + "2.png")
	_root.add_child(button)
	return button


func _add_text(position: Vector2i, extent: Vector2i, raw: PackedByteArray) -> void:
	var node := TextureRect.new()
	_font.set_label(node, raw)
	node.position = Vector2(position + (extent - Vector2i(_font.measure(raw, 16), 16)) / 2)
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(node)


func _add_image(path: String, position: Vector2i) -> void:
	var node := TextureRect.new()
	node.texture = _texture(path)
	node.position = Vector2(position)
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(node)


static func _texture(path: String) -> Texture2D:
	return ImageTexture.create_from_image(OriginalImage.load_png(path))
