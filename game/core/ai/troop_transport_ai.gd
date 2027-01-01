extends RefCounted
## AI garrison stock balancing, including the Companion's frontier deployment.

const Transport = preload("res://core/commands/troop_transport.gd")
const Frontier = preload("res://core/ai/frontier.gd")
const Paths = preload("res://core/sim/campaign_path.gd")
const BuildingTypes = preload("res://core/sim/path_costs.gd")
const AttackStrategy = preload("res://core/ai/attack_strategy.gd")
const Threat = preload("res://core/sim/army_threat.gd")
const FRONTIER_RESERVES := {0: 40000, 1: 5000, 2: 30000, 3: 10000, 5: 15000, 6: 15000}
const FRONTIER_MIN_SURPLUS := 5888
const FRONTIER_MIN_SHORTAGE := 5000
const PRIORITY_SHORTAGE := 6024
enum Danger { SAFE = 0, COMPUTER = 2, PLAYER = 3, EMPTY = 4, TRIBAL = 5 }


static func run_turn(state: GameState, terrain: RefCounted, force_id: int) -> Dictionary:
	var balance := _estimated_stock(state, force_id)
	if state.companion_player_frontier_transport:
		return _deploy_to_frontier(state, terrain, force_id, balance)
	var senders: Array[int] = []
	var receivers: Array[int] = []
	for location: int in balance:
		var site := state.building(location)
		var border := Frontier.shares_border_with_ordinary_territory(state, force_id, location)
		if border:
			balance[location] -= int(FRONTIER_RESERVES.get(BuildingTypes.BUILDING_CLASSES[site.building_type], 0))
		if balance[location] <= 0:
			continue
		if border:
			receivers.append(location)
		elif site is GameState.City and balance[location] >= 10000 and site.morale > 69 and not Transport.officers(state, location).is_empty():
			senders.append(location)
	senders.sort_custom(func(a: int, b: int) -> bool: return balance[a] > balance[b] if balance[a] != balance[b] else a < b)
	var events: Array[Dictionary] = []
	var paths := Paths.new(terrain)
	for source: int in senders:
		var people := Transport.officers(state, source)
		people.sort_custom(func(a: int, b: int) -> bool: return _abilities(state.persons[a]) < _abilities(state.persons[b]))
		for target: int in receivers:
			var route := paths.between_buildings(state, source, target)
			if route["error"] != OK:
				return route
			if not route["reached"] or not _safe_route(state, terrain, force_id, route["cells"]):
				continue
			var count := mini(10000, Transport.limit(state, source, people[0]))
			var launched := Transport.dispatch(state, source, target, people[0], count, true, 0)
			if launched["error"] != OK:
				return launched
			events.append({"type": "troop_transport", "army": launched["army"], "source": source, "destination": target, "soldiers": count})
			break
	return {"error": OK, "events": events}


static func _estimated_stock(state: GameState, force_id: int) -> Dictionary:
	var force: GameState.Force = state.forces[force_id]
	var balance := {}
	for location in range(250):
		if not Transport.can_receive(state, force_id, location):
			continue
		var site := state.building(location)
		balance[location] = site.soldiers + site.secondary_soldiers / 2
	for army: GameState.Army in state.armies.values():
		if (army.military_flags & 2) != 0 or state.forces[army.owner].parent_force != force.parent_force:
			continue
		if state.companion_player_frontier_transport and (army.military_status == 0 or (army.military_flags & 1) != 0):
			continue
		var order := 52 if army.military_status in [4, 7] else army.order_type
		if order in range(40, 44):
			continue
		var location := army.target_building if order == Transport.ORDER else army.source_city
		var soldiers := army.soldiers + army.secondary_soldiers
		if balance.has(location):
			balance[location] += soldiers if order == Transport.ORDER else soldiers / 2
	return balance


