extends RefCounted
## On water the ship chooses the tactic; a healthy officer leads it.

const Geometry = preload("res://core/sim/army_geometry.gd")
const Weapon = preload("res://core/rules/weapon_tactics.gd")
const TacticAvailability = preload("res://core/rules/tactic_availability.gd")

const CUTTER_VOLLEY := 31
const SHIP_VOLLEY := 32
const RAMMING := 33
const BOARDING := 34


static func on_water(terrain: RefCounted, army: GameState.Army) -> bool:
	var cell := army.position / 5
	return terrain.terrain_groups[cell.y * terrain.width + cell.x] == 4 and (army.military_flags & 3) == 0


static func select_tactic(terrain: RefCounted, army: GameState.Army, target: RefCounted) -> int:
	var ship := army.ship if army.ship >= 0 else 20
	match ship:
		20:
			return CUTTER_VOLLEY
		21:
			return RAMMING if _can_ram(terrain, army, target) else -1
		22:
			return SHIP_VOLLEY
		23:
			return BOARDING if _can_ram(terrain, army, target) else SHIP_VOLLEY
	return -1


static func resolve(state: GameState, terrain: RefCounted, army: GameState.Army, target: RefCounted, base_losses: int) -> Dictionary:
	var ready: Array[int] = []
	for id: int in army.officers:
		var officer: GameState.Person = state.persons[id]
		if officer.timer_days < 1 and officer.health < 1:
			ready.append(id)
	if ready.is_empty() or state.rng.randi_range(0, 99) >= 10:
		return {"error": OK, "losses": 0, "actions": []}
	var tactic := select_tactic(terrain, army, target)
	if tactic < 0:
		return {"error": OK, "losses": 0, "actions": []}
	var officer := ready[state.rng.randi_range(0, ready.size() - 1)]
	if state.companion_tactic_naval_training and not _trained_for_ship(state, state.persons[officer], army.ship) \
			and state.rng.randi_range(0, 1) == 0:
		return {"error": OK, "losses": 0, "actions": []}
	return Weapon.resolve(state, army, target, [officer], base_losses, tactic)


static func _trained_for_ship(state: GameState, person: GameState.Person, ship: int) -> bool:
	if ship not in [21, 22, 23]:
		return true
	var levels := TacticAvailability.levels(state, person)
	return levels[14] > 0 or (ship < 23 and levels[ship - 9] > 0)


static func _can_ram(terrain: RefCounted, army: GameState.Army, target: RefCounted) -> bool:
	return (target is GameState.Army and on_water(terrain, target)
		and Geometry.subcell_rect(army, terrain).grow(5).intersects(Geometry.subcell_rect(target, terrain)))
