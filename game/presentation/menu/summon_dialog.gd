extends CanvasLayer
## Summons officers from several other garrisons in one command.

signal prepared(plan: Dictionary)

const CampaignButton := preload("res://presentation/hud/campaign_button.gd")
const Selection = preload("res://core/commands/summon_selection.gd")
const ART := "res://imported/development/"
const PATROL := "res://imported/patrol/"
const ORIGIN := Vector2(216, 222)
const ROWS_PER_PAGE := 10

var _root := MapView.WindowPlayback.modal_surface()
var _people := PersonSelector.new()
var _portrait := PatrolPersonView.new()
var _font: OriginalFont
var _terrain: RefCounted
var _selection: RefCounted
var _captions: Dictionary
var _location: TextureRect
var _page_label: TextureRect
var _total: TextureRect
var _choose_people: TextureButton
var _previous: TextureButton
var _next: TextureButton
var _execute: TextureButton
var _rows: Array[Array] = []
var _page := 0


func setup(font: OriginalFont, terrain: RefCounted) -> void:
	_font = font
	_terrain = terrain
	var layout: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/original/art/development-dialog-rules.json"))
	_captions = layout["summon"]["captions"]
	layer = 30
	add_child(_root)
	_root.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT and event.pressed:
			_root.hide()
			_root.accept_event())
	_image(ART + "summon_frame.png", ORIGIN - Vector2(64, 80))
	_image(ART + "summon_title.png", ORIGIN + Vector2(16, -60))
	_image(ART + "summon_divider.png", ORIGIN + Vector2(0, 40))
	_image(ART + "summon_table.png", ORIGIN + Vector2(104, 48))
	_image(ART + "transfer_page.png", ORIGIN + Vector2(160, 302))
	_image(ART + "transfer_page.png", ORIGIN + Vector2(344, 302))
	_image(ART + "summon_window_help.png", Vector2(0, 736))
	_location = _image("", ORIGIN)
	_page_label = _image("", ORIGIN)
	_total = _image("", ORIGIN)
	for row in ROWS_PER_PAGE:
		_rows.append([_image("", ORIGIN), _image("", ORIGIN), _image("", ORIGIN)])
	_portrait.position = ORIGIN + Vector2(384, 56)
	_root.add_child(_portrait)
	_portrait.setup(font)
	_choose_people = _button(ART + "summon_officers_button_", Vector2(0, 48), _open_people)
	_previous = _button(ART + "transfer_previous_", Vector2(104, 296), _turn_page.bind(-1), 3)
	_next = _button(ART + "transfer_next_", Vector2(218, 296), _turn_page.bind(1), 3)
	_execute = _button(PATROL + "button_3001_", Vector2(382, 344), _confirm)
	_button(PATROL + "button_3002_", Vector2(470, 344), _root.hide)
	add_child(_people)
	_people.setup(font)
	_people.closed.connect(func(accepted: bool) -> void:
		_selection.close_selector(accepted)
		if accepted:
			_page = 0
		_refresh())
	_root.hide()


func open(state: GameState, city: int) -> bool:
	_selection = Selection.new(state, state.player_force, city, _terrain)
	if _selection.candidates.is_empty():
		return false
	_location.texture = _texture(PATROL + "city_%d.png" % city)
	_page = 0
	_refresh()
	_root.show()
	return true


func is_active() -> bool:
	return _root.visible


func _open_people() -> void:
	if _selection.open_selector() and not _people.open(_selection):
		_selection.close_selector(false)
		push_error("Summon officer list could not open")


func _turn_page(direction: int) -> void:
	_page += direction
	_refresh()


func _refresh() -> void:
	var count: int = _selection.selected.size()
	var pages := (count + ROWS_PER_PAGE - 1) / ROWS_PER_PAGE
	_draw(_page_label, ("%d/%d" % [_page + 1, pages]).to_ascii_buffer() if count > 0 else PackedByteArray(), 188, 306)
	_draw(_total, _format("total", count) if count > 0 else PackedByteArray(), 312, 306)
	_previous.disabled = _page == 0
	_next.disabled = _page + 1 >= pages
	_choose_people.disabled = _selection.candidates.size() < 2
	_execute.disabled = not _selection.can_execute()
	_portrait.set_person(_selection.state, null if count == 0 else _selection.state.persons[_selection.selected[0]])
	for index in ROWS_PER_PAGE:
		var row := _page * ROWS_PER_PAGE + index
		var name := PackedByteArray()
		var site := PackedByteArray()
		var arrival := PackedByteArray()
		if row < count:
			var officer: GameState.Person = _selection.state.persons[_selection.selected[row]]
			name = officer.surname_code + officer.given_name_code
			site = Selection.Transfer.site_name(_selection.state, officer.location)
			arrival = _format("arrival_format", _selection.arrival_days(officer))
		var y := 88 + index * 20
		_draw(_rows[index][0], name, 144, y)
		_draw(_rows[index][1], site, 232, y)
		_draw(_rows[index][2], arrival, 328, y)


func _confirm() -> void:
	var plan: Dictionary = _selection.prepare()
	if plan["error"] != OK:
		push_error("Summon order could not be prepared: %s" % error_string(plan["error"]))
		return
	_root.hide()
	prepared.emit(plan)


func _format(caption: String, value: int) -> PackedByteArray:
	var raw := String(_captions[caption]["text"]["raw_hex"]).hex_decode().slice(0, -1)
	return str(value).to_ascii_buffer() + raw.slice(2)


func _draw(node: TextureRect, text: PackedByteArray, x: int, y: int) -> void:
	node.texture = null if text.is_empty() else ImageTexture.create_from_image(_font.render(text, 16, 7))
	node.reset_size()
	node.position = ORIGIN + Vector2(x - _font.measure(text, 16) / 2, y)


func _image(path: String, position: Vector2) -> TextureRect:
	var node := TextureRect.new()
	node.position = position
	if not path.is_empty():
		node.texture = _texture(path)
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(node)
	return node


func _button(prefix: String, position: Vector2, pressed: Callable, disabled := 4) -> TextureButton:
	var button := CampaignButton.new()
	button.position = ORIGIN + position
	button.texture_normal = _texture(prefix + "0.png")
	button.texture_hover = _texture(prefix + "1.png")
	button.texture_pressed = _texture(prefix + "2.png")
	button.texture_disabled = _texture(prefix + "%d.png" % disabled)
	button.activated.connect(pressed.unbind(1))
	_root.add_child(button)
	return button


static func _texture(path: String) -> Texture2D:
	return ImageTexture.create_from_image(OriginalImage.load_png(path))
