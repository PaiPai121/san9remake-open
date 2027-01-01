extends CanvasLayer
## Original 「贈與」 window, including the recipient, envoy, and gift choices.

signal prepared(plan: Dictionary)
signal advice_requested(advisor_id: int, message: PackedByteArray)

const CampaignButton := preload("res://presentation/hud/campaign_button.gd")
const BuildingNames = preload("res://core/data/building_names.gd")
const Gift = preload("res://core/commands/diplomatic_gift.gd")
const Realms = preload("res://core/commands/covert_mission.gd")
const Treasures = preload("res://core/rules/treasures.gd")
const Advisor = preload("res://core/rules/advisor_appointment.gd")
const Feedback = preload("res://core/rules/battle_feedback.gd")
const RealmRows = preload("res://presentation/menu/instigation_realm_rows.gd")
const TreasureRows = preload("res://presentation/menu/treasure_selector_rows.gd")
const Catalog = preload("res://presentation/menu/sortie_target_list.gd")
const Numeric = preload("res://presentation/menu/number_dialog.gd")
const Confirmation = preload("res://presentation/menu/sortie_confirmation.gd")
const ART := "res://imported/development/diplomatic_gift_"
const PATROL := "res://imported/patrol/"

var _root := MapView.WindowPlayback.modal_surface()
var _portrait := PatrolPersonView.new()
var _people := PersonSelector.new()
var _number := Numeric.new()
var _catalog := Catalog.new()
var _confirmation := Confirmation.new()
var _font: OriginalFont
var _terrain: RefCounted
var _layout: Dictionary
var _origin: Vector2
var _relation_names: Array
var _state: GameState
var _city: RefCounted
var _reference: Dictionary
var _issuer: GameState.Force
var _root_id: int
var _envoys: Array[int]
var _receivers: Array[int]
var _items: Array[GameState.Treasure]
var _envoy := -1
var _receiver := -1
var _funds := 0
var _food := 0
var _treasure := -1
var _choosing_treasure := false
var _editing_funds := false
var _values := {}
var _buttons := {}


func setup(font: OriginalFont, terrain: RefCounted) -> void:
	_font = font
	_terrain = terrain
	var rules: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/original/art/development-dialog-rules.json"))
	_layout = rules["diplomatic_gift"]
	var selector: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(ART + "targets.json"))
	_relation_names = selector["relation_names"]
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
	for id in range(1100, 1110):
		if id >= 1103:
			_picture(ART + "value_%d.png" % id, _position(id))
		_values[id] = _picture("", Vector2.ZERO)
	_write(1101, _caption("relation"))
	_write(1102, _caption("politics"))
	_portrait.position = _position(2200)
	_root.add_child(_portrait)
	_portrait.setup(font)
	_button(1000, ART + "force_button_", _position(1000), _choose_receiver)
	_button(1001, ART + "officers_button_", _position(1001), _choose_envoy)
	_button(1002, ART + "funds_button_", _position(1002), _choose_amount.bind(true))
	_button(1003, ART + "food_button_", _position(1003), _choose_amount.bind(false))
	_button(1004, ART + "treasure_button_", _position(1004), _choose_treasure)
	var footer := Vector2(rect[2], rect[3]) + Vector2(0, 20)
	_button(3001, PATROL + "button_3001_", footer - Vector2(210, 0), _confirm)
	_button(3002, PATROL + "button_3002_", footer - Vector2(122, 0), _root.hide)
	add_child(_people)
	_people.setup(font)
	_people.closed.connect(_envoy_selected)
	add_child(_number)
	_number.setup(font)
	_number.closed.connect(_amount_selected)
	add_child(_catalog)
	_catalog.setup(font)
	_catalog.closed.connect(_catalog_selected)
	add_child(_confirmation)
	_confirmation.setup(font)
	_root.hide()


func open(state: GameState, city: RefCounted) -> bool:
	if not Gift.available(state, city):
		return false
	_state = state
	_city = city
	_issuer = state.forces[city.owner]
	_root_id = _issuer.parent_force
	_reference = CampaignLoader.region_reference(state.scenario_id)
	_envoys = Gift.envoys(state, city)
	_receivers = Gift.receivers(state, _root_id)
	_items = Treasures.held_by(state, state.forces[_root_id].ruler)
	_envoy = _envoys[0]
	_receiver = _receivers[0] if _receivers.size() == 1 else -1
	_funds = 0
	_food = 0
	_treasure = -1
	if _issuer.funds < Gift.MIN_FUNDS and _issuer.food < Gift.MIN_FOOD and not _items.is_empty():
		var rows := TreasureRows.new(_state)
		_items.sort_custom(func(a: GameState.Treasure, b: GameState.Treasure) -> bool: return rows.sort_key(a.id, -1) < rows.sort_key(b.id, -1))
		_treasure = _items[0].id
	_write(1100, _caption("source").hex_encode().replace("2573", BuildingNames.short_name(city).hex_encode()).hex_decode())
	_refresh()
	_root.show()
	return true


func is_active() -> bool:
	return _root.visible or _catalog._root.visible


func _choose_receiver() -> void:
	_choosing_treasure = false
	var rows := RealmRows.new(_state, _terrain, _city, _receivers, "diplomatic_gift", _root_id)
	if _catalog.open_realms(rows, _receivers, "diplomatic_gift"):
		_root.hide()


func _choose_envoy() -> void:
	_people.open_single_choice(_state, _envoys, _envoy, "diplomatic_gift")


