extends "res://core/commands/transfer_selection.gd"
## The officer, payload and target chosen by the player before dispatch.

const Transport = preload("res://core/commands/troop_transport.gd")
const Paths = preload("res://core/sim/campaign_path.gd")
const TransportFeedback = preload("res://core/rules/battle_feedback.gd")

var soldiers := 0
var route_waypoint := -1


func _init(campaign: GameState, force: int, city: int, map_terrain: RefCounted) -> void:
	super(campaign, force, city, map_terrain)
	var source := state.building(city_id)
	candidates = Transport.officers(state, city_id) if source != null and source.owner == force_id else []
	selected.assign(candidates.slice(0, 1) if candidates.size() == 1 else [])
	destinations = Transport.destinations(state, city_id)
	destination = -1
	single_selection = true


func can_add() -> bool:
	return true


func can_execute() -> bool:
	var source := state.building(city_id)
	return state.is_command_phase() and not selector_open and source != null and source.owner == force_id \
		and not selected.is_empty() and destination in destinations


func order_site_name(location: int) -> PackedByteArray:
	return BuildingNames.full_name(state, state.building(location))


func maximum() -> int:
	return 0 if selected.is_empty() else Transport.limit(state, city_id, selected[0])


func days_to(target: int) -> int:
	return route_to(terrain, target, route_waypoint).get("days", -1)


func route_to(map_terrain: RefCounted, target: int, waypoint: int) -> Dictionary:
	if waypoint >= 0 and not map_terrain.can_plot_waypoint(city_id, target, waypoint):
		return {"error": ERR_INVALID_PARAMETER}
	var definitions := Definitions.new(state.scenario_id, state)
	return Paths.new(map_terrain).building_travel_days(state, city_id, target,
		definitions.formation_parameter(Transport.LAND_FORMATION, "speed"),
		definitions.formation_parameter(Transport.SHIP_FORMATION, "speed"), waypoint)


func prepare_transport(allow_retreat: bool) -> Dictionary:
	if not can_execute() or soldiers <= 0 or soldiers > maximum():
		return {"error": ERR_UNAVAILABLE}
	var simulation := state.begin_simulation()
	var candidate := simulation.candidate
	if candidate == null:
		return {"error": ERR_INVALID_DATA}
	var result := Transport.dispatch(candidate, city_id, destination, selected[0], soldiers, allow_retreat, 0)
	if result["error"] != OK:
		return result
	var army: GameState.Army = candidate.armies[result["army"]]
	army.route_waypoint = route_waypoint
	var speech := TransportFeedback.transport_departure(candidate, army)
	return {"error": OK, "before": simulation.before, "after": candidate.to_snapshot(), "events": [speech], "buildings": [city_id]}
