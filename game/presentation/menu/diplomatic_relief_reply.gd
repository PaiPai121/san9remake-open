extends CanvasLayer
## The receiving court sets terms and the requesting court answers an offer.

signal answered(reply: Dictionary)

const CampaignButton := preload("res://presentation/hud/campaign_button.gd")
const Relief = preload("res://core/commands/diplomatic_relief.gd")
const Gift = preload("res://core/commands/diplomatic_gift.gd")
const Feedback = preload("res://core/rules/battle_feedback.gd")
const Number = preload("res://presentation/menu/number_dialog.gd")
const Catalog = preload("res://presentation/menu/sortie_target_list.gd")
const TreasureRows = preload("res://presentation/menu/treasure_selector_rows.gd")
const Confirmation = preload("res://presentation/menu/sortie_confirmation.gd")
const Sites = preload("res://core/commands/transfer_selection.gd")

var _root := MapView.WindowPlayback.modal_surface()
var _people: PersonSelector
var _number: Number
var _catalog: Catalog
var _confirmation: Confirmation
var _font: OriginalFont
var _incoming: bool
var _art: String
var _data: Dictionary
var _origin: Vector2
var _frame: TextureRect
var _labels := {}
var _buttons := {}
var _relations: Array
var _state: GameState
var _requester: GameState.Force
var _recipient: GameState.Force
var _offer: Dictionary
var _demands: Dictionary


func setup(font: OriginalFont, incoming: bool) -> void:
	_font = font
	_incoming = incoming
	var kind := "relief_response" if incoming else "relief_terms"
	_art = "res://imported/development/" + kind + "_"
	var layouts: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/original/art/development-dialog-rules.json"))
	_data = layouts[kind]
	var assets: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://imported/development/diplomatic_relief_targets.json"))
	_relations = assets["relation_names"]
	var rect: Array = _data["content_rect"]
	_origin = Vector2(rect[0], rect[1])
	layer = 58
	add_child(_root)
	_root.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT and event.pressed:
			_finish(false)
			_root.accept_event())
	_frame = _picture(null, _origin - Vector2(64, 80))
	_picture(_texture(_art + "divider.png"), _position(2600))
	_picture(_texture(_art + "window_help.png"), Vector2(0, 736))
	for id in range(1100, 1113 if incoming else 1117):
		if int(_data["controls"][str(id)]["type"]) == 68:
			_picture(_texture(_art + "value_%d.png" % id), _position(id))
		_labels[id] = _picture(null, _position(id))
	if incoming:
		_people = PersonSelector.new()
		_number = Number.new()
		_catalog = Catalog.new()
		_confirmation = Confirmation.new()
		for id in range(1000, 1004):
			var role: String = ["prisoner", "funds", "treasure", "unconditional"][id - 1000]
			_button(id, role, _position(id)).activated.connect(_choose.bind(id).unbind(1))
		add_child(_people)
		_people.setup(font)
		_people.layer = layer + 1
		_people.closed.connect(func(accepted: bool) -> void:
			if accepted and not _people.selection.selector_selected.is_empty():
				_choose_terms(Relief.Answer.PRISONER, _people.selection.selector_selected[0]))
		add_child(_number)
		_number.setup(font)
		_number.layer = layer + 1
		_number.closed.connect(func(accepted: bool, amount: int) -> void:
			if accepted:
				_choose_terms(Relief.Answer.FUNDS, amount))
		add_child(_catalog)
		_catalog.setup(font)
		_catalog.layer = layer + 1
		_catalog.closed.connect(func(accepted: bool, item: int, _map: bool) -> void:
			if accepted:
				_choose_terms(Relief.Answer.TREASURE, item))
		add_child(_confirmation)
		_confirmation.setup(font)
		_confirmation.layer = layer + 1
	var offset: Array = _data["footer_offset"]
	var footer := Vector2(rect[2], rect[3]) + Vector2(offset[0], offset[1])
	var refuse := _button(3002, "refuse", footer)
	refuse.position.x -= refuse.texture_normal.get_width()
	refuse.activated.connect(_finish.bind(false).unbind(1))
	footer.x = refuse.position.x - 8
	var accept := _button(3001, "accept", footer)
	accept.position.x -= accept.texture_normal.get_width()
	accept.activated.connect(_finish.bind(true).unbind(1))
	_root.hide()


