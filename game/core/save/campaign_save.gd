class_name CampaignSave
extends RefCounted
## Versioned engine-owned campaign saves. Snapshot validation belongs to GameState.

const FORMAT := "san9-remake-campaign"
const VERSION := 138
const Reputation = preload("res://core/rules/reputation.gd")
const Terrain = preload("res://core/data/campaign_terrain.gd")
const TurnOrder = preload("res://core/sim/turn_order.gd")
const GrainMarket = preload("res://core/rules/grain_market.gd")
const GarrisonCoverage = preload("res://core/rules/garrison_coverage.gd")
const SortieMemory = preload("res://core/commands/sortie_memory.gd")

# Forty manual slots and five rotating autosaves. Never retain the campaign itself.
const PREVIEW_LIMIT := 45
static var _previews: Dictionary = {}


static func save_to(state: GameState, path: String, memo := "") -> Error:
	if state == null:
		return ERR_INVALID_PARAMETER
	return _write_snapshot(state, state.to_snapshot(), path, memo)


static func save_document(state: GameState, path: String, memo: String) -> Dictionary:
	var snapshot := state.to_snapshot()
	# Dirty checks compare the live formation history, including entries omitted on disk.
	var baseline := hash(snapshot)
	return {"error": _write_snapshot(state, snapshot, path, memo), "baseline": baseline}


