extends CanvasLayer
## Review proposed force-wide appointments before applying them together.

signal prepared(plan: Dictionary)

const CampaignButton := preload("res://presentation/hud/campaign_button.gd")
const Ranks = preload("res://core/rules/officer_ranks.gd")
const Definitions = preload("res://core/data/army_definitions.gd")
const Picker = preload("res://presentation/menu/rank_picker.gd")
const ART := "res://imported/development/"
const PATROL := "res://imported/patrol/"
const ORIGIN := Vector2(208, 204)
const ROWS := 10

var _root := MapView.WindowPlayback.modal_surface()
var _people := PersonSelector.new()
var _picker := Picker.new()
var _font: OriginalFont
var _rules: Dictionary
var _state: GameState
var _definitions: RefCounted
var _force_id: int
var _candidates: Array[int]
var _ranks: Array[int]
var _roster: Dictionary
var _changes: Dictionary
var _names: Array
var _widths: Array
var _inputs: Dictionary
var _values: Dictionary
var _cells: Array[Array] = []
var _page := 0
var _person := -1


func setup(font: OriginalFont) -> void:
	_font = font
	_rules = JSON.parse_string(FileAccess.get_file_as_string("res://assets/original/art/development-dialog-rules.json"))["ranks"]
	_names = JSON.parse_string(FileAccess.get_file_as_string(PATROL + "selector.json"))["rank_definitions"]
	_widths = JSON.parse_string(FileAccess.get_file_as_string(ART + "rank_picker.json"))["table_widths"]
	layer = 30
	add_child(_root)
	_root.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT and event.pressed:
			_root.hide()
			_root.accept_event())
	_picture(ART + "ranks_frame.png", ORIGIN - Vector2(64, 80))
	_picture(ART + "ranks_table.png", _position(2560))
	_picture(ART + "ranks_window_help.png", Vector2(0, 736))
	var title := _picture("", ORIGIN + Vector2(16, -62))
	title.texture = ImageTexture.create_from_image(_font.render(_caption("title"), 24, 7))
	for entry: Array in [[1100, "increase"], [1101, "decrease"], [1105, "officer"]]:
		var label := _picture("", Vector2.ZERO)
		_write(label, _caption(entry[1]), _position(entry[0]), _extent(entry[0]))
	_picture(ART + "transfer_page.png", _position(1106))
	for id: int in [1102, 1103, 1104, 1106]:
		_values[id] = _picture("", Vector2.ZERO)
	for row in ROWS:
		var cells: Array[TextureRect] = []
		for column in _widths.size():
			cells.append(_picture("", Vector2.ZERO))
		_cells.append(cells)
	_inputs[1000] = _button(ART + "ranks_manual_button_", _position(1000), _open_people)
	_inputs[1001] = _button(ART + "ranks_vacancies_button_", _position(1001), func() -> void: _propose(false))
	_inputs[1002] = _button(ART + "ranks_promotion_button_", _position(1002), func() -> void: _propose(true))
	_inputs[1003] = _button(ART + "ranks_clear_button_", _position(1003), _clear)
	_inputs[1004] = _button(ART + "transfer_previous_", _position(1004), func() -> void: _page -= 1; _refresh(), 3)
	_inputs[1005] = _button(ART + "transfer_next_", _position(1005), func() -> void: _page += 1; _refresh(), 3)
	_inputs[3001] = _button(PATROL + "button_3001_", ORIGIN + Vector2(398, 380), _confirm)
	_button(PATROL + "button_3002_", ORIGIN + Vector2(486, 380), _root.hide)
	add_child(_people)
	_people.setup(font)
	_people.closed.connect(_choose_rank)
	add_child(_picker)
	_picker.setup(font)
	_picker.closed.connect(_set_rank)
	_root.hide()


func open(state: GameState) -> bool:
	_state = state
	_force_id = state.player_force
	_candidates = Ranks.candidates(state, _force_id)
	_ranks = Ranks.available(state, _force_id, _candidates)
	if _candidates.is_empty() or _ranks.is_empty():
		return false
	_definitions = Definitions.new(state.scenario_id)
	_roster.clear()
	for id: int in _candidates:
		var rank: int = state.persons[id].rank
		_roster[id] = -1 if rank == 76 else rank
	_page = 0
	_refresh()
	_root.show()
	return true


func is_active() -> bool:
	return _root.visible


func _open_people() -> void:
	_people.open_single_choice(_state, _candidates, -1, "ranks")


func _choose_rank(accepted: bool) -> void:
	if not accepted:
		return
	_person = _people.selection.selector_selected[0]
	var holders := {}
	for id: int in _roster:
		if _roster[id] >= 0:
			holders[_roster[id]] = id
	_picker.open(_state, _ranks, holders)


func _set_rank(accepted: bool, rank: int) -> void:
	if not accepted:
		return
	if rank >= 0:
		for id: int in _roster:
			if id != _person and _roster[id] == rank:
				_roster[id] = -1
	_roster[_person] = rank
	_page = 0
	_refresh()


