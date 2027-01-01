extends CanvasLayer
## Composition window. Its parent supplies the subsequent target and
## confirmation flow.

signal cancelled
signal confirmed(selection: RefCounted)
signal help_requested

const CampaignButton := preload("res://presentation/hud/campaign_button.gd")
const Selection = preload("res://core/commands/sortie_selection.gd")
const Selector = preload("res://presentation/menu/person_selector.gd")
const FormationSelector = preload("res://presentation/menu/formation_selector.gd")
const Grid = preload("res://presentation/menu/sortie_formation_grid.gd")
const Card = preload("res://presentation/menu/sortie_officer_card.gd")
const NumberDialog = preload("res://presentation/menu/number_dialog.gd")
const Preferences = preload("res://presentation/game_preferences.gd")
const DIR := "res://imported/sortie/"
const PATROL_DIR := "res://imported/patrol/"
const ORIGIN := Vector2i(136, 100)
const TACTIC_KEYS := [KEY_Q, KEY_W, KEY_E, KEY_R, KEY_T]

var selection: RefCounted
var _font: OriginalFont
var _root := MapView.WindowPlayback.modal_surface()
var _selector := Selector.new()
var _formation_selector := FormationSelector.new()
var _grid := Grid.new()
var _number := NumberDialog.new()
var _header := TextureRect.new()
var _values: Dictionary = {}
var _displayed: Dictionary[int, PackedByteArray] = {}
var _cards: Array[Card] = []
var _buttons: Dictionary = {}
var _rules: Dictionary
var _tactic_person := -1


func setup(font: OriginalFont) -> void:
	_font = font
	layer = 30
	_rules = JSON.parse_string(FileAccess.get_file_as_string("res://assets/original/art/sortie-dialog-rules.json"))
	add_child(_root)
	_add_image(DIR + "frame.png", Vector2i(72, 20))
	_add_image(DIR + "formation/980.png", ORIGIN + Vector2i(232, 48))
	_add_image(DIR + "title.png", ORIGIN + Vector2i(16, -60))
	_add_image(DIR + "separator.png", ORIGIN + Vector2i(0, 40))
	for control: Dictionary in _rules["controls"]:
		var id := int(control["id"])
		var pos := ORIGIN + Vector2i(int(control["position"][0]), int(control["position"][1]))
		if id >= 1101 and id <= 1108:
			_add_image(DIR + "label_%d.png" % id, pos)
		elif id >= 1109 and id <= 1124:
			_add_image(DIR + "value_%d.png" % id, pos)
			var text := TextureRect.new()
			text.mouse_filter = Control.MOUSE_FILTER_IGNORE
			_root.add_child(text)
			_values[id] = text
	_header.position = Vector2(ORIGIN)
	_header.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_header)
	_grid.position = Vector2(ORIGIN + Vector2i(291, 89))
	_root.add_child(_grid)
	_grid.setup()
	add_child(_selector)
	_selector.setup(font)
	_selector.closed.connect(_selector_closed)
	add_child(_formation_selector)
	_formation_selector.setup(font)
	_formation_selector.closed.connect(func(accepted: bool, value: int) -> void:
		if accepted:
			if _formation_selector._tactic:
				selection.select_tactic(_tactic_person, value)
			elif _formation_selector._ship:
				selection.select_ship(value)
			else:
				if selection.select_formation(value) == OK and Preferences.companion_formation_tactics_enabled():
					selection.configure_formation_tactics()
			refresh())
	add_child(_number)
	_number.setup(font)
	_number.closed.connect(func(accepted: bool, value: int) -> void:
		if accepted:
			selection.set_soldiers(value)
			refresh())
	for id in range(1000, 1004):
		var control := _control(id)
		var pos := ORIGIN + Vector2i(int(control["position"][0]), int(control["position"][1]))
		_setup_button(id, pos, DIR)
	_setup_button(3001, ORIGIN + Vector2i(542, 588), PATROL_DIR)
	_setup_button(3002, ORIGIN + Vector2i(630, 588), PATROL_DIR)
	_buttons[1000].activated.connect(_choose_people.unbind(1))
	_buttons[1001].activated.connect(func(_at: Vector2) -> void: _formation_selector.open(selection.definitions, selection.land_choices, selection.formation, false))
	_buttons[1002].activated.connect(func(_at: Vector2) -> void: _formation_selector.open(selection.definitions, selection.ship_choices, selection.ship, true))
	_buttons[1003].activated.connect(func(_at: Vector2) -> void:
		_number.open(1, selection.maximum_soldiers, selection.soldiers, String(_rules["caption_bytes"]["soldiers"]).hex_decode()))
	_buttons[3001].activated.connect(func(_at: Vector2) -> void:
		if selection.can_execute():
			_root.hide()
			confirmed.emit(selection))
	_buttons[3002].activated.connect(_cancel.unbind(1))
	for pair in [[3004, Vector2i(744, -36)], [3003, Vector2i(712, -56)]]:
		var icon := CampaignButton.new()
		icon.mouse_filter = Control.MOUSE_FILTER_PASS
		icon.position = Vector2(ORIGIN + pair[1])
		icon.texture_normal = _texture(DIR + "settings_icon_%d_0.png" % pair[0])
		icon.texture_hover = _texture(DIR + "settings_icon_%d_1.png" % pair[0])
		icon.texture_pressed = _texture(DIR + "settings_icon_%d_2.png" % pair[0])
		_root.add_child(icon)
		_buttons[pair[0]] = icon
		if pair[0] == 3004:
			icon.activated.connect(_cancel.unbind(1))
		else:
			icon.activated.connect(func(_at: Vector2) -> void: help_requested.emit())
	_root.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT:
			_cancel()
			_root.accept_event())
	_root.hide()


