class_name PatrolAI
extends RefCounted
## Patrol's entry point in the domestic AI; turn scheduling is separate.

const DomesticAI = preload("res://core/ai/domestic_ai.gd")


static func run_turn(state: GameState, force_id: int) -> Dictionary:
	return DomesticAI.run_turn(state, force_id, DomesticAI.PATROL)


static func _wage_reserve(state: GameState, force_id: int) -> int:
	return DomesticAI.wage_reserve(state, force_id)
