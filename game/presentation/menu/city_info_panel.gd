extends Node2D
## Live city and facility details. The resource stores absolute control boxes on the command canvas.

const Information := preload("res://presentation/map/map_information_text.gd")
const LabelText := preload("res://presentation/map/map_label_text.gd")
const Development := preload("res://core/rules/development.gd")
const BuildingNames := preload("res://core/data/building_names.gd")
const Military := preload("res://scripts/original/military_data.gd")

# Shared rows in the shorter port and fort frame, relative to its top.
const FACILITY_ROWS := {"durability": 66, "morale": 94, "soldiers": 132, "wounded": 160,
	"personnel": 198, "prisoners": 226, "free_people": 254}

var _rules: Dictionary
var _information: Information
var _font: OriginalFont
var _material: ShaderMaterial
var _labels := {}


func _init(font: OriginalFont, information: Information) -> void:
	_information = information
	_font = font
	_material = LabelText.make_material(font, 7)
	_rules = JSON.parse_string(FileAccess.get_file_as_string("res://assets/original/art/city-info-rules.json"))
	for row: Dictionary in _rules["rows"]:
		var label: PackedByteArray
		if row["value_kind"] == "exchange":
			label = _literal("exchange_label")
		else:
			var column := information.columns.column_metadata("city", int(row["column"]))
			label = information.caption(column)
		_set_text(row["label_control"], label)


func _literal(key: String) -> PackedByteArray:
	return String(_rules["literals"][key]["raw_hex"]).hex_decode().slice(0, -1)


func status_text(site: RefCounted) -> PackedByteArray:
	var status: int = site.military_status
	if status == 1 and Military.combat_flag_predicate(site.military_flags):
		status = 2
	return _information.statuses[status]


func refresh(state: GameState, location: int) -> void:
	var site := state.building(location)
	_set_text("title", BuildingNames.short_name(site))
	_set_text("type", status_text(site))
	var available := 0
	for id in site.officers:
		if not state.persons[id].acted:
			available += 1
	var personnel := 0
	var prisoners := 0
	var free := 0
	for person: GameState.Person in state.persons.values():
		var army: GameState.Army = state.armies.get(person.location)
		if (army.source_city if army != null else person.location) == location:
			personnel += int(person.status in range(4))
			prisoners += int(person.status == 4)
		if person.location == location and person.status == 5:
			free += 1
	var values := {
		"durability": "%4d/%4d" % [site.durability, site.max_durability],
		"morale": "%3d/100" % site.morale if site.soldiers > 0 else "",
		"soldiers": site.soldiers, "wounded": site.secondary_soldiers,
		"personnel": "%3d/%3d" % [available, personnel],
		"prisoners": prisoners, "free_people": free,
	}
	var is_city := site is GameState.City
	if is_city:
		_add_city_values(state, site, values)
	for row: Dictionary in _rules["rows"]:
		var kind: String = row["value_kind"]
		var label: LabelText = _labels[row["label_control"]]
		if not values.has(kind):
			label.hide()
			if _labels.has(row["value_control"]):
				_labels[row["value_control"]].hide()
			continue
		label.show()
		var value: Variant = values[kind]
		_set_text(row["value_control"], value if value is PackedByteArray else str(value).to_ascii_buffer(), int(row["value_alignment"]))
		var top: int = _rules["controls"][row["label_control"]]["position"][1]
		if not is_city:
			top = FACILITY_ROWS[kind] - int(position.y)
		label.position.y = top - 1
		_labels[row["value_control"]].position.y = top - 1


func _add_city_values(state: GameState, city: GameState.City, values: Dictionary) -> void:
	var merchant := 2 if city.trade_done else 1 if city.merchant_available else 0
	values.merge({
		"order": "%4d/%4d" % [city.order, city.max_order],
		"funds_development": "%4d/%4d" % [city.commerce, city.commerce_max],
		"food_development": "%4d/%4d" % [city.agriculture, city.agriculture_max],
		"population": city.population + city.military_population,
		"military_population": city.military_population,
		"growth": PopulationForecast.city_growth(state, city.id),
		"funds_income": Development.projected_yield(state, city, Development.COMMERCE),
		"food_income": Development.projected_yield(state, city, Development.AGRICULTURE),
		"merchant": String(_rules["merchant_names"][merchant]["raw_hex"]).hex_decode(),
		"exchange": _literal("food_name") + ("%2d/" % state.grain_price).to_ascii_buffer() + _literal("funds_name") + "1".to_ascii_buffer(),
	})


func _set_text(key: String, raw: PackedByteArray, alignment := 2) -> void:
	if not _labels.has(key):
		var label := LabelText.new()
		label.material = _material
		label.centered = false
		add_child(label)
		_labels[key] = label
	var text: LabelText = _labels[key]
	if raw.has(0):
		raw = raw.slice(0, raw.find(0))
	text.visible = not raw.is_empty()
	if not text.visible:
		return
	var control: Dictionary = _rules["controls"][key]
	var size: int = OriginalFont.SIZES[int(control["font_enum"])]
	var spare := int(control["box_size"][0]) - _font.measure(raw, size)
	var x := maxi(0, spare - 4) if alignment == 1 else spare / 2
	var pos: Array = control["position"]
	text.position = Vector2i(int(pos[0]) + x - 1, int(pos[1]) - 1)
	text.set_text(_font, raw, size, (int(control["helper_flags"]) & 0x4000) != 0)
