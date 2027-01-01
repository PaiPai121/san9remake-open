extends RefCounted
## Shared battlefield effects of the fixed historical battles.

const Feedback = preload("res://core/rules/battle_feedback.gd")
const Reputation = preload("res://core/rules/reputation.gd")
const Engagement = preload("res://core/sim/engagement.gd")
const Orders = preload("res://core/commands/army_order.gd")
const BuildingTypes = preload("res://core/sim/path_costs.gd")
const Weapon = preload("res://core/rules/weapon_tactics.gd")
const Dialogue = preload("res://core/sim/scripted_dialogue.gd")


static func lose_troops(state: GameState, terrain: CampaignTerrain, garrisons: Array[int], armies: Array[int]) -> Error:
	for id: int in garrisons:
		var site := state.building(id)
		site.soldiers -= int(site.soldiers) * 90 / 100
	for id: int in armies:
		var army: GameState.Army = state.armies[id]
		army.soldiers -= army.soldiers * 90 / 100
		var home := state.building(army.source_city)
		if army.order_type in range(38, 53) and is_garrison(home) and realm(state, home.owner) == realm(state, army.owner):
			var error := Orders.assign_return(state, id, terrain)
			if error != OK:
				return error
		else:
			var cleared := Engagement.prepare_clear(state, terrain, id)
			if cleared["error"] != OK:
				return cleared["error"]
			Engagement.apply(state, cleared)
			army.combat_target = -1
	return OK


static func reward_victory(state: GameState, victor: GameState.Force, defeated: GameState.Force) -> int:
	victor.base_reputation = mini(1000, victor.base_reputation + 50)
	defeated.base_reputation = maxi(0, defeated.base_reputation - 15)
	victor.reputation = Reputation.calculate(state, victor.id)
	defeated.reputation = Reputation.calculate(state, defeated.id)
	var subordinates := 0
	for officer: GameState.Person in state.persons.values():
		if officer.status in [1, 2, 3] and realm(state, state.person_force(officer.id)) == victor:
			officer.force_affinity[victor.id] = mini(255, officer.force_affinity[victor.id] + 15)
			subordinates += 1
	return subordinates


static func realm(state: GameState, force_id: int) -> GameState.Force:
	var force: GameState.Force = state.forces.get(force_id)
	return state.forces.get(force.parent_force) if force != null else null


static func is_garrison(site: RefCounted) -> bool:
	return site != null and site.military_status != 0 and not site.under_construction and BuildingTypes.is_garrison_type(site.building_type)


static func is_field_unit(army: GameState.Army) -> bool:
	return army.military_status != 0 and (army.military_flags & 3) == 0


static func realm_military(state: GameState, force_id: int) -> Array[RefCounted]:
	var military: Array[RefCounted] = []
	var court: GameState.Force = state.forces.get(force_id)
	if court == null:
		return military
	for unit: GameState.Army in state.armies.values():
		var order := 52 if unit.military_status in [4, 7] else unit.order_type
		if is_field_unit(unit) and order in range(38, 53) and realm(state, unit.owner) == court:
			military.append(unit)
	for site: RefCounted in state.cities.values() + state.facilities.values():
		if is_garrison(site) and realm(state, site.owner) == court:
			military.append(site)
	return military


static func adjust_morale(military: Array[RefCounted], amount: int) -> void:
	for unit: RefCounted in military:
		unit.morale = clampi(unit.morale + amount, 0, 100)


static func three_relic_bonus(state: GameState, first_message: int, yu_ji: int, ruler: int) -> Array:
	if not (state.xuzhou_mirror_seen and state.yuan_shu_jade_seen and state.lu_bu_bronze_bird_seen):
		return []
	maximize_readiness(state, state.player_force)
	return [[first_message, yu_ji, -1], [first_message + 1, ruler], [first_message + 2, yu_ji, -1],
		[first_message + 3, ruler], [first_message + 4, yu_ji, -1], [first_message + 5], [first_message + 6],
		[first_message + 7, ruler], [first_message + 8, yu_ji, -1], [first_message + 9, ruler]]


static func maximize_readiness(state: GameState, force: int) -> void:
	var court := realm(state, force)
	for officer: GameState.Person in state.persons.values():
		if officer.status in [0, 1, 2, 3] and realm(state, state.person_force(officer.id)) == court:
			officer.proficiency.fill(1000)
	adjust_morale(realm_military(state, court.id), 100)


static func sun_relic_bonus(state: GameState, first_message: int) -> Array:
	if not (state.red_cliffs_censer_seen and state.hefei_lamp_seen and state.xiangyang_jade_seen):
		return []
	const SUN_QUAN := 349
	const GUAN_LU := 680
	return [[first_message, GUAN_LU, -1], [first_message + 1, SUN_QUAN], [first_message + 2, GUAN_LU, -1],
		[first_message + 3, GUAN_LU, -1], [first_message + 4], [first_message + 5], [first_message + 6, SUN_QUAN],
		[first_message + 7, GUAN_LU, -1]]


static func shu_relic_bonus(state: GameState, first_message: int) -> Array:
	if not (state.shu_abacus_seen and state.shu_ox_lamp_seen and state.shu_beast_inkstone_seen):
		return []
	const ZHUGE_LIANG := 278
	const ZUO_CI := 682
	maximize_readiness(state, state.player_force)
	return [[first_message, ZUO_CI, -1], [first_message + 1, ZHUGE_LIANG], [first_message + 2, ZUO_CI, -1],
		[first_message + 3, ZUO_CI, -1], [first_message + 4], [first_message + 5], [first_message + 6, ZHUGE_LIANG],
		[first_message + 7, ZUO_CI, -1]]


static func army_near(state: GameState, terrain: RefCounted, owner: int, location: int, distance: int) -> bool:
	var cell: Vector2i = terrain.building_rect(state, location).get_center() / 5
	return realm_military(state, owner).any(func(unit: RefCounted) -> bool:
		return unit is GameState.Army and int((unit.position / 5).distance_to(cell)) <= distance)


static func scripted_tactic_targets(state: GameState, force: int) -> Array[RefCounted]:
	var court := realm(state, force)
	if court == null:
		return []
	return realm_military(state, court.id).filter(func(unit: RefCounted) -> bool: return unit.owner == force)


static func insert_disorder(state: GameState, scene: Dictionary, after_lines: int,
		source: int, target: int, days: int) -> void:
	if days < 0:
		var officer: GameState.Person = state.persons[source]
		days = mini(10, Weapon.ability_power(officer.effective_intelligence) / 20 + (officer.proficiency[7] + 100) / 250 + 1) + 1
	var source_force := state.person_force(source)
	var feedback: Array[Dictionary] = []
	for unit in scripted_tactic_targets(state, target):
		feedback.append_array(apply_disorder(state, unit, source_force, days))
	Dialogue.insert_feedback(scene, after_lines, feedback)


static func apply_disorder(state: GameState, unit: RefCounted, source_force: int, days: int) -> Array[Dictionary]:
	if unit.military_status in [0, 6]:
		return []
	unit.military_status = 6
	unit.status_days = maxi(unit.status_days, days)
	return Feedback.confusion_feedback(state, unit, source_force)


static func square(army: GameState.Army, terrain: CampaignTerrain) -> int:
	var cell := army.position / 5
	return cell.y * terrain.width + cell.x


static func dialog(id: int, sound := "", atoms: Dictionary = {}) -> Dictionary:
	var raw := Feedback._colored_source_text(id).hex_encode().replace("028c3162", "1b5b3162").hex_decode()
	return {"type": "dialog", "text": Feedback._render_bytes(raw, atoms, []), "sound_path": sound}
