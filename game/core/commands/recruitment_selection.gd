extends "res://core/commands/patrol_selection.gd"
## Selection and proposed count for player conscription.

const Recruitment = preload("res://core/rules/recruitment.gd")

var recruits := 0


func _init(campaign: GameState, force: int, city: int) -> void:
	super(campaign, force, city)
	selector_variant = "recruitment"
	selected.clear()
	candidates = Recruitment.candidates(state, state.cities[city_id])
	if state.forces[force_id].funds <= 0:
		candidates.clear()
	if candidates.size() == 1:
		selected.assign(candidates)
		recruits = maximum()


func close_selector(accept: bool) -> void:
	super(accept)
	if accept and not selector_open:
		recruits = maximum()


func maximum() -> int:
	return Recruitment.player_maximum(state, state.cities[city_id], selected)


func can_execute() -> bool:
	return not selector_open and not selected.is_empty() and recruits > 0 and recruits <= maximum()


func can_add() -> bool:
	return selector_selected.size() < 5


func prepare() -> Dictionary:
	if not can_execute():
		return {"error": ERR_UNAVAILABLE}
	return {"error": OK, "kind": "recruitment", "before": state.to_snapshot(),
		"city": city_id, "force": force_id, "people": selected.duplicate(), "recruits": recruits}


func _sort_key(person_id: int, selected_order: bool) -> int:
	var person: GameState.Person = state.persons[person_id]
	if not selected_order:
		return person.effective_leadership
	return 200000 if person.status == 0 else person.effective_leadership * 1000 + person.id
