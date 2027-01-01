class_name CityMenu
extends CanvasLayer
## Displays the original city info panel and the interactive command menu
## when a city is selected on the campaign map.

signal command_selected(city_id: int, command_id: int)
signal closed

const Information := preload("res://presentation/map/map_information_text.gd")
const DIR := "res://imported/menu/"
const CampaignButton := preload("res://presentation/hud/campaign_button.gd")
const FONT_STAT_SIZE := 16
const STYLE_TEXT := 7
const OUTLINE_TEXT := 0
const PatrolRulesClass := preload("res://core/rules/patrol.gd")
const DevelopmentRulesClass := preload("res://core/rules/development.gd")
const RepairRules := preload("res://core/rules/repair.gd")
const GrainMarket := preload("res://core/rules/grain_market.gd")
const TrainingRules := preload("res://core/rules/training.gd")
const RecruitmentRules := preload("res://core/rules/recruitment.gd")
const ArmyLaunchClass := preload("res://core/commands/army_launch.gd")
const Construction := preload("res://core/commands/construction.gd")
const FacilityRemoval := preload("res://core/commands/facility_removal.gd")
const TransferSelection := preload("res://core/commands/transfer_selection.gd")
const SummonSelection := preload("res://core/commands/summon_selection.gd")
const Exploration := preload("res://core/commands/exploration.gd")
const Enlistment := preload("res://core/commands/officer_enlistment.gd")
const Transport := preload("res://core/commands/troop_transport.gd")
const Reward := preload("res://core/rules/officer_reward.gd")
const Advisor := preload("res://core/rules/advisor_appointment.gd")
const Ranks := preload("res://core/rules/officer_ranks.gd")
const Aid := preload("res://core/commands/field_support.gd")
const Schemes := preload("res://core/commands/field_schemes.gd")
const CovertMission := preload("res://core/commands/covert_mission.gd")
const DiplomaticGift := preload("res://core/commands/diplomatic_gift.gd")
const DiplomaticRelief := preload("res://core/commands/diplomatic_relief.gd")
const Surrender := preload("res://core/commands/surrender.gd")
const Corps := preload("res://core/commands/corps_assignment.gd")
const TreasureAssignment := preload("res://core/commands/treasure_assignment.gd")
const Treasures := preload("res://core/rules/treasures.gd")
const PrisonerNegotiation := preload("res://core/commands/prisoner_negotiation.gd")
const CommandText := preload("res://core/rules/battle_feedback.gd")
const PrisonerExecution := preload("res://core/commands/prisoner_execution.gd")
const OfficerDismissal := preload("res://core/commands/officer_dismissal.gd")
const BuildingTypes := preload("res://core/sim/path_costs.gd")
const CityInfo := preload("res://presentation/menu/city_info_panel.gd")
var state: GameState
var terrain: RefCounted
var font: OriginalFont
var _info: Dictionary
var _menu_source := San9CommandMenuData.new()
var _layout := San9CommandMenuLayout.new(_menu_source)
var _bounds: Rect2i
var _menu_anchor: Vector2i
var _category_records: Array

var _current_city_id := -1
var _active_cat_index := -1
var _operation := 0

# UI Nodes
var _root := Control.new()
var _panel := Control.new()
var _panel_bg := TextureRect.new()
var _city_info: CityInfo
var _information: Information
var _menu_box := Control.new()
var _cat_buttons: Array[TextureButton] = []
var _submenu_box := Control.new()
var _child_buttons: Array[TextureButton] = []

var _still_box := Control.new()
var _still_rect := TextureRect.new()
var _description_box := Control.new()
var _description_rect := TextureRect.new()
var _description_delay := Timer.new()
var _description_message := -1

var _help_bar := Control.new()
var _help_rect := TextureRect.new()


func setup(game_state: GameState, original_font: OriginalFont, information: Information) -> void:
	_information = information
	state = game_state
	font = original_font
	_info = JSON.parse_string(FileAccess.get_file_as_string(DIR + "menu.json"))
	var error := _menu_source.load_original()
	assert(error == OK, "Cannot load source command menu layout")
	_bounds = _menu_source.source_bounds()

	layer = 15  # above map and HUD
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	# The transparent full-screen root is not modal. Actual menu frames
	# keep consuming their own clicks; unrelated HUD controls remain usable.
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# Force-panel art begins at logical x=836 in the shared 1024x768 HUD.
	# Main and submenu placement share the same bounds.
	_bounds.end.x = mini(_bounds.end.x, 836)
	add_child(_root)

	_build_panel()
	_build_menu()
	_build_help_bar()
	hide_menu()
	_root.resized.connect(_reposition_menu)


