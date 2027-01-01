extends "res://core/commands/patrol_selection.gd"

const Repair = preload("res://core/rules/repair.gd")


func _init(campaign: GameState, force: int, city: int) -> void:
	super(campaign, force, city)
	selector_variant = "repair"
	candidates = Repair.candidates(state, force_id, city_id)
	selected.clear()
	if candidates.size() == 1:
		selected.assign(candidates)


func prepare() -> Dictionary:
	if not can_execute():
		return {"error": ERR_UNAVAILABLE}
	var plan := Repair.prepare(state, force_id, city_id, selected)
	if plan["error"] == OK:
		plan["kind"] = "repair"
		plan["city"] = city_id
	return plan


func _sort_key(person_id: int, selected_order: bool) -> int:
	var person: GameState.Person = state.persons[person_id]
	if not selected_order:
		return person.effective_leadership
	return 200000 if person.status == 0 else person.effective_leadership * 1000 + person.id