func _envoy_selected(accepted: bool) -> void:
	if not accepted or _people.selection.selector_selected.is_empty():
		return
	var previous := _envoy
	_envoy = _people.selection.selector_selected[0]
	_refresh()
	if previous != _envoy:
		_advise()


func _choose_amount(funds: bool) -> void:
	_editing_funds = funds
	var low := Gift.MIN_FUNDS if funds else Gift.MIN_FOOD
	var stock: int = _issuer.funds if funds else _issuer.food
	var high := mini(stock, Gift.MAX_FUNDS if funds else Gift.MAX_FOOD)
	var initial := _funds if funds else _food
	var label := _caption("funds" if funds else "food")
	_number.open(low, high, clampi(initial, low, high), label, [{"label": label, "before": stock,
		"convert": func(amount: int) -> int: return stock - amount}])


func _amount_selected(accepted: bool, amount: int) -> void:
	if not accepted:
		return
	var previous := _funds if _editing_funds else _food
	_funds = amount if _editing_funds else 0
	_food = 0 if _editing_funds else amount
	_treasure = -1
	_refresh()
	if previous != amount:
		_advise()


func _choose_treasure() -> void:
	_choosing_treasure = true
	var ids: Array[int] = []
	for item in _items:
		ids.append(item.id)
	if _catalog.open_catalog(TreasureRows.new(_state), ids, "gift_treasures_targets_", -1):
		_root.hide()


func _catalog_selected(accepted: bool, id: int, _map: bool) -> void:
	_root.show()
	if not accepted:
		return
	var previous := _treasure if _choosing_treasure else _receiver
	if _choosing_treasure:
		_funds = 0
		_food = 0
		_treasure = id
	else:
		_receiver = id
	_refresh()
	if previous != id:
		_advise()


func _refresh() -> void:
	var envoy: GameState.Person = _state.persons[_envoy]
	_portrait.set_person(_state, envoy)
	_write(1106, ("%3d" % envoy.effective_politics).to_ascii_buffer())
	var ruler := Realms.realm_ruler(_state, _receiver) if _receiver >= 0 else null
	var days := PackedByteArray()
	var name := PackedByteArray()
	var relation := PackedByteArray()
	if ruler != null:
		var duration := Gift.days_to_receiver(_state, _terrain, _city, ruler)
		days = _caption("arrival").hex_encode().replace("253364", ("%3d" % duration).to_ascii_buffer().hex_encode()).hex_decode()
		name = ruler.surname_code + ruler.given_name_code
		var opinion := Realms.relationship(_state, _reference, _receiver, _root_id)
		relation = String(_relation_names[mini(opinion / 20, 4)]).hex_decode().slice(0, -1)
	_write(1103, days)
	_write(1104, name)
	_write(1105, relation)
	_write(1107, ("%s/%d" % [str(_funds) if _funds > 0 else "   ", _issuer.funds]).to_ascii_buffer())
	_write(1108, ("%s/%d" % [str(_food) if _food > 0 else "   ", _issuer.food]).to_ascii_buffer())
	_write(1109, _state.treasures[_treasure].name_code if _treasure >= 0 else PackedByteArray())
	_buttons[1000].disabled = _receivers.size() < 2
	_buttons[1001].disabled = _envoys.size() < 2
	_buttons[1002].disabled = _issuer.funds < Gift.MIN_FUNDS
	_buttons[1003].disabled = _issuer.food < Gift.MIN_FOOD
	_buttons[1004].disabled = _items.is_empty()
	_buttons[3001].disabled = _receiver < 0 or (_funds == 0 and _food == 0 and _treasure < 0)


func _advise() -> void:
	if _buttons[3001].disabled:
		return
	var advisor := Advisor.current(_state, _state.forces[_root_id])
	if advisor == null:
		return
	var relation := Realms.relationship(_state, _reference, _receiver, _root_id)
	var politics: int = _state.persons[_envoy].effective_politics
	var value: int = _state.treasures[_treasure].value if _treasure >= 0 else 0
	var penalty := Gift.ruler_affinity_penalty(_state, _root_id, _receiver)
	var chance := Gift.acceptance_chance(politics, relation, _funds, _food, value, penalty)
	var rng := RandomNumberGenerator.new()
	rng.state = _state.rng.state
	var roll := rng.randi_range(0, 99)
	var favorable := (roll < chance) == (roll < Advisor.confidence(_state, advisor))
	advice_requested.emit(advisor.id, Feedback.gift_advice(_state, advisor, favorable))


func _confirm() -> void:
	if _buttons[3001].disabled or not _state.is_command_phase():
		return
	var receiver := Realms.realm_name(_state, _reference, _receiver)
	if Gift.attacking_recipient(_state, _root_id, _receiver):
		if not _confirmation.open_question(Feedback.gift_attack_warning(receiver)):
			return
		if not await _confirmation.answered:
			return
	var simulation := _state.begin_simulation()
	var candidate := simulation.candidate
	var envoy: GameState.Person = candidate.persons[_envoy]
	var sent := Gift.start(candidate, _terrain, candidate.building(_city.location_id), envoy, _receiver, _funds, _food, _treasure)
	if sent["error"] != OK:
		push_error("Diplomatic gift could not be ordered: %s" % error_string(sent["error"]))
		return
	var speech := Feedback.gift_departure(candidate, envoy, _root_id, receiver)
	_root.hide()
	prepared.emit(simulation.departure_plan(speech))


func _caption(role: String) -> PackedByteArray:
	return String(_layout["captions"][role]["text"]["raw_hex"]).hex_decode().slice(0, -1)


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