func _propose(promote: bool) -> void:
	Ranks.propose(_state, _roster, _ranks, promote)
	_page = 0
	_refresh()


func _clear() -> void:
	for id: int in _roster:
		_roster[id] = -1
	_page = 0
	_refresh()


func _refresh() -> void:
	_changes.clear()
	var increases := 0
	var decreases := 0
	for id: int in _roster:
		var old: int = _state.persons[id].rank
		var rank: int = _roster[id]
		if old == rank or (old == 76 and rank == -1):
			continue
		_changes[id] = rank
		var loyalty := Ranks.wage_change(_state, old, rank)
		increases += int(loyalty > 0)
		decreases += int(loyalty < 0)
	var count := _changes.size()
	for item: Array in [[1102, "%d / %d" % [_page + 1, maxi(1, ceili(count / float(ROWS)))]], [1103, str(increases)], [1104, str(decreases)], [1106, str(count)]]:
		_write(_values[item[0]], String(item[1]).to_ascii_buffer(), _position(item[0]), _extent(item[0]))
	_inputs[1001].disabled = not _roster.values().has(-1) or _ranks.all(func(rank: int) -> bool: return rank in _roster.values())
	_inputs[1002].disabled = _roster.values().all(func(rank: int) -> bool: return rank < 0) or _ranks.all(func(rank: int) -> bool: return rank in _roster.values())
	_inputs[1003].disabled = _roster.values().all(func(rank: int) -> bool: return rank < 0)
	_inputs[1004].visible = _page > 0
	_inputs[1005].visible = (_page + 1) * ROWS < count
	_inputs[3001].disabled = count == 0
	var ids := _changes.keys()
	for index in ROWS:
		var row := index + _page * ROWS
		var values := _preview(ids[row]) if row < count else []
		var point := _position(2560) + Vector2(0, 36 + index * 20)
		for column in _widths.size():
			var extent := Vector2(_widths[column], 24)
			_write(_cells[index][column], values[column] if column < values.size() else PackedByteArray(), point, extent)
			point.x += extent.x


func _preview(id: int) -> Array:
	var person: GameState.Person = _state.persons[id]
	var rank: int = _roster[id]
	var name := _caption("none") if rank < 0 else String(_names[rank]["name_hex"]).hex_decode().slice(0, -1)
	var before: Array = _definitions.rank_attribute_bonuses[person.rank] if person.rank >= 0 else [0, 0]
	var after: Array = _definitions.rank_attribute_bonuses[rank] if rank >= 0 else [0, 0]
	var values := [person.surname_code + person.given_name_code, name,
		str(10000 if rank < 0 else _definitions.rank_limits[rank]).to_ascii_buffer()]
	var abilities := [person.effective_leadership, person.effective_strength, person.effective_intelligence, person.effective_politics]
	for index in abilities.size():
		var flag := 1 << index
		var base: int = abilities[index] - (int(before[1]) if int(before[0]) & flag else 0)
		var text := "%d+%d" % [base, after[1]] if int(after[0]) & flag else str(abilities[index])
		values.append(text.to_ascii_buffer())
	return values


func _confirm() -> void:
	if _changes.is_empty():
		return
	_root.hide()
	prepared.emit({"kind": "ranks", "force": _force_id, "ranks": _changes.duplicate()})


func _position(id: int) -> Vector2:
	var position: Array = _rules["controls"][str(id)]["position"]
	return ORIGIN + Vector2(position[0], position[1])


func _extent(id: int) -> Vector2:
	var extent: Array = _rules["controls"][str(id)]["size"]
	return Vector2(extent[0], extent[1])


func _caption(role: String) -> PackedByteArray:
	return String(_rules["captions"][role]["text"]["raw_hex"]).hex_decode().slice(0, -1)


func _write(label: TextureRect, raw: PackedByteArray, position: Vector2, extent: Vector2) -> void:
	_font.set_label(label, raw)
	label.position = position + Vector2((extent.x - _font.measure(raw, 16)) / 2, (extent.y - 16) / 2)


func _picture(path: String, position: Vector2) -> TextureRect:
	var picture := TextureRect.new()
	picture.position = position
	picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if not path.is_empty():
		picture.texture = _texture(path)
	_root.add_child(picture)
	return picture


func _button(prefix: String, position: Vector2, clicked: Callable, disabled := 4) -> TextureButton:
	var button := CampaignButton.new()
	button.position = position
	button.texture_normal = _texture(prefix + "0.png")
	button.texture_hover = _texture(prefix + "1.png")
	button.texture_pressed = _texture(prefix + "2.png")
	button.texture_disabled = _texture(prefix + "%d.png" % disabled)
	button.activated.connect(clicked.unbind(1))
	_root.add_child(button)
	return button


static func _texture(path: String) -> ImageTexture:
	return ImageTexture.create_from_image(OriginalImage.load_png(path))
