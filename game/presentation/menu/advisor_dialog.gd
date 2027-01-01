extends CanvasLayer
## Choose the force's military advisor and compare with the incumbent.

signal prepared(plan: Dictionary)

const CampaignButton := preload("res://presentation/hud/campaign_button.gd")
const Advisor = preload("res://core/rules/advisor_appointment.gd")
const PersonView = preload("res://presentation/menu/patrol_person_view.gd")
const ART := "res://imported/development/"
const PATROL := "res://imported/patrol/"
const ORIGIN := Vector2(304, 256)

var _root := MapView.WindowPlayback.modal_surface()
var _people := PersonSelector.new()
var _appointee := PersonView.new()
var _incumbent := PersonView.new()
var _pick: TextureButton
var _execute: TextureButton
var _intelligence: Array[TextureRect] = []
var _font: OriginalFont
var _rules: Dictionary
var _state: GameState
var _force: GameState.Force
var _candidates: Array[int]
var _selected := -1


func setup(font: OriginalFont) -> void:
	_font = font
	_rules = JSON.parse_string(FileAccess.get_file_as_string("res://assets/original/art/development-dialog-rules.json"))["advisor"]
	layer = 30
	add_child(_root)
	_root.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT and event.pressed:
			_root.hide()
			_root.accept_event())
	_picture(ART + "advisor_frame.png", ORIGIN - Vector2(64, 80))
	_picture(ART + "advisor_window_help.png", Vector2(0, 736))
	var title := _picture("", ORIGIN + Vector2(16, -62))
	title.texture = ImageTexture.create_from_image(_font.render(_caption("title"), 24, 7))
	for id: int in [1100, 1101]:
		_write(_picture("", _position(id)), id, _caption("intelligence"))
	for id: int in [1102, 1103]:
		_picture(ART + "exploration_field_40x24.png", _position(id))
		_intelligence.append(_picture("", _position(id)))
	_picture(ART + "enlistment_value_1100.png", _position(1104))
	_write(_picture("", _position(1104)), 1104, _caption("incumbent"))
	_appointee.position = _position(2200)
	_incumbent.position = _position(2201)
	for panel: Control in [_appointee, _incumbent]:
		_root.add_child(panel)
		panel.setup(font)
	_pick = _button(ART + "advisor_target_button_", _position(1000), _select_person)
	_execute = _button(PATROL + "button_3001_", ORIGIN + Vector2(206, 276), _confirm)
	_button(PATROL + "button_3002_", ORIGIN + Vector2(294, 276), _root.hide)
	add_child(_people)
	_people.setup(font)
	_people.closed.connect(func(accepted: bool) -> void:
		if accepted and not _people.selection.selector_selected.is_empty():
			_selected = _people.selection.selector_selected[0]
			_refresh())
	_root.hide()


func open(state: GameState) -> bool:
	_state = state
	_force = state.forces[state.player_force]
	_candidates = Advisor.candidates(state, _force)
	if _candidates.is_empty():
		return false
	_selected = -1
	_refresh()
	_root.show()
	return true


func is_active() -> bool:
	return _root.visible


func _select_person() -> void:
	_people.open_single_choice(_state, _candidates, _selected, "advisor")


func _refresh() -> void:
	var next: GameState.Person = _state.persons.get(_selected)
	var previous := Advisor.current(_state, _force)
	_appointee.set_person(_state, next)
	_incumbent.set_person(_state, previous)
	_write(_intelligence[0], 1102, str(next.effective_intelligence).to_ascii_buffer() if next != null else PackedByteArray())
	_write(_intelligence[1], 1103, str(previous.effective_intelligence).to_ascii_buffer() if previous != null else PackedByteArray())
	_execute.disabled = next == null


func _confirm() -> void:
	if not _execute.disabled:
		_root.hide()
		prepared.emit({"kind": "advisor", "force": _force.id, "person": _selected})


func _position(id: int) -> Vector2:
	var position: Array = _rules["controls"][str(id)]["position"]
	return ORIGIN + Vector2(position[0], position[1])


func _caption(role: String) -> PackedByteArray:
	return String(_rules["captions"][role]["text"]["raw_hex"]).hex_decode().slice(0, -1)


func _write(label: TextureRect, id: int, raw: PackedByteArray) -> void:
	var extent: Array = _rules["controls"][str(id)]["size"]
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
