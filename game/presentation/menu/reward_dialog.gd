extends CanvasLayer
## The force-wide reward window opened from the city's personnel menu.

signal prepared(plan: Dictionary)

const CampaignButton := preload("res://presentation/hud/campaign_button.gd")
const Selection = preload("res://core/commands/reward_selection.gd")
const Reward = preload("res://core/rules/officer_reward.gd")
const Portrait = preload("res://presentation/menu/patrol_person_view.gd")
const ART := "res://imported/development/"
const PATROL := "res://imported/patrol/"
const ORIGIN := Vector2(280, 216)
const ROWS := 10

var _root := MapView.WindowPlayback.modal_surface()
var _people := PersonSelector.new()
var _portrait := Portrait.new()
var _font: OriginalFont
var _selection: RefCounted
var _data: Dictionary
var _choose: CampaignButton
var _previous: CampaignButton
var _next: CampaignButton
var _execute: CampaignButton
var _page := 0
var _direct_picker := false
var _page_text: TextureRect
var _count_text: TextureRect
var _funds_text: TextureRect
var _names: Array[TextureRect] = []
var _loyalties: Array[TextureRect] = []


func setup(font: OriginalFont) -> void:
	_font = font
	_data = JSON.parse_string(FileAccess.get_file_as_string("res://assets/original/art/development-dialog-rules.json"))["reward"]
	layer = 30
	add_child(_root)
	_picture(ART + "reward_frame.png", ORIGIN - Vector2(64, 80))
	_picture(ART + "reward_title.png", ORIGIN + Vector2(16, -60))
	_picture(ART + "reward_table.png", _position(2560))
	_picture(ART + "transfer_page.png", _position(1100))
	_picture(ART + "transfer_page.png", _position(1102))
	_picture(ART + "reward_value.png", _position(1104))
	_picture(ART + "reward_window_help.png", Vector2(0, 736))
	_write(_picture(), _caption("funds"), _position(1103), Vector2(96, 32))
	_write(_picture(), _caption("selected_officers"), _position(1101), Vector2(48, 24))
	_page_text = _picture()
	_count_text = _picture()
	_funds_text = _picture()
	for index in ROWS:
		_names.append(_picture())
		_loyalties.append(_picture())
	_portrait.position = _position(2200)
	_root.add_child(_portrait)
	_portrait.setup(font)
	_choose = _button(ART + "reward_officers_button_", _position(1000), 4)
	_previous = _button(ART + "transfer_previous_", _position(1001), 3)
	_next = _button(ART + "transfer_next_", _position(1002), 3)
	_execute = _button(PATROL + "button_3001_", ORIGIN + Vector2(230, 356), 4)
	var cancel := _button(PATROL + "button_3002_", ORIGIN + Vector2(318, 356), 4)
	_choose.activated.connect(_choose_officers.unbind(1))
	_previous.activated.connect(func(_at: Vector2) -> void: _page -= 1; _refresh())
	_next.activated.connect(func(_at: Vector2) -> void: _page += 1; _refresh())
	_execute.activated.connect(_confirm.unbind(1))
	cancel.activated.connect(_root.hide.unbind(1))
	_root.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT:
			_root.hide()
			_root.accept_event())
	add_child(_people)
	_people.setup(font)
	_people.closed.connect(_close_selector)
	_root.hide()


func open(state: GameState, city: int) -> bool:
	_selection = Selection.new(state, state.player_force, city)
	if _selection.candidates.is_empty():
		return false
	_page = 0
	_refresh()
	_root.show()
	return true


func open_direct_picker(state: GameState) -> bool:
	_selection = Selection.new(state, state.player_force, -1)
	_selection.selected.clear()
	if not _selection.open_selector(true):
		return false
	_direct_picker = _people.open(_selection)
	if not _direct_picker:
		_selection.close_selector(false)
	return _direct_picker


func is_active() -> bool:
	return _root.visible or _direct_picker


func _choose_officers() -> void:
	if _selection.open_selector() and not _people.open(_selection):
		_selection.close_selector(false)


func _close_selector(accepted: bool) -> void:
	_selection.close_selector(accepted)
	if _direct_picker:
		_direct_picker = false
		if accepted:
			_confirm()
		return
	if accepted:
		_page = 0
	_refresh()


func _refresh() -> void:
	var count: int = _selection.selected.size()
	var pages := (count + ROWS - 1) / ROWS
	var funds: int = _selection.state.forces[_selection.force_id].funds
	_previous.disabled = _page == 0
	_next.disabled = _page + 1 >= pages
	_choose.disabled = _selection.candidates.size() == 1
	_execute.disabled = not _selection.can_execute()
	_write(_page_text, ("%d/%d" % [_page + 1, pages]).to_ascii_buffer() if count > 0 else PackedByteArray(), _position(1100), Vector2(56, 24))
	var total := _caption("total").hex_encode().replace("2564", str(count).to_ascii_buffer().hex_encode()).hex_decode()
	_write(_count_text, total if count > 0 else PackedByteArray(), _position(1102), Vector2(56, 24))
	var price := ("%d/%d" % [count * Reward.COST, funds]) if count > 0 else "/%d" % funds
	_write(_funds_text, price.to_ascii_buffer(), _position(1104), Vector2(112, 32))
	_portrait.set_person(_selection.state, _selection.state.persons[_selection.selected[0]] if count > 0 else null)
	var table := _position(2560)
	for index in ROWS:
		var row := _page * ROWS + index
		var person: GameState.Person = _selection.state.persons[_selection.selected[row]] if row < count else null
		var officer_name := person.surname_code + person.given_name_code if person != null else PackedByteArray()
		var loyalty := str(Reward.loyalty(_selection.state, person)).to_ascii_buffer() if person != null else PackedByteArray()
		_write(_names[index], officer_name, table + Vector2(0, 40 + index * 20), Vector2(80, 16))
		_write(_loyalties[index], loyalty, table + Vector2(80, 40 + index * 20), Vector2(64, 16))


func _confirm() -> void:
	var plan: Dictionary = _selection.prepare()
	if plan["error"] == OK:
		_root.hide()
		prepared.emit(plan)


func _position(id: int) -> Vector2:
	var raw: Array = _data["controls"][str(id)]["position"]
	return ORIGIN + Vector2(raw[0], raw[1])


func _caption(role: String) -> PackedByteArray:
	return String(_data["captions"][role]["text"]["raw_hex"]).hex_decode().slice(0, -1)


func _write(label: TextureRect, raw: PackedByteArray, position: Vector2, extent: Vector2) -> void:
	_font.set_label(label, raw)
	label.position = position + Vector2((extent.x - _font.measure(raw, 16)) / 2, (extent.y - 16) / 2)


func _picture(path := "", position := Vector2.ZERO) -> TextureRect:
	var picture := TextureRect.new()
	picture.position = position
	picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if not path.is_empty():
		picture.texture = _texture(path)
	_root.add_child(picture)
	return picture


func _button(prefix: String, position: Vector2, disabled_state: int) -> CampaignButton:
	var button := CampaignButton.new()
	button.position = position
	button.texture_normal = _texture(prefix + "0.png")
	button.texture_hover = _texture(prefix + "1.png")
	button.texture_pressed = _texture(prefix + "2.png")
	button.texture_disabled = _texture(prefix + "%d.png" % disabled_state)
	_root.add_child(button)
	return button


static func _texture(path: String) -> Texture2D:
	return ImageTexture.create_from_image(OriginalImage.load_png(path))
