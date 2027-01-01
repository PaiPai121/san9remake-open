extends CanvasLayer
## The original PK coaching window. Confirm commits the selected mentor and policy.

signal confirmed(mentor: int, policy: int)

const CampaignButton := preload("res://presentation/hud/campaign_button.gd")
const DIR := "res://imported/pk-training/"
const SHARED := "res://imported/patrol/"
const SORTIE := "res://imported/sortie/"

var _root := MapView.WindowPlayback.modal_surface()
var _font: OriginalFont
var _selector := PersonSelector.new()
var _person := PatrolPersonView.new()
var _help: TextureRect
var _name: TextureRect
var _execute: CampaignButton
var _mentor_button: CampaignButton
var _toggles: Array[CampaignButton] = []
var _toggle_labels: Array[TextureRect] = []
var _captions: Dictionary
var _state: GameState
var _candidates: Array[int]
var _mentor := -1
var _policy := 0
var _origin: Vector2
var _textures: Dictionary
var _messages := San9TextData.new()


func setup(font: OriginalFont, dialog: Dictionary) -> bool:
	var art: Variant = JSON.parse_string(FileAccess.get_file_as_string(DIR + "art.json"))
	if not art is Dictionary or _messages.load_bundle() != OK:
		return false
	for file: String in art["files"]:
		if not FileAccess.file_exists(DIR + file):
			return false
	_font = font
	_captions = dialog["captions"]
	layer = 38
	add_child(_root)
	_root.gui_input.connect(_on_input)
	_add_picture(_texture(DIR + "coaching_frame.png"), _point(art["position"]), _root)
	var origin := _point(art["origin"])
	_origin = origin
	var controls: Dictionary = dialog["controls"]
	_person.position = origin + _point(controls["2200"]["position"])
	_root.add_child(_person)
	_person.setup(font)
	_mentor_button = _button(DIR + "mentor_", origin + _point(controls["1003"]["position"]), 0x3149)
	_mentor_button.activated.connect(_choose_mentor.unbind(1))
	_execute = _button(SHARED + "button_3001_", _point(art["execute_position"]), 0x314e)
	_execute.texture_disabled = _texture(SHARED + "button_3001_4.png")
	_execute.mouse_entered.connect(func() -> void: _set_help(0x314d if _mentor < 0 else 0x314e))
	_execute.activated.connect(_accept.unbind(1))
	var cancel := _button(SHARED + "button_3002_", _point(art["cancel_position"]), 0x314f)
	cancel.texture_normal = _texture(SHARED + "button_3002_4.png")
	cancel.texture_hover = cancel.texture_normal
	cancel.texture_pressed = cancel.texture_normal
	cancel.activated.connect(_cannot_cancel.unbind(1))
	_button(SORTIE + "settings_icon_3004_", origin + Vector2(352, -36), 0x314f).activated.connect(_cannot_cancel.unbind(1))
	_button(SORTIE + "settings_icon_3003_", origin + Vector2(320, -56), 0x3148).activated.connect(_cannot_cancel.bind(0x3148).unbind(1))
	for index in 3:
		var id := str(1000 + index)
		var button := _button(SORTIE + "settings_toggle_", origin + _point(controls[id]["position"]), [0x314b, 0x314a, 0x314c][index])
		_toggles.append(button)
		_toggle_labels.append(_add_picture(null, Vector2.ZERO, button))
		button.activated.connect(_set_policy.bind(index).unbind(1))
		button.mouse_entered.connect(_refresh_policies)
		button.mouse_exited.connect(_refresh_policies)
	_name = _add_picture(null, origin, _root)
	_help = _add_picture(null, Vector2(12, 738), _root)
	add_child(_selector)
	_selector.setup(font)
	_selector.closed.connect(_mentor_selected)
	_root.hide()
	return true


func open(state: GameState, candidates: Array[int], name: PackedByteArray, policy := 0) -> void:
	_state = state
	_candidates = candidates
	_mentor = -1
	_policy = policy
	_person.set_person(_state, null)
	_execute.disabled = true
	var raw := String(_captions["soldier"]["bytes"]).hex_decode() + "a145".hex_decode() + name
	_name.texture = ImageTexture.create_from_image(_font.render(raw, 16, 7, 0))
	_name.reset_size()
	_name.position = _origin + Vector2((128 - _name.texture.get_width()) / 2, 7)
	_root.show()
	_mentor_button.grab_focus()
	_set_help(0x3148)
	_refresh_policies()


func _choose_mentor() -> void:
	_selector.open_single_choice(_state, _candidates, _mentor, "patrol")


func _mentor_selected(accepted: bool) -> void:
	if accepted:
		_mentor = _selector.selection.selector_selected[0]
		_person.set_person(_state, _state.persons[_mentor])
		_execute.disabled = false
	_selector.selection = null
	(_mentor_button if _execute.disabled else _execute).grab_focus()


func _set_policy(index: int) -> void:
	_policy = index
	_refresh_policies()


func _refresh_policies() -> void:
	for index in _toggles.size():
		var button := _toggles[index]
		var selected := _policy == index
		var hover := button.is_hovered()
		button.texture_normal = _texture(SORTIE + "settings_toggle_%d.png" % (0 if selected else 1))
		button.texture_hover = _texture(SORTIE + "settings_toggle_%d.png" % (0 if selected else 2))
		button.texture_pressed = _texture(SORTIE + "settings_toggle_0.png")
		var raw := String(_captions[["balanced", "strict", "tactics"][index]]["bytes"]).hex_decode()
		var style := (7 if hover else 13) if selected else (13 if hover else 15)
		var text := _toggle_labels[index]
		text.texture = ImageTexture.create_from_image(_font.render(raw, 16, style, 5 if selected or hover else 0))
		text.position = (Vector2(80, 32) - text.texture.get_size()) / 2 + (Vector2(2, 2) if selected else Vector2.ZERO)


func _on_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT:
		_cannot_cancel()
		_root.accept_event()


func _cannot_cancel(message := 0x314f) -> void:
	_set_help(message)


func _accept() -> void:
	_root.hide()
	confirmed.emit(_mentor, _policy)


func _set_help(id: int) -> void:
	var raw: PackedByteArray = _messages.literal_message(id)["display_bytes"]
	_help.texture = ImageTexture.create_from_image(_font.render(raw.slice(0, -1), 16, 7))


func _button(prefix: String, at: Vector2, hint: int) -> CampaignButton:
	var button := CampaignButton.new()
	button.position = at
	button.texture_normal = _texture(prefix + "0.png")
	button.texture_hover = _texture(prefix + "1.png")
	button.texture_pressed = _texture(prefix + "2.png")
	button.mouse_entered.connect(_set_help.bind(hint))
	button.mouse_exited.connect(_set_help.bind(0x3148))
	_root.add_child(button)
	return button


func _add_picture(texture: Texture2D, at: Vector2, parent: Control) -> TextureRect:
	var node := TextureRect.new()
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	node.position = at
	node.texture = texture
	parent.add_child(node)
	return node


func _texture(path: String) -> Texture2D:
	if not _textures.has(path):
		_textures[path] = ImageTexture.create_from_image(OriginalImage.load_png(path))
	return _textures[path]


static func _point(raw: Array) -> Vector2:
	return Vector2(raw[0], raw[1])
