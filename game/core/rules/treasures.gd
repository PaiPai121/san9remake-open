extends RefCounted
## Original possessions and their strongest bonus for each ability.

const SEAL := 79
const ABILITIES := ["effective_leadership", "effective_strength", "effective_intelligence", "effective_politics"]


static func held_by(state: GameState, owner: int) -> Array[GameState.Treasure]:
	var owned: Array[GameState.Treasure] = []
	for item: GameState.Treasure in state.treasures.values():
		if item.owner == owner:
			owned.append(item)
	return owned


static func hidden_at(state: GameState, site: int) -> Array[GameState.Treasure]:
	var found: Array[GameState.Treasure] = []
	for item: GameState.Treasure in state.treasures.values():
		if item.owner == -1 and item.site == site:
			found.append(item)
	return found


static func has_mount(state: GameState, owner: int) -> bool:
	for item: GameState.Treasure in state.treasures.values():
		if item.owner == owner and item.mount:
			return true
	return false


static func give(state: GameState, item: GameState.Treasure, receiver_id: int) -> void:
	if receiver_id == item.owner:
		return
	var old_owner: GameState.Person = state.persons.get(item.owner)
	var receiver: GameState.Person = state.persons[receiver_id]
	var receiver_bonus := _best_bonus(state, receiver.id, item.attribute)
	var previous_bonus := _best_bonus(state, item.owner, item.attribute) if old_owner != null else 0
	item.owner = receiver.id
	receiver.item_count += 1
	if old_owner != null:
		old_owner.item_count -= 1
	if item.attribute >= 0:
		var ability: String = ABILITIES[item.attribute]
		receiver.set(ability, receiver.get(ability) + _best_bonus(state, receiver.id, item.attribute) - receiver_bonus)
		if old_owner != null:
			old_owner.set(ability, old_owner.get(ability) + _best_bonus(state, old_owner.id, item.attribute) - previous_bonus)
	if item.id == SEAL:
		state.seal_holder = receiver.id


static func leave_at(state: GameState, item: GameState.Treasure, site: int) -> void:
	var owner: GameState.Person = state.persons[item.owner]
	var previous_bonus := _best_bonus(state, owner.id, item.attribute)
	item.owner = -1
	item.site = site
	owner.item_count -= 1
	if item.attribute >= 0:
		var ability: String = ABILITIES[item.attribute]
		owner.set(ability, owner.get(ability) + _best_bonus(state, owner.id, item.attribute) - previous_bonus)
	if item.id == SEAL:
		state.seal_holder = -1


static func _best_bonus(state: GameState, owner: int, attribute: int) -> int:
	var bonus := 0
	for item: GameState.Treasure in state.treasures.values():
		if item.owner == owner and item.attribute == attribute:
			bonus = maxi(bonus, item.bonus)
	return bonus
