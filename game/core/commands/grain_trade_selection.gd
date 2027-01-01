extends "res://core/commands/patrol_selection.gd"

const Market = preload("res://core/rules/grain_market.gd")

var buying: bool
var grain := 0


func _init(campaign: GameState, force: int, city: int, buy: bool) -> void:
	super(campaign, force, city)
	buying = buy
	selector_variant = "buy_grain" if buying else "sell_grain"
	candidates = Market.candidates(state, force_id, city_id)
	selected.clear()
	if candidates.size() == 1:
		selected.assign(candidates)
		grain = maximum()


func close_selector(accept: bool) -> void:
	var confirmed := selector_open and accept and not selector_selected.is_empty()
	super(accept)
	if confirmed:
		grain = maximum()


func can_add() -> bool:
	return selector_selected.size() < 5


func maximum() -> int:
	return 0 if selected.is_empty() else Market.maximum(state, force_id, selected, buying)


func can_execute() -> bool:
	return not selector_open and grain > 0 and grain <= maximum()


func prepare() -> Dictionary:
	if not can_execute():
		return {"error": ERR_UNAVAILABLE}
	return Market.prepare_trade(state, force_id, city_id, selected, grain if buying else -grain)


func _sort_key(person_id: int, selected_order: bool) -> int:
	var person: GameState.Person = state.persons[person_id]
	if not selected_order:
		return person.effective_politics
	return 200000 if person.status == 0 else person.effective_politics * 1000 + person.id
