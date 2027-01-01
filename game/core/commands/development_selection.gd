extends "res://core/commands/patrol_selection.gd"
## The commerce and agriculture dialogs share the patrol selection flow,
## but their person ordering and resulting command use politics.

const Development = preload("res://core/rules/development.gd")

var kind: String


func _init(campaign: GameState, force: int, city: int, command_kind: String) -> void:
	super(campaign, force, city)
	kind = command_kind
	selector_variant = command_kind
	candidates = Development.candidates(state, force_id, city_id, kind)
	selected.clear()
	if candidates.size() == 1:
		selected = candidates.duplicate()


func prepare() -> Dictionary:
	if not can_execute():
		return {"error": ERR_UNAVAILABLE}
	return Development.prepare(state, force_id, city_id, kind, selected)


func _sort_key(person_id: int, selected_order: bool) -> int:
	var person: GameState.Person = state.persons[person_id]
	if not selected_order:
		return person.effective_politics
	return 200000 if person.status == 0 else person.effective_politics * 1000 + person.id