static func _write_snapshot(state: GameState, snapshot: Dictionary, path: String, memo: String) -> Error:
	var target := _absolute_path(path)
	if target.is_empty():
		return ERR_INVALID_PARAMETER
	if OS.has_feature("web") and not OS.is_userfs_persistent():
		return ERR_FILE_CANT_WRITE
	if not state.sortie_memory.is_empty():
		snapshot["sortie_memory"] = SortieMemory.saved_records(state)
	if not _matches_campaign(snapshot) or GameState.from_snapshot(snapshot) == null:
		return ERR_INVALID_DATA
	var error := DirAccess.make_dir_recursive_absolute(target.get_base_dir())
	if error != OK:
		return error
	# Keep staging beside the destination so publishing is a single rename.
	# A file left by an interrupted process never blocks the next attempt.
	var nonce := Crypto.new().generate_random_bytes(16)
	if nonce.size() != 16:
		return ERR_CANT_CREATE
	var pending := target.get_base_dir().path_join(".campaign-save-" + nonce.hex_encode() + ".tmp")
	var file := FileAccess.open(pending, FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	var document := {
		"format": FORMAT,
		"version": VERSION,
		"memo": memo,
		"state": snapshot,
	}
	var text := JSON.stringify(document, "", true, true)
	var wrote := file.store_string(text)
	if wrote:
		file.flush()
	error = file.get_error()
	file.close()
	if not wrote and error == OK:
		error = ERR_FILE_CANT_WRITE
	if error == OK:
		error = DirAccess.rename_absolute(pending, target)
	if error != OK:
		DirAccess.remove_absolute(pending)
	else:
		_remember_preview(text.sha256_text(), _preview_fields(document))
	return error


static func slot_preview(path: String) -> Dictionary:
	# Same-second replacements and browser rollbacks can reuse both size and mtime.
	var bytes := FileAccess.get_file_as_bytes(path)
	if bytes.is_empty():
		return {}
	var digest := HashingContext.new()
	digest.start(HashingContext.HASH_SHA256)
	digest.update(bytes)
	var key := digest.finish().hex_encode()
	if not _previews.has(key):
		var projected: Variant = null
		if OS.has_feature("web") and path.begins_with("user://"):
			var bridge := JavaScriptBridge.get_interface("san9Preview")
			if bridge != null:
				projected = bridge.project(ProjectSettings.globalize_path(path))
		var parser := JSON.new()
		if parser.parse(projected if projected is String else bytes.get_string_from_utf8()) != OK:
			return {}
		var fields := _preview_fields(parser.data)
		if fields.is_empty():
			return {}
		_remember_preview(key, fields)
	var preview: Dictionary = _previews[key].duplicate(true)
	preview["modified"] = FileAccess.get_modified_time(path)
	return preview


static func _remember_preview(key: String, fields: Dictionary) -> void:
	if fields.is_empty():
		return
	if _previews.size() >= PREVIEW_LIMIT and not _previews.has(key):
		_previews.erase(_previews.keys()[0])
	_previews[key] = fields


static func _preview_fields(data: Variant) -> Dictionary:
	if not data is Dictionary or data.get("format") != FORMAT or not data.get("state") is Dictionary:
		return {}
	if not GameState._integer(data.get("version")) or data.version < 1 or data.version > VERSION:
		return {}
	var snapshot: Dictionary = data["state"]
	if not snapshot.get("forces") is Array or not snapshot.get("persons") is Array or not data.get("memo", "") is String:
		return {}
	if _matching_definition(snapshot).is_empty():
		return {}
	for field in ["player_force", "year", "month", "day", "head_mode", "difficulty"]:
		if not GameState._integer(snapshot.get(field)):
			return {}
	var story: Variant = snapshot.get("story_mode", GameState.StoryMode.HISTORICAL)
	if not GameState._integer(story) or int(story) not in GameState.StoryMode.values():
		return {}
	if snapshot.month < 1 or snapshot.month > 12 or snapshot.day < 1 or snapshot.day > 30 or snapshot.forces.is_empty():
		return {}
	var owner := int(snapshot.player_force)
	if owner not in range(-1, 50):
		return {}
	var ruler := -1
	var flag := Vector2i(-1, -1)
	for force: Variant in snapshot.forces:
		if not force is Dictionary or not GameState._integer(force.get("id")):
			return {}
		if force.id == owner:
			for field in ["ruler", "color", "emblem"]:
				if not GameState._integer(force.get(field)):
					return {}
			ruler = int(force.ruler)
			if ruler < 0:
				return {}
			flag = Vector2i(int(force.color), int(force.emblem))
			break
	var portrait := -1
	var name := ""
	# Observers and defeated players may have no force. A force that still
	# exists must reference an actual officer, just as in GameState.
	var found_ruler := false
	for person: Variant in snapshot.persons:
		if not person is Dictionary or not GameState._integer(person.get("id")):
			return {}
		if person.id == ruler:
			found_ruler = true
			if not GameState._integer(person.get("portrait")):
				return {}
			portrait = int(person.portrait)
			for field in ["surname_code", "given_name_code"]:
				var code: Variant = person.get(field)
				if not code is String or not GameState.is_hex_bytes(code):
					return {}
				name += code
			break
	if ruler >= 0 and not found_ruler:
		return {}
	return {
		"scenario": int(snapshot.scenario_id), "head_mode": int(snapshot.head_mode),
		"date": [int(snapshot.year), int(snapshot.month), int(snapshot.day)],
		"difficulty": int(snapshot.difficulty), "story_mode": int(story),
		"portrait": portrait, "name": name, "flag": flag, "memo": str(data.get("memo", "")),
	}


static func load_from(path: String) -> Dictionary:
	var target := _absolute_path(path)
	if target.is_empty():
		return {"error": ERR_INVALID_PARAMETER}
	var file := FileAccess.open(target, FileAccess.READ)
	if file == null:
		return {"error": FileAccess.get_open_error()}
	var text := file.get_as_text()
	var error := file.get_error()
	file.close()
	if error != OK:
		return {"error": error}
	var parser := JSON.new()
	if parser.parse(text) != OK:
		return {"error": ERR_FILE_CORRUPT}
	var data: Variant = parser.data
	if not data is Dictionary:
		return {"error": ERR_FILE_CORRUPT}
	if data.get("format") != FORMAT:
		return {"error": ERR_FILE_UNRECOGNIZED}
	var version: Variant = data.get("version")
	if not GameState._integer(version):
		return {"error": ERR_FILE_CORRUPT}
	version = int(version)
	if version < 1 or version > VERSION:
		return {"error": ERR_UNAVAILABLE}
	if not data.get("state") is Dictionary or not _matches_campaign(data["state"]):
		return {"error": ERR_FILE_CORRUPT}
	if version < VERSION:
		var migrated := _migrate_older(data["state"], int(version))
		if migrated.is_empty():
			return {"error": ERR_FILE_CORRUPT}
		data["state"] = migrated
	return _restore(data["state"], version)


static func _restore(snapshot: Dictionary, version: int) -> Dictionary:
	var state := GameState.from_snapshot(snapshot)
	if state == null:
		return {"error": ERR_FILE_CORRUPT}
	if version < 5:
		for force_id: int in state.forces:
			state.forces[force_id].reputation = Reputation.calculate(state, force_id)
	if version < 28 and state.is_command_phase():
		state.command_force_order = TurnOrder.for_campaign(state)
	if version < 69:
		var terrain := Terrain.for_campaign(state.campaign_id)
		for site: GameState.Facility in state.facilities.values():
			if GarrisonCoverage.can_cover(site) and not terrain.building_rects.has(site.id + 50):
				GarrisonCoverage.refresh(state, terrain)
				break
	# Older campaigns can already have detachments en route to a defected post.
	var repaired := preload("res://core/sim/garrison_capture.gd").redirect_field_returns(state)
	if repaired["error"] != OK:
		return repaired
	return {"error": OK, "state": state}


## Older saves predate the regional dialogue background; version 1 also
## predates development orders, so their flags still equal scenario values.
static func _migrate_older(old: Dictionary, version: int) -> Dictionary:
	var result := old.duplicate(true)
	if version < 138:
		result["companion_leader_inspire"] = false
	if version < 137:
		result["companion_ai_group_attack"] = false
	if version < 136:
		result["companion_region_cities"] = false
	if version < 135:
		result["companion_dynamic_ability_growth"] = false
	if version < 134:
		var armies: Variant = result.get("armies", [])
		if not armies is Array:
			return {}
		for row: Variant in armies:
			if row is Dictionary:
				row["route_waypoint"] = -1
	if version < 133:
		result["companion_player_frontier_transport"] = false
	if version < 132:
		result["companion_relay_relief"] = false
		result["companion_relay_retry_day"] = {}
	if version < 131:
		result["companion_ai_captive_enlistment"] = false
	if version < 130:
		result["companion_no_natural_death"] = false
		result["companion_year_offset"] = 0
	if version < 129:
		result["companion_ai_field_formation"] = false
	if version < 128:
		result["companion_ai_timed_departure"] = false
		result["companion_ai_tribal_formations"] = false
	if version < 127:
		result["companion_friendship_table"] = false
	if version < 124:
		result["companion_personnel_affinity"] = false
	if version < 123:
		result["companion_diplomatic_affinity"] = false
	if version < 122:
		result["companion_discord_true_actor"] = false
		result["companion_instigation_hide_notice"] = false
		result["companion_instigation_preserve_loyalty"] = false
	if version < 120:
		result["companion_personality_offense"] = false
	if version < 119:
		result["companion_officer_tiers"] = {}
		result["companion_friendships"] = {}
		result["companion_experience_limit"] = 0
		if not result.get("cities") is Array:
			return {}
		for city: Variant in result["cities"]:
			if not city is Dictionary:
				return {}
			city["attack_neighbors"] = city.get("attack_neighbors", [])
			city["attack_day_limit"] = city.get("attack_day_limit", 0)
			if version < 118:
				city["max_order"] = 1000
				city["max_garrison"] = 500000
				city["resident_merchant"] = false
	if version < 117:
		result["companion_formation_parameters"] = {}
	if version < 116:
		result["companion_tactic_parameters"] = {}
	if version < 115:
		result["companion_no_delegated_support"] = false
		result["companion_development_corps_draft"] = false
	if version < 114:
		result["companion_no_exploration_healing"] = false
		result["companion_no_personnel_relocation"] = false
	if version < 113:
		result["companion_extended_ability_growth"] = false
	if version < 112:
		result["companion_ai_treasure_search"] = false
	if version < 106:
		result["completed_beast_sites"] = []
	if version < 111:
		if not result.get("forces") is Array:
			return {}
		for row: Variant in result["forces"]:
			if not row is Dictionary:
				return {}
			row["scholar_audiences"] = []
			if version < 110:
				row["cai_yan_returned"] = false
			if version < 109:
				row["diviner_visited"] = false
			if version < 105:
				row["merchant_bans"] = 0
	if version < 104:
		result["completed_monuments"] = []
		result["completed_treasure_rites"] = []
	if version < 8:
		result["armies"] = []
	var reference := CampaignLoader.region_reference(int(result["scenario_id"]))
	if version < 110:
		result["cai_yan_concluded"] = reference.get("cai_yan_concluded", false)
	var scenario_id := int(result["scenario_id"])
	var date := CampaignLoader.scenario_start_date(scenario_id)
	if version < 88:
		result["companion_advisor_judgment"] = false
	if version < 87:
		if not result.get("armies") is Array:
			return {}
		for row: Variant in result["armies"]:
			if not row is Dictionary:
				return {}
			row["study_tactic"] = -1
			if version < 86:
				row["diplomatic_destination"] = [-1, -1]
	if version < 85:
		result["companion_no_ai_discord"] = false
		result["companion_no_ai_sabotage"] = false
		result["companion_no_ai_corps"] = false
		result["companion_protect_player_prisoners"] = false
	if version < 84:
		result["shanyang_gong_completed"] = reference.get("shanyang_gong_completed", false)
	if version < 83:
		result["historical_recognitions"] = reference.get("historical_recognitions", []).duplicate()
		if reference.get("han_dynasty_abolished", false):
			result["han_dynasty_abolished"] = true
	if version < 82:
		result["sun_marriage_completed"] = CampaignLoader.sun_marriage_at_opening(scenario_id, date)
	if version < 81:
		result["qiao_marriage_completed"] = CampaignLoader.qiao_marriage_at_opening(scenario_id, date)
	if version < 80:
		result["companion_sortie_memory"] = false
		result["sortie_memory"] = {}
	if version < 79:
		result["chained_plot_stage"] = CampaignLoader.chained_plot_at_opening(scenario_id, date)
	if version < 78:
		result["three_visits_stage"] = CampaignLoader.three_visits_at_opening(scenario_id, date)
		result["three_visits_started"] = -1
	if version < 77:
		var battles := CampaignLoader.historical_battles_at_opening(scenario_id, date)
		result["red_cliffs_completed"] = battles["red_cliffs_completed"]
		if version < 76:
			result["guandu_completed"] = battles["guandu_completed"]
	if version < 75:
		result["companion_ai_diplomatic_ranking"] = false
		result["ai_diplomatic_order"] = []
	if version < 74:
		result["companion_auto_domestic"] = false
	if version < 73:
		result["bronze_bird_terrace_completed"] = reference.get("bronze_bird_terrace_completed", false)
		if not result.get("armies") is Array:
			return {}
		for row: Variant in result["armies"]:
			if not row is Dictionary:
				return {}
			row["exploration_choice"] = GameState.ExplorationChoice.NONE
	if version < 72:
		result["imperial_rite_completed"] = reference.get("imperial_rite_completed", false)
	if version < 71:
		if not result.get("persons") is Array:
			return {}
		for row: Variant in result["persons"]:
			if not row is Dictionary or not GameState._integer(row.get("id")):
				return {}
			if int(row["id"]) not in range(800, 850) or row.get("character_key") != int(row["id"]) + 100:
				continue
			if not row.get("skill_levels") is Array:
				return {}
			var levels: Array = row["skill_levels"]
			for tactic in levels.size():
				if levels[tactic] == 1:
					levels[tactic] = 2
			row["tactic_count"] = levels.count(2)
	if version >= 70:
		return result
	var initial := CampaignLoader.load_campaign(old["campaign_id"])
	if version < 70:
		result["story_mode"] = GameState.StoryMode.HISTORICAL
	if version < 67:
		result["companion_economy"] = GameState.DEFAULT_COMPANION_ECONOMY.duplicate(true)
	if version < 66:
		result.merge({"train_rankers": true, "ranker_ability_reduction": 0, "ranker_male_cutoff": 35})
		var recommendation: Variant = result.get("trainee_recommendation", {})
		if recommendation is Dictionary and not recommendation.is_empty():
			var candidate: Variant = recommendation.get("candidate")
			if not candidate is Dictionary or not GameState._integer(candidate.get("portrait")):
				return {}
			candidate["female"] = int(candidate["portrait"]) >= 821
	if version < 63:
		if not result.get("persons") is Array:
			return {}
		for row: Variant in result["persons"]:
			if not row is Dictionary or not GameState._integer(row.get("id")):
				return {}
			var original: GameState.Person = initial.persons.get(int(row["id"]))
			if original == null:
				return {}
			row.merge({"ambition": original.ambition, "lifespan": original.lifespan})
	if not result.get("forces") is Array:
		return {}
	for row: Variant in result["forces"]:
		if not row is Dictionary:
			return {}
		row.merge({"corps_policy": -1, "corps_target_force": -1, "corps_target_site": -1})
	if version < 60:
		result["trainee_recommendation"] = {}
	if version < 59:
		result["chronicle"] = []
	if version < 58:
		result["progress_log"] = []
	if version < 57:
		result["show_other_force_orders"] = initial.show_other_force_orders
	if version < 55:
		if not result.get("armies") is Array:
			return {}
		for row: Variant in result["armies"]:
			if not row is Dictionary:
				return {}
			row.merge({"surrender_recipient": -1, "surrender_roll": -1})
	if version < 54:
		if not result.get("forces") is Array or not result.get("armies") is Array:
			return {}
		for row: Variant in result["forces"]:
			if not row is Dictionary:
				return {}
			row.merge({"relief_periods": 0, "relief_target": -1})
		for row: Variant in result["armies"]:
			if not row is Dictionary:
				return {}
			row.merge({"relief_recipient": -1, "relief_objective": -1, "relief_roll": -1})
	if version < 53:
		result["foreign_stores"] = {}
		if not result.get("armies") is Array:
			return {}
		for row: Variant in result["armies"]:
			if not row is Dictionary:
				return {}
			row.merge({"gift_target": -1, "gift_funds": 0, "gift_food": 0, "gift_treasure": -1, "gift_roll": -1})
	if version < 52:
		if not result.get("armies") is Array:
			return {}
		for row: Variant in result["armies"]:
			if not row is Dictionary:
				return {}
			row["raid_treasure"] = -1
	if version < 51:
		result["battle_deaths_enabled"] = false
	if version < 50:
		result["show_other_force_tactics"] = initial.show_other_force_tactics
	if version < 49 and result.has("armies"):
		if not result["armies"] is Array:
			return {}
		for row: Variant in result["armies"]:
			if not row is Dictionary:
				return {}
			row["construction_cell"] = [-1, -1]
	if version < 47:
		result["treasures"] = GameState._encode_records(initial.treasures, GameState.TREASURE_FIELDS)
	if version < 45:
		result["imperial_succession_pending"] = false
		result["han_dynasty_abolished"] = initial.han_dynasty_abolished
	if version < 44:
		if not result.get("persons") is Array:
			return {}
		for row: Variant in result["persons"]:
			if not row is Dictionary or not GameState._integer(row.get("id")) or not initial.persons.has(int(row["id"])):
				return {}
			row["kinship_group"] = initial.persons[int(row["id"])].kinship_group
	if version < 43:
		if not result.get("cities") is Array:
			return {}
		for row: Variant in result["cities"]:
			if not row is Dictionary or not GameState._integer(row.get("id")) or not initial.cities.has(int(row["id"])):
				return {}
			row["defense_tactic"] = initial.cities[int(row["id"])].defense_tactic
	if version < 40 and result.has("armies"):
		if not result["armies"] is Array:
			return {}
		for row: Variant in result["armies"]:
			if not row is Dictionary:
				return {}
			row["covert_target"] = row.get("covert_site", row.get("sabotage_site", -1))
			row.erase("covert_site")
			if version < 39:
				row["covert_roll"] = row.get("sabotage_roll", -1)
				row.erase("sabotage_site")
				row.erase("sabotage_roll")
			if version < 37:
				row["enlistment_target"] = -1
				row["enlistment_roll"] = -1
	if version < 36:
		if not result.get("persons") is Array:
			return {}
		for row: Variant in result["persons"]:
			if not row is Dictionary:
				return {}
			row["rewarded"] = false
	if version < 35:
		if not result.get("cities") is Array:
			return {}
		for row: Variant in result["cities"]:
			if not row is Dictionary:
				return {}
			if not row.has("trade_done"):
				row["trade_done"] = false
			if not row.has("recruitment_done"):
				row["recruitment_done"] = false
	if version < 32 and result.has("armies"):
		if not result["armies"] is Array:
			return {}
		for row: Variant in result["armies"]:
			if not row is Dictionary:
				return {}
			if not row.has("target_army"):
				row["target_army"] = -1
	if version < 31:
		if not GameState._integer(result.get("month")) or int(result["month"]) not in range(1, 13):
			return {}
		initial.month = int(result["month"])
		initial.rng.seed = hash(result.get("rng_state"))
		GrainMarket.refresh(initial)
		if not result.has("grain_price"):
			result["grain_price"] = initial.grain_price
		if not result.get("cities") is Array:
			return {}
		for row: Variant in result["cities"]:
			if not row is Dictionary or not GameState._integer(row.get("id")) or not initial.cities.has(int(row["id"])):
				return {}
			if not row.has("merchant_available"):
				row["merchant_available"] = initial.cities[int(row["id"])].merchant_available
	if version < 30:
		result["scenario_countdown"] = initial.scenario_countdown
	if version < 28:
		result["command_force_order"] = []
	if version < 27:
		result["period_start_pending"] = false
	if version < 26:
		if not result.get("persons") is Array:
			return {}
		for row: Variant in result["persons"]:
			if not row is Dictionary or not GameState._integer(row.get("id")) or not initial.persons.has(int(row["id"])):
				return {}
			var initial_person: GameState.Person = initial.persons[int(row["id"])]
			row["honor"] = initial_person.honor
			row["home_site"] = initial_person.home_site
	for added: Array in [[23, "repair_done", "repair_special_pairs"], [22, "training_done", "training_special_pairs"]]:
		if version >= int(added[0]):
			continue
		for group: String in ["cities", "facilities"]:
			if not result.get(group) is Array:
				return {}
			for row: Variant in result[group]:
				if not row is Dictionary or not row.has("id") or not initial.get(group).has(int(row["id"])):
					return {}
				var was_done: bool = initial.get(group)[int(row["id"])].get(added[1])
				if was_done and (result.get("year") != initial.year or result.get("month") != initial.month or result.get("day") != initial.day):
					return {} # The older save cannot establish whether a reset occurred.
				row[added[1]] = was_done
		result[added[2]] = initial.get(added[2]).duplicate(true)
	if version < 21:
		if not result.get("persons") is Array:
			return {}
		for row: Variant in result["persons"]:
			if not row is Dictionary or not row.has("status") or not (row["status"] is int or row["status"] is float) or row["status"] != int(row["status"]):
				return {}
			if int(row["status"]) == 4:
				return {} # Earlier saves did not retain a prisoner's original force.
			row["prisoner_force"] = -1
	if version < 20:
		if not result.get("facilities") is Array:
			return {}
		for row: Variant in result["facilities"]:
			if not row is Dictionary or not row.has("id") or not initial.facilities.has(int(row["id"])) or not row.get("officers") is Array:
				return {}
			var facility: GameState.Facility = initial.facilities[int(row["id"])]
			var officers: Array[int] = []
			for officer: Variant in row["officers"]:
				if not (officer is int or officer is float) or officer != int(officer):
					return {}
				officers.append(int(officer))
			if officers != facility.officers and not officers.is_empty():
				return {} # Older formats did not save the commander's flag.
			row["commander"] = facility.commander if not officers.is_empty() else -1
	if version < 19:
		if not result.get("persons") is Array:
			return {}
		for row: Variant in result["persons"]:
			if not row is Dictionary or not row.has("id") or not initial.persons.has(int(row["id"])) or not row.get("skill_levels") is Array:
				return {}
			if row["skill_levels"].size() == 31:
				row["skill_levels"].append_array(initial.persons[int(row["id"])].skill_levels.slice(31))
			elif row["skill_levels"].size() != 41:
				return {}
	if version < 18:
		if not result.get("persons") is Array:
			return {}
		for row: Variant in result["persons"]:
			if not row is Dictionary or not row.has("id") or not initial.persons.has(int(row["id"])):
				return {}
			row["formation_position"] = initial.persons[int(row["id"])].formation_position
	if version < 17:
		if not result.get("persons") is Array:
			return {}
		for row: Variant in result["persons"]:
			if not row is Dictionary or not row.has("id") or not initial.persons.has(int(row["id"])):
				return {}
			row["emblem"] = initial.persons[int(row["id"])].emblem
	if version < 16:
		result["player_army_returned"] = false
	if version < 15:
		if not result.get("facilities") is Array:
			return {}
		for row: Variant in result["facilities"]:
			if not row is Dictionary or not row.has("id") or not initial.facilities.has(int(row["id"])):
				return {}
			var facility: GameState.Facility = initial.facilities[int(row["id"])]
			row["extended_attack_range"] = facility.extended_attack_range
			row["fortified_coverage"] = facility.fortified_coverage
	if version < 14:
		for group: String in ["cities", "facilities"]:
			if not result.get(group) is Array:
				return {}
			for row: Variant in result[group]:
				if not row is Dictionary:
					return {}
				row["combat_target"] = -1
	if version < 13:
		result["combat_intensity"] = 0
		for group: String in ["cities", "facilities"]:
			if not result.get(group) is Array:
				return {}
			var initial_group: Dictionary = initial.get(group)
			for row: Variant in result[group]:
				if not row is Dictionary or not row.has("id") or not initial_group.has(int(row["id"])):
					return {}
				row["status_days"] = initial_group[int(row["id"])].status_days
	if version < 12:
		if not result.get("cities") is Array:
			return {}
		for row: Variant in result["cities"]:
			if not row is Dictionary or not row.has("id") or not initial.cities.has(int(row["id"])):
				return {}
			var city: GameState.City = initial.cities[int(row["id"])]
			if version < 11:
				row["formation"] = city.formation
			row["extended_attack_range"] = city.extended_attack_range
			row["fortified_coverage"] = city.fortified_coverage
	if version < 24:
		if not result.get("armies") is Array:
			return {}
		for row: Variant in result["armies"]:
			if not row is Dictionary or not GameState._integer(row.get("order_type")):
				return {}
			# Older versions could not create a personnel exploration order.
			if int(row.get("order_type", -1)) == 23:
				return {}
			row["personnel_days"] = 0
			row["exploration_roll"] = -1
	if version < 25:
		if not result.get("armies") is Array:
			return {}
		for row: Variant in result["armies"]:
			if not row is Dictionary or not GameState._integer(row.get("order_type")) or not GameState._integer(row.get("source_city")):
				return {}
			row["personnel_site"] = int(row["source_city"]) if int(row["order_type"]) == 23 else -1
	if version < 33:
		if not result.get("armies") is Array:
			return {}
		for row: Variant in result["armies"]:
			if not row is Dictionary or not GameState._integer(row.get("order_type")):
				return {}
			if not row.has("exploration_site"):
				row["exploration_site"] = row.get("personnel_site", -1) if int(row["order_type"]) == 23 else -1
	if version < 13:
		if not result.get("armies") is Array:
			return {}
		for row: Variant in result["armies"]:
			if not row is Dictionary:
				return {}
			row["status_days"] = 0
			row["combat_target"] = -1
			row["order_elapsed"] = 0
	if version < 9:
		if not result.get("armies") is Array:
			return {}
		for row: Variant in result["armies"]:
			if not row is Dictionary:
				return {}
			row["target_city"] = -1
	if version < 10:
		if not result.get("armies") is Array:
			return {}
		for row: Variant in result["armies"]:
			if not row is Dictionary:
				return {}
			row["waypoint"] = -1
			row["movement_delay"] = 0
			row["heading"] = 4
	if version == 1:
		if not old.get("cities") is Array:
			return {}
		for row: Variant in result["cities"]:
			if not row is Dictionary or not row.has("id") or not initial.cities.has(int(row["id"])):
				return {}
			var city: GameState.City = initial.cities[int(row["id"])]
			row["commerce_done"] = city.commerce_done
			row["agriculture_done"] = city.agriculture_done
		result["commerce_special_pairs"] = initial.commerce_special_pairs.duplicate(true)
		result["agriculture_special_pairs"] = initial.agriculture_special_pairs.duplicate(true)
	if version < 3:
		result["patrol_comment_outside"] = initial.patrol_comment_outside.duplicate(true)
		result["patrol_comment_hidden_outside"] = initial.patrol_comment_hidden_outside
	if not result.get("forces") is Array:
		return {}
	for row: Variant in result["forces"]:
		if not row is Dictionary or not row.has("id") or not initial.forces.has(int(row["id"])):
			return {}
		if version < 48:
			row["captive_ruler"] = -1
		var force: GameState.Force = initial.forces[int(row["id"])]
		if version < 29:
			row["ai_rival_force"] = force.ai_rival_force
		if version < 7:
			row["parent_force"] = force.parent_force
			row["relation_flags"] = force.relation_flags
			row["relations"] = force.relations.hex_encode()
			row["relation_link"] = force.relation_link
		if version < 4:
			row["has_country_name"] = force.has_country_name
			row["country_name_code"] = force.country_name_code.hex_encode()
		if version < 5:
			row["base_reputation"] = force.base_reputation
			row["outside_support"] = force.outside_support
			row["reputation"] = force.reputation
	if version < 5:
		result["emperor_facility"] = initial.emperor_facility
		result["seal_holder"] = initial.seal_holder
		if not result.get("facilities") is Array:
			return {}
		for row: Variant in result["facilities"]:
			if not row is Dictionary or not row.has("id") or not initial.facilities.has(int(row["id"])):
				return {}
			var facility: GameState.Facility = initial.facilities[int(row["id"])]
			row["military_status"] = facility.military_status
			row["military_flags"] = facility.military_flags
			row["order_type"] = facility.order_type
	if not result.get("persons") is Array:
		return {}
	for row: Variant in result["persons"]:
		if not row is Dictionary or not GameState._integer(row.get("id")):
			return {}
		if version < 13:
			var person: GameState.Person = initial.persons.get(int(row["id"]))
			if person == null:
				return {}
			row["proficiency_talents"] = person.proficiency_talents
			if version < 6:
				row["timer_days"] = person.timer_days
	if not result.get("armies") is Array or not result.get("facilities") is Array:
		return {}
	for row: Variant in result["armies"]:
		if not row is Dictionary:
			return {}
		if version < 47:
			row["exploration_discovery"] = -1
		if version < 46:
			row["prisoner_request"] = -1
			row["prisoner_holder"] = -1
		if version < 41:
			if not row.has("target_city"):
				return {}
			row["target_building"] = row["target_city"]
			row.erase("target_city")
		if version < 42:
			row["covert_other_force"] = -1
	if version < 41:
		for row: Variant in result["facilities"]:
			if not row is Dictionary or not GameState._integer(row.get("id")):
				return {}
			var facility: GameState.Facility = initial.facilities.get(int(row["id"]))
			if facility == null:
				return {}
			row["formation"] = facility.formation
	return result


static func _matching_definition(snapshot: Dictionary) -> Dictionary:
	var id: Variant = snapshot.get("campaign_id")
	var scenario: Variant = snapshot.get("scenario_id")
	if not id is String or id.is_empty() or id.contains("/") or id.contains("\\") or not GameState._integer(scenario):
		return {}
	var definition := CampaignLoader.campaign_definition(id)
	if definition.get("id") != id or definition.get("scenario") != scenario:
		return {}
	return definition


static func _matches_campaign(snapshot: Dictionary) -> bool:
	var definition := _matching_definition(snapshot)
	if definition.is_empty():
		return false
	var terrain := Terrain.for_save_check(definition["id"])
	return terrain != null and _matches_map(snapshot, terrain, bool(definition.get("nationwide", false)))


## Saved building state may change during play. Its placement comes from the
## campaign terrain used by both pathfinding and rendering.
static func _matches_map(snapshot: Dictionary, terrain: CampaignTerrain, nationwide: bool) -> bool:
	var building_rects := terrain.building_rects
	var districts := terrain.construction_districts
	var seen := {}
	var initial_count := 0
	for group: String in ["cities", "facilities"]:
		if not snapshot.get(group) is Array:
			return false
		var limit := 50 if group == "cities" else 200
		var offset := 0 if group == "cities" else 50
		for row: Variant in snapshot[group]:
			if not row is Dictionary or not GameState._integer(row.get("id")):
				return false
			var id: int = int(row["id"])
			var key := id + offset
			if id < 0 or id >= limit or seen.has(key):
				return false
			seen[key] = true
			var cells: Variant = row.get("cell_rect")
			var center: Variant = row.get("cell")
			if not cells is Array or cells.size() != 4 or not center is Array or center.size() != 2:
				return false
			var rect: Rect2i
			if building_rects.has(key):
				rect = building_rects[key]
				initial_count += 1
			else:
				var type: Variant = row.get("building_type")
				if not districts.has(key) or row.get("name_code") != districts[key]["name_hex"]:
					return false
				var parent := int(districts[key]["city"])
				if snapshot.get("companion_region_cities") == true and GameState.COMPANION_DISTRICT_CITIES.has(id + offset):
					var destination: int = GameState.COMPANION_DISTRICT_CITIES[id + offset]
					if seen.has(parent) and seen.has(destination):
						parent = destination
				if row.get("city") != parent:
					return false
				if not GameState._integer(type) or int(type) not in range(6, 17):
					return false
				if not GameState._integer(center[0]) or not GameState._integer(center[1]):
					return false
				var cell := Vector2i(int(center[0]), int(center[1]))
				if cell.x not in range(terrain.width) or cell.y not in range(terrain.height):
					return false
				if terrain.region_location(cell.y * terrain.width + cell.x) != key:
					return false
				rect = terrain.construction_rect(int(type), cell)
			var footprint := Terrain.cell_footprint(rect)
			var origin := rect.get_center() / 5
			for axis in 2:
				if not GameState._integer(cells[axis]) or int(cells[axis]) != footprint.position[axis]:
					return false
				if not GameState._integer(cells[axis + 2]) or int(cells[axis + 2]) != footprint.size[axis]:
					return false
				if not GameState._integer(center[axis]) or int(center[axis]) != origin[axis]:
					return false
	if initial_count == building_rects.size():
		return true
	# The new-game setup leaves these two original positions vacant until the
	# island group becomes active. All other original buildings are required.
	return nationwide and initial_count == building_rects.size() - 2 \
		and not seen.has(CampaignLoader.WA_CITY) and not seen.has(CampaignLoader.WA_PORT + 50) \
		and snapshot.get("forces") is Array and not snapshot["forces"].any(func(row: Variant) -> bool:
			return row is Dictionary and row.get("id") == CampaignLoader.WA_FORCE)


static func _absolute_path(path: String) -> String:
	if path.is_empty() or path.get_file().is_empty():
		return ""
	if path.begins_with("user://"):
		return ProjectSettings.globalize_path(path)
	if path.is_absolute_path() and not path.contains("://"):
		return path
	return ""