func open(state: GameState, party: GameState.Army) -> void:
	_state = state
	_requester = state.forces[state.forces[party.owner].parent_force]
	_recipient = state.forces[party.relief_recipient]
	var site := state.building(party.relief_objective)
	var opponent: GameState.Force = state.forces[state.forces[site.owner].parent_force]
	var heading := _ruler_name(_recipient.id if _incoming else _requester.id)
	_frame.texture = _texture(_art + "frame_%d.png" % clampi(heading.size(), 2, 8))
	_label(1100, _caption("heading").hex_encode().replace("2573", heading.hex_encode()).hex_decode())
	_label(1101, _caption("sender" if _incoming else "force"))
	_label(1102, _caption("target"))
	if _incoming:
		_offer = {"kind": Relief.Answer.AGREE, "value": 0}
		_demands = Relief.demands(state, party)
		_label(1103, _caption("condition"))
		_label(1104, _caption("duration"))
		_label(1105, _caption("target_owner"))
		_label(1106, _caption("relation"))
		_label(1107, _ruler_name(_requester.id))
		_label(1108, Sites.site_name(state, party.relief_objective))
		_label(1109, _ruler_name(opponent.id))
		_label(1110, _relation(opponent.id))
		_label(1112, _days())
		for choice: Array in [[1000, "prisoners"], [1002, "treasures"]]:
			_buttons[choice[0]].disabled = _demands[choice[1]].is_empty()
		_buttons[1001].disabled = int(_demands["funds"]) < 1
		_buttons[1003].disabled = true
		_label(1111, PackedByteArray())
	else:
		_offer = Relief.offer(state, party)
		_label(1103, _caption("condition"))
		_label(1104, _caption("funds"))
		_label(1105, _caption("duration"))
		_label(1106, _caption("relation"))
		_label(1107, _caption("target_owner"))
		_label(1108, _caption("relation"))
		_label(1109, _ruler_name(_recipient.id))
		_label(1110, _relation(_requester.id))
		_label(1111, Sites.site_name(state, party.relief_objective))
		_label(1112, _ruler_name(opponent.id))
		_label(1113, _relation(opponent.id))
		_label(1114, _term_text())
		var funds: int = _offer["value"] if _offer["kind"] == Relief.Answer.FUNDS else 0
		_label(1115, str(_requester.funds).to_ascii_buffer() + _caption("separator") + str(maxi(0, _requester.funds - funds)).to_ascii_buffer() if funds > 0 else PackedByteArray())
		_label(1116, _days())
		_buttons[3001].disabled = funds > _requester.funds
	_root.show()


func is_active() -> bool:
	return _root.visible


func _choose(id: int) -> void:
	match id:
		1000:
			_people.open_single_choice(_state, _demands["prisoners"], -1, "relief_captive")
		1001:
			var funds: int = _demands["funds"]
			_number.open(1, funds, 1, _caption("funds"), [{"label": _caption("funds"), "before": funds,
				"convert": func(amount: int) -> int: return funds - amount}])
		1002:
			_catalog.open_catalog(TreasureRows.new(_state), _demands["treasures"], "gift_treasures_targets_", -1)
		1003:
			_choose_terms(Relief.Answer.AGREE, 0)


func _choose_terms(kind: int, value: int) -> void:
	_offer = {"kind": kind, "value": value}
	_label(1111, _term_text())
	_buttons[1003].disabled = kind == Relief.Answer.AGREE


func _finish(accepted: bool) -> void:
	if accepted and _incoming and Gift.attacking_recipient(_state, _recipient.id, _requester.id):
		if not _confirmation.open_question(Feedback.gift_attack_warning(_state.force_name_bytes(_requester.id))):
			return
		if not await _confirmation.answered:
			return
	var offer := _offer if accepted or not _incoming else {"kind": Relief.Answer.REFUSE, "value": 0}
	_root.hide()
	var reply := {"offer": offer} if _incoming else {"accepted": accepted}
	answered.emit(reply)


func _term_text() -> PackedByteArray:
	var value: int = _offer["value"]
	match _offer["kind"]:
		Relief.Answer.PRISONER:
			var prisoner: GameState.Person = _state.persons[value]
			return prisoner.surname_code + prisoner.given_name_code
		Relief.Answer.FUNDS:
			return _caption("funds") + str(value).to_ascii_buffer()
		Relief.Answer.TREASURE:
			return _state.treasures[value].name_code
	return PackedByteArray()


func _ruler_name(id: int) -> PackedByteArray:
	var ruler: GameState.Person = _state.persons[_state.forces[id].ruler]
	return ruler.surname_code + ruler.given_name_code


func _relation(other: int) -> PackedByteArray:
	var bracket := mini(4, int(_recipient.relations[other]) / 20)
	return String(_relations[bracket]).hex_decode().slice(0, -1)


func _days() -> PackedByteArray:
	return _caption("days").hex_encode().replace("2564", "313830").hex_decode()


func _caption(role: String) -> PackedByteArray:
	return String(_data["captions"][role]["text"]["raw_hex"]).hex_decode().slice(0, -1)


func _position(id: int) -> Vector2:
	var point: Array = _data["controls"][str(id)]["position"]
	return _origin + Vector2(point[0], point[1])


func _label(id: int, text: PackedByteArray) -> void:
	var box: TextureRect = _labels[id]
	var size: Array = _data["controls"][str(id)]["size"]
	box.texture = ImageTexture.create_from_image(_font.render(text, 16, 7)) if not text.is_empty() else null
	box.reset_size()
	box.position = _position(id) + Vector2((int(size[0]) - _font.measure(text, 16)) / 2, (int(size[1]) - 16) / 2)
	if id == 1100:
		box.position.x = _origin.x + 16


func _picture(texture: Texture2D, point: Vector2) -> TextureRect:
	var box := TextureRect.new()
	box.texture = texture
	box.position = point
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(box)
	return box


func _button(id: int, role: String, point: Vector2) -> CampaignButton:
	var prefix := _art + role + "_button_"
	var button := CampaignButton.new()
	button.position = point
	button.texture_normal = _texture(prefix + "0.png")
	button.texture_hover = _texture(prefix + "1.png")
	button.texture_pressed = _texture(prefix + "2.png")
	button.texture_disabled = _texture(prefix + "4.png")
	_root.add_child(button)
	_buttons[id] = button
	return button


static func _texture(path: String) -> Texture2D:
	return ImageTexture.create_from_image(OriginalImage.load_png(path))
