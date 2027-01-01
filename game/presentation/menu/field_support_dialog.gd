extends CanvasLayer
## Issue officer missions aimed at nearby field armies.

signal prepared(plan: Dictionary)
signal advice_requested(advisor_id: int, text: PackedByteArray)

const CampaignButton := preload("res://presentation/hud/campaign_button.gd")
const Aid = preload("res://core/commands/field_support.gd")
const Schemes = preload("res://core/commands/field_schemes.gd")
const Advisor = preload("res://core/rules/advisor_appointment.gd")
const BuildingNames = preload("res://core/data/building_names.gd")
const Travel = preload("res://core/commands/personnel_return.gd")
const Feedback = preload("res://core/rules/battle_feedback.gd")
const Target = preload("res://presentation/menu/sortie_target_dialog.gd")
const BatchEnvoys = preload("res://core/commands/batch_envoys.gd")
const ART := "res://imported/development/support_"
const PATROL := "res://imported/patrol/"

class ArmyChoices extends RefCounted:
	var state: GameState
	var armies: Array[int]
	var origin: Vector2i

	func city_targets() -> Array[int]:
		return []

	func facility_targets() -> Array[int]:
		return []

	func army_targets() -> Array[int]:
		return armies

var state: GameState
var _root := MapView.WindowPlayback.modal_surface()
var _window: Control
var _people := PersonSelector.new()
var _targets := Target.new()
var _font: OriginalFont
var _map: MapView
var _city: RefCounted
var _rules: Dictionary
var _status_names: Array
var _unit_suffix: PackedByteArray
var _values := {}
var _buttons := {}
var _textures := {}
var _portrait: PatrolPersonView
var _preview: SubViewport
var _preview_picture: TextureRect
var _preview_frame: TextureRect
var _order: int
var _origin: Vector2
var _hostile: bool
var _variant: String
var _envoys: Array[int]
var _armies: Array[int]
var _actor := -1
var _batch: BatchEnvoys
var _target := -1


func setup(font: OriginalFont, map: MapView) -> void:
	_font = font
	_map = map
	var military: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/original/art/sortie-dialog-rules.json"))["target_picker"]["military_list"]
	_status_names = military["status_names_hex"]
	_unit_suffix = String(military["unit_suffix_hex"]).hex_decode()
	layer = 30
	add_child(_root)
	_root.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT and event.pressed:
			_root.hide()
			_root.accept_event())
	add_child(_people)
	_people.setup(font)
	_people.closed.connect(func(accepted: bool) -> void:
		if _batch != null and _people.selection == _batch:
			var former := _actor
			_batch.close_selector(accepted)
			_actor = _batch.selected[0]
			_refresh()
			if former != _actor:
				_advise()
			return
		if accepted and not _people.selection.selector_selected.is_empty():
			var previous := _actor
			_actor = _people.selection.selector_selected[0]
			_refresh()
			if previous != _actor:
				_advise())
	add_child(_targets)
	_targets.setup(font)
	_targets.selected.connect(func(id: int) -> void:
		var previous := _target
		_target = id
		_root.show()
		_refresh()
		if previous != id:
			_advise())
	_targets.cancelled.connect(_root.show)
	_root.hide()


func open(campaign: GameState, city: RefCounted, order: int, batch := false) -> bool:
	_hostile = order in [Schemes.FALSE_REPORT, Schemes.DISRUPTION]
	_envoys = Schemes.envoys(campaign, city) if _hostile else Aid.envoys(campaign, city, order)
	_armies = Schemes.player_targets(campaign, _map._terrain, city, order) if _hostile else Aid.player_targets(campaign, _map._terrain, city, order)
	if _envoys.is_empty() or _armies.is_empty():
		return false
	state = campaign
	_city = city
	_order = order
	_actor = _envoys[0]
	_target = _armies[0] if _armies.size() == 1 else -1
	_variant = ["false_report", "disruption", "encourage", "reinforce"][order - Schemes.FALSE_REPORT]
	var limit: int = city.soldiers / Aid.TROOPS if order == Aid.REINFORCE else 850
	_batch = BatchEnvoys.new(state, city.location_id, _envoys, "support_" + _variant, limit) if batch and order != Aid.ENCOURAGE else null
	_rules = JSON.parse_string(FileAccess.get_file_as_string("res://assets/original/art/development-dialog-rules.json"))["field_support"][_variant]
	var rect: Array = _rules["content_rect"]
	_origin = Vector2(rect[0], rect[1])
	_build_window()
	_refresh()
	_root.show()
	return true


func is_active() -> bool:
	return _root.visible or _targets._root.visible


func map_targets() -> Variant:
	return _armies if _targets._root.visible and not _targets._list._root.visible else null


