class_name CampaignScreen
extends Node
## Hosts the campaign map, HUD, and command windows.
##
## Debug options after `--`: --campaign <id>, --focus <city id>,
## --select <city id>, --hud-initial 1 (buttons as before the player's turn), --capture <png path> (saves one frame and quits).

signal execution_event_finished(error: Error)
signal execution_motion_finished(error: Error)
signal execution_day_finished(error: Error)
signal execution_period_finished(result: Dictionary)

const MessagePool = preload("res://core/data/message_pool.gd")
const EndingFrame := preload("res://presentation/screens/ending_frame.gd")
const DEFAULT_CAMPAIGN := "luoyang_190"

var state: GameState
var show_opening_advice := false
var opening_city_configuration: Array[Dictionary] = []
var map_view := MapView.new()
var _map_tooltip := preload("res://presentation/map/map_tooltip.gd").new()
var hud := MainHud.new()
var city_menu := CityMenu.new()
const PatrolDialogClass := preload("res://presentation/menu/patrol_dialog.gd")
const PatrolRulesClass := preload("res://core/rules/patrol.gd")
const PatrolFeedbackClass := preload("res://core/rules/patrol_feedback.gd")
const DevelopmentRulesClass := preload("res://core/rules/development.gd")
const DevelopmentFeedbackClass := preload("res://core/rules/development_feedback.gd")
const RepairRules := preload("res://core/rules/repair.gd")
const Market := preload("res://core/rules/grain_market.gd")
const TrainingRules := preload("res://core/rules/training.gd")
const TrainingFeedback := preload("res://core/rules/training_feedback.gd")
const RecruitmentRules := preload("res://core/rules/recruitment.gd")
const RecruitmentFeedback := preload("res://core/rules/recruitment_feedback.gd")
const OrdinaryMessageClass := preload("res://presentation/menu/ordinary_message.gd")
const BushoMessageClass := preload("res://presentation/menu/busho_message.gd")
const OfficerAudience := preload("res://presentation/menu/officer_audience.gd")
const CaptiveDisposition := preload("res://core/sim/captive_ruler_disposition.gd")
const CampaignJournal := preload("res://core/sim/campaign_journal.gd")
const FreeOfficers := preload("res://core/sim/free_officers.gd")
const AudienceFeedback := preload("res://core/rules/battle_feedback.gd")
const SlotText := preload("res://core/data/original_text_encoding.gd")
const FoundedForceAdvice := preload("res://core/rules/founded_force_advice.gd")
const XinyeTutorial := preload("res://core/sim/xinye_tutorial.gd")
const IntroTutorial := preload("res://core/sim/intro_tutorial.gd")
const XinyeSortieTutorial := preload("res://core/sim/xinye_sortie_tutorial.gd")
const XinyeSiegeTutorial := preload("res://core/sim/xinye_siege_tutorial.gd")
const XiapiTutorial := preload("res://core/sim/xiapi_tutorial.gd")
const TrialStory := preload("res://core/sim/trial_story.gd")
const OfficerRegistryData := preload("res://core/save/officer_registry.gd")
const XuzhouTrial := preload("res://core/sim/xuzhou_trial.gd")
const TrialResultBanner := preload("res://presentation/screens/trial_result_banner.gd")
const CoachingFeedback := preload("res://core/rules/coaching_feedback.gd")
const OfficerTraining := preload("res://core/sim/officer_training.gd")
const TraineeCoachingDialog := preload("res://presentation/menu/trainee_coaching_dialog.gd")
const SortieFlowClass := preload("res://presentation/menu/sortie_command_flow.gd")
const TransferDialog := preload("res://presentation/menu/transfer_dialog.gd")
const SummonDialog := preload("res://presentation/menu/summon_dialog.gd")
const ExplorationDialog := preload("res://presentation/menu/exploration_dialog.gd")
const Exploration := preload("res://core/commands/exploration.gd")
const BronzeBirdTerrace := preload("res://core/sim/bronze_bird_terrace.gd")
const Shanyang := preload("res://core/sim/shanyang_gong.gd")
const Community := preload("res://core/sim/community_exploration.gd")
const Landmarks := preload("res://core/sim/landmark_exploration.gd")
const Merchant := preload("res://core/sim/merchant_investment.gd")
const Wildlife := preload("res://core/sim/wildlife_exploration.gd")
const RuralConflict := preload("res://core/sim/rural_conflict.gd")
const Bandits := preload("res://core/sim/bandit_exploration.gd")
const SpecialistVisits := preload("res://core/sim/specialist_visits.gd")
const CaiYan := preload("res://core/sim/cai_yan_return.gd")
const MysticBook := preload("res://core/sim/mystic_book.gd")
const Scholars := preload("res://core/sim/scholar_encounters.gd")
const CountryTitles := preload("res://core/rules/country_titles.gd")
const TacticStudy := preload("res://core/sim/tactic_study.gd")
const EnlistmentDialog := preload("res://presentation/menu/enlistment_dialog.gd")
const TransportDialog := preload("res://presentation/menu/troop_transport_dialog.gd")
const ConstructionDialog := preload("res://presentation/menu/construction_dialog.gd")
const FacilityRemoval := preload("res://core/commands/facility_removal.gd")
const RewardDialog := preload("res://presentation/menu/reward_dialog.gd")
const Reward := preload("res://core/rules/officer_reward.gd")
const AdvisorDialog := preload("res://presentation/menu/advisor_dialog.gd")
const Advisor := preload("res://core/rules/advisor_appointment.gd")
const RankDialog := preload("res://presentation/menu/rank_dialog.gd")
const Ranks := preload("res://core/rules/officer_ranks.gd")
const FieldSupportDialog := preload("res://presentation/menu/field_support_dialog.gd")
const GarrisonMissionDialog := preload("res://presentation/menu/garrison_mission_dialog.gd")
const InstigationDialog := preload("res://presentation/menu/instigation_dialog.gd")
const DiplomaticGiftDialog := preload("res://presentation/menu/diplomatic_gift_dialog.gd")
const DiplomaticReliefDialog := preload("res://presentation/menu/diplomatic_relief_dialog.gd")
const DiplomaticReliefReply := preload("res://presentation/menu/diplomatic_relief_reply.gd")
const SurrenderDialog := preload("res://presentation/menu/surrender_dialog.gd")
const CorpsDialog := preload("res://presentation/menu/corps_dialog.gd")
const TreasureAssignmentDialog := preload("res://presentation/menu/treasure_assignment_dialog.gd")
const TreasureAssignment := preload("res://core/commands/treasure_assignment.gd")
const DiplomaticGiftReply := preload("res://presentation/menu/diplomatic_gift_reply.gd")
const DiplomaticGift := preload("res://core/commands/diplomatic_gift.gd")
const DiplomaticRelief := preload("res://core/commands/diplomatic_relief.gd")
const Surrender := preload("res://core/commands/surrender.gd")
const FieldAdvanceFlow := preload("res://presentation/menu/field_advance_flow.gd")
const NewsPanelClass := preload("res://presentation/hud/news_panel.gd")
const PhaseTransition := preload("res://presentation/hud/phase_transition.gd")
const SeasonTransition := preload("res://presentation/hud/season_transition.gd")
const ExecutionMessages := preload("res://presentation/screens/execution_messages.gd")
const CampaignDayClass := preload("res://core/sim/campaign_day.gd")
const WeaponCloseup := preload("res://presentation/battle/weapon_closeup.gd")
const DuelCloseup := preload("res://presentation/battle/duel_closeup.gd")
const TacticLesson := preload("res://presentation/battle/tactic_lesson.gd")
const CampaignMovie := preload("res://presentation/movie_player.gd")
const TacticDefinitions := preload("res://core/data/army_definitions.gd")
const SettingsWindow := preload("res://presentation/menu/settings_window.gd")
const CommandMenu := preload("res://presentation/hud/command_menu.gd")
const ContextTerritory := preload("res://presentation/menu/territory_information_rows.gd")
const ContextCorps := preload("res://presentation/menu/court_information_rows.gd")
const ContextFormations := preload("res://presentation/menu/formation_selector.gd")
const ContextRanks := preload("res://presentation/menu/rank_picker.gd")
const ContextTactics := preload("res://core/rules/tactic_availability.gd")
const MAP_CONTEXT_CAPTIONS := [
	"b3a3a5abb1a1b3f8", "b3a3a5abaa5ab14e", "a661b0ecb1a1b3f8", "a661b0ecaa5ab14e",
	"b3a1b6a4b1a1b3f8", "b3a1b6a4aa5ab14e", "b6d5a44fb1a1b3f8", "b6d5a44faa5ab14e",
	"ad78b9ceb1a1b3f8", "ad78b9ceaa5ab14e", "b6d5a44fc0efa6ec", "b6d5a44fa74caa6b",
	"b6d5a44fb07da7ce", "b6d5a44fb2ee",
]
const MAP_CONTEXT_HELP := [8271, 8272, 8368, 8370, 8273, 8274, 8275, 8276, 8277, 8278, 8431, 8432, 8433, 8434]
const CompanionSettings := preload("res://presentation/menu/companion_settings.gd")
const Vision := preload("res://core/rules/companion_vision.gd")
const VersionInformation := preload("res://presentation/menu/version_information.gd")
const InformationCatalog := preload("res://presentation/menu/information_catalog.gd")
const CorpsResourceEditor := preload("res://presentation/menu/corps_resource_editor.gd")
const BuildingEditor := preload("res://presentation/menu/building_editor.gd")
const OfficerEditor := preload("res://presentation/menu/officer_editor.gd")
const WorldEdit := preload("res://core/commands/world_edit.gd")
const GarrisonCoverage := preload("res://core/rules/garrison_coverage.gd")
const TreasureInformation := preload("res://presentation/menu/treasure_information.gd")
const ArmyInformation := preload("res://presentation/menu/army_information.gd")
const OfficerInformation := preload("res://presentation/menu/officer_information.gd")
const TerritoryInformation := preload("res://presentation/menu/territory_information.gd")
const CourtInformation := preload("res://presentation/menu/court_information.gd")
const HistoryWindow := preload("res://presentation/menu/history_window.gd")
const GlossaryWindow := preload("res://presentation/menu/glossary_window.gd")
const ExitOptions := preload("res://presentation/menu/exit_options.gd")
const StrategicOverview := preload("res://presentation/map/strategic_overview.gd")
const NumberDialog := preload("res://presentation/menu/number_dialog.gd")
const PeriodEconomy := preload("res://core/sim/period_economy.gd")
const ImperialCourt := preload("res://core/sim/imperial_court.gd")
const PrisonerNegotiation := preload("res://core/commands/prisoner_negotiation.gd")
const PrisonerReply := preload("res://presentation/menu/prisoner_reply.gd")
const PrisonerRequestDialog := preload("res://presentation/menu/prisoner_request_dialog.gd")
const PrisonerExecutionDialog := preload("res://presentation/menu/prisoner_execution_dialog.gd")
const PrisonerExecution := preload("res://core/commands/prisoner_execution.gd")
const OfficerDismissalDialog := preload("res://presentation/menu/officer_dismissal_dialog.gd")
const OfficerDismissal := preload("res://core/commands/officer_dismissal.gd")
const ForcePanelClass := preload("res://presentation/hud/force_panel.gd")
const ArmyGeometryClass := preload("res://core/sim/army_geometry.gd")
const TurnOrderClass := preload("res://core/sim/turn_order.gd")
const TurnConfirmationClass := preload("res://presentation/menu/sortie_confirmation.gd")
const AICommands := preload("res://core/ai/ai_command_batch.gd")
const ArmyOrder := preload("res://core/commands/army_order.gd")
var patrol_dialog := PatrolDialogClass.new()
var ordinary_message := OrdinaryMessageClass.new()
var busho_message := BushoMessageClass.new()
var sortie_flow := SortieFlowClass.new()
var transfer_dialog := TransferDialog.new()
var summon_dialog := SummonDialog.new()
var exploration_dialog := ExplorationDialog.new()
var enlistment_dialog := EnlistmentDialog.new()
var discord_dialog := EnlistmentDialog.new()
var transport_dialog := TransportDialog.new()
var construction_dialog := ConstructionDialog.new()
var reward_dialog := RewardDialog.new()
var advisor_dialog := AdvisorDialog.new()
var rank_dialog := RankDialog.new()
var support_dialog := FieldSupportDialog.new()
var sabotage_dialog := GarrisonMissionDialog.new()
var raid_dialog := GarrisonMissionDialog.new()
var _garrison_mission_dialog := sabotage_dialog
var instigation_dialog := InstigationDialog.new()
var diplomatic_gift_dialog := DiplomaticGiftDialog.new()
var diplomatic_relief_dialog := DiplomaticReliefDialog.new()
var surrender_dialog := SurrenderDialog.new()
var corps_dialog := CorpsDialog.new()
var treasure_award_dialog := TreasureAssignmentDialog.new()
var treasure_confiscation_dialog := TreasureAssignmentDialog.new()
var prisoner_execution_dialog := PrisonerExecutionDialog.new()
var officer_dismissal_dialog := OfficerDismissalDialog.new()
var diplomatic_gift_reply: CanvasLayer
var diplomatic_relief_response: CanvasLayer
var diplomatic_relief_terms: CanvasLayer
var surrender_reply: CanvasLayer
var exploration_audience: CanvasLayer
var field_advance_flow := FieldAdvanceFlow.new()
var officer_registry_path := OfficerRegistryData.PATH
var news_panel := NewsPanelClass.new()
var _phase_transition := PhaseTransition.new()
var _season_transition := SeasonTransition.new()
var _transition_skip_press: InputEvent
var _shortcut_presses: Dictionary[int, bool] = {}
var _right_press_pending := false
var _right_press_in_dialog := false
var force_panel := ForcePanelClass.new()
var turn_confirmation := TurnConfirmationClass.new()
var prisoner_reply: CanvasLayer
var prisoner_request := PrisonerRequestDialog.new()
var prisoner_offer: CanvasLayer
var succession_selector: PersonSelector
var _prisoner_reply_active := false
var _turn_confirmation_active := false
var _returning_to_main_menu := false
var _exit_confirmation := -1
var _ending_movie: CampaignMovie
var _execution_movie: CampaignMovie
var _ending_force_turn := -1
var _sortie_active := false
var _sortie_speech_active := false
var _sortie_plan := {}
var _execution_feedback: Array[Dictionary] = []
var _execution_feedback_active := false
var _execution_message_limit := 0
var _execution_motion_ids: Array[int] = []
var _execution_motions_pending := false
var _execution_motion_running := false
var _execution_motion_step := 0
var _execution_motion_elapsed := 0.0
var _execution_progress_base := 0
var _execution_day := {}
var _execution_day_index := 0
var _execution_day_limit := 0
var _execution_siege_remaining := -1.0  # Negative when no battle animation is blocking the event queue.
var _execution_day_waiting_settle := false
var _execution_day_movements: Array[Dictionary] = []
var _execution_day_error: Error = OK
var _execution_reports_before := {}
var _execution_speech_before := 0
var _execution_period_active := false
var _entering_execution := false
var _opening_command_period := false
var _execution_period_limit := 0
var _execution_pause_requested := false
var _patrol_plan := {}
var _patrol_feedback := {}
var _feedback_index := 0
var _options: Dictionary = {}
const SaveService := preload("res://core/save/campaign_save.gd")
const Autosave := preload("res://core/save/campaign_autosave.gd")
const FileMenu := preload("res://presentation/menu/campaign_file_menu.gd")
const CampaignSlots := preload("res://presentation/menu/campaign_slots.gd")
const CampaignMusic := preload("res://presentation/campaign_music.gd")
const GamePreferences = preload("res://presentation/game_preferences.gd")
var soundtrack := CampaignMusic.new()
var _weapon_closeup := WeaponCloseup.new()
var _duel_closeup := DuelCloseup.new()
var _tactic_lesson := TacticLesson.new()
var _pk_settings := SettingsWindow.new()
var _environment_settings := SettingsWindow.new()
var _command_menu := CommandMenu.new()
var _map_object_picker := preload("res://presentation/map/map_object_picker.gd").new()
var _companion := CompanionSettings.new()
var _version_information := VersionInformation.new()
var _information_catalog := InformationCatalog.new()
var _corps_resource_editor := CorpsResourceEditor.new()
var _building_editor := BuildingEditor.new()
var _officer_editor := OfficerEditor.new()
var _treasure_information := TreasureInformation.new()
var _army_information := ArmyInformation.new()
var _army_officers := InformationCatalog.new()
var _officer_information := OfficerInformation.new()
var _officer_items := InformationCatalog.new()
var _officer_catalog_source: CanvasLayer
var _domain_cards := {&"city": TerritoryInformation.new(), &"area": TerritoryInformation.new(),
	&"realm": CourtInformation.new(), &"corps": CourtInformation.new()}
var _related_catalogs: Array[CanvasLayer] = []
var _history_window := HistoryWindow.new()
var _chronology_window := HistoryWindow.new()
var _glossary := GlossaryWindow.new()
var _tutorial_help := GlossaryWindow.new()
var _sortie_help := GlossaryWindow.new()
var _tutorial_guidance: TextureRect
var _exit_options := ExitOptions.new()
var _strategic_overview := StrategicOverview.new()
var _map_context: Dictionary
var _context_catalog: CanvasLayer
var _displayed_region := -2
var _period_choices := ExitOptions.new()
var _merchant_amount: CanvasLayer
var _training_parameter: CanvasLayer
var file_menu := FileMenu.new()
var _slots := CampaignSlots.new()
var _pending_slot_load := ""
var _document_baseline: int
var _web_save: JavaScriptObject
var _web_autosaves: Array[JavaScriptObject] = []
var _web_save_baseline: Variant = null
var _autosave_error := OK
var officer_audience := OfficerAudience.new()
var captive_ruler_audience: CanvasLayer
var trainee_coaching: CanvasLayer
var _audience_active := false
var _ending_layer: CanvasLayer


# Keep art and hit testing in original pixels as the strategy map gains columns.
var _window_size := Vector2i.ZERO


func _fit_campaign() -> void:
	var window := get_window()
	_window_size = window.size
	MapView.WindowPlayback.fit_landscape(window)


