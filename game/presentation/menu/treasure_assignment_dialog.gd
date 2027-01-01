extends CanvasLayer
## Original court windows for awarding and confiscating a treasure.

signal prepared(plan: Dictionary)

const CampaignButton := preload("res://presentation/hud/campaign_button.gd")
const Assignment = preload("res://core/commands/treasure_assignment.gd")
const Treasures = preload("res://core/rules/treasures.gd")
const TreasureRows = preload("res://presentation/menu/treasure_selector_rows.gd")
const Catalog = preload("res://presentation/menu/sortie_target_list.gd")
const Definitions = preload("res://core/data/army_definitions.gd")
const ART := "res://imported/development/"
const PATROL := "res://imported/patrol/"

var _root := MapView.WindowPlayback.modal_surface()
var _catalog := Catalog.new()
var _people: PersonSelector
var _subject_portrait := PatrolPersonView.new()
var _ruler_portrait := PatrolPersonView.new()
var _font: OriginalFont
var _state: GameState
var _force: GameState.Force
var _layout: Dictionary
var _artwork: Dictionary
var _confiscate: bool
var _variant: String
var _origin: Vector2
var _still: TextureRect
var _values := {}
var _buttons := {}
var _item_ids: Array[int] = []
var _officer_ids: Array[int] = []
var _item := -1
var _officer := -1
var _tactics: Array


func setup(font: OriginalFont, confiscate: bool) -> void:
	_font = font
	_confiscate = confiscate
	_variant = "treasure_confiscation" if confiscate else "treasure_award"
	var rules: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/original/art/development-dialog-rules.json"))
	_layout = rules[_variant]
	_artwork = JSON.parse_string(FileAccess.get_file_as_string(ART + "gift_treasures_targets.json"))
	var rect: Array = _layout["content_rect"]
	_origin = Vector2(rect[0], rect[1])
	var prefix := ART + _variant + "_"
	layer = 30
	add_child(_root)
	_root.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT and event.pressed:
			_root.hide()
			_root.accept_event())
	_picture(prefix + "frame.png", _origin - Vector2(64, 80))
	_picture(prefix + "title.png", _origin + Vector2(16, -60))
	_picture(prefix + "window_help.png", Vector2(0, 736))
	for key: String in _layout["controls"]:
		var spec: Dictionary = _layout["controls"][key]
		var id := int(key)
		if spec["type"] == 68:
			_picture(ART + "treasure_field_%dx%d.png" % spec["size"], _position(id))
		if id in range(1100, 1116):
			_values[id] = _picture("", _position(id))
	_still = _picture("", _position(2050))
	for pair: Array in [[_subject_portrait, 2200], [_ruler_portrait, 2201]]:
		_root.add_child(pair[0])
		pair[0].position = _position(pair[1])
		pair[0].setup(font)
	_button(1000, prefix + "treasure_button_", _position(1000), _choose_treasure)
	if not confiscate:
		_button(1001, prefix + "officer_button_", _position(1001), _choose_officer)
	var footer := Vector2(rect[2], rect[3]) + Vector2(0, 20)
	_button(3001, PATROL + "button_3001_", footer - Vector2(210, 0), _confirm)
	_button(3002, PATROL + "button_3002_", footer - Vector2(122, 0), _root.hide)
	add_child(_catalog)
	_catalog.setup(font)
	_catalog.closed.connect(_treasure_selected)
	if not confiscate:
		_people = PersonSelector.new()
		add_child(_people)
		_people.setup(font)
		_people.closed.connect(_officer_selected)
	_root.hide()


func open(state: GameState) -> bool:
	_state = state
	_force = state.forces[state.player_force]
	var items := Assignment.reclaimable(state, _force) if _confiscate else Treasures.held_by(state, _force.ruler)
	_officer_ids.clear()
	if not _confiscate:
		_officer_ids = Assignment.recipients(state, _force)
	if items.is_empty() or (not _confiscate and _officer_ids.is_empty()):
		return false
	_item_ids.assign(items.map(func(item: GameState.Treasure) -> int: return item.id))
	_item = _item_ids[0] if _item_ids.size() == 1 else -1
	_officer = _officer_ids[0] if _officer_ids.size() == 1 else -1
	_tactics = Definitions.new(state.scenario_id).tactic_names
	_refresh()
	_root.show()
	return true


func is_active() -> bool:
	return _root.visible


func _choose_treasure() -> void:
	_catalog.open_catalog(TreasureRows.new(_state), _item_ids, "gift_treasures_targets_", -1)


func _choose_officer() -> void:
	var ordered := _officer_ids.duplicate()
	ordered.sort_custom(func(a: int, b: int) -> bool:
		var first: int = _state.persons[a].force_affinity[_force.id]
		var second: int = _state.persons[b].force_affinity[_force.id]
		return first > second if first != second else a < b)
	_people.open_single_choice(_state, ordered, _officer, _variant)


func _treasure_selected(accepted: bool, id: int, _map: bool) -> void:
	if accepted:
		_item = id
		_refresh()


func _officer_selected(accepted: bool) -> void:
	if accepted and not _people.selection.selector_selected.is_empty():
		_officer = _people.selection.selector_selected[0]
		_refresh()