func choose_map_target(id: int) -> void:
	_targets.choose_target(id)


func cancel_map_picker() -> bool:
	if map_targets() == null:
		return false
	_targets.cancel()
	return true


func _build_window() -> void:
	if _window != null:
		_window.hide()
		_window.queue_free()
	_window = Control.new()
	_window.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_window)
	_values.clear()
	_buttons.clear()
	var prefix := ART + "scheme_" if _hostile else ART
	_picture(prefix + "frame.png", _origin - Vector2(64, 80))
	_picture(prefix + "divider.png", _position(2600))
	_picture(ART + _variant + "_window_help.png", Vector2(0, 736))
	var title := _picture(prefix + "title.png" if _order == Schemes.FALSE_REPORT else "",
		_origin + Vector2(16, -60 if _order == Schemes.FALSE_REPORT else -62))
	if _order != Schemes.FALSE_REPORT:
		title.texture = ImageTexture.create_from_image(_font.render(_caption("title"), 24, 7))
	var reinforce := _order == Aid.REINFORCE
	var fields := {0: 1100, 1: 1105 if reinforce else 1106, 2: 1106 if reinforce else 1107, 3: 1107 if reinforce else 1108,
		4: 1108 if reinforce else 1109, 5: 1109 if reinforce else 1110, 6: 1110 if reinforce else 1111}
	if not reinforce:
		fields[7] = 1112
	var assets := [1100, 1106, 1107, 1108, 1109, 1110, 1109, 1112]
	for role: int in fields:
		var id: int = fields[role]
		var value_art := ART + "value_1100.png" if id == 1100 else prefix + "value_%d.png" % (id if _hostile else assets[role])
		_picture(value_art, _position(id))
		_values[id] = _picture("", Vector2.ZERO)
	var captions := ["force", "troops", "morale", "opposition", "ability"] if _hostile else ["troops", "morale", "status", "ability"]
	for index in captions.size():
		var id := 1101 + index
		_values[id] = _picture("", Vector2.ZERO)
		_write(id, _caption(captions[index]))
	if not _hostile and not reinforce:
		var id := 1105
		_values[id] = _picture("", Vector2.ZERO)
		_write(id, _caption("skill"))
	_preview_frame = _picture(ART + "preview_199.png", _position(2050))
	_preview = SubViewport.new()
	_preview.world_2d = World2D.new()
	_preview.size = Vector2i(240, 208)
	_window.add_child(_preview)
	_preview_picture = _picture("", _position(2050) + Vector2(3, 3))
	_preview_picture.texture = _preview.get_texture()
	_portrait = PatrolPersonView.new()
	_portrait.position = _position(2200)
	_window.add_child(_portrait)
	_portrait.setup(_font)
	_buttons[1000] = _button(ART + "target_button_", _position(1000), func() -> void:
		_root.hide()
		var choices := ArmyChoices.new()
		choices.state = state
		choices.armies = _armies
		choices.origin = _map._terrain.building_rect(state, _city.location_id).get_center()
		_targets.open(choices, _variant))
	_buttons[1001] = _button(ART + "envoy_button_", _position(1001), func() -> void:
		if _batch == null:
			_people.open_single_choice(state, _envoys, _actor, "support_" + _variant)
		elif _batch.open_selector():
			_batch.move_selected_first()
			if not _people.open(_batch):
				_batch.close_selector(false))
	var frame: Array = _rules["content_rect"]
	var footer := Vector2(frame[2] - 210, frame[3] + 20)
	_buttons[3001] = _button(PATROL + "button_3001_", footer, _confirm)
	_button(PATROL + "button_3002_", footer + Vector2(88, 0), _root.hide)


