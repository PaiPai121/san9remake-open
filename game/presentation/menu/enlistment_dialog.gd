extends CanvasLayer
## Officer missions with one target and one or more envoys.

signal prepared(plan: Dictionary)
signal advice_requested(advisor_id: int, text: PackedByteArray)

const CampaignButton := preload("res://presentation/hud/campaign_button.gd")
const Enlistment = preload("res://core/commands/officer_enlistment.gd")
const BuildingNames = preload("res://core/data/building_names.gd")
const Discord = preload("res://core/commands/covert_mission.gd")
const Travel = preload("res://core/commands/personnel_return.gd")
const Advisor = preload("res://core/rules/advisor_appointment.gd")
const Feedback = preload("res://core/rules/battle_feedback.gd")
const PersonView = preload("res://presentation/menu/patrol_person_view.gd")
const PATROL := "res://imported/patrol/"
const ORIGIN := Vector2(288, 236)

const BatchEnvoys = preload("res://core/commands/batch_envoys.gd")

var _root := MapView.WindowPlayback.modal_surface()
var _people := PersonSelector.new()
var _target_panel := PersonView.new()
var _envoy_panel := PersonView.new()
var _target_button: TextureButton
var _envoy_button: TextureButton
var _execute: TextureButton
var _hint: TextureRect
var _font: OriginalFont
var _terrain: RefCounted
var _discord: bool
var _kind: String
var _art: String
var _rules: Dictionary
var _values: Dictionary
var _state: GameState
var _origin: int
var _targets: Array[int]
var _envoys: Array[int]
var _target := -1
var _envoy := -1
var _batch: BatchEnvoys


func setup(font: OriginalFont, terrain: RefCounted = null, discord := false) -> void:
	_font = font
	_terrain = terrain
	_discord = discord
	_kind = "discord" if discord else "enlistment"
	_art = "res://imported/development/" + _kind + "_"
	_rules = JSON.parse_string(FileAccess.get_file_as_string("res://assets/original/art/development-dialog-rules.json"))[_kind]
	layer = 30
	add_child(_root)
	_root.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT and event.pressed:
			_root.hide()
			_root.accept_event())
	_picture(_art + "frame.png", ORIGIN - Vector2(64, 80))
	var title := _picture("", ORIGIN + Vector2(16, -62))
	title.texture = ImageTexture.create_from_image(_font.render(_caption("title"), 24, 7))
	_picture(_art + "divider.png", _position(2600))
	var value_ids := [1100, 1101, 1106, 1107, 1108, 1109] if _discord else [1100, 1101, 1105, 1106, 1107]
	for id: int in value_ids:
		_picture(_art + "value_%d.png" % (1106 if not _discord and id == 1107 else id), _position(id))
		_values[id] = _picture("", _position(id))
	var captions := ["force", "loyalty", "intelligence", "intelligence"] if _discord else ["force", "loyalty", "politics"]
	for index in captions.size():
		var id := 1102 + index
		_values[id] = _picture("", _position(id))
		_write(id, _caption(captions[index]))
	_target_panel.position = _position(2200)
	_envoy_panel.position = _position(2201)
	for panel: Control in [_target_panel, _envoy_panel]:
		_root.add_child(panel)
		panel.setup(font)
	_hint = _picture("", Vector2(0, 736))
	_target_button = _button(_art + "target_button_", _position(1000), _choose_target)
	_envoy_button = _button(_art + "envoy_button_", _position(1001), _choose_envoy)
	_execute = _button(PATROL + "button_3001_", ORIGIN + Vector2(238, 316), _confirm)
	_button(PATROL + "button_3002_", ORIGIN + Vector2(326, 316), _root.hide)
	add_child(_people)
	_people.setup(font)
	_people.closed.connect(_selection_closed)
	_root.hide()


func open(state: GameState, origin: int, batch := false) -> bool:
	var city := state.building(origin)
	_envoys = Discord.discord_envoys(state, city) if _discord else Enlistment.envoys(state, city)
	_targets = Discord.discord_targets(state, city) if _discord else Enlistment.player_targets(state, city)
	if _envoys.is_empty() or _targets.is_empty():
		return false
	_state = state
	_origin = origin
	_envoy = _envoys[0]
	_batch = BatchEnvoys.new(state, origin, _envoys, "discord_envoy" if _discord else "companion_enlistment") if batch else null
	_target = _targets[0] if _targets.size() == 1 else -1
	_write(1100, _replace(_caption("source"), "%s", BuildingNames.short_name(city)))
	_refresh()
	_root.show()
	return true


func is_active() -> bool:
	return _root.visible


func _choose_target() -> void:
	_people.open_single_choice(_state, _targets, _target, _kind + "_target", _origin)


func _choose_envoy() -> void:
	if _batch == null:
		_people.open_single_choice(_state, _envoys, _envoy, _kind + "_envoy")
	elif _batch.open_selector():
		_batch.move_selected_first()
		if not _people.open(_batch):
			_batch.close_selector(false)


func _selection_closed(accepted: bool) -> void:
	if _batch != null and _people.selection == _batch:
		var old := _envoy
		_batch.close_selector(accepted)
		_envoy = _batch.selected[0]
		_refresh()
		if old != _envoy:
			_advise()
		return
	if not accepted or _people.selection.selector_selected.is_empty():
		return
	var selected: int = _people.selection.selector_selected[0]
	var changed: bool
	if _people.selection.selector_variant.ends_with("_target"):
		changed = selected != _target
		_target = selected
	else:
		changed = selected != _envoy
		_envoy = selected
	_refresh()
	if changed:
		_advise()


