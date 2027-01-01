extends CanvasLayer
## The original 委任 form for creating, changing and releasing a corps.

signal prepared(plan: Dictionary)

const CampaignButton := preload("res://presentation/hud/campaign_button.gd")
const Corps = preload("res://core/commands/corps_assignment.gd")
const Land = preload("res://core/commands/transfer_selection.gd")
const CorpsRows = preload("res://presentation/menu/corps_list_rows.gd")
const BuildingRows = preload("res://presentation/menu/transfer_destination_rows.gd")
const RealmRows = preload("res://presentation/menu/instigation_realm_rows.gd")
const Catalog = preload("res://presentation/menu/sortie_target_list.gd")
const Number = preload("res://presentation/menu/number_dialog.gd")
const Art := "res://imported/development/"
const Shared := "res://imported/patrol/"
const Operations := ["add", "edit", "remove"]
const Policies := ["delegate", "develop", "conquer_realm", "conquer_site"]

var _root := MapView.WindowPlayback.modal_surface()
var _operation_menu := MapView.WindowPlayback.modal_surface()
var _policy_menu := MapView.WindowPlayback.modal_surface()
var _portrait := PatrolPersonView.new()
var _catalog := Catalog.new()
var _number := Number.new()
var _font: OriginalFont
var _terrain: RefCounted
var _data: Dictionary
var _state: GameState
var _site: RefCounted
var _origin: Vector2
var _operation := 0
var _corps := -1
var _selected: Array[int] = []
var _governor := -1
var _policy := -1
var _target := -1
var _supplies := Vector2i.ZERO
var _picking := ""
var _editing_food := false
var _buttons: Dictionary = {}
var _values: Dictionary = {}
var _operation_buttons: Array[TextureButton] = []
var _policy_buttons: Array[TextureButton] = []


func setup(font: OriginalFont, terrain: RefCounted) -> void:
	_font = font
	_terrain = terrain
	var layouts: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/original/art/development-dialog-rules.json"))
	_data = layouts["corps"]
	var rect: Array = _data["content_rect"]
	_origin = Vector2(rect[0], rect[1])
	layer = 30
	_modal(_root, _root.hide)
	_picture(_root, Art + "corps_frame.png", _origin - Vector2(64, 80))
	_picture(_root, Art + "corps_title.png", _origin + Vector2(16, -60))
	_picture(_root, Art + "corps_window_help.png", Vector2(0, 736))
	for id in range(1100, 1120):
		if id in [1106, 1107]:
			continue
		if id >= 1108:
			_picture(_root, Art + "corps_value_%d.png" % id, _position(id))
		_values[id] = _picture(_root, "", _position(id))
	for field: Array in [[1100, "governor"], [1101, "objective"], [1102, "corps"], [1103, "court"], [1104, "officers"], [1105, "soldiers"]]:
		_write(field[0], _caption(_data, field[1]))
	_portrait.position = _position(2200)
	_root.add_child(_portrait)
	_portrait.setup(font)
	var commands := [_choose_operation, _choose_cities, _choose_policy, _choose_supplies.bind(false), _choose_supplies.bind(true)]
	for index in commands.size():
		var id := 1000 + index
		var roles := ["operation", "cities", "policy", "funds", "food"]
		_buttons[id] = _button(_root, Art + "corps_" + roles[index] + "_button_", _position(id), commands[index])
	var footer := Vector2(rect[2], rect[3]) + Vector2(0, 20)
	_buttons[3001] = _button(_root, Shared + "button_3001_", footer - Vector2(210, 0), _confirm)
	_buttons[3002] = _button(_root, Shared + "button_3002_", footer - Vector2(122, 0), _root.hide)
	_operation_buttons = _choice_menu(_operation_menu, "corps_operation", layouts["corps_operation"], Operations, _select_operation)
	_policy_buttons = _choice_menu(_policy_menu, "corps_policy", layouts["corps_policy"], Policies, _select_policy)
	_data["policies"] = layouts["corps_policy"]["captions"]
	_data["operations"] = layouts["corps_operation"]["captions"]
	add_child(_catalog)
	_catalog.setup(font)
	_catalog.closed.connect(_selected_target)
	_catalog.subset_closed.connect(_selected_cities)
	add_child(_number)
	_number.setup(font)
	_number.closed.connect(func(accepted: bool, value: int) -> void:
		if accepted:
			if _editing_food:
				_supplies.y = value
			else:
				_supplies.x = value
			_refresh())


func open(state: GameState, origin: RefCounted) -> bool:
	if not Corps.available(state, state.player_force):
		return false
	_state = state
	_site = origin
	_use_corps(-1, 0)
	_root.show()
	return true


func is_active() -> bool:
	return _root.visible or _operation_menu.visible or _policy_menu.visible or _catalog._root.visible


