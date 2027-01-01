extends "res://presentation/menu/exit_options.gd"
## The same game menu is usable from the native menu bar, mouse, or touch.

const Preferences := preload("res://presentation/game_preferences.gd")
const Definitions := preload("res://core/data/army_definitions.gd")
const WorldEdit := preload("res://core/commands/world_edit.gd")
const GeneralConfig := preload("res://core/data/companion_general_config.gd")
const CityConfig := preload("res://core/data/companion_city_config.gd")
const CombatConfig := preload("res://core/data/companion_combat_config.gd")
const OfficerConfig := preload("res://core/data/companion_officer_config.gd")
const TITLE := "c075a4c6a6f1ab51" # 優化伴侶
const BACK := "aaf0a65e"
const TRAINING := "a470a74cb0f6be69"
const OFFICERS_AND_TRAINING := "aa5ab14ebb50b0f6be69" # 武將與培養
const DYNAMIC_ABILITY_GROWTH := "b0caba41afe0a44fa6a8aaf8" # 動態能力成長
const EXTENDED_ABILITY_GROWTH := "bc57a55baa5ab14eafe0a44fa457adad" # 增加武將能力上限
const EXPLORATION_HEALING := "b854a4eeb5d8a6efc0f8b6cb" # 禁止華佗療傷
const PERSONNEL_RELOCATION := "b854a4eeaa5ab14eadb8bdd5" # 禁止武將飛調
const OFFICER_CONFIGURATION := "aa5ab14eb074b86d" # 武將配置
const EXPERIENCE_LIMIT := "baebb669bcf4bd6dabd7a457adad" # 精進熟練度上限
const COMPATIBILITY_ADAPTATION := "acdba9caa650a4c6" # 相性同化
const ECONOMY := "b867c0d9bdd5bee3"
const NO_OFFICE_WAGE := "b54ca978c0efadc4b853" # 無官爵俸祿
const SIEGE_DECAY := "abb0bed4a4baac46b049b4ee" # 城戰內政衰減
const ECONOMY_TOGGLES := {
	"replace_conscription": "a74ca7d0a448a466a4a3b2d6a55b", # 兵役人口不累加
	"ai_auto_draft": "b971b8a3a6dbb0cabc78a74c", # 電腦自動徵兵
	"reduce_city_capture_spoils": "b4eea4d6aab1ae61a7f0b3b4b3a3a5aba9d2c0f2bffac2b3", # 減少玩家攻陷都市所獲錢糧
	"unstaffed_decay": "b54ca675b14eb3a3a5aba4baac46b049b4ee", # 無守將都市內政衰減
	"reduced_construction_discount": "b4eea4d6c0e7b379aabaabd8b35da7e9a6a9", # 減少營造的建設折扣
}
const SHORTCUTS := "a7d6b1b6c1e4"
const BATCH_EXPLORATION := "a7e5b671b1b4afc1"
const BATCH_ENLISTMENT := "a7e5b671b56eb165"
const BATCH_TACTICS := "a7e5b671ad70b2a4"
const FULL_MAP_PICKER := "adabc57caaaba5f3a7b9bee3aaed" # 重疊物件完整表
const AUTO_DOMESTIC := "a6dbb0caa4baac46" # 自動內政
const AI_DIPLOMATIC_RANKING := "b971b8a3a57ea5e6b1c6a657" # 電腦外交排名
const ADVISOR_JUDGMENT := "ad78ae76a750c25fbbddb4bca44f20313130" # 軍師判斷需智力 110
const AI_RULES := "b971b8a3a6e6acb0" # 電腦行為
const DEPARTURE_RULES := "a558a9babb50b1cfb4a9" # 出征與救援
const YEAR_OFFSET := "acf6a67eb0beb2be" # 紀年偏移
const NO_NATURAL_DEATH := "aa5ab14eb9d8a952a4a3ad50a8adac47" # 武將壽命不致身故
const VISION := "bed4aaa7b067c3fa" # 戰爭迷霧
const TACTICS := "a74caa6bb56fb0ca" # 兵法發動
const TACTIC_OPTIONS := {
	"companion_tactic_ability": "b2ceb276b4bca44fbc76c554b56fb0ca", # 統率智力影響發動
	"companion_tactic_counter_morale": "a468aef0bc76c554a4cfc0bba74caa6b", # 士氣影響反擊兵法
	"companion_tactic_naval_training": "a4f4ad78a7deb34ebc76c554b56fb0ca", # 水軍技術影響發動
	"companion_tactic_same_family": "a650a874aa5aa44fa74caa6bb373c4e2", # 同系武力兵法連攜
	"companion_tactic_goose_linkage": "b6ada6e6b07da74caa6bb373c4e2", # 雁行陣兵法連攜
	"companion_second_tactic": "b2c4a447a74caa6b", # 第二兵法
	"companion_leader_inspire": "a767a544b3a3b7feb9aabb52", # 君主都督鼓舞
}
const TACTIC_SIZE := "aa5ab14ea448bcc6ab59bcc6" # 武將人數係數
const PROFICIENCY := "bcf4bd6dabd7" # 熟練度
const PROFICIENCY_OPTIONS := {
	"companion_proficiency_scaled": "a4c0c0c9bc57a55bbcf4bd6dabd7", # 分檔增加熟練度
	"companion_proficiency_daily_off": "b0b1a4eea5e6bed4a843a4e9bcf4bd6dabd7bc57aaf8", # 停止交戰每日熟練度增長
	"companion_proficiency_tactic_bonus": "b56fb0cabb50b373c4e2bcf4bd6dabd7a55ba6a8", # 發動與連攜熟練度加成
	"companion_proficiency_siege_formation": "abf6b07da7ceadada8eea7f0abb0bcf4bd6dabd7", # 按陣形限制攻城熟練度
}
const BATTLE := "bed4b0abb5b2bae2" # 戰鬥結算
const TACTIC_DATA := "a74caa6bb8eaaec6" # 兵法資料
const TACTIC_FIELDS := {"tactic_power": "abc2a44f", "tactic_interval": "b56fb0cab6a1b96a", "tactic_learning": "b2dfb16fbcf4bd6dabd7"}
const FORMATION_DATA := "b07da7ceb8eaaec6" # 陣形資料
const FORMATION_FIELDS := {
	"attack": "b9efb3a1b6a4", "siege": "b9efa675a74c", "wall": "b9efabb0bec0", "defense": "a675b3c6a44f",
	"speed": "bef7b0caa44f", "cost": "b64fa5ce", "attack_range": "ae67b57b", "range": "b5f8b65a", "sector": "b5f8a8a4",
}
const CITY_DATA := "b3a3a5abb8eaaec6" # 都市資料
const CONFIG_LABELS := {"cities": "b3a3a5abb074b86d", "formations": "b07da7ceb074b86d", "tactics": "a74caa6bb074b86d", "officers": "aa5ab14eb074b86dc0c9", "general": "b371a5ceb074b86d"}
const CONFIG_TITLES := {"cities": "都市配置", "formations": "陣形配置", "tactics": "兵法配置", "officers": "武將配置檔", "general": "通用配置"}
const CONFIG_FILENAMES := {"cities": "San9PKHardCity.txt", "formations": "San9PKHardArray.txt", "tactics": "San9PKHardSkill.txt", "officers": "San9PKHardPerson.txt", "general": "San9PKHardPara.txt"}
const CONFIG_IMPORT := "b6d7a44a"
const CONFIG_EXPORT := "b6d7a558"
const CONFIG_AUTO_APPLY := "b773a7bda6dbb0caae4da5ce"
const CONFIG_APPLY := "ae4da5cea477b8fca44ab074b86d"
const CITY_CAPS := {
	"max_garrison": "a74cbcc6a457adada15db855a15e", # 兵數上限（萬）
	"max_order": "a5c1a4dfa457adada15da6caa15e", # 民心上限（百）
	"max_durability": "ad40a45ba457adada15da6caa15e", # 耐久上限（百）
	"commerce_max": "b0d3b77ea457adada15da6caa15e", # 商業上限（百）
	"agriculture_max": "b67dbec1a457adada15da6caa15e", # 開墾上限（百）
	"attack_day_limit": "b3ccaaf8b669a7f0a4e9bcc6", # 最長進攻日數
}
const CITY_TRAITS := {"resident_merchant": "b0d3a448b160be6e", "fortified_coverage": "b8a8a5db", "extended_attack_range": "ae67a578"}
const DEFENSE_TACTIC := "a675abb0a74caa6b" # 守城兵法
const CITY_LINKS := "a7f0a8bec3f6ab59" # 攻防關係
const CITY_LINK := "be46abb0" # 鄰城
const NO_TACTIC := "b54c"
const PREVIOUS_PAGE := "a457a440adb6"
const NEXT_PAGE := "a455a440adb6"
const RESTORE_VALUES := "abecb45fadecadc8"
const RECORDS_PER_PAGE := 11
const TACTIC_DAMAGE := "a74caa6bb6cbae60ab59bcc6" # 兵法傷害係數
const SNIPING_COEFFICIENT := "aafdc0bbbef7b276ab59bcc6" # 阻擊機率係數
const DEATH_RULES := "b07da460bb50ab52b8b8" # 陣亡與俘虜
const DUEL_DEATH := "b3e6ac44b07da460ab59bcc6" # 單挑陣亡係數
const GARRISON_CAPTURE := "b3cca46aab52b8b8ab59bcc6" # 最大俘虜係數
const DEATH_OPTIONS := {
	"high_officer_death": "b0aaafe0a44faa5ab14ea569b07da460", # 高能力武將可陣亡
	"commander_death": "b3a1b6a4a544b14ea569b07da460", # 部隊主將可陣亡
	"last_city_capture_roll": "b7c0a460b6d5a44fabf6b160b357ab52b8b8", # 滅亡勢力按常規俘虜
	"execution_reputation_loss": "b342b1d9ab52b8b8a6a9ab48b1e6", # 處斬俘虜扣信望
}
const BATTLE_VALUES := {"damage": TACTIC_DAMAGE, "sniping_coefficient": SNIPING_COEFFICIENT,
	"duel_death_coefficient": DUEL_DEATH, "garrison_capture_coefficient": GARRISON_CAPTURE}