func show_city(city_id: int, click_screen_pos: Vector2, is_player_city: bool) -> void:
	if not state.cities.has(city_id):
		return
	_current_city_id = city_id
	_active_cat_index = -1
	_operation = 0
	var city: GameState.City = state.cities[city_id]

	_show_panel(true)

	_show_commands(click_screen_pos, is_player_city)


func show_facility(location: int, click_screen_pos: Vector2) -> void:
	var facility: GameState.Facility = state.building(location)
	var building_class: int = BuildingTypes.BUILDING_CLASSES[facility.building_type]
	_current_city_id = location
	_active_cat_index = -1
	_operation = 1 if building_class < 3 else 2
	_show_panel(false)
	_show_commands(click_screen_pos, facility.owner == state.player_force)


func _show_commands(click_screen_pos: Vector2, controlled: bool) -> void:
	_submenu_box.hide()
	_clear_menu_focus()
	_still_box.hide()
	_menu_box.visible = controlled
	_root.show()
	if controlled:
		_category_records = _menu_source.operation(_operation)["category_records"]
		_menu_anchor = Vector2i(click_screen_pos)
		_reposition_menu()
		for index in _cat_buttons.size():
			_cat_buttons[index].set_pressed_no_signal(false)
		for index in range(_cat_buttons.size() - 1, -1, -1):
			if _cat_buttons[index].get_global_rect().has_point(click_screen_pos):
				_focus_category(index)
				break


func hide_menu() -> void:
	_current_city_id = -1
	_active_cat_index = -1
	_root.visible = false
	_submenu_box.visible = false
	_still_box.hide()
	_clear_menu_focus()
	closed.emit()


func _reposition_menu() -> void:
	if not _root.visible or not _menu_box.visible:
		return
	_bounds.end.x = int(_root.size.x)
	var placement := _layout.place_main(_menu_anchor, _operation, _bounds)
	_menu_box.position = placement["position"]
	_menu_box.size = placement["frame_size"]
	for index in _cat_buttons.size():
		_cat_buttons[index].position = placement["categories"][index]["position"] - placement["position"]
	var side := _layout.side_positions(placement["position"], placement["frame_size"], _bounds)
	_still_box.position = side["picture_position"]
	_description_box.position = side["description_position"]
	if _active_cat_index >= 0:
		_position_submenu(_active_cat_index, Vector2i(_submenu_box.size))


func _open_category(index: int) -> void:
	if index == _active_cat_index and _submenu_box.visible:
		return
	_active_cat_index = index
	for i in _cat_buttons.size():
		_cat_buttons[i].set_pressed_no_signal(i == index)

	var children := _category_children(index)
	_populate_submenu(children)
	var button_size := _child_buttons[0].texture_normal.get_size()
	_position_submenu(index, Vector2i(button_size.x, button_size.y * children.size()))


func _position_submenu(index: int, extent: Vector2i) -> void:
	var target := Rect2i(_cat_buttons[index].get_global_rect())
	var placement := _layout.submenu_origin(target, extent, _bounds)
	_submenu_box.size = extent
	_submenu_box.visible = placement["fits"]
	if _submenu_box.visible:
		_submenu_box.position = placement["position"]


func _focus_category(index: int) -> void:
	if not _menu_box.is_visible_in_tree():
		return
	var record := _menu_source.category(_category_records[index]["category_key"])
	var help := CommandText._source_text(int(record["caption_message_id"]))
	_set_help_text(help.slice(0, help.find(5)))
	_show_still(int(record["field_28_raw"]))


func _show_still(index: int) -> void:
	_still_box.visible = index in range(45)
	if _still_box.visible:
		_still_rect.texture = _texture(_info["stills"][str(index)])


func _clear_menu_focus() -> void:
	_help_rect.texture = null
	_description_delay.stop()
	_description_box.hide()


