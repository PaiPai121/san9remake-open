extends Control
## In-progress personnel orders in the lower-right execution panel.

signal location_selected(square: Vector2i)

const CampaignButton := preload("res://presentation/hud/campaign_button.gd")
const MenuArt := preload("res://presentation/menu/menu_art.gd")
const Covert := preload("res://core/commands/covert_mission.gd")
const SLOT_COUNT := 5
const ROW_SIZE := Vector2i(244, 16)
const ROW_ORIGIN := Vector2i(14, 35)
const HEADINGS := ["aa5ab14e", "a952a54f", "a5d8bcd0", "b3d1be6cb4c1b6a1"]
const HEADING_X := [28, 88, 124, 184]
const ORDER_GROUPS := [1, 1, 4, 2, 2, 2, 2, 2, 2, 2, 2, 2, 3, 3, 3, 3, 1]

var _font: OriginalFont
var _orders: Array
var _colors: Array
var _captions: Array[Texture2D] = []
var _buttons: Array[TextureButton] = []
var _rows: Array[Dictionary] = []
var _labels := {}
var _frames: Array[Texture2D] = []
var _bar: Texture2D
var _bar_fill: Texture2D
var _dash: Array[Texture2D]
var _remaining_in_period := 10


func setup(font: OriginalFont, colors: Array) -> void:
	_font = font
	_colors = colors
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var art := MenuArt.new()
	if art.bitmaps.load_bundle() != OK:
		push_error("Cannot load original personnel task artwork")
		return
	var strip := art.graphic(6037, [], false, true)
	for frame in 3:
		_frames.append(ImageTexture.create_from_image(strip.get_region(Rect2i(Vector2i(ROW_SIZE.x * frame, 0), ROW_SIZE))))
	_bar = ImageTexture.create_from_image(art.graphic(390))
	_bar_fill = ImageTexture.create_from_image(art.graphic(6038))
	_dash = _text_states("-------".to_ascii_buffer())
	for heading: String in HEADINGS:
		_captions.append(ImageTexture.create_from_image(_font.render(heading.hex_decode(), 12, 7, 2)))
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/original/art/person-page3-rules.json"))
	_orders = data["tables"]["order_names"]
	for slot in SLOT_COUNT:
		var button := CampaignButton.new()
		button.position = Vector2(ROW_ORIGIN + Vector2i(0, slot * ROW_SIZE.y))
		button.size = Vector2(ROW_SIZE)
		button.focus_mode = Control.FOCUS_NONE
		button.mouse_entered.connect(queue_redraw)
		button.mouse_exited.connect(queue_redraw)
		button.button_down.connect(queue_redraw)
		button.button_up.connect(queue_redraw)
		button.activated.connect(func(_position: Vector2) -> void:
			location_selected.emit(_rows[slot - (SLOT_COUNT - _rows.size())]["square"]))
		button.hide()
		add_child(button)
		_buttons.append(button)


func show_orders(state: GameState, day: int) -> void:
	# Only five deadlines are visible. The army ID breaks ties in the original order.
	var priorities: Array[Vector2i] = []
	for party: GameState.Army in state.armies.values():
		if (party.military_flags & 2) == 0 or party.personnel_days <= 0 or party.officers.is_empty():
			continue
		if party.order_type < 21 or party.order_type > 37:
			continue
		if party.owner != state.player_force and (state.forces[party.owner].relation_flags & 1) == 0:
			continue
		var key := Vector2i(_priority(state, party), party.id)
		var index := priorities.bsearch(key)
		if index < SLOT_COUNT:
			priorities.insert(index, key)
			if priorities.size() > SLOT_COUNT:
				priorities.pop_back()
	var rows: Array[Dictionary] = []
	# Keep only the visible labels. Orders can change rows as their deadlines approach.
	var labels := {}
	for key in priorities:
		var party: GameState.Army = state.armies[key.y]
		var officer: GameState.Person = state.persons[party.officers[0]]
		var order := "add7a6e6".hex_decode() if party.study_tactic >= 0 else String(_orders[party.order_type]["bytes_hex"]).hex_decode()
		var fields: Array[PackedByteArray] = [officer.surname_code + officer.given_name_code, order, _target_name(state, party)]
		var target_column := 104 if fields[2].size() >= 10 else 110
		var x := 14
		var glyphs: Array[Dictionary] = []
		for i in fields.size():
			var raw := fields[i]
			var end := raw.find(0)
			if end >= 0:
				raw = raw.slice(0, end)
			x = maxi(x, [14, 74, target_column][i])
			if not labels.has(raw):
				labels[raw] = _labels[raw] if _labels.has(raw) else _text_states(raw)
			glyphs.append({"x": x, "art": labels[raw]})
			x += _font.measure(raw, 12)
		var owner: GameState.Force = state.forces[party.owner]
		rows.append({"id": party.id, "mission": Vector3i(party.id, officer.id, party.order_type),
			"square": party.position / 5, "days": party.personnel_days,
			"dash_x": maxi(x, 182), "glyphs": glyphs, "color": state.forces[owner.parent_force].color})
	_remaining_in_period = 10 - day % 10 if day % 10 != 0 else 0
	# A release on the same mission follows its updated position. Never redirect
	# a held click to a different mission when the bottom-aligned list shifts.
	for slot in _buttons.size():
		var old_index := slot + _rows.size() - SLOT_COUNT
		var new_index := slot + rows.size() - SLOT_COUNT
		if old_index >= 0 and (new_index < 0 or _rows[old_index].mission != rows[new_index].mission):
			_buttons[slot].cancel_pointer_press()
		_buttons[slot].visible = new_index >= 0
	_rows = rows
	_labels = labels
	queue_redraw()


