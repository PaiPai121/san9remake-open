class_name GameState
extends RefCounted
## Mutable campaign data currently used by the implemented systems. New game
## systems must add their state here and to the snapshot before they are saved.

enum Outcome { IN_PROGRESS, VICTORY, DEFEAT, AI_VICTORY, TIME_LIMIT }
enum StoryMode { HISTORICAL, FICTIONAL }
enum ExplorationChoice {
	NONE, BRONZE_BIRD_TERRACE, SHANYANG_GONG, VOLUNTEERS, DISASTER_RELIEF, BRIBE, TRAVEL_PERMIT, FESTIVAL,
	TRAINING_GROUND, MONUMENT, TREASURE_RITE, MERCHANT_INVESTMENT, TIGER, SACRED_BEAST,
	THUGS, IMPOSTORS,
	SUPPRESS_BANDITS, RESCUE_TRAVELLER, ARBITRATE_BANDITS,
	LONGEVITY, CAI_YAN,
	MYSTIC_BOOK_OFFER, MYSTIC_BOOK_RETURN, SCHOLAR_INSULT, SCHOLAR_DEMAND, SCHOLAR_AUDIENCE,
}
enum ThreeVisitsStage { UNSTARTED, RECOMMENDED, VISITED, CLOSED }
enum ChainedPlotStage { UNSTARTED, STARTED, CLOSED }

const RECOGNITIONS := ["hanzhong", "five_tigers", "expedition_memorial"]
const DEFAULT_COMPANION_ECONOMY := {
	"enabled": false, "double_ai_income": false,
	"replace_conscription": false, "ai_auto_draft": false, "reduce_city_capture_spoils": false, "no_office_wage": 1,
	"unstaffed_decay": false, "reduced_construction_discount": false, "siege_decay": 0,
	"money": [12, 24, 49], "food": [24, 49, 98], "conscription": [9, 24, 49],
}
const DEFAULT_COMPANION_FOG := {"enabled": false, "city": 80, "facility": 60, "army": 40, "error_percent": 50, "advisor": 5}
const COMPANION_FOG_RANGES := {"city": Vector2i(30, 150), "facility": Vector2i(20, 120),
	"army": Vector2i(10, 90), "error_percent": Vector2i(0, 50), "advisor": Vector2i(0, 10)}
const DEFAULT_TACTIC_ALLOCATION: Array[int] = [20, 14, 10, 9, 8]
const TACTIC_ALLOCATION_MIN := 8
const TACTIC_ALLOCATION_MAX := 20
const EDITABLE_TACTIC_COUNT := 39
const TACTIC_PARAMETER_LIMITS := {"tactic_power": 100, "tactic_interval": 30, "tactic_learning": 2500}
const EDITABLE_FORMATION_COUNT := 27
const DEFAULT_OFFICER_TACTIC_TIERS: Array[int] = [2, 2, 2, 2, 2, 3, 3, 3, 3]
const COMPANION_EXPERIENCE_DEFAULT := 1500
const COMPANION_YEAR_OFFSET_MAX := 3000
const COMPANION_FRIENDSHIP_COUNT := 116
const DEFAULT_COMPANION_ATTACK_GROUPS := {"day": -1, "favored_bonus": 25, "favored": [], "reduced": []}
const FORMATION_PARAMETER_BOUNDS := {
	"attack": Vector2i(5, 50), "siege": Vector2i(5, 50), "wall": Vector2i(5, 60), "defense": Vector2i(5, 30),
	"speed": Vector2i(5, 50), "cost": Vector2i(0, 10000), "attack_range": Vector2i(1, 5),
	"range": Vector2i(0, 10), "sector": Vector2i(1, 8),
}
const DEFAULT_COMPANION_BATTLE := {"damage": 10, "large_force": false, "small_force": false,
	"ranged_garrison": false, "wounded": false, "wall_defense": false, "highest_command": false,
	"sniping": false, "sniping_coefficient": 5, "wall_floor": false, "low_wall_disorder": false,
	"high_officer_death": false, "commander_death": false, "duel_death_coefficient": 0,
	"garrison_capture_coefficient": 10, "last_city_capture_roll": false, "sabotage_burn_food": false, "execution_reputation_loss": false}
const COMPANION_BATTLE_BOUNDS := {"damage": Vector2i(5, 10), "sniping_coefficient": Vector2i(0, 10),
	"duel_death_coefficient": Vector2i(0, 10), "garrison_capture_coefficient": Vector2i(0, 10)}

class Force:
	var id: int
	var ruler: int  # person id
	var captive_ruler: int = -1
	var parent_force: int
	var relation_flags: int
	var relations: PackedByteArray
	var relation_link: int
	var relief_target: int = -1
	var relief_periods: int = 0
	var funds: int
	var food: int
	var color: int  # original flag colour index
	var emblem: int  # original flag emblem index, -1 for none
	var rank: int
	var base_reputation: int
	var outside_support: int
	var reputation: int
	var has_country_name: bool
	var country_name_code: PackedByteArray
	var ai_orders_enabled: bool
	var ai_efficiency_reduced: bool
	var ai_rival_force: int = -1
	var corps_policy: int = -1
	var corps_target_force: int = -1
	var corps_target_site: int = -1
	var merchant_bans: int = 0
	var diviner_visited := false
	var cai_yan_returned := false
	var scholar_audiences: Array[int] = []

class City:
	var location_id: int:
		get: return id
	var district_id: int:
		get: return id
	var id: int
	var name: String
	var name_code: PackedByteArray  # original text encoding, for the original font
	var cell: Vector2i
	var cell_rect: Rect2i  # map cells the city occupies
	var owner: int  # force id, -1 if none
	var building_type: int
	var durability: int
	var max_durability: int
	var under_construction: bool
	var environment: int
	var order: int  # 民心／治安
	var max_order := 1000
	var commerce: int
	var commerce_max: int
	var agriculture: int
	var agriculture_max: int
	var population: int
	var military_population: int
	var soldiers: int
	var secondary_soldiers: int
	var max_garrison := 500000
	var morale: int
	var major_city: bool  # one of the original's large cities (marked on the map)
	var merchant_available: bool
	var resident_merchant := false
	var attack_neighbors: Array[int] = []  # Eight configured slots, with 50 representing a blank slot.
	var attack_day_limit := 0
	var trade_done: bool
	var recruitment_done: bool
	var extended_attack_range: bool
	var fortified_coverage: bool
	var defense_tactic := -1
	var patrol_done: bool
	var commerce_done: bool
	var agriculture_done: bool
	var training_done: bool
	var repair_done: bool
	var military_status: int
	var status_days: int = 0
	var formation: int
	var order_type: int
	var combat_target: int = -1
	var military_flags: int
	var officers: Array = []
	var commander: int = -1

class Facility:
	const GARRISON_FORMATION := 12

	var location_id: int:
		get: return 50 + id
	var district_id: int:
		get: return city
	var id: int
	var name: String
	var name_code: PackedByteArray
	var cell: Vector2i
	var cell_rect: Rect2i
	var owner: int
	var city: int  # parent city id
	var building_type: int
	var durability: int
	var max_durability: int
	var under_construction: bool
	var extended_attack_range: bool
	var fortified_coverage: bool
	var soldiers: int
	var secondary_soldiers: int
	var morale: int
	var military_status: int
	var status_days: int = 0
	var formation: int = -1
	var military_flags: int
	var order_type: int
	var combat_target: int = -1
	var officers: Array = []
	var commander: int = -1
	var training_done: bool
	var repair_done: bool

class Army:
	var id: int  # military index, after city and facility slots
	var owner: int
	var source_city: int  # Departure garrison ID. Serialized under the original field name.
	var personnel_site: int = -1
	var exploration_site: int = -1
	var exploration_discovery: int = -1
	var exploration_choice: int = ExplorationChoice.NONE
	var enlistment_target: int = -1
	var enlistment_roll: int = -1
	var covert_target: int = -1
	var covert_other_force: int = -1
	var covert_roll: int = -1
	var raid_treasure: int = -1
	var gift_target: int = -1
	var gift_funds: int = 0
	var gift_food: int = 0
	var gift_treasure: int = -1
	var gift_roll: int = -1
	var relief_recipient: int = -1
	var relief_objective: int = -1
	var relief_roll: int = -1
	var surrender_recipient: int = -1
	var surrender_roll: int = -1
	var prisoner_request: int = -1
	var prisoner_holder: int = -1
	var position: Vector2i  # original map subcells
	var diplomatic_destination := Vector2i(-1, -1)
	var construction_cell := Vector2i(-1, -1)
	var formation: int
	var ship: int = -1
	var soldiers: int
	var secondary_soldiers: int
	var morale: int
	var military_status: int
	var status_days: int = 0
	var military_flags: int
	var order_type: int = -1
	var order_elapsed: int = 0  # Current attack order's siege contribution, 0–65535.
	var personnel_days: int = 0
	var study_tactic: int = -1
	var exploration_roll: int = -1
	var target_building: int = -1
	var target_army: int = -1
	var combat_target: int = -1  # military index, distinct from the order's destination
	var waypoint: int = -1
	var route_waypoint: int = -1
	var movement_delay: int = 0
	var heading: int = 4
	var officers: Array = []

	func service_site() -> int:
		if order_type in [21, 22]:
			return target_building
		return personnel_site if personnel_site >= 0 else source_city

class Person:
	var id: int
	var surname: String
	var given_name: String
	var surname_code: PackedByteArray
	var given_name_code: PackedByteArray
	var location: int
	var status: int
	var prisoner_force: int = -1  # original allegiance while held as a prisoner
	var leadership: int
	var strength: int
	var intelligence: int
	var politics: int
	var effective_intelligence: int
	var effective_strength: int
	var effective_politics: int
	var effective_leadership: int
	var portrait: int
	var emblem: int
	var formation_position: int
	var default_tactic: int
	var tactic_count: int
	var health: int
	var timer_days: int
	var item_count: int
	var rank: int
	var birth_year_offset: int
	var service_year_offset: int
	var parent: int
	var kinship_group: int = -1
	var disposition: int
	var name_sort_key: int
	var female: bool
	var force_affinity: PackedByteArray
	var proficiency: Array[int] = []
	var proficiency_talents: int = 0
	var skill_levels: Array[int] = []
	var compatibility: int
	var honor: int
	var ambition: int
	var lifespan: int
	var home_site: int  # -1: none; -2: source pointer could not be decoded
	var character_key: int
	var acted: bool
	var rewarded: bool

	# Officers dominate a national campaign snapshot. Read their typed fields directly
	# and derive the loader's field list from this same schema.
	func snapshot() -> Dictionary:
		return {
			"id": id, "surname": surname, "given_name": given_name, "surname_code": surname_code.hex_encode(),
			"given_name_code": given_name_code.hex_encode(), "location": location, "status": status,
			"prisoner_force": prisoner_force, "leadership": leadership, "strength": strength,
			"intelligence": intelligence, "politics": politics, "effective_intelligence": effective_intelligence,
			"effective_strength": effective_strength, "effective_politics": effective_politics,
			"effective_leadership": effective_leadership, "portrait": portrait, "emblem": emblem,
			"formation_position": formation_position, "default_tactic": default_tactic,
			"tactic_count": tactic_count, "health": health, "timer_days": timer_days, "item_count": item_count,
			"rank": rank, "birth_year_offset": birth_year_offset, "service_year_offset": service_year_offset,
			"parent": parent, "kinship_group": kinship_group, "disposition": disposition,
			"name_sort_key": name_sort_key, "female": female, "force_affinity": force_affinity.hex_encode(),
			"proficiency": proficiency.duplicate(), "proficiency_talents": proficiency_talents,
			"skill_levels": skill_levels.duplicate(), "compatibility": compatibility, "honor": honor,
			"ambition": ambition, "lifespan": lifespan, "home_site": home_site, "character_key": character_key,
			"acted": acted, "rewarded": rewarded,
		}

	# The live roster is already typed. Keep mutable buffers independent
	# of both the current campaign and its frozen pre-action snapshot.
	func copy_for_simulation() -> Person:
		var copy := Person.new()
		copy.id = id
		copy.surname = surname
		copy.given_name = given_name
		copy.surname_code = surname_code.duplicate()
		copy.given_name_code = given_name_code.duplicate()
		copy.location = location
		copy.status = status
		copy.prisoner_force = prisoner_force
		copy.leadership = leadership
		copy.strength = strength
		copy.intelligence = intelligence
		copy.politics = politics
		copy.effective_intelligence = effective_intelligence
		copy.effective_strength = effective_strength
		copy.effective_politics = effective_politics
		copy.effective_leadership = effective_leadership
		copy.portrait = portrait
		copy.emblem = emblem
		copy.formation_position = formation_position
		copy.default_tactic = default_tactic
		copy.tactic_count = tactic_count
		copy.health = health
		copy.timer_days = timer_days
		copy.item_count = item_count
		copy.rank = rank
		copy.birth_year_offset = birth_year_offset
		copy.service_year_offset = service_year_offset
		copy.parent = parent
		copy.kinship_group = kinship_group
		copy.disposition = disposition
		copy.name_sort_key = name_sort_key
		copy.female = female
		copy.force_affinity = force_affinity.duplicate()
		copy.proficiency = proficiency.duplicate()
		copy.proficiency_talents = proficiency_talents
		copy.skill_levels = skill_levels.duplicate()
		copy.compatibility = compatibility
		copy.honor = honor
		copy.ambition = ambition
		copy.lifespan = lifespan
		copy.home_site = home_site
		copy.character_key = character_key
		copy.acted = acted
		copy.rewarded = rewarded
		return copy

