extends CanvasLayer
## Original 「流言」 command and its separate choices of recipient and suspect.

signal prepared(plan: Dictionary)
signal advice_requested(advisor_id: int, message: PackedByteArray)

const CampaignButton := preload("res://presentation/hud/campaign_button.gd")
const Mission = preload("res://core/commands/covert_mission.gd")
const Travel = preload("res://core/commands/personnel_return.gd")
const Feedback = preload("res://core/rules/battle_feedback.gd")
const Advisor = preload("res://core/rules/advisor_appointment.gd")
const RealmList = preload("res://presentation/menu/sortie_target_list.gd")
const RealmRows = preload("res://presentation/menu/instigation_realm_rows.gd")
const ART := "res://imported/development/instigation_"
const SHARED := "res://imported/patrol/"

var _root := MapView.WindowPlayback.modal_surface()
var _people := PersonSelector.new()
var _realms := RealmList.new()
var _portrait := PatrolPersonView.new()
var _font: OriginalFont
var _terrain: RefCounted
var _layout: Dictionary
var _origin: Vector2
var _state: GameState
var _city: RefCounted
var _reference: Dictionary
var _candidates: Array[int]
var _envoys: Array[int]
var _envoy := -1
var _receiver := -1
var _suspect := -1
var _choosing_receiver := false
var _header: TextureRect
var _values: Dictionary = {}
var _receiver_button: TextureButton
var _suspect_button: TextureButton
var _envoy_button: TextureButton
var _execute: TextureButton


func setup(font: OriginalFont, terrain: RefCounted) -> void:
	_font = font
	_terrain = terrain
	var rules: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/original/art/development-dialog-rules.json"))
	_layout = rules["instigation"]
	var rect: Array = _layout["content_rect"]
	_origin = Vector2(rect[0], rect[1])
	layer = 30
	add_child(_root)
	_root.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT and event.pressed:
			_root.hide()
			_root.accept_event())
	_picture(ART + "frame.png", _origin - Vector2(64, 80))
	_picture(ART + "title.png", _origin + Vector2(16, -60))
	_picture(ART + "divider.png", _position(2600))
	_picture(ART + "window_help.png", Vector2(0, 736))
	_header = _picture("", _origin)
	for id: int in [1101, 1105, 1106, 1107, 1108, 1109]:
		_picture(ART + "value_%d.png" % id, _position(id))
		_values[id] = _picture("", Vector2.ZERO)
	var labels := ["ruler_intelligence", "advisor_intelligence", "intelligence"]
	for index in labels.size():
		var id := 1102 + index
		_values[id] = _picture("", Vector2.ZERO)
		_write(id, _caption(labels[index]))
	_portrait.position = _position(2200)
	_root.add_child(_portrait)
	_portrait.setup(font)
	_receiver_button = _button(ART + "receiver_button_", _position(1000), _choose_realm.bind(true))
	_suspect_button = _button(ART + "suspect_button_", _position(1001), _choose_realm.bind(false))
	_envoy_button = _button(ART + "officers_button_", _position(1002), func() -> void:
		_people.open_single_choice(_state, _envoys, _envoy, "instigation"))
	var footer := Vector2(rect[2], rect[3]) + Vector2(0, 20)
	_execute = _button(SHARED + "button_3001_", footer - Vector2(210, 0), _confirm)
	_button(SHARED + "button_3002_", footer - Vector2(122, 0), _root.hide)
	add_child(_people)
	_people.setup(font)
	_people.closed.connect(func(accepted: bool) -> void:
		if not accepted or _people.selection.selector_selected.is_empty():
			return
		var selected: int = _people.selection.selector_selected[0]
		if selected != _envoy:
			_envoy = selected
			_refresh()
			_advise())
	add_child(_realms)
	_realms.setup(font)
	_realms.closed.connect(_realm_closed)
	_root.hide()


func open(state: GameState, city: RefCounted) -> bool:
	_envoys = Mission.discord_envoys(state, city)
	if _envoys.is_empty():
		return false
	_candidates = Mission.instigation_realms(state, city)
	if _candidates.is_empty():
		return false
	_state = state
	_city = city
	_reference = CampaignLoader.region_reference(state.scenario_id)
	_envoy = _envoys[0]
	_receiver = -1
	_suspect = -1
	_header.texture = _texture(SHARED + "city_%d.png" % city.location_id)
	_refresh()
	_root.show()
	return true


func is_active() -> bool:
	return _root.visible or _realms._root.visible


func _choose_realm(receiver: bool) -> void:
	_choosing_receiver = receiver
	var candidates: Array[int] = _candidates
	var reference_force: int = _state.forces[_city.owner].parent_force
	var mode := "receiver"
	if not receiver:
		mode = "suspect"
		candidates = _candidates.filter(func(id: int) -> bool:
			return id != _receiver and (_state.forces.has(_receiver) or _state.forces.has(id)))
	var rows := RealmRows.new(_state, _terrain, _city, candidates, mode, reference_force)
	if _realms.open_realms(rows, candidates, mode):
		_root.hide()


