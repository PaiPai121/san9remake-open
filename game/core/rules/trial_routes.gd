extends RefCounted
## The branching routes in the original PK stage selector.

const REQUIREMENTS := [
	[[], [0], [1], [2, 4], [3, 5], [6], [7, 8], [9]],
	[[], [10], [11], [12, 14], [13, 15], [16], [17, 18], [19]],
	[[], [20], [21], [22], [23], [24], [25, 26], [27]],
	[[], [28], [29], [30]],
]
const CONNECTORS := [
	[7, 8, 1, 11, 12, 3, 4, 9, 10, 6],
	[7, 8, 1, 11, 12, 3, 4, 9, 10, 6],
	[7, 8, 1, 3, 4, 9, 10, 6],
	[0, 2, 5],
]
const BRANCH_OFFSETS := [0, 10, 20, 28]


static func story_available(story: int, completed_stories: int) -> bool:
	return story in range(3) or (story == 3 and completed_stories & 0b111 == 0b111)


static func stage_available(story: int, stage: int, unlocked_branches: int) -> bool:
	var branches: Array = REQUIREMENTS[story][stage]
	return branches.is_empty() or branches.any(func(branch: int) -> bool: return unlocked_branches & (1 << branch) != 0)


static func visible_connectors(story: int, unlocked_branches: int) -> Array[int]:
	var result: Array[int] = []
	for local_branch in CONNECTORS[story].size():
		if unlocked_branches & (1 << (BRANCH_OFFSETS[story] + local_branch)) != 0:
			result.append(CONNECTORS[story][local_branch])
	return result