class Treasure:
	var id: int
	var owner: int
	var site: int
	var name_code: PackedByteArray
	var attribute: int
	var value: int
	var bonus: int
	var mount: bool

var campaign_id: String
var scenario_id: int
var head_mode: int
var tutorial_phase := 0
var tutorial_prisoner_choices := 0
var tutorial_sabotage_result := 0
var tutorial_review_extended := false
var yuan_shu_seal_exchanged := false
var yuan_shu_jade_seen := false
var yuan_shu_allies_arrived := false
var yuan_shu_flood_seen := false
var yuan_shu_flood_overcome := false
var puyang_xu_chu_hint := false
var puyang_xu_chu_joined := false
var puyang_lu_bu_fate := false
var lu_bu_wuhuan_defeated := false
var lu_bu_wuhuan_arrived := false
var lu_bu_bronze_bird_seen := false
var wan_liu_biao_arrived := false
var wan_liu_biao_duel_resolved := false
var wan_duel_rematch_date := -1
var hebei_yan_liang_dueled := false
var hebei_wen_chou_dueled := false
var hebei_sun_ce_arrived := false
var guandu_wuhuan_arrived := false
var guandu_baima_deployed := false
var guandu_ye_deployed := false
var guandu_xu_you_event_seen := false
var guandu_zhang_he_dueled := false
var xuchang_qiang_arrived := false
var xuchang_zhang_xiu_dueled := false
var red_cliffs_censer_seen := false
var red_cliffs_cao_repulsed := false
var red_cliffs_liu_bei_arrived := false
var red_cliffs_fire := false
var red_cliffs_huarong := false
var hefei_lamp_seen := false
var hefei_ambush_seen := false
var hefei_taishi_fell := false
var jiangling_zhang_fei_deployed := false
var jiangling_liu_qi_deployed := false
var jiangling_challenge_seen := false
var jiangling_duel_seen := false
var xiangyang_cao_pi_deployed := false
var xiangyang_shanyue_deployed := false
var xiangyang_sun_shangxiang_fell := false
var xiangyang_jade_seen := false
var jiangxia_breakout_seen := false
var jiangxia_liao_hua_arrived := false
var jiangxia_liao_hua_defeated := false
var jiangxia_shanyue_deployed := false
var jiangxia_relief_deployed := false
var cao_revenge_duel_seen := false
var red_cliffs_rematch_warning_seen := false
var red_cliffs_rematch_illusion := false
var red_cliffs_rematch_sisters_missing := false
var red_cliffs_rematch_search_started := false
var red_cliffs_rematch_sisters_found := false
var yiling_huang_zhong_fell := false
var yiling_retreat_started := false
var yiling_liu_bei_arrived := false
var yiling_nanman_deployed := false
var shu_yiling_avenged := false
var shu_yiling_pan_zhang_dueled := false
var shu_yiling_liu_bei_ill := false
var shu_abacus_seen := false
var shu_rebel_audience_seen := false
var shu_rebels_joined := false
var shu_nanman_decided := false
var shu_ox_lamp_seen := false
var tianshui_jiang_wei_deployed := false
var tianshui_jiang_wei_joined := false
var shu_southern_captures := 0
var shu_wanwen_illusion_seen := false
var shu_beast_inkstone_seen := false
var changan_qiang_deployed := false
var changan_emperor_rescued := false
var shu_rematch_south_deployed := false
var shu_rematch_wei_deployed := false
var shu_rematch_dilu_seen := false
var shu_xiangyang_wu_deployed := false
var shu_xiangyang_ghosts_arrived := false
var shu_xiangyang_wei_frightened := false
var shu_xiangyang_wu_frightened := false
var han_restoration_qiang_deployed := false
var han_restoration_curse_seen := false
var xiapi_beihai_reached := false
var lu_bu_relics := 0
var ye_yuan_tan_fell := false
var ye_yuan_shang_fell := false
var lu_bu_guandu_illusion_seen := false
var jianye_illusion_seen := false
var jianye_diao_chan_seen := false
var trial_introduction_seen := false
var xuzhou_mirror_seen := false
var xuzhou_reinforcements_arrived := false
var xuzhou_truce_offered := false
var xuzhou_truce_accepted := false
var trial_outcome: Outcome = Outcome.IN_PROGRESS
var story_mode: int = StoryMode.HISTORICAL
var scenario_countdown: int
var grain_price: int = 1
var difficulty: int
var combat_intensity: int = 0
var show_other_force_tactics := true
var show_other_force_orders := true
var battle_deaths_enabled := false
var train_rankers := true
var ranker_ability_reduction := 0
var ranker_male_cutoff := 35
var companion_no_natural_death := false
# Location IDs include the 50 city slots preceding the named districts.
const COMPANION_DISTRICT_CITIES := {98: 9, 81: 10, 82: 12, 96: 7, 109: 18, 181: 34, 150: 34}
var companion_region_cities := false:
	set(enabled):
		if companion_region_cities == enabled:
			return
		companion_region_cities = enabled
		for location: int in COMPANION_DISTRICT_CITIES:
			var site: Facility = facilities.get(location - 50)
			if site != null:
				var original: int = CampaignLoader.region_reference(scenario_id)["buildings"][location]["parent_city"]
				site.city = district_city(location, original)
		# Personnel missions keep their real station and a separate district
		# city. Summon and transfer orders have an explicit destination.
		for party: Army in armies.values():
			if (party.military_flags & 2) == 0 or not COMPANION_DISTRICT_CITIES.has(party.personnel_site):
				continue
			var home := building(party.personnel_site)
			if home != null:
				party.source_city = home.city
				if party.order_type not in [21, 22]:
					party.target_building = party.source_city
var companion_year_offset := 0
var companion_auto_domestic := false
var companion_ai_diplomatic_ranking := false
var companion_ai_treasure_search := false
var companion_extended_ability_growth := false
var companion_dynamic_ability_growth := false
var companion_no_exploration_healing := false
var companion_no_personnel_relocation := false
var companion_no_delegated_support := false
var companion_development_corps_draft := false
var companion_personality_offense := false
var companion_ai_timed_departure := false
var companion_ai_tribal_formations := false
var companion_ai_group_attack := false
var companion_ai_field_formation := false
var companion_discord_true_actor := false
var companion_instigation_hide_notice := false
var companion_instigation_preserve_loyalty := false
var companion_diplomatic_affinity := false
var companion_personnel_affinity := false
var companion_ai_captive_enlistment := false
var companion_relay_relief := false
var companion_relay_retry_day := {}
var companion_player_frontier_transport := false
var companion_attack_groups := DEFAULT_COMPANION_ATTACK_GROUPS.duplicate(true)
var companion_sortie_memory := false
var companion_advisor_judgment := false
var companion_no_ai_discord := false
var companion_no_ai_sabotage := false
var companion_no_ai_corps := false
var companion_protect_player_prisoners := false
var companion_fog := DEFAULT_COMPANION_FOG.duplicate()
var companion_tactic_allocation := DEFAULT_TACTIC_ALLOCATION.duplicate()
var companion_tactic_parameters: Dictionary = {}
var companion_formation_parameters: Dictionary = {}
var companion_officer_tiers: Dictionary = {}
var companion_friendships: Dictionary = {}
var companion_friendship_table := false
var companion_experience_limit := 0
var companion_affinity_coefficient := 0
var companion_ai_disorder_enabled := false
var companion_ai_disorder := 0
var companion_anti_player_coefficient := 0
var companion_coalition_periods := 36
var companion_tactic_ability := false
var companion_tactic_counter_morale := false
var companion_tactic_naval_training := false
var companion_tactic_same_family := false
var companion_tactic_goose_linkage := false
var companion_leader_inspire := false
var companion_second_tactic := false
var companion_proficiency_scaled := false
var companion_proficiency_daily_off := false
var companion_proficiency_tactic_bonus := false
var companion_proficiency_siege_formation := false
var companion_battle := DEFAULT_COMPANION_BATTLE.duplicate()
var sortie_memory: Dictionary = {}
var ai_diplomatic_order: Array[int] = []
var companion_economy := DEFAULT_COMPANION_ECONOMY.duplicate(true)
var player_army_returned: bool = false
var period_start_pending: bool = false
var command_force_order: Array[int] = []  # frozen while orders can be issued
var rank_wages: Array[int] = []
var year: int
var month: int
var day: int
var player_force: int = -1
var emperor_city: int = -1  # city holding the Han emperor, -1 if none
var emperor_facility: int = -1
var imperial_succession_pending := false
var han_dynasty_abolished := false
var shanyang_gong_completed := false
var imperial_rite_completed := false
var bronze_bird_terrace_completed := false
var cai_yan_concluded := false
var guandu_completed := false
var red_cliffs_completed := false
var qiao_marriage_completed := false
var sun_marriage_completed := false
var historical_recognitions: Array[String] = []
var completed_monuments: Array[int] = []
var completed_treasure_rites: Array[int] = []
var completed_beast_sites: Array[int] = []
var three_visits_stage := ThreeVisitsStage.UNSTARTED
var three_visits_started := -1
var chained_plot_stage := ChainedPlotStage.UNSTARTED
var seal_holder: int = -1
var forces: Dictionary = {}  # id -> Force
var cities: Dictionary = {}  # id -> City
var facilities: Dictionary = {}  # id -> Facility
var garrison_coverage: Dictionary = {}  # string location -> refreshed coverage squares
var armies: Dictionary = {}  # military index -> Army
var persons: Dictionary = {}  # id -> Person
var registered_officer_texts: Dictionary = {}  # decimal officer id -> source-encoded courtesy name and biography
var treasures: Dictionary = {}  # id -> Treasure
var foreign_stores: Dictionary = {}  # decimal force id -> balances changed by diplomacy
var progress_log: Array[Array] = []  # [detail level, original force color, original text bytes as hex]
var chronicle: Array[Array] = []  # [year, month, day, original force color, text bytes as hex]
var trainee_recommendation: Dictionary = {}
var patrol_special_pairs: Array = []  # ordered character-key pairs from original dialogue
var commerce_special_pairs: Array = []
var agriculture_special_pairs: Array = []
var training_special_pairs: Array = []
var repair_special_pairs: Array = []
var patrol_comment_outside := {}  # region predicate inputs outside this campaign
var patrol_comment_hidden_outside := false
var forecast_outside := {"civilian": 0, "military": 0, "order": 0}
var rng := RandomNumberGenerator.new()

