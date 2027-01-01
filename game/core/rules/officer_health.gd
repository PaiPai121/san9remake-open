extends RefCounted
## Injuries scale the base abilities. Rank and equipment bonuses stay additive.


static func set_health(person: GameState.Person, health: int) -> void:
	var prior := person.health
	person.health = health
	person.effective_leadership += _ability_delta(person.leadership, prior, health)
	person.effective_strength += _ability_delta(person.strength, prior, health)
	person.effective_intelligence += _ability_delta(person.intelligence, prior, health)
	person.effective_politics += _ability_delta(person.politics, prior, health)


static func _ability_delta(base: int, prior: int, current: int) -> int:
	return maxi(1, base * (10 - current) / 10) - maxi(1, base * (10 - prior) / 10)
