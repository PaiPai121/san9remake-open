class_name PatrolDialog
extends CanvasLayer
## Source-art patrol window. The person selector and result presenter own their
## own modal flows and communicate with this window through signals.

signal prepared(plan: Dictionary)
signal cancelled

const CampaignButton := preload("res://presentation/hud/campaign_button.gd")
const Selection = preload("res://core/commands/patrol_selection.gd")
const Forecast = preload("res://core/rules/population_forecast.gd")
const PersonView = preload("res://presentation/menu/patrol_person_view.gd")
const Selector = preload("res://presentation/menu/person_selector.gd")
const DevelopmentSelection = preload("res://core/commands/development_selection.gd")
const RepairSelection = preload("res://core/commands/repair_selection.gd")
const TrainingSelection = preload("res://core/commands/training_selection.gd")
const RecruitmentSelection = preload("res://core/commands/recruitment_selection.gd")
const TradeSelection = preload("res://core/commands/grain_trade_selection.gd")
const Development = preload("res://core/rules/development.gd")
const Recruitment = preload("res://core/rules/recruitment.gd")
const Market = preload("res://core/rules/grain_market.gd")
const NumberDialog = preload("res://presentation/menu/number_dialog.gd")
const DIR := "res://imported/patrol/"
const DEVELOPMENT_DIR := "res://imported/development/"
const ORIGIN := Vector2(280, 228)

var selection: RefCounted
var _font: OriginalFont
var _root := MapView.WindowPlayback.modal_surface()
var _origin := ORIGIN
var _frame: TextureRect
var _separator: TextureRect
var _table: TextureRect
var _header := TextureRect.new()
var _values: Array[TextureRect] = []
var _labels: Array[TextureRect] = []
var _value_backgrounds: Array[TextureRect] = []
var _title: TextureRect
var _kind := "patrol"
var _rows: Array[TextureRect] = []
var _person := PersonView.new()
var _choose := CampaignButton.new()
var _execute := CampaignButton.new()
var _cancel_button := CampaignButton.new()
var _amount_button := CampaignButton.new()
var _number := NumberDialog.new()
var _amount_text: Dictionary
var _selector := Selector.new()
var _help := TextureRect.new()


func setup(font: OriginalFont) -> void:
	_font = font
	layer = 30
	add_child(_root)
	_frame = _add_image("frame.png", Vector2(216, 148))
	_title = _add_image("decoration_3000.png", ORIGIN + Vector2(16, -60))
	_separator = _add_image("decoration_2600.png", ORIGIN + Vector2(0, 40))
	_table = _add_image("table.png", ORIGIN + Vector2(104, 48))
	for row in [[1101, 200], [1102, 240], [1103, 280]]:
		_labels.append(_add_image("label_%d.png" % row[0], ORIGIN + Vector2(0, row[1])))
	_labels.append(_add_image("label_1101.png", ORIGIN + Vector2(0, 320)))
	for row in [[1104, 200], [1105, 240], [1106, 280], [1104, 320]]:
		_value_backgrounds.append(_add_image("value_%d.png" % row[0], ORIGIN + Vector2(104, row[1])))
		var text := TextureRect.new()
		text.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_root.add_child(text)
		_values.append(text)
	_header.position = ORIGIN
	_header.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_header)
	_person.position = ORIGIN + Vector2(256, 56)
	_root.add_child(_person)
	_person.setup(font)
	add_child(_selector)
	_selector.setup(font)
	_selector.closed.connect(selector_closed)
	for index in 10:
		var row := TextureRect.new()
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_root.add_child(row)
		_rows.append(row)
	_setup_button(_choose, 1000, ORIGIN + Vector2(0, 48))
	_setup_button(_execute, 3001, ORIGIN + Vector2(254, 332))
	_setup_button(_cancel_button, 3002, ORIGIN + Vector2(342, 332))
	_root.add_child(_amount_button)
	_amount_button.hide()
	_amount_button.activated.connect(_edit_quantity.unbind(1))
	add_child(_number)
	_number.setup(font)
	_number.closed.connect(func(accepted: bool, value: int) -> void:
		if accepted:
			if _kind == "recruitment":
				selection.recruits = value
			else:
				selection.grain = value
			_refresh())
	_choose.activated.connect(func(_point: Vector2) -> void:
		if selection.open_selector():
			if not _selector.open(selection):
				selection.close_selector(false)
				push_error("Person selector cannot render the current campaign state"))
	_execute.activated.connect(func(_point: Vector2) -> void:
		var plan: Dictionary = selection.prepare()
		if plan["error"] == OK:
			_root.hide()
			prepared.emit(plan)
		elif plan["error"] == ERR_UNAVAILABLE and selection.state.building(selection.city_id).military_status != 1:
			_cancel())
	_cancel_button.activated.connect(_cancel.unbind(1))
	_help.position = Vector2(0, 736)
	_help.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_help)
	_root.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT:
			_cancel()
			_root.accept_event())
	_root.hide()


