extends RefCounted
## Engagement between two independent armies on land or water.

const Combat = preload("res://core/rules/combat_stats.gd")
const SiegeClaims = preload("res://core/sim/siege_claims.gd")
const Participants = preload("res://core/rules/combat_participants.gd")
const AttackRange = preload("res://core/rules/attack_range.gd")
const Threat = preload("res://core/sim/army_threat.gd")
const Tactics = preload("res://core/rules/weapon_tactics.gd")
const Traps = preload("res://core/rules/garrison_traps.gd")
const Disorder = preload("res://core/rules/disorder_tactic.gd")
const Support = preload("res://core/rules/support_tactics.gd")
const MentalTactics = preload("res://core/rules/mental_tactics.gd")
const Spells = preload("res://core/rules/battle_spells.gd")
const Defeat = preload("res://core/sim/army_defeat.gd")
const Geometry = preload("res://core/sim/army_geometry.gd")
const Feedback = preload("res://core/rules/battle_feedback.gd")
const Construction = preload("res://core/commands/construction.gd")
const Transport = preload("res://core/commands/troop_transport.gd")
const Definitions = preload("res://core/data/army_definitions.gd")
const Naval = preload("res://core/rules/naval_tactics.gd")
const Duel = preload("res://core/rules/duel_encounter.gd")
const DuelAftermath = preload("res://core/sim/duel_aftermath.gd")
const BattleOfficers = preload("res://core/rules/battle_officers.gd")
const SecondaryTactics = preload("res://core/rules/secondary_tactics.gd")