static func _deploy_to_frontier(state: GameState, terrain: RefCounted, force_id: int, stock: Dictionary) -> Dictionary:
	var force: GameState.Force = state.forces[force_id]
	var realm: GameState.Force = state.forces[force.parent_force]
	if force.id != realm.id:
		if realm.id != state.player_force and (realm.relation_flags & 1) == 0:
			return {"error": OK, "events": []}
		for subordinate: GameState.Force in state.forces.values():
			if subordinate.parent_force == realm.id and subordinate.id < force.id and subordinate.id != realm.id:
				return {"error": OK, "events": []}
	var districts := {}
	for site: RefCounted in state.cities.values() + state.facilities.values():
		if site.military_status == 0 or site.under_construction or not BuildingTypes.is_garrison_type(site.building_type):
			continue
		var parent := _district(site)
		if not districts.has(parent):
			districts[parent] = []
		districts[parent].append(site.id if site is GameState.City else site.id + 50)
	var paths := Paths.new(terrain)
	var receivers: Array[int] = []
	var senders: Array[int] = []
	var balance := {}
	var sender_rank := {}
	var empty_fronts := {}
	for location: int in stock:
		var site := state.building(location)
		var border := Frontier.is_frontier(state, realm.id, location) or Frontier.is_ordinary_frontline(state, realm.id, location)
		var survey := _frontier_balance(state, paths, realm, districts, location, int(stock[location]), border)
		if survey["error"] != OK:
			return survey
		var amount: int = survey["balance"]
		balance[location] = amount
		if amount < -FRONTIER_MIN_SHORTAGE:
			receivers.append(location)
		elif amount > FRONTIER_MIN_SURPLUS and site.military_status == 1 and (site.military_flags & 0x400000) == 0 \
				and site.owner != state.player_force and (state.forces[site.owner].relation_flags & 1) == 0 \
				and site.morale > 69 and not Transport.officers(state, location).is_empty() \
				and _attacking_soldiers(state, realm.id, location) < 8192:
			var by_empty_city: bool = survey["empty"]
			senders.append(location)
			empty_fronts[location] = by_empty_city
			sender_rank[location] = amount + (1000000 if not border else (0 if by_empty_city else 500000))
	senders.sort_custom(func(a: int, b: int) -> bool: return sender_rank[a] > sender_rank[b] if sender_rank[a] != sender_rank[b] else a < b)
	var events: Array[Dictionary] = []
	for source: int in senders:
		if receivers.is_empty() or events.size() >= 25:
			break
		var parent := _district(state.building(source))
		var neighbors := CampaignLoader.strategic_neighbors(state, parent)
		var priorities := {}
		for target: int in receivers:
			var target_district := _district(state.building(target))
			var near := target_district == parent or target_district in neighbors
			var priority := 0 if balance[target] <= -PRIORITY_SHORTAGE else 2
			priorities[target] = priority + int(not near)
		receivers.sort_custom(func(a: int, b: int) -> bool:
			if priorities[a] != priorities[b]:
				return priorities[a] < priorities[b]
			return balance[a] < balance[b] if balance[a] != balance[b] else a < b)
		var people := Transport.officers(state, source)
		people.sort_custom(func(a: int, b: int) -> bool: return _abilities(state.persons[a]) < _abilities(state.persons[b]))
		for target: int in receivers:
			if empty_fronts[source] and balance[target] > -PRIORITY_SHORTAGE:
				break
			var route := paths.between_buildings(state, source, target)
			if route["error"] != OK:
				return route
			if not route["reached"] or not _frontier_convoy_route(state, terrain, realm, route["cells"]):
				continue
			var count := mini(int(balance[source]), maxi(10000, -int(balance[target])))
			count = mini(count, Transport.limit(state, source, people[0]))
			var launched := Transport.dispatch(state, source, target, people[0], count, true, 0)
			if launched["error"] != OK:
				return launched
			events.append({"type": "troop_transport", "army": launched["army"], "source": source, "destination": target, "soldiers": count})
			balance[target] += count
			if balance[target] >= -FRONTIER_MIN_SHORTAGE:
				receivers.erase(target)
			break
	return {"error": OK, "events": events}


static func _frontier_balance(state: GameState, paths: RefCounted, realm: GameState.Force, districts: Dictionary,
		location: int, expected: int, border: bool) -> Dictionary:
	var site := state.building(location)
	var quota := 1
	if not border:
		if site is GameState.City:
			quota = 5000 if site.owner == state.player_force or (state.forces[site.owner].relation_flags & 1) != 0 else 10000
		return {"error": OK, "balance": _surplus(site, expected, quota), "empty": false}
	var district := _district(site)
	var nearby: Array = [district]
	nearby.append_array(CampaignLoader.strategic_neighbors(state, district))
	var friendly_city := nearby.any(func(id: int) -> bool: return state.cities.has(id) and Transport.can_receive(state, realm.id, id))
	var player_border := false
	var computer_border := false
	var empty_border := false
	var tribal_border := false
	quota = 0
	if friendly_city:
		quota = 10000 if BuildingTypes.BUILDING_CLASSES[site.building_type] in [0, 2] else 5000
		for id: int in nearby:
			for target: int in districts.get(id, []):
				if target == location:
					continue
				var neighbor := state.building(target)
				var danger := _danger(state, realm, neighbor.owner)
				if danger == Danger.SAFE or (danger == Danger.COMPUTER and (neighbor.soldiers < 5000 or player_border or computer_border)):
					continue
				if danger == Danger.EMPTY and (target >= 50 or player_border or computer_border or tribal_border or empty_border):
					continue
				var route: Dictionary = paths.between_buildings(state, location, target)
				if route["error"] != OK:
					return route
				if not route["reached"]:
					continue
				var cells: PackedInt32Array = route["cells"]
				var reach := _remaining_danger(state, paths.terrain, realm, location, target, danger, cells)
				if reach <= 0:
					continue
				match danger:
					Danger.EMPTY: empty_border = true
					Danger.TRIBAL: tribal_border = true
					_:
						if danger == Danger.PLAYER and reach > 1:
							player_border = true
							quota += maxi(0, 90 - maxi(20, cells.size())) * neighbor.soldiers / 60
						else:
							computer_border = true
	var maximum := GameState.garrison_capacity(site) * 15 / 16
	quota = mini(quota, maximum)
	var amount := _surplus(site, expected, quota)
	if expected > maximum and (player_border or computer_border):
		amount = 0
	elif player_border:
		amount = mini(expected - quota, -FRONTIER_MIN_SHORTAGE) - 1023
	elif computer_border:
		amount = -(FRONTIER_MIN_SHORTAGE + ((int(state.rng.randi()) * site.id) & 1023))
	elif tribal_border:
		amount = maxi(0, _surplus(site, expected, 50000))
	elif empty_border:
		amount = _surplus(site, expected, 20000)
	return {"error": OK, "balance": amount, "empty": empty_border}