func _refresh() -> void:
	var shift := int(_confiscate)
	var ruler: GameState.Person = _state.persons[_force.ruler]
	var item: GameState.Treasure = _state.treasures.get(_item)
	var subject: GameState.Person = _state.persons.get(item.owner if _confiscate and item != null else _officer)
	_ruler_portrait.set_person(_state, ruler)
	_subject_portrait.set_person(_state, subject)
	_write(1100 + shift, _caption("ruler"))
	if _confiscate:
		_write(1100, _caption("officer"))
	_write(1101 + shift, _caption("category"))
	_write(1102 + shift, _caption("ability"))
	_write(1104 + shift, _caption("loyalty"))
	for id in [1103, 1105, 1106, 1107, 1108, 1109, 1110, 1111, 1112, 1113, 1114]:
		_write(id + shift, PackedByteArray())
	_still.hide()
	_buttons[3001].disabled = item == null or subject == null
	if item == null:
		return
	var key := str(item.id)
	var traits: Array = _artwork["traits"][key]
	var kind := int(traits[0])
	_write(1106 + shift, item.name_code)
	_write(1107 + shift, _text(_artwork["kinds"], kind))
	_write(1108 + shift, _text(_artwork["specialties"], 0 if kind == 0 else (1 if kind == 10 else -1)))
	_write(1110 + shift, _text(_tactics, int(traits[1])))
	_write(1111 + shift, String(_artwork["descriptions"][key]).hex_decode())
	_still.texture = _texture(ART + "treasure_still_%d.png" % int(_artwork["pictures"][key]))
	_still.show()
	if item.attribute >= 0:
		var attribute := _text(_artwork["attributes"], item.attribute)
		_write(1109 + shift, attribute + ("+%d" % item.bonus).to_ascii_buffer())
		_write(1103 + shift, attribute)
		_write(1105 + shift, attribute)
		_write(1114 + shift, _ability_preview(ruler, item, _confiscate))
		if subject != null:
			_write(1112 + shift, _ability_preview(subject, item, not _confiscate))
	if subject != null and subject.status != 4:
		var loyalty := int(subject.force_affinity[_force.id])
		var change := -item.value * 3 / 2 if _confiscate else item.value
		_write(1113 + shift, _preview(mini(loyalty, 100), mini(clampi(loyalty + change, 0, 255), 100) - mini(loyalty, 100)))


func _ability_preview(person: GameState.Person, item: GameState.Treasure, receiving: bool) -> PackedByteArray:
	var change := item.bonus if receiving else -item.bonus
	for other: GameState.Treasure in Treasures.held_by(_state, person.id):
		if other.id != item.id and other.attribute == item.attribute and other.bonus >= item.bonus:
			change = 0
			break
	return _preview(int(person.get(Treasures.ABILITIES[item.attribute])), change)


func _confirm() -> void:
	if _buttons[3001].disabled:
		return
	_root.hide()
	prepared.emit({"kind": "treasure_assignment", "force": _force.id, "item": _item, "person": _officer, "confiscate": _confiscate})


func _position(id: int) -> Vector2:
	var value: Array = _layout["controls"][str(id)]["position"]
	return _origin + Vector2(value[0], value[1])


func _caption(role: String) -> PackedByteArray:
	return String(_layout["captions"][role]["text"]["raw_hex"]).hex_decode()


func _write(id: int, raw: PackedByteArray) -> void:
	var label: TextureRect = _values[id]
	label.hide()
	if raw.is_empty():
		return
	var size: Array = _layout["controls"][str(id)]["size"]
	var lines: Array[PackedByteArray] = [PackedByteArray()]
	for byte in raw:
		if byte == 0:
			break
		if byte == 10:
			lines.append(PackedByteArray())
		else:
			lines[-1].append(byte)
	var width := 1
	for line in lines:
		width = maxi(width, _font.measure(line, 16))
	var image := Image.create_empty(width, 16 * lines.size(), false, Image.FORMAT_RGBA8)
	for index in lines.size():
		var row := _font.render(lines[index], 16, 7)
		image.blit_rect(row, Rect2i(Vector2i.ZERO, row.get_size()), Vector2i(0, index * 16))
	label.texture = ImageTexture.create_from_image(image)
	label.position = _position(id) + Vector2((int(size[0]) - width) / 2, (int(size[1]) - image.get_height()) / 2)
	label.show()


func _picture(path: String, point: Vector2) -> TextureRect:
	var rect := TextureRect.new()
	if not path.is_empty():
		rect.texture = _texture(path)
	rect.position = point
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(rect)
	return rect


func _button(id: int, prefix: String, point: Vector2, action: Callable) -> void:
	var button := CampaignButton.new()
	button.position = point
	button.texture_normal = _texture(prefix + "0.png")
	button.texture_hover = _texture(prefix + "1.png")
	button.texture_pressed = _texture(prefix + "2.png")
	button.texture_disabled = _texture(prefix + "4.png")
	button.activated.connect(action.unbind(1))
	_root.add_child(button)
	_buttons[id] = button


static func _preview(value: int, change: int) -> PackedByteArray:
	return (str(value) if change == 0 else "%d%s%d" % [value, "+" if change > 0 else "-", absi(change)]).to_ascii_buffer()


static func _texture(path: String) -> Texture2D:
	return ImageTexture.create_from_image(OriginalImage.load_png(path))


static func _text(table: Array, index: int) -> PackedByteArray:
	if index not in range(table.size()):
		return PackedByteArray()
	var bytes := String(table[index]).hex_decode()
	return bytes.slice(0, bytes.find(0)) if bytes.has(0) else bytes