const BATTLE_LABELS := {
	"large_force": "a74cbcc6bb50b2ceb276bc57a55ba74caa6bb6cbae60", # 兵數與統率增加兵法傷害
	"small_force": "a4d6a74cb4eea4d6a74caa6bb6cbae60", # 少兵減少兵法傷害
	"ranged_garrison": "bbb7b57ba74caa6bb9efb35dac49b4eeb6cb", # 遠程兵法對設施減傷
	"wounded": "b4eea4d6bed4b0abb6cba74cb276", # 減少戰鬥傷兵率
	"wall_defense": "b4a3b0aaad40a45bb4b6a8beab59bcc6", # 提高耐久普防係數
	"highest_command": "b3ccb0aab2ceb276ad70bae2b4b6b371a7f0a8be", # 最高統率計算普通攻防
	"sniping": "bdd5bee3aafdc0bbbef7b276", # 調整阻擊機率
	"wall_floor": "bed4b0abbedac249ad40a45bab4faf64a440c249", # 戰鬥據點耐久保留一點
	"low_wall_disorder": "a743ad40a45ba9f6b3b4b256b6c3", # 低耐久易陷混亂
	"sabotage_burn_food": "bf4ea669bc57a55bbf4ea74cc2b3aec4aa47", # 燒夷增加燒兵糧效果
}
const VISION_LABELS := {
	"city": "b3a3a5abb5f8b3a5", # 都市視野
	"facility": "b35dac49b5f8b3a5", # 設施視野
	"army": "b3a1b6a4b5f8b3a5", # 部隊視野
	"error_percent": "a74ca44fa6f4ad70bb7eae74a248", # 兵力估計誤差％
	"advisor": "ad78ae76b977c4b5ab59bcc6", # 軍師預警係數
}
signal general_configured
signal vision_changed
signal city_changed(id: int, coverage_changed: bool)
signal cities_configured(ids: Array[int])
signal officer_configuration_requested
const AI_RULE_LABELS := {
	"companion_no_ai_discord": "b854a4eeb971b8a3c2f7b6a1", # 禁止電腦離間
	"companion_no_ai_sabotage": "b854a4eeb971b8a3bf4ea669", # 禁止電腦燒夷
	"companion_no_ai_corps": "b854a4eeb971b8a3b9baa4c0ad78b9ce", # 禁止電腦劃分軍團
	"companion_protect_player_prisoners": "ab4fc540aab1ae61ab52b8b8", # 保護玩家俘虜
	"companion_ai_treasure_search": "b971b8a3a569b1b4afc1c45faaab", # 電腦可探索寶物
	"companion_no_delegated_support": "b854a4eea965a5f4ad78b9cebfe9b065a94db1cfb4a9", # 禁止委任軍團輸送和救援
	"companion_development_corps_draft": "adabb5f8a4baac46ad78b9cea569bc78a74c", # 重視內政軍團可徵兵
	"companion_discord_true_actor": "c2f7b6a1b4a6a5dca6e6b0cab6d5a44f", # 離間揭示行動勢力
	"companion_instigation_hide_notice": "ac79a8a5c1f4a568b14bb0d3b04fbffd", # 流言隱去密商記錄
	"companion_instigation_preserve_loyalty": "ac79a8a5a4a3a6a9aa5ab14ea9beb8db", # 流言不扣武將忠誠
	"companion_diplomatic_affinity": "c3d8bb50c455adb0a6d2bc7ba767a544acdba9ca", # 贈與勸降考慮君主相性
	"companion_personnel_affinity": "acdba9cabc76c554b56eb165a94dc2f7b6a1", # 相性影響登庸和離間
	"companion_ai_captive_enlistment": "b971b8a3b56eb165aab1ae61ab52b8b8", # 電腦登庸玩家俘虜
	"companion_personality_offense": "a9caaee6bc76c554b669a7f0", # 性格影響進攻
}
const DISORDER_LABEL := "b971b8a3b6c3bed4ab59bcc6" # 電腦亂戰係數
const DEPARTURE_LABELS := {
	"companion_ai_group_attack": "b971b8a3b873a7f0", # 電腦群攻
	"companion_ai_field_formation": "bdd5bee3a658a7f0b3a5bed4bd73a6a8", # 調整合攻野戰編成
	"companion_ai_timed_departure": "a8f3bdd5b971b8a3a558a9baa4e9b4c1", # 協調電腦出征日期
	"companion_ai_tribal_formations": "b971b8a3a569b1c4a5ceb2a7a5c1b1dab07da7ce", # 電腦可採用異民族陣形
	"companion_relay_relief": "b971b8a3b1b5a44fb1cfb4a9", # 電腦接力救援
	"companion_player_frontier_transport": "b9efaab1ae61c3e4b9d2adabc249a5aca74c", # 對玩家邊境重點布兵
	"companion_ai_disorder_enabled": "b971b8a3b6c3bed4a750a977", # 電腦亂戰判定
}
const COALITION_VALUES := {"companion_anti_player_coefficient": "a4cfaab1ae61a650b7f9ab59bcc6", # 反玩家同盟係數
	"companion_coalition_periods": "a650b7f9b4c1adada15da6afa15e"} # 同盟期限（旬）