func _show_description() -> void:
	var message := San9TextData.expand_literal(CommandText._source_text(_description_message))
	if not message["resolved"]:
		return
	var body: PackedByteArray = message["display_bytes"]
	var lines: Array[PackedByteArray] = []
	var start := 0
	for offset in body.size():
		if body[offset] in [0, 10]:
			lines.append(body.slice(start, offset))
			start = offset + 1
	var canvas := Image.create_empty(168, 104, false, Image.FORMAT_RGBA8)
	var y := (104 - maxi(lines.size(), 6) * FONT_STAT_SIZE) / 2
	for line: PackedByteArray in lines:
		var row := font.render(line, FONT_STAT_SIZE, STYLE_TEXT, STYLE_TEXT)
		canvas.blit_rect(row, Rect2i(Vector2i.ZERO, row.get_size()), Vector2i(4, y))
		y += FONT_STAT_SIZE
	_description_rect.texture = ImageTexture.create_from_image(canvas)
	_description_box.show()


func _category_children(index: int) -> Array:
	if index == 0 and _operation != 0:
		return _info["facility_children"][str(_operation)]
	return _info["categories"][index].get("children", [])


func _populate_submenu(children: Array) -> void:
	# Clean up previous buttons
	for child_node in _submenu_box.get_children():
		_submenu_box.remove_child(child_node)
		child_node.queue_free()
	_child_buttons.clear()

	var y_offset := 0.0
	for ch: Dictionary in children:
		var btn := CampaignButton.new()
		var states: Array = ch["states"]
		btn.texture_normal = _texture(states[0])
		btn.texture_hover = _texture(states[1])
		btn.texture_pressed = _texture(states[2])
		btn.texture_disabled = _texture(states[3])
		btn.reset_size()
		btn.position = Vector2(0.0, y_offset)
		y_offset += 28.0

		var cmd_id := int(ch["command_id"])
		if cmd_id == 10000:
			btn.disabled = PatrolRulesClass.candidates(state, state.player_force, _current_city_id).is_empty()
		elif cmd_id in [10001, 10002]:
			var kind := DevelopmentRulesClass.COMMERCE if cmd_id == 10001 else DevelopmentRulesClass.AGRICULTURE
			btn.disabled = DevelopmentRulesClass.candidates(state, state.player_force, _current_city_id, kind).is_empty()
		elif cmd_id == 10003:
			btn.disabled = RepairRules.candidates(state, state.player_force, _current_city_id).is_empty()
		elif cmd_id == 10005:
			btn.disabled = TrainingRules.candidates(state, state.player_force, _current_city_id).is_empty()
		elif cmd_id == 10004:
			btn.disabled = state.forces[state.player_force].funds <= 0 or RecruitmentRules.candidates(state, state.cities[_current_city_id]).is_empty()
		elif cmd_id in [10006, 10007]:
			btn.disabled = not GrainMarket.available(state, state.player_force, _current_city_id, cmd_id == 10006)
		elif cmd_id == 10009:
			var qualification: Dictionary = ArmyLaunchClass.eligibility(state, state.player_force, _current_city_id)
			btn.disabled = qualification["error"] != OK or not qualification.get("available", false)
		elif cmd_id == 10010:
			var qualification := Construction.candidates(state, terrain, state.player_force, _current_city_id)
			btn.disabled = qualification["error"] != OK or not qualification.get("available", false)
		elif cmd_id == 10011:
			btn.disabled = Transport.officers(state, _current_city_id).is_empty() or Transport.destinations(state, _current_city_id).is_empty()
		elif cmd_id == 10012:
			btn.disabled = not Corps.available(state, state.player_force)
		elif cmd_id == 10013:
			btn.disabled = Advisor.candidates(state, state.forces[state.player_force]).is_empty()
		elif cmd_id == 10014:
			var people := Ranks.candidates(state, state.player_force)
			btn.disabled = people.is_empty() or Ranks.available(state, state.player_force, people).is_empty()
		elif cmd_id == 10015:
			btn.disabled = Reward.candidates(state, state.player_force).is_empty()
		elif cmd_id == 10016:
			var court: GameState.Force = state.forces[state.player_force]
			btn.disabled = Treasures.held_by(state, court.ruler).is_empty() or TreasureAssignment.recipients(state, court).is_empty()
		elif cmd_id == 10017:
			btn.disabled = TreasureAssignment.reclaimable(state, state.forces[state.player_force]).is_empty()
		elif cmd_id == 10018:
			btn.disabled = PrisonerExecution.candidates(state, state.forces[state.player_force]).is_empty()
		elif cmd_id == 10019:
			btn.disabled = OfficerDismissal.candidates(state, state.forces[state.player_force]).is_empty()
		elif cmd_id == 10021:
			btn.disabled = SummonSelection.available_officers(state, state.player_force, _current_city_id).is_empty()
		elif cmd_id == 10022:
			btn.disabled = TransferSelection.available_officers(state, state.player_force, _current_city_id).is_empty() or TransferSelection.available_destinations(state, state.player_force, _current_city_id).is_empty()
		elif cmd_id == 10023:
			btn.disabled = Exploration.candidates(state, _current_city_id, state.player_force).is_empty()
		elif cmd_id == 10024:
			var site := state.building(_current_city_id)
			btn.disabled = Enlistment.envoys(state, site).is_empty() or Enlistment.player_targets(state, site).is_empty()
		elif cmd_id in [10025, 10026]:
			var city := state.building(_current_city_id)
			var order := cmd_id - 10000
			btn.disabled = terrain == null or Schemes.envoys(state, city).is_empty() or Schemes.player_targets(state, terrain, city, order).is_empty()
		elif cmd_id in [10027, 10028]:
			var city := state.building(_current_city_id)
			var order := cmd_id - 10000
			btn.disabled = terrain == null or Aid.envoys(state, city, order).is_empty() or Aid.player_targets(state, terrain, city, order).is_empty()
		elif cmd_id == 10029:
			var city := state.building(_current_city_id)
			btn.disabled = CovertMission.discord_envoys(state, city).is_empty() or CovertMission.discord_targets(state, city).is_empty()
		elif cmd_id in [10030, 10031]:
			var source := state.building(_current_city_id)
			btn.disabled = CovertMission.garrison_envoys(state, source).is_empty() or CovertMission.garrison_targets(state, source, cmd_id - 10000).is_empty()
		elif cmd_id == 10032:
			var city := state.building(_current_city_id)
			btn.disabled = CovertMission.discord_envoys(state, city).is_empty() or CovertMission.instigation_realms(state, city).is_empty()
		elif cmd_id == 10033:
			btn.disabled = not DiplomaticGift.available(state, state.building(_current_city_id))
		elif cmd_id == 10034:
			btn.disabled = not DiplomaticRelief.available(state, state.building(_current_city_id))
		elif cmd_id == 10035:
			var city := state.building(_current_city_id)
			btn.disabled = PrisonerNegotiation.envoys(state, city).is_empty() or PrisonerNegotiation.captives(state, city.owner).is_empty()
		elif cmd_id == 10036:
			btn.disabled = not Surrender.available(state, state.building(_current_city_id))
		var description := String(ch["desc_hex"]).hex_decode()
		if cmd_id == 10008:
			var result := FacilityRemoval.qualification(state, terrain, _current_city_id)
			var message: int = result["message"]
			btn.disabled = message != FacilityRemoval.AVAILABLE
			if message >= 0:
				var line := CommandText._source_text(message)
				description = line.slice(0, line.find(5))
		if btn.disabled and cmd_id in range(10022, 10037):
			var garrison := state.building(_current_city_id)
			var reason := 0
			if garrison.military_status == 6:
				reason = 5999
			elif (garrison.military_flags & 0x400000) != 0:
				reason = 6000
			if reason != 0:
				var line := CommandText._source_text(reason)
				description = line.slice(0, line.find(5))

		var record := _menu_source.child(ch["key"])
		var picture := int(record["field_14_raw"])
		var message := int(record["field_10_raw"])
		btn.mouse_entered.connect(func() -> void:
			_set_help_text(description)
			_show_still(picture)
			_description_box.hide()
			_description_message = message
			if message >= 0:
				_description_delay.start()
		)
		btn.mouse_exited.connect(_clear_menu_focus)
		btn.activated.connect(func(_at: Vector2) -> void:
			var city_id := _current_city_id
			hide_menu()
			command_selected.emit(city_id, cmd_id)
		)

		_submenu_box.add_child(btn)
		_child_buttons.append(btn)