func _ready() -> void:
	_fit_campaign()
	get_window().size_changed.connect(_fit_campaign)
	_options = _parse_options()
	if state == null:
		if _options.has("load"):
			var loaded := SaveService.load_from(_options["load"])
			if loaded["error"] != OK:
				push_error("Cannot load campaign: %s" % error_string(loaded["error"]))
				get_tree().quit(1)
				return
			state = loaded["state"]
			file_menu.set_opened_path(_options["load"])
		else:
			state = CampaignLoader.load_campaign(_options.get("campaign", DEFAULT_CAMPAIGN))
	if TrialStory.rules(state) != null and GamePreferences.xuzhou_mirror_seen():
		state.xuzhou_mirror_seen = true
	var cao_story_finale: bool = TrialStory.FINALES.get(state.campaign_id, -1) == 0
	if (state.campaign_id in ["trial_02", "trial_03", "trial_04", "trial_05"] or cao_story_finale) and GamePreferences.yuan_shu_jade_seen():
		state.yuan_shu_jade_seen = true
	if (state.campaign_id in ["trial_04", "trial_05"] or cao_story_finale) and GamePreferences.lu_bu_bronze_bird_seen():
		state.lu_bu_bronze_bird_seen = true
	var sun_story_finale: bool = TrialStory.FINALES.get(state.campaign_id, -1) == 1
	if (state.campaign_id in ["trial_09", "trial_10", "trial_11"] or sun_story_finale) and GamePreferences.red_cliffs_censer_seen():
		state.red_cliffs_censer_seen = true
	if (state.campaign_id in ["trial_10", "trial_11", "trial_12", "trial_13"] or sun_story_finale) and GamePreferences.hefei_lamp_seen():
		state.hefei_lamp_seen = true
	if (state.campaign_id in ["trial_12", "trial_13"] or sun_story_finale) and GamePreferences.xiangyang_jade_seen():
		state.xiangyang_jade_seen = true
	var shu_story_finale: bool = TrialStory.FINALES.get(state.campaign_id, -1) == 2
	if (state.campaign_id in ["trial_17", "trial_18", "trial_19"] or shu_story_finale) and GamePreferences.shu_abacus_seen():
		state.shu_abacus_seen = true
	if (state.campaign_id in ["trial_18", "trial_19", "trial_20", "trial_21"] or shu_story_finale) and GamePreferences.shu_ox_lamp_seen():
		state.shu_ox_lamp_seen = true
	if (state.campaign_id in ["trial_20", "trial_21"] or shu_story_finale) and GamePreferences.shu_beast_inkstone_seen():
		state.shu_beast_inkstone_seen = true
	if state.campaign_id in ["trial_25", "trial_26", "trial_27", "trial_28"]:
		state.lu_bu_relics |= GamePreferences.lu_bu_relics()
	add_child(map_view)
	if not opening_city_configuration.is_empty():
		CompanionSettings.CityConfig.apply(state, opening_city_configuration)
	map_view.setup(state)
	if not opening_city_configuration.is_empty():
		GarrisonCoverage.refresh(state, map_view._terrain)
		opening_city_configuration = []
	map_view.city_clicked.connect(_on_city_clicked)
	map_view.facility_clicked.connect(_on_facility_clicked)
	map_view.army_clicked.connect(_on_army_clicked)
	map_view.overlapping_objects_clicked.connect(_choose_map_command_object)
	map_view.map_held.connect(func(point: Vector2) -> void:
		if not _cancel_map_picker() and point.y < 736 and not _campaign_io_busy():
			_open_map_context(point, false, MOUSE_BUTTON_LEFT))
	var information := preload("res://presentation/map/map_information_text.gd").new()
	add_child(hud)
	hud.setup(state, map_view.font, map_view.geometry.pixel_size, information.messages)
	add_child(_map_tooltip)
	_map_tooltip.setup(map_view, information)
	var boundaries_visible := GamePreferences.map_boundaries_visible()
	map_view.set_boundaries_visible(boundaries_visible)
	hud.set_boundaries_selected(boundaries_visible)
	add_child(_command_menu)
	_command_menu.setup(map_view.font, _hud_command_available, information.messages)
	add_child(_map_object_picker)
	_map_object_picker.setup(map_view.font, hud._info["minimap"]["force_colors"])
	_map_object_picker.hovered.connect(map_view.preview_object)
	_command_menu.command_selected.connect(_on_hud_command_selected)
	hud.button_pressed.connect(_open_hud_command_menu)
	add_child(_strategic_overview)
	_strategic_overview.setup(map_view.font)
	_strategic_overview.close_requested.connect(_close_strategic_overview)
	_strategic_overview.map_picked.connect(func(point: Vector2) -> void:
		map_view.center_on_point(point + Vector2(map_view.geometry.pixel_size.x / 2, 0)))
	add_child(file_menu)
	file_menu.setup(func() -> bool: return not _campaign_io_busy())
	file_menu.file_requested.connect(_on_file_requested)
	file_menu.slots_requested.connect(_open_campaign_slots)
	add_child(_slots)
	_slots.chosen.connect(_on_campaign_slot_chosen)
	_document_baseline = hash(state.to_snapshot())
	file_menu.add_campaign_settings(_open_pk_settings)
	file_menu.add_companion_menu(_open_companion_settings)
	add_child(_companion)
	_companion.setup(map_view.font)
	_companion.vision_changed.connect(map_view.refresh_vision)
	_companion.general_configured.connect(hud.refresh_date)
	_companion.city_changed.connect(_on_companion_city_changed)
	_companion.cities_configured.connect(_on_companion_cities_configured)
	_companion.officer_configuration_requested.connect(_open_companion_officers)
	add_child(_pk_settings)
	_pk_settings.setup(map_view.font, "res://assets/original/art/pk-settings.json")
	_pk_settings.accepted.connect(_apply_pk_settings)
	add_child(_environment_settings)
	_environment_settings.setup(map_view.font, "res://assets/original/art/environment-settings.json")
	_environment_settings.accepted.connect(_apply_environment_settings)
	add_child(_version_information)
	_version_information.setup(map_view.font)
	add_child(_information_catalog)
	_information_catalog.setup(map_view.font)
	_information_catalog.treasure_selected.connect(_show_treasure_information)
	_information_catalog.army_selected.connect(_show_army_information)
	_information_catalog.officer_selected.connect(_show_officer_information.bind(_information_catalog))
	_information_catalog.domain_selected.connect(_show_domain_information.bind(_information_catalog))
	add_child(_corps_resource_editor)
	_corps_resource_editor.setup(map_view.font)
	_corps_resource_editor.committed.connect(func() -> void: force_panel.refresh(state))
	add_child(_building_editor)
	_building_editor.setup(map_view.font, map_view)
	_building_editor.committed.connect(_on_buildings_edited)
	add_child(_officer_editor)
	_officer_editor.setup(map_view.font)
	for card: CanvasLayer in _domain_cards.values():
		add_child(card)
		card.setup(map_view.font)
		card.related_requested.connect(_open_related_information.bind(card))
	for kind: StringName in [&"realm", &"corps"]:
		var card: CanvasLayer = _domain_cards[kind]
		card.ruler_requested.connect(_show_court_ruler.bind(card))
	add_child(_treasure_information)
	_treasure_information.setup(map_view.font)
	_treasure_information.closed.connect(_return_to_item_catalog)
	add_child(_army_information)
	_army_information.setup(map_view.font)
	_army_information.officers_requested.connect(_show_army_officers)
	add_child(_army_officers)
	_army_officers.setup(map_view.font)
	_army_officers.layer = 42
	_army_officers.officer_selected.connect(_show_officer_information.bind(_army_officers))
	add_child(_officer_information)
	_officer_information.setup(map_view.font)
	_officer_information.layer = 43
	_officer_information.closed.connect(_return_to_officer_catalog)
	_officer_information.treasures_requested.connect(_show_officer_treasures)
	add_child(_officer_items)
	_officer_items.setup(map_view.font)
	_officer_items.layer = 44
	_officer_items.treasure_selected.connect(_show_officer_treasure_detail)
	_officer_items.closed.connect(_officer_information._root.show)
	add_child(_history_window)
	_history_window.setup(map_view.font)
	add_child(_chronology_window)
	_chronology_window.setup(map_view.font)
	add_child(_glossary)
	_glossary.setup(map_view.font, "res://assets/original/art/glossary.json")
	add_child(_tutorial_help)
	_tutorial_help.setup(map_view.font, "res://assets/original/art/tutorial-help.json")
	add_child(_sortie_help)
	_sortie_help.setup(map_view.font, "res://assets/original/art/sortie-help.json")
	add_child(_exit_options)
	_exit_options.setup(map_view.font)
	add_child(_period_choices)
	_period_choices.setup(map_view.font)
	_exit_options.selected.connect(_choose_exit_option)
	hud.minimap_clicked.connect(func(point: Vector2) -> void: map_view.center_on_point(point))
	add_child(force_panel)
	force_panel.setup(map_view.font)
	force_panel.row_selected.connect(_on_force_panel_row)
	force_panel.command_selected.connect(_on_force_panel_command)
	force_panel.opened.connect(_refresh_hud_controls)
	force_panel.closed.connect(_on_force_panel_closed)
	force_panel.unavailable.connect(func() -> void: push_error("Force panel requires unrepresented campaign data"))
	add_child(turn_confirmation)
	turn_confirmation.setup(map_view.font)
	turn_confirmation.answered.connect(_on_turn_confirmation_answered)
	add_child(news_panel)
	add_child(_phase_transition)
	add_child(_season_transition)
	_season_transition.date_revealed.connect(func() -> void:
		hud.refresh_date()
		_season_transition.show_emblem(hud.season_emblem()))
	GamePreferences.initialize()
	add_child(soundtrack)
	add_child(_weapon_closeup)
	add_child(_tactic_lesson)
	var battle_font := map_view.font.caption_font()
	if OS.has_feature("web"):
		_prepare_battle_font(battle_font)
	_weapon_closeup._field_font = battle_font
	_duel_closeup._fonts = battle_font
	_weapon_closeup.setup(map_view.font, map_view.siege_effects, map_view._art, map_view.speech.alternate_portraits)
	_weapon_closeup.finished.connect(_on_execution_event_finished)
	add_child(_duel_closeup)
	_duel_closeup.setup(map_view.siege_effects)
	_duel_closeup.finished.connect(_on_execution_event_finished)
	_duel_closeup.captured_mouse_release.connect(_weapon_closeup.release_playback_button)
	_tactic_lesson.captured_mouse_release.connect(_weapon_closeup.release_playback_button)
	# The backdrop is captured before the next pointer poll, also on replay.
	for overlay: Control in [_weapon_closeup._root, _duel_closeup._root, _tactic_lesson._root]:
		overlay.visibility_changed.connect(_on_closeup_visibility_changed.bind(overlay))
	news_panel.setup(map_view.font, map_view.geometry.cells.x, map_view.geometry.pixel_size)
	map_view.siege_effects.map_audio_gain_changed.connect(news_panel.fade_map_audio)
	news_panel.location_selected.connect(func(square: Vector2i) -> void: map_view.center_on_cell(square))
	news_panel.stop_requested.connect(_toggle_execution_pause)
	execution_event_finished.connect(_on_execution_event_finished)
	execution_motion_finished.connect(_on_execution_motion_finished)
	execution_day_finished.connect(_on_execution_period_day_finished)
	add_child(city_menu)
	city_menu.setup(state, map_view.font, information)
	city_menu.terrain = map_view._terrain
	city_menu.command_selected.connect(_on_city_command)
	city_menu.closed.connect(func() -> void: map_view.clear_selection())
	city_menu._root.visibility_changed.connect(_clear_pending_releases)
	# Rotation changes the mapping from the finger to the campaign canvas.
	get_viewport().size_changed.connect(_cancel_map_pointer_presses)
	add_child(patrol_dialog)
	patrol_dialog.setup(map_view.font)
	patrol_dialog.prepared.connect(_on_patrol_prepared)
	add_child(ordinary_message)
	ordinary_message.setup(map_view.font)
	ordinary_message.use_illustrations(map_view._art._indexed_art)
	ordinary_message.closed.connect(_on_ordinary_closed)
	add_child(busho_message)
	busho_message.setup(map_view.font)
	busho_message.alternate_portraits = map_view.speech.alternate_portraits
	busho_message.closed.connect(_on_busho_closed)
	add_child(officer_audience)
	officer_audience.setup(map_view.font)
	var terrain := map_view._terrain
	add_child(sortie_flow)
	sortie_flow.setup(map_view.font, terrain)
	sortie_flow._composition.help_requested.connect(_open_sortie_help.bind(0))
	sortie_flow._settings.help_requested.connect(_open_sortie_help.bind(43))
	sortie_flow._target.candidates_changed.connect(map_view.set_order_targets)
	sortie_flow._target.route_plotted.connect(map_view.show_order_route)
	sortie_flow._target.route_cleared.connect(map_view.clear_order_route)
	map_view.map_target_ids = _map_target_ids
	map_view.sortie_marker_selection = func() -> RefCounted:
		return sortie_flow._target.selection if sortie_flow.choosing_map_target() else null
	sortie_flow.cancelled.connect(func() -> void: _sortie_active = false)
	sortie_flow.prepared.connect(_on_sortie_prepared)
	sortie_flow.unavailable.connect(func(reason: String) -> void: push_error(reason))
	add_child(construction_dialog)
	construction_dialog.setup(map_view.font, map_view)
	construction_dialog.prepared.connect(_on_sortie_prepared)
	construction_dialog.cancelled.connect(func() -> void: _sortie_active = false)
	map_view.is_construction_picker_open = construction_dialog.picking_site
	map_view.empty_clicked.connect(construction_dialog.choose_cell)
	map_view.empty_clicked.connect(sortie_flow._target.choose_waypoint)
	map_view.exploration_region_clicked.connect(exploration_dialog.choose_target)
	map_view.exploration_targets = exploration_dialog.map_targets
	add_child(transfer_dialog)
	transfer_dialog.setup(map_view.font, terrain)
	transfer_dialog.prepared.connect(func(plan: Dictionary) -> void:
		_sortie_active = true
		_on_sortie_prepared(plan))
	add_child(summon_dialog)
	summon_dialog.setup(map_view.font, terrain)
	summon_dialog.prepared.connect(func(plan: Dictionary) -> void:
		_sortie_active = true
		_on_sortie_prepared(plan))
	for squad_order: int in [30, 31]:
		var dialog := sabotage_dialog if squad_order == 30 else raid_dialog
		add_child(dialog)
		dialog.setup(map_view.font, terrain, squad_order)
		dialog.advice_requested.connect(_show_mission_advice)
		dialog.prepared.connect(func(plan: Dictionary) -> void:
			_sortie_active = true
			_on_sortie_prepared(plan))
	add_child(instigation_dialog)
	instigation_dialog.setup(map_view.font, terrain)
	instigation_dialog.advice_requested.connect(_show_mission_advice)
	instigation_dialog.prepared.connect(func(plan: Dictionary) -> void:
		_sortie_active = true
		_on_sortie_prepared(plan))
	add_child(diplomatic_gift_dialog)
	diplomatic_gift_dialog.setup(map_view.font, terrain)
	add_child(diplomatic_relief_dialog)
	diplomatic_relief_dialog.setup(map_view.font, terrain)
	diplomatic_relief_dialog.advice_requested.connect(_show_mission_advice)
	diplomatic_relief_dialog.prepared.connect(func(plan: Dictionary) -> void:
		_sortie_active = true
		_on_sortie_prepared(plan))
	add_child(surrender_dialog)
	surrender_dialog.setup(map_view.font, terrain)
	surrender_dialog.advice_requested.connect(_show_mission_advice)
	surrender_dialog.prepared.connect(func(plan: Dictionary) -> void:
		_sortie_active = true
		_on_sortie_prepared(plan))
	add_child(corps_dialog)
	corps_dialog.setup(map_view.font, terrain)
	corps_dialog.prepared.connect(_apply_corps_assignment)
	for dialog in [treasure_award_dialog, treasure_confiscation_dialog]:
		add_child(dialog)
		dialog.setup(map_view.font, dialog == treasure_confiscation_dialog)
		dialog.prepared.connect(_on_patrol_prepared)
	add_child(prisoner_execution_dialog)
	prisoner_execution_dialog.setup(map_view.font)
	prisoner_execution_dialog.confirmed.connect(func(id: int) -> void:
		_on_personnel_disposition(PrisonerExecution.prepare(state, map_view._terrain, id)))
	add_child(officer_dismissal_dialog)
	officer_dismissal_dialog.setup(map_view.font)
	officer_dismissal_dialog.confirmed.connect(func(ids: Array[int]) -> void:
		_on_personnel_disposition(OfficerDismissal.prepare(state, map_view._terrain, ids)))
	diplomatic_gift_dialog.advice_requested.connect(_show_mission_advice)
	diplomatic_gift_dialog.prepared.connect(func(plan: Dictionary) -> void:
		_sortie_active = true
		_on_sortie_prepared(plan))
	add_child(prisoner_request)
	prisoner_request.setup(map_view.font, terrain)
	prisoner_request.prepared.connect(func(plan: Dictionary) -> void:
		_sortie_active = true
		_on_sortie_prepared(plan))
	add_child(exploration_dialog)
	exploration_dialog.setup(map_view.font, terrain)
	exploration_dialog.advice_requested.connect(_show_mission_advice)
	exploration_dialog.prepared.connect(func(plan: Dictionary) -> void:
		_sortie_active = true
		_on_sortie_prepared(plan))
	add_child(enlistment_dialog)
	enlistment_dialog.setup(map_view.font)
	enlistment_dialog.advice_requested.connect(_show_mission_advice)
	enlistment_dialog.prepared.connect(func(plan: Dictionary) -> void:
		_sortie_active = true
		_on_sortie_prepared(plan))
	add_child(discord_dialog)
	discord_dialog.setup(map_view.font, terrain, true)
	discord_dialog.advice_requested.connect(_show_mission_advice)
	discord_dialog.prepared.connect(func(plan: Dictionary) -> void:
		_sortie_active = true
		_on_sortie_prepared(plan))
	add_child(transport_dialog)
	transport_dialog.setup(map_view.font, terrain)
	transport_dialog._targets.candidates_changed.connect(map_view.set_order_targets)
	transport_dialog._targets.route_plotted.connect(map_view.show_order_route)
	transport_dialog._targets.route_cleared.connect(map_view.clear_order_route)
	map_view.empty_clicked.connect(transport_dialog._targets.choose_waypoint)
	transport_dialog.help_requested.connect(_open_sortie_help)
	transport_dialog.prepared.connect(func(plan: Dictionary) -> void:
		_sortie_active = true
		_on_sortie_prepared(plan))
	add_child(reward_dialog)
	reward_dialog.setup(map_view.font)
	reward_dialog.prepared.connect(_on_patrol_prepared)
	add_child(advisor_dialog)
	advisor_dialog.setup(map_view.font)
	advisor_dialog.prepared.connect(_on_patrol_prepared)
	add_child(rank_dialog)
	rank_dialog.setup(map_view.font)
	rank_dialog.prepared.connect(_on_patrol_prepared)
	add_child(support_dialog)
	support_dialog.setup(map_view.font, map_view)
	support_dialog.advice_requested.connect(_show_mission_advice)
	support_dialog.prepared.connect(func(plan: Dictionary) -> void:
		_sortie_active = true
		_on_sortie_prepared(plan))
	add_child(field_advance_flow)
	field_advance_flow.setup(map_view.font, terrain)
	field_advance_flow._target.candidates_changed.connect(map_view.set_order_targets)
	field_advance_flow._target.route_plotted.connect(map_view.show_order_route)
	field_advance_flow._target.route_cleared.connect(map_view.clear_order_route)
	map_view.empty_clicked.connect(field_advance_flow._target.choose_waypoint)
	field_advance_flow.help_requested.connect(_open_sortie_help)
	field_advance_flow.prepared.connect(func(plan: Dictionary) -> void:
		_sortie_active = true
		_on_sortie_prepared(plan))
	var fallback_city: int = 15 if state.cities.has(15) else state.cities.keys()[0]
	var initial_focus: RefCounted = state.facilities.get(state.emperor_facility)
	if initial_focus == null:
		initial_focus = state.cities.get(state.emperor_city, state.cities[fallback_city])
	var focus: RefCounted = state.cities.get(int(_options.get("focus", -1)), initial_focus)
	# Edge scrolling runs after the screen tick. Update the frame on the
	# same camera change as the terrain, including the initial centering.
	map_view.view_changed.connect(func() -> void:
		hud.set_view(map_view.camera.position, map_view.get_viewport_rect().size))
	map_view.center_on_cell(focus.cell)
	map_view.view_changed.connect(_update_map_region)
	var selected := int(_options.get("select", -1))
	if state.cities.has(selected):
		_on_city_clicked(selected)
	print("camera ", map_view.camera.position)
	if _options.has("capture"):
		_capture(_options["capture"])
	elif not _options.has("hud-initial"):
		call_deferred("_open_current_player_panel")


func _open_current_player_panel() -> void:
	if not is_inside_tree() or get_tree().current_scene != self:
		return
	if _tutorial_completed():
		_return_to_title()
		return
	if state.campaign_outcome() != GameState.Outcome.IN_PROGRESS:
		_present_campaign_ending()
		return
	var starts_new_period := state.period_start_pending
	if starts_new_period:
		_opening_command_period = true
		var result := await _prepare_command_period()
		if result["error"] != OK:
			_opening_command_period = false
			push_warning("Cannot open the command period: %s" % str(result))
			news_panel.open_panel()
			news_panel.set_progress(10, 10)
			_show_execution_paused(true)
			return
		var feedback := await _play_period_opening_events(result["events"])
		_opening_command_period = false
		if feedback != OK:
			push_warning("Cannot show command period notifications: %s" % error_string(feedback))
		if state.campaign_outcome() != GameState.Outcome.IN_PROGRESS:
			_present_campaign_ending()
			return
	if state.player_force < 0:
		_begin_observing()
	elif state.is_command_phase():
		var trial := TrialStory.rules(state)
		if trial != null and trial.introduction_pending(state):
			var briefing: Dictionary = trial.introduction(state)
			var error: Error = briefing["error"]
			if error == OK:
				error = await _play_period_opening_events(briefing["events"])
			if error == OK and state.campaign_id in TrialStory.OPENING_ORDERS:
				var ambush: Dictionary = trial.opening_orders(state, map_view._terrain)
				error = ambush["error"]
				if error == OK:
					map_view.refresh_armies(true)
					error = await _play_period_opening_events(ambush["events"])
			if error != OK:
				push_error("Cannot display %s introduction: %s" % [state.campaign_id, error_string(error)])
				return
			state.trial_introduction_seen = true
		elif show_opening_advice or (IntroTutorial.applies(state) and state.tutorial_phase == IntroTutorial.Phase.INTRODUCTION):
			show_opening_advice = true
			_write_autosave()
			await _present_command_entry()
			var advice_error := await _present_opening_advice()
			show_opening_advice = false
			if advice_error != OK:
				push_error("Cannot display opening advice: %s" % error_string(advice_error))
		elif starts_new_period:
			await _present_command_entry()
		await _enter_player_command_phase()
	elif not state.period_start_pending and not _execution_active():
		soundtrack.play_track(CampaignMusic.execution_track(state))
		news_panel.open_panel()
		news_panel.personnel_tasks.show_orders(state, state.day - 1)
		news_panel.set_progress((state.day - 1) % 10, 10)
		_show_execution_paused(true)


func _present_opening_advice() -> Error:
	if state.head_mode == 2:
		return await _present_tutorial_ready()
	var campaign := CampaignLoader.campaign_definition(state.campaign_id)
	var suffix := "" if state.player_force == int(campaign["player_force"]) else "_%d" % state.player_force
	var variant := "_fictional" if state.story_mode == GameState.StoryMode.FICTIONAL else ""
	var path := "res://imported/startup/%s_advice%s%s.json" % [state.campaign_id, variant, suffix]
	var advice: Dictionary
	if state.registered_officer_texts.has(str(state.forces[state.player_force].ruler)):
		advice = FoundedForceAdvice.prepare(state)
		if advice["error"] != OK:
			return advice["error"]
	else:
		if not FileAccess.file_exists(path):
			return ERR_FILE_NOT_FOUND
		advice = JSON.parse_string(FileAccess.get_file_as_string(path))
		if advice.is_empty() or int(advice["player"]) != state.player_force or int(advice["story_mode"]) != state.story_mode:
			return ERR_INVALID_DATA
	for speech: Dictionary in advice["speeches"]:
		if not busho_message.open_speech(String(speech["text"]).hex_decode(), int(speech["portrait"]),
				String(speech["speaker"]).hex_decode(), String(speech["force"]).hex_decode(), int(speech["sound"]), GamePreferences.message_seconds()):
			return ERR_INVALID_DATA
		await busho_message.closed
	if not ordinary_message.open(String(advice["ready"]).hex_decode(), GamePreferences.message_seconds(), advice["ready_sound"]["path"]):
		return ERR_INVALID_DATA
	await ordinary_message.closed
	return OK


func _present_tutorial_ready() -> Error:
	var briefing := {"error": OK, "events": []}
	if IntroTutorial.applies(state):
		briefing = IntroTutorial.opening(state)
	elif XinyeTutorial.applies(state):
		briefing = XinyeTutorial.opening(state)
	elif XinyeSortieTutorial.applies(state):
		briefing = XinyeSortieTutorial.opening(state)
	elif XinyeSiegeTutorial.applies(state):
		briefing = XinyeSiegeTutorial.opening(state)
	elif XiapiTutorial.applies(state):
		briefing = XiapiTutorial.opening(state)
	if briefing["error"] != OK:
		return briefing["error"]
	var shown := await _play_period_opening_events(briefing["events"])
	if shown != OK:
		return shown
	var error := MessagePool.ensure_loaded()
	if error != OK:
		return error
	var ruler: GameState.Person = state.persons[state.forces[state.player_force].ruler]
	var name := AudienceFeedback._person_name(AudienceFeedback._officer_name(ruler))
	var atom := func(family: int, slot: int, field: int) -> Variant:
		return name if family == 0 and slot == 0 and field == 0xda else null
	var message := San9MessageVM.new().prepare_with_entities(MessagePool.source, 0x1768, atom, Callable(), 0, state.story_mode)
	if not message["resolved"] or not ordinary_message.open(message["display_bytes"], GamePreferences.message_seconds(),
			"res://imported/messages/sound_27.wav"):
		return ERR_INVALID_DATA
	await ordinary_message.closed
	return OK


func _show_tutorial_guidance() -> void:
	const DIRECTORY := "res://imported/startup/tutorial/"
	var art: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(DIRECTORY + "art.json"))
	var guide: Dictionary = art["guide"]
	var lesson := int(CampaignLoader.campaign_definition(state.campaign_id)["lesson"])
	var phases: Array = guide["phase_messages"][lesson]
	var phase := 0 if XiapiTutorial.applies(state) and not XiapiTutorial.complete(state) else state.tutorial_phase
	var message := int(phases[phase]) if phase < phases.size() else -1
	if message < 0:
		if _tutorial_guidance != null:
			_tutorial_guidance.hide()
		return
	_show_map_guidance(DIRECTORY + "guide_%d.png" % message, Vector2(guide["position"][0], guide["position"][1]))


func _show_map_guidance(path: String, position: Vector2) -> void:
	if _tutorial_guidance == null:
		_tutorial_guidance = TextureRect.new()
		_tutorial_guidance.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hud.add_child(_tutorial_guidance)
	_tutorial_guidance.position = position
	_tutorial_guidance.texture = ImageTexture.create_from_image(OriginalImage.load_png(path))
	_tutorial_guidance.show()


func _prepare_battle_font(font: OriginalFont.CaptionFont) -> void:
	while is_inside_tree() and not font.advance_hash():
		await get_tree().process_frame


func _process(delta: float) -> void:
	# Viewport stretching can resize the physical window without changing the logical viewport.
	if get_window().size != _window_size:
		_fit_campaign()
	if _web_save != null or not _web_autosaves.is_empty() or _autosave_error != OK:
		_poll_save_result()
	_refresh_hud_controls()
	if _phase_transition.active or _season_transition.active or news_panel.is_sliding():
		_map_tooltip.dismiss()
	if _phase_transition.active:
		_phase_transition.advance(delta)
		return
	if news_panel.is_sliding() or _season_transition.active:
		map_view.advance_season_land()
	if _season_transition.active:
		_season_transition.advance(delta)
		return
	if news_panel.is_sliding():
		news_panel.advance_slide(delta)
		return
	_update_map_region()
	if _sync_execution_playback():
		return
	if _execution_period_active and _execution_day.is_empty() and not state.period_start_pending and not _audience_active:
		_start_execution_period_day()
	if _execution_motion_running:
		_execution_motion_elapsed += delta
		if _execution_motion_elapsed >= 0.1:
			_execution_motion_elapsed = 0.0
			_advance_execution_motion()
	if _execution_day_waiting_settle and map_view.army_motions_settled():
		_execution_day_waiting_settle = false
		_continue_execution_day()
	if _execution_siege_remaining >= 0.0:
		_execution_siege_remaining = maxf(0.0, _execution_siege_remaining - delta)
		if _execution_siege_remaining == 0.0 and not map_view.siege_effects.attack_playing() and not map_view.covert_effect_playing():
			_execution_siege_remaining = -1.0
			map_view.siege_effects.stop()
			map_view.stop_covert_effect()
			var completed: Dictionary = _execution_day["events"][_execution_day_index - 1]
			if completed.has("unit_values"):
				map_view.show_battle_values(completed)
			_continue_execution_day()


func _on_closeup_visibility_changed(overlay: Control) -> void:
	if overlay.visible:
		_update_map_region()
	else:
		# Let the closing Control release the pointer before testing the map.
		_update_map_region.call_deferred()


func _update_map_region(point := get_viewport().get_mouse_position()) -> void:
	# The hovered Control can still belong to the previous frame during show().
	var over_map := map_view.pointer_active and not MapView.WindowPlayback.touch_released \
		and not _weapon_closeup._root.visible \
		and not _duel_closeup._root.visible and not _tactic_lesson._root.visible
	var hovered_control := get_viewport().gui_get_hovered_control() if over_map else null
	hud.set_hovered_button(hovered_control)
	var exposed := over_map and Rect2(0, 50, get_viewport().get_visible_rect().size.x, 686).has_point(point) \
		and hovered_control == null
	if exposed and not map_view.touch_panning and map_view._edge_direction(point) == Vector2.ZERO and not city_menu._root.visible \
			and not ordinary_message._root.visible \
			and not busho_message._root.visible and not _campaign_io_busy(true):
		_map_tooltip.update_pointer(point)
	else:
		_map_tooltip.dismiss()
	construction_dialog.update_map_pointer(point if exposed else Vector2.INF)
	var hovered := map_view.hovered_region(point) if exposed else -2
	map_view.set_exploration_targets(exploration_dialog.map_targets(), hovered)
	if hovered == _displayed_region:
		return
	_displayed_region = hovered
	var region := CampaignLoader.exploration_site(state, hovered)
	var city: GameState.City = region if region is GameState.City else state.cities.get(region.city) if region != null else null
	hud.set_hovered_region(exposed, region.name_code if region != null else PackedByteArray(),
		city.name_code if city != null else PackedByteArray())


func _on_city_clicked(city_id: int, origin := Vector2.INF) -> void:
	if diplomatic_relief_dialog.is_active():
		diplomatic_relief_dialog.choose_target(city_id)
		return
	if _garrison_mission_dialog.is_active():
		_garrison_mission_dialog.choose_target(city_id)
		return
	if _player_orders_locked() or support_dialog.is_active():
		return
	if transfer_dialog.is_active():
		transfer_dialog.choose_target(city_id)
		return
	if exploration_dialog.is_active():
		exploration_dialog.choose_target(city_id)
		return
	if transport_dialog.is_active():
		transport_dialog.choose_target(city_id)
		return
	if field_advance_flow.is_active():
		field_advance_flow.choose_target(city_id)
		return
	if _sortie_active and sortie_flow._target._root.visible:
		sortie_flow.choose_target(city_id)
		return
	var city: GameState.City = state.cities[city_id]
	if Vision.active(state) and not Vision.player_owned(state, city.owner):
		return
	_cancel_map_presses()
	map_view.select_city(city_id)
	var mpos := origin if origin.is_finite() else get_viewport().get_mouse_position()
	city_menu.show_city(city_id, mpos, city.owner == state.player_force)


func _on_facility_clicked(facility_id: int, origin: Vector2) -> void:
	if diplomatic_relief_dialog.is_active():
		diplomatic_relief_dialog.choose_target(facility_id + 50)
		return
	if _garrison_mission_dialog.is_active():
		_garrison_mission_dialog.choose_target(facility_id + 50)
		return
	if _player_orders_locked() or support_dialog.is_active():
		return
	if transfer_dialog.is_active():
		transfer_dialog.choose_target(facility_id + 50)
	elif exploration_dialog.is_active():
		exploration_dialog.choose_target(facility_id + 50)
	elif transport_dialog.is_active():
		transport_dialog.choose_target(facility_id + 50)
	elif field_advance_flow.is_active():
		field_advance_flow.choose_target(facility_id + 50)
	elif _sortie_active and sortie_flow._target._root.visible:
		sortie_flow.choose_target(facility_id + 50)
	elif not _sortie_active:
		var location := facility_id + 50
		if Vision.active(state) and not Vision.player_owned(state, state.building(location).owner):
			return
		_cancel_map_presses()
		map_view.select_city(location)
		city_menu.show_facility(location, origin)


func _on_army_clicked(army_id: int, origin: Vector2) -> void:
	if _player_orders_locked() or transfer_dialog.is_active() or exploration_dialog.is_active() or transport_dialog.is_active():
		return
	if support_dialog.is_active():
		support_dialog.choose_map_target(army_id)
		return
	if field_advance_flow.is_active():
		field_advance_flow.choose_target(army_id)
		return
	if _sortie_active:
		if sortie_flow.choosing_map_target():
			sortie_flow.choose_target(army_id)
		return
	if Vision.active(state) and not Vision.player_owned(state, state.armies[army_id].owner):
		return
	_cancel_map_presses()
	city_menu.hide_menu()
	field_advance_flow.open(state, army_id, origin)


func _map_target_ids() -> Variant:
	for picker: CanvasLayer in [sortie_flow._target, support_dialog._targets, transfer_dialog._targets,
			transport_dialog._targets, field_advance_flow._target, _garrison_mission_dialog._targets,
			diplomatic_relief_dialog._targets, exploration_dialog._targets]:
		var targets: Variant = picker.map_targets()
		if targets != null:
			return targets
	return null


func _choose_map_command_object(candidates: Array[int], point: Vector2, compact: bool) -> void:
	var allowed: Variant = _map_target_ids()
	if allowed == null and _player_orders_locked():
		return
	_cancel_map_presses()
	city_menu.hide_menu()
	var campaign := state
	var choose := func(site: int) -> void:
		if state != campaign:
			return
		var targets: Variant = _map_target_ids()
		if targets != allowed or (targets != null and site not in targets):
			return
		if site >= 250:
			_on_army_clicked(site, point)
		elif site >= 50:
			_on_facility_clicked(site - 50, point)
		else:
			_on_city_clicked(site, point)
	var error := _map_object_picker.open(state, candidates, point, choose, _compact_object_rows(compact))
	if error != OK:
		push_error("Cannot open the map object list: %s" % error_string(error))