const FORMATION_TACTICS := "a6dbb0cab074b86da74caa6b" # 自動配置兵法
const SORTIE_MEMORY := "b2d5b6a4b04fbed0" # 組隊記憶
const THRESHOLDS := {"money": "b8eaaaf7a4c0b96ac249", "food": "a74cc2b3a4c0b96ac249", "conscription": "a74ca7d0a4c0b96ac249"}

var _state: GameState
var _edit_parameter: Callable
var _page := "main"
var _first_parameter_record := 0
var _edited_record := 0
var _parameter_kind := "tactics"
var _parameter_records: Array[int] = []
var _city_link_slot := 0
var _city_link_page := 0
var _city_link_targets: Array[int] = []
var _config_file := FileDialog.new()
var _web_import: JavaScriptObject


func _ready() -> void:
	selected.connect(_change)
	_config_file.access = FileDialog.ACCESS_FILESYSTEM
	_config_file.use_native_dialog = true
	_config_file.transient = true
	_config_file.exclusive = true
	_config_file.file_selected.connect(_config_selected)
	add_child(_config_file)


func show_settings(state: GameState = null, edit_parameter := Callable()) -> void:
	_state = state
	_edit_parameter = edit_parameter
	_show_page("main")


func _show_page(page: String) -> void:
	_page = page
	var title := TITLE
	var rows: Array[PackedByteArray] = []
	match page:
		"main":
			rows = [_toggle(SHORTCUTS, Preferences.companion_shortcuts_enabled()),
				_toggle(BATCH_EXPLORATION, Preferences.companion_multi_exploration_enabled()),
				_toggle(BATCH_ENLISTMENT, Preferences.companion_batch_enlistment_enabled()),
				_toggle(FULL_MAP_PICKER, Preferences.companion_full_map_picker_enabled())]
			if _state != null:
				rows.append_array([_line(OFFICERS_AND_TRAINING), _line(ECONOMY)])
				if _state.head_mode in [0, 1]:
					rows.append(_toggle(AUTO_DOMESTIC, _state.companion_auto_domestic))
					rows.append(_toggle(AI_DIPLOMATIC_RANKING, _state.companion_ai_diplomatic_ranking))
				rows.append(_value(YEAR_OFFSET, _state.companion_year_offset))
				rows.append_array([_line(TACTICS), _line(VISION)])
				rows.append(_toggle(ADVISOR_JUDGMENT, _state.companion_advisor_judgment))
				rows.append(_line(AI_RULES))
			else:
				for label: String in CONFIG_LABELS.values():
					rows.append(_line(label))
			rows.append(_toggle(BATCH_TACTICS, Preferences.companion_batch_tactics_enabled()))
			if _state != null:
				rows.append(_toggle(SORTIE_MEMORY, _state.companion_sortie_memory))
			rows.append(_toggle(FORMATION_TACTICS, Preferences.companion_formation_tactics_enabled()))
		"training":
			title = OFFICERS_AND_TRAINING
			rows = [_toggle(TRAINING, _state.train_rankers), _value("a470a74cafe0a44fab59bcc6", _state.ranker_ability_reduction),
				_value("a86ba9caa750a977aaf9c265", _state.ranker_male_cutoff),
				_toggle(EXTENDED_ABILITY_GROWTH, _state.companion_extended_ability_growth),
				_toggle(EXPLORATION_HEALING, _state.companion_no_exploration_healing),
				_toggle(PERSONNEL_RELOCATION, _state.companion_no_personnel_relocation)]
			var limit := _state.companion_experience_limit
			rows.append(_value(EXPERIENCE_LIMIT, limit) if limit > 0 else _line(EXPERIENCE_LIMIT + "a15dabecb45da15e"))
			rows.append(_value(COMPATIBILITY_ADAPTATION, _state.companion_affinity_coefficient))
			rows.append(_line(CONFIG_LABELS["officers"]))
			if WorldEdit.available(_state):
				rows.append(_line(OFFICER_CONFIGURATION))
			rows.append(_toggle(DYNAMIC_ABILITY_GROWTH, _state.companion_dynamic_ability_growth))
			rows.append(_line(CONFIG_LABELS["general"]))
			rows.append(_toggle(NO_NATURAL_DEATH, _state.companion_no_natural_death))
		"ai_rules":
			title = AI_RULES
			for field: String in AI_RULE_LABELS:
				rows.append(_toggle(AI_RULE_LABELS[field], _state.get(field)))
			for field: String in COALITION_VALUES:
				rows.append(_value(COALITION_VALUES[field], _state.get(field)))
			rows.append(_line(DEPARTURE_RULES))
		"departure_rules":
			title = DEPARTURE_RULES
			for field: String in DEPARTURE_LABELS:
				rows.append(_toggle(DEPARTURE_LABELS[field], _state.get(field)))
			rows.append(_value(DISORDER_LABEL, _state.companion_ai_disorder))
		"vision":
			title = VISION
			rows = [_toggle(VISION, _state.companion_fog["enabled"])]
			for field: String in VISION_LABELS:
				rows.append(_value(VISION_LABELS[field], _state.companion_fog[field]))
		"tactics":
			title = TACTICS
			rows = [_line(TACTIC_SIZE)]
			for field: String in TACTIC_OPTIONS:
				rows.append(_toggle(TACTIC_OPTIONS[field], _state.get(field)))
			rows.append_array([_line(FORMATION_DATA), _line(TACTIC_DATA), _line(DEATH_RULES), _line(PROFICIENCY), _line(BATTLE)])
		"parameter_list":
			title = {"tactics": TACTIC_DATA, "formations": FORMATION_DATA, "cities": CITY_DATA}[_parameter_kind]
			var definitions := Definitions.new(_state.scenario_id)
			for index in range(_first_parameter_record, _parameter_page_end()):
				var id := _parameter_records[index]
				match _parameter_kind:
					"cities": rows.append(_line(_state.cities[id].name_code.hex_encode()))
					"formations": rows.append(_line(definitions.formation_names[id]))
					_: rows.append(_line(definitions.tactic_names[id]))
			if _first_parameter_record > 0:
				rows.append(_line(PREVIOUS_PAGE))
			if _parameter_page_end() < _parameter_records.size():
				rows.append(_line(NEXT_PAGE))
			rows.append(_line(CONFIG_LABELS[_parameter_kind]))
		"config_exchange":
			title = CONFIG_LABELS[_parameter_kind]
			rows = [_line(CONFIG_IMPORT + title), _line(CONFIG_EXPORT + title), _toggle(CONFIG_AUTO_APPLY, Preferences.companion_config_auto_apply(_parameter_kind))]
			if _state != null:
				rows.append(_line(CONFIG_APPLY))
		"parameter_edit":
			var definitions := Definitions.new(_state.scenario_id, _state)
			var formation := _parameter_kind == "formations"
			var names := definitions.formation_names if formation else definitions.tactic_names
			var fields := FORMATION_FIELDS if formation else TACTIC_FIELDS
			title = names[_edited_record]
			for field: String in fields:
				var value := definitions.formation_parameter(_edited_record, field) if formation else definitions.tactic_parameter(_state, _edited_record, field)
				rows.append(_value(fields[field], value))
			rows.append(_line(RESTORE_VALUES))
		"city_edit":
			var city: GameState.City = _state.cities[_edited_record]
			title = city.name_code.hex_encode()
			for field: String in CITY_CAPS:
				var units: Vector3i = WorldEdit.COMPANION_CITY_CAPS[field]
				var value := int(city.get(field)) / units.z
				rows.append(_value(CITY_CAPS[field], value) if value > 0 else _line(CITY_CAPS[field] + "a15dabecb45da15e"))
			for field: String in CITY_TRAITS:
				rows.append(_toggle(CITY_TRAITS[field], city.get(field)))
			rows.append(_line(DEFENSE_TACTIC + "a15d" + _city_tactic_name(city.defense_tactic) + "a15e"))
			rows.append(_line(CITY_LINKS))
		"city_defense":
			title = DEFENSE_TACTIC
			for tactic: int in WorldEdit.COMPANION_CITY_TACTICS:
				var name := _city_tactic_name(tactic)
				rows.append(_toggle(name, true) if _state.cities[_edited_record].defense_tactic == tactic else _line(name))
		"city_links":
			title = CITY_LINKS
			var slots := WorldEdit.city_neighbor_slots(_state, _state.cities[_edited_record])
			for index in slots.size():
				rows.append(_line(CITY_LINK + str(index + 1).to_ascii_buffer().hex_encode() + "a15d" + _city_link_name(slots[index]) + "a15e"))
			rows.append(_line(RESTORE_VALUES))
		"city_link_target":
			title = CITY_LINK
			var end := mini(_city_link_page + RECORDS_PER_PAGE, _city_link_targets.size())
			for index in range(_city_link_page, end):
				rows.append(_line(_city_link_name(_city_link_targets[index])))
			if _city_link_page > 0:
				rows.append(_line(PREVIOUS_PAGE))
			if end < _city_link_targets.size():
				rows.append(_line(NEXT_PAGE))
		"tactic_size":
			title = TACTIC_SIZE
			for band in _state.companion_tactic_allocation.size():
				rows.append(_value(tactic_size_label(band), _state.companion_tactic_allocation[band]))
		"battle":
			title = BATTLE
			rows = [_value(TACTIC_DAMAGE, _state.companion_battle["damage"])]
			for field: String in BATTLE_LABELS:
				rows.append(_toggle(BATTLE_LABELS[field], _state.companion_battle[field]))
			rows.append(_value(SNIPING_COEFFICIENT, _state.companion_battle["sniping_coefficient"]))
		"proficiency":
			title = PROFICIENCY
			for field: String in PROFICIENCY_OPTIONS:
				rows.append(_toggle(PROFICIENCY_OPTIONS[field], _state.get(field)))
		"death_rules":
			title = DEATH_RULES
			rows = [_value(DUEL_DEATH, _state.companion_battle["duel_death_coefficient"]),
				_value(GARRISON_CAPTURE, _state.companion_battle["garrison_capture_coefficient"])]
			for field: String in DEATH_OPTIONS:
				rows.append(_toggle(DEATH_OPTIONS[field], _state.companion_battle[field]))
		"economy":
			title = ECONOMY
			rows = [_toggle("bc57aaf8a4c0c0c9", _state.companion_economy["enabled"]),
				_toggle("b971b8a3a55badbfbffac2b3", _state.companion_economy["double_ai_income"])]
			for label: String in THRESHOLDS.values():
				rows.append(_line(label))
			for field: String in ECONOMY_TOGGLES:
				rows.append(_toggle(ECONOMY_TOGGLES[field], _state.companion_economy[field]))
			rows.append(_toggle("add7a5bfa661b0eca9d2c4ddb3a3a5ab", _state.companion_region_cities)) # 修正地域所屬都市
			rows.append(_value(SIEGE_DECAY, _state.companion_economy["siege_decay"]))
			rows.append(_line(CITY_DATA))
			rows.append(_value(NO_OFFICE_WAGE, _state.companion_economy["no_office_wage"]))
		_:
			title = THRESHOLDS[page]
			for index in 3:
				rows.append(_value("b2c4" + str(index + 1).to_ascii_buffer().hex_encode() + "add3a4c0b96ac249", _state.companion_economy[page][index]))
	rows.append(_line(BACK))
	var error := open_choices(rows, _line(title), rows.size() - 1)
	if error != OK:
		push_error("Cannot open Companion settings: %s" % error_string(error))
	elif page == "config_exchange" and Preferences.companion_config(_parameter_kind).is_empty():
		_buttons[1].disabled = _state == null
		_buttons[2].disabled = true
		if _state != null:
			_buttons[3].disabled = true


