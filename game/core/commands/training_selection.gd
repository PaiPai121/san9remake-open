extends "res://core/commands/patrol_selection.gd"
## The training window selects officers by strength and spends no funds.

const Training = preload("res://core/rules/training.gd")


func _init(campaign: GameState, force: int, city: int) -> void:
	super(campaign, force, city)
	selector_variant = "training"
	candidates = Training.candidates(state, force_id, city_id)
	selected.clear()
	if candidates.size() == 1:
		selected.assign(candidates)


func can_execute() -> bool:
	return not selector_open and not selected.is_empty()


func can_add() -> bool:
	return selector_selected.size() < 5


func prepare() -> Dictionary:
	if not can_execute():
		return {"error": ERR_UNAVAILABLE}
	var plan := Training.prepare(state, force_id, city_id, selected)
	if plan["error"] == OK:
		plan["kind"] = "training"
		plan["city"] = city_id
	return plan


func _sort_key(person_id: int, selected_order: bool) -> int:
	var person: GameState.Person = state.persons[person_id]
	if not selected_order:
		return person.effective_strength
	return 200000 if person.status == 0 else person.effective_strength * 1000 + person.id