func clear_orders() -> void:
	cancel_pointer_presses()
	_rows.clear()
	_labels.clear()
	for button in _buttons:
		button.hide()
	queue_redraw()


func cancel_pointer_presses() -> void:
	for button in _buttons:
		button.cancel_pointer_press()
	queue_redraw()


func _draw() -> void:
	for index in _captions.size():
		draw_texture(_captions[index], Vector2(HEADING_X[index] - 1, 17))
	for index in _rows.size():
		var slot := SLOT_COUNT - _rows.size() + index
		var frame := mini(_buttons[slot]._art_frame_index(), 2)
		var origin := Vector2(_buttons[slot].position)
		var row := _rows[index]
		draw_texture(_frames[frame], origin)
		var color: Array = _colors[int(row["color"]) + 1]
		draw_rect(Rect2(origin + Vector2(2, 2), Vector2(12, 12)), Color8(8, 8, 8))
		draw_rect(Rect2(origin + Vector2(3, 3), Vector2(10, 10)), Color8(color[0], color[1], color[2]))
		if row["days"] > _remaining_in_period:
			draw_texture(_bar, origin + Vector2(166, 3))
			var width := _bar_fill.get_width() * mini(int(row["days"]), 10) / 10
			var crop := Rect2(0, 0, width, _bar_fill.get_height())
			draw_texture_rect_region(_bar_fill, Rect2(origin + Vector2(169, 6), crop.size), crop)
		else:
			draw_texture(_dash[int(frame != 0)], origin + Vector2(int(row["dash_x"]) - 1, -1))
		for glyph: Dictionary in row["glyphs"]:
			draw_texture(glyph["art"][int(frame != 0)], origin + Vector2(int(glyph["x"]) - 1, -1))


func _text_states(raw: PackedByteArray) -> Array[Texture2D]:
	return [ImageTexture.create_from_image(_font.render(raw, 12, 7, 0)),
		ImageTexture.create_from_image(_font.render(raw, 12, 6, 5))]


static func _priority(state: GameState, party: GameState.Army) -> int:
	var day_key := party.personnel_days * 10000
	var group: int = ORDER_GROUPS[party.order_type - 21]
	var officer: GameState.Person = state.persons[party.officers[0]]
	var ability := 115
	if group > 2:
		ability = officer.effective_politics
	elif group == 2:
		match party.order_type:
			24: ability = officer.effective_politics
			28: ability = officer.effective_leadership
			30, 31: ability = officer.effective_strength
			_: ability = officer.effective_intelligence
	return day_key + group * 1000 + 115 - ability


static func _target_name(state: GameState, party: GameState.Army) -> PackedByteArray:
	match party.order_type:
		21, 22: return _building_name(state, party.target_building)
		23: return CampaignLoader.exploration_site(state, party.exploration_site).name_code
		24: return _person_name(state, party.enlistment_target)
		25, 26, 27, 28:
			var unit: GameState.Army = state.armies.get(party.covert_target)
			return _person_name(state, unit.officers[0]) + "b6a4".hex_decode() if unit != null and not unit.officers.is_empty() else PackedByteArray()
		29: return _person_name(state, party.covert_target)
		30, 31: return _building_name(state, party.covert_target)
		32: return _realm_name(state, party.covert_target)
		33: return _realm_name(state, party.gift_target)
		34: return _realm_name(state, party.relief_recipient)
		35: return _realm_name(state, party.prisoner_holder)
		36: return _realm_name(state, party.surrender_recipient)
		37: return _building_name(state, party.personnel_site)
		_: return PackedByteArray()


static func _building_name(state: GameState, id: int) -> PackedByteArray:
	var building := state.building(id)
	return building.name_code if building != null else PackedByteArray()


static func _person_name(state: GameState, id: int) -> PackedByteArray:
	var person: GameState.Person = state.persons.get(id)
	return person.surname_code + person.given_name_code if person != null else PackedByteArray()


static func _realm_name(state: GameState, id: int) -> PackedByteArray:
	var force: GameState.Force = state.forces.get(id)
	if force != null:
		return state.force_name_bytes(force.parent_force)
	var ruler := Covert.realm_ruler(state, id) if id in range(50) else null
	return ruler.surname_code + ruler.given_name_code if ruler != null else PackedByteArray()