func _change(index: int) -> void:
	if index == _buttons.size() - 1:
		match _page:
			"main": pass
			"departure_rules": _show_page("ai_rules")
			"parameter_edit", "city_edit": _show_page("parameter_list")
			"city_defense", "city_links": _show_page("city_edit")
			"city_link_target": _show_page("city_links")
			"config_exchange": _show_page("main" if _state == null else ("training" if _parameter_kind in ["officers", "general"] else "parameter_list"))
			"parameter_list": _show_page("economy" if _parameter_kind == "cities" else "tactics")
			"tactic_size", "battle", "proficiency", "death_rules": _show_page("tactics")
			_: _show_page("economy" if _page in THRESHOLDS else "main")
		return
	match _page:
		"main":
			if _state == null and index in range(4, 4 + CONFIG_LABELS.size()):
				_parameter_kind = CONFIG_LABELS.keys()[index - 4]
				_show_page("config_exchange")
				return
			if index == _buttons.size() - (4 if _state != null else 3):
				var saved := Preferences.toggle_companion_batch_tactics()
				if saved != OK:
					push_error("Cannot save the batch tactics preference: %s" % error_string(saved))
				_show_page("main")
				return
			if _state != null and index == _buttons.size() - 3:
				_state.companion_sortie_memory = not _state.companion_sortie_memory
				_show_page("main")
				return
			if index == _buttons.size() - 2:
				var saved := Preferences.toggle_companion_formation_tactics()
				if saved != OK:
					push_error("Cannot save the formation tactic preference: %s" % error_string(saved))
				_show_page("main")
				return
			if _state != null and index == _buttons.size() - 5:
				_show_page("ai_rules")
				return
			if _state != null and index == _buttons.size() - 6:
				_state.companion_advisor_judgment = not _state.companion_advisor_judgment
				_show_page("main")
				return
			if _state != null and index == _buttons.size() - 7:
				_show_page("vision")
				return
			if _state != null and index == _buttons.size() - 8:
				_show_page("tactics")
				return
			if _state != null and index == _buttons.size() - 9:
				await _edit_parameter.call("year_offset")
				_show_page("main")
				return
			if index == 6:
				_state.companion_auto_domestic = not _state.companion_auto_domestic
				_show_page("main")
				return
			if index == 7:
				_state.companion_ai_diplomatic_ranking = not _state.companion_ai_diplomatic_ranking
				_state.ai_diplomatic_order.clear()
				_show_page("main")
				return
			if index in [4, 5]:
				_show_page("training" if index == 4 else "economy")
				return
			var error: Error
			match index:
				0: error = Preferences.set_companion_shortcuts(not Preferences.companion_shortcuts_enabled())
				1: error = Preferences.toggle_companion_multi_exploration()
				2: error = Preferences.toggle_companion_batch_enlistment()
				3: error = Preferences.toggle_companion_full_map_picker()
			if error != OK:
				push_error("Cannot save the Companion preference: %s" % error_string(error))
		"training":
			if index == _buttons.size() - 2:
				_state.companion_no_natural_death = not _state.companion_no_natural_death
			elif index == _buttons.size() - 4:
				_state.companion_dynamic_ability_growth = not _state.companion_dynamic_ability_growth
			elif index == _buttons.size() - 3:
				_parameter_kind = "general"
				_show_page("config_exchange")
				return
			elif index == 0:
				_state.train_rankers = not _state.train_rankers
			elif index == 3:
				_state.companion_extended_ability_growth = not _state.companion_extended_ability_growth
			elif index == 4:
				_state.companion_no_exploration_healing = not _state.companion_no_exploration_healing
			elif index == 5:
				_state.companion_no_personnel_relocation = not _state.companion_no_personnel_relocation
			elif index == 6:
				await _edit_parameter.call("experience_limit")
			elif index == 7:
				await _edit_parameter.call("affinity_coefficient")
			elif index == 8:
				_parameter_kind = "officers"
				_show_page("config_exchange")
				return
			elif index == 9:
				officer_configuration_requested.emit()
				return
			else:
				await _edit_parameter.call("ability" if index == 1 else "male_cutoff")
		"ai_rules":
			if index == AI_RULE_LABELS.size() + COALITION_VALUES.size():
				_show_page("departure_rules")
				return
			elif index < AI_RULE_LABELS.size():
				var field: String = AI_RULE_LABELS.keys()[index]
				_state.set(field, not _state.get(field))
				if field == "companion_personality_offense" and _state.companion_personality_offense:
					_state.companion_attack_groups = GameState.DEFAULT_COMPANION_ATTACK_GROUPS.duplicate(true)
				elif field == "companion_ai_captive_enlistment" and _state.companion_ai_captive_enlistment:
					_state.companion_personnel_affinity = false
				elif field == "companion_personnel_affinity" and _state.companion_personnel_affinity:
					_state.companion_ai_captive_enlistment = false
			else:
				await _edit_parameter.call(COALITION_VALUES.keys()[index - AI_RULE_LABELS.size()])
		"departure_rules":
			if index == DEPARTURE_LABELS.size():
				await _edit_parameter.call("companion_ai_disorder")
			else:
				var field: String = DEPARTURE_LABELS.keys()[index]
				_state.set(field, not _state.get(field))
		"vision":
			if index == 0:
				_state.companion_fog["enabled"] = not _state.companion_fog["enabled"]
			else:
				await _edit_parameter.call(VISION_LABELS.keys()[index - 1])
			vision_changed.emit()
		"tactics":
			if index == 0:
				_show_page("tactic_size")
				return
			if index in [TACTIC_OPTIONS.size() + 1, TACTIC_OPTIONS.size() + 2]:
				var formation := index == TACTIC_OPTIONS.size() + 1
				_open_parameters("formations" if formation else "tactics", range(GameState.EDITABLE_FORMATION_COUNT if formation else GameState.EDITABLE_TACTIC_COUNT))
				return
			if index == TACTIC_OPTIONS.size() + 3:
				_show_page("death_rules")
				return
			if index == TACTIC_OPTIONS.size() + 4:
				_show_page("proficiency")
				return
			if index == TACTIC_OPTIONS.size() + 5:
				_show_page("battle")
				return
			var field: String = TACTIC_OPTIONS.keys()[index - 1]
			_state.set(field, not _state.get(field))
		"parameter_list":
			if index == _buttons.size() - 2:
				_show_page("config_exchange")
				return
			var id := _first_parameter_record + index
			var end := _parameter_page_end()
			if id < end:
				_edited_record = _parameter_records[id]
				_show_page("city_edit" if _parameter_kind == "cities" else "parameter_edit")
				return
			_first_parameter_record += -RECORDS_PER_PAGE if _first_parameter_record > 0 and id == end else RECORDS_PER_PAGE
		"config_exchange":
			_show_page("config_exchange")
			match index:
				0, 1: _choose_config_file(index == 1)
				2:
					var saved := Preferences.set_companion_config(_parameter_kind, Preferences.companion_config(_parameter_kind), not Preferences.companion_config_auto_apply(_parameter_kind))
					if saved != OK:
						OS.alert(error_string(saved), CONFIG_TITLES[_parameter_kind])
					_show_page("config_exchange")
				3:
					var records: Variant = _decode_config(Preferences.companion_config(_parameter_kind))
					if records.is_empty():
						OS.alert("配置不完整或包含無效數值。", CONFIG_TITLES[_parameter_kind])
					else:
						_apply_config(records)
			return
		"parameter_edit":
			var formation := _parameter_kind == "formations"
			var fields := FORMATION_FIELDS if formation else TACTIC_FIELDS
			if index == fields.size():
				var values := _state.companion_formation_parameters if formation else _state.companion_tactic_parameters
				values.erase(str(_edited_record))
			else:
				await _edit_parameter.call(fields.keys()[index], _edited_record)
		"city_edit":
			if index < CITY_CAPS.size():
				await _edit_parameter.call(CITY_CAPS.keys()[index], _edited_record)
			elif index < CITY_CAPS.size() + CITY_TRAITS.size():
				var field: String = CITY_TRAITS.keys()[index - CITY_CAPS.size()]
				var city: GameState.City = _state.cities[_edited_record]
				city.set(field, not city.get(field))
				if field == "resident_merchant" and city.resident_merchant:
					city.merchant_available = true
				city_changed.emit(city.id, field == "fortified_coverage")
			elif index == CITY_CAPS.size() + CITY_TRAITS.size():
				_show_page("city_defense")
				return
			else:
				_show_page("city_links")
				return
		"city_defense":
			_state.cities[_edited_record].defense_tactic = WorldEdit.COMPANION_CITY_TACTICS[index]
			_show_page("city_edit")
			return
		"city_links":
			if index == 8:
				_state.cities[_edited_record].attack_neighbors.clear()
				_state.cities[_edited_record].attack_day_limit = 0
			else:
				_city_link_slot = index
				_city_link_page = 0
				_city_link_targets.assign(_state.cities.keys())
				_city_link_targets.erase(_edited_record)
				_city_link_targets.sort()
				_city_link_targets.push_front(50)
				_show_page("city_link_target")
				return
		"city_link_target":
			var position := _city_link_page + index
			var end := mini(_city_link_page + RECORDS_PER_PAGE, _city_link_targets.size())
			if position < end:
				var city: GameState.City = _state.cities[_edited_record]
				var slots := WorldEdit.city_neighbor_slots(_state, city)
				var target := _city_link_targets[position]
				var prior := slots.find(target) if target < 50 else -1
				if prior >= 0:
					slots[prior] = slots[_city_link_slot]
				slots[_city_link_slot] = target
				city.attack_neighbors = slots
				_show_page("city_links")
				return
			_city_link_page += -RECORDS_PER_PAGE if _city_link_page > 0 and position == end else RECORDS_PER_PAGE
		"tactic_size":
			await _edit_parameter.call("tactic_coefficient", index)
		"battle":
			if index == 0:
				await _edit_parameter.call("damage")
			elif index == BATTLE_LABELS.size() + 1:
				await _edit_parameter.call("sniping_coefficient")
			else:
				var field: String = BATTLE_LABELS.keys()[index - 1]
				_state.companion_battle[field] = not _state.companion_battle[field]
		"proficiency":
			var field: String = PROFICIENCY_OPTIONS.keys()[index]
			_state.set(field, not _state.get(field))
		"death_rules":
			if index == 0:
				await _edit_parameter.call("duel_death_coefficient")
			elif index == 1:
				await _edit_parameter.call("garrison_capture_coefficient")
			else:
				var field: String = DEATH_OPTIONS.keys()[index - 2]
				_state.companion_battle[field] = not _state.companion_battle[field]
		"economy":
			if index in range(2, 2 + THRESHOLDS.size()):
				_show_page(THRESHOLDS.keys()[index - 2])
				return
			if index == _buttons.size() - 5:
				_state.companion_region_cities = not _state.companion_region_cities
			elif index == _buttons.size() - 2:
				await _edit_parameter.call("no_office_wage")
			elif index == _buttons.size() - 4:
				await _edit_parameter.call("siege_decay")
			elif index == _buttons.size() - 3:
				var ids := _state.cities.keys()
				ids.sort()
				_open_parameters("cities", ids)
				return
			else:
				var field: String = ["enabled", "double_ai_income"][index] if index < 2 else ECONOMY_TOGGLES.keys()[index - 2 - THRESHOLDS.size()]
				_state.companion_economy[field] = not _state.companion_economy[field]
		_:
			await _edit_parameter.call(_page, index)
	_show_page(_page)


