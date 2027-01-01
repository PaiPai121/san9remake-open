extends Node
## Title choices for which registered officers appear and where they start.

signal changed

const Registry := preload("res://core/save/officer_registry.gd")
const Registration := preload("res://core/commands/officer_registration.gd")
const Deployment := preload("res://core/commands/officer_deployment.gd")
const CityPicker := preload("res://presentation/menu/sortie_target_list.gd")
const Question := preload("res://presentation/menu/sortie_confirmation.gd")

class CityChoices extends RefCounted:
	var state: GameState
	var available: Dictionary

	func city_targets() -> Array[int]:
		var ids: Array[int] = []
		for id: int in state.cities:
			if id not in range(45, 50) and (available.is_empty() or available.has(id)):
				ids.append(id)
		return ids

	func facility_targets() -> Array[int]:
		return []

	func army_targets() -> Array[int]:
		return []

var active: bool:
	get: return _officers._root.visible or _cities._root.visible or _question._root.visible

var records: Dictionary
var appearances: Array[int]
var placements: Dictionary
var courts: Dictionary
var force_slots: Array[int]
var court_screen: Control
var _world: GameState
var _font: OriginalFont
var _court_draft: Dictionary
var _editing_court := -1
var _court_pair: Dictionary
var _city_first := false
var _officers := PersonSelector.new()
var _cities := CityPicker.new()
var _question := Question.new()
var _command := -1
var _picked: Array[int]
var _site := -1


func setup(font: OriginalFont, world: GameState, registered: Dictionary) -> void:
	_font = font
	_world = world
	force_slots = Deployment.free_force_slots(world)
	records = registered
	for id: int in records:
		var person := Registration.person_from_record(id, records[id], _world.persons)
		_world.persons[id] = person
		if Deployment.eligible(records[id], _world.year, _world.head_mode):
			appearances.append(id)
	add_child(_officers)
	_officers.setup(font)
	_officers.closed.connect(_officer_selection)
	add_child(_cities)
	_cities.setup(font)
	_cities.closed.connect(_city_selection)
	add_child(_question)
	_question.setup(font)
	_question.answered.connect(_deploy)


func _candidates(command: int) -> Array[int]:
	var ids: Array[int] = []
	var founders := courts.values().map(func(court: Dictionary) -> int: return court["ruler"])
	for id: int in records:
		if id in founders:
			continue
		if command == 1003 and placements.has(id):
			ids.append(id)
		elif command in [1002, 1004] and not placements.has(id) and Deployment.eligible(records[id], _world.year, _world.head_mode, command == 1002):
			ids.append(id)
	ids.sort()
	return ids


func can_open(command: int) -> bool:
	if command == 1001:
		return not courts.is_empty() or (not force_slots.is_empty() and not _rulers(-1, courts).is_empty()
			and not _unclaimed_cities(-1, courts).is_empty())
	return not _candidates(command).is_empty()


func open(command: int, initial: Array[int] = []) -> void:
	var ids := _candidates(command)
	if ids.is_empty():
		return
	_command = command
	var selected: Array[int] = []
	if command == 1004:
		selected.assign(ids.filter(appearances.has))
	else:
		selected.assign(initial)
	_officers.open_roster_choice(_world, ids, selected, "patrol", true, -1, PackedByteArray(), command == 1004)


func _officer_selection(accepted: bool) -> void:
	if _editing_court >= 0:
		_court_ruler_selected(accepted)
		return
	if not accepted:
		return
	_picked.assign(_officers.selection.selector_selected)
	match _command:
		1002:
			var choices := CityChoices.new()
			choices.state = _world
			_cities.open(choices, "sortie", false)
		1003:
			for id in _picked:
				placements.erase(id)
				if id not in appearances:
					appearances.append(id)
			changed.emit()
		1004:
			appearances.assign(_picked)
			changed.emit()


func _city_selection(accepted: bool, city: int, _back: bool) -> void:
	if _editing_court >= 0:
		_court_city_selected(accepted, city)
		return
	if not accepted:
		open(1002, _picked)
		return
	_site = city
	if _world.cities[city].owner < 0 and not courts.values().any(func(court: Dictionary) -> bool: return court["city"] == city):
		_deploy(false)
	else:
		_question.open_question("a8cfa8e4a9d2c4dda9f3b6d5a44fb6dca14800".hex_decode())


func _deploy(serving: bool) -> void:
	for id in _picked:
		placements[id] = {"city": _site, "serving": serving}
		if id not in appearances:
			appearances.append(id)
	changed.emit()


func selected_count() -> int:
	var ids := appearances.duplicate()
	for court: Dictionary in courts.values():
		ids.erase(court["ruler"])
	for id: int in placements:
		if id not in ids:
			ids.append(id)
	return ids.size()