func _enter_player_command_phase() -> void:
	var trial := TrialStory.rules(state)
	if state.head_mode == 2:
		_show_tutorial_guidance()
	elif trial != null:
		_show_trial_guidance(trial.GUIDE_MESSAGE)
	var visits := preload("res://core/sim/three_visits.gd").recommend(state)
	if not visits.is_empty():
		var error := await _play_period_opening_events([visits])
		if error != OK:
			push_error("Cannot display Xu Shu's recommendation: %s" % error_string(error))
	news_panel.close_panel()
	var opened := begin_player_force_turn(state.player_force)
	if opened != OK:
		push_warning("Cannot present the player's command panel: %s" % error_string(opened))


## Called by the turn controller when the represented player force begins.
func begin_player_force_turn(force_id: int) -> Error:
	if not state.is_command_phase():
		return ERR_UNAVAILABLE
	if force_id != state.player_force:
		return ERR_INVALID_PARAMETER
	if city_menu._root.visible or patrol_dialog._root.visible or _player_orders_locked() or _execution_motions_pending or _execution_feedback_active or _sortie_active or transfer_dialog.is_active() or exploration_dialog.is_active() or transport_dialog.is_active() or support_dialog.is_active() or field_advance_flow.is_active() or not _patrol_plan.is_empty():
		return ERR_BUSY
	if not force_panel.open(state, force_id):
		return ERR_UNAVAILABLE
	_refresh_hud_controls()
	if not _execution_active():
		soundtrack.play_track(CampaignMusic.command_track(state))
	return OK


func _on_force_panel_row(tab: int, id: int) -> void:
	if tab == 9 and not state.persons.has(id):
		return
	var military_id: int = state.persons[id].location if tab == 9 else id
	var rectangle: Rect2i
	if military_id >= 0 and military_id < 250:
		if state.building(military_id) == null:
			return
		rectangle = map_view._terrain.building_rect(state, military_id)
	elif state.armies.has(military_id):
		rectangle = ArmyGeometryClass.subcell_rect(state.armies[military_id], map_view._terrain)
	else:
		return
	map_view.center_on_cell((rectangle.position + rectangle.size / 2) / 5)


# A map picker is intentionally not part of _player_orders_locked(): the
# map must remain clickable to complete that order. Turn advancement has its
# own stricter guard, before any confirmation or execution UI starts.
func _turn_picker_active() -> bool:
	return _sortie_active or sortie_flow._target._root.visible or sortie_flow._composition._root.visible or field_advance_flow.is_active() or transfer_dialog.is_active() or exploration_dialog.is_active() or transport_dialog.is_active() or support_dialog.is_active() or not _patrol_plan.is_empty()


func _turn_advance_blocked() -> bool:
	return _turn_picker_active() or _player_orders_locked() or _campaign_io_busy() or ordinary_message._root.visible or busho_message._root.visible


func _on_force_panel_command(command: int) -> void:
	if command == 1007 and _turn_advance_blocked():
		return
	if _player_orders_locked() or transfer_dialog.is_active() or exploration_dialog.is_active() or transport_dialog.is_active() or support_dialog.is_active() or force_panel._slide_remaining > 0:
		return
	if command == 1005:
		_open_strategic_overview()
		return
	if command != 1007:
		return
	# A city context menu is non-modal; proceed on the first button click.
	if city_menu._root.visible:
		city_menu.hide_menu()
	var text := TurnOrderClass.end_confirmation(state, state.player_force)
	if turn_confirmation.open_question(text):
		_cancel_map_presses()
		_turn_confirmation_active = true
	else:
		push_error("End-turn confirmation could not be displayed")


func _on_turn_confirmation_answered(accepted: bool) -> void:
	if not _turn_confirmation_active:
		return
	_turn_confirmation_active = false
	if not _pending_slot_load.is_empty():
		var path := _pending_slot_load
		_pending_slot_load = ""
		if accepted:
			_complete_slot_load(path)
		return
	if _exit_confirmation >= 0:
		var choice := _exit_confirmation
		_exit_confirmation = -1
		if accepted and choice == ExitOptions.Choice.QUIT:
			MapView.WindowPlayback.quit_game(get_tree())
		elif accepted and choice == ExitOptions.Choice.COMPUTER:
			state.forces[state.player_force].relation_flags &= ~1
			state.player_force = -1
			city_menu.hide_menu()
			if force_panel._root.visible:
				force_panel.close()
			else:
				_begin_observing.call_deferred()
		return
	if _returning_to_main_menu:
		_returning_to_main_menu = false
		if accepted:
			var startup: Node = load("res://scenes/startup.tscn").instantiate()
			startup.start_at_main_menu = true
			var error := get_tree().change_scene_to_node(startup)
			if error != OK:
				startup.free()
				push_error("The original main menu could not be opened: %s" % error_string(error))
		return
	if not accepted:
		return
	_finish_player_force_turn()


func _finish_player_force_turn() -> void:
	# Recheck when the answer is delivered; a stale/repeated signal must
	# never close the panel or transition while an order is unfinished.
	if _turn_advance_blocked():
		return
	_ending_force_turn = state.player_force
	_refresh_hud_controls()
	if force_panel._root.visible:
		force_panel.close()
	else:
		_on_force_panel_closed()


func _on_force_panel_closed() -> void:
	if _ending_force_turn == -1:
		if state.player_force < 0 and not _execution_active():
			_begin_observing()
		return
	var force_id := _ending_force_turn
	_ending_force_turn = -1
	var entry_error := await _present_execution_entry()
	var result := begin_execution_period(GamePreferences.value(GamePreferences.Setting.REPORT), force_id) if entry_error == OK else {"error": entry_error}
	if result["error"] != OK and state.is_command_phase():
		push_warning("Cannot advance campaign: %s" % str(result))
		news_panel.close_panel()
		_show_execution_paused(false)
		begin_player_force_turn(force_id)


func _present_execution_entry() -> Error:
	var error := _phase_transition.play(PhaseTransition.Phase.EXECUTION)
	if error != OK:
		return error
	_entering_execution = true
	if OS.has_feature("web") and not state.armies.is_empty():
		map_view.siege_effects.prefetch_battle_sounds()
	if GamePreferences.weapon_closeups_enabled():
		_weapon_closeup.prefetch_tables()
	_suspend_map_for_transition()
	_refresh_hud_controls()
	await _phase_transition.finished
	news_panel.set_stop_available(true)
	news_panel.slide_open()
	_refresh_hud_controls()
	await news_panel.slide_finished
	_entering_execution = false
	map_view.set_process(true)
	return OK


func _present_command_entry() -> void:
	news_panel.close_panel()
	soundtrack.play_track(CampaignMusic.command_track(state))
	var error := _phase_transition.play(PhaseTransition.Phase.COMMAND)
	if error != OK:
		push_error("Cannot display the original command transition: %s" % error_string(error))
		return
	_suspend_map_for_transition()
	_refresh_hud_controls()
	await _phase_transition.finished
	map_view.set_process(true)


func _suspend_map_for_transition() -> void:
	_cancel_map_presses()
	map_view.set_process(false)


func _clear_pending_releases() -> void:
	_shortcut_presses.clear()
	_right_press_pending = false


func _cancel_map_presses() -> void:
	_shortcut_presses.clear()
	_cancel_map_pointer_presses()


func _cancel_map_pointer_presses() -> void:
	_right_press_pending = false
	# Godot may still deliver the release to a control captured before a modal opened.
	hud.cancel_pointer_presses()
	force_panel.cancel_pointer_presses()
	news_panel.cancel_pointer_presses()
	map_view.cancel_pointer_press()


func apply_ai_training(force_id: int) -> Dictionary:
	return apply_ai_commands(force_id, ["training"])


func apply_ai_remaining(force_id: int) -> Dictionary:
	return apply_ai_commands(force_id, ["remaining"])


func apply_ai_patrol(force_id: int) -> Dictionary:
	return apply_ai_commands(force_id, ["patrol"])


func apply_ai_development(force_id: int, kind: String) -> Dictionary:
	if _command_action_busy():
		return {"error": ERR_BUSY}
	if kind not in ["commerce", "agriculture"]:
		return {"error": ERR_INVALID_PARAMETER}
	return apply_ai_commands(force_id, [kind])


func apply_ai_repair(force_id: int) -> Dictionary:
	return apply_ai_commands(force_id, ["repair"])


## The turn controller supplies the commands in their gameplay order.
func apply_ai_commands(force_id: int, commands: Array[String]) -> Dictionary:
	if _command_action_busy():
		return {"error": ERR_BUSY}
	var result := AICommands.prepare(state, force_id, commands)
	if result["error"] != OK:
		return result
	var candidate := GameState.from_snapshot(result["after"])
	if candidate == null:
		return {"error": ERR_INVALID_DATA}
	state = candidate
	map_view.state = state
	map_view.speech.state = state
	hud.state = state
	city_menu.state = state
	_refresh_ai_buildings(result["events"])
	map_view.refresh_building_labels()
	force_panel.refresh(state)
	return result


func _refresh_ai_buildings(events: Array) -> void:
	for event: Dictionary in events:
		if event.get("type") in ["ai_corps_created", "ai_corps_dissolved"]:
			for site: int in event["buildings"]:
				map_view.refresh_building(site)
		elif event.get("type") == "repair":
			map_view.refresh_building(int(event["military"]))
		elif event.get("kind") in ["commerce", "agriculture"]:
			map_view.refresh_building(int(event["city"]))


func _command_action_busy() -> bool:
	return _player_orders_locked() or force_panel._root.visible or city_menu._root.visible or patrol_dialog._root.visible or _execution_motions_pending or _execution_feedback_active or _sortie_active or transfer_dialog.is_active() or exploration_dialog.is_active() or transport_dialog.is_active() or support_dialog.is_active() or field_advance_flow.is_active() or not _patrol_plan.is_empty()


func _player_orders_locked() -> bool:
	if _editor_active():
		return true
	return state.player_force < 0 or not state.is_command_phase() or show_opening_advice or file_menu.is_choosing_file() or _turn_confirmation_active or _ending_force_turn != -1 or _execution_active() or _audience_active or reward_dialog.is_active() or advisor_dialog.is_active() or rank_dialog.is_active() or enlistment_dialog.is_active() or discord_dialog.is_active() or summon_dialog.is_active() or _garrison_mission_dialog.is_active() or instigation_dialog.is_active() or diplomatic_gift_dialog.is_active() or diplomatic_relief_dialog.is_active() or surrender_dialog.is_active() or corps_dialog.is_active() or treasure_award_dialog.is_active() or treasure_confiscation_dialog.is_active() or prisoner_execution_dialog.is_active() or officer_dismissal_dialog.is_active() or prisoner_request.is_active()


## Submit a return order for a supported player field army during commands.
func order_army_return(army_id: int) -> Error:
	if not is_node_ready() or _command_action_busy():
		return ERR_BUSY
	var army: GameState.Army = state.armies.get(army_id)
	if army == null or army.owner != state.player_force:
		return ERR_INVALID_PARAMETER
	if army.military_status == 0 or (army.military_flags & 3) != 0 or army.order_type not in [38, 52]:
		return ERR_UNAVAILABLE
	var destination := state.building(army.source_city)
	if destination == null or destination.owner != army.owner or destination.military_status == 0:
		return ERR_UNAVAILABLE
	return ArmyOrder.assign_return(state, army_id, map_view._terrain)


func _notification(what: int) -> void:
	# WebKit may suspend the page without a mouse exit or window blur.
	if what == NOTIFICATION_PAUSED and is_node_ready():
		_cancel_map_presses()
	if what == NOTIFICATION_WM_WINDOW_FOCUS_OUT or what == NOTIFICATION_WM_MOUSE_EXIT:
		_map_tooltip.dismiss()
	if what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		_clear_pending_releases()
	elif what == NOTIFICATION_WM_MOUSE_EXIT:
		_right_press_pending = false


func _input(event: InputEvent) -> void:
	# Letterboxing is inside the OS window. Dragging there sends no window exit.
	if event is InputEventMouseMotion and (event.button_mask & (MOUSE_BUTTON_MASK_LEFT | MOUSE_BUTTON_MASK_RIGHT)) \
			and not get_viewport().get_visible_rect().has_point(event.position):
		_cancel_map_pointer_presses()
	if event is InputEventKey and event.is_pressed() and not event.echo:
		# A focused control may consume this press before unhandled input.
		_shortcut_presses.erase(event.keycode)
	# Keep releases flowing to clear captures, but don't start a dialogue click
	# or skip a transition while another window has focus.
	if event.is_pressed() and ((event is InputEventMouseButton and not map_view.pointer_active) \
			or (event is InputEventKey and not map_view.window_focused)):
		get_viewport().set_input_as_handled()
		return
	# A menu or report may have closed since the last frame. Recheck before
	# GUI dispatch so the first tap can press Proceed, never on release.
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT and force_panel._root.visible:
		var proceed: TextureButton = force_panel._buttons[1007]
		if proceed.get_global_rect().has_point(event.position):
			_refresh_hud_controls()
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT:
		# A press in the letterbox can end over the map or a newly opened menu.
		if event.pressed:
			_right_press_pending = get_viewport().get_visible_rect().has_point(event.position)
			# Some dialogs close on press. Their release must not open a map menu.
			_right_press_in_dialog = _campaign_io_busy()
		else:
			var pending := _right_press_pending
			_right_press_pending = false
			if not pending or (_right_press_in_dialog and not _campaign_io_busy()):
				get_viewport().set_input_as_handled()
				return
			if _command_menu.active or city_menu._root.visible:
				get_viewport().set_input_as_handled()
				if not event.is_canceled() and get_viewport().get_visible_rect().has_point(event.position):
					if _command_menu.active:
						_command_menu.dismiss()
					else:
						city_menu.hide_menu()
				return
	# Godot sends the emulated mouse press first. It can finish the banner
	# before the original touch reaches the newly exposed HUD.
	if event is InputEventScreenTouch and event.pressed and _transition_skip_press is InputEventMouseButton:
		get_viewport().set_input_as_handled()
		return
	if _transition_skip_press != null and event.is_match(_transition_skip_press, false):
		if not event.is_pressed() or event.is_echo():
			if not event.is_pressed():
				_transition_skip_press = null
			get_viewport().set_input_as_handled()
			return
		_transition_skip_press = null
	var transition_visible := _phase_transition.active or _season_transition.active
	if not transition_visible and not _entering_execution and not news_panel.is_sliding():
		return
	get_viewport().set_input_as_handled()
	if not transition_visible:
		return
	if event is InputEventKey and event.pressed or event is InputEventMouseButton \
			and not event.is_canceled() and get_viewport().get_visible_rect().has_point(event.position) and (
			(event.button_index == MOUSE_BUTTON_LEFT and event.pressed)
			or (event.button_index == MOUSE_BUTTON_RIGHT and not event.pressed)):
		if event.is_pressed():
			_transition_skip_press = event
			# A key held across the scene change belongs to the previous screen.
			# Consume its release too, so it cannot advance the next briefing.
			if event.is_echo():
				return
		if _season_transition.active:
			_season_transition.finish()
		else:
			_phase_transition.finish()


func _unhandled_input(event: InputEvent) -> void:
	if not event is InputEventMouseButton or event.button_index != MOUSE_BUTTON_RIGHT or event.pressed \
			or event.is_canceled() or not get_viewport().get_visible_rect().has_point(event.position):
		return
	if _cancel_map_picker():
		get_viewport().set_input_as_handled()
	elif (event.button_mask & MOUSE_BUTTON_MASK_LEFT) == 0 and event.position.y < 736 and not _campaign_io_busy():
		_open_map_context(event.position, event.alt_pressed)
		get_viewport().set_input_as_handled()


func _cancel_map_picker() -> bool:
	for dialog in [field_advance_flow, transfer_dialog, exploration_dialog, transport_dialog, support_dialog,
			_garrison_mission_dialog, diplomatic_relief_dialog]:
		if dialog.is_active() and dialog.cancel_map_picker():
			return true
	if construction_dialog.cancel_map_picker():
		return true
	if _sortie_active and sortie_flow._target._root.visible and not sortie_flow._target._list._root.visible:
		sortie_flow._target.cancel()
		return true
	return false


func _open_map_context(point: Vector2, compact := false, button := MOUSE_BUTTON_RIGHT) -> void:
	_clear_pending_releases()
	city_menu.hide_menu()
	var fog := Vision.active(state)
	var hits := map_view.context_release_candidates(point, button).filter(func(site: int) -> bool:
		if fog and not Vision.player_owned(state, Vision.military_at(state, site).owner):
			return false
		return site >= 250 or state.building(site).building_type not in range(14, 17))
	if hits.size() > 1:
		var campaign := state
		var choose := func(site: int) -> void:
			if campaign == state:
				_open_object_context(point, site)
		var error := _map_object_picker.open(state, hits, point, choose, _compact_object_rows(compact))
		if error != OK:
			push_error("Cannot open the map information list: %s" % error_string(error))
		return
	_open_object_context(point, hits[0] if not hits.is_empty() else -1)


func _compact_object_rows(alt_pressed: bool) -> int:
	if not GamePreferences.companion_full_map_picker_enabled():
		return _map_object_picker.ORIGINAL_ROWS
	return _map_object_picker.COMPANION_SHORT_ROWS if alt_pressed else 0


func _open_object_context(point: Vector2, site: int) -> void:
	var rows: Array[Dictionary] = []
	_map_context = {}
	if site >= 0:
		var kind := &"army" if site >= 250 else &"area" if site >= 50 else &"city"
		_map_context = {"site": site, "kind": kind}
		var object: RefCounted = state.armies[site] if kind == &"army" else state.building(site)
		var first: int = {&"city": 11040, &"area": 11042, &"army": 11044}[kind]
		rows.append(_map_context_row(first))
		if kind != &"area" or object.building_type not in range(10, 14):
			rows.append(_map_context_row(first + 1, not _map_context_people(first + 1, site).is_empty()))
			var corps: GameState.Force = state.forces.get(object.owner)
			if corps != null:
				var realm := corps.parent_force
				var siblings := state.forces.values().filter(func(force: GameState.Force) -> bool: return force.parent_force == realm)
				if siblings.size() > 1:
					rows.append(_map_context_row(11048))
					rows.append(_map_context_row(11049, not _map_context_people(11049, corps.id).is_empty()))
				rows.append(_map_context_row(11046))
				var people := _map_context_people(11047, realm)
				rows.append(_map_context_row(11047, not people.is_empty()))
				if (state.forces[realm].relation_flags & 4) == 0:
					rows.append(_map_context_row(11050))
				for command in range(11051, 11054):
					rows.append(_map_context_row(command, command != 11051 or not people.is_empty()))
	var error := _command_menu.open_context(point, rows, state.head_mode == 9)
	if error != OK:
		push_error("Cannot open map context menu: %s" % error_string(error))


func _map_context_row(command: int, enabled := true) -> Dictionary:
	var index := command - 11040
	return {"command": command, "caption": MAP_CONTEXT_CAPTIONS[index], "help": MAP_CONTEXT_HELP[index], "enabled": enabled}


func _map_context_people(command: int, id: int) -> Array[int]:
	var ids: Array[int] = []
	if command in [11041, 11043]:
		ids = ContextTerritory.new(state).people(id)
	elif command == 11045:
		ids.assign(state.armies[id].officers)
	else:
		for person: GameState.Person in state.persons.values():
			if person.status not in [0, 1, 2, 3]:
				continue
			var owner: GameState.Force = state.forces.get(state.person_force(person.id))
			if owner != null and (owner.parent_force if command == 11047 else owner.id) == id:
				ids.append(person.id)
	ids.sort_custom(func(a: int, b: int) -> bool: return state.persons[a].name_sort_key < state.persons[b].name_sort_key)
	return ids


func _show_map_context_information(command: int) -> void:
	var site: int = _map_context["site"]
	var kind: StringName = _map_context["kind"]
	var object: RefCounted = state.armies[site] if kind == &"army" else state.building(site)
	var error := OK
	match command:
		11040, 11042, 11046, 11048:
			var card_kind: StringName = {11040: &"city", 11042: &"area", 11046: &"realm", 11048: &"corps"}[command]
			var id := site
			var ordered: Array[int] = []
			if command >= 11046:
				id = state.forces[object.owner].parent_force if command == 11046 else object.owner
				ordered = ContextCorps.ids(state, card_kind)
			else:
				ordered = ContextTerritory.new(state).ids(card_kind)
				if not ordered.has(id):
					ordered.append(id)
			error = _domain_cards[card_kind].open(state, card_kind, id, ordered, map_view)
		11044:
			_show_army_information(site, [site])
		11041, 11043, 11045, 11047, 11049:
			var id := site
			if command == 11047:
				id = state.forces[object.owner].parent_force
			elif command == 11049:
				id = object.owner
			error = _information_catalog.open_officers(state, _map_context_people(command, id))
		11050, 11051, 11052, 11053:
			_open_map_reference_catalog(command, state.forces[object.owner].parent_force)
	if error != OK:
		push_error("Cannot present map object information: %s" % error_string(error))


func _open_map_reference_catalog(command: int, realm: int) -> void:
	if command == 11050:
		var available := Ranks.available(state, realm, [])
		var picker := ContextRanks.new()
		_context_catalog = picker
		add_child(picker)
		picker.setup(map_view.font)
		picker.open(state, available, {}, true)
		picker.closed.connect(func(_accepted: bool, _id: int) -> void:
			_context_catalog = null
			picker.queue_free())
		return
	var definitions := TacticDefinitions.new(state.scenario_id)
	var picker := ContextFormations.new()
	var available: Array[int] = []
	var opened: bool
	_context_catalog = picker
	add_child(picker)
	picker.setup(map_view.font)
	if command == 11051:
		for id: int in _map_context_people(11047, realm):
			var skills := ContextTactics.levels(state, state.persons[id])
			for tactic in mini(31, skills.size()):
				if skills[tactic] > 0 and not available.has(tactic):
					available.append(tactic)
		available.sort()
		opened = picker.open_tactic(definitions, available, true, state)
	else:
		var ship := command == 11053
		available.assign(range(20, 24) if ship else range(12))
		opened = picker.open(definitions, available, -1, ship, true)
	if opened:
		picker.closed.connect(func(_accepted: bool, _id: int) -> void:
			_context_catalog = null
			picker.queue_free())
	else:
		_context_catalog = null
		picker.queue_free()


func _unhandled_key_input(event: InputEvent) -> void:
	if event.echo:
		return
	# Shortcuts still fire on release, but only when the press reached the same screen.
	if not event.is_pressed() and not _shortcut_presses.erase(event.keycode):
		return
	if event.is_canceled() or event.ctrl_pressed or event.meta_pressed or event.alt_pressed or event.shift_pressed:
		return
	if not GamePreferences.companion_shortcuts_enabled():
		return
	if event.keycode == KEY_1:
		if not _strategic_overview.active:
			return
	elif _campaign_io_busy() or _player_orders_locked():
		return
	if event.is_pressed():
		_shortcut_presses[event.keycode] = true
		return
	var command: int
	match event.keycode:
		KEY_1:
			_close_strategic_overview()
			get_viewport().set_input_as_handled()
			return
		KEY_2: command = 11028
		KEY_F1: command = 11023
		KEY_F2: command = 11022
		KEY_F3: command = 11027
		KEY_F4: command = 11021
		KEY_QUOTELEFT:
			_open_strategic_overview()
			get_viewport().set_input_as_handled()
			return
		KEY_Q:
			_cancel_map_presses()
			city_menu.hide_menu()
			reward_dialog.open_direct_picker(state)
			get_viewport().set_input_as_handled()
			return
		KEY_T:
			var error := GamePreferences.toggle_companion_multi_exploration()
			if error != OK:
				push_error("Cannot save companion exploration preference: %s" % error_string(error))
			get_viewport().set_input_as_handled()
			return
		KEY_SPACE:
			if not force_panel._root.visible:
				return
			_cancel_map_presses()
			city_menu.hide_menu()
			_finish_player_force_turn()
			get_viewport().set_input_as_handled()
			return
		_: return
	_cancel_map_presses()
	city_menu.hide_menu()
	_on_hud_command_selected(command)
	get_viewport().set_input_as_handled()


func _on_city_command(city_id: int, command_id: int) -> void:
	if _player_orders_locked():
		return
	if command_id == 10000:
		if not patrol_dialog.open(state, state.player_force, city_id):
			push_error("Patrol is unavailable for city %d" % city_id)
		return
	if command_id in [10001, 10002]:
		var kind := DevelopmentRulesClass.COMMERCE if command_id == 10001 else DevelopmentRulesClass.AGRICULTURE
		if not patrol_dialog.open_development(state, state.player_force, city_id, kind):
			push_error("Development is unavailable for city %d" % city_id)
		return
	if command_id == 10003:
		if not patrol_dialog.open_repair(state, state.player_force, city_id):
			push_error("Repair is unavailable for city %d" % city_id)
		return
	if command_id == 10005:
		if not patrol_dialog.open_training(state, state.player_force, city_id):
			push_error("Training is unavailable for city %d" % city_id)
		return
	if command_id == 10004:
		if not patrol_dialog.open_recruitment(state, state.player_force, city_id):
			push_error("Recruitment is unavailable for city %d" % city_id)
		return
	if command_id in [10006, 10007]:
		if not patrol_dialog.open_grain_trade(state, state.player_force, city_id, command_id == 10006):
			push_error("Grain trade is unavailable for city %d" % city_id)
		return
	if command_id == 10008:
		_remove_facility(city_id)
		return
	if command_id == 10009:
		var force: GameState.Force = state.forces[state.player_force]
		_sortie_active = sortie_flow.open(state, force.id, city_id, force.ruler)
		if not _sortie_active:
			push_error("Sortie is unavailable for city %d" % city_id)
		return
	if command_id == 10010:
		_sortie_active = construction_dialog.open(state, city_id)
		return
	if command_id == 10011:
		if not transport_dialog.open(state, state.player_force, city_id):
			push_error("Troop transport is unavailable for city %d" % city_id)
		return
	if command_id == 10012:
		corps_dialog.open(state, state.building(city_id))
		return
	if command_id == 10021:
		summon_dialog.open(state, city_id)
		return
	if command_id == 10022:
		if not transfer_dialog.open(state, state.player_force, city_id):
			push_error("Officer transfer is unavailable for city %d" % city_id)
		return
	if command_id == 10023:
		if not exploration_dialog.open(state, state.player_force, city_id, GamePreferences.companion_multi_exploration_enabled()):
			push_error("Exploration is unavailable for city %d" % city_id)
		return
	if command_id == 10024:
		enlistment_dialog.open(state, city_id, GamePreferences.companion_batch_enlistment_enabled())
		return
	if command_id == 10013:
		advisor_dialog.open(state)
		return
	if command_id == 10014:
		rank_dialog.open(state)
		return
	if command_id == 10016:
		treasure_award_dialog.open(state)
		return
	if command_id == 10017:
		treasure_confiscation_dialog.open(state)
		return
	if command_id == 10018:
		prisoner_execution_dialog.open(state)
		return
	if command_id == 10019:
		officer_dismissal_dialog.open(state)
		return
	if command_id in [10025, 10026, 10027, 10028]:
		support_dialog.open(state, state.building(city_id), command_id - 10000, GamePreferences.companion_batch_tactics_enabled())
		return
	if command_id == 10029:
		discord_dialog.open(state, city_id, GamePreferences.companion_batch_tactics_enabled())
		return
	if command_id in [10030, 10031]:
		_garrison_mission_dialog = sabotage_dialog if command_id == 10030 else raid_dialog
		_garrison_mission_dialog.open(state, city_id, GamePreferences.companion_batch_tactics_enabled())
		return
	if command_id == 10032:
		instigation_dialog.open(state, state.building(city_id))
		return
	if command_id == 10033:
		diplomatic_gift_dialog.open(state, state.building(city_id))
		return
	if command_id == 10034:
		diplomatic_relief_dialog.open(state, state.building(city_id))
		return
	if command_id == 10035:
		prisoner_request.open(state, state.building(city_id))
		return
	if command_id == 10036:
		surrender_dialog.open(state, state.building(city_id))
		return
	if command_id == 10015:
		if not reward_dialog.open(state, city_id):
			push_error("Officer rewards are unavailable for this force")
		return
	print("City command not yet implemented: city=%d command=%d" % [city_id, command_id])


