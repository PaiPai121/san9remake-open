extends RefCounted
## A change of custody remains pending until the next command period.

const Feedback = preload("res://core/rules/battle_feedback.gd")
const Historical = preload("res://core/sim/historical_battle.gd")
const Journal = preload("res://core/sim/campaign_journal.gd")
const FORMER_PROTECTOR_FLAG := 0x1000
const ABOLISHED_HAN_FLAG := 0x10000
const EMPERORS := [563, 564, 565]
const DEATHS := [
	{"biography": 563, "start_before": Vector3i(189, 4, 1), "earliest": Vector3i(189, 4, 1), "message": 9346},
	{"biography": 564, "start_before": Vector3i(189, 8, 1), "earliest": Vector3i(197, 4, 1), "message": 9347},
]


static func site_id(state: GameState) -> int:
	return state.emperor_city if state.emperor_facility < 0 else state.emperor_facility + 50


static func record_transfer(state: GameState, prior_owner: int) -> void:
	if state.imperial_succession_pending or state.han_dynasty_abolished:
		return
	var site := state.building(site_id(state))
	if site == null or site.owner == prior_owner:
		return
	var former: GameState.Force = state.forces.get(prior_owner)
	var successor: GameState.Force = state.forces.get(site.owner)
	if former != null and successor != null and former.parent_force == successor.parent_force:
		return
	state.imperial_succession_pending = true
	if former != null:
		state.forces[former.parent_force].relation_flags |= FORMER_PROTECTOR_FLAG


static func _holder(state: GameState) -> GameState.Force:
	if not state.imperial_succession_pending or state.han_dynasty_abolished:
		return null
	var site := state.building(site_id(state))
	var force: GameState.Force = state.forces.get(site.owner) if site != null else null
	if force == null:
		return null
	var holder: GameState.Force = state.forces[force.parent_force]
	return holder if (holder.relation_flags & FORMER_PROTECTOR_FLAG) == 0 else null


static func emperor(state: GameState) -> GameState.Person:
	if state.han_dynasty_abolished:
		return null
	for biography: int in EMPERORS:
		var person := person_by_biography(state, biography)
		if person != null and person.status != 8:
			return person
	return null


static func person_by_biography(state: GameState, biography: int) -> GameState.Person:
	for person: GameState.Person in state.persons.values():
		if person.character_key == biography:
			return person
	return null


static func settle_deaths(state: GameState, started: Vector3i) -> Dictionary:
	if state.head_mode in [2, 9] or state.han_dynasty_abolished:
		return {}
	var date := Vector3i(state.year, state.month, state.day)
	for death: Dictionary in DEATHS:
		if not (started < death["start_before"]) or date < death["earliest"]:
			continue
		var deceased := person_by_biography(state, death["biography"])
		if state.rng.randi_range(0, 99) < 60 or deceased == null or deceased.status == 8:
			continue
		var previous := emperor(state)
		deceased.status = 8
		var successor := emperor(state)
		if previous == deceased:
			var site: int = successor.location if successor != null else -1
			state.emperor_city = site if site in range(50) else -1
			state.emperor_facility = site - 50 if site in range(50, 250) else -1
			if successor != null:
				Journal.emperor_succession(state, deceased)
		var location := state.building(deceased.location)
		var message := Historical.dialog(death["message"], "", {
			0xd5: str(state.year).to_ascii_buffer(), 0xd7: str(state.month).to_ascii_buffer()})
		message["still_id"] = 68
		message["sound_id"] = 2
		return {"type": "emperor_death", "square": location.cell if location != null else Vector2i.ZERO,
			"force": -1, "messages": [message]}
	return {}


static func _can_support(holder: GameState.Force) -> bool:
	return holder.rank != 0 and (holder.relation_flags & 4) == 0


static func question(state: GameState) -> PackedByteArray:
	var holder := _holder(state)
	if holder == null or holder.id != state.player_force or not _can_support(holder):
		return PackedByteArray()
	var incumbent := emperor(state)
	return Feedback.imperial_text(state, 0x246e, holder, incumbent) if incumbent != null else PackedByteArray()


static func settle(state: GameState, player_choice: int) -> Dictionary:
	var holder := _holder(state)
	state.imperial_succession_pending = false
	if holder == null:
		return {"error": OK}
	var incumbent := emperor(state)
	if incumbent == null:
		return {"error": OK}
	var controlled := holder.id == state.player_force
	if controlled and _can_support(holder) and player_choice < 0:
		return {"error": ERR_BUSY, "reason": "The emperor's disposition needs a player decision"}
	var supported := _can_support(holder) and (not controlled or player_choice == 1)
	var loyalists := 0
	for person: GameState.Person in state.persons.values():
		if person.honor < 11 or person.status not in [0, 1, 2, 3, 4]:
			continue
		var owner: GameState.Force = state.forces.get(state.person_force(person.id))
		if owner == null or owner.parent_force != holder.id:
			continue
		loyalists += 1
		if person.status != 0:
			var affinity := int(person.force_affinity[holder.id])
			person.force_affinity[holder.id] = clampi(affinity + (5 if supported else -5), 0, 255)
	if not supported:
		holder.relation_flags |= ABOLISHED_HAN_FLAG
		state.han_dynasty_abolished = true
	var site := state.building(site_id(state))
	return {"error": OK, "event": Feedback.imperial_succession(state, holder, incumbent, site.cell, supported, loyalists > 0)}
