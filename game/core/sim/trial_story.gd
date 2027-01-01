extends RefCounted
## Story rules registered for campaigns whose opening and ending are wired.

const RULES := {
	"trial_01": preload("res://core/sim/xuzhou_trial.gd"),
	"trial_02": preload("res://core/sim/yuan_shu_trial.gd"),
	"trial_03": preload("res://core/sim/puyang_trial.gd"),
	"trial_04": preload("res://core/sim/lu_bu_trial.gd"),
	"trial_05": preload("res://core/sim/wan_trial.gd"),
	"trial_06": preload("res://core/sim/hebei_trial.gd"),
	"trial_07": preload("res://core/sim/guandu_trial.gd"),
	"trial_08": preload("res://core/sim/xuchang_trial.gd"),
	"trial_09": preload("res://core/sim/red_cliffs_trial.gd"),
	"trial_10": preload("res://core/sim/hefei_trial.gd"),
	"trial_11": preload("res://core/sim/jiangling_trial.gd"),
	"trial_12": preload("res://core/sim/xiangyang_trial.gd"),
	"trial_13": preload("res://core/sim/jiangxia_trial.gd"),
	"trial_14": preload("res://core/sim/cao_revenge_trial.gd"),
	"trial_15": preload("res://core/sim/red_cliffs_rematch.gd"),
	"trial_16": preload("res://core/sim/yiling_trial.gd"),
	"trial_17": preload("res://core/sim/shu_yiling_trial.gd"),
	"trial_18": preload("res://core/sim/yizhou_rebellion_trial.gd"),
	"trial_19": preload("res://core/sim/tianshui_trial.gd"),
	"trial_20": preload("res://core/sim/southern_campaign_trial.gd"),
	"trial_21": preload("res://core/sim/changan_trial.gd"),
	"trial_22": preload("res://core/sim/shu_yiling_rematch.gd"),
	"trial_23": preload("res://core/sim/shu_xiangyang_trial.gd"),
	"trial_24": preload("res://core/sim/han_restoration_trial.gd"),
	"trial_25": preload("res://core/sim/xiapi_breakout_trial.gd"),
	"trial_26": preload("res://core/sim/ye_succession_trial.gd"),
	"trial_27": preload("res://core/sim/lu_bu_guandu_trial.gd"),
	"trial_28": preload("res://core/sim/jianye_finale_trial.gd"),
}
const FINALES := {"trial_06": 0, "trial_07": 0, "trial_08": 0, "trial_14": 1, "trial_15": 1, "trial_16": 1,
	"trial_22": 2, "trial_23": 2, "trial_24": 2, "trial_28": 3}
const VICTORY_TRACKS := {"trial_22": 26, "trial_23": 26, "trial_24": 26, "trial_28": 26}
const OPENING_ORDERS := ["trial_17", "trial_23", "trial_27", "trial_28"]
const FIELD_ENCOUNTERS := ["trial_04", "trial_06", "trial_07", "trial_08", "trial_09", "trial_11", "trial_12", "trial_14", "trial_17"]
const GARRISON_ENCOUNTERS := ["trial_09", "trial_10", "trial_17", "trial_23", "trial_27", "trial_28"]
const DEFEAT_EVENTS := ["trial_09", "trial_13", "trial_16"]
const ARRIVAL_EVENTS := ["trial_13", "trial_16", "trial_25"]
const CAPTURE_EVENTS := ["trial_26", "trial_28"]
const COLLAPSE_EVENTS := ["trial_03", "trial_07"]


static func rules(state: GameState) -> GDScript:
	return RULES.get(state.campaign_id)


static func army_defeated(state: GameState, terrain: RefCounted, defeated: GameState.Army, victor: int) -> Dictionary:
	if state.campaign_id in ["trial_18", "trial_20"]:
		return rules(state).army_defeated(state, terrain, defeated, victor)
	if state.campaign_id in DEFEAT_EVENTS:
		return rules(state).army_defeated(state, terrain, defeated)
	return {"error": OK, "events": []}
