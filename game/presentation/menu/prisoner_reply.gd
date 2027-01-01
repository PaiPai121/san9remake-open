extends CanvasLayer
## The holding ruler sets terms before answering a request for release.

signal answered(response: Dictionary)

const CampaignButton := preload("res://presentation/hud/campaign_button.gd")
const Negotiation = preload("res://core/commands/prisoner_negotiation.gd")
const Persons = preload("res://presentation/menu/person_selector.gd")
const Number = preload("res://presentation/menu/number_dialog.gd")
const ART := "res://imported/development/prisoner_reply_"
const ORIGIN := Vector2(360, 220)
const GOLD := "b8eaaaf7"

class ExchangeSelection extends PatrolSelection:
	func can_add() -> bool:
		return true

var _root := MapView.WindowPlayback.modal_surface()
var _people := Persons.new()
var _number := Number.new()
var _font: OriginalFont
var _state: GameState
var _requester: GameState.Force
var _exchange: ExchangeSelection
var _labels: Dictionary = {}
var _buttons: Dictionary = {}
var _terms := {"terms": Negotiation.Terms.REFUSE}


func setup(font: OriginalFont) -> void:
	_font = font
	layer = 30
	add_child(_root)
	_picture(_texture("frame"), -Vector2(64, 80))
	for entry: Array in [[1000, "exchange", 100, 196], [1001, "gold", 208, 196], [1002, "treasure", 100, 236],
			[1003, "free", 208, 236], [3001, "accept", 120, 308], [3002, "refuse", 208, 308]]:
		var button := CampaignButton.new()
		button.position = ORIGIN + Vector2(entry[2], entry[3])
		button.texture_normal = _texture(entry[1] + "_button_0")
		button.texture_hover = _texture(entry[1] + "_button_1")
		button.texture_focused = button.texture_hover
		button.texture_pressed = _texture(entry[1] + "_button_2")
		button.texture_disabled = _texture(entry[1] + "_button_4")
		button.activated.connect(_command.bind(int(entry[0])).unbind(1))
		_root.add_child(button)
		_buttons[int(entry[0])] = button
	for entry: Array in [[1107, 100, 48, 96, 32], [1108, 100, 88, 160, 32], [1109, 360, 92, 80, 24],
			[1110, 360, 128, 48, 24], [1111, 100, 156, 112, 32], [1112, 100, 276, 56, 32]]:
		_picture(_texture("field_%dx%d" % [entry[3], entry[4]]), Vector2(entry[1], entry[2]))
	for entry: Array in [[0, 16, -61], [1, 0, 52], [2, 0, 92], [3, 0, 160], [4, 0, 280],
			[5, 112, 52], [6, 112, 92], [7, 112, 160], [8, 280, 92], [9, 280, 128], [10, 368, 92], [11, 368, 128], [12, 0, 40]]:
		_labels[entry[0]] = _picture(null, Vector2(entry[1], entry[2]))
	_label(1, "b0f5a6e6b6d5a44f".hex_decode())
	_label(2, "ab52b8b8aa5ab14e".hex_decode())
	_label(3, "b1f8a5f3".hex_decode())
	_label(4, "a6b3b54c".hex_decode())
	_label(8, GOLD.hex_decode())
	_label(9, "a4cda66e".hex_decode())
	add_child(_people)
	_people.setup(font)
	_people.closed.connect(_exchange_chosen)
	add_child(_number)
	_number.setup(font)
	_number.closed.connect(func(accepted: bool, amount: int) -> void:
		if accepted:
			_set_terms({"terms": Negotiation.Terms.RANSOM, "amount": amount}))
	_root.hide()


func open(state: GameState, party: GameState.Army) -> void:
	_state = state
	_requester = state.forces[party.owner]
	_exchange = ExchangeSelection.new(state, state.player_force, party.source_city)
	_exchange.single_selection = true
	_exchange.candidates.assign(Negotiation.counter_prisoners(state, state.player_force, party.owner).map(func(p: GameState.Person) -> int: return p.id))
	_exchange.selected.clear()
	_buttons[1000].disabled = _exchange.candidates.is_empty()
	_buttons[1001].disabled = _requester.funds <= 0
	_buttons[1002].disabled = true
	_label(0, "a65ec2d0b6d5a44fa140".hex_decode() + state.force_name_bytes(state.player_force), 24)
	_label(5, state.force_name_bytes(party.owner))
	_label(6, _name(state.persons[party.prisoner_request]))
	_label(10, str(_requester.funds).to_ascii_buffer())
	_label(11, str(_requester.relations[state.player_force]).to_ascii_buffer())
	_set_terms({"terms": Negotiation.Terms.REFUSE})
	_root.show()
	_buttons[3002].grab_focus()


func _command(id: int) -> void:
	match id:
		1000:
			_exchange.selector_open = true
			_exchange.selector_candidates.assign(_exchange.candidates)
			_exchange.selector_selected.assign(_exchange.selected)
			_people.open(_exchange)
		1001:
			_number.open(1, _requester.funds, int(_terms.get("amount", 1)), GOLD.hex_decode(),
				[{"label": GOLD.hex_decode(), "before": _requester.funds, "convert": func(amount: int) -> int: return _requester.funds - amount}])
		1003:
			_set_terms({"terms": Negotiation.Terms.RELEASE})
		3001, 3002:
			_root.hide()
			answered.emit(_terms if id == 3001 else {"terms": Negotiation.Terms.REFUSE})


func _exchange_chosen(accepted: bool) -> void:
	_exchange.close_selector(accepted)
	if accepted:
		_set_terms({"terms": Negotiation.Terms.EXCHANGE, "officer": _exchange.selected[0]})


func _set_terms(terms: Dictionary) -> void:
	_terms = terms
	var description := "b54c".hex_decode()
	if _terms["terms"] == Negotiation.Terms.RANSOM:
		description = GOLD.hex_decode() + str(_terms["amount"]).to_ascii_buffer()
	elif _terms["terms"] == Negotiation.Terms.EXCHANGE:
		description = _name(_state.persons[_terms["officer"]])
	_label(7, description)
	_buttons[3001].disabled = _terms["terms"] == Negotiation.Terms.REFUSE
	_buttons[1003].disabled = _terms["terms"] == Negotiation.Terms.RELEASE


func _label(id: int, raw: PackedByteArray, size := 16) -> void:
	var end := raw.find(0)
	var text := raw if end < 0 else raw.slice(0, end)
	_labels[id].texture = ImageTexture.create_from_image(_font.render(text, size, 7))
	_labels[id].reset_size()


func _picture(texture: Texture2D, local: Vector2) -> TextureRect:
	var image := TextureRect.new()
	image.texture = texture
	image.position = ORIGIN + local
	image.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(image)
	return image


static func _name(officer: GameState.Person) -> PackedByteArray:
	return officer.surname_code + officer.given_name_code


static func _texture(file: String) -> ImageTexture:
	return ImageTexture.create_from_image(OriginalImage.load_png(ART + file + ".png"))