# --- Build UI Structure ---------------------------------------------------

func _build_panel() -> void:
	_panel.position = Vector2(8.0, 120.0)
	_panel.mouse_filter = Control.MOUSE_FILTER_PASS
	_root.add_child(_panel)

	# Capture drags on the actual frame, including gaps between its rows.
	_panel_bg.mouse_filter = Control.MOUSE_FILTER_STOP
	_panel.add_child(_panel_bg)


func _show_panel(city: bool) -> void:
	_panel_bg.texture = _texture(_info["city_panel"] if city else _info["facility_panel"])
	_panel_bg.reset_size()
	if _city_info == null:
		_city_info = CityInfo.new(font, _information)
		_city_info.position = -_panel.position
		_panel.add_child(_city_info)
	_city_info.refresh(state, _current_city_id)
	_panel.show()


func _build_menu() -> void:
	_menu_box.mouse_filter = Control.MOUSE_FILTER_STOP
	_root.add_child(_menu_box)

	# Frame background
	var frame_bg := TextureRect.new()
	frame_bg.texture = _texture(_info["frame"])
	frame_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_menu_box.add_child(frame_bg)

	# 6 Category Buttons
	var categories: Array = _info["categories"]
	for i in categories.size():
		var cat: Dictionary = categories[i]
		var btn := CampaignButton.new()
		var states: Array = cat["states"]
		btn.texture_normal = _texture(states[0])
		btn.texture_hover = _texture(states[1])
		btn.texture_pressed = _texture(states[2])
		btn.texture_disabled = _texture(states[3])
		var cat_index := i
		btn.mouse_entered.connect(func() -> void:
			_focus_category(cat_index)
		)
		btn.mouse_exited.connect(_clear_menu_focus)
		btn.activated.connect(func(_at: Vector2) -> void:
			_open_category(cat_index)
		)

		_menu_box.add_child(btn)
		_cat_buttons.append(btn)

	# Submenu container
	_submenu_box.mouse_filter = Control.MOUSE_FILTER_STOP
	_root.add_child(_submenu_box)

	# Still illustration box (picture_frame + still)
	_still_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_still_box)

	var p_frame := TextureRect.new()
	p_frame.texture = _texture(_info["picture_frame"])
	p_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_still_box.add_child(p_frame)

	_still_rect.position = Vector2(14.0, 18.0)
	_still_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_still_box.add_child(_still_rect)

	_description_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_description_box)
	var d_frame := TextureRect.new()
	d_frame.texture = _texture(_info["description_frame"])
	d_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_description_box.add_child(d_frame)
	_description_rect.position = Vector2(2.0, 6.0)
	_description_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_description_box.add_child(_description_rect)
	_description_delay.one_shot = true
	_description_delay.wait_time = 1.0
	_description_delay.timeout.connect(_show_description)
	_root.add_child(_description_delay)


