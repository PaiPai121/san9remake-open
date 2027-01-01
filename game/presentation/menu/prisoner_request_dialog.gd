extends CanvasLayer
## Pick a captive and an envoy, or answer the holding ruler's terms.

signal prepared(plan: Dictionary)
signal answered(accepted: bool)

const CampaignButton := preload("res://presentation/hud/campaign_button.gd")
const BuildingNames = preload("res://core/data/building_names.gd")
const Negotiation = preload("res://core/commands/prisoner_negotiation.gd")
const Feedback = preload("res://core/rules/battle_feedback.gd")
const ART := "res://imported/development/"
const PATROL := "res://imported/patrol/"

var _root := MapView.WindowPlayback.modal_surface()
var _people: PersonSelector
var _state: GameState
var _terrain: RefCounted
var _city: RefCounted
var _font: OriginalFont
var _data: Dictionary
var _origin: Vector2
var _prefix: String
var _confirmation: bool
var _captives: Array[int]
var _envoys: Array[int]
var _captive := -1
var _envoy := -1
var _portraits := {}
var _labels := {}
var _buttons := {}


func setup(font: OriginalFont, terrain: RefCounted, confirmation := false) -> void:
	_font = font
	_terrain = terrain
	_confirmation = confirmation
	var kind := "prisoner_offer" if confirmation else "prisoner_request"
	var layouts: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/original/art/development-dialog-rules.json"))
	_data = layouts[kind]
	var rect: Array = _data["content_rect"]
	_origin = Vector2(rect[0], rect[1])
	_prefix = ART + kind + "_"
	layer = 30
	add_child(_root)
	_root.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT and event.pressed:
			_close(false)
			_root.accept_event())
	_picture(_prefix + "frame.png", _origin - Vector2(64, 80))
	_picture(_prefix + "divider.png", _position(2600))
	_picture(_prefix + "title.png", _origin + Vector2(16, -60))
	_picture(_prefix + "window_help.png", Vector2(0, 736))
	for key: String in _data["controls"]:
		var id := int(key)
		var style := int(_data["controls"][key]["type"])
		if style in [68, 69]:
			_picture(_prefix + "value_" + key + ".png", _position(id))
		if id >= 1100 and id < 2200:
			_labels[id] = _picture("", _position(id))
		if style == 21:
			var portrait := PatrolPersonView.new()
			portrait.position = _position(id)
			_root.add_child(portrait)
			portrait.setup(font)
			_portraits[id] = portrait
	var footer := Vector2(rect[2], rect[3]) + Vector2(-210, 20)
	_button(3001, PATROL + "button_3001_", footer, _close.bind(true))
	_button(3002, PATROL + "button_3002_", footer + Vector2(88, 0), _close.bind(false))
	if not confirmation:
		_button(1000, _prefix + "captive_button_", _position(1000), _select.bind("prisoner_captive"))
		_button(1001, _prefix + "envoy_button_", _position(1001), _select.bind("prisoner_envoy"))
		_people = PersonSelector.new()
		add_child(_people)
		_people.setup(font)
		_people.closed.connect(_person_selected)
	_root.hide()


func open(state: GameState, city: RefCounted) -> bool:
	_envoys = Negotiation.envoys(state, city)
	_captives = Negotiation.captives(state, city.owner)
	if _envoys.is_empty() or _captives.is_empty():
		return false
	_state = state
	_city = city
	_envoy = _envoys[0]
	_captive = _captives[0] if _captives.size() == 1 else -1
	_buttons[1000].disabled = _captives.size() == 1
	_buttons[1001].disabled = _envoys.size() == 1
	_label(1100, _format("source", "2573", BuildingNames.short_name(city)), true)
	_label(1101, _caption("force"))
	_label(1102, _caption("relation"))
	_label(1103, _caption("politics"))
	_refresh()
	_root.show()
	return true


func open_offer(state: GameState, party: GameState.Army, terms: Dictionary) -> void:
	var holder := party.prisoner_holder
	var force: GameState.Force = state.forces[party.owner]
	var amount := int(terms.get("amount", 0))
	var offer := PackedByteArray()
	match terms["terms"]:
		Negotiation.Terms.RANSOM:
			offer = _caption("funds") + str(amount).to_ascii_buffer()
		Negotiation.Terms.EXCHANGE:
			var officer: GameState.Person = state.persons[terms["officer"]]
			offer = officer.surname_code + officer.given_name_code
		Negotiation.Terms.TREASURE:
			offer = state.treasures[terms["item"]].name_code
	_label(1100, _format("deciding_force", "2573", state.force_name_bytes(party.owner)), true)
	_label(1101, _caption("force"))
	_label(1102, _caption("captive"))
	_label(1103, _caption("terms"))
	_label(1104, _caption("funds"))
	_label(1105, _caption("relation"))
	_label(1106, state.force_name_bytes(holder))
	_label(1107, str(force.relations[holder]).to_ascii_buffer())
	_label(1108, offer)
	var balance := str(force.funds).to_ascii_buffer()
	_label(1109, balance + _caption("separator") + str(force.funds - amount).to_ascii_buffer() if amount > 0 else PackedByteArray())
	_portraits[2200].set_person(state, state.persons[party.prisoner_request])
	_root.show()
	_buttons[3002].grab_focus()