func open(state: GameState, force_id: int, city_id: int) -> bool:
	_kind = "patrol"
	selection = Selection.new(state, force_id, city_id)
	return _open_selection(city_id)


func open_development(state: GameState, force_id: int, city_id: int, kind: String) -> bool:
	if kind not in [Development.COMMERCE, Development.AGRICULTURE]:
		return false
	_kind = kind
	selection = DevelopmentSelection.new(state, force_id, city_id, kind)
	return _open_selection(city_id)


func open_training(state: GameState, force_id: int, city_id: int) -> bool:
	_kind = "training"
	selection = TrainingSelection.new(state, force_id, city_id)
	return _open_selection(city_id)


func open_repair(state: GameState, force_id: int, city_id: int) -> bool:
	_kind = "repair"
	selection = RepairSelection.new(state, force_id, city_id)
	return _open_selection(city_id)


func open_recruitment(state: GameState, force_id: int, city_id: int) -> bool:
	_kind = "recruitment"
	selection = RecruitmentSelection.new(state, force_id, city_id)
	return _open_selection(city_id)


func open_grain_trade(state: GameState, force_id: int, city_id: int, buying: bool) -> bool:
	if not Market.available(state, force_id, city_id, buying):
		return false
	selection = TradeSelection.new(state, force_id, city_id, buying)
	_kind = selection.selector_variant
	return _open_selection(city_id)


func _open_selection(city_id: int) -> bool:
	if selection.candidates.is_empty():
		return false
	var training := _kind == "training"
	var repair := _kind == "repair"
	var recruitment := _kind == "recruitment"
	var trade := _kind in ["buy_grain", "sell_grain"]
	var has_quantity := recruitment or trade
	var compact := training or has_quantity or repair
	var vertical_shift: int = -20 if has_quantity else {"training": 40, "repair": 20}.get(_kind, 0)
	_origin = ORIGIN + Vector2(0, vertical_shift)
	var footer := 332 - 2 * vertical_shift
	var frame_kind := "recruitment" if trade else _kind
	_frame.texture = _development_texture("%s_frame.png" % frame_kind) if compact else _texture("frame.png")
	_frame.position = _origin - Vector2(64, 80)
	_header.position = _origin + (Vector2(0, 8) if training or trade else Vector2.ZERO)
	_header.texture = _texture("city_%d.png" % city_id)
	_title.position = _origin + Vector2(16, -60)
	_title.texture = _texture("decoration_3000.png") if _kind == "patrol" else _development_texture("%s_title.png" % _kind)
	_separator.position = _origin + Vector2(0, 40)
	_table.position = _origin + Vector2(104, 48)
	var table_kind := "buy_grain" if trade else _kind
	_table.texture = _development_texture("%s_table.png" % table_kind) if compact else _texture("table.png")
	_person.position = _origin + Vector2(256, 56)
	_choose.position = _origin + Vector2(0, 48)
	_execute.position = _origin + Vector2(254, footer)
	_cancel_button.position = _origin + Vector2(342, footer)
	for index in 4:
		var visible := index < (4 if has_quantity else _displayed_value_count())
		_labels[index].visible = visible and (not has_quantity or index > 0)
		_value_backgrounds[index].visible = visible
		_values[index].visible = visible
		_labels[index].position = _origin + Vector2(0, 200 + 40 * index)
		_value_backgrounds[index].position = _origin + Vector2(104, 200 + 40 * index)
	_labels[0].texture = _development_texture("training_label_1101.png") if training else _texture("label_1101.png")
	_value_backgrounds[0].texture = _development_texture("training_value.png") if training else _texture("value_1104.png")
	_amount_button.visible = has_quantity
	if has_quantity:
		_amount_text = JSON.parse_string(FileAccess.get_file_as_string("res://assets/original/art/development-dialog-rules.json"))
		_amount_button.position = _origin + Vector2(0, 200)
		_amount_button.texture_normal = _development_texture("%s_button_0.png" % _kind)
		_amount_button.texture_hover = _development_texture("%s_button_1.png" % _kind)
		_amount_button.texture_pressed = _development_texture("%s_button_2.png" % _kind)
		_amount_button.texture_disabled = _development_texture("%s_button_4.png" % _kind)
		_labels[1].texture = _development_texture("%s_label_1101.png" % table_kind)
		_labels[2].texture = _development_texture("%s_label_1102.png" % table_kind)
		_labels[3].texture = _development_texture("buy_grain_label_1103.png") if trade else _texture("label_1101.png")
		_value_backgrounds[0].texture = _texture("value_1106.png")
		for index in [1, 2, 3]:
			_value_backgrounds[index].texture = _texture("value_1104.png")
	elif not training:
		_value_backgrounds[1].texture = _texture("value_1105.png")
		for index in range(1, _displayed_value_count()):
			_labels[index].texture = _texture("label_%d.png" % (1101 + index)) if _kind == "patrol" else _development_texture("%s_label_%d.png" % [_kind, 1101 + index])
		_value_backgrounds[2].texture = _texture("value_1106.png") if _kind == "patrol" else _development_texture("yield_value.png")
	_refresh()
	_root.show()
	return true