func _choose_config_file(saving: bool) -> void:
	if OS.has_feature("web"):
		var files := JavaScriptBridge.get_interface("san9Config")
		if saving:
			var text := _export_config()
			if not text.is_empty():
				files.save(CONFIG_FILENAMES[_parameter_kind], text)
		else:
			_web_import = JavaScriptBridge.create_callback(_receive_config.bind(_parameter_kind))
			files.pick(CONFIG_TITLES[_parameter_kind], _web_import)
		return
	var title: String = CONFIG_TITLES[_parameter_kind]
	_config_file.file_mode = FileDialog.FILE_MODE_SAVE_FILE if saving else FileDialog.FILE_MODE_OPEN_FILE
	_config_file.filters = PackedStringArray(["*.txt;" + title])
	_config_file.title = ("匯出" if saving else "匯入") + title
	_config_file.current_file = CONFIG_FILENAMES[_parameter_kind] if saving else ""
	_config_file.popup_centered_ratio(0.6)


func _receive_config(args: Array, kind: String) -> void:
	if active and _page == "config_exchange" and _parameter_kind == kind:
		_import_config.call_deferred(String(args[0]), kind)


func _config_error(message: String) -> void:
	if OS.has_feature("web"):
		JavaScriptBridge.get_interface("san9Config").error(message)
	else:
		OS.alert(message, CONFIG_TITLES[_parameter_kind])