const FORCE_FIELDS := ["id", "ruler", "captive_ruler", "parent_force", "relation_flags", "relations", "relation_link", "relief_target", "relief_periods", "funds", "food", "color", "emblem", "rank", "base_reputation", "outside_support", "reputation", "has_country_name", "country_name_code", "ai_orders_enabled", "ai_efficiency_reduced", "ai_rival_force", "corps_policy", "corps_target_force", "corps_target_site", "merchant_bans", "diviner_visited", "cai_yan_returned", "scholar_audiences"]
const CITY_FIELDS := ["id", "name", "name_code", "cell", "cell_rect", "owner", "building_type", "durability", "max_durability", "under_construction", "environment", "order", "commerce", "commerce_max", "agriculture", "agriculture_max", "population", "military_population", "soldiers", "secondary_soldiers", "morale", "major_city", "merchant_available", "trade_done", "recruitment_done", "extended_attack_range", "fortified_coverage", "defense_tactic", "patrol_done", "commerce_done", "agriculture_done", "training_done", "repair_done", "military_status", "status_days", "formation", "order_type", "combat_target", "military_flags", "officers", "commander", "max_order", "max_garrison", "resident_merchant", "attack_neighbors", "attack_day_limit"]
const FACILITY_FIELDS := ["id", "name", "name_code", "cell", "cell_rect", "owner", "city", "building_type", "durability", "max_durability", "under_construction", "extended_attack_range", "fortified_coverage", "soldiers", "secondary_soldiers", "morale", "military_status", "status_days", "formation", "military_flags", "order_type", "combat_target", "officers", "commander", "training_done", "repair_done"]
const ARMY_FIELDS := ["id", "owner", "source_city", "personnel_site", "exploration_site", "exploration_discovery", "exploration_choice", "enlistment_target", "enlistment_roll", "covert_target", "covert_other_force", "covert_roll", "raid_treasure", "gift_target", "gift_funds", "gift_food", "gift_treasure", "gift_roll", "relief_recipient", "relief_objective", "relief_roll", "surrender_recipient", "surrender_roll", "prisoner_request", "prisoner_holder", "position", "diplomatic_destination", "construction_cell", "formation", "ship", "soldiers", "secondary_soldiers", "morale", "military_status", "status_days", "military_flags", "order_type", "order_elapsed", "personnel_days", "study_tactic", "exploration_roll", "target_building", "target_army", "combat_target", "waypoint", "route_waypoint", "movement_delay", "heading", "officers"]
static var PERSON_FIELDS := Person.new().snapshot().keys()
const TREASURE_FIELDS := ["id", "owner", "site", "name_code", "attribute", "value", "bonus", "mount"]


# Regional campaigns cannot acquire a district outside the playable cities.
func district_city(location: int, original: int) -> int:
	if companion_region_cities and COMPANION_DISTRICT_CITIES.has(location):
		var destination: int = COMPANION_DISTRICT_CITIES[location]
		if cities.has(original) and cities.has(destination):
			return destination
	return original


func vacant_owner(location: int, record: Dictionary) -> int:
	if companion_region_cities and record["empty"]:
		var parent := district_city(location, record["parent_city"])
		if parent != int(record["parent_city"]):
			return cities[parent].owner
	return int(record["owner"])


func building(location: int) -> RefCounted:
	return cities.get(location) if location < 50 else facilities.get(location - 50)


func to_snapshot() -> Dictionary:
	var officers := []
	for person: Person in persons.values():
		officers.append(person.snapshot())
	return {"campaign_id": campaign_id, "scenario_id": scenario_id, "head_mode": head_mode, "scenario_countdown": scenario_countdown, "grain_price": grain_price, "difficulty": difficulty, "combat_intensity": combat_intensity, "player_army_returned": player_army_returned, "period_start_pending": period_start_pending, "rank_wages": rank_wages.duplicate(), "year": year,
		"story_mode": story_mode, "tutorial_phase": tutorial_phase, "tutorial_prisoner_choices": tutorial_prisoner_choices,
		"tutorial_sabotage_result": tutorial_sabotage_result, "tutorial_review_extended": tutorial_review_extended,
		"trial_introduction_seen": trial_introduction_seen, "yuan_shu_seal_exchanged": yuan_shu_seal_exchanged,
		"xuzhou_mirror_seen": xuzhou_mirror_seen, "yuan_shu_jade_seen": yuan_shu_jade_seen,
		"yuan_shu_allies_arrived": yuan_shu_allies_arrived, "yuan_shu_flood_seen": yuan_shu_flood_seen,
		"yuan_shu_flood_overcome": yuan_shu_flood_overcome,
		"puyang_xu_chu_hint": puyang_xu_chu_hint, "puyang_xu_chu_joined": puyang_xu_chu_joined,
		"puyang_lu_bu_fate": puyang_lu_bu_fate,
		"lu_bu_wuhuan_defeated": lu_bu_wuhuan_defeated, "lu_bu_wuhuan_arrived": lu_bu_wuhuan_arrived,
		"lu_bu_bronze_bird_seen": lu_bu_bronze_bird_seen,
		"wan_liu_biao_arrived": wan_liu_biao_arrived, "wan_liu_biao_duel_resolved": wan_liu_biao_duel_resolved,
		"wan_duel_rematch_date": wan_duel_rematch_date,
		"hebei_yan_liang_dueled": hebei_yan_liang_dueled, "hebei_wen_chou_dueled": hebei_wen_chou_dueled,
		"hebei_sun_ce_arrived": hebei_sun_ce_arrived,
		"guandu_wuhuan_arrived": guandu_wuhuan_arrived, "guandu_baima_deployed": guandu_baima_deployed,
		"guandu_ye_deployed": guandu_ye_deployed, "guandu_xu_you_event_seen": guandu_xu_you_event_seen,
		"guandu_zhang_he_dueled": guandu_zhang_he_dueled,
		"xuchang_qiang_arrived": xuchang_qiang_arrived, "xuchang_zhang_xiu_dueled": xuchang_zhang_xiu_dueled,
		"red_cliffs_censer_seen": red_cliffs_censer_seen, "red_cliffs_cao_repulsed": red_cliffs_cao_repulsed,
		"red_cliffs_liu_bei_arrived": red_cliffs_liu_bei_arrived, "red_cliffs_fire": red_cliffs_fire,
		"red_cliffs_huarong": red_cliffs_huarong,
		"hefei_lamp_seen": hefei_lamp_seen, "hefei_ambush_seen": hefei_ambush_seen, "hefei_taishi_fell": hefei_taishi_fell,
		"jiangling_zhang_fei_deployed": jiangling_zhang_fei_deployed, "jiangling_liu_qi_deployed": jiangling_liu_qi_deployed,
		"jiangling_challenge_seen": jiangling_challenge_seen, "jiangling_duel_seen": jiangling_duel_seen,
		"xiangyang_cao_pi_deployed": xiangyang_cao_pi_deployed, "xiangyang_shanyue_deployed": xiangyang_shanyue_deployed,
		"xiangyang_sun_shangxiang_fell": xiangyang_sun_shangxiang_fell, "xiangyang_jade_seen": xiangyang_jade_seen,
		"jiangxia_breakout_seen": jiangxia_breakout_seen, "jiangxia_liao_hua_arrived": jiangxia_liao_hua_arrived,
		"jiangxia_liao_hua_defeated": jiangxia_liao_hua_defeated, "jiangxia_shanyue_deployed": jiangxia_shanyue_deployed,
		"jiangxia_relief_deployed": jiangxia_relief_deployed,
		"cao_revenge_duel_seen": cao_revenge_duel_seen,
		"red_cliffs_rematch_warning_seen": red_cliffs_rematch_warning_seen, "red_cliffs_rematch_illusion": red_cliffs_rematch_illusion,
		"red_cliffs_rematch_sisters_missing": red_cliffs_rematch_sisters_missing, "red_cliffs_rematch_search_started": red_cliffs_rematch_search_started,
		"red_cliffs_rematch_sisters_found": red_cliffs_rematch_sisters_found,
		"yiling_huang_zhong_fell": yiling_huang_zhong_fell, "yiling_retreat_started": yiling_retreat_started,
		"yiling_liu_bei_arrived": yiling_liu_bei_arrived, "yiling_nanman_deployed": yiling_nanman_deployed,
		"shu_yiling_avenged": shu_yiling_avenged, "shu_yiling_pan_zhang_dueled": shu_yiling_pan_zhang_dueled,
		"shu_yiling_liu_bei_ill": shu_yiling_liu_bei_ill, "shu_abacus_seen": shu_abacus_seen,
		"shu_rebel_audience_seen": shu_rebel_audience_seen, "shu_rebels_joined": shu_rebels_joined,
		"shu_nanman_decided": shu_nanman_decided, "shu_ox_lamp_seen": shu_ox_lamp_seen,
		"tianshui_jiang_wei_deployed": tianshui_jiang_wei_deployed, "tianshui_jiang_wei_joined": tianshui_jiang_wei_joined,
		"shu_southern_captures": shu_southern_captures, "shu_wanwen_illusion_seen": shu_wanwen_illusion_seen,
		"shu_beast_inkstone_seen": shu_beast_inkstone_seen,
		"changan_qiang_deployed": changan_qiang_deployed, "changan_emperor_rescued": changan_emperor_rescued,
		"shu_rematch_south_deployed": shu_rematch_south_deployed, "shu_rematch_wei_deployed": shu_rematch_wei_deployed,
		"shu_rematch_dilu_seen": shu_rematch_dilu_seen,
		"shu_xiangyang_wu_deployed": shu_xiangyang_wu_deployed, "shu_xiangyang_ghosts_arrived": shu_xiangyang_ghosts_arrived,
		"shu_xiangyang_wei_frightened": shu_xiangyang_wei_frightened, "shu_xiangyang_wu_frightened": shu_xiangyang_wu_frightened,
		"han_restoration_qiang_deployed": han_restoration_qiang_deployed, "han_restoration_curse_seen": han_restoration_curse_seen,
		"xiapi_beihai_reached": xiapi_beihai_reached, "lu_bu_relics": lu_bu_relics,
		"ye_yuan_tan_fell": ye_yuan_tan_fell, "ye_yuan_shang_fell": ye_yuan_shang_fell,
		"lu_bu_guandu_illusion_seen": lu_bu_guandu_illusion_seen,
		"jianye_illusion_seen": jianye_illusion_seen, "jianye_diao_chan_seen": jianye_diao_chan_seen,
		"trial_outcome": trial_outcome, "xuzhou_reinforcements_arrived": xuzhou_reinforcements_arrived,
		"xuzhou_truce_offered": xuzhou_truce_offered, "xuzhou_truce_accepted": xuzhou_truce_accepted,
		"month": month, "day": day, "player_force": player_force, "emperor_city": emperor_city, "emperor_facility": emperor_facility, "seal_holder": seal_holder,
		"imperial_succession_pending": imperial_succession_pending, "han_dynasty_abolished": han_dynasty_abolished,
		"shanyang_gong_completed": shanyang_gong_completed,
		"imperial_rite_completed": imperial_rite_completed, "bronze_bird_terrace_completed": bronze_bird_terrace_completed,
		"cai_yan_concluded": cai_yan_concluded,
		"guandu_completed": guandu_completed, "red_cliffs_completed": red_cliffs_completed,
		"qiao_marriage_completed": qiao_marriage_completed, "sun_marriage_completed": sun_marriage_completed,
		"historical_recognitions": historical_recognitions.duplicate(),
		"completed_monuments": completed_monuments.duplicate(),
		"completed_treasure_rites": completed_treasure_rites.duplicate(),
		"completed_beast_sites": completed_beast_sites.duplicate(),
		"three_visits_stage": three_visits_stage, "three_visits_started": three_visits_started,
		"chained_plot_stage": chained_plot_stage,
		"companion_sortie_memory": companion_sortie_memory, "sortie_memory": sortie_memory.duplicate(true),
		"companion_advisor_judgment": companion_advisor_judgment,
		"show_other_force_tactics": show_other_force_tactics, "show_other_force_orders": show_other_force_orders,
		"battle_deaths_enabled": battle_deaths_enabled,
		"train_rankers": train_rankers, "ranker_ability_reduction": ranker_ability_reduction, "ranker_male_cutoff": ranker_male_cutoff,
		"companion_no_natural_death": companion_no_natural_death, "companion_year_offset": companion_year_offset,
		"companion_auto_domestic": companion_auto_domestic, "companion_economy": companion_economy.duplicate(true),
		"companion_ai_diplomatic_ranking": companion_ai_diplomatic_ranking, "ai_diplomatic_order": ai_diplomatic_order.duplicate(),
		"companion_ai_treasure_search": companion_ai_treasure_search,
		"companion_extended_ability_growth": companion_extended_ability_growth,
		"companion_dynamic_ability_growth": companion_dynamic_ability_growth,
		"companion_region_cities": companion_region_cities,
		"companion_no_exploration_healing": companion_no_exploration_healing,
		"companion_no_personnel_relocation": companion_no_personnel_relocation,
		"companion_no_delegated_support": companion_no_delegated_support,
		"companion_development_corps_draft": companion_development_corps_draft,
		"companion_personality_offense": companion_personality_offense,
		"companion_ai_timed_departure": companion_ai_timed_departure,
		"companion_ai_tribal_formations": companion_ai_tribal_formations,
		"companion_ai_group_attack": companion_ai_group_attack,
		"companion_ai_field_formation": companion_ai_field_formation,
		"companion_discord_true_actor": companion_discord_true_actor,
		"companion_instigation_hide_notice": companion_instigation_hide_notice,
		"companion_instigation_preserve_loyalty": companion_instigation_preserve_loyalty,
		"companion_diplomatic_affinity": companion_diplomatic_affinity,
		"companion_personnel_affinity": companion_personnel_affinity,
		"companion_ai_captive_enlistment": companion_ai_captive_enlistment,
		"companion_relay_relief": companion_relay_relief,
		"companion_player_frontier_transport": companion_player_frontier_transport,
		"companion_relay_retry_day": companion_relay_retry_day.duplicate(),
		"companion_attack_groups": companion_attack_groups.duplicate(true),
		"companion_no_ai_discord": companion_no_ai_discord, "companion_no_ai_sabotage": companion_no_ai_sabotage,
		"companion_no_ai_corps": companion_no_ai_corps, "companion_protect_player_prisoners": companion_protect_player_prisoners,
		"companion_fog": companion_fog.duplicate(),
		"companion_tactic_allocation": companion_tactic_allocation.duplicate(),
		"companion_tactic_parameters": companion_tactic_parameters.duplicate(true),
		"companion_formation_parameters": companion_formation_parameters.duplicate(true),
		"companion_officer_tiers": companion_officer_tiers.duplicate(true),
		"companion_friendships": companion_friendships.duplicate(),
		"companion_friendship_table": companion_friendship_table,
		"companion_experience_limit": companion_experience_limit,
		"companion_affinity_coefficient": companion_affinity_coefficient,
		"companion_ai_disorder_enabled": companion_ai_disorder_enabled,
		"companion_ai_disorder": companion_ai_disorder,
		"companion_anti_player_coefficient": companion_anti_player_coefficient,
		"companion_coalition_periods": companion_coalition_periods,
		"companion_tactic_ability": companion_tactic_ability,
		"companion_tactic_counter_morale": companion_tactic_counter_morale,
		"companion_tactic_naval_training": companion_tactic_naval_training,
		"companion_tactic_same_family": companion_tactic_same_family,
		"companion_tactic_goose_linkage": companion_tactic_goose_linkage,
		"companion_leader_inspire": companion_leader_inspire,
		"companion_second_tactic": companion_second_tactic,
		"companion_proficiency_scaled": companion_proficiency_scaled,
		"companion_proficiency_daily_off": companion_proficiency_daily_off,
		"companion_proficiency_tactic_bonus": companion_proficiency_tactic_bonus,
		"companion_proficiency_siege_formation": companion_proficiency_siege_formation,
		"companion_battle": companion_battle.duplicate(),
		"command_force_order": command_force_order.duplicate(),
		"rng_state": str(rng.state), "forces": _encode_records(forces, FORCE_FIELDS), "foreign_stores": foreign_stores.duplicate(true),
		"cities": _encode_records(cities, CITY_FIELDS), "facilities": _encode_records(facilities, FACILITY_FIELDS), "armies": _encode_records(armies, ARMY_FIELDS),
		"garrison_coverage": garrison_coverage.duplicate(true),
		"persons": officers, "registered_officer_texts": registered_officer_texts.duplicate(true),
		"treasures": _encode_records(treasures, TREASURE_FIELDS), "patrol_special_pairs": patrol_special_pairs.duplicate(true),
		"commerce_special_pairs": commerce_special_pairs.duplicate(true), "agriculture_special_pairs": agriculture_special_pairs.duplicate(true), "training_special_pairs": training_special_pairs.duplicate(true), "repair_special_pairs": repair_special_pairs.duplicate(true),
		"patrol_comment_outside": patrol_comment_outside.duplicate(true), "patrol_comment_hidden_outside": patrol_comment_hidden_outside,
		"forecast_outside": forecast_outside.duplicate(), "progress_log": progress_log.duplicate(true),
		"chronicle": chronicle.duplicate(true), "trainee_recommendation": trainee_recommendation.duplicate(true)}