func _displayed_value_count() -> int:
	return int({"training": 1, "repair": 2}.get(_kind, 3))


func selector_closed(accepted: bool) -> void:
	selection.close_selector(accepted)
	_refresh()


func _refresh() -> void:
	var state: GameState = selection.state
	var city := state.building(selection.city_id)
	var funds: int = state.forces[selection.force_id].funds
	var cost := "   /%d" % funds if selection.selected.is_empty() else "%d/%d" % [selection.selected.size() * 50, funds]
	var values := [cost, "", ""]
	var widths := [136, 96, 64 if _kind == "patrol" else 56]
	var quantity := _kind in ["recruitment", "buy_grain", "sell_grain"]
	if quantity:
		_refresh_quantity(state, city)
	elif _kind == "training":
		values[0] = "%d/%d" % [city.morale, 100]
		widths[0] = 80
	elif _kind == "repair":
		values[1] = "%d/%d" % [city.durability, city.max_durability]
	elif _kind == "patrol":
		values[1] = "%d/%d" % [city.order, city.max_order]
		values[2] = str(Forecast.city_growth(state, city.id))
	else:
		values[1] = "%d/%d" % [city.commerce, city.commerce_max] if _kind == Development.COMMERCE else "%d/%d" % [city.agriculture, city.agriculture_max]
		values[2] = str(Development.projected_yield(state, city, _kind))
	if not quantity:
		for i in _displayed_value_count():
			_set_text(_values[i], values[i].to_ascii_buffer(), _origin + Vector2(104, 200 + 40 * i), Vector2(widths[i], 32))
	for row in 5:
		_rows[row * 2].texture = null
		_rows[row * 2 + 1].texture = null
		if row >= selection.selected.size():
			continue
		var person: GameState.Person = state.persons[selection.selected[row]]
		var base := _origin + Vector2(104, 48 + 40 + row * 20)
		_set_text(_rows[row * 2], person.surname_code + person.given_name_code, base, Vector2(80, 16))
		var ability: int = person.effective_intelligence if _kind == "patrol" else person.effective_politics
		if _kind == "training":
			ability = person.effective_strength
		elif _kind in ["recruitment", "repair"]:
			ability = person.effective_leadership
		_set_text(_rows[row * 2 + 1], ("%3d" % ability).to_ascii_buffer(), base + Vector2(80, 0), Vector2(64, 16))
	_person.set_person(state, null if selection.selected.is_empty() else state.persons[selection.selected[0]])
	_choose.disabled = selection.candidates.size() <= 1
	_execute.disabled = not selection.can_execute()
	_help.texture = _texture("help_%d.png" % 0x1773) if _kind == "patrol" else _development_texture("%s_help.png" % _kind)