static func exchange(state: GameState, terrain: RefCounted, attacker_id: int, defender_id: int) -> Dictionary:
	var attacker: GameState.Army = state.armies[attacker_id]
	var defender: GameState.Army = state.armies[defender_id]
	var hostile := Threat.enemy(state, attacker.owner, defender.owner)
	if hostile["error"] != OK or not hostile["value"]:
		return {"error": ERR_UNAVAILABLE, "reason": "Field combat requires hostile forces"}
	if not _supported_unit(terrain, attacker) or not _supported_unit(terrain, defender):
		return {"error": ERR_UNAVAILABLE, "reason": "This formation requires additional field combat rules"}
	var tactic_events: Array[Dictionary] = []
	var before_duel := Vector2i(attacker.morale, defender.morale)
	var duel := Duel.resolve(state, terrain, attacker, defender)
	if not duel.is_empty():
		var result := DuelAftermath.apply(state, terrain, attacker, defender, duel, before_duel)
		if result["error"] != OK:
			return result
		tactic_events.append_array(result["events"])
		if not state.armies.has(attacker_id) or not state.armies.has(defender_id):
			return {"error": OK, "tactic_events": tactic_events}
	var allied := Participants.against(state, terrain, defender_id)
	var opposing := Participants.against(state, terrain, attacker_id)
	if allied["error"] != OK or opposing["error"] != OK:
		return {"error": ERR_UNAVAILABLE, "reason": "Field combat participants are unresolved"}
	var source := Combat.army(state, terrain, attacker_id, (allied["attackers"] as Array).size() + int(attacker_id not in allied["attackers"]), false)
	var target := Combat.army(state, terrain, defender_id, (opposing["attackers"] as Array).size() + int(defender_id not in opposing["attackers"]), false)
	if source["error"] != OK or target["error"] != OK:
		return {"error": ERR_UNAVAILABLE, "reason": "Field combat strength is unresolved"}
	var counter := AttackRange.army_in_army_range(state, terrain, defender_id, attacker_id)
	if counter["error"] != OK:
		return counter
	var defender_losses := Combat.attack_casualties(source["attack"], target["defense"], attacker.soldiers, defender.soldiers)
	var attacker_losses := 0
	if counter["value"] and defender.military_status not in [6, 7]:
		attacker_losses = Combat.attack_casualties(target["attack"], source["defense"], defender.soldiers, attacker.soldiers)
	var attacker_controlled: bool = state.forces[attacker.owner].parent_force == state.player_force
	var defender_controlled: bool = state.forces[defender.owner].parent_force == state.player_force
	if attacker_controlled != defender_controlled:
		if attacker_controlled:
			attacker_losses = Combat.apply_intensity(attacker_losses, state.combat_intensity)
		else:
			defender_losses = Combat.apply_intensity(defender_losses, state.combat_intensity)
	var leader := Support.inspire(state, attacker)
	if leader != null:
		tactic_events.append_array(Feedback.leader_inspiration(state, attacker, defender, leader, Support.ENCOURAGE))
	var attacker_tactic := Combat._army_tactic_ready(state, terrain, attacker, defender, defender_losses)
	var defender_tactic := Combat._army_tactic_ready(state, terrain, defender, attacker, defender_losses)
	if attacker_tactic["error"] != OK or defender_tactic["error"] != OK:
		return {"error": ERR_UNAVAILABLE, "reason": "Field tactic qualification is unresolved"}
	var attacker_rect := Geometry.subcell_rect(attacker, terrain)
	var defender_rect := Geometry.subcell_rect(defender, terrain)
	var actions := []
	var critical_defeat := false
	if attacker_tactic["value"]:
		var result := apply_tactics(state, terrain, attacker, defender, defender_losses)
		if result["error"] != OK:
			return result
		actions.append_array(result["actions"])
		tactic_events.append_array(result["events"])
		critical_defeat = result["critical_defeat"]
		if not state.armies.has(attacker_id) or not state.armies.has(defender_id):
			return {"error": OK, "tactic_events": tactic_events}
	if defender.soldiers > 0 and defender_tactic["value"] and counter["value"] and defender.military_status in [1, 8] \
			and state.rng.randi_range(0, 99) < BattleOfficers.counter_tactic_chance(state, defender):
		var result := apply_tactics(state, terrain, defender, attacker, attacker_losses)
		if result["error"] != OK:
			return result
		actions.append_array(result["actions"])
		tactic_events.append_array(result["events"])
		critical_defeat = result["critical_defeat"]
		if not state.armies.has(attacker_id) or not state.armies.has(defender_id):
			return {"error": OK, "tactic_events": tactic_events}
	if defender.soldiers > 0 and attacker.soldiers > 0:
		defender_losses = mini(defender.soldiers, maxi(1, defender_losses))
		if defender_losses == defender.soldiers and attacker_losses >= attacker.soldiers:
			attacker_losses = attacker.soldiers - 1
		attacker_losses = mini(attacker.soldiers, attacker_losses)
		apply_losses(state, attacker, attacker_losses)
		apply_losses(state, defender, defender_losses)
	else:
		defender_losses = 0
		attacker_losses = 0
	var event := {"error": OK, "type": "field_exchange", "army": attacker_id, "defender": defender_id,
		"position": attacker.position, "defender_position": defender.position,
		"army_losses": attacker_losses, "defender_losses": defender_losses, "tactics": actions, "tactic_events": tactic_events}
	Feedback.record_unit_values(event, attacker)
	Feedback.record_unit_values(event, defender)
	if defender.soldiers <= 0 and attacker.soldiers <= 0:
		return {"error": ERR_UNAVAILABLE, "reason": "Both armies have collapsed during the exchange"}
	if defender.soldiers <= 0 or attacker.soldiers <= 0:
		var defender_lost := defender.soldiers <= 0
		var loser := defender if defender_lost else attacker
		var victor := attacker if defender_lost else defender
		var outcome := Defeat.resolve(state, terrain, loser, victor, defender_rect if defender_lost else attacker_rect, critical_defeat)
		if outcome["error"] != OK:
			return outcome
		event["defeat"] = outcome
	return event


static func _supported_unit(terrain: RefCounted, army: GameState.Army) -> bool:
	if Naval.on_water(terrain, army):
		return army.ship == -1 or army.ship in range(20, 27)
	return army.formation in range(Definitions.LAND_SORTIE_FORMATION_COUNT) \
		or army.formation in [Construction.ENGINEER_FORMATION, Transport.LAND_FORMATION] \
		or army.formation in Definitions.TRIBAL_FORMATIONS


