extends CanvasLayer
## Original composition, map selection and retreat policy for an engineer unit.

signal prepared(plan: Dictionary)
signal cancelled

const CampaignButton := preload("res://presentation/hud/campaign_button.gd")
const BuildingNames = preload("res://core/data/building_names.gd")
const Construction = preload("res://core/commands/construction.gd")
const Commander = preload("res://core/rules/city_commander.gd")
const Feedback = preload("res://core/rules/battle_feedback.gd")
const Paths = preload("res://core/sim/campaign_path.gd")
const PersonList = preload("res://presentation/menu/person_selector.gd")
const TypeList = preload("res://presentation/menu/construction_type_list.gd")
const MapPicker = preload("res://presentation/menu/sortie_target_dialog.gd")
const Numbers = preload("res://presentation/menu/number_dialog.gd")
const ART := "res://imported/development/construction_"
const SHARED := "res://imported/patrol/"
const SORTIE := "res://imported/sortie/"

class Engineers extends RefCounted:
	var state: GameState
	var city_id: int
	var selector_open := true
	var selector_variant := "construction"
	var single_selection := false
	var selector_candidates: Array[int] = []
	var selector_selected: Array[int] = []

	func can_add() -> bool:
		return selector_selected.size() < 5

	func toggle(id: int) -> void:
		if id in selector_selected:
			selector_selected.erase(id)
		elif can_add():
			selector_selected.append(id)

	func move_selected_first() -> void:
		for id: int in selector_selected:
			selector_candidates.erase(id)
		selector_candidates = selector_selected + selector_candidates


var _font: OriginalFont
var _map: MapView
var _terrain: CampaignTerrain
var _state: GameState
var _source: RefCounted
var _candidates: Array[int] = []
var _officers: Array[int] = []
var _selected_type := -1
var _troops := 0
var _site := Vector2i(-1, -1)
var _waypoint := -1
var _arrival_days := 0
var _permit_retreat := true
var _spec: Dictionary
var _values: Dictionary = {}
var _composition := Control.new()
var _placement := Control.new()
var _policy := Control.new()
var _officer_list := PersonList.new()
var _type_list := TypeList.new()
var _numbers := Numbers.new()
var _officer_table: Array[TextureRect] = []
var _map_help: TextureRect
var _officer_button: TextureButton
var _troop_button: TextureButton
var _type_button: TextureButton
var _continue: TextureButton
var _execute: TextureButton
var _policy_buttons: Array[TextureButton] = []