func _choose_operation() -> void:
	var count := Corps.corps_ids(_state, _state.player_force).size()
	_operation_buttons[0].disabled = count >= 7 or Corps.city_choices(_state, _state.player_force).is_empty()
	_operation_buttons[1].disabled = count == 0
	_operation_buttons[2].disabled = count == 0
	_operation_menu.show()


func _select_operation(index: int) -> void:
	_operation_menu.hide()
	if index == 0:
		_use_corps(-1, index)
		return
	var ids := Corps.corps_ids(_state, _state.player_force)
	var rows := CorpsRows.new(_state, ids, _data["policies"])
	_picking = "edit" if index == 1 else "remove"
	if _catalog.open_catalog(rows, ids, "corps_corps_targets_", 140, null, true):
		_root.hide()


func _use_corps(id: int, operation: int) -> void:
	_corps = id
	_operation = operation
	_selected.clear()
	_policy = -1
	_target = -1
	_governor = -1
	_supplies = Vector2i.ZERO
	var prior: GameState.Force = _state.forces.get(id)
	if prior != null:
		for city: GameState.City in _state.cities.values():
			if city.owner == id:
				_selected.append(city.id)
		_governor = prior.ruler
		_policy = prior.corps_policy
		_target = maxi(prior.corps_target_force, prior.corps_target_site)
		_supplies = Vector2i(prior.funds, prior.food)
	elif operation == 0:
		var candidates := Corps.city_choices(_state, _state.player_force, _corps)
		if candidates.size() == 1:
			_selected_cities(true, candidates)
	_refresh()


func _choose_cities() -> void:
	var ids := Corps.city_choices(_state, _state.player_force, _corps)
	var selection := Land.new(_state, _state.player_force, _site.location_id, _terrain)
	var rows := BuildingRows.new(selection, "corps_city")
	if _catalog.open_catalog(rows, ids, "corps_city_targets_", 40, _selected):
		_root.hide()


func _selected_cities(accepted: bool, ids: Array[int]) -> void:
	_root.show()
	if not accepted:
		return
	_selected.assign(ids)
	var candidates := Corps.governors(_state, _state.player_force, _corps, _selected)
	if _governor not in candidates:
		_governor = candidates[0] if not candidates.is_empty() else -1
	if _operation == 0:
		var totals := Corps.district_totals(_state, _state.player_force, _corps, _selected)
		_supplies = Corps.suggested_supplies(Corps.available_supplies(_state, _state.player_force), totals[0], totals[1])
	_refresh()


func _choose_policy() -> void:
	_policy_buttons[2].disabled = _objective_realms().is_empty()
	_policy_buttons[3].disabled = _objective_sites().is_empty()
	_policy_menu.show()


func _select_policy(index: int) -> void:
	_policy_menu.hide()
	if index < 2:
		_policy = index
		_target = -1
		_refresh()
		return
	var rows: RefCounted
	var ids: Array[int]
	if index == 2:
		ids = _objective_realms()
		rows = RealmRows.new(_state, _terrain, _site, ids, "corps_realm", _state.player_force)
		_picking = "realm"
	else:
		ids = _objective_sites()
		var selection := Land.new(_state, _state.player_force, _site.location_id, _terrain)
		rows = BuildingRows.new(selection, "corps_site")
		_picking = "site"
	if _catalog.open_catalog(rows, ids, "corps_%s_targets_" % _picking, 130 if index == 2 else 0):
		_root.hide()


func _selected_target(accepted: bool, id: int, _map: bool) -> void:
	_root.show()
	if not accepted:
		return
	match _picking:
		"edit", "remove":
			_use_corps(id, 1 if _picking == "edit" else 2)
		"realm", "site":
			_policy = Corps.Policy.CONQUER_REALM if _picking == "realm" else Corps.Policy.CONQUER_SITE
			_target = id
			_refresh()


func _objective_realms() -> Array[int]:
	var result: Array[int] = []
	for court: GameState.Force in _state.forces.values():
		if Corps.can_target_realm(_state, _state.player_force, court.id):
			result.append(court.id)
	return result


func _objective_sites() -> Array[int]:
	var result: Array[int] = []
	for id in 250:
		if Corps.can_target_site(_state, _state.player_force, id):
			result.append(id)
	return result


func _choose_supplies(food: bool) -> void:
	_editing_food = food
	var available := Corps.available_supplies(_state, _state.player_force, _corps)
	var capacity := available.y if food else available.x
	var amount := _supplies.y if food else _supplies.x
	_number.open(0, mini(capacity, 1000000), amount, _caption(_data, "food" if food else "funds"))