static func apply_tactics(state: GameState, terrain: RefCounted, army: GameState.Army, target: RefCounted, base_losses: int) -> Dictionary:
	if not Naval.on_water(terrain, army):
		return apply_land_tactics(state, terrain, army, target, base_losses)
	var result := Naval.resolve(state, terrain, army, target, base_losses)
	if result["error"] != OK:
		return result
	var actions: Array = result["actions"]
	var events: Array[Dictionary] = []
	for action: Dictionary in actions:
		events.append_array(Feedback.weapon_tactic(state, terrain, army, target, action))
	var losses := int(result["losses"])
	if target is GameState.Army:
		apply_losses(state, target, losses)
	else:
		_record_siege_tactics(army, target.soldiers, actions)
		Combat.apply_wounded(target, losses, -1, state.companion_battle["wounded"])
		target.soldiers -= losses
	var command := BattleOfficers.finish_commander_arrow_hits(state, terrain, target, actions)
	if command["error"] != OK:
		return command
	events.append_array(command["events"])
	return {"error": OK, "actions": actions, "events": events,
		"critical_defeat": target.soldiers == 0 and not actions.is_empty() and actions.back()["critical"]}


static func apply_land_tactics(state: GameState, terrain: RefCounted, army: GameState.Army, target: RefCounted, base_losses: int) -> Dictionary:
	var attempt := roll_land_tactic(state, terrain, army, target)
	if attempt["error"] != OK:
		return attempt
	var actions: Array[Dictionary] = []
	var events: Array[Dictionary] = []
	var critical_defeat := false
	for officer_id: int in attempt.get("candidates", attempt["officers"]):
		var officer: GameState.Person = state.persons[officer_id]
		if target.soldiers <= 0:
			break
		if officer.timer_days > 0:
			continue
		var result := {}
		if officer_id in attempt["officers"]:
			result = _resolve_land_tactic(state, terrain, army, target, officer, officer.default_tactic, base_losses)
			if result["error"] != OK:
				return result
		if state.companion_second_tactic and result.get("actions", []).is_empty():
			var alternatives := SecondaryTactics.candidates(officer, not target is GameState.Army)
			for index in alternatives.size():
				var tactic: int = alternatives[index]
				if state.rng.randi_range(0, 99) >= SecondaryTactics.CHANCES[index]:
					continue
				if not _roll_land_officer(state, officer, army, tactic, attempt["melee_target"]):
					continue
				result = _resolve_land_tactic(state, terrain, army, target, officer, tactic, base_losses, true)
				if result["error"] != OK:
					return result
				if not result["actions"].is_empty():
					officer.timer_days /= 2
					break
		actions.append_array(result.get("actions", []))
		events.append_array(result.get("events", []))
		critical_defeat = critical_defeat or bool(result.get("critical_defeat", false))
		if not state.armies.has(army.id) or (target is GameState.Army and not state.armies.has(target.id)):
			break
	return {"error": OK, "actions": actions, "events": events, "critical_defeat": critical_defeat}


static func _resolve_land_tactic(state: GameState, terrain: RefCounted, army: GameState.Army, target: RefCounted,
		officer: GameState.Person, tactic: int, base_losses: int, secondary := false) -> Dictionary:
	var actions: Array[Dictionary] = []
	var events: Array[Dictionary] = []
	var result := {"error": OK, "actions": actions, "events": events, "critical_defeat": false}
	var losses := 0
	match tactic:
		Disorder.TACTIC:
			var disorder := Disorder.resolve(state, terrain, army, target, officer)
			if not disorder.is_empty():
				actions.append(disorder)
				events.append_array(Feedback.disorder_tactic(state, army, target, disorder))
		Support.ENCOURAGE, Support.HEAL:
			var support := Support.resolve(state, army, officer, tactic)
			if not support.is_empty():
				actions.append(support)
				events.append_array(Feedback.support_tactic(state, army, target, support))
		MentalTactics.DEFECTION, MentalTactics.INSULT:
			var mental := MentalTactics.resolve(state, terrain, army, target, officer, tactic)
			if not mental.is_empty():
				actions.append(mental)
				events.append_array(Feedback.mental_tactic(state, army, target, mental))
		Spells.ILLUSION, Spells.SORCERY:
			return Spells.cast(state, terrain, army, target, officer, tactic)
		Traps.TACTIC:
			var trap := Traps.resolve(state, terrain, army, target, officer.id)
			if not trap.is_empty():
				actions.append(trap)
				events.append_array(Feedback.terrain_trap(state, army, target, trap))
				losses = trap["casualties"]
				if not target is GameState.Army and losses < target.soldiers:
					SiegeClaims.add(army, losses / 20)
		_:
			var weapon := Tactics.resolve(state, army, target, [officer.id], base_losses, -1, tactic if secondary else -1)
			if weapon["error"] != OK:
				return weapon
			actions.assign(weapon["actions"])
			for action: Dictionary in actions:
				events.append_array(Feedback.weapon_tactic(state, terrain, army, target, action))
			losses = weapon["losses"]
			if not target is GameState.Army:
				_record_siege_tactics(army, target.soldiers, actions)
			result["critical_defeat"] = losses == target.soldiers and not actions.is_empty() and actions.back()["critical"]
	if losses > 0:
		if target is GameState.Army:
			apply_losses(state, target, losses)
		else:
			Combat.apply_wounded(target, losses, -1, state.companion_battle["wounded"])
			target.soldiers -= losses
	if tactic < 12 and not actions.is_empty():
		var command := BattleOfficers.finish_commander_arrow_hits(state, terrain, target, actions)
		if command["error"] != OK:
			return command
		events.append_array(command["events"])
	return result


