extends RefCounted
## Command destinations shared by army and officer information.
## The secondary field is only present on personnel assignments.

const Realms = preload("res://core/commands/covert_mission.gd")
const BuildingNames = preload("res://core/data/building_names.gd")

# Target categories in the original officer list's descending sort order.
enum Target { FORCE, PERSON, ARMY, FACILITY, CITY, TREASURE, REGION, FUNDS, FOOD }
const TARGET_SORT_SPAN := 1 << 20 # Includes the amount of a resource gift.

var _terrain: CampaignTerrain
var _state: GameState
var _literals: Dictionary
var _unit_suffix: PackedByteArray


func _init(state: GameState, literals: Dictionary, unit_suffix: PackedByteArray) -> void:
	_state = state
	_literals = literals
	_unit_suffix = unit_suffix


func sort_key(army: GameState.Army, secondary := false) -> int:
	var target := _command_target(army, secondary)
	return -1 if target.y < 0 else (Target.FOOD + 1 - target.x) * TARGET_SORT_SPAN - target.y


func text(army: GameState.Army, secondary := false, missing := PackedByteArray()) -> PackedByteArray:
	var target := _command_target(army, secondary)
	if target.y < 0:
		return missing
	return _target_name(target, secondary)


func person_name(id: int) -> PackedByteArray:
	var person: GameState.Person = _state.persons.get(id)
	return person.surname_code + person.given_name_code if person != null else PackedByteArray()


func army_name(army: GameState.Army) -> PackedByteArray:
	return (person_name(army.officers[0]) if not army.officers.is_empty() else PackedByteArray()) + _unit_suffix


static func current_order(army: GameState.Army) -> int:
	return 52 if army.military_status in [4, 7] else army.order_type


static func _site_target(location: int) -> Vector2i:
	return Vector2i(Target.CITY, location) if location < 50 else Vector2i(Target.FACILITY, location - 50)


func _command_target(army: GameState.Army, secondary: bool) -> Vector2i:
	var order := current_order(army)
	var none := Vector2i(-1, -1)
	if secondary:
		if (army.military_flags & 2) == 0:
			return none
		match order:
			23: return _site_target(army.exploration_site)
			24: return Vector2i(Target.PERSON, army.enlistment_target)
			29: return Vector2i(Target.PERSON, army.covert_target)
			32: return Vector2i(Target.FORCE, army.covert_target)
			33: return Vector2i(Target.FORCE, army.gift_target)
			34: return Vector2i(Target.FORCE, army.relief_recipient)
			35: return Vector2i(Target.FORCE, army.prisoner_holder)
			36: return Vector2i(Target.FORCE, army.surrender_recipient)
		return none
	match order:
		21, 22, 39, 51: return _site_target(army.target_building)
		25, 26, 27, 28: return Vector2i(Target.ARMY, army.covert_target)
		30, 31: return _site_target(army.covert_target)
		32: return Vector2i(Target.FORCE, army.covert_other_force)
		33:
			if army.gift_funds > 0:
				return Vector2i(Target.FUNDS, army.gift_funds)
			if army.gift_food > 0:
				return Vector2i(Target.FOOD, army.gift_food)
			return Vector2i(Target.TREASURE, army.gift_treasure)
		34: return _site_target(army.relief_objective)
		35: return Vector2i(Target.PERSON, army.prisoner_request)
		37: return _site_target(army.personnel_site)
		38: return Vector2i(Target.ARMY, army.target_army) if army.target_army >= 0 else _site_target(army.target_building)
		52: return _site_target(army.source_city)
	if order in range(40, 51):
		if _terrain == null:
			_terrain = CampaignTerrain.for_campaign(_state.campaign_id)
		return Vector2i(Target.REGION, army.construction_cell.y * _terrain.width + army.construction_cell.x)
	return none


func _target_name(target: Vector2i, secondary: bool) -> PackedByteArray:
	var id := target.y
	match target.x:
		Target.FORCE:
			var force: GameState.Force = _state.forces.get(id)
			var ruler := Realms.realm_ruler(_state, force.parent_force if force != null else id)
			return person_name(ruler.id) if ruler != null else PackedByteArray()
		Target.PERSON: return person_name(id)
		Target.ARMY: return army_name(_state.armies[id]) if _state.armies.has(id) else PackedByteArray()
		Target.CITY, Target.FACILITY:
			var site := CampaignLoader.exploration_site(_state, id + 50 if target.x == Target.FACILITY else id)
			if site == null:
				return PackedByteArray()
			return site.name_code if secondary else BuildingNames.short_name(site)
		Target.TREASURE:
			return _state.treasures[id].name_code if _state.treasures.has(id) else PackedByteArray()
		Target.FUNDS, Target.FOOD:
			var key := "order_item100_prefix" if target.x == Target.FUNDS else "order_item101_prefix"
			return String(_literals[key]["bytes_hex"]).hex_decode().slice(0, -1) + str(id).to_ascii_buffer()
		Target.REGION:
			var district := CampaignLoader.exploration_site(_state, _terrain.region_location(id))
			if district != null:
				var name: PackedByteArray = district.name_code
				if name.has(0):
					name = name.slice(0, name.find(0))
				return name + String(_literals["region_suffix"]["bytes_hex"]).hex_decode()
	return PackedByteArray()