func _remove_facility(location: int) -> void:
	var terrain := map_view._terrain
	if FacilityRemoval.qualification(state, terrain, location)["message"] != FacilityRemoval.AVAILABLE:
		return
	var body := FacilityRemoval.confirmation(state, state.building(location))
	if not turn_confirmation.open_question(body):
		push_error("Cannot display the facility removal confirmation")
		return
	_audience_active = true
	if not await turn_confirmation.answered:
		_audience_active = false
		return
	var result := FacilityRemoval.prepare(state, terrain, location)
	if result["error"] != OK:
		_audience_active = false
		push_error("Cannot remove facility %d: %s" % [location, error_string(result["error"])])
		return
	if not await _play_negotiation_speech(state.persons[result["speaker"]], state.player_force, result["speech"]):
		_audience_active = false
		push_error("Cannot display the facility removal order")
		return
	state = result["state"]
	map_view.state = state
	hud.state = state
	city_menu.state = state
	map_view.refresh_building(location)
	map_view.refresh_building_labels()
	map_view.refresh_armies()
	hud.refresh_cities()
	force_panel.refresh(state)
	for text: PackedByteArray in result["notices"]:
		if ordinary_message.open(text, GamePreferences.message_seconds()):
			await ordinary_message.closed
	_audience_active = false


func _show_mission_advice(advisor_id: int, message: PackedByteArray) -> void:
	var advisor: GameState.Person = state.persons[advisor_id]
	busho_message.open_speech(message, advisor.portrait, advisor.surname_code + advisor.given_name_code,
		state.force_name_bytes(state.player_force), 170, GamePreferences.message_seconds())


func _apply_corps_assignment(plan: Dictionary) -> void:
	if state.to_snapshot() != plan["before"]:
		return
	var next := GameState.from_snapshot(plan["after"])
	if next == null:
		push_error("The corps assignment could not be restored")
		return
	if plan["operation"] < 2:
		var notice := AudienceFeedback.corps_assignment_notice(next, plan["corps"], plan["operation"] == 0)
		_audience_active = true
		if not ordinary_message.open(notice, GamePreferences.message_seconds()):
			_audience_active = false
			push_error("The corps assignment notice could not be displayed")
			return
		await ordinary_message.closed
		_audience_active = false
	state = next
	map_view.state = state
	map_view.speech.state = state
	hud.state = state
	city_menu.state = state
	for id: int in plan["buildings"]:
		map_view.refresh_building(id)
	map_view.refresh_building_labels()
	map_view.refresh_armies()
	hud.refresh_cities()
	force_panel.refresh(state)


func _on_personnel_disposition(plan: Dictionary) -> void:
	_audience_active = true
	var error := await _perform_personnel_disposition(plan)
	_audience_active = false
	if error != OK:
		push_error("Personnel disposition failed: %s" % error_string(error))


func _perform_personnel_disposition(plan: Dictionary) -> Error:
	if plan["error"] != OK:
		return plan["error"]
	for message: Dictionary in plan["messages"]:
		if message.has("speaker"):
			if not await _play_negotiation_speech(state.persons[message["speaker"]], message["force"], message["text"]):
				return ERR_UNAVAILABLE
		else:
			if not ordinary_message.open(message["text"], GamePreferences.message_seconds(), message["sound_path"]):
				return ERR_UNAVAILABLE
			await ordinary_message.closed
	state = plan["campaign"]
	map_view.state = state
	map_view.speech.state = state
	hud.state = state
	city_menu.state = state
	force_panel.refresh(state)
	map_view.refresh_armies()
	for event: Dictionary in plan["events"]:
		for site: int in event.get("dependent_buildings", []):
			map_view.refresh_building(site)
	map_view.refresh_building_labels()
	return await _play_period_opening_events(plan["events"])


func _on_patrol_prepared(plan: Dictionary) -> void:
	var feedback: Dictionary
	match plan.get("kind", "patrol"):
		"training":
			feedback = TrainingFeedback.prepare(state, plan)
		"recruitment":
			feedback = RecruitmentFeedback.prepare(state, plan)
		"reward":
			feedback = AudienceFeedback.officer_reward(state, plan)
		"advisor":
			feedback = AudienceFeedback.advisor_appointment(state, plan)
		"ranks":
			feedback = AudienceFeedback.rank_appointments(state, plan)
		"treasure_assignment":
			feedback = AudienceFeedback.treasure_assignment(state, plan)
		"patrol":
			feedback = PatrolFeedbackClass.prepare(state, plan)
		_:
			feedback = DevelopmentFeedbackClass.prepare(state, plan)
	if feedback["error"] != OK:
		push_error("Patrol feedback could not be prepared: %s" % error_string(feedback["error"]))
		return
	_patrol_plan = plan
	_patrol_feedback = feedback
	_feedback_index = 0
	_next_patrol_feedback()


func _next_patrol_feedback() -> void:
	if _patrol_plan.is_empty():
		return
	var messages: Array = _patrol_feedback["messages"]
	if _feedback_index < messages.size():
		var message: Dictionary = messages[_feedback_index]
		_feedback_index += 1
		var opened := false
		if message["type"] == "report":
			var sound_id := int(message["sound_id"])
			var sound := "res://imported/messages/report.wav" if sound_id == 18 else "res://imported/development/sound_%d.wav" % sound_id
			if sound_id == 27:
				sound = "res://imported/messages/sound_27.wav"
			elif sound_id == 170:
				sound = ""
			opened = ordinary_message.open(message["text"], GamePreferences.message_seconds(), sound)
		else:
			var speaker: GameState.Person = state.persons[message["speaker"]]
			var name: PackedByteArray = speaker.surname_code + speaker.given_name_code
			var force_name := state.force_name_bytes(int(message["force"]))
			opened = busho_message.open_speech(message["text"], speaker.portrait, name, force_name, int(message["sound_id"]), GamePreferences.message_seconds())
		if not opened:
			push_error("Patrol feedback could not be displayed")
			_patrol_plan.clear()
			_patrol_feedback.clear()
		return
	var error: Error
	match _patrol_plan.get("kind", "patrol"):
		"buy_grain", "sell_grain":
			error = Market.commit_trade(state, _patrol_plan)
		"repair":
			error = RepairRules.commit(state, _patrol_plan)
		"training":
			error = TrainingRules.commit(state, _patrol_plan)
		"recruitment":
			error = RecruitmentRules.commit_player(state, _patrol_plan)
		"reward":
			error = Reward.commit(state, _patrol_plan)
		"advisor":
			error = Advisor.commit(state, _patrol_plan, _patrol_feedback["penalty"])
		"ranks":
			error = Ranks.commit(state, _patrol_plan)
		"treasure_assignment":
			error = TreasureAssignment.apply(state, _patrol_plan)["error"]
		"patrol":
			error = PatrolRulesClass.commit(state, _patrol_plan)
		_:
			error = DevelopmentRulesClass.commit(state, _patrol_plan)
	if error != OK:
		push_error("Patrol could not be committed: %s" % error_string(error))
	else:
		state.rng.state = int(_patrol_feedback["rng_after"])
		if _patrol_plan.get("kind") in ["recruitment", "training", "repair"]:
			map_view.refresh_building_labels()
		force_panel.refresh(state)
	_patrol_plan.clear()
	_patrol_feedback.clear()


func _open_sortie_help(topic: int) -> void:
	var error := _sortie_help.open(topic)
	if error != OK:
		push_error("Cannot open sortie help: %s" % error_string(error))


func _on_sortie_prepared(plan: Dictionary) -> void:
	if state.to_snapshot() != plan["before"]:
		push_error("Campaign changed before the order could be applied")
		_sortie_active = false
		return
	_sortie_plan = plan
	for event: Dictionary in plan["events"]:
		if event["type"] == "commander_notice":
			if not ordinary_message.open(event["dialog"], GamePreferences.message_seconds()):
				push_error("Sortie commander notification could not be displayed")
				_sortie_plan.clear()
				sortie_flow.reopen_map()
			return
	_start_sortie_speech()


func _on_ordinary_closed() -> void:
	soundtrack.restore_after_interlude()
	if show_opening_advice or (_audience_active and not _execution_feedback_active):
		return
	if not _sortie_plan.is_empty():
		_start_sortie_speech()
	elif _execution_feedback_active:
		_continue_execution_feedback()
	else:
		_next_patrol_feedback()


func _start_sortie_speech() -> void:
	var next_state := GameState.from_snapshot(_sortie_plan["after"])
	if next_state == null:
		push_error("Invalid departure plan, keeping the current campaign")
		_sortie_plan.clear()
		_sortie_active = false
		return
	var speech: Dictionary = _sortie_plan["events"][-1]
	var speaker: GameState.Person = state.persons[int(speech["speaker"])]
	var name: PackedByteArray = speaker.surname_code + speaker.given_name_code
	if not busho_message.open_speech(speech["text"], speaker.portrait, name, state.force_name_bytes(int(speech["force"])), int(speech["sound_id"]), GamePreferences.message_seconds()):
		push_error("Departure speech could not be displayed")
		var city_sortie := _sortie_plan.has("army")
		_sortie_plan.clear()
		if city_sortie:
			sortie_flow.reopen_map()
		else:
			_sortie_active = false
		return
	state = next_state
	var changed: Array = _sortie_plan.get("buildings", [])
	_sortie_plan.clear()
	map_view.state = state
	map_view.speech.state = state
	for site: int in changed:
		map_view.refresh_building(site)
	map_view.refresh_armies()
	map_view.refresh_building_labels()
	force_panel.refresh(state)
	hud.state = state
	hud.refresh_cities()
	city_menu.state = state
	_sortie_speech_active = true


func _on_busho_closed() -> void:
	if show_opening_advice or (_audience_active and not _execution_feedback_active):
		return
	if _sortie_speech_active:
		_sortie_speech_active = false
		_sortie_active = false
	elif _execution_feedback_active:
		_continue_execution_feedback()
	else:
		_next_patrol_feedback()


## Presents a frozen execution report or map speech. The execution host owns
## event ordering and the original message-style threshold.
func present_execution_event(event: Dictionary, message_style_limit: int) -> Error:
	var kind: String = event.get("type", "")
	if not _execution_actors_visible(event):
		return OK
	if kind in ["report", "arrival_notice", "commander_notice"]:
		var detail := int(event.get("style", 1))
		if detail > message_style_limit:
			return OK
		var force: GameState.Force = state.forces.get(int(event["force"]))
		var color := -1
		if force != null and state.forces.has(force.parent_force):
			var parent: GameState.Force = state.forces[force.parent_force]
			if (parent.relation_flags & 1) != 0:
				color = parent.color
		var text: PackedByteArray = event["text"] if kind == "report" else event["report"]
		return OK if news_panel.present(text, color, event["square"]) else ERR_UNAVAILABLE
	if kind == "speech":
		if not map_view.intelligence_visible(int(event.get("military", event.get("army", -1)))):
			return OK
		var prepared := _prepare_speech_event(event)
		if prepared.is_empty():
			return ERR_UNAVAILABLE
		return OK if map_view.speech.present(prepared) else ERR_UNAVAILABLE
	return ERR_UNAVAILABLE


func _execution_actors_visible(event: Dictionary) -> bool:
	return Vision.report_visible(event, map_view.intelligence_visible)


func _prepare_speech_event(event: Dictionary) -> Dictionary:
	var military_id := int(event.get("military", event.get("army", -1)))
	var prepared := event.duplicate()
	prepared["military"] = military_id
	if not prepared.has("color"):
		var army: GameState.Army = map_view.state.armies.get(military_id)
		if army == null or not state.forces.has(army.owner):
			return {}
		var owner: GameState.Force = state.forces[army.owner]
		if not state.forces.has(owner.parent_force):
			return {}
		prepared["color"] = state.forces[owner.parent_force].color
	return prepared


## Hold execution until the original feedback messages have closed.
func begin_execution_feedback(event: Dictionary, message_style_limit: int) -> Error:
	if _execution_feedback_active or _execution_motion_running or _sortie_active or not _patrol_plan.is_empty():
		return ERR_BUSY
	var validation := ExecutionMessages.validate(event, state.player_force)
	if validation != OK:
		return validation
	_execution_feedback.clear()
	for source: Dictionary in event["messages"]:
		var message := source.duplicate()
		if message["type"] == "report":
			message["force"] = event["force"]
			message["square"] = event["square"]
		_execution_feedback.append(message)
	_execution_message_limit = message_style_limit
	_execution_feedback_active = true
	return _continue_execution_feedback()


func _continue_execution_feedback() -> Error:
	while not _execution_feedback.is_empty():
		var message: Dictionary = _execution_feedback.pop_front()
		if message.get("restore_music", false):
			soundtrack.restore_after_interlude()
		if message.has("music_id"):
			soundtrack.play_interlude(message["music_id"], message.get("music_loop", false))
		if message["type"] == "dialog":
			_cancel_map_presses()
			var wait := GamePreferences.message_seconds()
			var opened := ordinary_message.open_illustrated(message["text"], wait, message["still_id"], message.get("sound_id", -1)) if message.has("still_id") \
				else ordinary_message.open(message["text"], wait, message.get("sound_path", "res://imported/messages/report.wav"), message.get("sound_id", -1))
			if opened:
				return OK
			_finish_execution_feedback(ERR_UNAVAILABLE)
			return ERR_UNAVAILABLE
		if message["type"] == "officer_dialogue":
			_cancel_map_presses()
			var person: GameState.Person = state.persons[message["speaker"]]
			var name: PackedByteArray = person.surname_code + person.given_name_code
			if busho_message.open_speech(message["text"], person.portrait, name, state.force_name_bytes(int(message["force"])), int(message.get("sound_id", 170)), GamePreferences.message_seconds()):
				return OK
			_finish_execution_feedback(ERR_UNAVAILABLE)
			return ERR_UNAVAILABLE
		if message["type"] == "movie":
			if not GamePreferences.movies_enabled() or DisplayServer.get_name() == "headless":
				continue
			_cancel_map_presses()
			var error := _open_execution_movie(int(message["id"]))
			if error != OK:
				_finish_execution_movie(error)
			return error
		var result := present_execution_event(message, _execution_message_limit)
		if result != OK:
			_finish_execution_feedback(result)
			return result
	_finish_execution_feedback(OK)
	return OK


func _has_execution_movie(id: int) -> bool:
	if not GamePreferences.movies_enabled() or DisplayServer.get_name() == "headless":
		return true
	var movies := San9MovieData.new()
	if movies.load_original() != OK or id < 0 or id >= movies.metadata["entries"].size():
		return false
	var entry: Dictionary = movies.metadata["entries"][id]
	# The Web player reads movie/<id>.mp4 outside the Godot pack, including on mobile.
	# movies_enabled() already checks that the playback bridge is available.
	return entry["payload"] != null and (OS.has_feature("web") or FileAccess.file_exists(San9MovieData.ROOT + entry["payload"]))


func _open_execution_movie(id: int) -> Error:
	var movie_layer := CanvasLayer.new()
	movie_layer.layer = 52
	add_child(movie_layer)
	_execution_movie = CampaignMovie.new()
	_execution_movie.background_music = soundtrack
	movie_layer.add_child(_execution_movie)
	soundtrack.stream_paused = true
	_execution_movie.finished.connect(func(_skipped: bool) -> void: _finish_execution_movie(OK))
	_execution_movie.failed.connect(_finish_execution_movie)
	return _execution_movie.open(id, GamePreferences.value(GamePreferences.Setting.MUSIC) != 0)


func _finish_execution_movie(error: Error) -> void:
	var movie_layer := _execution_movie.get_parent() as CanvasLayer
	movie_layer.hide()
	movie_layer.queue_free()
	var id := _execution_movie.movie_id
	_execution_movie = null
	soundtrack.stream_paused = false
	if error != OK:
		_finish_execution_feedback(error)
		return
	GamePreferences.mark_movie_seen(id)
	var stored := GamePreferences.save_profile()
	if stored != OK:
		push_warning("Cannot save the viewed execution movie: %s" % error_string(stored))
	_continue_execution_feedback()


func _finish_execution_feedback(error: Error) -> void:
	_execution_feedback.clear()
	_execution_feedback_active = false
	execution_event_finished.emit(error)


## Movement records in one source playback interval advance together. The
## caller supplies the period's already established progress base.
func begin_execution_motions(events: Array, progress_base: int) -> Error:
	if _execution_motions_pending or not map_view._army_motion.is_empty() or _execution_feedback_active or _sortie_active or not _patrol_plan.is_empty():
		return ERR_BUSY
	var ids: Array[int] = []
	for event: Dictionary in events:
		if event.get("type", "") != "army_moved" or ids.has(int(event.get("army", -1))):
			map_view.refresh_armies()
			return ERR_INVALID_PARAMETER
		var id: int = event["army"]
		var error := map_view.begin_army_motion(id, event["from"], event["to"], ids.size() + 1 < events.size())
		if error != OK:
			map_view.refresh_armies()
			return error
		ids.append(id)
	_execution_motion_ids = ids
	_execution_motions_pending = true
	_execution_motion_running = true
	_execution_motion_step = 0
	_execution_motion_elapsed = 0.0
	_execution_progress_base = progress_base
	map_view.refresh_vision()
	return OK


func _advance_execution_motion() -> void:
	if _execution_motion_step < 10:
		_execution_motion_step += 1
		map_view.siege_effects.march_step = _execution_motion_step
		var result := map_view.set_army_motion_step(_execution_motion_ids, _execution_motion_step)
		if result != OK:
			_end_execution_motion(result)
			return
		news_panel.set_progress(_execution_progress_base + _execution_motion_step, 100)
		return
	for id: int in _execution_motion_ids:
		var error := map_view.finish_army_motion(id)
		if error != OK:
			_end_execution_motion(error)
			return
	map_view.refresh_vision()
	_end_execution_motion(OK)


func _end_execution_motion(error: Error) -> void:
	_execution_motion_ids.clear()
	_execution_motion_running = false
	if error != OK:
		map_view.army_march_effects.clear()
		map_view.refresh_armies()
		_execution_motions_pending = false
	execution_motion_finished.emit(error)


## Discard a presentation candidate without changing the gameplay state.
func discard_execution_motions() -> void:
	_execution_motion_ids.clear()
	_execution_motion_running = false
	_execution_motions_pending = false
	map_view.army_march_effects.clear()
	map_view.refresh_armies()


## Play only the current day. The period controller owns subsequent days.
func begin_execution_day(message_style_limit: int) -> Dictionary:
	if _execution_period_active:
		return {"error": ERR_BUSY}
	return _begin_execution_day(message_style_limit)


## Play a period, optionally running the remaining AI turns after the player.
func begin_execution_period(message_style_limit: int, finished_player: int = -1) -> Dictionary:
	if not is_node_ready() or _execution_active() or _editor_active() or _turn_picker_active():
		return {"error": ERR_BUSY}
	if state.campaign_outcome() != GameState.Outcome.IN_PROGRESS:
		return {"error": ERR_UNAVAILABLE, "reason": "The campaign has ended"}
	_execution_period_active = true
	_execution_period_limit = message_style_limit
	_show_execution_paused(false)
	return _start_execution_period_day(finished_player)


func _start_execution_period_day(finished_player: int = -1, successors: Dictionary = {}) -> Dictionary:
	var result := _begin_execution_day(_execution_period_limit, finished_player, successors)
	if result.get("choice", "") == "ruler_successor":
		_audience_active = true
		_choose_ai_execution_successor.call_deferred(finished_player, successors, result)
		return {"error": OK}
	if result["error"] != OK and _execution_period_active:
		_finish_execution_period(result)
	return result


func _choose_ai_execution_successor(finished_player: int, successors: Dictionary, plan: Dictionary) -> void:
	var selected := await _choose_successor(plan)
	_audience_active = false
	if selected["error"] != OK:
		_finish_execution_period(selected)
		return
	successors[plan["person"]] = selected["successor"]
	_start_execution_period_day(finished_player, successors)


func _on_execution_period_day_finished(error: Error) -> void:
	if not _execution_period_active:
		return
	if error != OK:
		_finish_execution_period({"error": error})
	elif state.campaign_outcome() != GameState.Outcome.IN_PROGRESS:
		_finish_execution_period({"error": OK, "outcome": state.campaign_outcome()})
	elif state.period_start_pending:
		var result := await _prepare_command_period()
		if result["error"] != OK and not news_panel._root.visible:
			news_panel.open_panel()
		_finish_execution_period(result, result["error"] == OK)
	elif _execution_pause_requested:
		_finish_execution_period({"error": OK, "paused": true})


