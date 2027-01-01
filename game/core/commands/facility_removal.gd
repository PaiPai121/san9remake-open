extends RefCounted
## Voluntary dismantling and combat demolition. Orders that refer to the site are resolved
## in the same transaction as the removal.

const Orders = preload("res://core/commands/army_order.gd")
const Construction = preload("res://core/commands/construction.gd")
const Return = preload("res://core/commands/personnel_return.gd")
const Covert = preload("res://core/commands/covert_mission.gd")
const Garrison = preload("res://core/sim/garrison_capture.gd")
const Defeat = preload("res://core/sim/army_defeat.gd")
const Coverage = preload("res://core/rules/garrison_coverage.gd")
const Relief = preload("res://core/rules/relief_agreement.gd")
const Text = preload("res://core/rules/battle_feedback.gd")
const Journal = preload("res://core/sim/campaign_journal.gd")
const AVAILABLE := 0x1786


static func qualification(state: GameState, terrain: CampaignTerrain, location: int) -> Dictionary:
	var site := state.building(location) as GameState.Facility
	if site == null or site.owner < 0 or site.owner != state.player_force or site.military_status == 0 \
			or site.building_type not in range(Construction.FIRST_TYPE, Construction.LAST_TYPE + 1):
		return {"message": -1}
	var source := CampaignLoader.region_reference(state.scenario_id)
	var refuge := Garrison.refuge(state, terrain, source, location, site.owner, false)
	if refuge == -1:
		return {"message": 0x17af}
	if site.military_status == 6:
		return {"message": 0x176f}
	var combat_flags := 0x400000 if (site.military_flags & 1) != 0 else 4 | 0x400000
	if (site.military_flags & combat_flags) != 0:
		return {"message": 0x1770}
	return {"message": AVAILABLE, "refuge": refuge}


static func confirmation(state: GameState, site: GameState.Facility) -> PackedByteArray:
	return Text._render_bytes(Text._source_text(0x1787), {0x3d9f: Text.place_name(state, site, 0x3d9f)}, [])


static func prepare(state: GameState, terrain: CampaignTerrain, location: int) -> Dictionary:
	var eligibility := qualification(state, terrain, location)
	if not state.is_command_phase() or eligibility["message"] != AVAILABLE:
		return {"error": ERR_UNAVAILABLE}
	var candidate := GameState.from_snapshot(state.to_snapshot())
	if candidate == null:
		return {"error": ERR_INVALID_DATA}
	var site: GameState.Facility = candidate.building(location)
	var force: GameState.Force = candidate.forces[site.owner]
	var sovereign: GameState.Force = candidate.forces[force.parent_force]
	var ruler: GameState.Person = candidate.persons[sovereign.ruler]
	var refuge: int = eligibility["refuge"]
	if candidate.building(refuge) == null:
		return {"error": ERR_UNAVAILABLE}
	var name := Text.place_name(candidate, site, 0x3d9f)
	var speech := Text._random_officer_line(candidate.rng, 0x15d5 + int(ruler.female), {0x3da8: Text.place_name(candidate, site, 0x3da8)})
	var position := terrain.building_rect(candidate, location).get_center()
	var district: GameState.City = candidate.cities[site.city]
	district.military_population = mini(500000, district.military_population + site.soldiers + site.secondary_soldiers)
	if not site.officers.is_empty():
		var officers: Array[int] = []
		officers.assign(site.officers)
		var sent := Return.to_site(candidate, terrain, refuge, site.cell, officers)
		if sent["error"] != OK:
			return sent
	var released := Defeat.release_prisoners(candidate, terrain, location, position)
	if released != OK:
		return {"error": released}
	site.owner = -1
	var personnel := Garrison.redirect_personnel(candidate, terrain, [location], -1)
	if personnel["error"] != OK:
		return personnel
	for army: GameState.Army in candidate.armies.values():
		var redirected := _redirect_army(candidate, terrain, army, location)
		if redirected != OK:
			return {"error": redirected}
	var notices := remove_site(candidate, site)
	Coverage.refresh(candidate, terrain)
	var report := Text._render_bytes(Text._source_text(0x15d7), {
		0x3d9f: name, 0x1fc7: Text._name("name_inline_prefix", candidate.force_name_bytes(sovereign.id)),
	}, [])
	Journal.facility_removal(candidate, sovereign, site, _type_name(site, terrain))
	notices.push_front(report)
	var snapshot := candidate.to_snapshot()
	if GameState.from_snapshot(snapshot) == null:
		return {"error": ERR_INVALID_DATA}
	return {"error": OK, "state": candidate, "speaker": ruler.id, "speech": speech, "notices": notices}


static func remove_site(state: GameState, site: GameState.Facility) -> Array[PackedByteArray]:
	var location := 50 + site.id
	var notices: Array[PackedByteArray] = []
	for garrison in state.cities.values() + state.facilities.values():
		if garrison.combat_target == location:
			garrison.combat_target = -1
			garrison.military_flags &= ~4
	for court: GameState.Force in state.forces.values():
		if court.relief_target == location:
			var requester: GameState.Force = state.forces[court.relation_link]
			if state.player_force in [court.id, requester.id]:
				notices.append(Text._render_bytes(Text._source_text(0x1ce0), {0x3d9f: Text.place_name(state, site, 0x3d9f),
					0x01da: Text._person_name(state.force_name_bytes(requester.id)),
					0x02da: Text._person_name(state.force_name_bytes(court.id))}, []))
			Relief.clear(court)
		if court.corps_target_site == location:
			court.corps_policy = 0
			court.corps_target_site = -1
	state.facilities.erase(site.id)
	return notices


static func redirect_mission(state: GameState, terrain: RefCounted, army: GameState.Army, location: int) -> Error:
	if army.order_type in [30, 31] and army.covert_target == location:
		Covert.begin_return(state, terrain, army)
	if army.relief_objective == location:
		return Return.return_diplomat(state, terrain, army)["error"]
	return OK


static func _redirect_army(state: GameState, terrain: CampaignTerrain, army: GameState.Army, location: int) -> Error:
	if (army.military_flags & 2) != 0:
		return redirect_mission(state, terrain, army, location)
	var lost_home := army.source_city == location
	if lost_home:
		var refuge := Return.receiving_site(state, army)
		if state.building(refuge) == null:
			return ERR_UNAVAILABLE
		army.source_city = refuge
	var lost_work := (army.military_flags & Construction.SITE_OPEN) != 0 and Construction.district_for(terrain, army) == location
	if lost_work or army.target_building == location or (lost_home and army.order_type == 52):
		var error := Orders.assign_return(state, army.id, terrain)
		if error != OK:
			return error
		army.movement_delay = 0
	elif army.combat_target == location:
		army.combat_target = -1
		army.waypoint = -1
		army.military_flags &= ~4
	return OK


static func _type_name(site: GameState.Facility, terrain: CampaignTerrain) -> PackedByteArray:
	var definition: Dictionary = terrain.construction_types[site.building_type - Construction.FIRST_TYPE]
	return String(definition["name_hex"]).hex_decode()