static var _army_properties := _property_names(ARMY_FIELDS)


static func _property_names(fields: Array) -> Array[StringName]:
	# Object.get uses StringName, while save dictionaries keep their String keys.
	var properties: Array[StringName] = []
	properties.assign(fields)
	return properties


static func _encode_records(records: Dictionary, fields: Array) -> Array:
	var rows := []
	var properties := _army_properties if is_same(fields, ARMY_FIELDS) else _property_names(fields)
	for record: RefCounted in records.values():
		rows.append(_encode_record(record, fields, properties))
	return rows


static func army_snapshot(army: Army) -> Dictionary:
	return _encode_record(army, ARMY_FIELDS, _army_properties)


static func _encode_record(record: RefCounted, fields: Array, properties: Array[StringName]) -> Dictionary:
	var row := {}
	for index in fields.size():
		var value: Variant = record.get(properties[index])
		if value is int:
			row[fields[index]] = value
			continue
		elif value is PackedByteArray:
			value = value.hex_encode()
		elif value is Vector2i:
			value = [value.x, value.y]
		elif value is Rect2i:
			value = [value.position.x, value.position.y, value.size.x, value.size.y]
		elif value is Array:
			value = value.duplicate(true)
		row[fields[index]] = value
	return row


class Simulation:
	var before: Dictionary
	var candidate: GameState

	func departure_plan(speech: Dictionary) -> Dictionary:
		return {"before": before, "after": candidate.to_snapshot(), "events": [speech]}


## Only live campaigns may use the typed roster. Saves and externally supplied
## plans must always go through from_snapshot and its field validation.
func begin_simulation() -> Simulation:
	var simulation := Simulation.new()
	simulation.before = to_snapshot()
	simulation.candidate = _restore(simulation.before, self)
	return simulation


static func from_snapshot(data: Dictionary) -> GameState:
	return _restore(data, null)


