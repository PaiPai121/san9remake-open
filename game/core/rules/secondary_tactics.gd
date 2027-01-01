extends RefCounted
## Learned alternatives for an eligible officer's land tactic opportunity.

const CHANCES := [50, 60, 75, 95]
const MENTAL_ORDER := [24, 25, 23, 27, 28]


static func candidates(officer: GameState.Person, siege: bool) -> Array[int]:
	var primary := officer.default_tactic
	var result: Array[int] = []
	if primary in range(12) and officer.effective_intelligence * 3 / 2 >= officer.effective_strength:
		for tactic: int in MENTAL_ORDER:
			if tactic == 24 and siege:
				continue
			if officer.skill_levels[tactic] == 2:
				result.append(tactic)
			if result.size() == CHANCES.size():
				break
	elif primary in range(23, 31) and officer.effective_strength * 3 / 2 >= officer.effective_intelligence:
		for first in range(6 if siege else 0, 12, 3):
			for tactic in range(first + 2, first - 1, -1):
				if officer.skill_levels[tactic] == 2:
					result.append(tactic)
					break
	return result
