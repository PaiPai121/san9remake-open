extends RefCounted
## Resolve a land army's exchange with a garrison on a private day candidate.

const Removal = preload("res://core/commands/facility_removal.gd")
const Combat = preload("res://core/rules/combat_stats.gd")
const BattleOfficers = preload("res://core/rules/battle_officers.gd")
const Participants = preload("res://core/rules/combat_participants.gd")
const Definitions = preload("res://core/data/army_definitions.gd")
const Threat = preload("res://core/sim/army_threat.gd")
const FieldCombat = preload("res://core/sim/field_combat.gd")
const AttackRange = preload("res://core/rules/attack_range.gd")
const Tactics = preload("res://core/rules/weapon_tactics.gd")
const Traps = preload("res://core/rules/garrison_traps.gd")
const Disorder = preload("res://core/rules/disorder_tactic.gd")
const Support = preload("res://core/rules/support_tactics.gd")
const MentalTactics = preload("res://core/rules/mental_tactics.gd")
const Spells = preload("res://core/rules/battle_spells.gd")
const Defeat = preload("res://core/sim/army_defeat.gd")
const Geometry = preload("res://core/sim/army_geometry.gd")
const Feedback = preload("res://core/rules/battle_feedback.gd")
const Capture = preload("res://core/sim/garrison_capture.gd")
const Engagement = preload("res://core/sim/engagement.gd")
const CampaignPath = preload("res://core/sim/campaign_path.gd")
const BuildingTypes = preload("res://core/sim/path_costs.gd")
const ArmyOrder = preload("res://core/commands/army_order.gd")
const SiegeClaims = preload("res://core/sim/siege_claims.gd")
const Construction = preload("res://core/commands/construction.gd")
const Transport = preload("res://core/commands/troop_transport.gd")
const Proficiency = preload("res://core/rules/proficiency.gd")
const CompanionEconomy := preload("res://core/rules/companion_economy.gd")


