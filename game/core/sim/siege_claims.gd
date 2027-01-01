extends RefCounted
## Contribution and receiving districts for simultaneous attacks on one garrison.

const Geometry = preload("res://core/sim/army_geometry.gd")


static func target(army: GameState.Army) -> int:
	if army.order_type != 38 or army.military_status in [0, 4, 7] or (army.military_flags & 3) != 0:
		return -1
	return army.combat_target


static func receive(state: GameState, terrain: RefCounted, building: int, breaker: GameState.Army) -> Dictionary:
	var footprint: Rect2i = terrain.building_rect(state, building)
	var entries := {}
	var root_scores := {}
	var districts := {}
	var ids := state.armies.keys()
	ids.sort()
	for id: int in ids:
		var army: GameState.Army = state.armies[id]
		if army.soldiers <= 0 or target(army) != building or not Geometry.subcell_rect(army, terrain).grow(5).intersects(footprint):
			continue
		var district: int = army.owner
		var root: int = state.forces[district].parent_force
		if not entries.has(district):
			var troops: Array[int] = []
			entries[district] = troops
			if not districts.has(root):
				districts[root] = district
		entries[district].append(id)
		root_scores[root] = int(root_scores.get(root, 0)) + army.order_elapsed
	if root_scores.is_empty():
		var occupiers: Array[int] = [breaker.id]
		return {"district": breaker.owner, "armies": occupiers}
	var breaker_root: int = state.forces[breaker.owner].parent_force
	var winner := -1
	var score := -1
	for root: int in root_scores:
		var value: int = root_scores[root]
		if value > score or (value == score and root == breaker_root):
			winner = root
			score = value
	var district: int = winner if entries.has(winner) else districts[winner]
	return {"district": district, "armies": entries[district]}


static func add(army: GameState.Army, points: int) -> void:
	army.order_elapsed = mini(65535, army.order_elapsed + points)


static func transfer(state: GameState, source: GameState.Army) -> Dictionary:
	var points := source.order_elapsed
	if points <= 0 or source.military_status in [4, 7]:
		return {"error": OK, "recipient": -1, "transferred": 0}
	var destination := target(source)
	var recipient := -1
	if destination >= 0 and destination < 250:
		var root: int = state.forces[source.owner].parent_force
		var ids := state.armies.keys()
		ids.sort()
		for id: int in ids:
			var other: GameState.Army = state.armies[id]
			if id == source.id or other.soldiers <= 0 or target(other) != destination:
				continue
			if other.owner == source.owner:
				recipient = id
				break
			if recipient < 0 and state.forces[other.owner].parent_force == root:
				recipient = id
	if recipient >= 0:
		add(state.armies[recipient], points)
	source.order_elapsed = 0
	return {"error": OK, "recipient": recipient, "transferred": points if recipient >= 0 else 0}


static func reset_for(state: GameState, building: int) -> void:
	for army: GameState.Army in state.armies.values():
		if target(army) == building or (army.order_type == 38 and army.target_building == building):
			army.order_elapsed = 0
