extends CanvasLayer
## The source court window shows ten dismissed officers or prisoners per page.

signal confirmed(officers: Array[int])

const CampaignButton := preload("res://presentation/hud/campaign_button.gd")
const Selection = preload("res://core/commands/dismissal_selection.gd")
const ART := "res://imported/development/"
const PATROL := "res://imported/patrol/"
const PAGE_SIZE := 10

var _root := MapView.WindowPlayback.modal_surface()
var _people := PersonSelector.new()
var _portrait := PatrolPersonView.new()
var _selection: RefCounted
var _font: OriginalFont
var _rules: Dictionary
var _origin: Vector2
var _choose: TextureButton
var _previous: TextureButton
var _next: TextureButton
var _execute: TextureButton
var _page_text: TextureRect
var _count: TextureRect
var _statuses: Array
var _cells: Array[TextureRect] = []
var _page := 0


func setup(font: OriginalFont) -> void:
	_font = font
	_rules = JSON.parse_string(FileAccess.get_file_as_string("res://assets/original/art/development-dialog-rules.json"))["officer_dismissal"]
	_statuses = JSON.parse_string(FileAccess.get_file_as_string(PATROL + "selector.json"))["status_names"]
	var content: Array = _rules["content_rect"]
	_origin = Vector2(content[0], content[1])
	layer = 30
	add_child(_root)
	_root.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT and event.pressed:
			_root.hide()
			_root.accept_event())
	_picture(ART + "officer_dismissal_frame.png", _origin - Vector2(64, 80))
	_picture(ART + "officer_dismissal_window_help.png", Vector2(0, 736))
	var title := _picture("", _origin + Vector2(16, -62))
	title.texture = ImageTexture.create_from_image(font.render(_caption("title"), 24, 7))
	_picture(ART + "officer_dismissal_table.png", _position(2560))
	_picture(ART + "transfer_page.png", _position(1100))
	_picture(ART + "transfer_page.png", _position(1102))
	_write(_picture(), _caption("officer"), _position(1101), 48)
	_page_text = _picture()
	_count = _picture()
	for index in PAGE_SIZE * 4:
		_cells.append(_picture())
	_portrait.position = _position(2200)
	_root.add_child(_portrait)
	_portrait.setup(font)
	_choose = _button(ART + "officer_dismissal_target_button_", _position(1000), 4, func() -> void:
		if _selection.open_selector() and not _people.open(_selection):
			_selection.close_selector(false))
	_previous = _button(ART + "transfer_previous_", _position(1001), 3, func() -> void: _page -= 1; _refresh())
	_next = _button(ART + "transfer_next_", _position(1002), 3, func() -> void: _page += 1; _refresh())
	var footer := Vector2(content[2], content[3]) + Vector2(-210, 20)
	_execute = _button(PATROL + "button_3001_", footer, 4, _confirm)
	_button(PATROL + "button_3002_", footer + Vector2(88, 0), 4, _root.hide)
	add_child(_people)
	_people.setup(font)
	_people.closed.connect(func(accepted: bool) -> void:
		_selection.close_selector(accepted)
		if accepted:
			_page = 0
		_refresh())
	_root.hide()


func open(state: GameState) -> bool:
	_selection = Selection.new(state)
	if _selection.candidates.is_empty():
		return false
	_page = 0
	_refresh()
	_root.show()
	return true


func is_active() -> bool:
	return _root.visible


func _confirm() -> void:
	if _selection.can_execute():
		_root.hide()
		confirmed.emit(_selection.selected.duplicate())


func _refresh() -> void:
	var selected: Array[int] = _selection.selected
	var count := selected.size()
	var pages := (count + PAGE_SIZE - 1) / PAGE_SIZE
	_choose.disabled = _selection.candidates.size() == 1
	_execute.disabled = count == 0
	_previous.disabled = _page == 0
	_next.disabled = _page + 1 >= pages
	_write(_page_text, ("%d/%d" % [_page + 1, pages]).to_ascii_buffer() if count > 0 else PackedByteArray(), _position(1100), 56)
	var total := _caption("total").hex_encode().replace("2564", str(count).to_ascii_buffer().hex_encode()).hex_decode()
	_write(_count, total if count > 0 else PackedByteArray(), _position(1102), 56)
	var state: GameState = _selection.state
	_portrait.set_person(state, state.persons[selected[0]] if count > 0 else null)
	var widths: Array = _rules["table_column_widths"]
	var table := _position(2560)
	for index in PAGE_SIZE:
		var row := _page * PAGE_SIZE + index
		var officer: GameState.Person = state.persons[selected[row]] if row < count else null
		var values: Array[PackedByteArray] = []
		if officer != null:
			var force := state.person_force(officer.id)
			values = [officer.surname_code + officer.given_name_code, String(_statuses[officer.status]["bytes_hex"]).hex_decode(),
				state.force_name_bytes(force), str(mini(100, int(officer.force_affinity[force]))).to_ascii_buffer() if force >= 0 else PackedByteArray()]
		var position := table + Vector2(0, 38 + index * 20)
		for column in widths.size():
			_write(_cells[index * widths.size() + column], values[column] if officer != null else PackedByteArray(), position, widths[column])
			position.x += widths[column]


func _position(id: int) -> Vector2:
	var position: Array = _rules["controls"][str(id)]["position"]
	return _origin + Vector2(position[0], position[1])


func _caption(role: String) -> PackedByteArray:
	return String(_rules["captions"][role]["text"]["raw_hex"]).hex_decode().slice(0, -1)


func _write(label: TextureRect, raw: PackedByteArray, position: Vector2, width: int) -> void:
	_font.set_label(label, raw)
	label.position = position + Vector2((width - _font.measure(raw, 16)) / 2, 4)


func _picture(path := "", position := Vector2.ZERO) -> TextureRect:
	var picture := TextureRect.new()
	picture.position = position
	picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if not path.is_empty():
		picture.texture = _texture(path)
	_root.add_child(picture)
	return picture


func _button(prefix: String, position: Vector2, disabled: int, clicked: Callable) -> TextureButton:
	var button := CampaignButton.new()
	button.position = position
	button.texture_normal = _texture(prefix + "0.png")
	button.texture_hover = _texture(prefix + "1.png")
	button.texture_pressed = _texture(prefix + "2.png")
	button.texture_disabled = _texture(prefix + "%d.png" % disabled)
	button.activated.connect(clicked.unbind(1))
	_root.add_child(button)
	return button


static func _texture(path: String) -> Texture2D:
	return ImageTexture.create_from_image(OriginalImage.load_png(path))
