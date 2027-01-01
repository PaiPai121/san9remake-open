extends CanvasLayer
## Coordinates the deployed army's command menu, map picker and the
## original compact or full policy confirmation.

signal prepared(plan: Dictionary)
signal help_requested(topic: int)

const CampaignButton := preload("res://presentation/hud/campaign_button.gd")
const Order := preload("res://core/commands/field_advance_order.gd")
const Target := preload("res://presentation/menu/sortie_target_dialog.gd")
const FullPolicy := preload("res://presentation/menu/sortie_settings_dialog.gd")
const Confirmation := preload("res://presentation/menu/sortie_confirmation.gd")
const TargetConfirmation := preload("res://core/commands/sortie_target_confirmation.gd")
const BuildingNames := preload("res://core/data/building_names.gd")
const TransportPolicy := preload("res://presentation/menu/transport_policy_dialog.gd")
const DIR := "res://imported/field_order/"
const SORTIE := "res://imported/sortie/"
const SHARED := "res://imported/patrol/"

var _font: OriginalFont
var _terrain: RefCounted
var _rules: Dictionary
var _order: RefCounted
var _target := Target.new()
var _menu := Control.new()
var _menu_point := Vector2.ZERO
var _menu_box := Control.new()
var _advance_box := Control.new()
var _transport_box := Control.new()
var _retreat: CampaignButton
var _advance: CampaignButton
var _attack: CampaignButton
var _transport: CampaignButton
var _advance_settings := FullPolicy.new()
var _warning := Confirmation.new()
var _warnings: Array = []
var _warning_index := 0
var _settings := MapView.WindowPlayback.modal_surface()
var _confirm: CampaignButton
var _allow_buttons: Array[TextureButton] = []
var _positions: Dictionary = {}
var _values: Dictionary = {}
var _origin: Vector2i
var _target_id := -1
var _allow_retreat := false
var _header_text := TextureRect.new()
var _transport_settings := TransportPolicy.new()


func setup(font: OriginalFont, terrain: CampaignTerrain) -> void:
	_font = font
	_terrain = terrain
	_rules = JSON.parse_string(FileAccess.get_file_as_string("res://assets/original/art/sortie-dialog-rules.json"))["field_return_settings"]
	_origin = Vector2i(int(_rules["content_bounds"][0]), int(_rules["content_bounds"][1]))
	layer = 30
	add_child(_target)
	_target.setup(font, terrain)
	_target.selected.connect(_target_selected)
	_target.cancelled.connect(_clear)
	add_child(_warning)
	_warning.setup(font)
	_warning.answered.connect(func(accepted: bool) -> void:
		if accepted:
			_show_next_warning()
		else:
			_back_to_map())
	add_child(_advance_settings)
	_advance_settings.setup(font, terrain, true)
	_advance_settings.help_requested.connect(func() -> void: help_requested.emit(43))
	_advance_settings.closed.connect(func(accepted: bool) -> void:
		if accepted:
			_apply()
		else:
			_back_to_map())
	_menu.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_menu)
	_menu.hide()
	_menu.resized.connect(_place_menu)
	_menu.add_child(_menu_box)
	_add_image(_menu_box, DIR + "menu.png", Vector2i.ZERO)
	_retreat = _button(_menu_box, DIR + "retreat_", Vector2i(11, 16))
	_retreat.activated.connect(_open_targets.bind(Order.ADVANCE).unbind(1))
	_menu.add_child(_advance_box)
	_add_image(_advance_box, DIR + "advance_menu.png", Vector2i.ZERO)
	_attack = _button(_advance_box, DIR + "attack_", Vector2i(11, 16))
	_attack.activated.connect(_open_targets.bind(Order.ATTACK).unbind(1))
	_advance = _button(_advance_box, DIR + "advance_", Vector2i(11, 44))
	_advance.activated.connect(_open_targets.bind(Order.ADVANCE).unbind(1))
	_menu.add_child(_transport_box)
	_add_image(_transport_box, DIR + "transport_menu.png", Vector2i.ZERO)
	_transport = _button(_transport_box, DIR + "transport_", Vector2i(11, 16))
	_transport.activated.connect(_open_targets.bind(Order.TRANSPORT).unbind(1))
	_menu.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.pressed:
			_clear())
	add_child(_settings)
	_settings.hide()
	_add_image(_settings, DIR + "settings.png", _origin - Vector2i(64, 80))
	_add_image(_settings, SORTIE + "settings_title.png", _origin + Vector2i(16, -60))
	for control: Dictionary in _rules["controls"]:
		var id := int(control["id"])
		var position := _origin + Vector2i(int(control["position"][0]), int(control["position"][1]))
		_positions[id] = position
		if id in [1101, 1102, 1103, 1104, 1105, 1106]:
			_add_image(_settings, DIR + "control_%d.png" % id, position)
		if id in [1100, 1104, 1105, 1106]:
			var value := TextureRect.new()
			value.mouse_filter = Control.MOUSE_FILTER_IGNORE
			_settings.add_child(value)
			_values[id] = value
		elif id in [1000, 1001]:
			_allow_buttons.append(_retreat_choice(_settings, position, id == 1000))
	_add_image(_settings, DIR + "separator.png", _positions[2600])
	_values[1100].add_child(_header_text)
	_header_text.position = Vector2(16, 8)
	_header_text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_confirm = _button(_settings, SHARED + "button_3001_", _origin + Vector2i(126, 180))
	_confirm.activated.connect(_apply.unbind(1))
	_button(_settings, SHARED + "button_3002_", _origin + Vector2i(214, 180)).activated.connect(_back_to_map.unbind(1))
	_button(_settings, SORTIE + "settings_icon_3004_", _origin + Vector2i(328, -36)).activated.connect(_back_to_map.unbind(1))
	_button(_settings, SORTIE + "settings_icon_3003_", _origin + Vector2i(296, -56)).activated.connect(func(_at: Vector2) -> void: help_requested.emit(44))
	_settings.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT:
			_back_to_map())
	var transport_layout: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/original/art/development-dialog-rules.json"))["transport"]
	add_child(_transport_settings)
	_transport_settings.setup(font, transport_layout, "redirect")
	_transport_settings.confirmed.connect(func(allow: bool) -> void:
		_order.allow_retreat = allow
		_apply())
	_transport_settings.cancelled.connect(_back_to_map)
	_transport_settings.help_requested.connect(help_requested.emit)


