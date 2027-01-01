class_name PatrolSelection
extends RefCounted
## Selection state for the patrol window and its person-selection child.

const Patrol = preload("res://core/rules/patrol.gd")

var state: GameState
var force_id: int
var city_id: int
var candidates: Array[int] = []
var selected: Array[int] = []
var selector_candidates: Array[int] = []
var selector_selected: Array[int] = []
var selector_open := false
var selector_variant := "patrol"
var single_selection := false


func _init(campaign: GameState, force: int, city: int) -> void:
	state = campaign
	force_id = force
	city_id = city
	candidates = Patrol.candidates(state, force_id, city_id)
	if candidates.size() == 1:
		selected = candidates.duplicate()


func open_selector(allow_single := false) -> bool:
	if selector_open or candidates.size() < (1 if allow_single else 2):
		return false
	# The original sorts the parent candidate list even if the child is cancelled.
	_sort_people(candidates, false)
	selector_candidates = candidates.duplicate()
	selector_selected = selected.duplicate()
	selector_open = true
	return true


func toggle(person_id: int) -> bool:
	if not selector_open or not selector_candidates.has(person_id):
		return false
	if selector_selected.has(person_id):
		selector_selected.erase(person_id)
		return true
	if not can_add():
		return false
	if single_selection:
		selector_selected.clear()
	selector_selected.append(person_id)
	return true


func select_all() -> void:
	if not selector_open or single_selection:
		return
	for person_id: int in selector_candidates:
		if selector_selected.has(person_id):
			continue
		if not can_add():
			break
		selector_selected.append(person_id)


func clear() -> void:
	if selector_open:
		selector_selected.clear()


func move_selected_first() -> void:
	if not selector_open:
		return
	var selected_count := selector_selected.size()
	while true:
		var first := 0
		while first < selector_candidates.size() and selector_selected.has(selector_candidates[first]):
			first += 1
		if first >= selected_count:
			return
		var next := first
		while next < selector_candidates.size() and not selector_selected.has(selector_candidates[next]):
			next += 1
		var previous := selector_candidates[first]
		selector_candidates[first] = selector_candidates[next]
		selector_candidates[next] = previous


func close_selector(accept: bool) -> void:
	if not selector_open:
		return
	if accept and selector_selected.is_empty():
		return
	if accept:
		candidates.assign(selector_candidates)
		selected.clear()
		# Confirmation follows the current table order before the final sort.
		for person_id: int in selector_candidates:
			if selector_selected.has(person_id):
				selected.append(person_id)
		_sort_people(selected, true)
	selector_candidates.clear()
	selector_selected.clear()
	selector_open = false


func can_execute() -> bool:
	var force: GameState.Force = state.forces.get(force_id)
	return not selector_open and force != null and not selected.is_empty() and selected.size() * 50 <= force.funds


func prepare() -> Dictionary:
	if not can_execute():
		return {"error": ERR_UNAVAILABLE}
	return Patrol.prepare(state, force_id, city_id, selected)


func can_add() -> bool:
	var force: GameState.Force = state.forces.get(force_id)
	return force != null and selector_selected.size() < 5 and (selector_selected.size() + 1) * 50 <= force.funds


func _sort_people(people: Array[int], selected_order: bool) -> void:
	# Stable ordering is visible in both the selector and the selected list.
	for i in range(1, people.size()):
		var at := i
		while at > 0 and _sort_key(people[at], selected_order) > _sort_key(people[at - 1], selected_order):
			var previous := people[at - 1]
			people[at - 1] = people[at]
			people[at] = previous
			at -= 1


func _sort_key(person_id: int, selected_order: bool) -> int:
	var person: GameState.Person = state.persons[person_id]
	if not selected_order:
		return person.effective_intelligence
	return 200000 if person.status == 0 else person.effective_intelligence * 1000 + person.id
