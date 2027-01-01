extends "res://core/commands/patrol_selection.gd"
## Multi-selects officers within the treasury's reward budget.

const Reward = preload("res://core/rules/officer_reward.gd")


func _init(campaign: GameState, force: int, city: int) -> void:
	super(campaign, force, city)
	selector_variant = "reward"
	candidates = Reward.candidates(state, force_id)
	selected.clear()
	if candidates.size() == 1:
		selected.assign(candidates)


func can_add() -> bool:
	return (selector_selected.size() + 1) * Reward.COST <= state.forces[force_id].funds


func can_execute() -> bool:
	return not selector_open and not selected.is_empty() and selected.size() * Reward.COST <= state.forces[force_id].funds


func prepare() -> Dictionary:
	if not can_execute():
		return {"error": ERR_UNAVAILABLE}
	return Reward.prepare(state, force_id, selected)


func _sort_key(id: int, selected_order: bool) -> int:
	var person: GameState.Person = state.persons[id]
	var loyalty := Reward.loyalty(state, person)
	return loyalty * 1000 + 77 - person.rank if selected_order else loyalty