func _realm_closed(accepted: bool, id: int, _back_to_map: bool) -> void:
	_root.show()
	if not accepted:
		return
	if _choosing_receiver:
		if _receiver != id:
			_receiver = id
			_suspect = -1
			_refresh()
	elif _suspect != id:
		_suspect = id
		_refresh()
		_advise()


func _refresh() -> void:
	var officer: GameState.Person = _state.persons[_envoy]
	var arrival := _caption("no_arrival")
	var receiver_name := PackedByteArray()
	var suspect_name := PackedByteArray()
	var ruler_intelligence := PackedByteArray()
	var advisor_intelligence := PackedByteArray()
	if _receiver >= 0:
		var ruler := Mission.realm_ruler(_state, _receiver)
		var origin: Vector2i = _terrain.building_rect(_state, _city.location_id).get_center()
		var days := Travel.days_between(origin, Mission.person_position(_state, _terrain, ruler))
		arrival = _caption("arrival").hex_encode().replace("253364", ("%3d" % days).to_ascii_buffer().hex_encode()).hex_decode()
		receiver_name = Mission.realm_name(_state, _reference, _receiver)
		ruler_intelligence = ("%3d" % ruler.effective_intelligence).to_ascii_buffer()
		var advisor := _receiver_advisor()
		if advisor != null:
			advisor_intelligence = ("%3d" % advisor.effective_intelligence).to_ascii_buffer()
	if _suspect >= 0:
		suspect_name = Mission.realm_name(_state, _reference, _suspect)
	_write(1101, arrival)
	_write(1105, receiver_name)
	_write(1106, ruler_intelligence)
	_write(1107, advisor_intelligence)
	_write(1108, suspect_name)
	_write(1109, ("%3d" % officer.effective_intelligence).to_ascii_buffer())
	_portrait.set_person(_state, officer)
	_suspect_button.disabled = _receiver < 0
	_envoy_button.disabled = _envoys.size() < 2
	_execute.disabled = _suspect < 0


func _receiver_advisor() -> GameState.Person:
	for officer: GameState.Person in Mission.realm_officers(_state, _receiver, _reference):
		if officer.status == 2:
			return officer
	return null


func _advise() -> void:
	if _suspect < 0:
		return
	var force: GameState.Force = _state.forces[_state.player_force]
	var advisor := Advisor.current(_state, force)
	if advisor == null:
		return
	var opponent := _receiver_advisor()
	var intelligence := opponent.effective_intelligence if opponent != null else 60
	var chance := Mission.instigation_chance(_state.persons[_envoy], Mission.realm_ruler(_state, _receiver), intelligence)
	var roll := Mission.instigation_roll(_state, _envoy, _receiver, _suspect)
	var favorable := (roll < chance) == (roll < Advisor.confidence(_state, advisor))
	advice_requested.emit(advisor.id, Feedback.mission_advice(_state, advisor, _state.persons[force.ruler], favorable))


func _confirm() -> void:
	if _execute.disabled or not _state.is_command_phase():
		return
	var simulation := _state.begin_simulation()
	var candidate := simulation.candidate
	var envoy: GameState.Person = candidate.persons[_envoy]
	var sent := Mission.start_instigation(candidate, _terrain, envoy, _receiver, _suspect)
	if sent["error"] != OK:
		push_error("Instigation could not be ordered: %s" % error_string(sent["error"]))
		return
	var speech := Feedback.instigation_departure(candidate, envoy, candidate.player_force,
		Mission.realm_name(candidate, _reference, _receiver), Mission.realm_name(candidate, _reference, _suspect))
	_root.hide()
	prepared.emit(simulation.departure_plan(speech))


func _position(id: int) -> Vector2:
	var point: Array = _layout["controls"][str(id)]["position"]
	return _origin + Vector2(point[0], point[1])


func _caption(role: String) -> PackedByteArray:
	return String(_layout["captions"][role]["text"]["raw_hex"]).hex_decode().slice(0, -1)


func _write(id: int, raw: PackedByteArray) -> void:
	var label: TextureRect = _values[id]
	var extent: Array = _layout["controls"][str(id)]["size"]
	_font.set_label(label, raw)
	label.position = _position(id) + Vector2((int(extent[0]) - _font.measure(raw, 16)) / 2, (int(extent[1]) - 16) / 2)


func _picture(path: String, position: Vector2) -> TextureRect:
	var item := TextureRect.new()
	item.position = position
	item.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if not path.is_empty():
		item.texture = _texture(path)
	_root.add_child(item)
	return item


func _button(prefix: String, position: Vector2, callback: Callable) -> TextureButton:
	var item := CampaignButton.new()
	item.position = position
	item.texture_normal = _texture(prefix + "0.png")
	item.texture_hover = _texture(prefix + "1.png")
	item.texture_pressed = _texture(prefix + "2.png")
	item.texture_disabled = _texture(prefix + "4.png")
	item.activated.connect(callback.unbind(1))
	_root.add_child(item)
	return item


static func _texture(path: String) -> ImageTexture:
	return ImageTexture.create_from_image(OriginalImage.load_png(path))
