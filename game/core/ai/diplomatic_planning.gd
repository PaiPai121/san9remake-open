extends RefCounted
## Gifts and surrender demands from a court's retained diplomatic ranking.

const Gift := preload("res://core/commands/diplomatic_gift.gd")
const Surrender := preload("res://core/commands/surrender.gd")
const Frontier := preload("res://core/ai/frontier.gd")
const Estimates := preload("res://core/sim/force_estimates.gd")
const Personnel := preload("res://core/commands/personnel_return.gd")
const Covert := preload("res://core/commands/covert_mission.gd")
const Advisor := preload("res://core/rules/advisor_appointment.gd")


static func prepare_ranking(state: GameState, day_index: int) -> void:
	if not state.companion_ai_diplomatic_ranking or (not state.ai_diplomatic_order.is_empty() and day_index % 45 >= 10):
		return
	var scores := {}
	var careers: Dictionary = CampaignLoader.region_reference(state.scenario_id)["officer_careers"]
	for force: GameState.Force in state.forces.values():
		if force.parent_force != force.id:
			continue
		var lineage: int = careers.get(str(force.ruler), {}).get("bloodline", -1)
		var bonus := 200 if lineage == 326 else (100 if lineage in [347, 621] else 0)
		scores[force.id] = force.reputation + bonus
	state.ai_diplomatic_order.assign(scores.keys())
	state.ai_diplomatic_order.sort_custom(func(a: int, b: int) -> bool:
		return scores[a] > scores[b] if scores[a] != scores[b] else a < b)


static func run_turn(state: GameState, terrain: RefCounted, owner: int, gifting: bool) -> Dictionary:
	var idle := {"error": OK, "events": []}
	if not state.companion_ai_diplomatic_ranking:
		return idle
	var force: GameState.Force = state.forces[owner]
	var rank := state.ai_diplomatic_order.find(owner)
	if force.parent_force != owner or (force.relation_flags & 4) != 0 or rank < 0:
		return idle
	var offer := Vector2i.ZERO
	if gifting:
		if (force.relation_flags & 0x40) != 0:
			return idle
		offer = _gift_offer(state, force)
		if offer == Vector2i.ZERO:
			return idle
	elif force.ai_efficiency_reduced:
		return idle
	var neighbors := Frontier.neighboring_realms(state, owner)
	var legal := Gift.receivers(state, owner) if gifting else Surrender.recipients(state, owner)
	var targets := state.ai_diplomatic_order.slice(0, rank) if gifting else state.ai_diplomatic_order.slice(rank + 1)
	if not gifting:
		targets.reverse()
	for id: int in targets:
		if id not in neighbors or id not in legal or not state.forces.has(id):
			continue
		var recipient: GameState.Force = state.forces[id]
		if (recipient.relation_flags & 4) != 0 or not _eligible_relations(force, recipient, gifting):
			continue
		var envoy := _envoy(state, terrain, force, recipient, offer, gifting)
		if envoy != null:
			var city: GameState.City = state.cities[envoy.location]
			if gifting:
				return Gift.start(state, terrain, city, envoy, id, offer.x, offer.y, -1)
			return Surrender.start(state, terrain, city, envoy, id)
		if gifting:
			break  # Look at one target on this work date.
	return idle


static func _gift_offer(state: GameState, force: GameState.Force) -> Vector2i:
	var money := clampi((force.funds - Estimates.wages(state, force.id) - 2000) / 2, 0, Gift.MAX_FUNDS)
	var food := clampi((force.food - Estimates.food(state, force.id) * 3 / 2 - 10000) / 2, 0, Gift.MAX_FOOD)
	if money < Gift.MIN_FUNDS and food < Gift.MIN_FOOD:
		return Vector2i.ZERO
	return Vector2i(money, 0) if money >= food / 10 else Vector2i(0, food)


static func _eligible_relations(sender: GameState.Force, target: GameState.Force, gifting: bool) -> bool:
	var relation: int = sender.relations[target.id]
	if not gifting:
		return relation < 40
	var sending_ally := (sender.relation_flags & 0x30) != 0
	var target_leads := (target.relation_flags & 0x20) != 0
	return (target.relation_flags & 0x40) == 0 and (relation in range(20, 60) or (sending_ally and target_leads))


static func _envoy(state: GameState, terrain: RefCounted, sender: GameState.Force, target: GameState.Force, offer: Vector2i, gifting: bool) -> GameState.Person:
	var ruler: GameState.Person = state.persons[target.ruler]
	var destination := Covert.person_position(state, terrain, ruler)
	var advisor := Advisor.current(state, sender)
	var peek := RandomNumberGenerator.new()
	peek.state = state.rng.state
	var roll := peek.randi_range(0, 99)
	var best: GameState.Person
	var best_chance := -1
	var gift_affinity := Gift.ruler_affinity_penalty(state, sender.id, target.id) if gifting else -1
	for city: GameState.City in state.cities.values():
		if city.owner != sender.id:
			continue
		var origin: Vector2i = terrain.building_rect(state, city.id).get_center()
		if Personnel.days_between(origin, destination) > 255:
			continue
		for id: int in Gift.envoys(state, city):
			var envoy: GameState.Person = state.persons[id]
			if not gifting and envoy.effective_politics not in range(45, 116):
				continue
			var chance := Gift.acceptance_chance(envoy.effective_politics, target.relations[sender.id], offer.x, offer.y, 0, gift_affinity) if gifting \
				else Surrender.acceptance(state, envoy, sender.id, target.id)
			var score := chance
			if advisor != null:
				if target.id == state.player_force:
					score = 50 if gifting else chance
				else:
					var confidence := Advisor.confidence(state, advisor)
					score = 100 if (roll < chance) == (roll < confidence) else 0
			if score >= 33 and (best == null or chance > best_chance or (chance == best_chance and envoy.id < best.id)):
				best = envoy
				best_chance = chance
	return best
