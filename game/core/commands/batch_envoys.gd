extends PatrolSelection
## Shared multi-officer picker for Companion orders to one target.

var limit: int


func _init(campaign: GameState, location: int, envoys: Array[int], variant: String, maximum := 850) -> void:
	super(campaign, campaign.building(location).owner, location)
	selector_variant = variant
	candidates = envoys.duplicate()
	selected = envoys.slice(0, 1)
	limit = mini(maximum, 850 - campaign.armies.size())


func can_add() -> bool:
	return selector_selected.size() < limit


func _sort_key(_id: int, _selected_order: bool) -> int:
	return 0