func _prepare_command_period() -> Dictionary:
	_cancel_map_presses()
	var responses := {}
	var exploration_responses := {}
	var gift_responses := {}
	var relief_responses := {}
	var surrender_responses := {}
	var terrace_approved := false
	var visited_landmarks: Array[Vector2i] = []
	var visited_beasts := state.completed_beast_sites.duplicate()
	var prohibited_merchants: Array[Vector2i] = []
	for party: GameState.Army in Exploration.pending_decisions(state):
		if party.exploration_choice == GameState.ExplorationChoice.BRONZE_BIRD_TERRACE:
			if terrace_approved or not BronzeBirdTerrace.eligible(state, party):
				exploration_responses[party.id] = false
				continue
			_audience_active = true
			var proposal := await _offer_bronze_bird_terrace(party)
			_audience_active = false
			if proposal["error"] != OK:
				return proposal
			terrace_approved = proposal["accepted"]
			exploration_responses[party.id] = terrace_approved
			continue
		if party.exploration_choice == GameState.ExplorationChoice.SHANYANG_GONG:
			exploration_responses[party.id] = {}
			if Shanyang.eligible(state, party):
				_audience_active = true
				var response := await _offer_shanyang_gong(party)
				_audience_active = false
				if response["error"] != OK:
					return response
				exploration_responses[party.id] = response
			continue
		if party.exploration_choice == GameState.ExplorationChoice.VOLUNTEERS:
			_audience_active = true
			var response := await _offer_exploration_confirmation(Community.volunteer_proposal(state, party), Community.VOLUNTEER_CHOICES)
			_audience_active = false
			if response["error"] != OK:
				return response
			exploration_responses[party.id] = response["accepted"]
			continue
		if party.exploration_choice == GameState.ExplorationChoice.TRAINING_GROUND:
			_audience_active = true
			var response := await _offer_exploration_confirmation(Community.training_proposal(state, party), Community.TRAINING_CHOICES)
			_audience_active = false
			if response["error"] != OK:
				return response
			exploration_responses[party.id] = response["accepted"]
			continue
		if party.exploration_choice in [GameState.ExplorationChoice.TIGER, GameState.ExplorationChoice.SACRED_BEAST]:
			var beast := party.exploration_choice == GameState.ExplorationChoice.SACRED_BEAST
			if beast and party.exploration_site in visited_beasts:
				exploration_responses[party.id] = false
				continue
			_audience_active = true
			var captions := Wildlife.BEAST_CHOICES if beast else Wildlife.TIGER_CHOICES
			var response := await _offer_exploration_confirmation(Wildlife.proposal(state, party), captions)
			_audience_active = false
			if response["error"] != OK:
				return response
			exploration_responses[party.id] = response["accepted"]
			if beast:
				visited_beasts.append(party.exploration_site)
			continue
		if party.exploration_choice in [GameState.ExplorationChoice.MONUMENT, GameState.ExplorationChoice.TREASURE_RITE]:
			var landmark := Vector2i(party.exploration_choice, party.exploration_site)
			if landmark in visited_landmarks or Landmarks.was_completed(state, party):
				exploration_responses[party.id] = false
				continue
			_audience_active = true
			var response := await _offer_exploration_confirmation(Landmarks.proposal(state, party))
			_audience_active = false
			if response["error"] != OK:
				return response
			exploration_responses[party.id] = response["accepted"]
			if response["accepted"]:
				visited_landmarks.append(landmark)
			continue
		if party.exploration_choice in [GameState.ExplorationChoice.DISASTER_RELIEF, GameState.ExplorationChoice.BRIBE,
				GameState.ExplorationChoice.TRAVEL_PERMIT, GameState.ExplorationChoice.FESTIVAL,
				GameState.ExplorationChoice.THUGS, GameState.ExplorationChoice.IMPOSTORS,
				GameState.ExplorationChoice.SUPPRESS_BANDITS, GameState.ExplorationChoice.ARBITRATE_BANDITS]:
			_audience_active = true
			var proposal: Dictionary
			match party.exploration_choice:
				GameState.ExplorationChoice.DISASTER_RELIEF: proposal = Community.disaster_proposal(state, party)
				GameState.ExplorationChoice.THUGS, GameState.ExplorationChoice.IMPOSTORS: proposal = RuralConflict.proposal(state, party)
				GameState.ExplorationChoice.SUPPRESS_BANDITS, GameState.ExplorationChoice.ARBITRATE_BANDITS: proposal = Bandits.proposal(state, party)
				_: proposal = Community.visitor_proposal(state, party)
			var response := await _offer_exploration_options(proposal)
			_audience_active = false
			if response["error"] != OK:
				return response
			exploration_responses[party.id] = response["choice"]
			continue
		if party.exploration_choice == GameState.ExplorationChoice.RESCUE_TRAVELLER:
			_audience_active = true
			var response := await _offer_exploration_confirmation(Bandits.proposal(state, party), Bandits.RESCUE_CHOICES)
			_audience_active = false
			if response["error"] != OK:
				return response
			exploration_responses[party.id] = Bandits.Reply.FIGHT if response["accepted"] else Bandits.Reply.DECLINE
			continue
		if party.exploration_choice == GameState.ExplorationChoice.LONGEVITY:
			var proposal := SpecialistVisits.longevity_proposal(state, party)
			if proposal["error"] != OK:
				return proposal
			_audience_active = true
			var response := await _offer_exploration_confirmation(proposal)
			_audience_active = false
			if response["error"] != OK:
				return response
			exploration_responses[party.id] = response["accepted"]
			continue
		if party.exploration_choice == GameState.ExplorationChoice.CAI_YAN:
			var proposal := CaiYan.proposal(state, party)
			if proposal["error"] != OK:
				return proposal
			_audience_active = true
			var response := await _offer_exploration_confirmation(proposal)
			_audience_active = false
			if response["error"] != OK:
				return response
			exploration_responses[party.id] = response["accepted"]
			continue
		if party.exploration_choice in [GameState.ExplorationChoice.MYSTIC_BOOK_OFFER, GameState.ExplorationChoice.MYSTIC_BOOK_RETURN,
				GameState.ExplorationChoice.SCHOLAR_INSULT, GameState.ExplorationChoice.SCHOLAR_DEMAND, GameState.ExplorationChoice.SCHOLAR_AUDIENCE]:
			var proposal: Dictionary
			var captions: Array
			match party.exploration_choice:
				GameState.ExplorationChoice.SCHOLAR_INSULT:
					proposal = Scholars.proposal(state, party)
					captions = Scholars.INSULT_CHOICES
				GameState.ExplorationChoice.SCHOLAR_DEMAND:
					proposal = Scholars.proposal(state, party)
					captions = Scholars.DEMAND_CHOICES
				GameState.ExplorationChoice.SCHOLAR_AUDIENCE:
					proposal = Scholars.proposal(state, party)
					captions = Scholars.AUDIENCE_CHOICES
				_:
					proposal = MysticBook.proposal(state, party)
					captions = MysticBook.CHOICES
			if proposal["error"] != OK:
				return proposal
			_audience_active = true
			var response := await _offer_exploration_confirmation(proposal, captions)
			_audience_active = false
			if response["error"] != OK:
				return response
			exploration_responses[party.id] = response["accepted"]
			continue
		if party.exploration_choice == GameState.ExplorationChoice.MERCHANT_INVESTMENT:
			var category := Vector2i(state.forces[party.owner].parent_force, Merchant.sector(party.exploration_site))
			if category in prohibited_merchants or Merchant.banned(state, party):
				exploration_responses[party.id] = {"reply": Merchant.Reply.DECLINE}
				continue
			_audience_active = true
			var response := await _offer_merchant_investment(party)
			_audience_active = false
			if response["error"] != OK:
				return response
			exploration_responses[party.id] = response
			if response["reply"] == Merchant.Reply.PUNISH:
				prohibited_merchants.append(category)
			continue
		if party.exploration_discovery >= 0:
			_audience_active = true
			var discovery := await _offer_exploration_candidate(party)
			_audience_active = false
			if discovery["error"] != OK:
				return discovery
			exploration_responses[party.id] = discovery["accepted"]
			continue
		if DiplomaticGift.awaiting_player(state, party):
			_audience_active = true
			var reply := await _receive_diplomatic_gift(party)
			_audience_active = false
			if reply["error"] != OK:
				return reply
			gift_responses[party.id] = reply["accepted"]
			continue
		if DiplomaticRelief.awaiting_player(state, party):
			_audience_active = true
			var reply := await _receive_diplomatic_relief(party)
			_audience_active = false
			if reply.is_empty():
				return {"error": ERR_UNAVAILABLE, "reason": "The relief envoy's audience could not be displayed"}
			relief_responses[party.id] = reply
			continue
		if Surrender.awaiting_player(state, party):
			_audience_active = true
			var reply := await _receive_surrender(party)
			_audience_active = false
			if reply["error"] != OK:
				return reply
			surrender_responses[party.id] = reply["accepted"]
			if reply["accepted"]:
				break
			continue
		if not PrisonerNegotiation.awaiting_player(state, party):
			continue
		_prisoner_reply_active = true
		var response: Dictionary
		if party.owner == state.player_force:
			response = await _negotiate_prisoner_return(party)
		else:
			response = await _receive_prisoner_envoy(party)
		_prisoner_reply_active = false
		if response.is_empty():
			return {"error": ERR_UNAVAILABLE, "reason": "The prisoner negotiation could not be displayed"}
		responses[party.id] = response
	var choice := -1
	var question := ImperialCourt.question(state) if true not in surrender_responses.values() else PackedByteArray()
	if not question.is_empty():
		if not turn_confirmation.open_imperial_choice(question):
			return {"error": ERR_UNAVAILABLE, "reason": "The imperial decision could not be displayed"}
		choice = int(await turn_confirmation.answered)
	var successors := {}
	var coaching := {}
	var coalition_choice := -1
	var country_choice := -1
	var study_choices := {}
	var presented_events := 0
	var plan := PeriodEconomy.prepare_command_period(state, map_view._terrain, choice, responses, exploration_responses, successors, gift_responses, relief_responses, surrender_responses, coaching, coalition_choice, country_choice, study_choices)
	while plan.has("choice"):
		_audience_active = true
		var selected: Dictionary
		if plan["choice"] == "ruler_successor":
			selected = await _choose_successor(plan)
			if selected["error"] == OK:
				successors[plan["person"]] = selected["successor"]
		elif plan["choice"] == "trainee_coaching":
			selected = await _appoint_trainee_mentor(plan)
			if selected["error"] == OK:
				coaching = selected
		elif plan["choice"] == "trainee_lesson":
			selected = await _choose_trainee_lesson(plan)
			if selected["error"] == OK:
				coaching["lesson"] = selected["lesson"]
		elif plan["choice"] == "country_title":
			var earlier: Array = plan["earlier_events"]
			var shown := await _play_period_opening_events(earlier.slice(presented_events))
			selected = await _choose_accession_title(plan) if shown == OK else {"error": shown}
			if selected["error"] == OK:
				country_choice = selected["country_title"]
				presented_events = earlier.size()
		elif plan["choice"] == "tactic_study":
			var earlier: Array = plan["earlier_events"]
			var shown := await _play_period_opening_events(earlier.slice(presented_events))
			selected = await _choose_tactic_student(plan) if shown == OK else {"error": shown}
			if selected["error"] == OK:
				study_choices[plan["city"]] = selected["officer"]
				presented_events = earlier.size()
		elif plan["choice"] == "coalition":
			selected = await _choose_coalition_participation(plan)
			if selected["error"] == OK:
				coalition_choice = int(selected["join"])
		else:
			_audience_active = false
			return plan
		_audience_active = false
		if selected["error"] != OK:
			return selected
		plan = PeriodEconomy.prepare_command_period(state, map_view._terrain, choice, responses, exploration_responses, successors, gift_responses, relief_responses, surrender_responses, coaching, coalition_choice, country_choice, study_choices)
	if plan["error"] != OK:
		return plan
	plan["events"] = plan["events"].slice(presented_events).filter(func(event: Dictionary) -> bool:
		return event["type"] != "officer_death" or not successors.has(event.get("officer", -1)))
	for event: Dictionary in plan["events"]:
		if event["type"] in ["actor_removal", "officer_audience", "trainee_progress", "trainee_graduated", "trainee_story"]:
			continue
		for message: Dictionary in event.get("messages", [event]):
			if message["type"] == "dialog":
				if not OrdinaryMessageClass.can_present(message):
					return {"error": ERR_UNAVAILABLE, "reason": "Opening dialogue is unavailable"}
			elif message["type"] == "officer_dialogue":
				var person: GameState.Person = state.persons[message["speaker"]]
				if not BushoMessageClass.can_render(message["text"]) or not FileAccess.file_exists(busho_message.portrait_path(person.portrait)):
					return {"error": ERR_UNAVAILABLE, "reason": "Opening officer dialogue is unavailable", "person": person.id, "event": event["type"]}
			elif message["type"] == "movie":
				if not _has_execution_movie(message["id"]):
					return {"error": ERR_UNAVAILABLE, "reason": "Opening movie is unavailable", "movie": message["id"]}
			elif not news_panel.can_present(message["text"]):
				return {"error": ERR_UNAVAILABLE, "reason": "Opening report is unavailable"}
	var candidate := GameState.from_snapshot(plan["after"])
	if candidate == null:
		return {"error": ERR_INVALID_DATA}
	state = candidate
	_write_autosave()
	map_view.state = state
	map_view.speech.state = state
	map_view.refresh_armies()
	for site: int in plan["changed_buildings"]:
		map_view.refresh_building(site)
	map_view.refresh_building_labels()
	hud.state = state
	city_menu.state = state
	force_panel.refresh(state)
	return {"error": OK, "events": plan["events"]}


func _appoint_trainee_mentor(plan: Dictionary) -> Dictionary:
	var campaign: GameState = plan["campaign"]
	var record := campaign.trainee_recommendation
	var profile: Dictionary = record["candidate"]
	var force_id: int = record["force"]
	var ruler: GameState.Person = campaign.persons[campaign.forces[force_id].ruler]
	var recommender: GameState.Person = campaign.persons[record["recommender"]]
	var failure := {"error": ERR_UNAVAILABLE, "reason": "The PK training audience could not be displayed"}
	if trainee_coaching == null:
		var dialog := TraineeCoachingDialog.new()
		add_child(dialog)
		if not dialog.setup(map_view.font, OfficerTraining.source_data()["coaching_dialog"]):
			dialog.queue_free()
			return failure
		trainee_coaching = dialog
	var cue := TraineeCoachingDialog.DIR + "audience.wav"
	var replacement: bool = plan.get("replacement", false)
	if replacement:
		var previous: GameState.Person = campaign.persons[record["training"]["mentor"]]
		if not ordinary_message.open(CoachingFeedback.mentor_lost(profile, ruler, previous), GamePreferences.message_seconds(), ""):
			return failure
		await ordinary_message.closed
	else:
		if not ordinary_message.open(CoachingFeedback.introduction(profile, recommender, ruler), GamePreferences.message_seconds(), cue):
			return failure
		await ordinary_message.closed
		for dialogue: PackedByteArray in [CoachingFeedback.line(0x326d, profile), CoachingFeedback.line(0x3273, profile),
				CoachingFeedback.abilities(profile), CoachingFeedback.line(0x3279, profile)]:
			if not await _play_negotiation_speech(recommender, force_id, dialogue):
				return failure
	if not ordinary_message.open(CoachingFeedback.line(0x3147, profile, ruler), GamePreferences.message_seconds(), ""):
		return failure
	await ordinary_message.closed
	var policy := int(record["training"]["policy"]) if replacement else 0
	trainee_coaching.open(campaign, plan["mentors"], OfficerTraining.name_bytes(profile), policy)
	var choice: Array = await trainee_coaching.confirmed
	var mentor: GameState.Person = campaign.persons[choice[0]]
	var ruler_line := CoachingFeedback.line(0x3153, profile) if mentor.id == ruler.id else CoachingFeedback.line(0x3152, profile, ruler, mentor)
	if not await _play_negotiation_speech(ruler, force_id, ruler_line):
		return failure
	if not await _play_negotiation_speech(mentor, force_id, CoachingFeedback.line(0x3158 if mentor.id == ruler.id else 0x3156, profile)):
		return failure
	return {"error": OK, "mentor": mentor.id, "policy": choice[1]}


func _choose_trainee_lesson(plan: Dictionary) -> Dictionary:
	var campaign: GameState = plan["campaign"]
	var record := campaign.trainee_recommendation
	var profile: Dictionary = record["candidate"]
	var force_id: int = record["force"]
	var ruler: GameState.Person = campaign.persons[campaign.forces[force_id].ruler]
	var mentor: GameState.Person = campaign.persons[record["training"]["mentor"]]
	var failure := {"error": ERR_UNAVAILABLE, "reason": "The PK lesson choice could not be displayed"}
	if not await _play_negotiation_speech(mentor, force_id, CoachingFeedback.line(0x3233, profile, mentor, ruler)):
		return failure
	if not await _play_negotiation_speech(ruler, force_id, CoachingFeedback.line(0x3237, profile)):
		return failure
	var captions: Array[PackedByteArray] = []
	var choices: Array = OfficerTraining.source_data()["lesson_choices"]["entries"]
	for option: int in plan["options"]:
		var caption := String(choices[option]["bytes"]).hex_decode()
		caption.append(0)
		captions.append(caption)
	if _period_choices.open_choices(captions, CoachingFeedback.line(0x323a, profile, ruler)) != OK:
		return failure
	var index: int = await _period_choices.selected
	return {"error": OK, "lesson": plan["options"][index]}


func _choose_coalition_participation(plan: Dictionary) -> Dictionary:
	while true:
		if not turn_confirmation.open_question(plan["question"]):
			return {"error": ERR_UNAVAILABLE, "reason": "The original coalition proposal could not be displayed"}
		if not await turn_confirmation.answered:
			return {"error": OK, "join": false}
		var accepted := true
		for body: PackedByteArray in plan["warnings"]:
			if not turn_confirmation.open_question(body):
				return {"error": ERR_UNAVAILABLE, "reason": "The original coalition warning could not be displayed"}
			if not await turn_confirmation.answered:
				accepted = false
				break
		if accepted:
			return {"error": OK, "join": true}
	return {"error": ERR_BUG}


func _choose_accession_title(plan: Dictionary) -> Dictionary:
	var speech: Dictionary = plan["introduction"]
	map_view.center_on_cell(speech["square"])
	var error := begin_execution_feedback(speech, GamePreferences.value(GamePreferences.Setting.REPORT))
	if error == OK and _execution_feedback_active:
		error = await execution_event_finished
	soundtrack.restore_after_interlude()
	if error != OK:
		return {"error": error}
	var title: int = await _information_catalog.choose_country_title(plan["campaign"], plan["candidates"], ordinary_message, turn_confirmation)
	return {"error": OK, "country_title": title} if title >= 0 else {"error": ERR_UNAVAILABLE}


func _choose_successor(plan: Dictionary) -> Dictionary:
	var death: Dictionary = plan["death"]
	var message: Dictionary = death["messages"][0]
	map_view.center_on_cell(death["square"])
	if not ordinary_message.open(message["text"], GamePreferences.message_seconds(), message["sound_path"]):
		return {"error": ERR_UNAVAILABLE, "reason": "The ruler's death notice is unavailable"}
	await ordinary_message.closed
	var prompt := AudienceFeedback.succession_prompt(plan["campaign"], plan["force"])
	if not ordinary_message.open(prompt, GamePreferences.message_seconds(), message["sound_path"]):
		return {"error": ERR_UNAVAILABLE, "reason": "The succession notice is unavailable"}
	await ordinary_message.closed
	if succession_selector == null:
		succession_selector = PersonSelector.new()
		add_child(succession_selector)
		succession_selector.setup(map_view.font)
	if not succession_selector.open_successor_choice(plan["campaign"], plan["candidates"]):
		return {"error": ERR_UNAVAILABLE, "reason": "The successor selector is unavailable"}
	var accepted: bool = await succession_selector.closed
	var successor: int = succession_selector.selection.selector_selected[0] if accepted else -1
	succession_selector.selection = null
	return {"error": OK, "successor": successor}


func _choose_tactic_student(plan: Dictionary) -> Dictionary:
	var campaign: GameState = plan["campaign"]
	var city: GameState.City = campaign.cities[plan["city"]]
	map_view.center_on_cell(city.cell)
	if not turn_confirmation.open_question(TacticStudy.question(campaign, city, plan["tactic"])):
		return {"error": ERR_UNAVAILABLE, "reason": "The original study proposal cannot be displayed"}
	if not await turn_confirmation.answered:
		return {"error": OK, "officer": -1}
	if succession_selector == null:
		succession_selector = PersonSelector.new()
		add_child(succession_selector)
		succession_selector.setup(map_view.font)
	while succession_selector.open_single_choice(campaign, plan["candidates"], -1, "tactic_study", city.id):
		var accepted: bool = await succession_selector.closed
		var selected: int = succession_selector.selection.selector_selected[0] if accepted else -1
		succession_selector.selection = null
		if accepted:
			return {"error": OK, "officer": selected}
		if not turn_confirmation.open_question(TacticStudy.cancel_question(city)):
			break
		if await turn_confirmation.answered:
			return {"error": OK, "officer": -1}
	return {"error": ERR_UNAVAILABLE, "reason": "The study participant selection cannot be displayed"}


func _offer_bronze_bird_terrace(party: GameState.Army) -> Dictionary:
	map_view.center_on_cell(state.cities[BronzeBirdTerrace.YE].cell)
	if not ordinary_message.open(BronzeBirdTerrace.introduction(state, party), GamePreferences.message_seconds(), BronzeBirdTerrace.ANNOUNCEMENT):
		return {"error": ERR_INVALID_DATA, "reason": "The Bronze Bird Terrace introduction is unavailable"}
	await ordinary_message.closed
	if not turn_confirmation.open_question(BronzeBirdTerrace.question(state, party)):
		return {"error": ERR_INVALID_DATA, "reason": "The Bronze Bird Terrace proposal is unavailable"}
	return {"error": OK, "accepted": await turn_confirmation.answered}


func _offer_shanyang_gong(party: GameState.Army) -> Dictionary:
	var intro := Shanyang.introduction(state, party)
	map_view.center_on_cell(intro["square"])
	if not turn_confirmation.open_vertical_choice(Shanyang.question(state, party), Shanyang.CHOICES):
		return {"error": ERR_UNAVAILABLE, "reason": "The Shanyang decision is unavailable"}
	var protect: bool = await turn_confirmation.answered
	var title := -1
	if protect:
		var error := begin_execution_feedback(intro, GamePreferences.value(GamePreferences.Setting.REPORT))
		if error == OK and _execution_feedback_active:
			error = await execution_event_finished
		if error != OK:
			return {"error": error}
		var commander: GameState.Force = state.forces[party.owner]
		var force: GameState.Force = state.forces[commander.parent_force]
		if not force.has_country_name:
			var candidates := CountryTitles.manual_choices(state)
			if not candidates.is_empty():
				title = await _information_catalog.choose_country_title(state, candidates, ordinary_message, turn_confirmation)
				if title < 0:
					return {"error": ERR_UNAVAILABLE, "reason": "The Shanyang country-title directory is unavailable"}
	return {"error": OK, "protect": protect, "title": title}


func _offer_exploration_confirmation(proposal: Dictionary, captions: Array = []) -> Dictionary:
	var error := await _play_scripted_dialogue(proposal)
	if error != OK:
		return {"error": error, "reason": "The exploration introduction is unavailable"}
	var opened := turn_confirmation.open_question(proposal["question"]) if captions.is_empty() \
		else turn_confirmation.open_vertical_choice(proposal["question"], captions)
	if not opened:
		return {"error": ERR_UNAVAILABLE, "reason": "The exploration decision is unavailable"}
	return {"error": OK, "accepted": await turn_confirmation.answered}


func _offer_exploration_options(proposal: Dictionary) -> Dictionary:
	var error := await _play_scripted_dialogue(proposal)
	if error == OK:
		error = _period_choices.open_choices(proposal["choices"], proposal["question"], proposal["cancel"])
	if error != OK:
		return {"error": error, "reason": "The exploration decision is unavailable"}
	return {"error": OK, "choice": await _period_choices.selected}


func _offer_merchant_investment(party: GameState.Army) -> Dictionary:
	var response := await _offer_exploration_options(Merchant.proposal(state, party))
	if response["error"] != OK:
		return response
	var reply: int = response["choice"]
	if reply != Merchant.Reply.INVEST:
		return {"error": OK, "reply": reply}
	if not ordinary_message.open(Merchant.payment_prompt(state, party), GamePreferences.message_seconds(), Community.ANNOUNCEMENT):
		return {"error": ERR_UNAVAILABLE, "reason": "The original investment instructions are unavailable"}
	await ordinary_message.closed
	if _merchant_amount == null:
		var dialog := NumberDialog.new()
		add_child(dialog)
		dialog.setup(map_view.font)
		_merchant_amount = dialog
	var available: int = state.forces[party.owner].funds
	var stake := 0
	while stake < Merchant.MINIMUM_STAKE:
		_merchant_amount.open(Merchant.MINIMUM_STAKE, available / 5, Merchant.MINIMUM_STAKE, Merchant.MONEY.hex_decode())
		var amount: Array = await _merchant_amount.closed
		if amount[0]:
			stake = amount[1]
	var error := await _play_scripted_dialogue(Merchant.advance_notice(state, party, stake))
	return {"error": error, "reply": reply, "stake": stake}


func _offer_exploration_candidate(party: GameState.Army) -> Dictionary:
	var force: GameState.Force = state.forces[party.owner]
	var envoy: GameState.Person = state.persons[party.officers[0]]
	var found: GameState.Person = state.persons[party.exploration_discovery]
	var event := AudienceFeedback.exploration_report(state, force, party.exploration_site, envoy, 0, -1, found.id)
	map_view.center_on_cell(event["square"])
	var portrait := ImageTexture.create_from_image(OriginalImage.load_png(busho_message.portrait_path(found.portrait)))
	if not ordinary_message.open(event["messages"][0]["text"], GamePreferences.message_seconds(), "res://imported/messages/sound_8.wav", -1, portrait):
		return {"error": ERR_UNAVAILABLE, "reason": "Exploration discovery notice is unavailable"}
	await ordinary_message.closed
	if exploration_audience == null:
		exploration_audience = OfficerAudience.new()
		add_child(exploration_audience)
		exploration_audience.setup(map_view.font, "res://imported/messages/discovery/")
	exploration_audience.open(state, found)
	return {"error": OK, "accepted": await exploration_audience.answered}


func _receive_prisoner_envoy(party: GameState.Army) -> Dictionary:
	var notice := AudienceFeedback.prisoner_negotiation_text(state, 0x18cf, party.owner, state.player_force, party.prisoner_request)
	map_view.center_on_cell(party.position / 5)
	if not ordinary_message.open(notice, GamePreferences.message_seconds(), "res://imported/messages/sound_27.wav"):
		return {}
	await ordinary_message.closed
	var envoy: GameState.Person = state.persons[party.officers[0]]
	for id in [0x18d7, 0x195c]:
		var text := AudienceFeedback.prisoner_negotiation_text(state, id, party.owner, state.player_force, party.prisoner_request)
		if not busho_message.open_speech(text, envoy.portrait, envoy.surname_code + envoy.given_name_code, state.force_name_bytes(party.owner), 170, GamePreferences.message_seconds()):
			return {}
		await busho_message.closed
	if prisoner_reply == null:
		prisoner_reply = PrisonerReply.new()
		add_child(prisoner_reply)
		prisoner_reply.setup(map_view.font)
	prisoner_reply.open(state, party)
	return await prisoner_reply.answered


func _receive_diplomatic_gift(party: GameState.Army) -> Dictionary:
	map_view.center_on_cell(party.position / 5)
	var notice := AudienceFeedback.gift_visit_notice(state, party)
	if not ordinary_message.open(notice, GamePreferences.message_seconds(), "res://imported/messages/sound_27.wav"):
		return {"error": ERR_UNAVAILABLE, "reason": "The envoy's arrival notice could not be displayed"}
	await ordinary_message.closed
	var envoy: GameState.Person = state.persons[party.officers[0]]
	var sender: int = state.forces[party.owner].parent_force
	for text in AudienceFeedback.gift_visit_speech(state, party):
		if not await _play_negotiation_speech(envoy, sender, text):
			return {"error": ERR_UNAVAILABLE, "reason": "The envoy's greeting could not be displayed"}
	if diplomatic_gift_reply == null:
		diplomatic_gift_reply = DiplomaticGiftReply.new()
		add_child(diplomatic_gift_reply)
		diplomatic_gift_reply.setup(map_view.font)
	diplomatic_gift_reply.open(state, party)
	return {"error": OK, "accepted": await diplomatic_gift_reply.answered}


func _receive_diplomatic_relief(party: GameState.Army) -> Dictionary:
	map_view.center_on_cell(party.position / 5)
	if party.relief_recipient != state.player_force:
		if diplomatic_relief_terms == null:
			diplomatic_relief_terms = DiplomaticReliefReply.new()
			add_child(diplomatic_relief_terms)
			diplomatic_relief_terms.setup(map_view.font, false)
		diplomatic_relief_terms.open(state, party)
		return await diplomatic_relief_terms.answered
	var notice := AudienceFeedback.diplomatic_visit_notice(state, party.owner, party.relief_recipient)
	if not ordinary_message.open(notice, GamePreferences.message_seconds(), "res://imported/messages/sound_27.wav"):
		return {}
	await ordinary_message.closed
	var envoy: GameState.Person = state.persons[party.officers[0]]
	var sender: int = state.forces[party.owner].parent_force
	for line in AudienceFeedback.relief_visit_speech(state, party):
		if not await _play_negotiation_speech(envoy, sender, line):
			return {}
	if diplomatic_relief_response == null:
		diplomatic_relief_response = DiplomaticReliefReply.new()
		add_child(diplomatic_relief_response)
		diplomatic_relief_response.setup(map_view.font, true)
	diplomatic_relief_response.open(state, party)
	return await diplomatic_relief_response.answered


func _receive_surrender(party: GameState.Army) -> Dictionary:
	map_view.center_on_cell(party.position / 5)
	var sender: int = state.forces[party.owner].parent_force
	var notice := AudienceFeedback.diplomatic_visit_notice(state, sender, party.surrender_recipient)
	if not ordinary_message.open(notice, GamePreferences.message_seconds(), "res://imported/messages/sound_27.wav"):
		return {"error": ERR_UNAVAILABLE, "reason": "The surrender envoy's arrival could not be displayed"}
	await ordinary_message.closed
	var envoy: GameState.Person = state.persons[party.officers[0]]
	for line in AudienceFeedback.surrender_audience(state, party):
		if not await _play_negotiation_speech(envoy, sender, line):
			return {"error": ERR_UNAVAILABLE, "reason": "The surrender envoy's audience could not be displayed"}
	if surrender_reply == null:
		surrender_reply = DiplomaticGiftReply.new()
		add_child(surrender_reply)
		surrender_reply.setup(map_view.font, true)
	surrender_reply.open(state, party)
	return {"error": OK, "accepted": await surrender_reply.answered}