func _refresh_quantity(state: GameState, city: GameState.City) -> void:
	var recruiting := _kind == "recruitment"
	var count: int = selection.recruits if recruiting else selection.grain
	var display_count := count > 0
	if not recruiting:
		display_count = not selection.selected.is_empty()
	_values[0].texture = null
	if display_count:
		_set_text(_values[0], str(count).to_ascii_buffer(), _origin + Vector2(104, 200), Vector2(64, 32))
	var separator := _raw_label(_amount_text["value_separator"])
	var force: GameState.Force = state.forces[selection.force_id]
	var before := [city.soldiers, city.military_population, force.funds] if recruiting else [force.food, force.funds]
	var grain := count if _kind == "buy_grain" else -count
	var after := [city.soldiers + count, city.military_population - count, force.funds - Recruitment.cost(count)] if recruiting else [
		force.food + grain, force.funds + Market.funds_change(grain, state.grain_price)]
	for index in before.size():
		var preview := str(before[index]).to_ascii_buffer() + separator
		if count > 0:
			preview.append_array(str(after[index]).to_ascii_buffer())
		_set_text(_values[index + 1], preview, _origin + Vector2(104, 240 + index * 40), Vector2(136, 32))
	if not recruiting:
		var quote := _raw_label(_amount_text["grain_quote"])
		var at := quote.find(37)
		quote = quote.slice(0, at) + ("%2d" % state.grain_price).to_ascii_buffer() + quote.slice(at + 3)
		_set_text(_values[3], quote, _origin + Vector2(104, 320), Vector2(136, 32))
	_amount_button.disabled = selection.selected.is_empty()


func _edit_quantity() -> void:
	if _kind in ["buy_grain", "sell_grain"]:
		_edit_grain()
		return
	var state: GameState = selection.state
	var city: GameState.City = state.cities[selection.city_id]
	var funds: int = state.forces[selection.force_id].funds
	var labels := [_amount_text["windows"]["recruitment"]["measure_label"], _amount_text["conscription_label"], _amount_text["funds_label"]]
	var preview: Array[Dictionary] = [
		{"before": city.soldiers, "convert": func(count: int) -> int: return city.soldiers + count},
		{"before": city.military_population, "convert": func(count: int) -> int: return city.military_population - count},
		{"before": funds, "convert": func(count: int) -> int: return funds - Recruitment.cost(count)},
	]
	for index in labels.size():
		preview[index]["label"] = _raw_label(labels[index])
	_number.open(1, selection.maximum(), maxi(1, selection.recruits), _raw_label(_amount_text["recruitment_number_button"]), preview)


func _edit_grain() -> void:
	var state: GameState = selection.state
	var force: GameState.Force = state.forces[selection.force_id]
	var source: Dictionary = _amount_text["windows"][_kind]
	var direction := 1 if _kind == "buy_grain" else -1
	var preview: Array[Dictionary] = [
		{"label": _raw_label(source["measure_label"]), "before": force.food,
			"convert": func(count: int) -> int: return force.food + count * direction},
		{"label": _raw_label(_amount_text["funds_label"]), "before": force.funds,
			"convert": func(count: int) -> int: return force.funds + Market.funds_change(count * direction, state.grain_price)},
	]
	_number.open(1, selection.maximum(), 0, _raw_label(source["title"]), preview)


static func _raw_label(source: Dictionary) -> PackedByteArray:
	var raw := String(source["text"]["raw_hex"]).hex_decode()
	return raw.slice(0, raw.size() - 1)


func _set_text(target: TextureRect, raw: PackedByteArray, pos: Vector2, bounds: Vector2) -> void:
	_font.set_label(target, raw)
	target.position = pos + Vector2((bounds.x - _font.measure(raw, 16)) / 2, (bounds.y - 16) / 2).floor()


func _setup_button(button: TextureButton, command: int, pos: Vector2) -> void:
	button.position = pos
	button.texture_normal = _texture("button_%d_0.png" % command)
	button.texture_hover = _texture("button_%d_1.png" % command)
	button.texture_pressed = _texture("button_%d_2.png" % command)
	button.texture_disabled = _texture("button_%d_4.png" % command)
	_root.add_child(button)


func _add_image(file: String, pos: Vector2) -> TextureRect:
	var image := TextureRect.new()
	image.texture = _texture(file)
	image.position = pos
	image.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(image)
	return image


func _cancel() -> void:
	_root.hide()
	cancelled.emit()


static func _texture(file: String) -> Texture2D:
	return ImageTexture.create_from_image(OriginalImage.load_png(DIR + file))


static func _development_texture(file: String) -> Texture2D:
	return ImageTexture.create_from_image(OriginalImage.load_png(DEVELOPMENT_DIR + file))