func setup(font: OriginalFont, map: MapView) -> void:
	_font = font
	_map = map
	_terrain = map._terrain
	layer = 30
	_spec = JSON.parse_string(FileAccess.get_file_as_string("res://assets/original/art/development-dialog-rules.json"))["construction"]
	var origin := _window(_composition, "composition")
	_title(_composition, origin, "title")
	_help(_composition, 0x177d)
	_picture(_composition, origin + Vector2i(0, 280), null).texture = _text(_caption("funds"))
	_picture(_composition, origin + Vector2i(0, 320), null).texture = _text(_caption("morale"))
	_picture(_composition, origin + Vector2i(464, 56), null).texture = _text(_caption("leader"))
	_picture(_composition, origin + Vector2i(464, 88), null).texture = _text(_caption("rank"))
	for row in 5:
		_officer_table.append(_picture(_composition, origin + Vector2i(112, 56 + row * 26), null))
	_officer_button = _button(_composition, ART + "officer_button_", origin + Vector2i(0, 48), _choose_officers)
	_troop_button = _button(_composition, ART + "troops_button_", origin + Vector2i(0, 200), _choose_troops)
	_type_button = _button(_composition, ART + "facility_button_", origin + Vector2i(0, 240), _choose_type)
	_continue = _button(_composition, SHARED + "button_3001_", origin + Vector2i(430, 372), _pick_site)
	_button(_composition, SHARED + "button_3002_", origin + Vector2i(518, 372), _cancel)
	_button(_composition, SORTIE + "settings_icon_3004_", origin + Vector2i(600, -36), _cancel)
	_composition.gui_input.connect(_right_click.bind(_cancel))
	add_child(_placement)
	_placement.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_placement.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_picture(_placement, Vector2i.ZERO, _texture(ART + "map_title.png"))
	_picture(_placement, Vector2i(61, 12), _text(_caption("area"), 24, 14))
	_picture(_placement, Vector2i(896, 657), _texture(SORTIE + "target_background.png"))
	var picker_rules := MapPicker.button_rules()
	var cancel := MapPicker.create_button(font, picker_rules, picker_rules["buttons"][1])
	cancel.position = Vector2(922, 680)
	cancel.activated.connect(cancel_map_picker.unbind(1))
	_placement.add_child(cancel)
	_map_help = _help(_placement, 0x173c)
	_placement.hide()
	origin = _window(_policy, "policy")
	_title(_policy, origin, "policy_title")
	_help(_policy, 0x207d)
	for label: Array in [["command", 48], ["target", 88], ["retreat", 128]]:
		_picture(_policy, origin + Vector2i(0, int(label[1]) + 6), _text(_caption(label[0])))
	for index in 2:
		var control: Dictionary = _spec["windows"]["policy"]["controls"][str(1000 + index)]
		var position := Vector2i(int(control["position"][0]), int(control["position"][1]))
		var button := _button(_policy, SORTIE + "settings_toggle_", origin + position, _set_retreat.bind(index == 0))
		_picture(button, Vector2i.ZERO, null)
		_policy_buttons.append(button)
	_execute = _button(_policy, SHARED + "button_3001_", origin + Vector2i(206, 180), _dispatch)
	_button(_policy, SHARED + "button_3002_", origin + Vector2i(294, 180), _pick_site)
	_button(_policy, SORTIE + "settings_icon_3004_", origin + Vector2i(408, -36), _pick_site)
	_policy.gui_input.connect(_right_click.bind(_pick_site))
	add_child(_officer_list)
	_officer_list.setup(font)
	_officer_list.closed.connect(_officers_selected)
	add_child(_type_list)
	_type_list.setup(font, _spec["type_picker"])
	_type_list.chosen.connect(func(type: int) -> void:
		_selected_type = type
		_refresh_composition())
	add_child(_numbers)
	_numbers.setup(font)
	_numbers.closed.connect(func(accepted: bool, amount: int) -> void:
		if accepted:
			_troops = amount
			_refresh_composition())


func open(state: GameState, city_id: int) -> bool:
	var qualification := Construction.candidates(state, _terrain, state.player_force, city_id)
	if qualification["error"] != OK or not qualification["available"]:
		return false
	_state = state
	_source = state.building(city_id)
	_candidates.assign(qualification["people"])
	_candidates.sort_custom(func(first: int, second: int) -> bool:
		var a: GameState.Person = state.persons[first]
		var b: GameState.Person = state.persons[second]
		return _skill_priority(a) > _skill_priority(b))
	_officers.assign(_candidates if _candidates.size() == 1 else [])
	_troops = Construction.troops_limit(_state, _source, _officers)
	_selected_type = -1
	_refresh_composition()
	_composition.show()
	return true


func picking_site() -> bool:
	return _placement.visible


func update_map_pointer(point: Vector2) -> void:
	if not _placement.visible:
		return
	var world := _map.get_global_transform_with_canvas().affine_inverse() * point if point.is_finite() else Vector2.INF
	var legal := world.is_finite() and Construction.district_at(_state, _terrain, _selected_type, _map.geometry.cell_at(world)) >= 0
	_map.move_construction_preview(world, legal)


func cancel_map_picker() -> bool:
	if not _placement.visible:
		return false
	_placement.hide()
	_map.clear_construction_preview()
	_composition.show()
	return true


func choose_cell(cell: Vector2i) -> void:
	if not _placement.visible:
		return
	var district := Construction.district_at(_state, _terrain, _selected_type, cell)
	if district < 0:
		if _site.x >= 0 and _map.geometry.contains(cell):
			var waypoint := cell.y * _terrain.width + cell.x
			if waypoint != _waypoint and _terrain.can_use_waypoint(waypoint):
				_preview_site(_site, waypoint)
		return
	if _site != cell:
		if _preview_site(cell):
			_map_help.texture = _texture(ART + "help_17ed.png")
		return
	_placement.hide()
	_map.clear_construction_preview()
	_value("policy", 1100, _format("source", "%s", BuildingNames.short_name(_source)))
	_value("policy", 1104, _format("arrival", "%3d", ("%3d" % _arrival_days).to_ascii_buffer()))
	_value("policy", 1105, _format("construction_order", "%s", _type_name()))
	_value("policy", 1106, String(_terrain.construction_districts[district]["name_hex"]).hex_decode())
	_set_retreat(true)
	_policy.show()


