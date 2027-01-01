extends CanvasLayer
## Original composition, destination and retreat policy for a transport.

signal prepared(plan: Dictionary)
signal help_requested(topic: int)

const CampaignButton := preload("res://presentation/hud/campaign_button.gd")
const Selection = preload("res://core/commands/troop_transport_selection.gd")
const PersonList = preload("res://presentation/menu/person_selector.gd")
const Target = preload("res://presentation/menu/sortie_target_dialog.gd")
const Number = preload("res://presentation/menu/number_dialog.gd")
const Portrait = preload("res://presentation/menu/patrol_person_view.gd")
const Policy = preload("res://presentation/menu/transport_policy_dialog.gd")
const ART := "res://imported/development/transport_"

var _font: OriginalFont
var _terrain: RefCounted
var _composition := MapView.WindowPlayback.modal_surface()
var _policy := Policy.new()
var _people := PersonList.new()
var _targets := Target.new()
var _number := Number.new()
var _portrait := Portrait.new()
var _selection: RefCounted
var _captions: Dictionary
var _titles: Array
var _values: Dictionary = {}
var _choose_officer: TextureButton
var _choose_troops: TextureButton
var _continue: TextureButton
var _shown := false


func setup(font: OriginalFont, terrain: CampaignTerrain) -> void:
	_font = font
	_terrain = terrain
	layer = 30
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/original/art/development-dialog-rules.json"))["transport"]
	_captions = data["captions"]
	_titles = JSON.parse_string(FileAccess.get_file_as_string(ART + "titles.json"))
	var origin := _window(_composition, "composition", data["windows"]["composition"])
	_picture(_composition, Vector2(0, 736), _texture(ART + "help.png"))
	_label(_composition, "title", origin + Vector2(16, -64))
	_label(_composition, "source", origin + Vector2(0, 6))
	_label(_composition, "morale", origin + Vector2(312, 52))
	_label(_composition, "rank", origin + Vector2(312, 84))
	_label(_composition, "troop_limit", origin + Vector2(168, 182))
	_label(_composition, "current_troops", origin + Vector2(110, 182))
	_label(_composition, "morale_value", origin + Vector2(376, 52))
	_label(_composition, "rank_value", origin + Vector2(373, 84))
	_portrait.position = origin + Vector2(104, 48)
	_composition.add_child(_portrait)
	_portrait.setup(font)
	_choose_officer = _button(_composition, origin + Vector2(0, 48), ART + "officer_button_", _open_people)
	_choose_troops = _button(_composition, origin + Vector2(0, 176), ART + "troops_button_", _open_number)
	_continue = _button(_composition, origin + Vector2(238, 276), "res://imported/patrol/button_3001_", _open_target)
	_button(_composition, origin + Vector2(326, 276), "res://imported/patrol/button_3002_", _cancel)
	add_child(_policy)
	_policy.setup(font, data, "policy")
	_policy.confirmed.connect(_dispatch)
	_policy.cancelled.connect(func() -> void: _targets.open(_selection, "transfer", true))
	_policy.help_requested.connect(help_requested.emit)
	add_child(_people)
	_people.setup(font)
	_people.closed.connect(func(accepted: bool) -> void:
		_selection.close_selector(accepted)
		if accepted:
			_selection.soldiers = _selection.maximum()
		_refresh())
	add_child(_number)
	_number.setup(font)
	_number.closed.connect(func(accepted: bool, amount: int) -> void:
		if accepted:
			_selection.soldiers = amount
		_refresh())
	add_child(_targets)
	_targets.setup(font, terrain, true)
	_targets.selected.connect(_show_policy)
	_targets.cancelled.connect(_composition.show)
	_text("title", _caption("title"), 24)
	for name in ["morale", "rank"]:
		_text(name, _caption(name))


func open(state: GameState, force: int, source: int) -> bool:
	_selection = Selection.new(state, force, source, _terrain)
	if _selection.candidates.is_empty() or _selection.destinations.is_empty():
		return false
	_selection.soldiers = _selection.maximum()
	_text("source", _caption_format("source", "2573", _selection.order_site_name(source)))
	_shown = true
	_refresh()
	_composition.show()
	return true


func is_active() -> bool:
	return _shown


func choose_target(location: int) -> bool:
	return _targets.choose_target(location)