static func _record_siege_tactics(army: GameState.Army, defenders: int, actions: Array) -> void:
	for action: Dictionary in actions:
		defenders -= int(action["casualties"])
		if defenders > 0:
			SiegeClaims.add(army, int(action.get("raw_damage", action["casualties"])) / 20)


static func roll_land_tactic(state: GameState, terrain: RefCounted, army: GameState.Army, target: RefCounted) -> Dictionary:
	var ready: Array[GameState.Person] = []
	for id: int in army.officers:
		var person: GameState.Person = state.persons[id]
		if person.timer_days < 1 and person.health < 1 and not person.acted:
			ready.append(person)
	var selected: Array[int] = []
	if ready.is_empty():
		return {"error": OK, "officers": selected}
	var cell := army.position / 5
	var region: Dictionary = terrain.in_controlled_city_area(state, army.owner, cell.y * terrain.width + cell.x)
	if region["error"] != OK:
		return region
	var chance := 15 + (5 if army.military_status == 8 else 0) + (10 if region["value"] else 0)
	if state.rng.randi_range(0, 99) >= chance:
		return {"error": OK, "officers": selected}
	ready.sort_custom(func(a: GameState.Person, b: GameState.Person) -> bool:
		return a.formation_position / 3 < b.formation_position / 3)
	var melee_target := (target is GameState.Army and not Naval.on_water(terrain, target)
		and Geometry.subcell_rect(army, terrain).grow(5).intersects(Geometry.subcell_rect(target, terrain)))
	var candidates: Array[int] = []
	for person: GameState.Person in ready.slice(0, 5):
		var tactic := person.default_tactic
		if _roll_land_officer(state, person, army, tactic, melee_target):
			selected.append(person.id)
		if state.companion_second_tactic and (tactic in range(12) or tactic in range(23, 31)):
			candidates.append(person.id)
	if state.companion_second_tactic:
		return {"error": OK, "officers": selected, "candidates": candidates, "melee_target": melee_target}
	return {"error": OK, "officers": selected}


static func _roll_land_officer(state: GameState, person: GameState.Person, army: GameState.Army, tactic: int, melee: bool) -> bool:
	# Equipment and defensive skills can be assigned but cannot launch this action.
	if tactic < 0 or tactic in range(12, 23) or (tactic < 6 and not melee):
		return false
	if tactic >= 12 and tactic != Traps.TACTIC:
		return true
	var bonus := _weapon_formation_bonus(army.formation, tactic) if tactic < 12 else 1
	var chance := BattleOfficers.tactic_participation_chance(state, person, army, tactic, bonus, person.formation_position / 3)
	return state.rng.randi_range(0, 99) < chance


static func _weapon_formation_bonus(formation: int, tactic: int) -> int:
	var favored: Array = [[0, 1, 15, 18, 19], [2, 3, 16, 17], [2, 5, 16], [4, 5, 8]][tactic / 3]
	return 2 if formation in favored else 1


static func apply_losses(state: GameState, army: GameState.Army, losses: int) -> void:
	Combat.apply_wounded(army, losses, army.formation, state.companion_battle["wounded"])
	army.soldiers = maxi(0, army.soldiers - losses)
