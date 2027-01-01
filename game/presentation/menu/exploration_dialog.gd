extends CanvasLayer
## Original destination and officer controls for a search order.

signal prepared(plan: Dictionary)
signal advice_requested(advisor_id: int, text: PackedByteArray)

const CampaignButton := preload("res://presentation/hud/campaign_button.gd")
const Selection = preload("res://core/commands/exploration_selection.gd")
const Persons = preload("res://presentation/menu/person_selector.gd")
const Target = preload("res://presentation/menu/sortie_target_dialog.gd")
const PersonCard := preload("res://presentation/menu/patrol_person_view.gd")
const Exploration := preload("res://core/commands/exploration.gd")
const Advisor := preload("res://core/rules/advisor_appointment.gd")
const Feedback := preload("res://core/rules/battle_feedback.gd")
const ART := "res://imported/development/exploration_"
const ORIGIN := Vector2(304, 280)

var _root := MapView.WindowPlayback.modal_surface()
var _people := Persons.new()
var _targets := Target.new()
var _font: OriginalFont
var _terrain: RefCounted
var _selection: RefCounted
var _labels: Dictionary = {}
var _person := PersonCard.new()
var _buttons: Dictionary = {}
var _active := false


func setup(font: OriginalFont, terrain: RefCounted) -> void:
	_font = font
	_terrain = terrain
	layer = 30
	add_child(_root)
	_root.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT and event.pressed:
			_cancel()
			_root.accept_event())
	_picture(_texture(ART + "frame.png"), Vector2(-64, -80))
	_picture(_texture(ART + "field_128x32.png"), Vector2(104, 48))
	_picture(_texture(ART + "field_40x24.png"), Vector2(368, 88))
	_picture(_texture(ART + "field_152x32.png"), Vector2(256, 0))
	_person.position = ORIGIN + Vector2(104, 88)
	_root.add_child(_person)
	_person.setup(font)
	for entry: Array in [[0, 16, -62], [1, 0, 6], [2, 112, 54], [3, 312, 91], [4, 373, 91], [6, 264, 6]]:
		_labels[entry[0]] = _picture(null, Vector2(entry[1], entry[2]))
	_label(0, "b1b4afc1".hex_decode(), 24)
	_label(3, "ac46aa76".hex_decode())
	_buttons[1000] = _button(ART + "destination_button_", Vector2(0, 48), _open_targets)
	_buttons[1001] = _button(ART + "officer_button_", Vector2(0, 88), _open_people)
	_buttons[3001] = _button("res://imported/patrol/button_3001_", Vector2(222, 227), _confirm)
	_button("res://imported/patrol/button_3002_", Vector2(310, 227), _cancel)
	add_child(_people)
	_people.setup(font)
	_people.closed.connect(func(accepted: bool) -> void:
		var old: int = _selection.selected[0]
		_selection.close_selector(accepted)
		_refresh()
		if old != int(_selection.selected[0]):
			_advise())
	add_child(_targets)
	_targets.setup(font)
	_targets.selected.connect(func(id: int) -> void:
		var old: int = _selection.destination
		_selection.destination = id
		_root.show()
		_refresh()
		if id != old:
			_advise())
	_targets.cancelled.connect(func() -> void: _root.show())
	_root.hide()


func open(state: GameState, force_id: int, city_id: int, multi := false) -> bool:
	_selection = Selection.new(state, force_id, city_id, _terrain, multi)
	if _selection.candidates.is_empty() or _selection.destinations.is_empty():
		return false
	_active = true
	_label(1, "a952a54fb35dac49a140".hex_decode() + _selection.destination_name(city_id))
	_refresh()
	_root.show()
	return true


func is_active() -> bool:
	return _active


func choose_target(id: int) -> bool:
	return _targets.choose_target(id)


func map_targets() -> Array[int]:
	if _targets._root.visible and not _targets._list._root.visible:
		return _selection.destinations
	return []


func cancel_map_picker() -> bool:
	if not _targets._root.visible or _targets._list._root.visible:
		return false
	_targets.cancel()
	return true


func _refresh() -> void:
	_label(2, _selection.destination_name(_selection.destination))
	var officer: GameState.Person = _selection.state.persons[_selection.selected[0]]
	_person.set_person(_selection.state, officer, _selection.selected.size())
	_label(4, str(officer.effective_politics).to_ascii_buffer())
	var date := "a8ecb946b977a977a140".hex_decode()
	if _selection.destination >= 0:
		var days: int = _selection.days_to(_selection.destination)
		date.append_array(("%3d" % days).to_ascii_buffer())
	else:
		date.append_array("a140".hex_decode())
	date.append_array("a4e9".hex_decode())
	_label(6, date)
	_buttons[1000].disabled = _selection.destinations.size() == 1
	_buttons[1001].disabled = _selection.candidates.size() == 1
	_buttons[3001].disabled = not _selection.can_execute()


func _open_targets() -> void:
	_root.hide()
	_targets.open(_selection, "exploration")


func _advise() -> void:
	if _selection.destination < 0:
		return
	var state: GameState = _selection.state
	var realm: GameState.Force = state.forces[state.player_force]
	var advisor := Advisor.current(state, realm)
	if advisor == null:
		return
	var person: GameState.Person = state.persons[_selection.selected[0]]
	var ruler: GameState.Person = state.persons[realm.ruler]
	var place := CampaignLoader.exploration_site(state, _selection.destination)
	var favorable := Exploration.favorable_advice(state, person, _selection.destination, Advisor.confidence(state, advisor))
	advice_requested.emit(advisor.id, Feedback.search_advice(state, advisor, ruler, place.name_code, favorable))


func _open_people() -> void:
	if _selection.open_selector() and not _people.open(_selection):
		_selection.close_selector(false)


func _confirm() -> void:
	var plan: Dictionary = _selection.prepare()
	if plan["error"] != OK:
		push_error("Exploration could not be prepared: %s" % error_string(plan["error"]))
		return
	_cancel()
	prepared.emit(plan)


func _cancel() -> void:
	_active = false
	_root.hide()


func _label(id: int, raw: PackedByteArray, size := 16) -> void:
	var end := raw.find(0)
	var text := raw if end < 0 else raw.slice(0, end)
	_labels[id].texture = null if text.is_empty() else ImageTexture.create_from_image(_font.render(text, size, 7))
	_labels[id].reset_size()


func _picture(texture: Texture2D, local: Vector2) -> TextureRect:
	var image := TextureRect.new()
	image.texture = texture
	image.position = ORIGIN + local
	image.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(image)
	return image


func _button(prefix: String, local: Vector2, pressed: Callable) -> TextureButton:
	var button := CampaignButton.new()
	button.position = ORIGIN + local
	button.texture_normal = _texture(prefix + "0.png")
	button.texture_hover = _texture(prefix + "1.png")
	button.texture_pressed = _texture(prefix + "2.png")
	button.texture_disabled = _texture(prefix + "4.png")
	button.activated.connect(pressed.unbind(1))
	_root.add_child(button)
	return button


static func _texture(path: String) -> ImageTexture:
	return ImageTexture.create_from_image(OriginalImage.load_png(path))
