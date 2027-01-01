extends CanvasLayer
## Orders an officer party from the selected garrison.

signal prepared(plan: Dictionary)
signal cancelled

const CampaignButton := preload("res://presentation/hud/campaign_button.gd")
const Selection = preload("res://core/commands/transfer_selection.gd")
const PersonList = preload("res://presentation/menu/person_selector.gd")
const Target = preload("res://presentation/menu/sortie_target_dialog.gd")
const Portrait = preload("res://presentation/menu/patrol_person_view.gd")
const DIR := "res://imported/development/"
const PATROL := "res://imported/patrol/"
const ORIGIN := Vector2(304, 248)

var _root := MapView.WindowPlayback.modal_surface()
var _people := PersonList.new()
var _targets := Target.new()
var _portrait := Portrait.new()
var _font: OriginalFont
var _terrain: RefCounted
var _selection: RefCounted
var _captions: Dictionary
var _header: TextureRect
var _arrival: TextureRect
var _destination: TextureRect
var _page_label: TextureRect
var _total: TextureRect
var _rows: Array[TextureRect] = []
var _choose_site: CampaignButton
var _choose_people: CampaignButton
var _previous: CampaignButton
var _next: CampaignButton
var _execute: CampaignButton
var _page := 0
var _active := false


func setup(font: OriginalFont, terrain: RefCounted) -> void:
	_font = font
	_terrain = terrain
	var source: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/original/art/development-dialog-rules.json"))
	_captions = source["transfer"]["captions"]
	layer = 30
	add_child(_root)
	_image(DIR + "transfer_frame.png", ORIGIN - Vector2(64, 80))
	_image(DIR + "transfer_title.png", ORIGIN + Vector2(16, -60))
	_image(DIR + "transfer_separator.png", ORIGIN + Vector2(0, 40))
	_image(DIR + "transfer_table.png", ORIGIN + Vector2(104, 88))
	_image(DIR + "transfer_arrival.png", ORIGIN + Vector2(256, 0))
	_image(DIR + "transfer_destination.png", ORIGIN + Vector2(104, 48))
	_image(DIR + "transfer_page.png", ORIGIN + Vector2(160, 244))
	_image(DIR + "transfer_page.png", ORIGIN + Vector2(344, 244))
	_image(DIR + "transfer_help.png", Vector2(0, 736))
	_header = _image("", ORIGIN)
	_arrival = _image("", Vector2.ZERO)
	_destination = _image("", Vector2.ZERO)
	_page_label = _image("", Vector2.ZERO)
	_total = _image("", Vector2.ZERO)
	for unused in 5:
		_rows.append(_image("", Vector2.ZERO))
	_portrait.position = ORIGIN + Vector2(192, 96)
	_root.add_child(_portrait)
	_portrait.setup(font)
	_choose_site = _button(DIR + "transfer_destination_button_", Vector2(0, 48))
	_choose_site.activated.connect(_open_targets.unbind(1))
	_choose_people = _button(DIR + "transfer_officers_button_", Vector2(0, 88))
	_choose_people.activated.connect(_open_people.unbind(1))
	_previous = _button(DIR + "transfer_previous_", Vector2(104, 240), 3)
	_previous.activated.connect(func(_at: Vector2) -> void: _page -= 1; _refresh())
	_next = _button(DIR + "transfer_next_", Vector2(220, 240), 3)
	_next.activated.connect(func(_at: Vector2) -> void: _page += 1; _refresh())
	_execute = _button(PATROL + "button_3001_", Vector2(206, 292))
	_execute.activated.connect(_confirm.unbind(1))
	var cancel := _button(PATROL + "button_3002_", Vector2(294, 292))
	cancel.activated.connect(_cancel.unbind(1))
	_root.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT and event.pressed:
			_cancel()
			_root.accept_event())
	add_child(_people)
	_people.setup(font)
	_people.closed.connect(func(accepted: bool) -> void:
		_selection.close_selector(accepted)
		if accepted:
			_page = 0
		_refresh())
	add_child(_targets)
	_targets.setup(font)
	_targets.selected.connect(func(id: int) -> void:
		_selection.destination = id
		_root.show()
		_refresh())
	_targets.cancelled.connect(func() -> void: _root.show())
	_root.hide()


