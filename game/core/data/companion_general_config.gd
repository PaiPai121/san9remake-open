extends RefCounted
## San9PKHardPara.txt (2014). Indices here are zero-based. Preserve unmapped
## switches and coefficients from the imported table when exporting a campaign.

const THRESHOLDS := ["money", "food", "conscription"]
const FOG := ["city", "facility", "army", "error_percent", "advisor"]
const NUMBERS := {
	16: "companion_year_offset", 21: "companion_ai_disorder", 22: "companion_affinity_coefficient",
	28: "companion_anti_player_coefficient", 29: "companion_coalition_periods",
	31: "ranker_ability_reduction", 32: "ranker_male_cutoff",
}
const BATTLE := {17: "damage", 18: "duel_death_coefficient", 20: "sniping_coefficient", 33: "garrison_capture_coefficient"}
const ECONOMY := {19: "no_office_wage", 30: "siege_decay"}
const FLAGS := {
	14: {0: "train_rankers", 1: "companion_protect_player_prisoners", 2: "companion_ai_group_attack", 3: "companion_advisor_judgment",
		5: "companion_relay_relief", 6: "companion_player_frontier_transport", 7: "companion_no_exploration_healing",
		8: "companion_ai_tribal_formations", 9: "companion_extended_ability_growth",
		14: "companion_ai_treasure_search", 16: "companion_no_personnel_relocation"},
	15: {1: "companion_no_natural_death", 3: "companion_no_ai_discord", 5: "companion_second_tactic",
		6: "companion_personnel_affinity", 8: "companion_no_ai_corps", 10: "companion_no_ai_sabotage",
		11: "companion_no_delegated_support", 14: "companion_tactic_same_family", 15: "companion_proficiency_scaled",
		16: "companion_dynamic_ability_growth", 19: "companion_development_corps_draft", 20: "companion_tactic_naval_training",
		22: "companion_region_cities", 23: "companion_tactic_counter_morale", 24: "companion_tactic_goose_linkage",
		25: "companion_auto_domestic", 27: "companion_leader_inspire", 28: "companion_proficiency_daily_off", 30: "companion_tactic_ability"},
}
const ECONOMY_FLAGS := {
	14: {4: "double_ai_income", 10: "reduce_city_capture_spoils", 13: "unstaffed_decay", 15: "ai_auto_draft"},
	15: {13: "replace_conscription"},
}
const BATTLE_FLAGS := {
	14: {12: "last_city_capture_roll"},
	15: {0: "small_force", 2: "high_officer_death", 4: "large_force", 7: "wounded", 9: "sabotage_burn_food",
		12: "wall_defense", 17: "highest_command", 18: "ranged_garrison", 26: "low_wall_disorder", 29: "commander_death"},
}


static func decode(text: String) -> PackedInt32Array:
	var lines := text.strip_edges().split("\n")
	if lines.size() != 34:
		return []
	var words := PackedInt32Array()
	for i in lines.size():
		var line := lines[i].strip_edges()
		if line.length() > 11 or not line.is_valid_int():
			return []
		var value := line.to_int()
		var bounds := Vector2i(0, 10)
		if i < 9:
			bounds = Vector2i(1 if i % 3 == 0 else words[i - 1], 123)
		elif i < 14:
			bounds = GameState.COMPANION_FOG_RANGES[FOG[i - 9]]
		elif i in [14, 15]:
			bounds = Vector2i(0, 2147483647)
		elif i == 16:
			bounds = Vector2i(-GameState.COMPANION_YEAR_OFFSET_MAX, GameState.COMPANION_YEAR_OFFSET_MAX)
		elif i in BATTLE:
			bounds = GameState.COMPANION_BATTLE_BOUNDS[BATTLE[i]]
		elif i == 19:
			bounds = Vector2i(1, 10)
		elif i in range(23, 28):
			bounds = Vector2i(GameState.TACTIC_ALLOCATION_MIN, GameState.TACTIC_ALLOCATION_MAX)
		elif i == 29:
			bounds = Vector2i(18, 126)
		elif i == 32:
			bounds = Vector2i(0, 100)
		if value < bounds.x or value > bounds.y:
			return []
		words.append(value)
	return words


static func encode(words: PackedInt32Array) -> String:
	var lines := PackedStringArray()
	for value in words:
		lines.append(str(value))
	return "\n".join(lines) + "\n"


static func apply(state: GameState, words: PackedInt32Array) -> void:
	_exchange(state, words, false)
	state.companion_ai_disorder_enabled = true
	if state.companion_personnel_affinity:
		state.companion_ai_captive_enlistment = false


static func from_campaign(state: GameState, preset: PackedInt32Array) -> PackedInt32Array:
	var words := preset.duplicate()
	words.resize(34)
	_exchange(state, words, true)
	return words


static func _exchange(state: GameState, words: PackedInt32Array, saving: bool) -> void:
	for i in 9:
		var points: Array = state.companion_economy[THRESHOLDS[i / 3]]
		if saving:
			words[i] = points[i % 3]
		else:
			points[i % 3] = words[i]
	for i in 5:
		if saving:
			words[9 + i] = state.companion_fog[FOG[i]]
			words[23 + i] = state.companion_tactic_allocation[i]
		else:
			state.companion_fog[FOG[i]] = words[9 + i]
			state.companion_tactic_allocation[i] = words[23 + i]
	for i: int in NUMBERS:
		if saving:
			words[i] = state.get(NUMBERS[i])
		else:
			state.set(NUMBERS[i], words[i])
	for i: int in BATTLE:
		if saving:
			words[i] = state.companion_battle[BATTLE[i]]
		else:
			state.companion_battle[BATTLE[i]] = words[i]
	for i: int in ECONOMY:
		if saving:
			words[i] = state.companion_economy[ECONOMY[i]]
		else:
			state.companion_economy[ECONOMY[i]] = words[i]
	for i in [14, 15]:
		for bit: int in FLAGS[i]:
			var field: String = FLAGS[i][bit]
			if saving:
				words[i] = _set_bit(words[i], bit, state.get(field))
			else:
				state.set(field, bool(words[i] & (1 << bit)))
		_exchange_flags(words, i, state.companion_battle, BATTLE_FLAGS[i], saving)
		_exchange_flags(words, i, state.companion_economy, ECONOMY_FLAGS[i], saving)
	_exchange_flags(words, 14, state.companion_fog, {11: "enabled"}, saving)
	# The original checkbox restores zero-durability capture when checked.
	if saving:
		words[15] = _set_bit(words[15], 21, not state.companion_battle["wall_floor"])
	else:
		state.companion_battle["wall_floor"] = not bool(words[15] & (1 << 21))


static func _exchange_flags(words: PackedInt32Array, i: int, values: Dictionary, fields: Dictionary, saving: bool) -> void:
	for bit: int in fields:
		if saving:
			words[i] = _set_bit(words[i], bit, values[fields[bit]])
		else:
			values[fields[bit]] = bool(words[i] & (1 << bit))


static func _set_bit(word: int, bit: int, enabled: bool) -> int:
	return word | (1 << bit) if enabled else word & ~(1 << bit)
