extends RefCounted
## March and attack orders issued to an existing field army, with the policy
## choices held locally until the army receives the order.

const Order := preload("res://core/commands/army_order.gd")
const Path := preload("res://core/sim/campaign_path.gd")
const Definitions := preload("res://core/data/army_definitions.gd")
const Feedback := preload("res://core/rules/sortie_feedback.gd")
const BattleFeedback := preload("res://core/rules/battle_feedback.gd")
const SortieSelection := preload("res://core/commands/sortie_selection.gd")
const BuildingTypes := preload("res://core/sim/path_costs.gd")
const TroopTransport := preload("res://core/commands/troop_transport.gd")
const TEXT := "res://imported/field_order/art.json"
const POLICY_MASK := 0xf000
const ATTACK := 38
const ADVANCE := 39
const TRANSPORT := TroopTransport.ORDER

var state: GameState
var army_id: int
var force_id: int
var compact_retreat: bool
var order_type := ADVANCE
var route_waypoint := -1
var attack_nearby: bool
var allow_retreat: bool
var pursue: bool
var attack_after: bool
var departure_delay: int


func _init(campaign: GameState, id: int) -> void:
	state = campaign
	army_id = id
	var army: GameState.Army = state.armies[army_id]
	force_id = army.owner
	route_waypoint = army.route_waypoint
	compact_retreat = (army.military_flags & 0x100000) != 0
	if army.order_type == TRANSPORT:
		order_type = TRANSPORT
	attack_nearby = (army.military_flags & 0x1000) != 0
	allow_retreat = (army.military_flags & 0x2000) != 0
	pursue = (army.military_flags & 0x4000) != 0
	attack_after = (army.military_flags & 0x8000) != 0
	departure_delay = army.movement_delay


static func can_select(state: GameState, army: GameState.Army) -> bool:
	return army != null and army.owner == state.player_force and army.military_status != 0 and (army.military_flags & 8) != 0 \
		and (army.order_type == TRANSPORT or (army.military_flags & 0x200000) == 0)


func available() -> bool:
	var army: GameState.Army = state.armies.get(army_id)
	return can_select(state, army) and state.is_command_phase() and army.military_status not in [4, 5, 6, 7] and (army.military_flags & (3 | 0x10000)) == 0 and not army.officers.is_empty()


func city_targets() -> Array[int]:
	var result: Array[int] = []
	for city: GameState.City in state.cities.values():
		if can_target_building(city.id):
			result.append(city.id)
	result.sort()
	return result


func facility_targets() -> Array[int]:
	var result: Array[int] = []
	for facility: GameState.Facility in state.facilities.values():
		if can_target_building(facility.id + 50):
			result.append(facility.id + 50)
	result.sort()
	return result


func army_targets() -> Array[int]:
	if order_type != ATTACK:
		return []
	return SortieSelection.hostile_army_targets(state, force_id).filter(func(id: int) -> bool:
		var target: GameState.Army = state.armies[id]
		return (target.military_flags & 0x300000) == 0 and not target.officers.is_empty())


func can_target_building(id: int) -> bool:
	var site := state.building(id)
	if site == null or site.military_status == 0 or site.under_construction:
		return false
	if order_type == TRANSPORT:
		return TroopTransport.can_receive(state, force_id, id)
	if order_type == ADVANCE:
		return site.owner == force_id and Order.can_advance_to(state, force_id, site)
	if site is GameState.Facility and BuildingTypes.is_obstacle_type(site.building_type):
		return true
	if not BuildingTypes.is_garrison_type(site.building_type) or Order.can_advance_to(state, force_id, site):
		return false
	return state.forces.has(site.owner) or BuildingTypes.is_unoccupied_garrison(site)


func heading(template: PackedByteArray, suffix: PackedByteArray) -> PackedByteArray:
	var army: GameState.Army = state.armies[army_id]
	var commander: GameState.Person = state.persons[army.officers[0]]
	var marker := template.find(37)
	return template.slice(0, marker) + commander.surname_code + commander.given_name_code + suffix + template.slice(marker + 2)


func travel_days(terrain: RefCounted, target_id: int) -> Dictionary:
	if not _qualifies(target_id):
		return {"error": ERR_INVALID_PARAMETER}
	return route_to(terrain, target_id, route_waypoint)


func construction_route(terrain: RefCounted) -> Dictionary:
	var army: GameState.Army = state.armies[army_id]
	var cell := army.construction_cell
	if cell == Vector2i(-1, -1):
		return {"error": ERR_UNAVAILABLE}
	var route := Path.new(terrain).army_to_square(state, army_id, cell.y * terrain.width + cell.x, army.route_waypoint)
	if route["error"] != OK or not route["reached"]:
		return {"error": ERR_UNAVAILABLE}
	return {"error": OK, "cells": route["cells"].slice(1, -1), "waypoint": army.route_waypoint}


func route_to(terrain: RefCounted, target_id: int, waypoint: int) -> Dictionary:
	if waypoint >= 0 and not terrain.can_plot_waypoint(army_id, target_id, waypoint):
		return {"error": ERR_INVALID_PARAMETER}
	var army: GameState.Army = state.armies[army_id]
	var definitions := Definitions.new(state.scenario_id, state)
	var land_result := definitions.execution_metric(army.formation, army.ship, army.military_status, order_type, false)
	var water_result := definitions.execution_metric(army.formation, army.ship, army.military_status, order_type, true)
	if land_result["error"] != OK or water_result["error"] != OK:
		return {"error": ERR_UNAVAILABLE}
	var land := int(land_result["value"])
	var water := int(water_result["value"])
	var path := Path.new(terrain)
	if target_id >= 250:
		return path.army_intercept_travel_days(state, army_id, target_id, land, water, waypoint)
	return path.army_travel_days(state, army_id, target_id, land, water, waypoint)


