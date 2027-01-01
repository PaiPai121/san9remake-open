extends CanvasLayer
## The receiving ruler's original 「回覆勢力」 decision window.

signal answered(accepted: bool)

const CampaignButton := preload("res://presentation/hud/campaign_button.gd")
const Gift = preload("res://core/commands/diplomatic_gift.gd")
const Feedback = preload("res://core/rules/battle_feedback.gd")
const Confirmation = preload("res://presentation/menu/sortie_confirmation.gd")
const Overview = preload("res://core/sim/realm_overview.gd")

var _root := MapView.WindowPlayback.modal_surface()
var _confirmation := Confirmation.new()
var _font: OriginalFont
var _data: Dictionary
var _origin: Vector2
var _frames: Dictionary = {}
var _frame: TextureRect
var _labels := {}
var _buttons: Array[TextureButton] = []
var _relations: Array
var _state: GameState
var _sender: int
var _art: String
var _surrender: bool


func setup(font: OriginalFont, surrender := false) -> void:
	_font = font
	_surrender = surrender
	var layouts: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/original/art/development-dialog-rules.json"))
	var kind := "surrender_reply" if surrender else "diplomatic_gift_reply"
	_data = layouts[kind]
	_art = "res://imported/development/%s_" % kind
	if not surrender:
		var assets: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://imported/development/diplomatic_gift_targets.json"))
		_relations = assets["relation_names"]
	var rect: Array = _data["content_rect"]
	_origin = Vector2(rect[0], rect[1])
	layer = 58
	add_child(_root)
	_root.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT and event.pressed:
			_answer(false)
			_root.accept_event())
	_frame = _picture(null, _origin - Vector2(64, 80))
	_picture(_texture(_art + "divider.png"), _position(2600))
	_picture(_texture(_art + "window_help.png"), Vector2(0, 736))
	for id in range(1100, 1113):
		if id >= 1107:
			_picture(_texture(_art + "value_%d.png" % id), _position(id))
		_labels[id] = _picture(null, _position(id))
	var offset: Array = _data["footer_offset"]
	var footer := Vector2(rect[2], rect[3]) + Vector2(offset[0], offset[1])
	for role: String in ["refuse", "accept"]:
		var prefix := _art + role + "_button_"
		var button := CampaignButton.new()
		button.texture_normal = _texture(prefix + "0.png")
		button.texture_hover = _texture(prefix + "1.png")
		button.texture_focused = button.texture_hover
		button.texture_pressed = _texture(prefix + "2.png")
		footer.x -= button.texture_normal.get_width()
		button.position = footer
		footer.x -= 8
		button.activated.connect(_answer.bind(role == "accept").unbind(1))
		_root.add_child(button)
		_buttons.append(button)
	add_child(_confirmation)
	_confirmation.setup(font)
	_root.hide()


func open(state: GameState, party: GameState.Army) -> void:
	_state = state
	var sender: GameState.Force = state.forces[state.forces[party.owner].parent_force]
	var recipient: GameState.Force = state.forces[party.surrender_recipient if _surrender else party.gift_target]
	_sender = sender.id
	var sender_name := _name(state.persons[sender.ruler])
	var recipient_name := _name(state.persons[recipient.ruler])
	var name_bytes := clampi(recipient_name.size(), 2, 8)
	if not _frames.has(name_bytes):
		_frames[name_bytes] = _texture(_art + "frame_%d.png" % name_bytes)
	_frame.texture = _frames[name_bytes]
	_label(1100, _caption("heading").hex_encode().replace("2573", recipient_name.hex_encode()).hex_decode())
	_label(1101, _caption("sender"))
	if _surrender:
		_write_surrender(sender, recipient, sender_name, recipient_name)
	else:
		_write_gift(party, sender, recipient, sender_name)
	_root.show()
	_buttons[0].grab_focus()


func _write_surrender(sender: GameState.Force, recipient: GameState.Force, sender_name: PackedByteArray, recipient_name: PackedByteArray) -> void:
	var reference := CampaignLoader.region_reference(_state.scenario_id)
	var reports := Overview.collect(_state, reference, [sender.id, recipient.id])
	_label(1102, _caption("receiver"))
	_label(1103, _caption("reputation"))
	_label(1104, _caption("soldiers"))
	_label(1105, _caption("reputation"))
	_label(1106, _caption("soldiers"))
	_label(1107, sender_name)
	_label(1108, str(sender.reputation).to_ascii_buffer())
	_label(1109, str(reports[sender.id]["soldiers"]).to_ascii_buffer())
	_label(1110, recipient_name)
	_label(1111, str(recipient.reputation).to_ascii_buffer())
	_label(1112, str(reports[recipient.id]["soldiers"]).to_ascii_buffer())


func _write_gift(party: GameState.Army, sender: GameState.Force, recipient: GameState.Force, sender_name: PackedByteArray) -> void:
	_label(1102, _caption("gift"))
	_label(1103, _caption("funds"))
	_label(1104, _caption("food"))
	_label(1105, _caption("relation"))
	_label(1106, _caption("reputation"))
	_label(1107, sender_name)
	_label(1108, String(_relations[mini(int(sender.relations[recipient.id]) / 20, 4)]).hex_decode().slice(0, -1))
	_label(1109, str(sender.reputation).to_ascii_buffer())
	var gift := _caption("funds") + str(party.gift_funds).to_ascii_buffer()
	if party.gift_food > 0:
		gift = _caption("food") + str(party.gift_food).to_ascii_buffer()
	if party.gift_treasure >= 0:
		gift = _state.treasures[party.gift_treasure].name_code
	_label(1110, gift)
	_label(1111, _balance(recipient.funds, party.gift_funds))
	_label(1112, _balance(recipient.food, party.gift_food))


func is_active() -> bool:
	return _root.visible


func _answer(accepted: bool) -> void:
	if accepted and not _surrender and Gift.attacking_recipient(_state, _state.player_force, _sender):
		if not _confirmation.open_question(Feedback.gift_attack_warning(_state.force_name_bytes(_sender))):
			return
		if not await _confirmation.answered:
			return
	_root.hide()
	answered.emit(accepted)


func _balance(current: int, addition: int) -> PackedByteArray:
	if addition == 0:
		return PackedByteArray()
	return str(current).to_ascii_buffer() + _caption("separator") + str(current + addition).to_ascii_buffer()


func _caption(role: String) -> PackedByteArray:
	return String(_data["captions"][role]["text"]["raw_hex"]).hex_decode().slice(0, -1)


func _position(id: int) -> Vector2:
	var point: Array = _data["controls"][str(id)]["position"]
	return _origin + Vector2(point[0], point[1])


func _label(id: int, raw: PackedByteArray) -> void:
	var control: TextureRect = _labels[id]
	var extent: Array = _data["controls"][str(id)]["size"]
	_font.set_label(control, raw)
	control.position = _position(id) + Vector2((int(extent[0]) - _font.measure(raw, 16)) / 2, (int(extent[1]) - 16) / 2)
	if id == 1100:
		control.position.x = _origin.x + 16


func _picture(texture: Texture2D, point: Vector2) -> TextureRect:
	var rect := TextureRect.new()
	rect.texture = texture
	rect.position = point
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(rect)
	return rect


static func _texture(path: String) -> Texture2D:
	return ImageTexture.create_from_image(OriginalImage.load_png(path))


static func _name(person: GameState.Person) -> PackedByteArray:
	return person.surname_code + person.given_name_code