func _negotiate_prisoner_return(party: GameState.Army) -> Dictionary:
	var prisoner: GameState.Person = state.persons[party.prisoner_request]
	var envoy: GameState.Person = state.persons[party.officers[0]]
	var holder: GameState.Force = state.forces[party.prisoner_holder]
	var ruler: GameState.Person = state.persons[holder.ruler]
	var notice := AudienceFeedback.prisoner_negotiation_text(state, 0x1bc8, party.owner, holder.id, prisoner.id)
	map_view.center_on_cell(party.position / 5)
	if not ordinary_message.open(notice, GamePreferences.message_seconds(), "res://imported/messages/sound_27.wav"):
		return {}
	await ordinary_message.closed
	for id in [0x18d7, 0x195c]:
		var line := AudienceFeedback.prisoner_negotiation_text(state, id, party.owner, holder.id, prisoner.id)
		if not await _play_negotiation_speech(envoy, party.owner, line):
			return {}
	var terms := PrisonerNegotiation.propose(state, envoy, prisoner, holder)
	var base: int = [0x195d, 0x196a, 0x1977, 0x1984, 0x1991][terms["terms"]]
	var line := AudienceFeedback.prisoner_terms_text(state, base, envoy, ruler, holder.relations[party.owner], prisoner.id, terms)
	if not await _play_negotiation_speech(ruler, holder.id, line):
		return {}
	var refused: bool = terms["terms"] == PrisonerNegotiation.Terms.REFUSE
	var unconditional: bool = terms["terms"] == PrisonerNegotiation.Terms.RELEASE
	var accepted := unconditional
	if not refused and not unconditional:
		if prisoner_offer == null:
			prisoner_offer = PrisonerRequestDialog.new()
			add_child(prisoner_offer)
			prisoner_offer.setup(map_view.font, map_view._terrain, true)
		prisoner_offer.open_offer(state, party, terms)
		accepted = await prisoner_offer.answered
	var reply := AudienceFeedback.prisoner_envoy_answer(accepted, refused, unconditional)
	if not await _play_negotiation_speech(envoy, party.owner, reply):
		return {}
	return terms if accepted else {"terms": PrisonerNegotiation.Terms.REFUSE}


func _play_negotiation_speech(person: GameState.Person, force: int, line: PackedByteArray, sound := 170) -> bool:
	if not busho_message.open_speech(line, person.portrait, person.surname_code + person.given_name_code, state.force_name_bytes(force), sound, GamePreferences.message_seconds()):
		return false
	await busho_message.closed
	return true


func _play_period_opening_events(events: Array) -> Error:
	for event: Dictionary in events:
		if event["type"] == "actor_removal" or event.get("during_execution", false):
			continue
		if event["type"] == "scripted_dialogue":
			_audience_active = true
			var dialogue_error := await _play_scripted_dialogue(event)
			if dialogue_error == OK and event.has("xuzhou_truce"):
				dialogue_error = await _choose_xuzhou_truce(event["xuzhou_truce"])
			if dialogue_error == OK and event.has("xuzhou_mirror"):
				var profile_error := GamePreferences.remember_xuzhou_mirror()
				if profile_error != OK:
					push_warning("Cannot remember the Xuzhou mirror encounter: %s" % error_string(profile_error))
			if dialogue_error == OK and event.has("yuan_shu_jade"):
				var profile_error := GamePreferences.remember_yuan_shu_jade()
				if profile_error != OK:
					push_warning("Cannot remember the Rencheng jade encounter: %s" % error_string(profile_error))
			if dialogue_error == OK and event.has("lu_bu_bronze_bird"):
				var profile_error := GamePreferences.remember_lu_bu_bronze_bird()
				if profile_error != OK:
					push_warning("Cannot remember the Dongwu bronze bird encounter: %s" % error_string(profile_error))
			if dialogue_error == OK and event.has("red_cliffs_censer"):
				var profile_error := GamePreferences.remember_red_cliffs_censer()
				if profile_error != OK:
					push_warning("Cannot remember the Gaochang censer encounter: %s" % error_string(profile_error))
			if dialogue_error == OK and event.has("hefei_lamp"):
				var profile_error := GamePreferences.remember_hefei_lamp()
				if profile_error != OK:
					push_warning("Cannot remember the lamp encounter: %s" % error_string(profile_error))
			if dialogue_error == OK and event.has("xiangyang_jade"):
				var profile_error := GamePreferences.remember_xiangyang_jade()
				if profile_error != OK:
					push_warning("Cannot remember the Hanchang jade encounter: %s" % error_string(profile_error))
			if dialogue_error == OK and event.has("shu_abacus"):
				var profile_error := GamePreferences.remember_shu_abacus()
				if profile_error != OK:
					push_warning("Cannot remember the Jiangjin abacus encounter: %s" % error_string(profile_error))
			if dialogue_error == OK and event.has("shu_ox_lamp"):
				var profile_error := GamePreferences.remember_shu_ox_lamp()
				if profile_error != OK:
					push_warning("Cannot remember the ox lamp encounter: %s" % error_string(profile_error))
			if dialogue_error == OK and event.has("shu_beast_inkstone"):
				var profile_error := GamePreferences.remember_shu_beast_inkstone()
				if profile_error != OK:
					push_warning("Cannot remember the beast inkstone encounter: %s" % error_string(profile_error))
			if dialogue_error == OK and event.has("lu_bu_relic"):
				var profile_error := GamePreferences.remember_lu_bu_relic(event["lu_bu_relic"])
				if profile_error != OK:
					push_warning("Cannot remember Lü Bu's relic: %s" % error_string(profile_error))
			if dialogue_error == OK and event.has("xiapi_extension"):
				dialogue_error = await _choose_xiapi_extension(event["xiapi_extension"])
			if dialogue_error == OK and event.get("xiapi_reward", false):
				dialogue_error = await _award_xiapi_officers()
			_audience_active = false
			if dialogue_error != OK:
				return dialogue_error
			continue
		if event["type"] in ["trainee_progress", "trainee_graduated", "trainee_story"]:
			_audience_active = true
			var training_error := await _play_coaching_review(event)
			_audience_active = false
			if training_error != OK:
				return training_error
			continue
		if event["type"] == "officer_audience":
			_audience_active = true
			var audience_error := await _play_officer_audience(event)
			_audience_active = false
			if audience_error != OK:
				return audience_error
			continue
		if event["type"] in ["officer_comes_of_age", "ruler_succeeded", "garrison_defected", "bronze_bird_terrace", "red_cliffs", "qiao_marriage", "sun_marriage", "historical_recognition", "coalition_formation", "court_peerage", "shanyang_gong", "tactic_study"]:
			map_view.center_on_cell(event["square"])
		var error := begin_execution_feedback(event, GamePreferences.value(GamePreferences.Setting.REPORT)) if event.has("messages") else present_execution_event(event, GamePreferences.value(GamePreferences.Setting.REPORT))
		if error == OK and _execution_feedback_active:
			error = await execution_event_finished
		if error != OK:
			return error
	return OK


func _choose_xuzhou_truce(question: PackedByteArray) -> Error:
	if not turn_confirmation.open_question(question):
		return ERR_UNAVAILABLE
	var accepted: bool = await turn_confirmation.answered
	var reply := XuzhouTrial.truce_reply(state, accepted)
	if reply["error"] != OK:
		return reply["error"]
	var error := await _play_scripted_dialogue(reply["events"][0])
	if error == OK and accepted:
		state.xuzhou_truce_accepted = true
		state.trial_outcome = GameState.Outcome.VICTORY
	return error


func _choose_xiapi_extension(question: PackedByteArray) -> Error:
	if not turn_confirmation.open_question(question):
		return ERR_UNAVAILABLE
	if await turn_confirmation.answered:
		state.tutorial_review_extended = true
		return OK
	var ending := XiapiTutorial.decline_extension(state)
	return await _play_scripted_dialogue(ending["events"][0]) if ending["error"] == OK else ending["error"]


func _award_xiapi_officers() -> Error:
	if officer_registry_path.is_empty():
		return OK
	var current := OfficerRegistryData.load_records(officer_registry_path)
	if current["error"] != OK:
		return current["error"]
	var reward := OfficerRegistryData.Registration.tutorial_reward(current["records"])
	if reward["error"] == ERR_ALREADY_EXISTS:
		return OK
	var message := 0x25f2 if reward["error"] == ERR_CANT_CREATE else 0x263c
	if reward["error"] == OK:
		var saved := OfficerRegistryData.save_records(officer_registry_path, reward["records"])
		if saved != OK:
			return saved
	var dialogue := XiapiTutorial.Dialogue.prepare(state, XiapiTutorial.XIAPI, [[message]])
	return await _play_scripted_dialogue(dialogue["events"][0]) if dialogue["error"] == OK else dialogue["error"]


func _play_scripted_dialogue(event: Dictionary) -> Error:
	_cancel_map_presses()
	map_view.center_on_cell(event["square"])
	for line: Dictionary in event["messages"]:
		if line.has("guide"):
			_show_trial_guidance(line["guide"])
		if line.has("focus"):
			var site := state.building(line["focus"])
			if site != null:
				map_view.center_on_cell(site.cell)
		if line.has("boundary"):
			map_view.set_boundaries_visible(line["boundary"])
			hud.set_boundaries_selected(line["boundary"])
		if line.has("overview"):
			if line["overview"]:
				var center := map_view.camera.position + get_viewport().get_visible_rect().size / 2.0
				center.x -= map_view.geometry.pixel_size.x / 2
				var error := _strategic_overview.open(state, center)
				if error != OK:
					return error
				map_view.set_process(false)
			else:
				_close_strategic_overview()
				var boundaries := GamePreferences.map_boundaries_visible()
				map_view.set_boundaries_visible(boundaries)
				hud.set_boundaries_selected(boundaries)
		if line.has("repeat_help"):
			if not turn_confirmation.open_question(line["text"]):
				return ERR_UNAVAILABLE
			if not await turn_confirmation.answered:
				continue
		if line["type"] == "dialog":
			var seconds := GamePreferences.message_seconds()
			var opened: bool
			if line.has("still_id"):
				opened = ordinary_message.open_illustrated(line["text"], seconds, line["still_id"], line.get("sound_id", 27))
			elif line.has("portrait_id"):
				var portrait := OriginalImage.load_png(busho_message.portrait_path(line["portrait_id"]))
				opened = portrait != null and ordinary_message.open(line["text"], seconds, line["sound_path"], -1, ImageTexture.create_from_image(portrait))
			else:
				opened = ordinary_message.open(line.get("repeat_help", line["text"]), seconds,
					line.get("sound_path", ""), line.get("sound_id", -1))
			if not opened:
				return ERR_UNAVAILABLE
			await ordinary_message.closed
		elif not await _play_negotiation_speech(state.persons[line["speaker"]], line["force"],
				line["text"], line["sound_id"]):
			return ERR_UNAVAILABLE
		if line.has("guide_after"):
			_show_trial_guidance(line["guide_after"])
	return OK


func _show_trial_guidance(message: int) -> void:
	const DIRECTORY := "res://imported/startup/trials/"
	var selection: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(DIRECTORY + "art.json"))
	var position: Array = selection["guide"]["position"]
	_show_map_guidance(DIRECTORY + "guide_%d.png" % message, Vector2(position[0], position[1]))


func _play_coaching_review(event: Dictionary) -> Error:
	var record: Dictionary = event["record"]
	var profile: Dictionary = record["candidate"]
	var training: Dictionary = record["training"]
	var force_id: int = record["force"]
	var mentor: GameState.Person = state.persons[training["mentor"]]
	var ruler: GameState.Person = state.persons[state.forces[force_id].ruler]
	if event["type"] == "trainee_story":
		var name := OfficerTraining.name_bytes(profile)
		var messages: Array[Dictionary]
		var tactic_name := PackedByteArray()
		if event["story"] == "selected_lesson":
			messages = CoachingFeedback.selected_lesson_lines(event, profile, mentor, TacticDefinitions.new(state.scenario_id).tactic_names)
		else:
			if event.has("tactic"):
				tactic_name = String(TacticDefinitions.new(state.scenario_id).tactic_names[event["tactic"]]).hex_decode()
			messages = CoachingFeedback.story_lines(event, profile, mentor, ruler, tactic_name)
		if OS.has_feature("web"):
			for message: Dictionary in messages:
				if message["speaker"] == "lesson":
					_tactic_lesson.prefetch(int(message.get("animation", event["animation"])))
		for message: Dictionary in messages:
			match message["speaker"]:
				"lesson":
					if not _tactic_lesson.play(int(message.get("animation", event["animation"]))):
						return ERR_UNAVAILABLE
					await _tactic_lesson.finished
				"lesson_notice":
					var path := TraineeCoachingDialog.DIR + "effect_%d.wav" % int(message["sound"])
					if not ordinary_message.open(message["text"], GamePreferences.message_seconds(), path):
						return ERR_UNAVAILABLE
					await ordinary_message.closed
				"mentor":
					if not await _play_negotiation_speech(mentor, force_id, message["text"], int(message.get("sound", 170))):
						return ERR_UNAVAILABLE
				"trainee":
					if not busho_message.open_speech(message["text"], int(profile["portrait"]), name, state.force_name_bytes(force_id), 170, GamePreferences.message_seconds()):
						return ERR_UNAVAILABLE
					await busho_message.closed
				"notice", "report":
					var cue := TraineeCoachingDialog.DIR + "absence.wav" if message["speaker"] == "report" else ""
					if not ordinary_message.open(message["text"], GamePreferences.message_seconds(), cue):
						return ERR_UNAVAILABLE
					await ordinary_message.closed
		return OK
	if event["type"] == "trainee_progress":
		for line: PackedByteArray in [CoachingFeedback.line(0x31d4, profile), CoachingFeedback.abilities(profile, training),
				CoachingFeedback.progress_reaction(profile, training), CoachingFeedback.line(0x31ea, profile)]:
			if not line.is_empty() and not await _play_negotiation_speech(mentor, force_id, line):
				return ERR_UNAVAILABLE
		return OK
	var graduate: GameState.Person = state.persons[event["officer"]]
	if not ordinary_message.open(CoachingFeedback.line(0x3266, profile), GamePreferences.message_seconds(), ""):
		return ERR_UNAVAILABLE
	await ordinary_message.closed
	for line: PackedByteArray in [CoachingFeedback.line(0x31ed, profile), CoachingFeedback.ability_verdict(profile),
			CoachingFeedback.tactics_verdict(profile, event["assessment"]), CoachingFeedback.line(0x3211, profile)]:
		if not await _play_negotiation_speech(mentor, force_id, line):
			return ERR_UNAVAILABLE
	if not await _play_negotiation_speech(graduate, force_id, CoachingFeedback.line(0x3215, profile)):
		return ERR_UNAVAILABLE
	if not await _play_negotiation_speech(ruler, force_id, CoachingFeedback.line(0x3217, profile)):
		return ERR_UNAVAILABLE
	var welcome := CoachingFeedback.graduate(profile, state.force_name_bytes(force_id))
	if not ordinary_message.open(welcome, GamePreferences.message_seconds(), "res://imported/development/sound_5.wav"):
		return ERR_UNAVAILABLE
	await ordinary_message.closed
	return OK


func _play_officer_audience(event: Dictionary) -> Error:
	var visitor: GameState.Person = state.persons[event["officer"]]
	var host: GameState.Person = state.persons[event["commander"]]
	var force_id := int(event["force"])
	var cue := "res://imported/messages/sound_27.wav"
	map_view.center_on_cell(event["square"])
	if not ordinary_message.open(AudienceFeedback.audience_notice(state, event), GamePreferences.message_seconds(), cue):
		return ERR_UNAVAILABLE
	await ordinary_message.closed
	if not _open_audience_speech(0x182c, visitor, host, force_id, false):
		return ERR_UNAVAILABLE
	await busho_message.closed
	officer_audience.open(state, visitor)
	var accepted: bool = await officer_audience.answered
	if not _open_audience_speech(0x1838 if accepted else 0x1843, host, visitor, force_id, true):
		return ERR_UNAVAILABLE
	await busho_message.closed
	if not _open_audience_speech(0x1804 if accepted else 0x1810, visitor, host, force_id, false):
		return ERR_UNAVAILABLE
	await busho_message.closed
	if accepted:
		if not ordinary_message.open(AudienceFeedback.audience_notice(state, event, true), GamePreferences.message_seconds(), cue):
			return ERR_UNAVAILABLE
		await ordinary_message.closed
	FreeOfficers.answer_audience(state, visitor.id, host.id, force_id, accepted)
	map_view.refresh_building(int(event["site"]))
	force_panel.refresh(state)
	return OK


func _open_audience_speech(id: int, speaker: GameState.Person, listener: GameState.Person, force_id: int, show_force: bool) -> bool:
	var name: PackedByteArray = speaker.surname_code + speaker.given_name_code
	var force_name := state.force_name_bytes(force_id) if show_force else PackedByteArray()
	return busho_message.open_speech(AudienceFeedback.audience_line(state, id, speaker, listener, force_id), speaker.portrait, name, force_name, 170, GamePreferences.message_seconds())


func _toggle_execution_pause() -> void:
	if _execution_period_active:
		_show_execution_paused(not news_panel._execution_paused)
		return
	if not _execution_active() and state.period_start_pending:
		_execution_period_active = true
		_show_execution_paused(false)
		await _on_execution_period_day_finished(OK)
		return
	if not _execution_active() and (state.player_force < 0 or not state.is_command_phase()):
		var result := begin_execution_period(GamePreferences.value(GamePreferences.Setting.REPORT))
		if result["error"] != OK:
			push_warning("Cannot resume campaign: %s" % str(result))
		return


## Stop the period at a committed day for callers that require a snapshot.
func _request_execution_pause() -> void:
	if not _execution_period_active:
		return
	if _execution_day.is_empty() and not _audience_active:
		_finish_execution_period({"error": OK, "paused": true})
	else:
		_execution_pause_requested = true
		news_panel.set_stop_available(false)


func _finish_execution_period(result: Dictionary, open_commands := false) -> void:
	_execution_period_active = false
	map_view.siege_effects.set_execution_ambience(false, result["error"] == OK)
	_execution_pause_requested = false
	if result["error"] != OK:
		push_warning("Campaign execution stopped on %d/%d/%d: %s" % [state.year, state.month, state.day, str(result)])
	_show_execution_paused(result.get("paused", false) or (result["error"] != OK and news_panel._root.visible))
	if open_commands:
		_opening_command_period = true
		await _close_execution_reports()
		var feedback := await _play_period_opening_events(result["events"])
		_opening_command_period = false
		if feedback != OK:
			result = {"error": feedback, "reason": "Command period notifications could not be displayed"}
		if _tutorial_completed():
			_return_to_title.call_deferred()
		elif state.campaign_outcome() == GameState.Outcome.IN_PROGRESS:
			if state.player_force >= 0:
				await _present_command_entry()
				await _enter_player_command_phase()
			else:
				_begin_observing.call_deferred()
		else:
			_present_campaign_ending.call_deferred()
	elif state.campaign_outcome() != GameState.Outcome.IN_PROGRESS:
		_present_campaign_ending.call_deferred()
	execution_period_finished.emit(result)


func _close_execution_reports() -> void:
	if not news_panel._root.visible:
		return
	_suspend_map_for_transition()
	news_panel.slide_closed()
	await news_panel.slide_finished
	map_view.set_process(true)


func _present_season_change() -> void:
	news_panel.set_stop_available(false)
	# Use the report slide-out too, so a click can skip the first overlay frame.
	map_view.prepare_season_land()
	await _close_execution_reports()
	var error := _season_transition.play(state.season(), map_view.font)
	if error == OK:
		_suspend_map_for_transition()
		await _season_transition.finished
		map_view.set_process(true)
	else:
		push_error("Cannot display the original season transition: %s" % error_string(error))
		hud.refresh_date()
	map_view.refresh_season()


func _tutorial_completed() -> bool:
	return IntroTutorial.complete(state) or XinyeTutorial.complete(state) or XinyeSortieTutorial.complete(state) \
		or XinyeSiegeTutorial.complete(state) or XiapiTutorial.complete(state)


func _present_campaign_ending() -> void:
	if not is_inside_tree() or _ending_layer != null:
		return
	var outcome := state.campaign_outcome()
	if XiapiTutorial.applies(state) and outcome == GameState.Outcome.DEFEAT:
		var ending := XiapiTutorial.advance(state)
		if ending["error"] == OK:
			await _play_period_opening_events(ending["events"])
		_return_to_title()
		return
	if outcome == GameState.Outcome.DEFEAT and (XinyeSortieTutorial.applies(state) or XinyeSiegeTutorial.applies(state)):
		var ending := XinyeSortieTutorial.advance(state) if XinyeSortieTutorial.applies(state) else XinyeSiegeTutorial.advance(state)
		if ending["error"] == OK:
			await _play_period_opening_events(ending["events"])
		_return_to_title()
		return
	var trial := TrialStory.rules(state)
	if trial != null:
		await _present_trial_ending(outcome, trial)
		return
	if outcome == GameState.Outcome.TIME_LIMIT:
		_ending_layer = CanvasLayer.new()
		add_child(_ending_layer)
		if ordinary_message.open(AudienceFeedback.campaign_time_limit(state.year), GamePreferences.message_seconds(), "res://imported/messages/sound_27.wav"):
			await ordinary_message.closed
		_return_to_title()
		return
	if outcome in [GameState.Outcome.DEFEAT, GameState.Outcome.AI_VICTORY]:
		_return_to_title()
		return
	if CampaignLoader.is_nationwide(state.campaign_id):
		var epilogue := preload("res://presentation/screens/national_ending_view.gd").new()
		_ending_layer = epilogue
		add_child(epilogue)
		epilogue.setup(map_view.font)
		var error: Error = await epilogue.play_ending(state, soundtrack, _chronology_window)
		if error != OK:
			push_error("The original national epilogue could not be displayed: %s" % error_string(error))
			_return_to_title()
			return
		_play_victory_movie()
		return
	_ending_layer = CanvasLayer.new()
	_ending_layer.layer = 45
	add_child(_ending_layer)
	var stage := MapView.WindowPlayback.centered_content(_ending_layer)
	var court := EndingFrame.new(3047)
	var landscape := EndingFrame.new(3000)
	stage.add_child(court)
	stage.add_child(landscape)
	landscape.modulate.a = 0.0
	soundtrack.play_track(21)
	var fade := create_tween()
	fade.tween_property(landscape, "modulate:a", 1.0, 64.0 / 60)
	await fade.finished
	court.queue_free()
	var clouds := EndingFrame.cloud_window(stage)
	for cloud in [[3004, 512, 96, -816], [3005, 744, 144, -264], [3006, 80, 472, -816]]:
		var x := int(cloud[1])
		var y := int(cloud[2])
		var first := EndingFrame.new(int(cloud[0]), Vector2(x, y))
		var second := EndingFrame.new(int(cloud[0]), Vector2(x + 1024, y))
		for layer: TextureRect in [first, second]:
			layer.modulate.a = 128.0 / 255
			clouds.add_child(layer)
		var scroll := create_tween().set_loops()
		var first_pass := x - int(cloud[3])
		scroll.tween_method(func(distance: float) -> void:
			var primary := x - distance
			if distance >= first_pass:
				primary = 1024 - (distance - first_pass)
			first.position.x = primary
			second.position.x = primary - 1024 if distance >= first_pass else primary + 1024
			, 0.0, float(first_pass + 1024 - x), (first_pass + 1024 - x) / 60.0)
	stage.add_child(EndingFrame.new(3045))
	stage.add_child(EndingFrame.new(3046, Vector2(0, 648)))
	var result := AudienceFeedback.campaign_victory(state, Vector2i.ZERO)
	if not ordinary_message.open(result["messages"][0]["text"], -1.0, "res://imported/messages/sound_27.wav"):
		push_error("The original campaign ending message could not be displayed")
		return
	await ordinary_message.closed
	_play_victory_movie()


func _present_trial_ending(outcome: GameState.Outcome, trial: GDScript) -> void:
	_ending_layer = CanvasLayer.new()
	add_child(_ending_layer)
	if outcome in [GameState.Outcome.VICTORY, GameState.Outcome.TIME_LIMIT]:
		var banner := TrialResultBanner.new()
		add_child(banner)
		if outcome == GameState.Outcome.VICTORY:
			soundtrack.play_interlude(TrialStory.VICTORY_TRACKS.get(state.campaign_id, 23))
		banner.show_result("victory" if outcome == GameState.Outcome.VICTORY else "deadline")
		await banner.dismissed
	var review: Dictionary = trial.ending(state, outcome)
	var error: Error = review["error"]
	if error == OK:
		error = await _play_period_opening_events(review["events"])
	if error != OK:
		push_error("Cannot display %s ending: %s" % [state.campaign_id, error_string(error)])
		return
	if outcome == GameState.Outcome.VICTORY:
		if TrialStory.FINALES.has(state.campaign_id):
			error = GamePreferences.complete_trial_story(TrialStory.FINALES[state.campaign_id])
		else:
			error = GamePreferences.unlock_trial_route(trial.next_route(state))
		if error != OK:
			push_warning("Cannot save %s route: %s" % [state.campaign_id, error_string(error)])
	_return_to_title()


func _play_victory_movie() -> void:
	if not GamePreferences.movies_enabled() or DisplayServer.get_name() == "headless":
		_finish_victory_movie(OK)
		return
	soundtrack.stop_track()
	_ending_movie = CampaignMovie.new()
	_ending_layer.add_child(_ending_movie)
	_ending_movie.finished.connect(func(_skipped: bool) -> void: _finish_victory_movie(OK))
	_ending_movie.failed.connect(_finish_victory_movie)
	var error := _ending_movie.open(3, GamePreferences.value(GamePreferences.Setting.MUSIC) != 0)
	if error != OK:
		_finish_victory_movie(error)


func _finish_victory_movie(error: Error) -> void:
	if error == OK:
		GamePreferences.mark_movie_seen(3)
	else:
		push_error("Cannot play the original ending movie: %s" % error_string(error))
	GamePreferences.mark_campaign_cleared()
	var winner: GameState.Force = state.forces.get(state.victorious_force())
	var stored := GamePreferences.remember_tribal_unlocks(winner.relation_flags >> 11 if winner != null else 0)
	if stored != OK:
		push_warning("Cannot save campaign completion: %s" % error_string(stored))
	if CampaignLoader.is_nationwide(state.campaign_id):
		if _ending_movie != null:
			_ending_movie.hide()
		var publisher := EndingFrame.new(-1)
		MapView.WindowPlayback.center_dialog(publisher)
		publisher.mouse_filter = Control.MOUSE_FILTER_STOP
		_ending_layer.add_child(publisher)
		await get_tree().create_timer(2.0, false).timeout
	_return_to_title()


