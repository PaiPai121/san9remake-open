extends RefCounted
## Message sequences emitted by daily simulation and command-period events.
## Victory is checked during execution but presented by the ending screen.

const DAILY := [
	"food_exhausted", "garrison_disbanded", "building_capture", "realm_collapsed", "prisoner_released",
	"prisoner_negotiated", "exploration_report", "exploration_healing", "specialist_visit", "penglai",
	"imperial_rite", "guandu", "three_visits", "acting_ruler", "ruler_succeeded", "army_recovered",
	"coalition_expired", "coalition_subjugated", "garrison_tactic_notice", "officer_death",
	"officer_defection", "enlistment_result", "troop_transport_arrival", "raid_treasure_returned",
	"gift_decided", "gift_returned", "diplomatic_interruption", "relief_decided", "surrender_decided",
	"relief_expired", "attack_diplomacy", "duel_notice", "tactic_learned", "officer_growth",
]

const OTHER := [
	"campaign_victory", "bronze_bird_terrace", "red_cliffs", "chained_plot", "qiao_marriage", "sun_marriage",
	"historical_recognition", "coalition_formation", "field_allegiance", "imperial_succession",
	"emperor_death", "court_peerage", "shanyang_gong", "officer_comes_of_age", "garrison_defected",
	"unpaid_wages", "tactic_study", "advisor_scouting",
]


static func is_silent(event: Dictionary) -> bool:
	return (event["type"] == "gift_decided" and not event.has("messages")) or (
			event["type"] == "building_capture" and event.get("messages") == [])