static func _remaining_danger(state: GameState, terrain: RefCounted, realm: GameState.Force, source: int,
		target: int, danger: Danger, cells: PackedInt32Array) -> int:
	var remaining := int(danger)
	var previous := -1
	for square: int in cells:
		var via: int = terrain.building_at(state, square)
		if via == target:
			break
		if via < 0 or via == previous or via == source:
			continue
		previous = via
		var site := state.building(via)
		if site.under_construction:
			continue
		if BuildingTypes.is_obstacle_type(site.building_type):
			remaining -= 1
		elif Transport.can_receive(state, realm.id, via):
			return 0
		elif danger < Danger.EMPTY:
			if cells.size() < 24:
				break
			remaining -= 1
			var neighbor := state.building(target)
			if site.soldiers >= 8000 and AttackStrategy.may_attack_garrison(state, site.owner, neighbor.owner):
				remaining -= 1
		if remaining <= 0:
			break
	return remaining


static func _frontier_convoy_route(state: GameState, terrain: RefCounted, realm: GameState.Force, cells: PackedInt32Array) -> bool:
	for square: int in cells:
		var location: int = terrain.region_location(square)
		var site := state.building(location)
		if site == null or site.military_status == 0 or site.under_construction or site is GameState.City:
			continue
		var obstacle := BuildingTypes.is_obstacle_type(site.building_type)
		if not obstacle and not AttackStrategy.may_attack_garrison(state, realm.id, site.owner):
			continue
		if not obstacle and (site.owner == state.player_force or (state.forces[site.owner].relation_flags & 1) != 0):
			return false
		var cell := Vector2i(square % terrain.width, square / terrain.width)
		if site.cell_rect.grow(1 if obstacle else 3).has_point(cell):
			return false
	return true


static func _attacking_soldiers(state: GameState, owner: int, target: int) -> int:
	var count := 0
	for unit: GameState.Army in state.armies.values():
		if unit.military_status in [0, 4, 7] or (unit.military_flags & 3) != 0 or unit.order_type != 38:
			continue
		if (unit.combat_target == target or unit.target_building == target) and Threat.enemy(state, unit.owner, owner)["value"]:
			count += unit.soldiers
	return count


static func _danger(state: GameState, realm: GameState.Force, owner: int) -> Danger:
	if owner < 0:
		return Danger.EMPTY
	var other: GameState.Force = state.forces[state.forces[owner].parent_force]
	if other.id == realm.id:
		return Danger.SAFE
	if (other.relation_flags & 4) != 0:
		return Danger.TRIBAL
	if other.id == state.player_force or (other.relation_flags & 1) != 0:
		return Danger.PLAYER
	if realm.relations[other.id] > 70 or (state.scenario_countdown > 7 and (realm.relation_flags & 0x30) != 0 and (other.relation_flags & 0x30) != 0):
		return Danger.SAFE
	return Danger.COMPUTER


static func _district(site: RefCounted) -> int:
	return site.id if site is GameState.City else site.city


static func _surplus(site: RefCounted, expected: int, quota: int) -> int:
	return expected - quota if expected <= quota else maxi(0, site.soldiers - quota)


static func _safe_route(state: GameState, terrain: RefCounted, owner: int, cells: PackedInt32Array) -> bool:
	for square: int in cells:
		var location: int = terrain.building_at(state, square)
		if location >= 0 and not Transport.can_receive(state, owner, location):
			return false
	return true


static func _abilities(person: GameState.Person) -> int:
	return person.effective_leadership + person.effective_strength + person.effective_intelligence + person.effective_politics
