extends CanvasLayer
## Original orders that send an officer against a nearby garrison.

signal prepared(plan: Dictionary)
signal advice_requested(advisor_id: int, text: PackedByteArray)

const CampaignButton := preload("res://presentation/hud/campaign_button.gd")
const Mission = preload("res://core/commands/covert_mission.gd")
const Feedback = preload("res://core/rules/battle_feedback.gd")
const Travel = preload("res://core/commands/personnel_return.gd")
const Transfer = preload("res://core/commands/transfer_selection.gd")
const Advisor = preload("res://core/rules/advisor_appointment.gd")
const TargetPicker = preload("res://presentation/menu/sortie_target_dialog.gd")
const BatchEnvoys = preload("res://core/commands/batch_envoys.gd")
const PATROL := "res://imported/patrol/"

class Sites extends RefCounted:
	var state: GameState
	var terrain: RefCounted
	var source: int
	var targets: Array[int]

	func city_targets() -> Array[int]:
		return targets.filter(func(id: int) -> bool: return id < 50)

	func facility_targets() -> Array[int]:
		return targets.filter(func(id: int) -> bool: return id >= 50)

	func army_targets() -> Array[int]:
		return []

	func days_to(id: int) -> int:
		return Travel.travel_days(state, terrain, terrain.building_rect(state, source).get_center(), id)

	func destination_name(id: int) -> PackedByteArray:
		return Transfer.site_name(state, id)

var _root := MapView.WindowPlayback.modal_surface()
var _people := PersonSelector.new()
var _targets := TargetPicker.new()
var _portrait := PatrolPersonView.new()
var _font: OriginalFont
var _layout: Dictionary
var _origin: Vector2
var _mode: String
var _order: int
var _first_result: int
var _sites := Sites.new()
var _envoys: Array[int]
var _target := -1
var _envoy := -1
var _batch: BatchEnvoys
var _header: TextureRect
var _values := {}
var _choose_target: TextureButton
var _choose_envoy: TextureButton
var _execute: TextureButton


func setup(font: OriginalFont, terrain: RefCounted, order := Mission.SABOTAGE) -> void:
	_font = font
	_sites.terrain = terrain
	_order = order
	var raid := _order == Mission.RAID
	_mode = "raid" if raid else "sabotage"
	_first_result = 1106 if raid else 1105
	var art := "res://imported/development/" + _mode + "_"
	var layouts: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/original/art/development-dialog-rules.json"))
	_layout = layouts[_mode]
	var rect: Array = _layout["content_rect"]
	_origin = Vector2(rect[0], rect[1])
	layer = 30
	add_child(_root)
	_root.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT and event.pressed:
			_root.hide()
			_root.accept_event())
	_picture(art + "frame.png", _origin - Vector2(64, 80))
	_picture(art + "title.png", _origin + Vector2(16, -60))
	_picture(art + "divider.png", _position(2600))
	_picture(art + "window_help.png", Vector2(0, 736))
	_header = _picture("", _origin)
	var results := [1101] + range(_first_result, _first_result + (5 if raid else 4))
	for id: int in results:
		_picture(art + "value_%d.png" % id, _position(id))
		_values[id] = _picture("", Vector2.ZERO)
	var labels := ["force", "leadership", "troops", "strength"] if raid else ["force", "leadership", "strength"]
	for i in labels.size():
		_values[1102 + i] = _picture("", Vector2.ZERO)
		_value(1102 + i, _caption(labels[i]))
	_portrait.position = _position(2200)
	_root.add_child(_portrait)
	_portrait.setup(font)
	_choose_target = _button(art + "destination_button_", _position(1000), func() -> void:
		_root.hide()
		_targets.open(_sites, _mode))
	_choose_envoy = _button(art + "officers_button_", _position(1001), func() -> void:
		if _batch == null:
			_people.open_single_choice(_sites.state, _envoys, _envoy, _mode)
		elif _batch.open_selector():
			_batch.move_selected_first()
			if not _people.open(_batch):
				_batch.close_selector(false))
	var buttons_y := float(rect[3]) + 20
	_execute = _button(PATROL + "button_3001_", Vector2(_origin.x + 286, buttons_y), _confirm)
	_button(PATROL + "button_3002_", Vector2(_origin.x + 374, buttons_y), _root.hide)
	add_child(_people)
	_people.setup(font)
	_people.closed.connect(func(accepted: bool) -> void:
		if _batch != null and _people.selection == _batch:
			var former := _envoy
			_batch.close_selector(accepted)
			_envoy = _batch.selected[0]
			_refresh()
			if _envoy != former and _target >= 0:
				_advise()
			return
		if accepted and not _people.selection.selector_selected.is_empty():
			var previous := _envoy
			_envoy = _people.selection.selector_selected[0]
			_refresh()
			if _envoy != previous and _target >= 0:
				_advise())
	add_child(_targets)
	_targets.setup(font)
	_targets.selected.connect(func(id: int) -> void:
		var previous := _target
		_target = id
		_root.show()
		_refresh()
		if _target != previous:
			_advise())
	_targets.cancelled.connect(_root.show)
	_root.hide()