func is_active() -> bool:
	return _root.visible


func _select(variant: String) -> void:
	var captive := variant == "prisoner_captive"
	_people.open_single_choice(_state, _captives if captive else _envoys, _captive if captive else _envoy, variant)


func _person_selected(accepted: bool) -> void:
	if not accepted:
		return
	var selected: int = _people.selection.selector_selected[0]
	if _people.selection.selector_variant == "prisoner_captive":
		_captive = selected
	else:
		_envoy = selected
	_refresh()


func _refresh() -> void:
	var captive: GameState.Person = _state.persons.get(_captive)
	var envoy: GameState.Person = _state.persons[_envoy]
	_portraits[2200].set_person(_state, captive)
	_portraits[2201].set_person(_state, envoy)
	var arrival := _caption("no_arrival")
	var force := PackedByteArray()
	var relation := PackedByteArray()
	if captive != null:
		var holder := Negotiation.holding_force(_state, captive)
		arrival = _format("arrival", "253364", ("%3d" % Negotiation.arrival_days(_state, _terrain, _city.location_id, captive)).to_ascii_buffer())
		force = _state.force_name_bytes(holder)
		relation = str(_state.forces[_city.owner].relations[holder]).to_ascii_buffer()
	_label(1104, arrival)
	_label(1105, force)
	_label(1106, relation)
	_label(1107, str(envoy.effective_politics).to_ascii_buffer())
	_buttons[3001].disabled = captive == null


func _close(accepted: bool) -> void:
	if _confirmation:
		_root.hide()
		answered.emit(accepted)
		return
	if not accepted:
		_root.hide()
		return
	var simulation := _state.begin_simulation()
	var candidate := simulation.candidate
	var envoy: GameState.Person = candidate.persons[_envoy]
	var captive: GameState.Person = candidate.persons[_captive]
	var result := Negotiation.start(candidate, _terrain, candidate.building(_city.location_id), envoy, captive)
	if result["error"] != OK:
		push_error("Prisoner request could not be ordered: %s" % error_string(result["error"]))
		return
	var speech := Feedback.prisoner_request_departure(candidate, envoy, _city.owner)
	_root.hide()
	prepared.emit(simulation.departure_plan(speech))


func _caption(role: String) -> PackedByteArray:
	return String(_data["captions"][role]["text"]["raw_hex"]).hex_decode().slice(0, -1)


func _format(role: String, marker: String, value: PackedByteArray) -> PackedByteArray:
	return _caption(role).hex_encode().replace(marker, value.hex_encode()).hex_decode()


func _position(id: int) -> Vector2:
	var point: Array = _data["controls"][str(id)]["position"]
	return _origin + Vector2(point[0], point[1])


func _label(id: int, raw: PackedByteArray, start := false) -> void:
	var control: TextureRect = _labels[id]
	var size: Array = _data["controls"][str(id)]["size"]
	_font.set_label(control, raw)
	control.position = _position(id) + Vector2(0 if start else (int(size[0]) - _font.measure(raw, 16)) / 2.0, (int(size[1]) - 16) / 2.0)


func _picture(path: String, position: Vector2) -> TextureRect:
	var control := TextureRect.new()
	control.position = position
	control.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if not path.is_empty():
		control.texture = _texture(path)
	_root.add_child(control)
	return control


func _button(id: int, prefix: String, position: Vector2, callback: Callable) -> void:
	var button := CampaignButton.new()
	button.position = position
	button.texture_normal = _texture(prefix + "0.png")
	button.texture_hover = _texture(prefix + "1.png")
	button.texture_pressed = _texture(prefix + "2.png")
	button.texture_disabled = _texture(prefix + "4.png")
	button.activated.connect(callback.unbind(1))
	_root.add_child(button)
	_buttons[id] = button


static func _texture(path: String) -> ImageTexture:
	return ImageTexture.create_from_image(OriginalImage.load_png(path))