static func validate(event: Dictionary, player_force: int) -> Error:
	var kind: String = event.get("type", "")
	if (kind not in DAILY and kind not in OTHER) or not event.has("messages") or not event.has("square"):
		return ERR_INVALID_PARAMETER
	var expected_types := ["dialog", "report", "dialog", "report"] if kind == "food_exhausted" else ["report"]
	if kind in ["realm_collapsed", "army_recovered", "coalition_expired", "officer_defection", "acting_ruler", "troop_transport_arrival", "raid_treasure_returned", "gift_returned", "tactic_learned", "officer_growth"]:
		expected_types = ["dialog", "report"]
	elif kind in ["campaign_victory", "prisoner_released", "officer_death", "emperor_death", "field_allegiance", "unpaid_wages", "relief_decided", "duel_notice"]:
		expected_types = ["dialog"]
	elif kind == "surrender_decided":
		expected_types = ["dialog", "dialog"] if event["messages"].size() == 2 and event["messages"][1].has("still_id") else ["dialog"]
	elif kind in ["garrison_tactic_notice", "tactic_study", "advisor_scouting"]:
		expected_types = ["officer_dialogue"]
	elif kind == "enlistment_result":
		expected_types = ["officer_dialogue", "report"]
		if not event["messages"].is_empty() and event["messages"][-1].has("still_id"):
			expected_types = ["dialog"] if event["messages"].size() == 1 else ["officer_dialogue", "report", "dialog"]
	elif kind in ["ruler_succeeded", "diplomatic_interruption"]:
		expected_types = ["officer_dialogue", "dialog", "report"]
	elif kind == "officer_comes_of_age":
		expected_types = ["dialog", "officer_dialogue", "report"]
	elif kind == "exploration_healing":
		expected_types = ["dialog", "officer_dialogue", "dialog", "officer_dialogue", "dialog"]
	elif kind == "penglai":
		expected_types = ["dialog", "movie", "officer_dialogue", "dialog", "dialog"]
	elif kind == "bronze_bird_terrace":
		expected_types = ["dialog", "dialog", "dialog"] if event["messages"].size() == 3 else ["dialog"]
	elif kind in ["imperial_rite", "red_cliffs"]:
		expected_types = ["dialog", "movie"]
		for index in range(2, event["messages"].size()):
			expected_types.append("dialog")
	elif kind == "guandu":
		expected_types = ["dialog", "officer_dialogue", "movie", "dialog", "dialog", "dialog", "dialog", "dialog"]
		if event["messages"].size() == 9:
			expected_types.append("dialog")
	var actual_types: Array = event["messages"].map(func(message: Dictionary) -> String: return message.get("type", ""))
	if kind == "building_capture":
		if actual_types.is_empty() or actual_types[0] != "report" or actual_types.slice(2).any(func(item: String) -> bool: return item != "report"):
			return ERR_INVALID_DATA
		if actual_types.size() > 1 and actual_types[1] not in ["report", "dialog"]:
			return ERR_INVALID_DATA
	elif kind == "imperial_succession":
		if event["force"] == player_force:
			if actual_types.is_empty() or actual_types.pop_front() != "officer_dialogue":
				return ERR_INVALID_DATA
		if actual_types.is_empty() or actual_types.any(func(item: String) -> bool: return item != "dialog"):
			return ERR_INVALID_DATA
	elif kind == "prisoner_negotiated":
		if actual_types.is_empty() or actual_types.any(func(item: String) -> bool: return item != "dialog"):
			return ERR_INVALID_DATA
	elif kind == "specialist_visit":
		if actual_types not in [["dialog", "officer_dialogue", "dialog", "officer_dialogue", "dialog"],
				["dialog", "officer_dialogue", "dialog", "officer_dialogue", "officer_dialogue"],
				["dialog", "officer_dialogue", "dialog", "officer_dialogue", "officer_dialogue", "dialog"]]:
			return ERR_INVALID_DATA
	elif kind == "three_visits":
		if actual_types not in [["officer_dialogue"], ["dialog"], ["officer_dialogue", "dialog"], ["dialog", "movie"], ["dialog", "movie", "dialog", "dialog"]]:
			return ERR_INVALID_DATA
	elif kind == "chained_plot":
		if actual_types not in [["dialog"], ["dialog", "movie"], ["dialog", "movie", "officer_dialogue", "dialog"]]:
			return ERR_INVALID_DATA
	elif kind == "coalition_formation":
		if actual_types not in [["dialog"], ["dialog", "officer_dialogue", "dialog", "dialog"]]:
			return ERR_INVALID_DATA
	elif kind == "coalition_subjugated":
		if actual_types != ["dialog", "officer_dialogue", "dialog", "dialog", "report", "report", "report"]:
			return ERR_INVALID_DATA
	elif kind == "court_peerage":
		if actual_types.is_empty() or actual_types.any(func(item: String) -> bool: return item not in ["dialog", "officer_dialogue"]):
			return ERR_INVALID_DATA
	elif kind in ["sun_marriage", "historical_recognition", "shanyang_gong"]:
		if actual_types.size() >= 2 and actual_types[1] == "movie":
			actual_types.remove_at(1)
		if actual_types.is_empty() or actual_types.any(func(item: String) -> bool: return item != "dialog"):
			return ERR_INVALID_DATA
	elif kind == "qiao_marriage":
		if actual_types not in [["dialog", "movie", "dialog", "dialog"], ["dialog", "movie", "dialog", "dialog", "dialog"]]:
			return ERR_INVALID_DATA
	elif kind == "attack_diplomacy":
		if actual_types.is_empty() or actual_types.any(func(item: String) -> bool: return item not in ["dialog", "report", "officer_dialogue"]):
			return ERR_INVALID_DATA
	elif kind == "relief_expired":
		for index in actual_types.size():
			if actual_types[index] != ("dialog" if index % 2 == 0 else "report"):
				return ERR_INVALID_DATA
	elif kind == "gift_decided":
		if not actual_types.is_empty() and actual_types.back() == "report":
			actual_types.pop_back()
		if actual_types.is_empty() or actual_types.any(func(item: String) -> bool: return item != "dialog"):
			return ERR_INVALID_DATA
	elif kind == "exploration_report":
		if actual_types != ["dialog"] and actual_types != ["officer_dialogue", "dialog"]:
			return ERR_INVALID_DATA
	elif kind == "garrison_defected":
		if not actual_types.is_empty() and actual_types[0] == "officer_dialogue":
			actual_types.pop_front()
		if not actual_types.is_empty() and actual_types.back() == "report":
			actual_types.pop_back()
		if actual_types.is_empty() or actual_types.any(func(item: String) -> bool: return item != "dialog"):
			return ERR_INVALID_DATA
	elif actual_types != expected_types:
		return ERR_INVALID_DATA
	return OK