func open(state: GameState, force_id: int, city_id: int) -> bool:
	selection = Selection.new(state, force_id, city_id)
	if selection.error != OK:
		return false
	_header.texture = _texture(DIR + "city_%d.png" % city_id)
	_header.reset_size()
	refresh()
	_root.show()
	return true


func resume() -> void:
	refresh()
	_root.show()


func refresh() -> void:
	var values: Dictionary[int, PackedByteArray] = {}
	var city: RefCounted = selection.state.building(selection.city_id)
	values[1114] = str(city.morale).to_ascii_buffer()
	_grid.visible = not selection.selected.is_empty()
	if not selection.selected.is_empty() and selection.error == OK:
		var leader: GameState.Person = selection.state.persons[selection.selected[0]]
		values[1109] = leader.surname_code + leader.given_name_code
		values[1110] = String(selection.definitions.formation_names[selection.formation]).hex_decode()
		values[1111] = String(selection.definitions.formation_names[selection.ship]).hex_decode()
		values[1112] = ("%d/%d" % [selection.soldiers, city.soldiers]).to_ascii_buffer()
		values[1113] = ("%d/%d" % [selection.cost(), selection.state.forces[selection.force_id].funds]).to_ascii_buffer()
		_grid.show_formation(selection.formation, selection.definitions.formation_positions[selection.formation])
		for pair: Array in [[selection.formation, [1115, 1117, 1119, 1121, 1123]], [selection.ship, [1116, 1118, 1120, 1122, 1124]]]:
			var preview: Dictionary = selection.preview(int(pair[0]))
			if preview["error"] == OK:
				for index in 5:
					values[int(pair[1][index])] = str(preview["values"][index]).to_ascii_buffer()
	else:
		values[1112] = ("   /%d" % city.soldiers).to_ascii_buffer()
		values[1113] = ("   /%d" % selection.state.forces[selection.force_id].funds).to_ascii_buffer()
	_refresh_cards()
	for id: int in _displayed:
		if not values.has(id):
			_values[id].texture = null
	for id: int in values:
		if _displayed.get(id) != values[id]:
			_set_value(id, values[id])
	_displayed = values
	_buttons[1000].disabled = selection.candidates.size() < 2
	_buttons[1001].disabled = selection.selected.is_empty() or selection.land_choices.size() < 2
	_buttons[1002].disabled = selection.selected.is_empty() or selection.ship_choices.size() < 2
	_buttons[1003].disabled = selection.selected.is_empty()
	_buttons[3001].disabled = not selection.can_execute()


func _refresh_cards() -> void:
	# Retain each officer's lettering across troop, ship and position changes.
	var previous := {}
	for card: Card in _cards:
		card._cancel_drag()
		previous[card.get_meta("person_id")] = card
	_cards.clear()
	if selection.error == OK:
		for id: int in selection.selected:
			var slot: int = selection.placements[id]
			if slot not in range(9):
				continue
			var card: Card = previous.get(id)
			if card == null:
				card = _create_card(id)
			else:
				previous.erase(id)
			card.position = _grid.cell_rect(slot).get_center() - card.size / 2
			var tactic: int = selection.tactics[id]
			var name := String(selection.definitions.tactic_names[tactic]).hex_decode() if tactic >= 0 else PackedByteArray()
			var hovered := is_inside_tree() and get_viewport().gui_get_hovered_control() == card
			card.show_person(selection.state.persons[id], name, id == selection.selected[0], hovered)
			_cards.append(card)
	for card: Control in previous.values():
		_root.remove_child(card)
		card.queue_free()