static func _restore(data: Dictionary, live: GameState) -> GameState:
	if not data.get("campaign_id") is String or not data.get("rng_state") is String or not data["rng_state"].is_valid_int():
		return null
	var state := GameState.new()
	state.campaign_id = data["campaign_id"]
	if not _integer(data.get("story_mode")) or int(data["story_mode"]) not in StoryMode.values():
		return null
	state.story_mode = int(data["story_mode"])
	var lesson_phase: Variant = data.get("tutorial_phase", 0)
	var phase_count := int({"tutorial_03": 7, "tutorial_04": 6, "tutorial_05": 20}.get(state.campaign_id, 5))
	if not _integer(lesson_phase) or int(lesson_phase) not in range(phase_count):
		return null
	state.tutorial_phase = int(lesson_phase)
	var prisoner_choices: Variant = data.get("tutorial_prisoner_choices", 0)
	if not _integer(prisoner_choices) or int(prisoner_choices) not in range(4):
		return null
	state.tutorial_prisoner_choices = int(prisoner_choices)
	var sabotage_result: Variant = data.get("tutorial_sabotage_result", 0)
	if not _integer(sabotage_result) or int(sabotage_result) not in range(3):
		return null
	state.tutorial_sabotage_result = int(sabotage_result)
	var review_extended: Variant = data.get("tutorial_review_extended", false)
	if not review_extended is bool:
		return null
	state.tutorial_review_extended = review_extended
	var seal_exchanged: Variant = data.get("yuan_shu_seal_exchanged", false)
	if not seal_exchanged is bool:
		return null
	state.yuan_shu_seal_exchanged = seal_exchanged
	var trial_seen: Variant = data.get("trial_introduction_seen", false)
	if not trial_seen is bool:
		return null
	state.trial_introduction_seen = trial_seen
	for flag: String in ["xuzhou_mirror_seen", "xuzhou_reinforcements_arrived", "xuzhou_truce_offered", "xuzhou_truce_accepted",
			"yuan_shu_jade_seen", "yuan_shu_allies_arrived", "yuan_shu_flood_seen", "yuan_shu_flood_overcome",
			"puyang_xu_chu_hint", "puyang_xu_chu_joined", "puyang_lu_bu_fate", "lu_bu_wuhuan_defeated", "lu_bu_wuhuan_arrived",
			"lu_bu_bronze_bird_seen", "wan_liu_biao_arrived", "wan_liu_biao_duel_resolved", "hebei_yan_liang_dueled",
			"hebei_wen_chou_dueled", "hebei_sun_ce_arrived", "guandu_wuhuan_arrived", "guandu_baima_deployed",
			"guandu_ye_deployed", "guandu_xu_you_event_seen", "guandu_zhang_he_dueled",
			"xuchang_qiang_arrived", "xuchang_zhang_xiu_dueled", "red_cliffs_censer_seen", "red_cliffs_cao_repulsed",
			"red_cliffs_liu_bei_arrived", "red_cliffs_fire", "red_cliffs_huarong", "hefei_lamp_seen",
			"hefei_ambush_seen", "hefei_taishi_fell", "jiangling_zhang_fei_deployed", "jiangling_liu_qi_deployed",
			"jiangling_challenge_seen", "jiangling_duel_seen", "xiangyang_cao_pi_deployed", "xiangyang_shanyue_deployed",
			"xiangyang_sun_shangxiang_fell", "xiangyang_jade_seen", "jiangxia_breakout_seen", "jiangxia_liao_hua_arrived",
			"jiangxia_liao_hua_defeated", "jiangxia_shanyue_deployed", "jiangxia_relief_deployed", "cao_revenge_duel_seen",
			"red_cliffs_rematch_warning_seen", "red_cliffs_rematch_illusion", "red_cliffs_rematch_sisters_missing",
			"red_cliffs_rematch_search_started", "red_cliffs_rematch_sisters_found", "yiling_huang_zhong_fell", "yiling_retreat_started",
			"yiling_liu_bei_arrived", "yiling_nanman_deployed", "shu_yiling_avenged", "shu_yiling_pan_zhang_dueled",
			"shu_yiling_liu_bei_ill", "shu_abacus_seen", "shu_rebel_audience_seen", "shu_rebels_joined",
			"shu_nanman_decided", "shu_ox_lamp_seen", "tianshui_jiang_wei_deployed", "tianshui_jiang_wei_joined",
			"shu_wanwen_illusion_seen", "shu_beast_inkstone_seen", "changan_qiang_deployed", "changan_emperor_rescued",
			"shu_rematch_south_deployed", "shu_rematch_wei_deployed", "shu_rematch_dilu_seen", "shu_xiangyang_wu_deployed",
			"shu_xiangyang_ghosts_arrived", "shu_xiangyang_wei_frightened", "shu_xiangyang_wu_frightened",
			"han_restoration_qiang_deployed", "han_restoration_curse_seen", "xiapi_beihai_reached",
			"ye_yuan_tan_fell", "ye_yuan_shang_fell", "lu_bu_guandu_illusion_seen",
			"jianye_illusion_seen", "jianye_diao_chan_seen"]:
		var recorded: Variant = data.get(flag, false)
		if not recorded is bool:
			return null
		state.set(flag, recorded)
	var lu_bu_relics: Variant = data.get("lu_bu_relics", 0)
	if not _integer(lu_bu_relics) or int(lu_bu_relics) not in range(8):
		return null
	state.lu_bu_relics = int(lu_bu_relics)
	var southern_captures: Variant = data.get("shu_southern_captures", 0)
	if not _integer(southern_captures) or int(southern_captures) not in range(8):
		return null
	state.shu_southern_captures = int(southern_captures)
	var rematch_date: Variant = data.get("wan_duel_rematch_date", -1)
	if not _integer(rematch_date) or int(rematch_date) < -1:
		return null
	state.wan_duel_rematch_date = int(rematch_date)
	var trial_result: Variant = data.get("trial_outcome", Outcome.IN_PROGRESS)
	if not _integer(trial_result) or int(trial_result) not in [Outcome.IN_PROGRESS, Outcome.VICTORY, Outcome.DEFEAT, Outcome.TIME_LIMIT]:
		return null
	state.trial_outcome = int(trial_result) as Outcome
	var coverage: Variant = data.get("garrison_coverage", {})
	if not coverage is Dictionary:
		return null
	for location: Variant in coverage:
		if not location is String or not location.is_valid_int() or int(location) not in range(250) or not coverage[location] is Array:
			return null
		var squares: Array[int] = []
		for square: Variant in coverage[location]:
			if not _integer(square) or int(square) not in range(40000):
				return null
			squares.append(int(square))
		state.garrison_coverage[location] = squares
	if not data.get("player_army_returned") is bool:
		return null
	state.player_army_returned = data["player_army_returned"]
	for field: String in ["period_start_pending", "imperial_succession_pending", "han_dynasty_abolished", "shanyang_gong_completed", "imperial_rite_completed",
			"bronze_bird_terrace_completed", "cai_yan_concluded", "guandu_completed", "red_cliffs_completed", "qiao_marriage_completed", "sun_marriage_completed",
			"show_other_force_tactics", "show_other_force_orders", "battle_deaths_enabled", "train_rankers", "companion_no_natural_death",
			"companion_auto_domestic", "companion_ai_diplomatic_ranking", "companion_ai_treasure_search", "companion_extended_ability_growth", "companion_dynamic_ability_growth", "companion_region_cities",
			"companion_sortie_memory", "companion_advisor_judgment", "companion_no_exploration_healing", "companion_no_personnel_relocation",
			"companion_no_delegated_support", "companion_development_corps_draft", "companion_personality_offense",
			"companion_ai_group_attack", "companion_ai_timed_departure", "companion_ai_tribal_formations", "companion_ai_field_formation",
			"companion_discord_true_actor", "companion_instigation_hide_notice", "companion_instigation_preserve_loyalty",
			"companion_diplomatic_affinity", "companion_personnel_affinity", "companion_ai_captive_enlistment", "companion_relay_relief",
			"companion_player_frontier_transport",
			"companion_no_ai_discord", "companion_no_ai_sabotage", "companion_no_ai_corps", "companion_protect_player_prisoners", "companion_friendship_table"]:
		if not data.get(field) is bool:
			return null
		state.set(field, data[field])
	var relay: Variant = data.get("companion_relay_retry_day")
	if not relay is Dictionary:
		return null
	for site: Variant in relay:
		var retry: Variant = relay[site]
		if not site is String or not site.is_valid_int() or int(site) not in range(250) or not _integer(retry) or retry < 0:
			return null
		state.companion_relay_retry_day[site] = int(retry)
	var year_offset: Variant = data.get("companion_year_offset")
	if not _integer(year_offset) or year_offset < -COMPANION_YEAR_OFFSET_MAX or year_offset > COMPANION_YEAR_OFFSET_MAX:
		return null
	state.companion_year_offset = int(year_offset)
	var fog: Variant = data.get("companion_fog", DEFAULT_COMPANION_FOG)
	if not fog is Dictionary or not fog.get("enabled") is bool:
		return null
	state.companion_fog["enabled"] = fog["enabled"]
	for key: String in COMPANION_FOG_RANGES:
		var limit: Vector2i = COMPANION_FOG_RANGES[key]
		var value: Variant = fog.get(key)
		if not _integer(value) or int(value) < limit.x or int(value) > limit.y:
			return null
		state.companion_fog[key] = int(value)
	var allocation: Variant = data.get("companion_tactic_allocation", DEFAULT_TACTIC_ALLOCATION)
	if not allocation is Array or allocation.size() != DEFAULT_TACTIC_ALLOCATION.size():
		return null
	for index in allocation.size():
		var value: Variant = allocation[index]
		if not _integer(value) or int(value) not in range(TACTIC_ALLOCATION_MIN, TACTIC_ALLOCATION_MAX + 1):
			return null
		state.companion_tactic_allocation[index] = int(value)
	var tactic_parameters: Variant = data.get("companion_tactic_parameters", {})
	if not tactic_parameters is Dictionary:
		return null
	for id: Variant in tactic_parameters:
		if not id is String or not id.is_valid_int() or int(id) not in range(EDITABLE_TACTIC_COUNT) or id != str(int(id)):
			return null
		var values: Variant = tactic_parameters[id]
		if not values is Dictionary or values.is_empty():
			return null
		var parameters := {}
		for field: Variant in values:
			var value: Variant = values[field]
			if field not in TACTIC_PARAMETER_LIMITS or not _integer(value) or int(value) not in range(TACTIC_PARAMETER_LIMITS[field] + 1):
				return null
			parameters[field] = int(value)
		state.companion_tactic_parameters[id] = parameters
	var formation_parameters: Variant = data.get("companion_formation_parameters", {})
	if not formation_parameters is Dictionary:
		return null
	for id: Variant in formation_parameters:
		if not id is String or not id.is_valid_int() or int(id) not in range(EDITABLE_FORMATION_COUNT) or id != str(int(id)):
			return null
		var values: Variant = formation_parameters[id]
		if not values is Dictionary or values.is_empty():
			return null
		var parameters := {}
		for field: Variant in values:
			var value: Variant = values[field]
			if not FORMATION_PARAMETER_BOUNDS.has(field) or not _integer(value):
				return null
			var bounds: Vector2i = FORMATION_PARAMETER_BOUNDS[field]
			if int(value) < bounds.x or int(value) > bounds.y:
				return null
			parameters[field] = int(value)
		state.companion_formation_parameters[id] = parameters
	var officer_tiers: Variant = data.get("companion_officer_tiers", {})
	if not officer_tiers is Dictionary:
		return null
	for id: Variant in officer_tiers:
		if not id is String or not id.is_valid_int() or int(id) not in range(800) or id != str(int(id)):
			return null
		var values: Variant = officer_tiers[id]
		if not values is Array or values.size() != DEFAULT_OFFICER_TACTIC_TIERS.size():
			return null
		var tiers: Array[int] = []
		for value: Variant in values:
			if not _integer(value) or int(value) not in range(4):
				return null
			tiers.append(int(value))
		state.companion_officer_tiers[id] = tiers
	var friendships: Variant = data.get("companion_friendships", {})
	if not friendships is Dictionary or friendships.size() > COMPANION_FRIENDSHIP_COUNT:
		return null
	for key: Variant in friendships:
		if not key is String:
			return null
		var pair: PackedStringArray = key.split(":")
		if pair.size() != 2 or not pair[0].is_valid_int() or not pair[1].is_valid_int():
			return null
		var first := int(pair[0])
		var second := int(pair[1])
		var bonus: Variant = friendships[key]
		if first not in range(800) or second not in range(first + 1, 800) or key != friendship_key(first, second) or not _integer(bonus) or int(bonus) not in range(61):
			return null
		state.companion_friendships[key] = int(bonus)
	var experience: Variant = data.get("companion_experience_limit", 0)
	if not _integer(experience) or (int(experience) != 0 and int(experience) not in range(1200, 3001)):
		return null
	state.companion_experience_limit = int(experience)
	var affinity: Variant = data.get("companion_affinity_coefficient", 0)
	if not _integer(affinity) or int(affinity) not in range(11):
		return null
	state.companion_affinity_coefficient = int(affinity)
	var disorder_enabled: Variant = data.get("companion_ai_disorder_enabled", false)
	var disorder: Variant = data.get("companion_ai_disorder", 0)
	if not disorder_enabled is bool or not _integer(disorder) or int(disorder) not in range(11):
		return null
	state.companion_ai_disorder_enabled = disorder_enabled
	state.companion_ai_disorder = int(disorder)
	var anti_player: Variant = data.get("companion_anti_player_coefficient", 0)
	var coalition_periods: Variant = data.get("companion_coalition_periods", 36)
	if not _integer(anti_player) or int(anti_player) not in range(11) or not _integer(coalition_periods) or int(coalition_periods) not in range(18, 127):
		return null
	state.companion_anti_player_coefficient = int(anti_player)
	state.companion_coalition_periods = int(coalition_periods)
	var attack_groups: Variant = data.get("companion_attack_groups", DEFAULT_COMPANION_ATTACK_GROUPS)
	if not attack_groups is Dictionary or not _integer(attack_groups.get("day")) or int(attack_groups["day"]) < -1 \
			or not _integer(attack_groups.get("favored_bonus")) or int(attack_groups["favored_bonus"]) not in [10, 25]:
		return null
	state.companion_attack_groups["day"] = int(attack_groups["day"])
	state.companion_attack_groups["favored_bonus"] = int(attack_groups["favored_bonus"])
	var grouped := {}
	for category: String in ["favored", "reduced"]:
		var ids: Variant = attack_groups.get(category)
		if not ids is Array or ids.size() > 50:
			return null
		for id: Variant in ids:
			if not _integer(id) or int(id) not in range(50) or grouped.has(int(id)):
				return null
			grouped[int(id)] = true
			state.companion_attack_groups[category].append(int(id))
	for field: String in ["companion_tactic_ability", "companion_tactic_counter_morale", "companion_tactic_naval_training",
			"companion_tactic_same_family", "companion_tactic_goose_linkage", "companion_second_tactic", "companion_leader_inspire",
			"companion_proficiency_scaled", "companion_proficiency_daily_off", "companion_proficiency_tactic_bonus",
			"companion_proficiency_siege_formation"]:
		var enabled: Variant = data.get(field, false)
		if not enabled is bool:
			return null
		state.set(field, enabled)
	var battle: Variant = data.get("companion_battle", DEFAULT_COMPANION_BATTLE)
	if not battle is Dictionary:
		return null
	for field: String in DEFAULT_COMPANION_BATTLE:
		var value: Variant = battle.get(field, DEFAULT_COMPANION_BATTLE[field])
		if COMPANION_BATTLE_BOUNDS.has(field):
			var bounds: Vector2i = COMPANION_BATTLE_BOUNDS[field]
			if not _integer(value) or int(value) < bounds.x or int(value) > bounds.y:
				return null
			state.companion_battle[field] = int(value)
		elif value is bool:
			state.companion_battle[field] = value
		else:
			return null
	var recognitions: Variant = data.get("historical_recognitions")
	if not recognitions is Array:
		return null
	for recognition: Variant in recognitions:
		if recognition not in RECOGNITIONS or recognition in state.historical_recognitions:
			return null
		state.historical_recognitions.append(recognition)
	for field in ["completed_monuments", "completed_treasure_rites", "completed_beast_sites"]:
		var landmarks: Variant = data.get(field)
		if not landmarks is Array:
			return null
		var completed: Array[int] = []
		for site: Variant in landmarks:
			if not _integer(site) or int(site) not in range(250) or int(site) in completed:
				return null
			completed.append(int(site))
		state.set(field, completed)
	if not _integer(data.get("three_visits_stage")) or int(data["three_visits_stage"]) not in ThreeVisitsStage.values() \
			or not _integer(data.get("three_visits_started")) or int(data["three_visits_started"]) < -1:
		return null
	state.three_visits_stage = int(data["three_visits_stage"])
	state.three_visits_started = int(data["three_visits_started"])
	if not _integer(data.get("chained_plot_stage")) or int(data["chained_plot_stage"]) not in ChainedPlotStage.values():
		return null
	state.chained_plot_stage = int(data["chained_plot_stage"])
	var remembered: Variant = data.get("sortie_memory")
	if not remembered is Dictionary:
		return null
	for id: Variant in remembered:
		var row: Variant = remembered[id]
		if not id is String or not id.is_valid_int() or int(id) not in range(850) or not row is Dictionary or not row.get("leave_first") is bool:
			return null
		for field: Array in [["leader", 0, 849], ["order", 0, 4], ["formation", -1, 27], ["ship", -1, 27], ["soldiers", 0, 40000]]:
			var value: Variant = row.get(field[0])
			if not _integer(value) or value < field[1] or value > field[2]:
				return null
		state.sortie_memory[id] = {"leader": int(row["leader"]), "order": int(row["order"]), "formation": int(row["formation"]),
			"ship": int(row["ship"]), "soldiers": int(row["soldiers"]), "leave_first": row["leave_first"]}
	for spec: Array in [["ranker_ability_reduction", 10], ["ranker_male_cutoff", 100]]:
		var parameter: Variant = data.get(spec[0])
		if not _integer(parameter) or parameter < 0 or parameter > spec[1]:
			return null
		state.set(spec[0], int(parameter))
	var economy: Variant = data.get("companion_economy")
	if not economy is Dictionary or not economy.get("enabled") is bool or not economy.get("double_ai_income") is bool:
		return null
	state.companion_economy["enabled"] = economy["enabled"]
	state.companion_economy["double_ai_income"] = economy["double_ai_income"]
	for field in ["replace_conscription", "ai_auto_draft", "reduce_city_capture_spoils", "unstaffed_decay", "reduced_construction_discount"]:
		var enabled: Variant = economy.get(field, false)
		if not enabled is bool:
			return null
		state.companion_economy[field] = enabled
	var base_wage: Variant = economy.get("no_office_wage", 1)
	if not _integer(base_wage) or int(base_wage) not in range(1, 11):
		return null
	state.companion_economy["no_office_wage"] = int(base_wage)
	var siege_decay: Variant = economy.get("siege_decay", 0)
	if not _integer(siege_decay) or int(siege_decay) not in range(11):
		return null
	state.companion_economy["siege_decay"] = int(siege_decay)
	for kind in ["money", "food", "conscription"]:
		var thresholds: Variant = economy.get(kind)
		if not thresholds is Array or thresholds.size() != 3:
			return null
		var previous := 1
		for index in thresholds.size():
			var point: Variant = thresholds[index]
			if not _integer(point) or point < previous or point > 123:
				return null
			previous = int(point)
			state.companion_economy[kind][index] = previous
	for field: String in ["scenario_id", "head_mode", "scenario_countdown", "grain_price", "difficulty", "combat_intensity", "year", "month", "day", "player_force", "emperor_city", "emperor_facility", "seal_holder"]:
		if not _integer(data.get(field)):
			return null
		state.set(field, int(data[field]))
	if state.month < 1 or state.month > 12 or state.day < 1 or state.day > 30 or state.scenario_countdown < 0 or state.grain_price < 1 or state.grain_price > 15 or state.combat_intensity < 0 or state.combat_intensity > 65535 or (state.period_start_pending and state.day % 10 != 1):
		return null
	state.rng.state = int(data["rng_state"])
	if not data.get("progress_log") is Array:
		return null
	for entry: Variant in data["progress_log"]:
		if not entry is Array or entry.size() != 3 or not _integer(entry[0]) or not _integer(entry[1]) or not _journal_text(entry[2]):
			return null
		state.progress_log.append([int(entry[0]), int(entry[1]), entry[2]])
	if not data.get("chronicle") is Array or data["chronicle"].size() > 100:
		return null
	for entry: Variant in data["chronicle"]:
		if not entry is Array or entry.size() != 5 or not _journal_text(entry[4]):
			return null
		for field in 4:
			if not _integer(entry[field]):
				return null
		if int(entry[1]) not in range(1, 13) or int(entry[2]) not in range(1, 31):
			return null
		state.chronicle.append([int(entry[0]), int(entry[1]), int(entry[2]), int(entry[3]), entry[4]])
	if not data.get("trainee_recommendation") is Dictionary:
		return null
	var recommendation: Dictionary = data["trainee_recommendation"]
	if not recommendation.is_empty():
		for field: String in ["force", "recommender", "tactic"]:
			if not _integer(recommendation.get(field)):
				return null
			state.trainee_recommendation[field] = int(recommendation[field])
		var cause: Variant = recommendation.get("cause", 0)
		var tactic := int(recommendation["tactic"])
		if int(recommendation["force"]) not in range(50) or not _integer(cause) or int(cause) not in range(3) or (int(cause) == 0 and tactic not in range(12)) or (int(cause) != 0 and tactic != -1):
			return null
		if recommendation.has("cause"):
			state.trainee_recommendation["cause"] = int(cause)
		if not recommendation.get("abilities") is Array or recommendation["abilities"].size() != 4:
			return null
		var abilities: Array[int] = []
		for ability: Variant in recommendation["abilities"]:
			if not _integer(ability):
				return null
			abilities.append(int(ability))
		state.trainee_recommendation["abilities"] = abilities
		var candidate: Variant = recommendation.get("candidate")
		if not candidate is Dictionary:
			return null
		var profile := {}
		for field: String in ["portrait", "surname", "given_name", "age"]:
			if not _integer(candidate.get(field)):
				return null
			profile[field] = int(candidate[field])
		if not candidate.get("female") is bool:
			return null
		# Earlier saves only stored the age at the time of recommendation.
		if candidate.has("birth_year"):
			if not _integer(candidate.birth_year) or candidate.birth_year < 0 or candidate.birth_year > state.year + 1 - profile.age:
				return null
			profile.birth_year = int(candidate.birth_year)
		profile["female"] = candidate["female"]
		var given_names := 31 if profile["female"] else 444
		if profile["portrait"] not in range(786, 836) or profile["age"] not in range(15, 33) or profile["surname"] not in range(104) or profile["given_name"] not in range(given_names):
			return null
		for field: String in ["current", "potential"]:
			if not candidate.get(field) is Array or candidate[field].size() != 4:
				return null
			var values: Array[int] = []
			for ability: Variant in candidate[field]:
				if not _integer(ability) or ability < 0 or ability > 100:
					return null
				values.append(int(ability))
			profile[field] = values
		state.trainee_recommendation["candidate"] = profile
		if recommendation.has("training"):
			var training: Variant = recommendation["training"]
			if not training is Dictionary:
				return null
			var coaching := {}
			for field: String in ["mentor", "policy", "remaining"]:
				if not _integer(training.get(field)):
					return null
				coaching[field] = int(training[field])
			if coaching["policy"] not in range(3) or coaching["remaining"] not in range(10):
				return null
			if training.has("skills"):
				if training.has("health"):
					if not _integer(training["health"]) or int(training["health"]) not in range(8):
						return null
					coaching["health"] = int(training["health"])
				var fields := {"talents": 511, "attitude": 4, "compatibility": 149,
					"honor": 15, "ambition": 15, "disposition": 3, "lifespan": 7, "birth_year": state.year}
				for field: String in fields:
					if not _integer(training.get(field)) or training[field] < 0 or training[field] > fields[field]:
						return null
					coaching[field] = int(training[field])
				for spec: Array in [["initial", 4, 100], ["proficiency", 9, 1000], ["skills", 41, 1]]:
					var values: Variant = training.get(spec[0])
					if not values is Array or values.size() != spec[1]:
						return null
					var entries: Array[int] = []
					for value: Variant in values:
						if not _integer(value) or value < 0 or value > spec[2]:
							return null
						entries.append(int(value))
					coaching[spec[0]] = entries
				if training.has("last_lesson"):
					var lesson: Variant = training["last_lesson"]
					if not lesson is Dictionary or not _integer(lesson.get("group")) or not _integer(lesson.get("gain")) or int(lesson["group"]) not in range(-1, 9):
						return null
					coaching["last_lesson"] = {"group": int(lesson["group"]), "gain": int(lesson["gain"])}
				if training.has("story_history"):
					var history: Variant = training["story_history"]
					var absence: Variant = training.get("absence")
					if not history is Array or history.size() > 3 or not training.get("extended") is bool or not _integer(absence) or int(absence) not in [0, 9, 11, 12]:
						return null
					var stories: Array[int] = []
					for value: Variant in history:
						if not _integer(value) or int(value) not in range(1, 28):
							return null
						stories.append(int(value))
					coaching["story_history"] = stories
					coaching["absence"] = int(absence)
					coaching["extended"] = training["extended"]
			state.trainee_recommendation["training"] = coaching
	if not data.get("rank_wages") is Array or data["rank_wages"].size() != 77:
		return null
	for wage: Variant in data["rank_wages"]:
		if not _integer(wage) or wage < 0:
			return null
		state.rank_wages.append(int(wage))
	var outside: Variant = data.get("forecast_outside")
	if not outside is Dictionary:
		return null
	for field: String in ["civilian", "military", "order"]:
		if not _integer(outside.get(field)):
			return null
		state.forecast_outside[field] = int(outside[field])
	for field: String in ["patrol_special_pairs", "commerce_special_pairs", "agriculture_special_pairs", "training_special_pairs", "repair_special_pairs"]:
		if not data.get(field) is Array:
			return null
		for pair: Variant in data[field]:
			if not pair is Array or pair.size() != 2 or not _integer(pair[0]) or not _integer(pair[1]):
				return null
			state.get(field).append([int(pair[0]), int(pair[1])])
	if not data.get("patrol_comment_outside") is Dictionary or not data.get("patrol_comment_hidden_outside") is bool:
		return null
	for id: Variant in data["patrol_comment_outside"]:
		var row: Variant = data["patrol_comment_outside"][id]
		if not id is String or not id.is_valid_int() or not row is Dictionary:
			return null
		for field: String in ["order", "commerce", "durability", "ruler"]:
			if not _integer(row.get(field)):
				return null
		state.patrol_comment_outside[id] = {"order": int(row["order"]), "commerce": int(row["commerce"]),
			"durability": int(row["durability"]), "ruler": int(row["ruler"])}
	state.patrol_comment_hidden_outside = data["patrol_comment_hidden_outside"]
	for group: Array in [["forces", FORCE_FIELDS], ["cities", CITY_FIELDS], ["facilities", FACILITY_FIELDS], ["armies", ARMY_FIELDS], ["persons", PERSON_FIELDS], ["treasures", TREASURE_FIELDS]]:
		if group[0] == "persons" and live != null:
			for officer: Person in live.persons.values():
				if officer.id < 0 or state.persons.has(officer.id) or officer.force_affinity.size() != 50 \
						or officer.proficiency.size() != 9 or officer.skill_levels.size() != 41:
					return null
				state.persons[officer.id] = officer.copy_for_simulation()
			continue
		var rows: Variant = data.get(group[0])
		if not rows is Array:
			return null
		var records: Dictionary = state.get(group[0])
		var fields: Array = group[1]
		var properties := _property_names(fields)
		var other_fields: Dictionary[StringName, int] = {}
		var integer_fields: Array[int] = []
		for item: Variant in rows:
			if not item is Dictionary:
				return null
			var row: Dictionary = item
			var record: RefCounted
			match group[0]:
				"forces": record = Force.new()
				"cities": record = City.new()
				"facilities": record = Facility.new()
				"armies": record = Army.new()
				"persons": record = Person.new()
				"treasures": record = Treasure.new()
			# Derive types once from the model, never from an untrusted save row.
			if records.is_empty():
				for index in fields.size():
					var field := properties[index]
					var kind := typeof(record.get(field))
					if kind == TYPE_INT:
						integer_fields.append(index)
					else:
						other_fields[field] = kind
			for index in integer_fields:
				var number: Variant = row.get(fields[index])
				if number is int:
					record.set(properties[index], number)
				elif _integer(number):
					record.set(properties[index], int(number))
				else:
					return null
			for field: StringName in other_fields:
				var kind := other_fields[field]
				var value: Variant = row.get(field)
				if kind == TYPE_STRING or kind == TYPE_PACKED_BYTE_ARRAY:
					if not value is String:
						return null
					if kind == TYPE_PACKED_BYTE_ARRAY:
						if not is_hex_bytes(value):
							return null
						if (field == &"force_affinity" or field == &"relations") and value.length() != 100:
							return null
						value = value.hex_decode()
				elif kind == TYPE_VECTOR2I or kind == TYPE_RECT2I:
					var count := 4 if kind == TYPE_RECT2I else 2
					if not value is Array or value.size() != count:
						return null
					for part: Variant in value:
						if not _integer(part):
							return null
					value = Vector2i(int(value[0]), int(value[1])) if count == 2 else Rect2i(int(value[0]), int(value[1]), int(value[2]), int(value[3]))
				elif kind == TYPE_ARRAY:
					if not value is Array:
						return null
					if (field == "proficiency" and value.size() != 9) or (field == "skill_levels" and value.size() != 41):
						return null
					var integers: Array[int] = []
					if value is Array[int]:
						integers = value.duplicate()
					else:
						for number: Variant in value:
							if not _integer(number):
								return null
							integers.append(int(number))
					if field == "scholar_audiences":
						if integers.size() > 4 or integers.any(func(site: int) -> bool:
							return site not in [13, 23, 29, 40] or integers.count(site) != 1):
							return null
					value = integers
				elif kind == TYPE_BOOL:
					if not value is bool:
						return null
				else:
					return null
				record.set(field, value)
			var id: int = record.get("id")
			if id < 0 or records.has(id):
				return null
			records[id] = record
	if state.player_force not in range(-1, 50) or state.cities.is_empty() or state.forces.is_empty():
		return null
	if not state.trainee_recommendation.is_empty() and not state.persons.has(state.trainee_recommendation["recommender"]):
		return null
	if state.trainee_recommendation.has("training") and not state.persons.has(state.trainee_recommendation["training"]["mentor"]):
		return null
	if not data.get("foreign_stores") is Dictionary:
		return null
	for key: Variant in data["foreign_stores"]:
		var balances: Variant = data["foreign_stores"][key]
		if not key is String or not key.is_valid_int() or str(int(key)) != key or int(key) not in range(50) or state.forces.has(int(key)) or not balances is Dictionary:
			return null
		for field: String in ["funds", "food"]:
			if not _integer(balances.get(field)) or balances[field] < 0 or balances[field] > 1000000:
				return null
		state.foreign_stores[key] = {"funds": int(balances["funds"]), "food": int(balances["food"])}
	var saved_order: Variant = data.get("command_force_order")
	if not saved_order is Array or (not saved_order.is_empty() and saved_order.size() != state.forces.size()):
		return null
	for entry: Variant in saved_order:
		if not _integer(entry) or not state.forces.has(int(entry)) or state.command_force_order.has(int(entry)):
			return null
		state.command_force_order.append(int(entry))
	var diplomatic_order: Variant = data.get("ai_diplomatic_order")
	if not diplomatic_order is Array:
		return null
	for entry: Variant in diplomatic_order:
		if not _integer(entry) or int(entry) not in range(50) or state.ai_diplomatic_order.has(int(entry)):
			return null
		state.ai_diplomatic_order.append(int(entry))
	if state.emperor_city != -1 and state.emperor_facility != -1:
		return null
	if state.seal_holder != -1 and not state.persons.has(state.seal_holder):
		return null
	for treasure: Treasure in state.treasures.values():
		if treasure.id >= 120 or (treasure.owner != -1 and not state.persons.has(treasure.owner)) or treasure.site not in range(250) or treasure.attribute not in range(-1, 4):
			return null
	var registered_text: Variant = data.get("registered_officer_texts", {})
	if registered_text is not Dictionary:
		return null
	for key: Variant in registered_text:
		var text: Variant = registered_text[key]
		if key is not String or not key.is_valid_int() or int(key) not in range(700, 800) or not state.persons.has(int(key)) or text is not Dictionary:
			return null
		for field: String in ["courtesy", "biography"]:
			var raw: Variant = text.get(field)
			if raw is not String or raw.length() > (8 if field == "courtesy" else 302) or not is_hex_bytes(raw):
				return null
		state.registered_officer_texts[key] = {"courtesy": text["courtesy"], "biography": text["biography"]}
	return validate_campaign(state)