func cancel_map_picker() -> bool:
	if not _targets._root.visible or _targets._list._root.visible:
		return false
	_targets.cancel()
	return true


func _refresh() -> void:
	var officer: GameState.Person = null if _selection.selected.is_empty() else _selection.state.persons[_selection.selected[0]]
	var site: RefCounted = _selection.state.building(_selection.city_id)
	_portrait.set_person(_selection.state, officer)
	_text("current_troops", str(_selection.soldiers).to_ascii_buffer())
	_text("troop_limit", ("/ %d" % _selection.maximum()).to_ascii_buffer())
	_text("morale_value", str(site.morale).to_ascii_buffer())
	var rank: int = _selection.state.forces[_selection.force_id].rank
	_text("rank_value", String(_titles[rank]).trim_suffix("00").hex_decode() if rank in range(_titles.size()) else PackedByteArray())
	_choose_officer.disabled = _selection.candidates.size() == 1
	_choose_troops.disabled = _selection.maximum() <= 1
	_continue.disabled = _selection.soldiers <= 0


func _open_people() -> void:
	if _selection.open_selector() and not _people.open(_selection):
		_selection.close_selector(false)


func _open_number() -> void:
	_number.open(1, _selection.maximum(), _selection.soldiers, _caption("troops"))


func _open_target() -> void:
	_composition.hide()
	_targets.open(_selection, "transfer")


func _show_policy(location: int) -> void:
	_selection.destination = location
	var days: int = _selection.days_to(location)
	var heading := _caption_format("order_source", "2573", _selection.order_site_name(_selection.city_id))
	_policy.open(heading, _selection.order_site_name(location), days, false)


func _dispatch(allow_retreat: bool) -> void:
	var plan: Dictionary = _selection.prepare_transport(allow_retreat)
	if plan["error"] != OK:
		push_error("Transport could not be prepared: %s" % error_string(plan["error"]))
		return
	_cancel()
	prepared.emit(plan)


func _cancel() -> void:
	_shown = false
	_composition.hide()
	_policy.hide()


func _window(parent: Control, name: String, spec: Dictionary) -> Vector2:
	var origin := Vector2(spec["content_rect"][0], spec["content_rect"][1])
	add_child(parent)
	parent.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT and event.pressed:
			_cancel()
			parent.accept_event())
	_picture(parent, origin - Vector2(64, 80), _texture(ART + name + ".png"))
	for control: Dictionary in spec["controls"].values():
		var pos := Vector2(control["position"][0], control["position"][1])
		if int(control["type"]) in [68, 69] and pos.y < float(spec["content_rect"][3] - spec["content_rect"][1]):
			var dimensions: Array = control["size"]
			var file := ART + "field_%d_%dx%d.png" % [int(control["type"]), int(dimensions[0]), int(dimensions[1])]
			_picture(parent, origin + pos, _texture(file))
	parent.hide()
	return origin


func _caption(name: String) -> PackedByteArray:
	var raw := String(_captions[name]["text"]["raw_hex"]).hex_decode()
	return raw.slice(0, raw.size() - 1)


func _caption_format(name: String, operand: String, value: PackedByteArray) -> PackedByteArray:
	return _caption(name).hex_encode().replace(operand, value.hex_encode()).hex_decode()


func _label(parent: Control, name: String, at: Vector2) -> void:
	_values[name] = _picture(parent, at, null)


func _text(name: String, raw: PackedByteArray, size := 16) -> void:
	_font.set_label(_values[name], raw, size)


func _picture(parent: Control, at: Vector2, texture: Texture2D) -> TextureRect:
	var image := TextureRect.new()
	image.position = at
	image.texture = texture
	image.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(image)
	return image


func _button(parent: Control, at: Vector2, path: String, pressed: Callable) -> CampaignButton:
	var button := CampaignButton.new()
	button.position = at
	button.texture_normal = _texture(path + "0.png")
	button.texture_hover = _texture(path + "1.png")
	button.texture_pressed = _texture(path + "2.png")
	if FileAccess.file_exists(path + "4.png"):
		button.texture_disabled = _texture(path + "4.png")
	button.activated.connect(pressed.unbind(1))
	parent.add_child(button)
	return button


static func _texture(path: String) -> Texture2D:
	return ImageTexture.create_from_image(OriginalImage.load_png(path))