static func apply_exchange(state: GameState, terrain: RefCounted, army_id: int, location: int, daily_engagements: Dictionary = {}) -> Dictionary:
	var army: GameState.Army = state.armies.get(army_id)
	var garrison := state.building(location)
	if army == null or garrison == null:
		return {"error": ERR_INVALID_PARAMETER}
	if army.military_status not in [1, 8] or garrison.under_construction or army.movement_delay > 0 \
			or (army.order_type != 38 and (army.order_type not in range(38, 53) or army.combat_target != location)):
		return {"error": ERR_UNAVAILABLE, "reason": "Siege requires a marching army and a completed garrison"}
	var obstacle := garrison is GameState.Facility and BuildingTypes.is_obstacle_type(garrison.building_type)
	if not obstacle and not BuildingTypes.is_unoccupied_garrison(garrison):
		var relationship := Threat.enemy(state, army.owner, garrison.owner)
		if relationship["error"] != OK:
			return relationship
		if not relationship["value"]:
			return {"error": ERR_UNAVAILABLE, "reason": "The garrison is no longer hostile"}
	var reached := AttackRange.building_in_range(state, terrain, army_id, location)
	if reached["error"] != OK or not reached["value"]:
		return {"error": ERR_UNAVAILABLE, "reason": "The garrison is outside the army's attack range"}
	if not obstacle and garrison.soldiers == 0:
		var capture := Capture.occupy(state, terrain, army, location)
		if capture["error"] != OK:
			return capture
		return {"error": OK, "capture": capture["event"], "aftermath": capture.get("aftermath", [])}
	var cell := army.position / 5
	var square: int = cell.y * terrain.width + cell.x
	var definitions := Definitions.new(state.scenario_id, state)
	var formation: Dictionary = definitions.effective_formation(
		army.formation, army.ship, army.military_status, army.order_type, terrain.terrain_groups[square] == 4)
	if formation["error"] != OK:
		return formation
	var formation_id := int(formation["formation"])
	if formation_id not in range(Definitions.LAND_SORTIE_FORMATION_COUNT) and formation_id not in [Construction.ENGINEER_FORMATION, Transport.LAND_FORMATION] \
		and formation_id not in Definitions.TRIBAL_FORMATIONS and formation_id not in range(20, 27):
		return {"error": ERR_UNAVAILABLE, "reason": "This siege formation requires its own attack and presentation", "formation": formation["formation"]}
	var in_contact := AttackRange.building_in_contact(state, terrain, army, location)
	var wall_strength := definitions.formation_parameter(formation_id, "wall")
	var wall_attack := in_contact or formation_id == Definitions.CATAPULT
	var wall := _apply_wall_assault(state, army, garrison, wall_strength, in_contact) if wall_attack else 0
	var event := {"error": OK, "army": army_id, "building": location, "army_losses": 0,
		"garrison_losses": 0, "wall_attack": wall_attack, "wall_losses": wall, "position": army.position}
	# Capture can repair the wall and replace the garrison before playback.
	event["wall_remaining"] = garrison.durability
	Feedback.record_unit_values(event, garrison)
	if obstacle:
		if garrison.durability == 0:
			var removed := _demolish_obstacle(state, terrain, army, garrison)
			if removed["error"] != OK:
				return removed
			event["aftermath"] = removed["events"]
		elif garrison.building_type == BuildingTypes.STONE_SENTINELS and wall_attack:
			var error := _stone_counterattack(state, terrain, army, event, formation_id, square)
			if error != OK:
				return {"error": error, "reason": "Stone sentinel counterattack could not be resolved", "army": army_id}
		return event
	if garrison.durability == 0 and wall > 0:
		var capture := Capture.occupy(state, terrain, army, location)
		if capture["error"] != OK:
			return capture
		event["capture"] = capture["event"]
		event["aftermath"] = capture.get("aftermath", [])
		return event
	var result := Combat.building_exchange(state, terrain, army_id, location)
	if result["error"] != OK:
		return result
	var garrison_tactic: Variant = result["garrison_tactic_roll_required"]
	var footprint := Geometry.subcell_rect(army, terrain)
	var actions := []
	var tactic_events: Array[Dictionary] = []
	var leader := Support.inspire(state, army)
	if leader != null:
		tactic_events.append_array(Feedback.leader_inspiration(state, army, garrison, leader, Support.ENCOURAGE))
	var critical_defeat := false
	if result["army_tactic_ready"]:
		var counter := AttackRange.army_in_building_range(state, terrain, location, army_id)
		if counter["error"] != OK:
			return counter
		var tactics := FieldCombat.apply_tactics(state, terrain, army, garrison, result["garrison_casualties"])
		if tactics["error"] != OK:
			return tactics
		actions = tactics["actions"]
		tactic_events.append_array(tactics["events"])
		if not state.armies.has(army_id):
			return {"error": OK, "tactic_events": tactic_events}
		garrison_tactic = Combat._garrison_tactic_roll_required(state, garrison, army, result["garrison_casualties"], counter["value"])
	if garrison.soldiers > 0 and garrison_tactic and state.rng.randi_range(0, 99) < BattleOfficers.counter_tactic_chance(state, garrison):
		var tactic := Combat.garrison_tactic(garrison)
		if tactic == Disorder.TACTIC:
			var disorder := Disorder.resolve(state, terrain, garrison, army, state.persons[garrison.commander])
			if not disorder.is_empty():
				tactic_events.append_array(Feedback.disorder_tactic(state, garrison, army, disorder))
				actions.append(disorder)
		elif tactic in [Support.ENCOURAGE, Support.HEAL]:
			var support := Support.resolve(state, garrison, state.persons[garrison.commander], tactic)
			if not support.is_empty():
				tactic_events.append_array(Feedback.support_tactic(state, garrison, army, support))
				actions.append(support)
		elif tactic in [Spells.ILLUSION, Spells.SORCERY]:
			var spell := Spells.cast(state, terrain, garrison, army, state.persons[garrison.commander], tactic)
			if spell["error"] != OK:
				return spell
			actions.append_array(spell["actions"])
			tactic_events.append_array(spell["events"])
		elif state.rng.randi_range(0, 99) < 10 and state.persons[garrison.commander].timer_days < 1:
			if tactic in [9, 10, 11] and (garrison.military_flags & 0x300000) == 0:
				var volley := Tactics.garrison_volley(state, garrison, army, int(result["army_casualties"]))
				tactic_events.append_array(Feedback.weapon_tactic(state, terrain, garrison, army, volley))
				FieldCombat.apply_losses(state, army, volley["casualties"])
				var command := BattleOfficers.finish_commander_arrow_hits(state, terrain, army, [volley])
				if command["error"] != OK:
					return command
				tactic_events.append_array(command["events"])
				if not state.armies.has(army_id):
					return {"error": OK, "tactic_events": tactic_events}
				critical_defeat = army.soldiers == 0 and volley["critical"]
				actions.append(volley)
			elif tactic == Traps.TACTIC:
				var trap := Traps.resolve(state, terrain, garrison, army, garrison.commander)
				if not trap.is_empty():
					tactic_events.append_array(Feedback.terrain_trap(state, garrison, army, trap))
					FieldCombat.apply_losses(state, army, trap["casualties"])
					actions.append(trap)
			elif tactic in [MentalTactics.DEFECTION, MentalTactics.INSULT]:
				var mental := MentalTactics.resolve(state, terrain, garrison, army, state.persons[garrison.commander], tactic)
				if not mental.is_empty():
					tactic_events.append_array(Feedback.mental_tactic(state, garrison, army, mental))
			elif tactic >= 0 and tactic not in [9, 10, 11]:
				return {"error": ERR_UNAVAILABLE, "reason": "The garrison's enabled tactic requires resolution", "tactic": tactic}
	if army.soldiers <= 0:
		var lost := Defeat.resolve(state, terrain, army, garrison, footprint, critical_defeat)
		if lost["error"] != OK:
			return lost
		Feedback.record_unit_values(event, garrison)
		event.merge({"defeat": lost, "tactics": actions, "tactic_events": tactic_events})
		return event

	var garrison_losses := mini(garrison.soldiers, maxi(1, int(result["garrison_casualties"])))
	var army_losses := maxi(0, int(result["army_casualties"])) if garrison.soldiers > 0 else 0
	# Overkill must not generate phantom wounded or a zero-soldier occupier.
	# Tactics can reduce the surviving column after damage was calculated.
	army_losses = mini(army_losses, army.soldiers)
	if garrison_losses >= garrison.soldiers or (in_contact and (garrison.morale == 0 or garrison.durability == 0)):
		army_losses = mini(army_losses, army.soldiers - 1)
	if army_losses > 0 and Combat.uses_garrison_stones(garrison):
		event["rock_cells"] = CampaignPath.new(terrain).rock_route(state, location, square)
	FieldCombat.apply_losses(state, army, army_losses)
	Feedback.record_unit_values(event, army)
	Combat.apply_wounded(garrison, garrison_losses, -1, state.companion_battle["wounded"])
	garrison.soldiers -= garrison_losses
	Feedback.record_unit_values(event, garrison)
	if garrison is GameState.City:
		CompanionEconomy.apply_siege_decay(state, garrison, daily_engagements)
	event.merge({"army_losses": army_losses, "garrison_losses": garrison_losses,
		"tactics": actions, "tactic_events": tactic_events}, true)
	if in_contact and (garrison.soldiers <= 0 or garrison.morale == 0 or garrison.durability == 0):
		var capture := Capture.occupy(state, terrain, army, location)
		if capture["error"] != OK:
			return capture
		event["capture"] = capture["event"]
		if capture.has("aftermath"):
			event["aftermath"] = capture["aftermath"]
		return event
	SiegeClaims.add(army, int(result["garrison_casualties"]) / 20)
	if army.soldiers <= 0:
		var outcome := Defeat.resolve(state, terrain, army, garrison, footprint)
		if outcome["error"] != OK:
			return outcome
		event["defeat"] = outcome
	elif army.morale < 40 and state.building(army.source_city) != null:
		var rout := _check_rout(state, terrain, army, garrison.owner)
		if rout["error"] != OK:
			return rout
		event["aftermath"] = rout["events"]
	return event