## Check the assembled campaign after decoding a save or resolving a day.
## Returns the same state on success, including normalized garrison formations.
static func validate_campaign(state: GameState) -> GameState:
	for person: Person in state.persons.values():
		if person.formation_position < 0 or person.formation_position > 31 or person.emblem < -1 or person.emblem > 255 or person.prisoner_force < -1 or person.prisoner_force >= 50 or person.honor < 0 or person.honor > 15 or person.home_site < -2 or person.home_site >= 250:
			return null
	for force: Force in state.forces.values():
		if force.merchant_bans < 0 or force.merchant_bans > 255:
			return null
		if force.id >= 50 or force.parent_force < 0 or force.parent_force >= 50 or force.relation_link < -1 or force.relation_link >= 50:
			return null
		if force.relief_periods not in range(20) or (force.relief_periods == 0) != (force.relief_target == -1):
			return null
		if force.relief_periods > 0 and (not state.forces.has(force.relation_link) or state.building(force.relief_target) == null):
			return null
		if force.ai_rival_force < -1 or force.ai_rival_force == force.id or (force.ai_rival_force >= 0 and not state.forces.has(force.ai_rival_force)):
			return null
		if force.corps_policy not in range(-1, 4) or (force.corps_policy >= 0 and force.parent_force == force.id):
			return null
		if (force.corps_policy == 2 and force.corps_target_force not in range(50)) or (force.corps_policy != 2 and force.corps_target_force != -1):
			return null
		if (force.corps_policy == 3 and force.corps_target_site not in range(250)) or (force.corps_policy != 3 and force.corps_target_site != -1):
			return null
		if not state.persons.has(force.ruler) or force.funds < 0 or force.food < 0 or force.reputation < 0 or force.reputation > 1000:
			return null
		if force.captive_ruler != -1:
			var captive: Person = state.persons.get(force.captive_ruler)
			if captive == null or force.captive_ruler == force.ruler or captive.status != 4 or captive.prisoner_force != force.id:
				return null
	var assigned := {}
	for city: City in state.cities.values():
		if (city.owner != -1 and not state.forces.has(city.owner)) or city.order < 0 or city.order > city.max_order or city.formation < -1 or city.formation >= 28:
			return null
		if city.max_order not in range(400, 1001, 100) or city.max_garrison not in range(100000, 500001, 10000):
			return null
		if city.attack_day_limit != 0 and city.attack_day_limit not in range(20, 101):
			return null
		if not city.attack_neighbors.is_empty() and (city.attack_neighbors.size() != 8 or city.attack_neighbors.any(func(id: int) -> bool: return id not in range(51))):
			return null
		if city.combat_target < -1 or city.combat_target >= 1100:
			return null
		if city.defense_tactic not in [-1, 9, 10, 11, 23, 24, 25, 26, 27, 28, 29, 30]:
			return null
		if city.commander != -1 and not city.officers.has(city.commander):
			return null
		for person_id: int in city.officers:
			if not state.persons.has(person_id) or assigned.has(person_id) or state.persons[person_id].location != city.id or state.persons[person_id].status not in [0, 1, 2, 3]:
				return null
			assigned[person_id] = true
	for facility: Facility in state.facilities.values():
		if not state.cities.has(facility.city) or (facility.owner != -1 and not state.forces.has(facility.owner)):
			return null
		if facility.combat_target < -1 or facility.combat_target >= 1100 or facility.formation not in range(-1, 28):
			return null
		# Older construction orders left the original facility slot's formation unset.
		if facility.formation == -1 and facility.building_type in range(6, 10):
			facility.formation = Facility.GARRISON_FORMATION
		if facility.commander != -1 and not facility.officers.has(facility.commander):
			return null
		for person_id: int in facility.officers:
			if not state.persons.has(person_id) or assigned.has(person_id) or state.persons[person_id].location != 50 + facility.id or state.persons[person_id].status not in [0, 1, 2, 3]:
				return null
			assigned[person_id] = true
	for army: Army in state.armies.values():
		if army.id < 250 or army.id >= 1100 or not state.forces.has(army.owner) or state.building(army.source_city) == null:
			return null
		if army.target_building != -1 and (state.building(army.target_building) == null or (army.target_building >= 50 and army.order_type not in [21, 22, 38, 39, 51, 52])):
			return null
		if army.target_army != -1 and (army.target_army == army.id or not state.armies.has(army.target_army) or army.target_building != -1 or army.order_type != 38):
			return null
		if army.combat_target < -1 or army.combat_target >= 1100 or army.order_elapsed < 0 or army.order_elapsed > 65535:
			return null
		if army.personnel_days < 0 or army.exploration_roll < -1 or army.exploration_roll >= 100:
			return null
		if army.study_tactic != -1 and (army.study_tactic not in range(31) or army.order_type != 37 or (army.military_flags & 2) == 0 or army.officers.is_empty()):
			return null
		if army.diplomatic_destination != Vector2i(-1, -1) and (army.order_type not in range(33, 37)
				or not Rect2i(0, 0, 1000, 1000).has_point(army.diplomatic_destination)):
			return null
		if army.order_type == 23 and ((army.military_flags & 2) == 0 or army.exploration_roll < 0 or army.officers.size() != 1):
			return null
		if army.exploration_discovery != -1 and (army.order_type != 23 or army.personnel_days != 0 or not state.persons.has(army.exploration_discovery)):
			return null
		if army.exploration_choice not in ExplorationChoice.values() or (army.exploration_choice != ExplorationChoice.NONE
				and (army.order_type != 23 or army.personnel_days != 0 or army.exploration_discovery != -1)):
			return null
		if army.personnel_site < -1 or army.personnel_site >= 250:
			return null
		if army.order_type == 24 and ((army.military_flags & 2) == 0 or not state.persons.has(army.enlistment_target) or army.enlistment_roll not in range(100) or army.officers.size() != 1):
			return null
		if army.order_type in [21, 22] and ((army.military_flags & 2) == 0 or state.building(army.target_building) == null or army.officers.is_empty()):
			return null
		if army.order_type == 35:
			if (army.military_flags & 2) == 0 or army.officers.size() != 1 or not state.persons.has(army.prisoner_request) or army.prisoner_holder not in range(50) or army.owner == army.prisoner_holder:
				return null
		elif army.prisoner_request != -1 or army.prisoner_holder != -1:
			return null
		if army.order_type in [25, 26, 27, 28, 29, 30, 31, 32]:
			if (army.military_flags & 2) == 0 or army.covert_roll not in range(100) or army.officers.size() != 1:
				return null
			if army.order_type in [25, 26]:
				if army.covert_target not in range(250, 1100) or army.covert_target == army.id:
					return null
			elif army.order_type in [27, 28]:
				if army.covert_target not in range(250, 1100) or army.covert_target == army.id or army.soldiers != (3000 if army.order_type == 28 else 0):
					return null
			elif army.order_type == 29:
				if not state.persons.has(army.covert_target) or army.covert_target == army.officers[0]:
					return null
			elif army.order_type == 32:
				var root: int = state.forces[army.owner].parent_force
				if army.covert_target not in range(50) or army.covert_other_force not in range(50) or army.covert_other_force in [root, army.covert_target] or army.covert_target == root:
					return null
				if not state.forces.has(army.covert_target) and not state.forces.has(army.covert_other_force):
					return null
			elif not (state.cities.has(army.covert_target) if army.covert_target < 50 else state.facilities.has(army.covert_target - 50)):
				return null
		if army.order_type != 32 and army.covert_other_force != -1:
			return null
		if army.raid_treasure != -1 and (army.order_type != 37 or (army.military_flags & 2) == 0 or army.officers.size() != 1 or not state.treasures.has(army.raid_treasure)):
			return null
		if not _valid_gift(state, army):
			return null
		if army.order_type == 34:
			if army.relief_recipient not in range(50) or army.relief_recipient == state.forces[army.owner].parent_force or state.building(army.relief_objective) == null:
				return null
			if army.relief_roll not in range(100) or (army.military_flags & 2) == 0 or army.soldiers != 0 or army.officers.size() != 1:
				return null
		elif army.relief_recipient != -1 or army.relief_objective != -1 or army.relief_roll != -1:
			return null
		if army.order_type == 36:
			if army.surrender_recipient not in range(50) or army.surrender_recipient == state.forces[army.owner].parent_force:
				return null
			if army.surrender_roll not in range(100) or (army.military_flags & 2) == 0 or army.soldiers != 0 or army.officers.size() != 1:
				return null
		elif army.surrender_recipient != -1 or army.surrender_roll != -1:
			return null
		if army.order_type in range(21, 38):
			if not (state.cities.has(army.personnel_site) if army.personnel_site < 50 else state.facilities.has(army.personnel_site - 50)):
				return null
		if army.order_type == 23 and CampaignLoader.exploration_site(state, army.exploration_site) == null:
			return null
		if army.waypoint < -1 or army.waypoint >= 40000 or army.route_waypoint < -1 or army.route_waypoint >= 40000:
			return null
		if army.movement_delay < 0 or army.heading < 0 or army.heading > 7:
			return null
		var project := army.order_type in range(40, 51)
		if (project or army.construction_cell != Vector2i(-1, -1)) and not Rect2i(0, 0, 200, 200).has_point(army.construction_cell):
			return null
		if (army.military_flags & 0x80000) != 0 and not project:
			return null
		if army.formation < -1 or army.formation >= 28 or army.ship < -1 or army.ship >= 28 or army.military_status < 1 or army.military_status > 8:
			return null
		if army.position.x < 0 or army.position.y < 0 or army.position.x >= 1000 or army.position.y >= 1000 or army.soldiers < 0 or army.secondary_soldiers < 0 or army.morale < 0 or army.morale > 100:
			return null
		for person_id: int in army.officers:
			if not state.persons.has(person_id) or assigned.has(person_id) or state.persons[person_id].location != army.id or state.persons[person_id].status not in [0, 1, 2, 3]:
				return null
			assigned[person_id] = true
	return state