func _refresh() -> void:
	var reinforce := _order == Aid.REINFORCE
	var unit: GameState.Army = state.armies.get(_target)
	var envoy: GameState.Person = state.persons[_actor]
	_write(1100, _replace(_caption("source"), 2, BuildingNames.short_name(_city)))
	var name := PackedByteArray()
	var troops := PackedByteArray()
	var morale := PackedByteArray()
	var status := PackedByteArray()
	var holder := PackedByteArray()
	var defense := PackedByteArray()
	var arrival := _caption("no_arrival")
	if unit != null:
		var commander: GameState.Person = state.persons[unit.officers[0]]
		name = commander.surname_code + commander.given_name_code + _unit_suffix
		troops = str(unit.soldiers).to_ascii_buffer()
		morale = str(unit.morale).to_ascii_buffer()
		status = String(_status_names[unit.military_status]).hex_decode()
		if _hostile:
			holder = state.force_name_bytes(state.forces[unit.owner].parent_force)
			defense = str(Schemes.defense_score(state, unit, _order)).to_ascii_buffer()
		var origin: Vector2i = _map._terrain.building_rect(state, _city.location_id).get_center()
		arrival = _replace(_caption("arrival"), 3, ("%3d" % Travel.days_between(origin, unit.position)).to_ascii_buffer())
		_map.draw_region_preview(_preview, unit.position / 5)
	var first := 1105 if reinforce else 1106
	var value := envoy.effective_leadership if reinforce else envoy.effective_intelligence
	var rows := [[1106, arrival], [1107, name], [1108, holder], [1109, troops], [1110, morale], [1111, defense],
		[1112, str(value).to_ascii_buffer()]] if _hostile else [[first, arrival], [first + 1, name], [first + 2, troops],
			[first + 3, morale], [first + 4, status], [first + 5, str(value).to_ascii_buffer()]]
	for entry: Array in rows:
		_write(entry[0], entry[1])
	if not _hostile and not reinforce:
		_write(1112, _caption("known" if envoy.skill_levels[28] == 2 else "unknown"))
	_preview_frame.texture = _texture(ART + ("preview_199.png" if unit != null else "preview_200.png"))
	_preview_picture.visible = unit != null
	_portrait.set_person(state, envoy, _batch.selected.size() if _batch != null else 1)
	_buttons[1000].disabled = _armies.size() < 2
	_buttons[1001].disabled = _envoys.size() < 2
	_buttons[3001].disabled = unit == null


func _confirm() -> void:
	if _buttons[3001].disabled or not state.is_command_phase():
		return
	var simulation := state.begin_simulation()
	var candidate := simulation.candidate
	var actor: GameState.Person = candidate.persons[_actor]
	var unit: GameState.Army = candidate.armies[_target]
	var selected := [_actor] if _batch == null else _batch.selected
	for id: int in selected:
		var envoy: GameState.Person = candidate.persons[id]
		var result := Schemes.start(candidate, _map._terrain, envoy, unit, _order) if _hostile else Aid.start(candidate, _map._terrain, envoy, _target, _order)
		if result["error"] != OK:
			push_error("Field mission could not be ordered: %s" % error_string(result["error"]))
			return
	var speech := Feedback.field_scheme_departure(candidate, actor, unit, _order) if _hostile else Feedback.field_support_departure(candidate, actor, unit, _order == Aid.REINFORCE)
	_root.hide()
	prepared.emit(simulation.departure_plan(speech))


func _advise() -> void:
	if not _hostile or _target < 0:
		return
	var force: GameState.Force = state.forces[state.player_force]
	var advisor := Advisor.current(state, force)
	if advisor == null:
		return
	var envoy: GameState.Person = state.persons[_actor]
	var ruler: GameState.Person = state.persons[force.ruler]
	var roll := Travel.mission_roll(state, _actor, _target - 250)
	var favorable := (roll < Schemes.chance(state, envoy, state.armies[_target], _order)) == (roll < Advisor.confidence(state, advisor))
	advice_requested.emit(advisor.id, Feedback.mission_advice(state, advisor, ruler, favorable))


func _position(id: int) -> Vector2:
	var position: Array = _rules["controls"][str(id)]["position"]
	return _origin + Vector2(position[0], position[1])


func _caption(role: String) -> PackedByteArray:
	return String(_rules["captions"][role]["text"]["raw_hex"]).hex_decode().slice(0, -1)


func _write(id: int, raw: PackedByteArray) -> void:
	var label: TextureRect = _values[id]
	var extent: Array = _rules["controls"][str(id)]["size"]
	_font.set_label(label, raw)
	label.position = _position(id) + Vector2((int(extent[0]) - _font.measure(raw, 16)) / 2, (int(extent[1]) - 16) / 2)


func _picture(path: String, position: Vector2) -> TextureRect:
	var picture := TextureRect.new()
	picture.position = position
	picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if not path.is_empty():
		picture.texture = _texture(path)
	_window.add_child(picture)
	return picture


func _button(prefix: String, position: Vector2, callback: Callable) -> TextureButton:
	var button := CampaignButton.new()
	button.position = position
	button.texture_normal = _texture(prefix + "0.png")
	button.texture_hover = _texture(prefix + "1.png")
	button.texture_pressed = _texture(prefix + "2.png")
	button.texture_disabled = _texture(prefix + "4.png")
	button.activated.connect(callback.unbind(1))
	_window.add_child(button)
	return button


func _texture(path: String) -> ImageTexture:
	if not _textures.has(path):
		_textures[path] = ImageTexture.create_from_image(OriginalImage.load_png(path))
	return _textures[path]


static func _replace(template: PackedByteArray, width: int, value: PackedByteArray) -> PackedByteArray:
	var index := template.find(37)
	return template.slice(0, index) + value + template.slice(index + width)