func _advise() -> void:
	if _target < 0:
		return
	var force: GameState.Force = _state.forces[_state.player_force]
	var advisor := Advisor.current(_state, force)
	if advisor == null:
		return
	var ruler: GameState.Person = _state.persons[force.ruler]
	var envoy: GameState.Person = _state.persons[_envoy]
	var target: GameState.Person = _state.persons[_target]
	var roll := Travel.mission_roll(_state, _envoy, _target)
	var threshold := Discord.discord_chance(_state, envoy, target) if _discord else Enlistment.chance(_state, envoy, target)
	var favorable := (roll < threshold) == (roll < Advisor.confidence(_state, advisor))
	var line := Feedback.mission_advice(_state, advisor, ruler, favorable) if _discord else Feedback.enlistment_advice(_state, advisor, ruler, favorable)
	advice_requested.emit(advisor.id, line)


func _refresh() -> void:
	var target: GameState.Person = _state.persons.get(_target)
	var envoy: GameState.Person = _state.persons[_envoy]
	_target_panel.set_person(_state, target)
	_envoy_panel.set_person(_state, envoy, _batch.selected.size() if _batch != null else 1)
	var days := PackedByteArray()
	var allegiance := PackedByteArray()
	var loyalty := -1
	var intelligence := PackedByteArray()
	if target != null:
		days = ("%3d" % Enlistment.arrival_days(_state, _origin, target)).to_ascii_buffer()
		var owner := _state.person_force(target.id)
		allegiance = _state.force_name_bytes(_state.forces[owner].parent_force if _discord else owner)
		loyalty = Enlistment.loyalty(_state, target)
		intelligence = str(target.effective_intelligence).to_ascii_buffer()
	_write(1101, _caption("no_arrival") if days.is_empty() else _replace(_caption("arrival"), "%3d", days))
	var first := 1106 if _discord else 1105
	_write(first, allegiance)
	_write(first + 1, str(loyalty).to_ascii_buffer() if loyalty >= 0 else PackedByteArray())
	if _discord:
		_write(1108, intelligence)
		_write(1109, str(envoy.effective_intelligence).to_ascii_buffer())
	else:
		_write(1107, str(envoy.effective_politics).to_ascii_buffer())
	_target_button.disabled = _targets.size() < 2
	_envoy_button.disabled = _envoys.size() < 2
	_execute.disabled = target == null
	_hint.texture = _texture(_art + "help_%d.png" % (0x1f66 if target == null else (0x179e if _discord else 0x1755)))


func _confirm() -> void:
	if _execute.disabled or not _state.is_command_phase():
		return
	var simulation := _state.begin_simulation()
	var candidate := simulation.candidate
	var target: GameState.Person = candidate.persons[_target]
	var envoy: GameState.Person = candidate.persons[_envoy]
	var selected := [_envoy] if _batch == null else _batch.selected
	for id: int in selected:
		var officer: GameState.Person = candidate.persons[id]
		var result := Discord.start_discord(candidate, _terrain, officer, target) if _discord else Enlistment.start(candidate, candidate.building(_origin), officer, target, target.status in [1, 2, 3])
		if result["error"] != OK:
			push_error("Officer mission could not be ordered: %s" % error_string(result["error"]))
			return
	var speech := Feedback.discord_departure(candidate, envoy, target, _state.building(_origin)) if _discord else Feedback.enlistment_departure(candidate, envoy, target, _state.player_force)
	_root.hide()
	prepared.emit(simulation.departure_plan(speech))


func _position(id: int) -> Vector2:
	var position: Array = _rules["controls"][str(id)]["position"]
	return ORIGIN + Vector2(position[0], position[1])


func _caption(role: String) -> PackedByteArray:
	return String(_rules["captions"][role]["text"]["raw_hex"]).hex_decode().slice(0, -1)


func _write(id: int, raw: PackedByteArray) -> void:
	var value: TextureRect = _values[id]
	var extent: Array = _rules["controls"][str(id)]["size"]
	_font.set_label(value, raw)
	value.position = _position(id) + Vector2((int(extent[0]) - _font.measure(raw, 16)) / 2, (int(extent[1]) - 16) / 2)


func _picture(path: String, position: Vector2) -> TextureRect:
	var picture := TextureRect.new()
	picture.position = position
	picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if not path.is_empty():
		picture.texture = _texture(path)
	_root.add_child(picture)
	return picture


func _button(prefix: String, position: Vector2, clicked: Callable) -> TextureButton:
	var button := CampaignButton.new()
	button.position = position
	button.texture_normal = _texture(prefix + "0.png")
	button.texture_hover = _texture(prefix + "1.png")
	button.texture_pressed = _texture(prefix + "2.png")
	button.texture_disabled = _texture(prefix + "4.png")
	button.activated.connect(clicked.unbind(1))
	_root.add_child(button)
	return button


static func _texture(path: String) -> ImageTexture:
	return ImageTexture.create_from_image(OriginalImage.load_png(path))


static func _replace(template: PackedByteArray, token: String, value: PackedByteArray) -> PackedByteArray:
	var offset := template.find(37)
	return template.slice(0, offset) + value + template.slice(offset + token.length())