static func _valid_gift(state: GameState, army: Army) -> bool:
	var carried := int(army.gift_funds > 0) + int(army.gift_food > 0) + int(army.gift_treasure >= 0)
	if army.order_type == 33:
		if army.gift_target not in range(50) or army.gift_target == state.forces[army.owner].parent_force or army.gift_roll not in range(100) or carried != 1:
			return false
	elif army.gift_target != -1 or army.gift_roll != -1:
		return false
	if army.gift_funds < 0 or army.gift_funds > 10000 or army.gift_food < 0 or army.gift_food > 100000 or army.gift_treasure < -1:
		return false
	if carried == 0:
		return true
	if carried != 1 or army.order_type not in [33, 37] or (army.military_flags & 2) == 0 or army.officers.size() != 1:
		return false
	if army.gift_treasure < 0:
		return true
	var item: Treasure = state.treasures.get(army.gift_treasure)
	return item != null and item.owner == army.officers[0]


static func is_hex_bytes(value: String) -> bool:
	# is_valid_hex_number accepts a leading sign, but hex_decode requires byte pairs.
	return value.is_empty() or (value.length() % 2 == 0 and not value.begins_with("+") \
		and not value.begins_with("-") and value.is_valid_hex_number(false))


static func _journal_text(value: Variant) -> bool:
	return value is String and not value.is_empty() and is_hex_bytes(value)