func _retreat_choice(parent: Control, position: Vector2i, allowed: bool) -> CampaignButton:
	var toggle := _button(parent, SORTIE + "settings_toggle_", position)
	var label := TextureRect.new()
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	toggle.add_child(label)
	toggle.activated.connect(func(_at: Vector2) -> void:
		_allow_retreat = allowed
		_refresh_settings())
	return toggle


func is_active() -> bool:
	return _order != null


func open(state: GameState, army_id: int, point: Vector2) -> void:
	_order = Order.new(state, army_id)
	var transport: bool = _order.order_type == Order.TRANSPORT
	_menu_box.visible = not transport and _order.compact_retreat
	_advance_box.visible = not transport and not _order.compact_retreat
	_transport_box.visible = transport
	var action := _transport if transport else (_retreat if _order.compact_retreat else _advance)
	_menu_point = point
	var available: bool = _order.available()
	action.disabled = not available or not _has_targets()
	if _advance_box.visible:
		_order.order_type = Order.ATTACK
		_attack.disabled = not available or not _has_targets()
		_order.order_type = Order.ADVANCE
	_menu.show()
	_place_menu()


func _place_menu() -> void:
	if not _menu.visible:
		return
	var box := _transport_box if _transport_box.visible else (_menu_box if _menu_box.visible else _advance_box)
	box.position = Vector2(clampf(_menu_point.x - 13, 268, _menu.size.x - 90), clampf(_menu_point.y - 18, 112, 490))


func choose_target(target_id: int) -> void:
	_target.choose_target(target_id)


func _has_targets() -> bool:
	return not (_order.city_targets().is_empty() and _order.facility_targets().is_empty() and _order.army_targets().is_empty())


func _open_targets(order_type: int) -> void:
	_order.order_type = order_type
	_menu.hide()
	var army: GameState.Army = _order.state.armies[_order.army_id]
	var objective := army.target_army if army.target_army >= 0 else army.target_building
	if _order.compact_retreat and _order.state.building(objective) == null:
		_target.open(_order, "facilities")
	else:
		_target.open(_order, "sortie", false, objective, army.route_waypoint)


func _target_selected(target_id: int) -> void:
	_target_id = target_id
	if _order.order_type != Order.ATTACK:
		_choose_settings()
		return
	var check := TargetConfirmation.prepare(_order, target_id)
	if check["error"] != OK:
		_back_to_map()
		return
	_warnings = check["warnings"]
	_warning_index = 0
	_show_next_warning()


func _show_next_warning() -> void:
	if _warning_index == _warnings.size():
		_choose_settings()
		return
	var message := TargetConfirmation.message(_order.state, _warnings[_warning_index])
	if message["error"] == OK and _warning.open_question(message["text"]):
		_warning_index += 1
	else:
		_back_to_map()