func _preview_site(cell: Vector2i, waypoint := -1) -> bool:
	var route := Paths.new(_terrain).construction_route(_state, _source.location_id, cell, waypoint)
	if route["error"] != OK:
		return false
	_site = cell
	_waypoint = waypoint
	_arrival_days = int(route["days"])
	_map.show_construction_preview(cell, route["cells"], waypoint)
	return true


func _refresh_composition() -> void:
	_value("composition", 1100, _format("composition_source", "%s", BuildingNames.short_name(_source)))
	var leader := Commander.best_officer(_state, _officers)
	_value("composition", 1113, _officer_name(leader))
	var rank := -1 if leader < 0 else _state.persons[leader].rank as int
	var ranks: Array = JSON.parse_string(FileAccess.get_file_as_string(SHARED + "selector.json"))["rank_definitions"]
	_value("composition", 1114, String(ranks[rank]["name_hex"]).trim_suffix("00").hex_decode() if rank >= 0 else PackedByteArray())
	for row in _officer_table.size():
		var raw := _officer_name(_officers[row]) if row < _officers.size() else PackedByteArray()
		_officer_table[row].texture = _text(raw)
	var selected := _selected_type >= 0 and Construction.can_build_type(_state, _terrain, _source.owner, _selected_type, _officers)
	_value("composition", 1115, ("%d / %d" % [_troops, _source.soldiers]).to_ascii_buffer())
	_value("composition", 1116, _type_name() if selected else PackedByteArray())
	var funds: int = _state.forces[_source.owner].funds
	var amount := Construction.cost(_state, _terrain, _selected_type, _officers) if selected else 0
	_value("composition", 1117, ("%d / %d" % [amount, funds]).to_ascii_buffer())
	_value("composition", 1118, str(_source.morale).to_ascii_buffer())
	_troop_button.disabled = _officers.is_empty()
	_officer_button.disabled = _candidates.size() <= 1
	_type_button.disabled = _officers.is_empty()
	_continue.disabled = not selected or _troops <= 0


func _choose_officers() -> void:
	var picker := Engineers.new()
	picker.state = _state
	picker.city_id = _source.location_id
	picker.selector_candidates.assign(_candidates)
	picker.selector_selected.assign(_officers)
	_officer_list.open(picker)


func _officers_selected(accepted: bool) -> void:
	if not accepted:
		return
	_officers.assign(_officer_list.selection.selector_selected)
	_troops = Construction.troops_limit(_state, _source, _officers)
	if _selected_type >= 0 and not Construction.can_build_type(_state, _terrain, _source.owner, _selected_type, _officers):
		_selected_type = -1
	_refresh_composition()


func _choose_troops() -> void:
	_numbers.open(1, Construction.troops_limit(_state, _source, _officers), _troops, _caption("troops"))


func _choose_type() -> void:
	var types: Array[int] = []
	for type in range(Construction.FIRST_TYPE, Construction.LAST_TYPE + 1):
		if Construction.can_build_type(_state, _terrain, _source.owner, type, _officers):
			types.append(type)
	_type_list.open(_state, _terrain, types)


func _pick_site() -> void:
	var previous := _site if _policy.visible else Vector2i(-1, -1)
	var waypoint := _waypoint
	_composition.hide()
	_policy.hide()
	_site = Vector2i(-1, -1)
	_waypoint = -1
	_map.begin_construction_preview(_selected_type)
	var help := 0x173c
	if previous.x >= 0 and _preview_site(previous, waypoint) and waypoint == -1:
		help = 0x17e0
	_map_help.texture = _texture(ART + "help_%x.png" % help)
	_placement.show()


func _set_retreat(permit: bool) -> void:
	_permit_retreat = permit
	for index in 2:
		var button := _policy_buttons[index]
		var selected := permit == (index == 0)
		button.texture_normal = _texture(SORTIE + "settings_toggle_%d.png" % (0 if selected else 1))
		var label := button.get_child(0) as TextureRect
		var raw := _caption("permit" if index == 0 else "forbid")
		label.texture = _text(raw, 16, 7 if selected else 15)
		label.position = Vector2((80 - _font.measure(raw, 16)) / 2, 8)


