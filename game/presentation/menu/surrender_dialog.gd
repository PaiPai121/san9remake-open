extends CanvasLayer
## The original 勸降 command and its court and envoy selectors.

signal prepared(plan: Dictionary)
signal advice_requested(advisor_id: int, message: PackedByteArray)

const CampaignButton := preload("res://presentation/hud/campaign_button.gd")
const BuildingNames = preload("res://core/data/building_names.gd")
const Surrender = preload("res://core/commands/surrender.gd")
const Gift = preload("res://core/commands/diplomatic_gift.gd")
const Feedback = preload("res://core/rules/battle_feedback.gd")
const Advisor = preload("res://core/rules/advisor_appointment.gd")
const RealmRows = preload("res://presentation/menu/instigation_realm_rows.gd")
const Catalog = preload("res://presentation/menu/sortie_target_list.gd")
const ART := "res://imported/development/surrender_"
const PATROL := "res://imported/patrol/"

var _root := MapView.WindowPlayback.modal_surface()
var _portrait := PatrolPersonView.new()
var _people := PersonSelector.new()
var _catalog := Catalog.new()
var _font: OriginalFont
var _terrain: RefCounted
var _layout: Dictionary
var _origin: Vector2
var _state: GameState
var _city: RefCounted
var _issuer: GameState.Force
var _envoys: Array[int]
var _recipients: Array[int]
var _envoy := -1
var _recipient := -1
var _values := {}
var _buttons := {}


func setup(font: OriginalFont, terrain: RefCounted) -> void:
	_font = font
	_terrain = terrain
	var rules: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/original/art/development-dialog-rules.json"))
	_layout = rules["surrender"]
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
	for id in range(1100, 1111):
		if id >= 1105:
			_picture(ART + "value_%d.png" % id, _position(id))
		_values[id] = _picture("", Vector2.ZERO)
	_write(1101, _caption("sender"))
	_write(1102, _caption("reputation"))
	_write(1103, _caption("reputation"))
	_write(1104, _caption("politics"))
	_portrait.position = _position(2200)
	_root.add_child(_portrait)
	_portrait.setup(font)
	_button(1000, ART + "force_button_", _position(1000), _choose_recipient)
	_button(1001, ART + "officers_button_", _position(1001), _choose_envoy)
	var footer := Vector2(rect[2], rect[3]) + Vector2(0, 20)
	_button(3001, PATROL + "button_3001_", footer - Vector2(210, 0), _confirm)
	_button(3002, PATROL + "button_3002_", footer - Vector2(122, 0), _root.hide)
	add_child(_people)
	_people.setup(font)
	_people.closed.connect(func(accepted: bool) -> void:
		if accepted and not _people.selection.selector_selected.is_empty():
			var selected: int = _people.selection.selector_selected[0]
			if selected != _envoy:
				_envoy = selected
				_refresh()
				_advise())
	add_child(_catalog)
	_catalog.setup(font)
	_catalog.closed.connect(func(accepted: bool, id: int, _map: bool) -> void:
		_root.show()
		if accepted and id != _recipient:
			_recipient = id
			_refresh()
			_advise())
	_root.hide()


func open(state: GameState, city: RefCounted) -> bool:
	if not Surrender.available(state, city):
		return false
	_state = state
	_city = city
	_issuer = state.forces[state.forces[city.owner].parent_force]
	_envoys = Gift.envoys(state, city)
	_recipients = Surrender.recipients(state, city.owner)
	_envoy = _envoys[0]
	_recipient = _recipients[0] if _recipients.size() == 1 else -1
	_write(1100, _substitute("source", "%s", BuildingNames.short_name(city)))
	_write(1107, state.force_name_bytes(_issuer.id))
	_write(1109, str(_issuer.reputation).to_ascii_buffer())
	_refresh()
	_root.show()
	return true


func is_active() -> bool:
	return _root.visible or _catalog._root.visible


func _choose_recipient() -> void:
	var rows := RealmRows.new(_state, _terrain, _city, _recipients, "surrender", _issuer.id)
	if _catalog.open_realms(rows, _recipients, "surrender"):
		_root.hide()