func _return_to_title() -> void:
	var title: Node = load("res://scenes/startup.tscn").instantiate()
	title.play_title_movies = false
	title.start_at_tutorials = state.head_mode == 2
	title._registry_path = officer_registry_path
	if state.head_mode == 9:
		title.start_at_trial_story = int(CampaignLoader.campaign_definition(state.campaign_id)["trial"]) / 8
	if get_tree().change_scene_to_node(title) != OK:
		title.free()
		push_error("The original title screen could not be opened")


func _show_execution_paused(paused: bool) -> void:
	news_panel.set_execution_paused(paused)
	news_panel.set_stop_available(paused or _execution_period_active)
	_sync_execution_playback()
	_refresh_hud_controls()


func _sync_execution_playback() -> bool:
	# A committed or restored day can be paused without an active day controller.
	var paused := news_panel._root.visible and news_panel._execution_paused
	paused = paused or (_execution_active() and (_command_menu.active or _exit_confirmation >= 0))
	map_view.set_execution_playback_paused(paused)
	return paused


func _execution_active() -> bool:
	return _phase_transition.active or _season_transition.active or _entering_execution or _opening_command_period or _execution_period_active or not _execution_day.is_empty()


func _begin_execution_day(message_style_limit: int, finished_player: int = -1, successors: Dictionary = {}) -> Dictionary:
	if _editor_active() or _turn_picker_active():
		return {"error": ERR_BUSY}
	if force_panel._root.visible or city_menu._root.visible or patrol_dialog._root.visible or _turn_confirmation_active or _ending_force_turn != -1 or not _execution_day.is_empty() or _execution_motions_pending or _execution_feedback_active or _sortie_active or transfer_dialog.is_active() or exploration_dialog.is_active() or transport_dialog.is_active() or support_dialog.is_active() or field_advance_flow.is_active() or not _patrol_plan.is_empty():
		return {"error": ERR_BUSY}
	var candidate := state
	var ai := {}
	if finished_player >= 0 or (state.player_force < 0 and state.is_command_phase()):
		if not state.is_command_phase():
			return {"error": ERR_BUSY, "reason": "This period is already executing"}
		ai = AICommands.prepare_after_player(state, finished_player, map_view._terrain, successors) if finished_player >= 0 else AICommands.prepare_observed(state, map_view._terrain)
		if ai["error"] != OK:
			return ai
		candidate = ai["candidate"]
	var plan := CampaignDayClass.prepare_playback(candidate, map_view._terrain)
	if plan["error"] != OK:
		return plan
	if not ai.is_empty():
		var notices: Array = ai["events"].filter(func(event: Dictionary) -> bool:
			return event.get("type") in ["prisoner_released", "officer_death", "ruler_succeeded", "acting_ruler", "coalition_expired"] and event.has("messages"))
		if not notices.is_empty():
			notices.append_array(plan["events"])
			plan["events"] = notices
	var formations: Dictionary = plan["formations"]
	if not formations.is_empty():
		if candidate == state:
			candidate = GameState.from_snapshot(plan["before"])
		for id: int in formations:
			var change: Dictionary = formations[id]
			var unit: GameState.Army = candidate.armies[id]
			unit.formation = change["formation"]
			if change.get("attack_nearby", false):
				unit.military_flags |= 0x1000
			var placements: Dictionary = change.get("placements", {})
			for officer: int in placements:
				candidate.persons[officer].formation_position = placements[officer]["position"]
				candidate.persons[officer].default_tactic = placements[officer]["tactic"]
	# Keep pre-movement art in step with the prepared day.
	if candidate != state:
		map_view.state = candidate
		map_view.speech.state = candidate
		map_view.refresh_armies()
	var check := _check_execution_day(plan, message_style_limit)
	if check["error"] != OK:
		if candidate != state:
			map_view.state = state
			map_view.speech.state = state
			map_view.refresh_armies()
		return check
	if not ai.is_empty():
		plan["before"] = ai["before"]
		plan["ai_events"] = ai["events"]
		map_view.refresh_building_labels()
	_execution_reports_before = news_panel.report_checkpoint()
	_execution_speech_before = map_view.speech.message_checkpoint()
	_execution_day = plan
	_execution_day_error = OK
	_execution_day_index = 0
	_execution_day_limit = message_style_limit
	_execution_day_waiting_settle = false
	_execution_day_movements.clear()
	map_view.set_execution_engagements(plan["events"])
	map_view.siege_effects.set_execution_ambience(true)
	map_view.refresh_army_sounds()
	if not news_panel._root.visible:
		news_panel.open_panel()
	if state.is_command_phase():
		news_panel.set_progress(0, 100)
	_refresh_hud_controls()
	if not ai.is_empty() or soundtrack.track < 0:
		soundtrack.play_track(CampaignMusic.execution_track(candidate))
	_continue_execution_day()
	return {"error": _execution_day_error}


func _check_execution_day(plan: Dictionary, message_style_limit: int) -> Dictionary:
	if not plan["visual_changes"].is_empty():
		return {"error": ERR_UNAVAILABLE, "reason": "Execution contains actor updates that are not yet presented", "phases": plan["visual_changes"]}
	var playback_state: GameState = map_view.state
	var seen := {}
	var boundary := false
	for event: Dictionary in plan["events"]:
		var kind: String = event["type"]
		if kind == "army_moved":
			var id: int = event["army"]
			if boundary or seen.has(id):
				return {"error": ERR_UNAVAILABLE, "reason": "Movement records are outside the supported interval"}
			seen[id] = true
			var army: GameState.Army = playback_state.armies.get(id)
			var frozen: Dictionary = event["unit"]
			if army == null or int(frozen["owner"]) != army.owner or int(frozen["soldiers"]) != army.soldiers or int(frozen["morale"]) != army.morale:
				return {"error": ERR_UNAVAILABLE, "reason": "Movement actor changed before playback", "army": id}
			var movement: Dictionary = map_view.prepare_army_motion(id, event["from"], event["to"])
			if movement["error"] != OK:
				return {"error": movement["error"], "reason": "Army movement presentation is unavailable", "army": id}
		elif kind == "movement_interval":
			if boundary:
				return {"error": ERR_UNAVAILABLE, "reason": "Multiple movement intervals require separate playback"}
			boundary = true
		elif kind in ["siege_exchange", "field_exchange"]:
			var siege := kind == "siege_exchange"
			var target: Vector2i
			var target_footprint: Rect2i
			if siege:
				target = playback_state.building(event["building"]).cell * 5 + Vector2i(2, 2)
				target_footprint = map_view._terrain.building_rect(playback_state, event["building"])
			else:
				var defender: GameState.Army = playback_state.armies.get(event["defender"])
				if defender == null:
					return {"error": ERR_INVALID_DATA, "reason": "Field defender is missing before playback", "army": event["defender"]}
				target = event["defender_position"]
				target_footprint = ArmyGeometryClass.subcell_rect_at(defender, map_view._terrain, target)
			var animation := map_view.prepare_attack_animation(event["army"], event["position"], target, target_footprint, siege)
			if animation["error"] != OK:
				return animation
			if siege and event["army_losses"] > 0:
				var counter := map_view.prepare_garrison_counter(playback_state.building(event["building"]), event["position"],
					event.get("rock_cells", PackedInt32Array()))
				if counter["error"] != OK:
					return counter
				animation["cues"].append(counter)
			elif not siege and event["army_losses"] > 0:
				var footprint := ArmyGeometryClass.subcell_rect_at(playback_state.armies[event["army"]], map_view._terrain, event["position"])
				var counter := map_view.prepare_attack_animation(event["defender"], target, event["position"], footprint)
				if counter["error"] != OK:
					return counter
				animation["parts"].append_array(counter["parts"])
				animation["cues"].append_array(counter["cues"])
				animation["facing"].merge(counter["facing"])
			event["animation"] = animation
		elif kind == "speech":
			var speech_event := _prepare_speech_event(event)
			if speech_event.is_empty() or not map_view.speech.can_present(speech_event):
				return {"error": ERR_UNAVAILABLE, "reason": "Map speech is unavailable"}
		elif kind in ["garrison_tactic_effect", "sabotage_effect", "raid_effect", "tactic_activation"]:
			var animation := map_view.prepare_combat_effect(event)
			if animation["error"] != OK:
				return animation
			event["animation"] = animation
		elif kind == "spell_cutin":
			event["anchor"] = map_view.battle_effect_anchor(event)
			if OS.has_feature("web") and map_view.intelligence_visible(event.get("army", event.get("building", -1))) \
					and map_view.battle_effect_visible(event["anchor"], event.has("building")):
				_tactic_lesson.prefetch(event["animation"])
		elif kind in ["report", "arrival_notice", "commander_notice"]:
			var text: PackedByteArray = event["text"] if kind == "report" else event["report"]
			if int(event.get("style", 1)) <= message_style_limit and not news_panel.can_present(text):
				return {"error": ERR_UNAVAILABLE, "reason": "Execution report is unavailable"}
			if event.has("closeup") and GamePreferences.weapon_closeups_enabled():
				var error := _weapon_closeup.check(event["closeup"])
				if error != OK:
					return {"error": error, "reason": "Weapon tactic close-up is unavailable"}
				if OS.has_feature("web") and _execution_actors_visible(event):
					_weapon_closeup.prefetch_scenery(event["closeup"], map_view._terrain, playback_state.season())
		elif kind == "weapon_cinematic":
			var error := _weapon_closeup.check(event["closeup"])
			if error != OK:
				return {"error": error, "reason": "Scripted weapon close-up is unavailable"}
			if OS.has_feature("web"):
				_weapon_closeup.prefetch_scenery(event["closeup"], map_view._terrain, playback_state.season())
		elif kind == "duel_closeup":
			var prefetch := OS.has_feature("web") and _execution_actors_visible(event)
			var error := _duel_closeup.check(event, playback_state, map_view._terrain if prefetch else null)
			if error != OK:
				return {"error": error, "reason": "Duel close-up is unavailable"}
		elif kind in ExecutionMessages.DAILY or kind == "campaign_victory":
			if ExecutionMessages.is_silent(event):
				continue
			var validation := ExecutionMessages.validate(event, state.player_force)
			if validation != OK:
				return {"error": validation, "reason": "Invalid execution message sequence", "event": kind}
			for message: Dictionary in event["messages"]:
				if message["type"] == "dialog":
					if not OrdinaryMessageClass.can_present(message):
						return {"error": ERR_UNAVAILABLE, "reason": "Execution dialogue is unavailable"}
					if OS.has_feature("web"):
						ordinary_message.prefetch_dialog(message)
				elif message["type"] == "officer_dialogue":
					var person: GameState.Person = state.persons[message["speaker"]]
					if not BushoMessageClass.can_render(message["text"]) or not FileAccess.file_exists(busho_message.portrait_path(person.portrait)):
						return {"error": ERR_UNAVAILABLE, "reason": "Garrison tactic dialogue is unavailable"}
				elif message["type"] == "movie" and not _has_execution_movie(message["id"]):
					return {"error": ERR_UNAVAILABLE, "reason": "Execution movie is unavailable", "movie": message["id"]}
				elif message["type"] == "report" and int(message.get("style", 1)) <= message_style_limit and not news_panel.can_present(message["text"]):
					return {"error": ERR_UNAVAILABLE, "reason": "Execution report is unavailable"}
		elif kind not in ["status_changed", "actor_removal", "target_notice", "construction_site_changed", "construction_site_removed", "building_demolished", "exploration_finished", "enlistment_finished", "sabotage_finished", "raid_finished", "discord_finished", "instigation_finished", "scripted_dialogue"]:
			return {"error": ERR_UNAVAILABLE, "reason": "Execution event is not yet supported", "event": kind}
	return {"error": OK} if boundary else {"error": ERR_INVALID_DATA, "reason": "Missing movement interval"}


func _continue_execution_day() -> void:
	while not _execution_day.is_empty() and _execution_day_index < _execution_day["events"].size():
		var event: Dictionary = _execution_day["events"][_execution_day_index]
		_execution_day_index += 1
		var kind: String = event["type"]
		if kind == "report" and event.has("unit_values"):
			map_view.show_battle_values(event)
		if kind == "status_changed":
			if map_view.intelligence_visible(event.get("army", event.get("building"))):
				map_view.play_tactic_status(event)
			continue
		if event.has("recovered_location"):
			map_view.show_status_recovery(event["recovered_location"])
		elif event.has("army_status") and map_view.intelligence_visible(event["army_status"]["army"]):
			map_view.play_tactic_status(event["army_status"])
		if kind in ["siege_exchange", "field_exchange", "tactic_activation", "garrison_tactic_effect", "sabotage_effect", "raid_effect", "spell_cutin", "duel_closeup"]:
			var actor := int(event.get("military", event.get("army", event.get("building", -1))))
			var target := int(event.get("defender", event.get("building", -1)))
			if actor >= 0 and not (map_view.intelligence_visible(actor) or map_view.intelligence_visible(target)):
				continue
		if kind == "army_moved":
			_execution_day_movements.append(event)
		elif kind == "movement_interval":
			var result := begin_execution_motions(_execution_day_movements, 10 * ((state.day - 1) % 10))
			_execution_day_movements.clear()
			if result != OK:
				_abort_execution_day(result)
			return
		elif kind == "actor_removal":
			if event.has("retirement"):
				map_view.play_army_retirement(int(event["army"]), event["retirement"] == "dispersal")
			map_view.remove_army_presentation(int(event["army"]))
		elif kind in ["construction_site_removed", "building_demolished"]:
			map_view.set_construction_site_visible(int(event["building"]), false)
		elif kind == "target_notice":
			map_view.queue_redraw()
		elif kind == "scripted_dialogue" and event.get("during_execution", false):
			if not map_view.army_motions_settled():
				_execution_day_waiting_settle = true
				_execution_day_index -= 1
				return
			_audience_active = true
			var dialogue_error := await _play_scripted_dialogue(event)
			_audience_active = false
			if dialogue_error != OK:
				_abort_execution_day(dialogue_error)
				return
		elif kind in ["construction_site_changed", "exploration_finished", "enlistment_finished", "sabotage_finished", "raid_finished", "discord_finished", "instigation_finished", "campaign_victory", "scripted_dialogue"]:
			# Story conversations use the newly committed actors and positions.
			continue
		elif kind == "spell_cutin":
			if not map_view.army_motions_settled():
				_execution_day_waiting_settle = true
				_execution_day_index -= 1
				return
			if not map_view.battle_effect_visible(event["anchor"], event.has("building")):
				continue
			_cancel_map_presses()
			if not _tactic_lesson.play_battle_spell(event["animation"]):
				_abort_execution_day(ERR_UNAVAILABLE)
				return
			_tactic_lesson.finished.connect(_continue_execution_day, CONNECT_ONE_SHOT)
			return
		elif kind in ["garrison_tactic_effect", "sabotage_effect", "raid_effect", "tactic_activation"]:
			if not map_view.army_motions_settled():
				_execution_day_waiting_settle = true
				_execution_day_index -= 1
				return
			if kind == "tactic_activation":
				news_panel.flash_location(event["square"])
				map_view.play_tactic_activation(event["animation"])
				continue
			if kind == "garrison_tactic_effect":
				if event.has("unit_values"):
					map_view.show_battle_values(event)
				if event.has("military_status"):
					map_view.play_tactic_status(event)
				map_view.play_tactic_effect(event["animation"])
				continue
			map_view.play_covert_effect(event["animation"])
			if map_view.covert_effect_playing():
				# Wait until the last visible flame finishes, including pauses.
				_execution_siege_remaining = 0.0
				return
		elif kind in ["siege_exchange", "field_exchange"]:
			if not map_view.army_motions_settled():
				_execution_day_waiting_settle = true
				_execution_day_index -= 1
				return
			var playback := map_view.play_attack_animation(event["animation"])
			if playback["error"] != OK:
				_abort_execution_day(playback["error"])
				return
			var target := int(event["building"]) if kind == "siege_exchange" else int(event["defender"])
			map_view.show_engagements([int(event["army"]), target])
			if float(playback["seconds"]) > 0.0:
				_execution_siege_remaining = playback["seconds"]
				return
			if event.has("unit_values"):
				map_view.show_battle_values(event)
		elif kind in ["duel_closeup", "weapon_cinematic"]:
			if not map_view.army_motions_settled():
				_execution_day_waiting_settle = true
				_execution_day_index -= 1
				return
			if kind == "weapon_cinematic":
				_audience_active = true
				var lead_in := await _play_scripted_dialogue(event["lead_in"])
				_audience_active = false
				if lead_in != OK:
					_abort_execution_day(lead_in)
					return
			elif event.has("army"):
				map_view.show_engagements([int(event["army"]), int(event["defender"])])
			_cancel_map_presses()
			var error := _duel_closeup.play(event, map_view._terrain, map_view.state) if kind == "duel_closeup" \
				else _weapon_closeup.play(event["closeup"], map_view._terrain, state.season())
			if error != OK:
				_abort_execution_day(error)
			return
		elif ExecutionMessages.is_silent(event):
			continue
		elif kind in ExecutionMessages.DAILY:
			var result := begin_execution_feedback(event, _execution_day_limit)
			if result != OK and not _execution_day.is_empty():
				_abort_execution_day(result)
			return
		else:
			var show_closeup := event.has("closeup") and GamePreferences.weapon_closeups_enabled() and _execution_actors_visible(event)
			if show_closeup and not map_view.army_motions_settled():
				_execution_day_waiting_settle = true
				_execution_day_index -= 1
				return
			var result := present_execution_event(event, _execution_day_limit)
			if result == OK and event.has("battle_actors"):
				map_view.show_engagements(event["battle_actors"])
			if result == OK and show_closeup:
				_cancel_map_presses()
				result = _weapon_closeup.play(event["closeup"], map_view._terrain, state.season())
			if result != OK:
				_abort_execution_day(result)
				return
			if show_closeup:
				return
	if not _execution_day.is_empty():
		if not map_view.army_motions_settled():
			_execution_day_waiting_settle = true
		elif _execution_day.has("closing"):
			if not _audience_active:
				_complete_captive_ruler_day()
		else:
			_commit_execution_day()


func _complete_captive_ruler_day() -> void:
	_cancel_map_presses()
	_audience_active = true
	var closing: Dictionary = _execution_day["closing"]
	var choices := {}
	var successors := {}
	var result: Dictionary = closing["prompt"]
	while result.has("choice"):
		if result["choice"] == "ruler_successor":
			var successor := await _choose_successor(result)
			if successor["error"] != OK:
				_audience_active = false
				_abort_execution_day(successor["error"])
				return
			successors[result["person"]] = successor["successor"]
		else:
			var response := await _choose_captive_ruler_disposition(result)
			if response["error"] != OK:
				_audience_active = false
				_abort_execution_day(response["error"])
				return
			choices[result["person"]] = response["disposition"]
		var candidate := GameState.from_snapshot(closing["snapshot"])
		result = CampaignDayClass.finish_day_end(candidate, map_view._terrain, closing["next_period"], choices, successors)
	_audience_active = false
	if result["error"] != OK:
		_abort_execution_day(result["error"])
		return
	var completed: GameState = result["state"]
	_execution_day["events"].append_array(result["events"])
	CampaignJournal.archive_reports(completed, _execution_day["events"])
	_execution_day["candidate"] = completed
	_execution_day.erase("closing")
	_continue_execution_day()


func _choose_captive_ruler_disposition(plan: Dictionary) -> Dictionary:
	var campaign: GameState = plan["campaign"]
	var captive: GameState.Person = campaign.persons[plan["person"]]
	map_view.center_on_cell(plan["square"])
	var text := CaptiveDisposition.question(campaign, plan["force"], captive.id)
	if not ordinary_message.open(text, GamePreferences.message_seconds(), ""):
		return {"error": ERR_UNAVAILABLE, "reason": "The captive ruler's notice is unavailable"}
	await ordinary_message.closed
	if captive_ruler_audience == null:
		captive_ruler_audience = OfficerAudience.new()
		add_child(captive_ruler_audience)
		captive_ruler_audience.setup(map_view.font, "res://imported/messages/captive_ruler/", false)
	captive_ruler_audience.open(state, captive)
	var release: bool = await captive_ruler_audience.answered
	return {"error": OK, "disposition": CaptiveDisposition.Choice.RELEASE if release else CaptiveDisposition.Choice.EXECUTE}


func _on_execution_event_finished(error: Error) -> void:
	if _execution_day.is_empty():
		return
	if error != OK:
		_abort_execution_day(error)
	else:
		_continue_execution_day()


func _on_execution_motion_finished(error: Error) -> void:
	if _execution_day.is_empty():
		return
	if error != OK:
		_abort_execution_day(error)
	else:
		_continue_execution_day()


func _commit_execution_day() -> void:
	if state.to_snapshot() != _execution_day["before"]:
		_abort_execution_day(ERR_BUSY)
		return
	var candidate: GameState = _execution_day.get("candidate")
	if candidate == null or GameState.validate_campaign(candidate) == null:
		_abort_execution_day(ERR_INVALID_DATA)
		return
	news_panel.personnel_tasks.show_orders(candidate, state.day)
	var seasonal_transition := false
	if _execution_period_active and candidate.season() != state.season() and candidate.campaign_outcome() == GameState.Outcome.IN_PROGRESS:
		var start := CampaignLoader.scenario_start_date(candidate.scenario_id)
		var elapsed := (candidate.year - start.x) * 360 + (candidate.month - start.y) * 30 + candidate.day - start.z
		seasonal_transition = elapsed >= 10
	state = candidate
	map_view.state = state
	map_view.speech.state = state
	map_view.refresh_armies(true)
	if not seasonal_transition:
		map_view.refresh_season()
	_refresh_ai_buildings(_execution_day.get("ai_events", []))
	var tribal_unlocks := 0
	for event: Dictionary in _execution_day["events"]:
		tribal_unlocks |= int(event.get("tribal_unlock", 0))
		if event["type"] in ["siege_exchange", "building_capture", "construction_site_changed"]:
			map_view.refresh_building(int(event["building"]))
			if event["type"] == "construction_site_changed":
				map_view.set_construction_site_visible(int(event["building"]), true)
		for dependent: int in event.get("dependent_buildings", []):
			map_view.refresh_building(dependent)
		if event["type"] == "sabotage_finished" and event["success"]:
			map_view.refresh_building(int(event["site"]))
		if event["type"] == "penglai":
			for id: int in event["cities"] + event["facilities"]:
				map_view.refresh_building(id)
	if tribal_unlocks != 0:
		var stored := GamePreferences.remember_tribal_unlocks(tribal_unlocks)
		if stored != OK:
			push_warning("Cannot save conquered forces: %s" % error_string(stored))
	map_view.refresh_building_labels()
	force_panel.refresh(state)
	hud.state = state
	if not seasonal_transition:
		hud.refresh_date()
	hud.refresh_cities()
	city_menu.state = state
	news_panel.set_progress(10 if state.period_start_pending else (state.day - 1) % 10, 10)
	var story_events: Array = _execution_day["events"].filter(func(event: Dictionary) -> bool:
		return event["type"] == "scripted_dialogue" and not event.get("during_execution", false))
	_execution_day.clear()
	_execution_reports_before.clear()
	_execution_motions_pending = false
	map_view.set_execution_engagements([])
	if not _execution_period_active or state.period_start_pending:
		map_view.siege_effects.set_execution_ambience(false, _execution_period_active)
	else:
		map_view.refresh_army_sounds()
	var error := await _play_period_opening_events(story_events)
	if seasonal_transition:
		if error == OK:
			await _present_season_change()
		else:
			hud.refresh_date()
			map_view.refresh_season()
	execution_day_finished.emit(error)


func _abort_execution_day(error: Error) -> void:
	_execution_day_error = error
	map_view.siege_effects.set_execution_ambience(false)
	_weapon_closeup.stop()
	_duel_closeup.stop()
	if _tactic_lesson.finished.is_connected(_continue_execution_day):
		_tactic_lesson.finished.disconnect(_continue_execution_day)
	_tactic_lesson.stop()
	map_view.siege_effects.stop(true)
	map_view.stop_covert_effect()
	map_view.stop_tactic_effects()
	map_view.state = state
	map_view.speech.state = state
	for event: Dictionary in _execution_day.get("events", []):
		if event["type"] in ["construction_site_removed", "building_demolished"]:
			map_view.set_construction_site_visible(int(event["building"]), true)
		elif event["type"] == "garrison_tactic_effect" and event.has("building") and event.has("military_status"):
			map_view.refresh_building_status(int(event["building"]))
	_execution_day.clear()
	_execution_day_waiting_settle = false
	_execution_siege_remaining = -1.0
	_execution_day_movements.clear()
	map_view.set_execution_engagements([])
	discard_execution_motions()
	map_view.refresh_building_labels()
	news_panel.restore_reports(_execution_reports_before)
	_execution_reports_before.clear()
	map_view.speech.discard_messages_after(_execution_speech_before)
	execution_day_finished.emit(error)


func save_campaign(path: String, memo := "") -> Error:
	if _campaign_io_busy():
		return ERR_BUSY
	if Autosave.is_slot_path(path, file_menu.autosave_directory):
		return ERR_FILE_BAD_PATH
	var saved := SaveService.save_document(state, path, memo)
	var error: Error = saved["error"]
	if error == OK:
		if OS.has_feature("web"):
			_web_save = JavaScriptBridge.get_interface("san9Saves")
		if _web_save != null:
			_web_save_baseline = saved["baseline"]
		else:
			_document_baseline = saved["baseline"]
	return error


func _poll_save_result() -> void:
	# An autosave may still be writing when the player opens a manual slot.
	# Poll both receipts, but only the manual write updates the document baseline.
	while not _web_autosaves.is_empty() and _web_autosaves[0].status != "pending":
		var receipt: JavaScriptObject = _web_autosaves.pop_front()
		if receipt.status == "failed":
			_autosave_error = ERR_FILE_CANT_WRITE
		if _web_autosaves.is_empty():
			_slots.finish_autosave(_autosave_error == OK)
	if _web_save != null and _web_save.status in ["saved", "failed"]:
		_slots.finish_write()
	if _web_save != null and _web_save.status == "saved":
		if _web_save_baseline != null:
			_document_baseline = _web_save_baseline
		_web_save_baseline = null
		_web_save = null
	var failed: bool = _web_save != null and _web_save.status == "failed"
	if not failed and _autosave_error == OK:
		return
	if _phase_transition.active or _season_transition.active or _campaign_io_busy() or ordinary_message._root.visible or busho_message._root.visible:
		return
	var message := ""
	if failed:
		message = "資料儲存失敗。"
		_web_save_baseline = null
		_web_save = null
	if _autosave_error != OK:
		message += "自動儲存失敗。"
	var error := ERR_FILE_CANT_WRITE if failed else _autosave_error
	_autosave_error = OK
	_report_slot_error(error, message)


