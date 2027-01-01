extends CanvasLayer
## Map-overlay controls for the original sortie target picker. The parent owns
## map input and the separate object list.

signal selected(target_id: int)
signal cancelled
signal list_requested
signal candidates_changed(ids: Array[int])
signal route_plotted(cells: PackedInt32Array, waypoint: int)
signal route_cleared

const CampaignButton := preload("res://presentation/hud/campaign_button.gd")
const DIR := "res://imported/sortie/"
const TargetList := preload("res://presentation/menu/sortie_target_list.gd")

var selection: RefCounted
var _root := Control.new()
var _buttons: Dictionary = {}
var _list := TargetList.new()
var _mode := "sortie"
var _prefers_list := false
var _route_help: TextureRect
var _route_help_textures: Dictionary[int, Texture2D] = {}
var _route_title: TextureRect
var _object_title: Texture2D
var _facility_title: Texture2D
var _facilities_only := false
var _terrain: CampaignTerrain
var _marked_target := -1


func setup(font: OriginalFont, terrain: CampaignTerrain = null, facilities_only := false) -> void:
	var rules := button_rules()
	_terrain = terrain
	_facilities_only = facilities_only
	layer = 20
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)
	add_child(_list)
	_list.setup(font)
	_list.closed.connect(func(accepted: bool, target: int, back_to_map: bool) -> void:
		if _mode in ["transfer", "exploration"] and back_to_map:
			_prefers_list = false
		if accepted:
			_accept_target(target)
		elif not back_to_map:
			cancel())
	var background := TextureRect.new()
	background.texture = _texture("target_background.png")
	background.position = Vector2(808, 657)
	background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(background)
	for spec: Dictionary in rules["buttons"]:
		var id := int(spec["id"])
		var button := create_button(font, rules, spec)
		button.position = Vector2(int(spec["position"][0]), int(spec["position"][1]))
		_root.add_child(button)
		_buttons[id] = button
		if id == 1000:
			button.activated.connect(func(_at: Vector2) -> void:
				list_requested.emit()
				if _mode in ["transfer", "exploration"]:
					_prefers_list = true
				_list.open(selection, _mode))
		else:
			button.activated.connect(cancel.unbind(1))
	var align_controls := func() -> void:
		background.position.x = _root.size.x - 216
		for spec: Dictionary in rules["buttons"]:
			_buttons[int(spec["id"])].position.x = int(spec["position"][0]) + _root.size.x - 1024
	_root.resized.connect(align_controls)
	align_controls.call()
	if _terrain != null:
		var title_plate := TextureRect.new()
		title_plate.texture = ImageTexture.create_from_image(OriginalImage.load_png("res://imported/development/construction_map_title.png"))
		title_plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_root.add_child(title_plate)
		_object_title = ImageTexture.create_from_image(font.render("bfefbedcb9efb648".hex_decode(), 24, 14))
		_facility_title = ImageTexture.create_from_image(font.render("bfefbedcb35dac49".hex_decode(), 24, 14))
		_route_title = TextureRect.new()
		_route_title.position = Vector2(61, 12)
		_route_title.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_root.add_child(_route_title)
		_route_help = TextureRect.new()
		_route_help.position = Vector2(0, 736)
		_route_help.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_root.add_child(_route_help)
	_root.hide()


func _set_route_help(id: int) -> void:
	if not _route_help_textures.has(id):
		var path := "res://imported/development/%s_help_%x.png" % ["sortie" if id == 0x178a else "construction", id]
		_route_help_textures[id] = ImageTexture.create_from_image(OriginalImage.load_png(path))
	_route_help.texture = _route_help_textures[id]


func open(source: RefCounted, mode := "sortie", resume_route := false, initial_target := -1, initial_waypoint := -1) -> void:
	selection = source
	_mode = mode
	if _terrain != null:
		_route_title.texture = _facility_title if _facilities_only or _mode == "facilities" else _object_title
		var help := 0x178a
		if not resume_route:
			_reset_route()
			if initial_target >= 0:
				_plot_route(initial_target, initial_waypoint)
			elif _mode == "facilities":
				var route: Dictionary = selection.construction_route(_terrain)
				if route["error"] == OK:
					route_plotted.emit(route["cells"], route["waypoint"])
					if route["waypoint"] == -1:
						help = 0x17e0
		elif _marked_target >= 0:
			_plot_route(_marked_target, selection.route_waypoint)
		if _marked_target >= 0 and selection.route_waypoint == -1:
			help = 0x17e0
		_set_route_help(help)
	_root.show()
	candidates_changed.emit(_candidate_ids())
	if _mode in ["transfer", "exploration"] and _prefers_list:
		_list.open(selection, _mode)