static func _apply_wall_assault(state: GameState, army: GameState.Army, garrison: RefCounted, strength: int, in_contact: bool) -> int:
	var leadership := 0
	for id: int in army.officers:
		leadership = maxi(leadership, state.persons[id].effective_leadership)
	var retain_wall: bool = not in_contact or (state.companion_battle["wall_floor"] and BuildingTypes.is_garrison_type(garrison.building_type))
	var maximum := maxi(0, garrison.durability - int(retain_wall))
	var damage := wall_damage(leadership, army.soldiers, strength)
	var losses := mini(maximum, damage)
	garrison.durability -= losses
	SiegeClaims.add(army, damage)
	if garrison.durability > 0 and (not state.companion_proficiency_siege_formation \
			or army.formation in range(8, 12) or state.rng.randi_range(0, 3) == 0):
		_award_wall_proficiency(state, army, 1)
	return losses


static func _demolish_obstacle(state: GameState, terrain: RefCounted, attacker: GameState.Army, site: GameState.Facility) -> Dictionary:
	var location := 50 + site.id
	var reports := [Feedback.obstacle_demolished(state, attacker, site)]
	_award_wall_proficiency(state, attacker, 3)
	var tactic := 20 if site.building_type == BuildingTypes.STONE_SENTINELS else 19
	for officer: GameState.Person in BattleOfficers.learn_tactic(state, attacker, tactic):
		reports.append(Feedback.tactic_learned(state, attacker, officer, tactic))
	for army: GameState.Army in state.armies.values():
		if (army.military_flags & 2) != 0:
			var error := Removal.redirect_mission(state, terrain, army, location)
			if error != OK:
				return {"error": error}
		elif army.target_building == location:
			var error := ArmyOrder.assign_return(state, army.id, terrain)
			if error != OK:
				return {"error": error}
		elif army.combat_target == location:
			ArmyOrder.clear_lost_contact(army)
	for notice in Removal.remove_site(state, site):
		reports.append({"type": "report", "text": notice, "style": 1, "force": state.player_force, "square": site.cell})
	reports.append({"type": "building_demolished", "building": location})
	return {"error": OK, "events": reports}