func _export_config() -> String:
	var text := Preferences.companion_config(_parameter_kind)
	if _state != null:
		match _parameter_kind:
			"general": text = GeneralConfig.encode(GeneralConfig.from_campaign(_state, GeneralConfig.decode(text)))
			"cities": text = CityConfig.encode(CityConfig.from_campaign(_state, CityConfig.decode(text)))
			"officers":
				text = OfficerConfig.encode(OfficerConfig.from_campaign(_state))
				if text.is_empty():
					_config_error("親密關係超過 116 組，無法匯出。")
					return ""
			_:
				var formations := _parameter_kind == "formations"
				text = CombatConfig.encode(CombatConfig.from_campaign(_state, formations), formations)
	return text


func _config_selected(path: String) -> void:
	var title: String = CONFIG_TITLES[_parameter_kind]
	if _config_file.file_mode == FileDialog.FILE_MODE_SAVE_FILE:
		var text := _export_config()
		if text.is_empty():
			return
		var file := FileAccess.open(path, FileAccess.WRITE)
		if file == null or not file.store_string(text):
			OS.alert("無法儲存配置。", title)
		return
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		OS.alert("無法讀取配置。", title)
		return
	_import_config(file.get_as_text(), _parameter_kind)


func _import_config(text: String, kind: String) -> void:
	if kind != _parameter_kind:
		return
	var records: Variant = _decode_config(text)
	if records.is_empty():
		_config_error("配置不完整或包含無效數值。")
		return
	var canonical: String
	match _parameter_kind:
		"general": canonical = GeneralConfig.encode(records)
		"cities": canonical = CityConfig.encode(records)
		"officers": canonical = OfficerConfig.encode(records)
		_: canonical = CombatConfig.encode(records, _parameter_kind == "formations")
	var saved := Preferences.set_companion_config(_parameter_kind, canonical, true)
	if saved != OK:
		_config_error(error_string(saved))
		return
	if _state != null:
		_apply_config(records)
	_show_page("config_exchange")