func choose_city(city_id: int) -> bool:
	return choose_target(city_id)


func map_targets() -> Variant:
	if not _root.visible or _list._root.visible:
		return null
	return _candidate_ids()


func _candidate_ids() -> Array[int]:
	return selection.city_targets() + selection.facility_targets() + selection.army_targets()


func choose_target(target_id: int) -> bool:
	var candidates: Variant = map_targets()
	if candidates == null or target_id not in candidates:
		return false
	if _terrain != null and _marked_target != target_id:
		if not _plot_route(target_id, -1):
			return false
		_set_route_help(0x17ed)
		return true
	return _accept_target(target_id)


func choose_waypoint(cell: Vector2i) -> void:
	if _terrain == null or _marked_target == -1 or map_targets() == null:
		return
	if not Rect2i(0, 0, _terrain.width, _terrain.height).has_point(cell):
		return
	var square := cell.y * _terrain.width + cell.x
	if square != selection.route_waypoint:
		_plot_route(_marked_target, square)


func _plot_route(target_id: int, waypoint: int) -> bool:
	var route: Dictionary = selection.route_to(_terrain, target_id, waypoint)
	if route["error"] != OK:
		return false
	_marked_target = target_id
	selection.route_waypoint = waypoint
	route_plotted.emit(route["cells"], waypoint)
	return true


func _accept_target(target_id: int) -> bool:
	if not _root.visible or target_id not in _candidate_ids():
		return false
	if _terrain != null and target_id != _marked_target:
		selection.route_waypoint = -1
	_marked_target = target_id
	_hide_picker()
	selected.emit(target_id)
	return true


func cancel() -> void:
	if _terrain != null:
		_reset_route()
	_hide_picker()
	cancelled.emit()


func _reset_route() -> void:
	_marked_target = -1
	selection.route_waypoint = -1


func _hide_picker() -> void:
	_root.hide()
	if _terrain != null:
		route_cleared.emit()
	var no_candidates: Array[int] = []
	candidates_changed.emit(no_candidates)


static func button_rules() -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string("res://assets/original/art/sortie-dialog-rules.json"))["target_picker"]


static func create_button(font: OriginalFont, rules: Dictionary, spec: Dictionary) -> CampaignButton:
	var button := CampaignButton.new()
	var prefix := "target_button_%d_" % int(spec["id"])
	button.texture_normal = _texture(prefix + "0.png")
	button.texture_hover = _texture(prefix + "1.png")
	button.texture_pressed = _texture(prefix + "2.png")
	button.texture_disabled = _texture(prefix + "3.png")
	var caption := TextureRect.new()
	caption.mouse_filter = Control.MOUSE_FILTER_IGNORE
	button.add_child(caption)
	var raw := String(rules["captions_hex"][spec["caption"]]).hex_decode()
	var outlines: Array = rules["outlines"][str(int(spec["outline_table"]))]
	var offset := Vector2i((88 - font.measure(raw, 16)) / 2, (44 - 16) / 2) - Vector2i(2, 2)
	var set_caption := func(state: int) -> void:
		caption.texture = ImageTexture.create_from_image(font.render(raw, 16, int(rules["caption_styles"][state]), int(outlines[state])))
		caption.position = Vector2(offset + Vector2i(2, 2) if state == 2 else offset)
	button.mouse_entered.connect(set_caption.bind(1))
	button.mouse_exited.connect(set_caption.bind(0))
	button.button_down.connect(set_caption.bind(2))
	button.button_up.connect(set_caption.bind(1))
	set_caption.call(0)
	return button


static func _texture(file: String) -> Texture2D:
	return ImageTexture.create_from_image(OriginalImage.load_png(DIR + file))