func set_orders(attack: bool, retreat: bool, pursuit: bool, after_attack: bool, delay: int) -> Error:
	if delay != departure_delay:
		return ERR_INVALID_PARAMETER
	attack_nearby = attack
	allow_retreat = retreat
	pursue = pursuit
	attack_after = after_attack
	return OK


func changes_order(target_id: int, attack: bool, retreat: bool, pursuit: bool, after_attack: bool) -> bool:
	var army: GameState.Army = state.armies[army_id]
	return not _same_target(army, target_id) or army.route_waypoint != route_waypoint \
		or (army.military_flags & POLICY_MASK) != _policy(attack, retreat, pursuit, after_attack)


func prepare(terrain: RefCounted, target_id: int) -> Dictionary:
	if not available() or not _qualifies(target_id):
		return {"error": ERR_UNAVAILABLE}
	var army: GameState.Army = state.armies[army_id]
	var same_target := _same_target(army, target_id)
	if not changes_order(target_id, attack_nearby, allow_retreat, pursue, attack_after):
		return {"error": ERR_ALREADY_IN_USE}
	var simulation := state.begin_simulation()
	var candidate := simulation.candidate
	var result: Error
	if order_type == TRANSPORT:
		result = Order.redirect_transport(candidate, candidate.armies[army_id], target_id, terrain)
	elif order_type == ADVANCE:
		result = Order.assign_friendly_advance(candidate, army_id, target_id, army.movement_delay, terrain)
	elif target_id >= 250:
		result = Order.assign_intercept(candidate, army_id, target_id, terrain)
	else:
		result = Order.assign_building_attack(candidate, army_id, target_id, terrain)
	if result != OK:
		return {"error": result}
	var ordered: GameState.Army = candidate.armies[army_id]
	ordered.military_flags = (ordered.military_flags & ~POLICY_MASK) | _policy(attack_nearby, allow_retreat, pursue, attack_after)
	ordered.military_flags |= 0x10000
	if same_target and order_type != TRANSPORT and route_waypoint == army.route_waypoint:
		ordered.waypoint = army.waypoint
	ordered.route_waypoint = route_waypoint
	var speaker: GameState.Person = candidate.persons[army.officers[0]]
	var ruler: GameState.Person = candidate.persons[candidate.forces[army.owner].ruler]
	var senior := Feedback.senior_relative(speaker, ruler)
	var message_id := _message_id(speaker, senior, same_target)
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(TEXT))
	var line_set := "retreat_lines"
	if not same_target:
		if order_type == TRANSPORT:
			line_set = "transport_lines"
		elif order_type == ATTACK:
			line_set = "attack_lines"
	var lines: Array = data[line_set][str(message_id)]
	var raw := String(lines[candidate.rng.randi_range(0, lines.size() - 1)]).hex_decode()
	var site := candidate.building(target_id)
	var military_name := PackedByteArray()
	if order_type == ATTACK and not same_target:
		if target_id >= 250:
			var target: GameState.Army = candidate.armies[target_id]
			military_name = BattleFeedback._unit_name(BattleFeedback._officer_name(candidate.persons[target.officers[0]]))
		else:
			military_name = BattleFeedback._person_name(site.name_code)
	var line := Feedback.render_template(speaker, raw, site, military_name)
	if line.is_empty():
		return {"error": ERR_FILE_CORRUPT}
	return {"error": OK, "before": simulation.before, "after": candidate.to_snapshot(),
		"events": [{"type": "sortie_speech", "speaker": speaker.id, "force": army.owner, "sound_id": 19, "text": line}]}


func _message_id(speaker: GameState.Person, senior: bool, same_target: bool) -> int:
	if same_target:
		return 0x16f8 if speaker.status == 0 else (0x16f9 if senior else 0x16fc)
	if order_type == TRANSPORT:
		return 0x16ca if speaker.status == 0 else (0x16cb if senior else 0x16ce)
	if order_type == ATTACK:
		if speaker.status == 0 or senior:
			return (0x16d0 if speaker.female else 0x16d2) + int(speaker.status != 0)
		return 0x16d4
	if speaker.status == 0:
		return 0x16dc if compact_retreat else (0x16d6 if speaker.female else 0x16d8)
	if senior:
		return (0x16dd if speaker.female else 0x16df) if compact_retreat else (0x16d7 if speaker.female else 0x16d9)
	return 0x16e0 if compact_retreat else 0x16da


func _same_target(army: GameState.Army, target_id: int) -> bool:
	return army.order_type == order_type and (army.target_army if target_id >= 250 else army.target_building) == target_id


func _qualifies(target_id: int) -> bool:
	return target_id in army_targets() if target_id >= 250 else can_target_building(target_id)


static func _policy(attack: bool, retreat: bool, pursuit: bool, after_attack: bool) -> int:
	return (int(attack) << 12) | (int(retreat) << 13) | (int(pursuit) << 14) | (int(after_attack) << 15)