func open(state: GameState, force: int, city: int) -> bool:
	_selection = Selection.new(state, force, city, _terrain)
	if _selection.candidates.is_empty() or _selection.destinations.is_empty():
		return false
	_page = 0
	_active = true
	_header.texture = _texture(PATROL + "city_%d.png" % city)
	_refresh()
	_root.show()
	return true


func is_active() -> bool:
	return _active


func choose_target(id: int) -> bool:
	return _targets.choose_target(id)


func cancel_map_picker() -> bool:
	if not _targets._root.visible or _targets._list._root.visible:
		return false
	_targets.cancel()
	return true


func _open_targets() -> void:
	_root.hide()
	_targets.open(_selection, "transfer")


func _open_people() -> void:
	if _selection.open_selector() and not _people.open(_selection):
		_selection.close_selector(false)
		push_error("Transfer officer list could not open")


func _refresh() -> void:
	var place: RefCounted = _selection.state.building(_selection.destination)
	var date := _text("no_arrival") if place == null else _substitute(_text("arrival"), "%3d", ("%3d" % _selection.travel_days()).to_ascii_buffer())
	_draw(_arrival, date, Rect2i(256, 0, 152, 32))
	_draw(_destination, PackedByteArray() if place == null else _selection.destination_name(_selection.destination), Rect2i(104, 48, 144, 32))
	var count: int = _selection.selected.size()
	var pages := (count + 4) / 5
	_draw(_page_label, ("%d/%d" % [_page + 1, pages]).to_ascii_buffer() if count > 0 else PackedByteArray(), Rect2i(160, 244, 56, 24))
	_draw(_total, _substitute(_text("total"), "%d", str(count).to_ascii_buffer()) if count > 0 else PackedByteArray(), Rect2i(288, 244, 48, 24))
	_previous.disabled = _page == 0
	_next.disabled = _page + 1 >= pages
	_choose_site.disabled = _selection.destinations.size() == 1
	_choose_people.disabled = _selection.candidates.size() == 1
	_execute.disabled = not _selection.can_execute()
	_portrait.set_person(_selection.state, null if count == 0 else _selection.state.persons[_selection.selected[0]])
	for index in 5:
		var row := _page * 5 + index
		var name := PackedByteArray()
		if row < count:
			var officer: GameState.Person = _selection.state.persons[_selection.selected[row]]
			name = officer.surname_code + officer.given_name_code
		_draw(_rows[index], name, Rect2i(104, 128 + index * 20, 80, 16))


func _confirm() -> void:
	var plan: Dictionary = _selection.prepare()
	if plan["error"] != OK:
		push_error("Officer transfer could not be prepared: %s" % error_string(plan["error"]))
		return
	_active = false
	_root.hide()
	prepared.emit(plan)


func _cancel() -> void:
	_active = false
	_root.hide()
	cancelled.emit()


func _text(role: String) -> PackedByteArray:
	return String(_captions[role]["text"]["raw_hex"]).hex_decode().slice(0, -1)


func _draw(node: TextureRect, text: PackedByteArray, bounds: Rect2i) -> void:
	node.texture = null if text.is_empty() else ImageTexture.create_from_image(_font.render(text, 16, 7))
	node.reset_size()
	node.position = ORIGIN + Vector2(bounds.position + Vector2i((bounds.size.x - _font.measure(text, 16)) / 2, (bounds.size.y - 16) / 2))


func _image(path: String, position: Vector2) -> TextureRect:
	var node := TextureRect.new()
	node.position = position
	if not path.is_empty():
		node.texture = _texture(path)
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(node)
	return node


func _button(prefix: String, position: Vector2, off := 4) -> CampaignButton:
	var button := CampaignButton.new()
	button.position = ORIGIN + position
	button.texture_normal = _texture(prefix + "0.png")
	button.texture_hover = _texture(prefix + "1.png")
	button.texture_pressed = _texture(prefix + "2.png")
	button.texture_disabled = _texture(prefix + "%d.png" % off)
	_root.add_child(button)
	return button


static func _substitute(template: PackedByteArray, token: String, value: PackedByteArray) -> PackedByteArray:
	return template.hex_encode().replace(token.to_ascii_buffer().hex_encode(), value.hex_encode()).hex_decode()


static func _texture(path: String) -> Texture2D:
	return ImageTexture.create_from_image(OriginalImage.load_png(path))
