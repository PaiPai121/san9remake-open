extends CanvasLayer
## Original single-prisoner court window and its separate confirmation.

signal confirmed(person: int)

const CampaignButton := preload("res://presentation/hud/campaign_button.gd")
const Execution = preload("res://core/commands/prisoner_execution.gd")
const ART := "res://imported/development/"
const PATROL := "res://imported/patrol/"
const STATS := ["leadership", "strength", "politics", "intelligence", "loyalty"]

var _root := MapView.WindowPlayback.modal_surface()
var _people := PersonSelector.new()
var _portrait := PatrolPersonView.new()
var _pick: TextureButton
var _execute: TextureButton
var _values: Array[TextureRect] = []
var _font: OriginalFont
var _rules: Dictionary
var _origin: Vector2
var _state: GameState
var _candidates: Array[int]
var _selected := -1


func setup(font: OriginalFont) -> void:
	_font = font
	_rules = JSON.parse_string(FileAccess.get_file_as_string("res://assets/original/art/development-dialog-rules.json"))["prisoner_execution"]
	var bounds: Array = _rules["content_rect"]
	_origin = Vector2(bounds[0], bounds[1])
	layer = 30
	add_child(_root)
	_root.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT and event.pressed:
			_root.hide()
			_root.accept_event())
	_picture("prisoner_execution_frame.png", _origin - Vector2(64, 80))
	_picture("prisoner_execution_window_help.png", Vector2(0, 736))
	var title := _picture("", _origin + Vector2(16, -62))
	title.texture = ImageTexture.create_from_image(_font.render(_caption("title"), 24, 7))
	for index in STATS.size():
		var label_id := 1100 + index
		var value_id := 1105 + index
		_write(_picture("", _position(label_id)), label_id, _caption(STATS[index]))
		_picture("prisoner_execution_value.png", _position(value_id))
		_values.append(_picture("", _position(value_id)))
	_portrait.position = _position(2200)
	_root.add_child(_portrait)
	_portrait.setup(font)
	_pick = _button(ART + "prisoner_execution_target_button_", _position(1000), _select_person)
	var footer := Vector2(bounds[2], bounds[3]) + Vector2(-210, 20)
	_execute = _button(PATROL + "button_3001_", footer, _confirm)
	_button(PATROL + "button_3002_", footer + Vector2(88, 0), _root.hide)
	add_child(_people)
	_people.setup(font)
	_people.closed.connect(func(accepted: bool) -> void:
		if accepted:
			_selected = _people.selection.selector_selected[0]
			_refresh())
	_root.hide()


func open(state: GameState) -> bool:
	_state = state
	_candidates = Execution.candidates(state, state.forces[state.player_force])
	if _candidates.is_empty():
		return false
	_selected = _candidates[0] if _candidates.size() == 1 else -1
	_pick.disabled = _candidates.size() == 1
	_refresh()
	_root.show()
	return true


func is_active() -> bool:
	return _root.visible


func _select_person() -> void:
	_people.open_single_choice(_state, _candidates, _selected, "prisoner_execution")


func _refresh() -> void:
	var person: GameState.Person = _state.persons.get(_selected)
	_portrait.set_person(_state, person)
	var stats: Array[int] = []
	if person != null:
		stats = [person.effective_leadership, person.effective_strength, person.effective_politics,
			person.effective_intelligence, int(person.force_affinity[person.prisoner_force]) if person.prisoner_force >= 0 else 0]
	for index in _values.size():
		_write(_values[index], 1105 + index, str(stats[index]).to_ascii_buffer() if not stats.is_empty() else PackedByteArray())
	_execute.disabled = person == null


func _confirm() -> void:
	_root.hide()
	confirmed.emit(_selected)


func _position(id: int) -> Vector2:
	var position: Array = _rules["controls"][str(id)]["position"]
	return _origin + Vector2(position[0], position[1])


func _caption(role: String) -> PackedByteArray:
	return String(_rules["captions"][role]["text"]["raw_hex"]).hex_decode().slice(0, -1)


func _write(label: TextureRect, id: int, raw: PackedByteArray) -> void:
	var extent: Array = _rules["controls"][str(id)]["size"]
	_font.set_label(label, raw)
	label.position = _position(id) + Vector2((int(extent[0]) - _font.measure(raw, 16)) / 2, (int(extent[1]) - 16) / 2)


func _picture(filename: String, position: Vector2) -> TextureRect:
	var picture := TextureRect.new()
	picture.position = position
	picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if not filename.is_empty():
		picture.texture = ImageTexture.create_from_image(OriginalImage.load_png(ART + filename))
	_root.add_child(picture)
	return picture


func _button(prefix: String, position: Vector2, clicked: Callable) -> CampaignButton:
	var button := CampaignButton.new()
	button.position = position
	button.texture_normal = ImageTexture.create_from_image(OriginalImage.load_png(prefix + "0.png"))
	button.texture_hover = ImageTexture.create_from_image(OriginalImage.load_png(prefix + "1.png"))
	button.texture_pressed = ImageTexture.create_from_image(OriginalImage.load_png(prefix + "2.png"))
	button.texture_disabled = ImageTexture.create_from_image(OriginalImage.load_png(prefix + "4.png"))
	button.activated.connect(clicked.unbind(1))
	_root.add_child(button)
	return button