func _choose_settings() -> void:
	if _order.order_type == Order.TRANSPORT:
		_show_transport_settings()
		return
	if not _order.compact_retreat:
		if not _advance_settings.open(_order, _target_id):
			_back_to_map()
		return
	var travel: Dictionary = _order.travel_days(_terrain, _target_id)
	if travel["error"] != OK:
		_back_to_map()
		return
	var state: GameState = _order.state
	var header: PackedByteArray = _order.heading(_literal("header"), _literal("unit_suffix"))
	var width := header.size() * 8 + 32
	var background: TextureRect = _values[1100]
	background.texture = _texture(DIR + "header_%d.png" % width)
	background.reset_size()
	background.position = Vector2(_positions[1100])
	_font.set_label(_header_text, header)
	_set_value(1104, 136, _replace(_literal("eta"), 100, ("%3d" % int(travel["days"])).to_ascii_buffer()))
	_set_value(1105, 80, _literal("advance_command"))
	_set_value(1106, 160, BuildingNames.full_name(state, state.building(_target_id)))
	_allow_retreat = _order.allow_retreat
	_refresh_settings()
	_settings.show()


func _show_transport_settings() -> void:
	var travel: Dictionary = _order.travel_days(_terrain, _target_id)
	if travel["error"] != OK:
		_back_to_map()
		return
	var heading: PackedByteArray = _order.heading(_transport_settings.caption("order_unit"), _literal("unit_suffix"))
	var site := BuildingNames.full_name(_order.state, _order.state.building(_target_id))
	var same_destination: bool = not _order.changes_order(_target_id, _order.attack_nearby, _order.allow_retreat, _order.pursue, _order.attack_after)
	_transport_settings.open(heading, site, int(travel["days"]), _order.allow_retreat, same_destination)


func _refresh_settings() -> void:
	for index in 2:
		var selected := _allow_retreat == (index == 0)
		var button := _allow_buttons[index]
		button.texture_normal = _texture(SORTIE + "settings_toggle_%d.png" % (0 if selected else 1))
		button.texture_hover = _texture(SORTIE + "settings_toggle_%d.png" % (0 if selected else 2))
		button.texture_pressed = _texture(SORTIE + "settings_toggle_0.png")
		var label := button.get_child(0) as TextureRect
		var raw := _literal("allow" if index == 0 else "forbid")
		label.texture = ImageTexture.create_from_image(_font.render(raw, 16, 7 if selected else 15, 5 if selected else 0))
		label.position = Vector2((Vector2i(80, 32) - Vector2i(_font.measure(raw, 16), 16)) / 2 + (Vector2i(2, 2) if selected else Vector2i.ZERO) - Vector2i.ONE)
	_confirm.disabled = not _order.changes_order(_target_id, _order.attack_nearby, _allow_retreat, _order.pursue, _order.attack_after)


func _apply() -> void:
	if _order.compact_retreat:
		_order.allow_retreat = _allow_retreat
	var plan: Dictionary = _order.prepare(_terrain, _target_id)
	if plan["error"] != OK:
		_back_to_map()
		return
	_clear()
	prepared.emit(plan)


func _back_to_map() -> void:
	_settings.hide()
	_transport_settings.hide()
	_target.open(_order, "sortie", true)


func _clear() -> void:
	_settings.hide()
	_transport_settings.hide()
	_menu.hide()
	_order = null


func cancel_map_picker() -> bool:
	if not _target._root.visible or _target._list._root.visible:
		return false
	_target.cancel()
	return true


func _set_value(id: int, width: int, raw: PackedByteArray) -> void:
	var value: TextureRect = _values[id]
	var glyph_size := 16 if _font.measure(raw, 16) <= width else 12
	_font.set_label(value, raw, glyph_size)
	value.position = Vector2(Vector2i(_positions[id]) + (Vector2i(width, 32) - Vector2i(value.texture.get_size() if value.texture != null else Vector2.ZERO)) / 2)


func _literal(key: String) -> PackedByteArray:
	return String(_rules["literals_hex"][key]).hex_decode()


static func _replace(raw: PackedByteArray, terminal: int, replacement: PackedByteArray) -> PackedByteArray:
	var marker := raw.find(37)
	var last := raw.find(terminal, marker + 1)
	return raw.slice(0, marker) + replacement + raw.slice(last + 1)


static func _button(parent: Control, prefix: String, position: Vector2i) -> CampaignButton:
	var button := CampaignButton.new()
	button.position = Vector2(position)
	button.texture_normal = _texture(prefix + "0.png")
	button.texture_hover = _texture(prefix + "1.png")
	button.texture_pressed = _texture(prefix + "2.png")
	if FileAccess.file_exists(prefix + "4.png"):
		button.texture_disabled = _texture(prefix + "4.png")
	parent.add_child(button)
	return button


static func _add_image(parent: Control, file: String, position: Vector2i) -> void:
	var image := TextureRect.new()
	image.texture = _texture(file)
	image.position = Vector2(position)
	image.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(image)


static func _texture(file: String) -> Texture2D:
	return ImageTexture.create_from_image(OriginalImage.load_png(file))