func open(state: GameState, location: int, batch := false) -> bool:
	var source := state.building(location)
	_envoys = Mission.garrison_envoys(state, source)
	_sites.targets = Mission.garrison_targets(state, source, _order)
	if _envoys.is_empty() or _sites.targets.is_empty():
		return false
	_sites.state = state
	_sites.source = location
	_target = _sites.targets[0] if _sites.targets.size() == 1 else -1
	_envoy = _envoys[0]
	_batch = BatchEnvoys.new(state, location, _envoys, _mode) if batch else null
	_header.texture = _texture(PATROL + "city_%d.png" % location)
	_refresh()
	_root.show()
	if _order == Mission.RAID and _target >= 0:
		_advise()
	return true


func is_active() -> bool:
	return _root.visible or _targets._root.visible


func picking_building() -> bool:
	return _targets._root.visible and not _targets._list._root.visible


func choose_target(id: int) -> void:
	_targets.choose_target(id)


func cancel_map_picker() -> bool:
	if not picking_building():
		return false
	_targets.cancel()
	return true


func _refresh() -> void:
	var state := _sites.state
	var envoy: GameState.Person = state.persons[_envoy]
	var target := state.building(_target)
	var arrival := _caption("no_arrival")
	var site_name := PackedByteArray()
	var force := PackedByteArray()
	var leadership := PackedByteArray()
	var troops := PackedByteArray()
	if target != null:
		arrival = _caption("arrival").hex_encode().replace("253364", ("%3d" % _sites.days_to(_target)).to_ascii_buffer().hex_encode()).hex_decode()
		site_name = _sites.destination_name(_target)
		force = state.force_name_bytes(state.forces[target.owner].parent_force)
		if target.commander >= 0:
			leadership = str(state.persons[target.commander].effective_leadership).to_ascii_buffer()
		troops = ("%5d" % target.soldiers).to_ascii_buffer()
	_value(1101, arrival)
	_value(_first_result, site_name)
	_value(_first_result + 1, force)
	_value(_first_result + 2, leadership)
	var strength_field := _first_result + 3
	if _order == Mission.RAID:
		_value(strength_field, troops)
		strength_field += 1
	_value(strength_field, str(envoy.effective_strength).to_ascii_buffer())
	_portrait.set_person(state, envoy, _batch.selected.size() if _batch != null else 1)
	_choose_target.disabled = _sites.targets.size() < 2
	_choose_envoy.disabled = _envoys.size() < 2
	_execute.disabled = target == null


func _confirm() -> void:
	var state := _sites.state
	if _execute.disabled or not state.is_command_phase():
		return
	var simulation := state.begin_simulation()
	var candidate := simulation.candidate
	var actor: GameState.Person = candidate.persons[_envoy]
	var selected := [_envoy] if _batch == null else _batch.selected
	for id: int in selected:
		var sent := Mission.start(candidate, _sites.terrain, candidate.persons[id], _target, _order)
		if sent["error"] != OK:
			push_error("Garrison mission could not be ordered: %s" % error_string(sent["error"]))
			return
	var speech := Feedback.garrison_mission_departure(candidate, actor, candidate.building(_target), candidate.player_force, _order == Mission.RAID)
	_root.hide()
	prepared.emit(simulation.departure_plan(speech))


func _advise() -> void:
	var state := _sites.state
	var force: GameState.Force = state.forces[state.player_force]
	var advisor := Advisor.current(state, force)
	if advisor == null:
		return
	var ruler: GameState.Person = state.persons[force.ruler]
	var envoy: GameState.Person = state.persons[_envoy]
	var target := state.building(_target)
	var roll := Mission.roll(state, envoy.id, _target)
	var rng := RandomNumberGenerator.new()
	rng.state = state.rng.state
	var forecast := Mission.raid_forecast(state, envoy, target, _target, rng) if _order == Mission.RAID else Mission.chance(state, envoy, target)
	var favorable := (roll < forecast) == (roll < Advisor.confidence(state, advisor))
	advice_requested.emit(advisor.id, Feedback.mission_advice(state, advisor, ruler, favorable))


func _position(id: int) -> Vector2:
	var point: Array = _layout["controls"][str(id)]["position"]
	return _origin + Vector2(point[0], point[1])


func _caption(role: String) -> PackedByteArray:
	return String(_layout["captions"][role]["text"]["raw_hex"]).hex_decode().slice(0, -1)


func _value(id: int, raw: PackedByteArray) -> void:
	var label: TextureRect = _values[id]
	var extent: Array = _layout["controls"][str(id)]["size"]
	_font.set_label(label, raw)
	label.position = _position(id) + Vector2((int(extent[0]) - _font.measure(raw, 16)) / 2, (int(extent[1]) - 16) / 2)


func _picture(path: String, position: Vector2) -> TextureRect:
	var picture := TextureRect.new()
	picture.position = position
	picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if not path.is_empty():
		picture.texture = _texture(path)
	_root.add_child(picture)
	return picture


func _button(prefix: String, position: Vector2, callback: Callable) -> TextureButton:
	var button := CampaignButton.new()
	button.position = position
	button.texture_normal = _texture(prefix + "0.png")
	button.texture_hover = _texture(prefix + "1.png")
	button.texture_pressed = _texture(prefix + "2.png")
	button.texture_disabled = _texture(prefix + "4.png")
	button.activated.connect(callback.unbind(1))
	_root.add_child(button)
	return button


static func _texture(path: String) -> ImageTexture:
	return ImageTexture.create_from_image(OriginalImage.load_png(path))