func _refresh() -> void:
	var prior := Corps.available_supplies(_state, _state.player_force, _corps)
	_write(1108, _caption_value(_data["operations"], Operations[_operation]))
	var cities := PackedByteArray()
	if _selected.size() == 1:
		cities = _state.cities[_selected[0]].name_code
	elif _selected.size() > 1:
		var format := _caption(_data, "city_count")
		cities = format.hex_encode().replace("2564", str(_selected.size()).to_ascii_buffer().hex_encode()).hex_decode()
	_write(1109, cities)
	_write(1110, _caption_value(_data["policies"], Policies[_policy]) if _policy >= 0 else PackedByteArray())
	var objective := PackedByteArray()
	if _policy == Corps.Policy.CONQUER_REALM:
		objective = _state.force_name_bytes(_target)
	elif _policy == Corps.Policy.CONQUER_SITE and _state.building(_target) != null:
		objective = _state.building(_target).name_code
	_write(1111, objective)
	var totals := Corps.district_totals(_state, _state.player_force, _corps, _selected)
	var delegated := totals[0]
	var combined := totals[1]
	var values := [_supplies.x, prior.x - _supplies.x, _supplies.y, prior.y - _supplies.y,
		delegated.x, combined.x - delegated.x, delegated.y, combined.y - delegated.y]
	for index in values.size():
		_write(1112 + index, str(values[index]).to_ascii_buffer())
	_portrait.visible = _governor >= 0
	if _governor >= 0:
		_portrait.set_person(_state, _state.persons[_governor])
	_buttons[1000].disabled = Corps.corps_ids(_state, _state.player_force).is_empty()
	_buttons[1001].disabled = _operation == 2
	_buttons[1002].disabled = _operation == 2 or _governor < 0
	_buttons[1003].disabled = _operation == 2 or _governor < 0 or prior.x == 0
	_buttons[1004].disabled = _operation == 2 or _governor < 0 or prior.y == 0
	var policy_valid := _policy >= 0
	if _policy == Corps.Policy.CONQUER_REALM:
		policy_valid = Corps.can_target_realm(_state, _state.player_force, _target)
	elif _policy == Corps.Policy.CONQUER_SITE:
		policy_valid = Corps.can_target_site(_state, _state.player_force, _target)
	_buttons[3001].disabled = _corps < 0 if _operation == 2 else (_governor < 0 or not policy_valid)


func _confirm() -> void:
	if _buttons[3001].disabled:
		return
	var result := Corps.prepare(_state, _corps, _selected, _governor, _policy, _target, _supplies, _operation == 2)
	if result["error"] != OK:
		push_error("Corps assignment failed: %s" % error_string(result["error"]))
		return
	result["operation"] = _operation
	_root.hide()
	prepared.emit(result)


func _choice_menu(modal: Control, key: String, data: Dictionary, roles: Array, select: Callable) -> Array[TextureButton]:
	_modal(modal, modal.hide)
	var rect: Array = data["content_rect"]
	var origin := Vector2(rect[0], rect[1])
	var prefix := Art + key + "_"
	_picture(modal, prefix + "frame.png", origin)
	var title := _picture(modal, "", origin + Vector2(16, 12))
	title.texture = ImageTexture.create_from_image(_font.render(_caption(data, "title"), 16, 7))
	_picture(modal, prefix + "help.png", Vector2(0, 736))
	var buttons: Array[TextureButton] = []
	for i in roles.size():
		var pos: Array = data["controls"][str(1000 + i)]["position"]
		buttons.append(_button(modal, prefix + roles[i] + "_button_", origin + Vector2(pos[0], pos[1]), select.bind(i)))
	return buttons


func _modal(control: Control, cancel: Callable) -> void:
	add_child(control)
	control.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT and event.pressed:
			cancel.call()
			control.accept_event())
	control.hide()


func _caption(data: Dictionary, role: String) -> PackedByteArray:
	return _caption_value(data["captions"], role)


static func _caption_value(captions: Dictionary, role: String) -> PackedByteArray:
	return String(captions[role]["text"]["raw_hex"]).hex_decode().slice(0, -1)


func _position(id: int) -> Vector2:
	var point: Array = _data["controls"][str(id)]["position"]
	return _origin + Vector2(point[0], point[1])


func _write(id: int, raw: PackedByteArray) -> void:
	var label: TextureRect = _values[id]
	var extent: Array = _data["controls"][str(id)]["size"]
	_font.set_label(label, raw)
	label.position = _position(id) + Vector2((int(extent[0]) - _font.measure(raw, 16)) / 2, (int(extent[1]) - 16) / 2)


func _picture(parent: Control, path: String, point: Vector2) -> TextureRect:
	var rect := TextureRect.new()
	if not path.is_empty():
		rect.texture = _texture(path)
	rect.position = point
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(rect)
	return rect


func _button(parent: Control, prefix: String, point: Vector2, pressed: Callable) -> TextureButton:
	var button := CampaignButton.new()
	button.position = point
	button.texture_normal = _texture(prefix + "0.png")
	button.texture_hover = _texture(prefix + "1.png")
	button.texture_pressed = _texture(prefix + "2.png")
	button.texture_disabled = _texture(prefix + "4.png")
	button.activated.connect(pressed.unbind(1))
	parent.add_child(button)
	return button


static func _texture(path: String) -> Texture2D:
	return ImageTexture.create_from_image(OriginalImage.load_png(path))