func _choose_envoy() -> void:
	_people.open_single_choice(_state, _envoys, _envoy, "surrender")


func _refresh() -> void:
	var envoy: GameState.Person = _state.persons[_envoy]
	_portrait.set_person(_state, envoy)
	_write(1110, ("%3d" % envoy.effective_politics).to_ascii_buffer())
	var recipient: GameState.Force = _state.forces.get(_recipient)
	var date := _caption("no_arrival")
	if recipient != null:
		var days := Gift.days_to_receiver(_state, _terrain, _city, _state.persons[recipient.ruler])
		date = _substitute("arrival", "%3d", ("%3d" % days).to_ascii_buffer())
	_write(1105, date)
	_write(1106, _state.force_name_bytes(_recipient) if recipient != null else PackedByteArray())
	_write(1108, str(recipient.reputation).to_ascii_buffer() if recipient != null else PackedByteArray())
	_buttons[1000].disabled = _recipients.size() < 2
	_buttons[1001].disabled = _envoys.size() < 2
	_buttons[3001].disabled = recipient == null


func _confirm() -> void:
	if _buttons[3001].disabled or not _state.is_command_phase():
		return
	var simulation := _state.begin_simulation()
	var candidate := simulation.candidate
	var envoy: GameState.Person = candidate.persons[_envoy]
	var sent := Surrender.start(candidate, _terrain, candidate.building(_city.location_id), envoy, _recipient)
	if sent["error"] != OK:
		push_error("Surrender envoy could not depart: %s" % error_string(sent["error"]))
		return
	var speech := Feedback.surrender_departure(candidate, envoy, _issuer.id, _recipient)
	_root.hide()
	prepared.emit(simulation.departure_plan(speech))


func _advise() -> void:
	var officer := Advisor.current(_state, _issuer)
	if _recipient < 0 or officer == null:
		return
	var confidence := Advisor.confidence(_state, officer)
	var chance := Surrender.acceptance(_state, _state.persons[_envoy], _issuer.id, _recipient)
	var rng := RandomNumberGenerator.new()
	rng.state = _state.rng.state
	var roll := rng.randi_range(0, 99)
	var favorable := (roll < chance) == (roll < confidence)
	advice_requested.emit(officer.id, Feedback.surrender_advice(_state, officer, _issuer.id, _recipient, favorable))


func _caption(role: String) -> PackedByteArray:
	return String(_layout["captions"][role]["text"]["raw_hex"]).hex_decode().slice(0, -1)


func _substitute(role: String, placeholder: String, value: PackedByteArray) -> PackedByteArray:
	return _caption(role).hex_encode().replace(placeholder.to_ascii_buffer().hex_encode(), value.hex_encode()).hex_decode()


func _position(id: int) -> Vector2:
	var point: Array = _layout["controls"][str(id)]["position"]
	return _origin + Vector2(point[0], point[1])


func _write(id: int, raw: PackedByteArray) -> void:
	var label: TextureRect = _values[id]
	var size: Array = _layout["controls"][str(id)]["size"]
	_font.set_label(label, raw)
	label.position = _position(id) + Vector2((int(size[0]) - _font.measure(raw, 16)) / 2, (int(size[1]) - 16) / 2)
	if id == 1100:
		label.position.x = _origin.x + 16


func _picture(path: String, point: Vector2) -> TextureRect:
	var rect := TextureRect.new()
	if not path.is_empty():
		rect.texture = _texture(path)
	rect.position = point
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(rect)
	return rect


func _button(id: int, prefix: String, point: Vector2, pressed: Callable) -> void:
	var button := CampaignButton.new()
	button.position = point
	button.texture_normal = _texture(prefix + "0.png")
	button.texture_hover = _texture(prefix + "1.png")
	button.texture_pressed = _texture(prefix + "2.png")
	button.texture_disabled = _texture(prefix + "4.png")
	button.activated.connect(pressed.unbind(1))
	_root.add_child(button)
	_buttons[id] = button


static func _texture(path: String) -> Texture2D:
	return ImageTexture.create_from_image(OriginalImage.load_png(path))