func eligible_count() -> int:
	return records.values().filter(func(record: Dictionary) -> bool:
		return Deployment.eligible(record, _world.year, _world.head_mode)).size()


func snapshot() -> Dictionary:
	return {"records": records, "appearances": appearances, "placements": placements, "courts": courts}


func force_details() -> Dictionary:
	var details := {}
	for id: int in courts:
		var seat: GameState.City = _world.cities[courts[id]["city"]]
		var ruler: GameState.Person = _world.persons[courts[id]["ruler"]]
		details[id] = {
			"city": seat.id, "color": Deployment.FORCE_COLORS[id], "name": ruler.surname_code + ruler.given_name_code,
			"portrait": ruler.portrait, "city_name": seat.name_code, "ruler": ruler, "seat": seat, "world": _world,
		}
	return details


func open_courts(parent: Control) -> void:
	_court_draft = courts.duplicate(true)
	court_screen = preload("res://presentation/screens/officer_registration_view.gd").new()
	parent.add_child(court_screen)
	var error: Error = court_screen.setup(_font)
	if error != OK:
		push_error("Cannot open new forces: %s" % error_string(error))
		changed.emit()
		return
	court_screen.command_requested.connect(court_action)
	_draw_courts()


func court_action(command: int) -> void:
	if command == 1024:
		courts = _court_draft
		for court: Dictionary in courts.values():
			placements.erase(court["ruler"])
		changed.emit()
	elif command == 1025:
		changed.emit()
	elif command in range(1000, 1024):
		var slot := (command - 1000) % 8
		if slot >= force_slots.size():
			return
		var force_id := force_slots[slot]
		if command >= 1016:
			_court_draft.erase(force_id)
			_draw_courts()
			return
		_editing_court = force_id
		_court_pair = _court_draft.get(force_id, {}).duplicate()
		_city_first = command >= 1008
		if _city_first:
			_pick_court_city()
		else:
			_pick_court_ruler()


func _draw_courts() -> void:
	court_screen.open_new_forces(_world, force_slots, _court_draft,
		not _rulers(-1, _court_draft).is_empty() or not _court_draft.is_empty(),
		not _unclaimed_cities(-1, _court_draft).is_empty())


func _rulers(except_force: int, draft: Dictionary) -> Array[int]:
	var excluded := {}
	for id: int in draft:
		if id != except_force:
			excluded[draft[id]["ruler"]] = true
	var candidates: Array[int] = []
	for id: int in records:
		if not excluded.has(id) and Deployment.eligible(records[id], _world.year, _world.head_mode, true):
			candidates.append(id)
	candidates.sort()
	return candidates


func _unclaimed_cities(except_force: int, draft: Dictionary) -> Dictionary:
	var candidates := {}
	for city: GameState.City in _world.cities.values():
		if Deployment.city_available(city):
			candidates[city.id] = true
	for id: int in draft:
		if id != except_force:
			candidates.erase(draft[id]["city"])
	return candidates


func _pick_court_ruler() -> void:
	var candidates := _rulers(_editing_court, _court_draft)
	if candidates.is_empty():
		_editing_court = -1
		return
	_officers.open_single_choice(_world, candidates, _court_pair.get("ruler", -1), "patrol")


func _pick_court_city() -> void:
	var choices := CityChoices.new()
	choices.state = _world
	choices.available = _unclaimed_cities(_editing_court, _court_draft)
	if choices.available.is_empty():
		_editing_court = -1
		return
	_cities.open(choices, "sortie", false)


func _court_ruler_selected(accepted: bool) -> void:
	if not accepted:
		if _city_first and not _court_draft.has(_editing_court):
			_pick_court_city()
		else:
			_editing_court = -1
		return
	_court_pair["ruler"] = _officers.selection.selector_selected[0]
	if not _court_pair.has("city"):
		_pick_court_city()
	else:
		_finish_court()


func _court_city_selected(accepted: bool, city: int) -> void:
	if not accepted:
		if not _city_first and not _court_draft.has(_editing_court):
			_pick_court_ruler()
		else:
			_editing_court = -1
		return
	_court_pair["city"] = city
	if not _court_pair.has("ruler"):
		_pick_court_ruler()
	else:
		_finish_court()


func _finish_court() -> void:
	_court_draft[_editing_court] = _court_pair
	_editing_court = -1
	_draw_courts()


func _unhandled_key_input(event: InputEvent) -> void:
	if not active or not event.is_pressed() or event.is_echo() or event.keycode != KEY_ESCAPE:
		return
	if _cities._root.visible:
		_cities._finish(false, -1, false)
	elif _officers._root.visible:
		_officers._finish(false)
	else:
		return
	get_viewport().set_input_as_handled()