func _decode_config(text: String) -> Variant:
	match _parameter_kind:
		"general": return GeneralConfig.decode(text)
		"cities": return CityConfig.decode(text)
		"officers": return OfficerConfig.decode(text)
		_: return CombatConfig.decode(text, _parameter_kind == "formations")


func _apply_config(records: Variant) -> void:
	match _parameter_kind:
		"general":
			GeneralConfig.apply(_state, records)
			vision_changed.emit()
			general_configured.emit()
		"cities": cities_configured.emit(CityConfig.apply(_state, records))
		"officers": OfficerConfig.apply(_state, records)
		_: CombatConfig.apply(_state, records, _parameter_kind == "formations")


func _parameter_page_end() -> int:
	return mini(_first_parameter_record + RECORDS_PER_PAGE, _parameter_records.size())


func _open_parameters(kind: String, ids: Array) -> void:
	_parameter_kind = kind
	_parameter_records.assign(ids)
	_first_parameter_record = 0
	_show_page("parameter_list")


func _city_tactic_name(tactic: int) -> String:
	return NO_TACTIC if tactic < 0 else Definitions.new(_state.scenario_id).tactic_names[tactic]


func _city_link_name(id: int) -> String:
	return NO_TACTIC if id == 50 else CampaignLoader.region_reference(_state.scenario_id)["buildings"][id]["name_hex"]


static func tactic_size_label(band: int) -> String:
	return "a4ada657a548a457" if band == 4 else str(band + 1).to_ascii_buffer().hex_encode() + "a448"


static func _line(hex: String) -> PackedByteArray:
	return (hex + "00").hex_decode()


static func _toggle(hex: String, enabled: bool) -> PackedByteArray:
	return _line(hex + "a15d" + ("b67d" if enabled else "c3f6") + "a15e")


static func _value(hex: String, value: int) -> PackedByteArray:
	return _line(hex + "a15d" + str(value).to_ascii_buffer().hex_encode() + "a15e")