func _create_card(id: int) -> Card:
	var card := Card.new()
	card.set_meta("person_id", id)
	_root.add_child(card)
	card.setup(_font)
	card.mouse_filter = Control.MOUSE_FILTER_PASS
	card.drag_started.connect(func() -> void:
		_root.move_child(card, -1)
		_grid.highlight(selection.placements[id]))
	card.drag_moved.connect(func() -> void: _grid.highlight(_drop_position(card)))
	card.drag_cleared.connect(_grid.highlight.bind(-1))
	card.drag_finished.connect(_drop_card.bind(id, card))
	card.tactic_requested.connect(_choose_tactic.bind(id))
	return card


func _choose_people() -> void:
	if selection.open_selector() and not _selector.open(selection):
		selection.close_selector(false)
		push_error("Sortie officer selector cannot display this campaign state")


func _unhandled_key_input(event: InputEvent) -> void:
	if not _root.visible or not Preferences.companion_shortcuts_enabled():
		return
	if event.pressed or event.echo or event.ctrl_pressed or event.alt_pressed or event.meta_pressed or event.shift_pressed:
		return
	if _selector._root.visible or _formation_selector._root.visible or _number.is_open():
		return
	var reverse := Input.is_key_pressed(KEY_SPACE)
	if event.keycode == KEY_QUOTELEFT:
		if selection.recall_formation(reverse):
			refresh()
		get_viewport().set_input_as_handled()
		return
	if selection.selected.is_empty():
		return
	var family := TACTIC_KEYS.find(event.keycode)
	if family >= 0:
		var hovered := get_viewport().gui_get_hovered_control()
		if hovered is Card and hovered in _cards:
			selection.cycle_officer_tactic(int(hovered.get_meta("person_id")), family, reverse)
		else:
			selection.configure_tactics(family)
	elif event.keycode in range(KEY_1, KEY_7):
		selection.cycle_formation(event.keycode - KEY_1, reverse)
	elif event.keycode == KEY_Y:
		selection.cycle_ship(reverse)
	elif event.keycode in [KEY_Z, KEY_X]:
		selection.sort_placements(&"strength" if event.keycode == KEY_Z else &"intelligence")
	elif event.keycode == KEY_C:
		selection.protect_strategist()
	elif event.keycode == KEY_V:
		selection.prefer_rear_placements()
	else:
		return
	refresh()
	get_viewport().set_input_as_handled()


func _selector_closed(accepted: bool) -> void:
	selection.close_selector(accepted)
	refresh()


func _choose_tactic(person_id: int) -> void:
	var choices: Array[int] = selection.tactic_choices(person_id)
	if not choices.is_empty():
		_tactic_person = person_id
		_formation_selector.open_tactic(selection.definitions, choices, false, selection.state)


func _drop_position(card: Control) -> int:
	var card_rect := Rect2(card.position, card.size)
	var best := -1
	var best_area := 0.0
	for value: Variant in selection.definitions.formation_positions[selection.formation]:
		var position := int(value)
		if position < 0 or position >= 9:
			continue
		var cell := _grid.cell_rect(position)
		var overlap := card_rect.intersection(cell)
		var area := overlap.size.x * overlap.size.y if overlap.has_area() else 0.0
		if area > best_area:
			best = position
			best_area = area
	return best


func _drop_card(person_id: int, card: Control) -> void:
	var best := _drop_position(card)
	if best >= 0:
		selection.move_to_position(person_id, best)
	refresh()


func _set_value(id: int, raw: PackedByteArray) -> void:
	var control := _control(id)
	var operand := int(control["operand"])
	var extent := Vector2i(operand & 65535, operand >> 16)
	var pos := ORIGIN + Vector2i(int(control["position"][0]), int(control["position"][1]))
	var text: TextureRect = _values[id]
	_font.set_label(text, raw)
	text.position = Vector2(pos + Vector2i((extent.x - _font.measure(raw, 16)) / 2, (extent.y - 16) / 2))


func _control(id: int) -> Dictionary:
	for row: Dictionary in _rules["controls"]:
		if int(row["id"]) == id:
			return row
	return {}


func _setup_button(id: int, pos: Vector2i, dir: String) -> void:
	var button := CampaignButton.new()
	button.mouse_filter = Control.MOUSE_FILTER_PASS
	button.position = Vector2(pos)
	button.texture_normal = _texture(dir + "button_%d_0.png" % id)
	button.texture_hover = _texture(dir + "button_%d_1.png" % id)
	button.texture_pressed = _texture(dir + "button_%d_2.png" % id)
	button.texture_disabled = _texture(dir + "button_%d_4.png" % id)
	_root.add_child(button)
	_buttons[id] = button


func _add_image(path: String, pos: Vector2i) -> void:
	var image := TextureRect.new()
	image.texture = _texture(path)
	image.position = Vector2(pos)
	image.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(image)


func _cancel() -> void:
	_root.hide()
	cancelled.emit()


static func _texture(path: String) -> Texture2D:
	return OriginalImage.load_keyed_texture(path)