func _dispatch() -> void:
	var flags: Array[bool] = [false, _permit_retreat, false, false]
	var plan := Construction.prepare(_state, _terrain, _source.location_id, _selected_type, _site, _officers, _troops, flags, _waypoint)
	if plan["error"] != OK:
		return
	var candidate := GameState.from_snapshot(plan["after"])
	var army: GameState.Army = candidate.armies[plan["army"]]
	var district := Construction.district_for(_terrain, army)
	plan["events"] = [Feedback.construction_departure(candidate, army, String(_terrain.construction_districts[district]["name_hex"]).hex_decode())]
	plan["after"] = candidate.to_snapshot()
	_policy.hide()
	plan.erase("army")
	prepared.emit(plan)


func _cancel() -> void:
	_composition.hide()
	_policy.hide()
	_placement.hide()
	_map.clear_construction_preview()
	cancelled.emit()


func _window(root: Control, role: String) -> Vector2i:
	var window: Dictionary = _spec["windows"][role]
	var origin := Vector2i(int(window["content_rect"][0]), int(window["content_rect"][1]))
	add_child(root)
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_STOP
	_picture(root, origin - Vector2i(64, 80), _texture(ART + role + ".png"))
	_picture(root, origin + Vector2i(0, 40), _texture(ART + role + "_divider.png"))
	var value_ids := [1100, 1113, 1114, 1115, 1116, 1117, 1118] if role == "composition" else [1100, 1104, 1105, 1106]
	for id: int in value_ids:
		var position: Array = window["controls"][str(id)]["position"]
		var at := origin + Vector2i(int(position[0]), int(position[1]))
		_picture(root, at, _texture(ART + "%s_%d.png" % [role, id]))
		_values[role + str(id)] = _picture(root, at + Vector2i(8, 6), null)
	root.hide()
	return origin


func _title(root: Control, origin: Vector2i, role: String) -> void:
	_picture(root, origin + Vector2i(16, -60), _text(_caption(role), 24))


func _help(root: Control, id: int) -> TextureRect:
	return _picture(root, Vector2i(0, 736), _texture(ART + "help_%x.png" % id))


func _value(window: String, id: int, raw: PackedByteArray) -> void:
	_values[window + str(id)].texture = _text(raw)


func _caption(name: String) -> PackedByteArray:
	return String(_spec["captions"][name]["text"]["raw_hex"]).trim_suffix("00").hex_decode()


func _format(name: String, placeholder: String, value: PackedByteArray) -> PackedByteArray:
	return _caption(name).hex_encode().replace(placeholder.to_ascii_buffer().hex_encode(), value.hex_encode()).hex_decode()


func _type_name() -> PackedByteArray:
	return String(_terrain.construction_types[_selected_type - Construction.FIRST_TYPE]["name_hex"]).hex_decode()


func _officer_name(id: int) -> PackedByteArray:
	if id < 0:
		return PackedByteArray()
	var officer: GameState.Person = _state.persons[id]
	return officer.surname_code + officer.given_name_code


func _text(raw: PackedByteArray, size := 16, style := 7) -> Texture2D:
	return null if raw.is_empty() else ImageTexture.create_from_image(_font.render(raw, size, style))


func _right_click(event: InputEvent, callback: Callable) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT and not event.pressed \
			and not event.is_canceled() and get_viewport().get_visible_rect().has_point(event.position):
		callback.call()
		get_viewport().set_input_as_handled()


static func _picture(parent: Control, at: Vector2i, texture: Texture2D) -> TextureRect:
	var image := TextureRect.new()
	image.position = at
	image.texture = texture
	image.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(image)
	return image


static func _button(parent: Control, prefix: String, at: Vector2i, action: Callable) -> CampaignButton:
	var button := CampaignButton.new()
	button.position = at
	button.texture_normal = _texture(prefix + "0.png")
	button.texture_hover = _texture(prefix + "1.png")
	button.texture_pressed = _texture(prefix + "2.png")
	if FileAccess.file_exists(prefix + "4.png"):
		button.texture_disabled = _texture(prefix + "4.png")
	if action.is_valid():
		button.activated.connect(action.unbind(1))
	parent.add_child(button)
	return button


static func _texture(path: String) -> Texture2D:
	return ImageTexture.create_from_image(OriginalImage.load_png(path))


static func _skill_priority(person: GameState.Person) -> int:
	return 2 * int(person.skill_levels[19] > 0) + int(person.skill_levels[20] > 0)
