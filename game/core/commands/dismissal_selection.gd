extends "res://core/commands/patrol_selection.gd"
## Selection follows the source status and ability order without a fee.

const Dismissal = preload("res://core/commands/officer_dismissal.gd")


func _init(campaign: GameState) -> void:
	super(campaign, campaign.player_force, -1)
	selector_variant = "officer_dismissal"
	candidates = Dismissal.candidates(campaign, campaign.forces[campaign.player_force])
	if candidates.size() == 1:
		selected.assign(candidates)


func can_add() -> bool:
	return true


func can_execute() -> bool:
	return not selector_open and not selected.is_empty()


func _sort_key(id: int, _selected_order: bool) -> int:
	var officer: GameState.Person = state.persons[id]
	return -officer.status * 0x100000 + officer.effective_leadership + officer.effective_strength + officer.effective_intelligence + officer.effective_politics
