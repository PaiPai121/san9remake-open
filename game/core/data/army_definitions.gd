extends RefCounted
## Scenario definitions with optional campaign overrides for formations.

const REQUIRED_TACTICS := {8: 15, 9: 16, 10: 17, 11: 18, 21: 12, 22: 13, 23: 14}
const LAND_SORTIE_FORMATION_COUNT := 12
const CATAPULT := 10
const WUHUAN := 16
const QIANG := 17
const TRIBAL_FORMATIONS := [15, WUHUAN, QIANG, 18, 19]

var rank_limits: Array
var rank_titles: Array
var rank_attribute_bonuses: Array
var escape_mount_holders: Array
var title_limits: Array
var formation_metrics: Array
var formation_positions: Array
var formation_names: Array
var formation_descriptions: Array
var formation_column_names: Array
var formation_effect_indices: Array
var formation_costs: Array
var formation_combat: Array
var formation_awareness: Array
var tactic_groups: Array
var tactic_names: Array
var tactic_descriptions: Array
var tactic_column_names: Dictionary
var tactic_strength: Array
var tactic_cooldowns: Array
var tactic_chain: Array
var city_defense_tactics: Array
var _formation_changes: Dictionary
static var _tactic_requirements: Array


static func tactic_learning_requirements() -> Array:
	if _tactic_requirements.is_empty():
		var source: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/original/art/pk-training.json"))
		_tactic_requirements = source["tactics"]["group_and_threshold"]
	return _tactic_requirements


static func learning_threshold(state: GameState, tactic: int) -> int:
	return mini(1500, tactic_override(state, tactic, "tactic_learning", int(tactic_learning_requirements()[tactic][1])))


static func tactic_override(state: GameState, tactic: int, field: String, original: int) -> int:
	if state == null or state.companion_tactic_parameters.is_empty():
		return original
	var overrides: Dictionary = state.companion_tactic_parameters.get(str(tactic), {})
	return int(overrides.get(field, original))


func tactic_power(state: GameState, tactic: int) -> int:
	return mini(30, tactic_parameter(state, tactic, "tactic_power"))


func tactic_interval(state: GameState, tactic: int) -> int:
	return tactic_parameter(state, tactic, "tactic_interval")


func tactic_parameter(state: GameState, tactic: int, field: String) -> int:
	var original: int
	match field:
		"tactic_power": original = int(tactic_strength[tactic])
		"tactic_interval": original = int(tactic_cooldowns[tactic])
		_: original = int(tactic_learning_requirements()[tactic][1])
	return tactic_override(state, tactic, field, original)


static func duel_protected_officer(scenario_id: int, officer_id: int) -> bool:
	return PackedInt32Array(CampaignLoader.scenario_info(scenario_id).rules["duel_protected_officers"]).has(officer_id)


static func scenario_source_file(scenario_id: int) -> String:
	return String(CampaignLoader.scenario_info(scenario_id).rules["source"]).get_file()


func _init(scenario_id: int, state: GameState = null) -> void:
	var data := CampaignLoader.scenario_info(scenario_id).rules
	rank_limits = data["rank_soldier_limits"]
	rank_titles = data["rank_titles"]
	rank_attribute_bonuses = data["rank_attribute_bonuses"]
	escape_mount_holders = data["escape_mount_holders"]
	title_limits = data["title_soldier_limits"]
	formation_metrics = data["formation_metrics"]
	formation_positions = data["formation_positions"]
	formation_names = data["formation_names_hex"]
	formation_descriptions = data["formation_descriptions_hex"]
	formation_column_names = data["formation_column_names_hex"]
	formation_effect_indices = data["formation_effect_indices"]
	formation_costs = data["formation_costs"]
	formation_combat = data["formation_combat"]
	formation_awareness = data["formation_awareness"]
	tactic_groups = data["tactic_groups"]
	tactic_names = data["tactic_names_hex"]
	tactic_descriptions = data["tactic_descriptions_hex"]
	tactic_column_names = data["tactic_column_names_hex"]
	tactic_strength = data["tactic_strength"]
	tactic_cooldowns = data["tactic_cooldowns"]
	tactic_chain = data["tactic_chain"]
	city_defense_tactics = data["city_defense_tactics"]
	if state != null:
		_formation_changes = state.companion_formation_parameters


func soldier_limit(person: GameState.Person, force: GameState.Force) -> int:
	if person.status == 0:
		return int(title_limits[force.rank]) if force.rank >= 0 and force.rank < title_limits.size() else 20000
	return int(rank_limits[person.rank]) if person.rank >= 0 and person.rank < rank_limits.size() else 10000


func remove_rank(person: GameState.Person) -> void:
	set_rank(person, -1)


func set_rank(person: GameState.Person, rank: int) -> void:
	if person.rank == rank:
		return
	if person.rank >= 0:
		_apply_rank_bonus(person, person.rank, -1)
	person.rank = rank
	if rank >= 0:
		_apply_rank_bonus(person, rank, 1)


func _apply_rank_bonus(person: GameState.Person, rank: int, direction: int) -> void:
	var bonus: Array = rank_attribute_bonuses[rank]
	var attributes := int(bonus[0])
	var points := int(bonus[1]) * direction
	if (attributes & 1) != 0:
		person.effective_leadership += points
	if (attributes & 2) != 0:
		person.effective_strength += points
	if (attributes & 4) != 0:
		person.effective_intelligence += points
	if (attributes & 8) != 0:
		person.effective_politics += points


func commander_priority(person: GameState.Person) -> int:
	var valid := person.rank >= 0 and person.rank < rank_limits.size()
	var rank_limit := int(rank_limits[person.rank]) if valid else 10000
	var rank_part := rank_limit / 1000
	var rank_priority := 77 - person.rank if valid and rank_limit > 10000 else 0
	var status_bits := 2 if person.status == 0 else (1 if person.status == 1 else 0)
	return ((((rank_part | (status_bits << 8)) << 8) | rank_priority) << 8) | person.effective_leadership


func formation_parameter(formation: int, field: String) -> int:
	if not _formation_changes.is_empty():
		var changes: Dictionary = _formation_changes.get(str(formation), {})
		if changes.has(field):
			return changes[field]
	match field:
		"speed": return int(formation_metrics[formation])
		"cost": return int(formation_costs[formation])
		"range", "sector": return int(formation_awareness[formation][field])
		"attack_range": return 3 if formation == CATAPULT else (1 if formation in [21, 26] else 2)
		_: return int(formation_combat[formation][field])


func execution_metric(formation: int, ship: int, status: int, order: int, on_water: bool) -> Dictionary:
	var selected := effective_formation(formation, ship, status, order, on_water)
	if selected["error"] != OK:
		return selected
	var index: int = selected["formation"]
	return {"error": OK, "value": 0 if index == -1 else formation_parameter(index, "speed")}


func effective_formation(formation: int, ship: int, status: int, order: int, on_water: bool) -> Dictionary:
	var selected := formation
	if order >= 38 and order <= 52:
		if status >= 5 and status <= 7:
			selected = 27
		elif on_water:
			selected = 20 if ship == -1 else ship
	if selected == -1:
		return {"error": OK, "formation": -1}
	if selected < 0 or selected >= formation_metrics.size():
		return {"error": ERR_INVALID_PARAMETER}
	return {"error": OK, "formation": selected}