static func _stone_counterattack(state: GameState, terrain: RefCounted, army: GameState.Army,
		event: Dictionary, formation: int, square: int) -> Error:
	var proficiency := 0
	var intelligence := 0
	for id: int in army.officers:
		var officer: GameState.Person = state.persons[id]
		proficiency = maxi(proficiency, officer.proficiency[6])
		intelligence = maxi(intelligence, officer.effective_intelligence)
	var casualties := maxi(1, (1000 - proficiency) / 10)
	event["army_losses"] = mini(casualties, army.soldiers)
	event["rock_cells"] = CampaignPath.new(terrain).rock_route(state, event["building"], square)
	Combat.apply_wounded(army, casualties, formation, state.companion_battle["wounded"])
	army.soldiers -= event["army_losses"]
	Feedback.record_unit_values(event, army)
	if army.soldiers == 0 or army.morale == 0:
		var destination := Defeat.dispersal_destination(state, terrain, army, square)
		if destination["error"] != OK:
			return destination["error"]
		var report := Feedback.army_disbanded(state, army)
		var error := Defeat.disperse(state, terrain, army, destination["region"])
		if error != OK:
			return error
		event["aftermath"] = [{"type": "actor_removal", "army": army.id, "retirement": "dispersal"}, report]
	elif state.rng.randi_range(0, 99) < 10 - intelligence / 10:
		army.military_status = 6
		army.status_days = maxi(army.status_days, 5)
		event["aftermath"] = Feedback.stone_disorder(state, army)
	return OK


static func _award_wall_proficiency(state: GameState, army: GameState.Army, amount: int) -> void:
	Proficiency.award_unit(state, army, 5, amount)


static func wall_damage(leadership: int, troops: int, strength: int) -> int:
	var leadership_factor := roundi(sqrt(float(Tactics.ability_power(leadership) * 100)))
	var troop_factor := roundi(sqrt(float(troops)))
	return maxi(1, (leadership_factor * troop_factor / 3000 + 1 + ((strength - 2) / 9) * 3) / 3)


static func _check_rout(state: GameState, terrain: RefCounted, army: GameState.Army, enemy: int) -> Dictionary:
	var opposition := Participants.against(state, terrain, army.id)
	if opposition["error"] != OK:
		return opposition
	var soldiers := 0
	for id: int in opposition["attackers"]:
		var opponent: RefCounted = state.building(id) if id < 250 else state.armies[id]
		soldiers += opponent.soldiers
	if soldiers / army.soldiers < 8:
		return {"error": OK, "events": []}
	var clear := Engagement.prepare_clear(state, terrain, army.id)
	if clear["error"] != OK:
		return clear
	Engagement.apply(state, clear)
	army.military_status = 7
	army.status_days = maxi(army.status_days, state.rng.randi_range(5, 9))
	army.military_flags = (army.military_flags & ~0x1000000) | 0x40000
	army.combat_target = -1
	army.waypoint = -1
	return {"error": OK, "events": [Feedback.army_routed(state, army, enemy)]}