func _build_help_bar() -> void:
	_help_bar.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	_help_bar.offset_top = -32
	_help_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_help_bar)

	_help_rect.position = Vector2(30.0, 8.0)
	_help_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_help_bar.add_child(_help_rect)


# --- Data Formatting ------------------------------------------------------

func _set_help_text(text: PackedByteArray) -> void:
	var end := text.find(0)
	var line := text.slice(0, end) if end >= 0 else text.duplicate()
	for index in line.size():
		if line[index] == 10 or line[index] == 13:
			line[index] = 32
	_help_rect.texture = _render_bytes(line, FONT_STAT_SIZE) if not line.is_empty() else null
	_help_rect.reset_size()


# --- Helpers --------------------------------------------------------------

func _render_bytes(bytes: PackedByteArray, font_size: int) -> Texture2D:
	return ImageTexture.create_from_image(font.render(bytes, font_size, STYLE_TEXT, OUTLINE_TEXT))


func _texture(rel_path: String) -> Texture2D:
	return ImageTexture.create_from_image(OriginalImage.load_png(DIR + rel_path))


func _unhandled_input(event: InputEvent) -> void:
	if not _root.visible:
		return
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var mpos: Vector2 = event.position
		if not get_viewport().get_visible_rect().has_point(mpos):
			return
		hide_menu()