static func _integer(value: Variant) -> bool:
	return value is int or (value is float and is_finite(value) and value == floor(value) and abs(value) < 9007199254740992.0)


static func garrison_capacity(site: RefCounted) -> int:
	return site.max_garrison if site is City else 250000


static func friendship_key(first: int, second: int) -> String:
	return "%d:%d" % [mini(first, second), maxi(first, second)]


func officer_tactic_tiers(id: int) -> Array[int]:
	return companion_officer_tiers.get(str(id), DEFAULT_OFFICER_TACTIC_TIERS)


func proficiency_limit(id: int, group: int) -> int:
	if id >= 800 or group > 4 or officer_tactic_tiers(id)[group] != 3:
		return 1000
	if companion_experience_limit > 0:
		return companion_experience_limit
	return COMPANION_EXPERIENCE_DEFAULT if companion_officer_tiers.has(str(id)) else 1000


## Returns a person's force within the represented campaign. A prisoner keeps
## the original force independently of the military holding them.
func person_force(person_id: int) -> int:
	var person: Person = persons.get(person_id)
	if person == null:
		return -1
	if person.status == 4:
		return person.prisoner_force
	if person.status not in [0, 1, 2, 3]:
		return -1
	var military: RefCounted = cities.get(person.location) if person.location >= 0 and person.location < 50 else (facilities.get(person.location - 50) if person.location >= 50 and person.location < 250 else armies.get(person.location))
	return military.owner if military != null and military.military_status != 0 else -1


## A saved date inside a period resumes execution. Its first date can accept
## orders only after period preparation has finished.
func is_command_phase() -> bool:
	return not period_start_pending and day % 10 == 1 and campaign_outcome() == Outcome.IN_PROGRESS


## National victories are settled at the period boundary. A lost player
## court can end the campaign during the battle that eliminated it.
func campaign_outcome() -> Outcome:
	if head_mode == 9:
		if trial_outcome != Outcome.IN_PROGRESS:
			return trial_outcome
		return Outcome.DEFEAT if player_force >= 0 and not forces.has(player_force) else Outcome.IN_PROGRESS
	if player_force >= 0 and not forces.has(player_force):
		return Outcome.DEFEAT
	var winner := victorious_force()
	if winner >= 0:
		return Outcome.AI_VICTORY if CampaignLoader.is_nationwide(campaign_id) and winner != player_force else Outcome.VICTORY
	if period_start_pending and year >= 350 and CampaignLoader.is_nationwide(campaign_id):
		return Outcome.TIME_LIMIT
	return Outcome.IN_PROGRESS


func victorious_force() -> int:
	if not campaign_id.is_empty() and CampaignLoader.is_nationwide(campaign_id):
		return _national_victor() if period_start_pending and head_mode not in [2, 9] else -1
	var winner := player_force
	if winner < 0:
		if cities.is_empty():
			return -1
		var seat: City = cities.values()[0]
		var owner: Force = forces.get(seat.owner)
		if owner == null:
			return -1
		winner = owner.parent_force
	for force: Force in forces.values():
		if force.id == force.parent_force and force.id != winner and (force.relation_flags & 4) == 0:
			return -1
	for city: City in cities.values():
		if not forces.has(city.owner) or forces[city.owner].parent_force != winner:
			return -1
	return winner


func _national_victor() -> int:
	var ordinary: Array[int] = []
	for force: Force in forces.values():
		if force.id == force.parent_force and (force.relation_flags & 4) == 0:
			ordinary.append(force.id)
	if ordinary.size() == 1:
		return ordinary[0]
	var territory := {}
	for id in range(45):
		var city: City = cities.get(id)
		var owner: Force = forces.get(city.owner) if city != null and city.military_status != 0 else null
		if owner != null and owner.parent_force in ordinary:
			var controlled := int(territory.get(owner.parent_force, 0)) + 1
			if controlled == 45:
				return owner.parent_force
			territory[owner.parent_force] = controlled
	return -1


## Increment the calendar only. The execution system must also run the daily
## game effects; this method alone is not a complete day or turn.
func increment_calendar_day() -> bool:
	command_force_order.clear()
	day += 1
	if day > 30:
		day = 1
		month += 1
		if month > 12:
			month = 1
			year += 1
	return day % 10 == 1


## 0 spring .. 3 winter, as used for map palettes.
func season() -> int:
	return (month - 1) / 3


func ability_growth_limit() -> int:
	return 125 if companion_extended_ability_growth else 100


func ability_growth_chance(officer: Person, base: int) -> int:
	if not companion_dynamic_ability_growth:
		return 3
	var chance := maxi(1, 5 - maxi(0, base - 35) / 15)
	var corps: Force = forces.get(person_force(officer.id))
	var court: Force = forces.get(corps.parent_force) if corps != null else null
	if court == null or (court.id != player_force and (court.relation_flags & 1) == 0):
		chance += 1
	return chance


func practice_ability(officer: Person, field: String) -> bool:
	var base: int = officer.get(field)
	# A capped officer still consumes the practice roll.
	if rng.randi_range(0, 99) >= ability_growth_chance(officer, base) or base >= ability_growth_limit():
		return false
	var factor := 10 - officer.health
	var gain := maxi(1, (base + 1) * factor / 10) - maxi(1, base * factor / 10)
	var effective := "effective_" + field
	officer.set(field, base + 1)
	officer.set(effective, int(officer.get(effective)) + gain)
	return true


func force_name(force_id: int) -> String:
	var force: Force = forces.get(force_id)
	if force == null:
		return ""
	var ruler: Person = persons.get(force.ruler)
	return ruler.surname + ruler.given_name if ruler != null else ""


func force_name_bytes(force_id: int) -> PackedByteArray:
	var force: Force = forces.get(force_id)
	if force == null:
		return PackedByteArray()
	if force.has_country_name:
		return force.country_name_code
	var ruler: Person = persons.get(force.ruler)
	return ruler.surname_code + ruler.given_name_code if ruler != null else PackedByteArray()


func officers_in_city(city_id: int) -> Array[Person]:
	var list: Array[Person] = []
	var city: City = cities.get(city_id)
	if city == null:
		return list
	for person_id: int in city.officers:
		var person: Person = persons.get(person_id)
		if person != null:
			list.append(person)
	return list