func _open_campaign_slots(saving: bool) -> void:
	if _campaign_io_busy() or not _hud_command_available(11003 if saving else 11004):
		return
	_cancel_map_presses()
	city_menu.hide_menu()
	var error := _slots.open(saving, map_view.font, file_menu.autosave_directory)
	if error != OK:
		push_error("Cannot open campaign slots: %s" % error_string(error))
	elif not saving and not _web_autosaves.is_empty():
		# MEMFS already shows the new slot. Wait for IndexedDB before allowing
		# selection, since a rollback can replace it with a different campaign.
		_slots.show_write_pending()


func _on_campaign_slot_chosen(saving: bool, path: String, memo: String) -> void:
	if saving:
		var error := save_campaign(path, memo)
		if error != OK:
			_report_slot_error(error, "資料儲存失敗。")
		elif _web_save != null:
			_slots.show_write_pending()
		return
	if hash(state.to_snapshot()) == _document_baseline:
		_complete_slot_load(path)
	elif turn_confirmation.open_question(AudienceFeedback._render_bytes(AudienceFeedback._source_text(8027), {}, [])):
		_pending_slot_load = path
		_turn_confirmation_active = true


func _complete_slot_load(path: String) -> void:
	var error := restore_campaign(path, true)
	if error != OK:
		_report_slot_error(error, "資料載入失敗。")


func _report_slot_error(error: Error, text: String) -> void:
	push_warning("Campaign slot operation failed: %s" % error_string(error))
	var message := SlotText.encode(text)
	message.append(0)
	ordinary_message.open(message, -1.0, "")


func _write_autosave() -> void:
	var directory := file_menu.autosave_directory
	if directory.is_empty() or not state.is_command_phase():
		return
	var error := SaveService.save_to(state, Autosave.path_for(state, directory))
	if error != OK:
		_autosave_error = error
	elif OS.has_feature("web"):
		_web_autosaves.append(JavaScriptBridge.get_interface("san9Saves"))


func _on_file_requested(command: int, path: String) -> void:
	var opening := command in [FileMenu.OPEN, FileMenu.OPEN_AUTOSAVE]
	var error := restore_campaign(path) if opening else save_campaign(path)
	if error == OK:
		if not opening:
			file_menu.document_path = path
	elif DisplayServer.get_name() != "headless":
		OS.alert(error_string(error), "開啟舊檔" if opening else "儲存檔案")


## Rebuild the screen from a complete save, then let SceneTree replace the
## active scene. A failed read keeps the current screen and campaign intact.
func restore_campaign(path: String, slotted := false) -> Error:
	if _campaign_io_busy():
		return ERR_BUSY
	var tree := get_tree()
	if tree.current_scene != self or scene_file_path.is_empty():
		return ERR_UNCONFIGURED
	var restored := SaveService.load_from(path)
	if restored["error"] != OK:
		return restored["error"]
	var scene := load(scene_file_path) as PackedScene
	if scene == null:
		return ERR_CANT_OPEN
	var replacement := scene.instantiate() as CampaignScreen
	replacement.state = restored["state"]
	replacement.file_menu.autosave_directory = file_menu.autosave_directory
	replacement.file_menu.set_opened_path("" if slotted else path)
	var result := tree.change_scene_to_node(replacement)
	if result != OK:
		replacement.free()
	return result


func _campaign_io_busy(allow_execution := false) -> bool:
	if _ending_layer != null or _context_catalog != null or _map_object_picker.active or _slots.active or _exit_options.active or _companion.active or _strategic_overview.active or _history_window.active or _chronology_window.active or _editor_active() or not _related_catalogs.is_empty():
		return true
	for card: CanvasLayer in _domain_cards.values():
		if card.active:
			return true
	if _glossary.active or _tutorial_help.active or _army_information.active or _army_officers.active or _officer_information.active or _officer_items.active:
		return true
	if not allow_execution and (_execution_motions_pending or _execution_active()):
		return true
	return not is_node_ready() or _command_menu.active or _pk_settings.active or _environment_settings.active or _version_information.active or _information_catalog.active or _treasure_information.active or show_opening_advice or file_menu.is_choosing_file() or force_panel._slide_remaining > 0 or patrol_dialog._root.visible or _turn_confirmation_active or _ending_force_turn != -1 or not _patrol_plan.is_empty() or _sortie_active or transfer_dialog.is_active() or summon_dialog.is_active() or exploration_dialog.is_active() or transport_dialog.is_active() or field_advance_flow.is_active() or reward_dialog.is_active() or advisor_dialog.is_active() or rank_dialog.is_active() or enlistment_dialog.is_active() or discord_dialog.is_active() or support_dialog.is_active() or _garrison_mission_dialog.is_active() or instigation_dialog.is_active() or diplomatic_gift_dialog.is_active() or diplomatic_relief_dialog.is_active() or surrender_dialog.is_active() or corps_dialog.is_active() or treasure_award_dialog.is_active() or treasure_confiscation_dialog.is_active() or prisoner_execution_dialog.is_active() or officer_dismissal_dialog.is_active() or prisoner_request.is_active() or _execution_feedback_active or _audience_active or _prisoner_reply_active


func _execution_hud_visible() -> bool:
	return news_panel._root.visible and news_panel._slide_direction <= 0


func _refresh_hud_controls() -> void:
	var execution := _execution_hud_visible()
	var command_phase := not _options.has("hud-initial") and state.player_force >= 0 and state.is_command_phase() \
		and not _execution_active() and not execution and _ending_force_turn < 0 \
		and force_panel._slide_remaining == 0 and not show_opening_advice
	var can_proceed := command_phase and not _turn_advance_blocked()
	var proceed: TextureButton = force_panel._buttons.get(1007)
	if proceed != null and proceed.disabled == can_proceed:
		if not can_proceed:
			proceed.cancel_pointer_press()
		proceed.disabled = not can_proceed
	hud.set_button_enabled(1000, command_phase)
	hud.set_button_enabled(1001, command_phase or execution)
	hud.set_button_enabled(1002, command_phase)


func _open_hud_command_menu(button: int) -> void:
	if button == MainHud.BOUNDARY_BUTTON:
		var visible_on_map := not GamePreferences.map_boundaries_visible()
		map_view.set_boundaries_visible(visible_on_map)
		hud.set_boundaries_selected(visible_on_map)
		var saved := GamePreferences.set_map_boundaries_visible(visible_on_map)
		if saved != OK:
			push_error("Cannot save the map boundary preference: %s" % error_string(saved))
		return
	var execution := _execution_hud_visible()
	if (execution and button != 1001) or _campaign_io_busy(execution):
		return
	city_menu.hide_menu()
	_cancel_map_presses()
	var error := _command_menu.open(button, state.head_mode in [2, 9], execution)
	if error != OK:
		push_error("Cannot open campaign menu: %s" % error_string(error))


func _open_strategic_overview() -> void:
	if _campaign_io_busy() or _player_orders_locked():
		return
	city_menu.hide_menu()
	var center := map_view.camera.position + get_viewport().get_visible_rect().size / 2.0
	center.x -= map_view.geometry.pixel_size.x / 2
	var error := _strategic_overview.open(state, center)
	if error == OK:
		_cancel_map_presses()
		map_view.set_process(false)
	else:
		push_error("Cannot open strategic overview: %s" % error_string(error))


func _close_strategic_overview() -> void:
	_strategic_overview.close()
	map_view.set_process(true)


func _hud_command_available(command: int) -> bool:
	if command == CommandMenu.CONTEXT_PROCEED:
		return (state.player_force >= 0 and not _turn_picker_active() and not _player_orders_locked()) or news_panel._execution_paused
	if command == CommandMenu.EDIT_CORPS:
		return WorldEdit.available(state)
	if command == CommandMenu.EDIT_OFFICERS:
		return WorldEdit.available(state) and WorldEdit.has_officer_candidate(state)
	if CommandMenu.BUILDING_EDITORS.has(command):
		return WorldEdit.available(state) and WorldEdit.has_building_candidate(state, CommandMenu.BUILDING_EDITORS[command])
	if command in [11003, 11004, 11029]:
		return state.player_force >= 0 and (command == 11029 or state.is_command_phase())
	return command in [11005, 11006, 11007, 11012, 11020, 11021, 11022, 11023, 11024, 11025, 11026, 11027, 11028, 11035, 11036, 11038, CommandMenu.COMPANION_SETTINGS]


func _on_hud_command_selected(command: int) -> void:
	if command in range(11040, 11054):
		_show_map_context_information(command)
		return
	if CommandMenu.BUILDING_EDITORS.has(command):
		var error := _building_editor.open(state, CommandMenu.BUILDING_EDITORS[command])
		if error != OK:
			push_error("Cannot open the building editor: %s" % error_string(error))
		return
	match command:
		CommandMenu.CONTEXT_PROCEED:
			if state.is_command_phase():
				_on_force_panel_command(1007)
			else:
				_toggle_execution_pause()
		11003: file_menu.request_save()
		11004: file_menu.request_open()
		11005: _open_environment_settings()
		11006: _confirm_main_menu()
		11007: _open_exit_options()
		11012: _open_pk_settings()
		CommandMenu.EDIT_OFFICERS:
			var error := _officer_editor.open(state)
			if error != OK:
				push_error("Cannot open the officer editor: %s" % error_string(error))
		CommandMenu.EDIT_CORPS:
			var error := _corps_resource_editor.open(state)
			if error != OK:
				push_error("Cannot open the military district resource editor: %s" % error_string(error))
		CommandMenu.COMPANION_SETTINGS: _open_companion_settings()
		11020:
			var error := _information_catalog.open(state)
			if error != OK:
				push_error("Cannot open title information: %s" % error_string(error))
		11021:
			var ids: Array[int] = []
			for person: GameState.Person in state.persons.values():
				if person.status in range(6) and (state.building(person.location) != null or state.armies.has(person.location)):
					ids.append(person.id)
			ids.sort_custom(func(a: int, b: int) -> bool: return state.persons[a].name_sort_key < state.persons[b].name_sort_key)
			var error := _information_catalog.open_officers(state, ids)
			if error != OK:
				push_error("Cannot open officer catalog: %s" % error_string(error))
		11024:
			var error := _information_catalog.open_armies(state)
			if error != OK:
				push_error("Cannot open army catalog: %s" % error_string(error))
		11022, 11023, 11025, 11026:
			var kind: StringName = {11022: &"city", 11023: &"realm", 11025: &"corps", 11026: &"area"}[command]
			var error := _information_catalog.open_domain(state, kind)
			if error != OK:
				push_error("Cannot open %s catalog: %s" % [kind, error_string(error)])
		11027:
			var error := _information_catalog.open_treasures(state)
			if error != OK:
				push_error("Cannot open treasure catalog: %s" % error_string(error))
		11028:
			var error := _history_window.open_progress(state.progress_log, GamePreferences.value(GamePreferences.Setting.REPORT))
			if error != OK:
				push_error("Cannot open progress history: %s" % error_string(error))
		11029:
			var error := _chronology_window.open_chronology(state)
			if error != OK:
				push_error("Cannot open campaign chronology: %s" % error_string(error))
		11035, 11036:
			var help := _tutorial_help if command == 11035 else _glossary
			var error := help.open()
			if error != OK:
				push_error("Cannot open campaign help: %s" % error_string(error))
		11038:
			var error := _version_information.open()
			if error != OK:
				push_error("Cannot open version information: %s" % error_string(error))


func _editor_active() -> bool:
	return _corps_resource_editor.active or _building_editor.active or _officer_editor.active


func _on_buildings_edited(ids: Array[int]) -> void:
	for id in ids:
		map_view.refresh_building(id)
	map_view.refresh_building_labels()
	force_panel.refresh(state)


func _on_companion_city_changed(id: int, coverage_changed: bool) -> void:
	if coverage_changed:
		GarrisonCoverage.refresh(state, map_view._terrain)
	_on_buildings_edited([id])


func _on_companion_cities_configured(ids: Array[int]) -> void:
	GarrisonCoverage.refresh(state, map_view._terrain)
	_on_buildings_edited(ids)


func _open_exit_options() -> void:
	if _execution_hud_visible() or state.player_force < 0 or state.head_mode in [2, 9]:
		_choose_exit_option(ExitOptions.Choice.QUIT)
		return
	var error := _exit_options.open(_exit_text(0x1f5c), _exit_text(0x1f5d))
	if error != OK:
		push_error("Cannot open the original exit choices: %s" % error_string(error))


func _choose_exit_option(choice: int) -> void:
	if choice == ExitOptions.Choice.CANCEL:
		return
	var unchanged := hash(state.to_snapshot()) == _document_baseline
	var message := 0x1f60 if choice == ExitOptions.Choice.QUIT else 0x1f62
	if turn_confirmation.open_question(_exit_text(message if unchanged else message - 1)):
		_exit_confirmation = choice
		_turn_confirmation_active = true


func _exit_text(message: int) -> PackedByteArray:
	var force: GameState.Force = state.forces.get(state.player_force)
	var name := AudienceFeedback._person_name(AudienceFeedback._officer_name(state.persons[force.ruler])) if force != null else PackedByteArray()
	return AudienceFeedback._render_bytes(AudienceFeedback._source_text(message), {0x01da: name}, [])


func _begin_observing() -> void:
	var entry_error := OK
	if state.is_command_phase() and not news_panel._root.visible:
		entry_error = await _present_execution_entry()
	var result := begin_execution_period(GamePreferences.value(GamePreferences.Setting.REPORT)) if entry_error == OK else {"error": entry_error}
	if result["error"] != OK:
		_show_execution_paused(true)
		push_warning("Cannot advance the observed campaign: %s" % str(result))


func _show_treasure_information(id: int, ordered: Array[int]) -> void:
	var error := _treasure_information.open(state, id, ordered)
	if error != OK:
		push_error("Cannot open treasure information: %s" % error_string(error))


func _show_army_information(id: int, ordered: Array[int]) -> void:
	var error := _army_information.open(state, id, ordered)
	if error != OK:
		push_error("Cannot open army information: %s" % error_string(error))


func _show_domain_information(kind: StringName, id: int, ordered: Array[int], source: CanvasLayer) -> void:
	var card: CanvasLayer = _domain_cards[kind]
	var error: Error = card.open(state, kind, id, ordered, map_view)
	if error != OK:
		push_error("Cannot open %s information: %s" % [kind, error_string(error)])
		return
	source._root.hide()
	card.closed.connect(source._root.show, CONNECT_ONE_SHOT)


func _show_court_ruler(id: int, source: CanvasLayer) -> void:
	var ids: Array[int] = [id]
	_show_officer_information(id, ids, source)


func _open_related_information(kind: StringName, ids: Array[int], parent: CanvasLayer) -> void:
	var catalog := InformationCatalog.new()
	add_child(catalog)
	catalog.setup(map_view.font)
	var error: Error
	match kind:
		&"city", &"area", &"corps":
			catalog.domain_selected.connect(_show_domain_information.bind(catalog))
			error = catalog.open_domain(state, kind, ids)
		&"army":
			catalog.army_selected.connect(_show_army_information)
			error = catalog.open_armies(state, ids)
		&"officer":
			catalog.officer_selected.connect(_show_officer_information.bind(catalog))
			error = catalog.open_officers(state, ids)
	if error != OK or not catalog.active:
		catalog.queue_free()
		if error != OK:
			push_error("Cannot open related information: %s" % error_string(error))
		return
	parent._root.hide()
	_related_catalogs.append(catalog)
	catalog.closed.connect(func() -> void:
		_related_catalogs.erase(catalog)
		catalog.queue_free()
		parent._root.show())


func _show_army_officers(ids: Array[int]) -> void:
	var error := _army_officers.open_officers(state, ids)
	if error != OK:
		push_error("Cannot open army officers: %s" % error_string(error))


func _show_officer_information(id: int, ordered: Array[int], catalog: CanvasLayer) -> void:
	var error := _officer_information.open(state, id, ordered)
	if error != OK:
		push_error("Cannot open officer information: %s" % error_string(error))
		return
	_officer_catalog_source = catalog
	_officer_catalog_source._root.hide()


func _return_to_officer_catalog() -> void:
	_officer_catalog_source._root.show()
	_officer_catalog_source = null


func _show_officer_treasures(ids: Array[int]) -> void:
	var error := _officer_items.open_treasures(state, ids)
	if error != OK:
		push_error("Cannot open officer treasures: %s" % error_string(error))
		return
	_officer_information._root.hide()


func _show_officer_treasure_detail(id: int, ordered: Array[int]) -> void:
	_show_treasure_information(id, ordered)
	if _treasure_information.active:
		_treasure_information.layer = 45
		_officer_items._root.hide()


func _return_to_item_catalog() -> void:
	if _treasure_information.layer == 45:
		_treasure_information.layer = 41
		_officer_items._root.show()


func _confirm_main_menu() -> void:
	var message := 0x206a if hash(state.to_snapshot()) == _document_baseline else 0x1f58
	var text := _command_menu.message(message)
	if turn_confirmation.open_question(text):
		_cancel_map_presses()
		_turn_confirmation_active = true
		_returning_to_main_menu = true
	else:
		push_error("Main menu confirmation could not be displayed")


func _open_pk_settings() -> void:
	if _campaign_io_busy():
		return
	_cancel_map_presses()
	city_menu.hide_menu()
	var choices: Array[int] = [int(GamePreferences.weapon_closeups_enabled()), int(state.show_other_force_orders),
		int(state.show_other_force_tactics), int(state.battle_deaths_enabled)]
	var error := _pk_settings.open(choices, 3 if state.head_mode == 9 else -1)
	if error != OK:
		OS.alert(error_string(error), "ＰＫ設定")


func _open_companion_settings() -> void:
	if _campaign_io_busy():
		return
	_cancel_map_presses()
	city_menu.hide_menu()
	var editable := state if state.is_command_phase() and state.player_force >= 0 and not _player_orders_locked() else null
	_companion.show_settings(editable, _edit_companion_parameter)


func _open_companion_officers() -> void:
	var error := _officer_editor.open(state, "", {}, true)
	if error != OK:
		push_error("Cannot open the Companion officer configuration: %s" % error_string(error))
		_open_companion_settings()


func _edit_companion_parameter(parameter: String, index := -1) -> void:
	if _campaign_io_busy() or _player_orders_locked():
		return
	city_menu.hide_menu()
	if _training_parameter == null:
		var dialog := NumberDialog.new()
		add_child(dialog)
		dialog.setup(map_view.font)
		_training_parameter = dialog
	var minimum := 0
	var maximum: int
	var current: int
	var fog_parameter := parameter in CompanionSettings.VISION_LABELS
	var tactic_coefficient := parameter == "tactic_coefficient"
	var tactic_parameter := parameter in CompanionSettings.TACTIC_FIELDS
	var formation_parameter := parameter in CompanionSettings.FORMATION_FIELDS
	var city_cap := parameter in CompanionSettings.CITY_CAPS
	var ai_parameter := parameter in CompanionSettings.COALITION_VALUES or parameter == "companion_ai_disorder"
	var battle_parameter := parameter in CompanionSettings.BATTLE_VALUES
	var economy_parameter := parameter in ["no_office_wage", "siege_decay"]
	if tactic_coefficient:
		minimum = GameState.TACTIC_ALLOCATION_MIN
		maximum = GameState.TACTIC_ALLOCATION_MAX
		current = state.companion_tactic_allocation[index]
	elif tactic_parameter:
		maximum = GameState.TACTIC_PARAMETER_LIMITS[parameter]
		current = TacticDefinitions.new(state.scenario_id).tactic_parameter(state, index, parameter)
	elif formation_parameter:
		var bounds: Vector2i = GameState.FORMATION_PARAMETER_BOUNDS[parameter]
		minimum = bounds.x
		maximum = bounds.y
		current = TacticDefinitions.new(state.scenario_id, state).formation_parameter(index, parameter)
	elif city_cap:
		var units: Vector3i = WorldEdit.COMPANION_CITY_CAPS[parameter]
		minimum = units.x
		maximum = units.y
		current = int(state.cities[index].get(parameter)) / units.z
		if parameter == "attack_day_limit" and current == 0:
			current = WorldEdit.COMPANION_ATTACK_DAYS[index]
	elif ai_parameter:
		var periods := parameter == "companion_coalition_periods"
		minimum = 18 if periods else 0
		maximum = 126 if periods else 10
		current = state.get(parameter)
	elif battle_parameter:
		var bounds: Vector2i = GameState.COMPANION_BATTLE_BOUNDS[parameter]
		minimum = bounds.x
		maximum = bounds.y
		current = state.companion_battle[parameter]
	elif fog_parameter:
		var bounds: Vector2i = GameState.COMPANION_FOG_RANGES[parameter]
		minimum = bounds.x
		maximum = bounds.y
		current = state.companion_fog[parameter]
	elif economy_parameter:
		minimum = 1 if parameter == "no_office_wage" else 0
		maximum = 10
		current = state.companion_economy[parameter]
	else:
		match parameter:
			"ability":
				maximum = 10
				current = state.ranker_ability_reduction
			"male_cutoff":
				maximum = 100
				current = state.ranker_male_cutoff
			"experience_limit":
				minimum = 1200
				maximum = 3000
				current = state.companion_experience_limit if state.companion_experience_limit > 0 else GameState.COMPANION_EXPERIENCE_DEFAULT
			"affinity_coefficient":
				maximum = 10
				current = state.companion_affinity_coefficient
			"year_offset":
				maximum = GameState.COMPANION_YEAR_OFFSET_MAX
				minimum = -maximum
				current = state.companion_year_offset
			_:
				var thresholds: Array = state.companion_economy[parameter]
				minimum = 1 if index == 0 else int(thresholds[index - 1])
				maximum = 123 if index == 2 else int(thresholds[index + 1])
				current = int(thresholds[index])
	var captions := {"ability": "a470a74cafe0a44fab59bcc6", "male_cutoff": "a86ba9caa750a977aaf9c265",
		"money": "b8eaaaf7a4c0b96ac249", "food": "a74cc2b3a4c0b96ac249", "conscription": "a74ca7d0a4c0b96ac249",
		"experience_limit": CompanionSettings.EXPERIENCE_LIMIT, "affinity_coefficient": CompanionSettings.COMPATIBILITY_ADAPTATION,
		"year_offset": CompanionSettings.YEAR_OFFSET}
	if tactic_coefficient:
		captions[parameter] = CompanionSettings.tactic_size_label(index)
	elif tactic_parameter:
		captions[parameter] = CompanionSettings.TACTIC_FIELDS[parameter]
	elif formation_parameter:
		captions[parameter] = CompanionSettings.FORMATION_FIELDS[parameter]
	elif city_cap:
		captions[parameter] = CompanionSettings.CITY_CAPS[parameter]
	elif ai_parameter:
		captions[parameter] = CompanionSettings.COALITION_VALUES.get(parameter, CompanionSettings.DISORDER_LABEL)
	elif battle_parameter:
		captions[parameter] = CompanionSettings.BATTLE_VALUES[parameter]
	elif economy_parameter:
		captions[parameter] = CompanionSettings.NO_OFFICE_WAGE if parameter == "no_office_wage" else CompanionSettings.SIEGE_DECAY
	var title := String(CompanionSettings.VISION_LABELS[parameter] if fog_parameter else captions[parameter]).hex_decode()
	_audience_active = true
	_training_parameter.open(minimum, maximum, current, title)
	var answer: Array = await _training_parameter.closed
	_audience_active = false
	if not answer[0]:
		return
	if tactic_coefficient:
		state.companion_tactic_allocation[index] = answer[1]
		return
	if tactic_parameter or formation_parameter:
		var parameters := state.companion_formation_parameters if formation_parameter else state.companion_tactic_parameters
		var id := str(index)
		if not parameters.has(id):
			parameters[id] = {}
		parameters[id][parameter] = answer[1]
		return
	if city_cap:
		var units: Vector3i = WorldEdit.COMPANION_CITY_CAPS[parameter]
		WorldEdit.set_companion_city_cap(state.cities[index], parameter, int(answer[1]) * units.z)
		_on_companion_city_changed(index, false)
		return
	if ai_parameter:
		state.set(parameter, answer[1])
		return
	if battle_parameter:
		state.companion_battle[parameter] = answer[1]
		return
	if fog_parameter:
		state.companion_fog[parameter] = answer[1]
		return
	if economy_parameter:
		state.companion_economy[parameter] = answer[1]
		return
	match parameter:
		"ability": state.ranker_ability_reduction = answer[1]
		"male_cutoff": state.ranker_male_cutoff = answer[1]
		"experience_limit": state.companion_experience_limit = answer[1]
		"affinity_coefficient": state.companion_affinity_coefficient = answer[1]
		"year_offset":
			state.companion_year_offset = answer[1]
			hud.refresh_date()
		_: state.companion_economy[parameter][index] = answer[1]


func _apply_pk_settings(choices: Array[int]) -> void:
	state.show_other_force_orders = bool(choices[1])
	state.show_other_force_tactics = bool(choices[2])
	state.battle_deaths_enabled = bool(choices[3])
	GamePreferences.set_weapon_closeups(bool(choices[0]))
	var error := GamePreferences.save_profile()
	if error != OK:
		OS.alert(error_string(error), "ＰＫ設定")


func _open_environment_settings() -> void:
	var choices: Array[int] = []
	for setting: GamePreferences.Setting in GamePreferences.Setting.values():
		choices.append(GamePreferences.value(setting))
	var error := _environment_settings.open(choices)
	if error != OK:
		OS.alert(error_string(error), "設定環境")


func _apply_environment_settings(choices: Array[int]) -> void:
	for setting: GamePreferences.Setting in GamePreferences.Setting.values():
		GamePreferences.change(setting, choices[setting])
	var error := GamePreferences.save_profile()
	if error != OK:
		OS.alert(error_string(error), "設定環境")


func _capture(path: String) -> void:
	for frame in 5:
		await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(path)
	get_tree().quit()


static func _parse_options() -> Dictionary:
	var args := OS.get_cmdline_user_args()
	var result := {}
	for i in range(0, args.size() - 1):
		if args[i].begins_with("--"):
			result[args[i].trim_prefix("--")] = args[i + 1]
	return result
