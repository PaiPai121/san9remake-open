extends RefCounted
## Original presentation settings shared by the title and all campaigns.

enum Setting { MESSAGE_SPEED, REPORT, MUSIC, EFFECTS }

const MUSIC_BUS := &"Music"
const EFFECTS_BUS := &"Effects"
const PROFILE := "user://original-settings.cfg"
const KEYS := ["MessageSpeed", "GameReport", "PlayBGM", "PlaySound"]
const AUDIO_BUSES := {Setting.MUSIC: MUSIC_BUS, Setting.EFFECTS: EFFECTS_BUS}
const MESSAGE_SECONDS := [2.0, 4.0, -1.0]
const WEAPON_CLOSEUP := 1 << 16
const DEFAULT_FLAGS := 0x0b
const TRIBAL_UNLOCKS := 0x7c
const COMPANION_CONFIG_KEYS := {"cities": "City", "formations": "Formation", "tactics": "Tactic", "officers": "Officer", "general": "General"}

static var _profile: ConfigFile
static var _path: String
static var _dirty := false


static func initialize() -> void:
	if _profile != null:
		return
	var error := load_profile(PROFILE)
	if error != OK:
		push_warning("Cannot load game settings: %s" % error_string(error))
		load_profile("")


static func load_profile(path: String) -> Error:
	var profile := ConfigFile.new()
	if not path.is_empty() and FileAccess.file_exists(path):
		var error := profile.load(path)
		if error != OK:
			return error
	_profile = profile
	_path = path
	_dirty = false
	for setting: Setting in AUDIO_BUSES:
		_apply_audio(setting)
	return OK


static func value(setting: Setting) -> int:
	initialize()
	var stored: Variant = _profile.get_value("Configs", KEYS[setting], 1)
	if not stored is int:
		return 1
	if setting in AUDIO_BUSES:
		return int(stored != 0)
	return stored if stored in [0, 1, 2] else 1


static func change(setting: Setting, raw: int) -> void:
	if raw == value(setting):
		return
	_profile.set_value("Configs", KEYS[setting], raw)
	_dirty = true
	if setting in AUDIO_BUSES:
		_apply_audio(setting)


static func _apply_audio(setting: Setting) -> void:
	AudioServer.set_bus_mute(AudioServer.get_bus_index(AUDIO_BUSES[setting]), value(setting) == 0)


static func message_seconds() -> float:
	return MESSAGE_SECONDS[value(Setting.MESSAGE_SPEED)]


static func uses_user_profile() -> bool:
	initialize()
	return _path == PROFILE


static func save_slot_page() -> int:
	initialize()
	var page: Variant = _profile.get_value("Configs", "SvLdPage", 0)
	return page if page is int and page in range(8) else 0


static func remember_save_slot_page(page: int) -> void:
	initialize()
	_profile.set_value("Configs", "SvLdPage", page)
	_dirty = true
	var error := save_profile()
	if error != OK:
		push_warning("Cannot remember the save/load page: %s" % error_string(error))


static func map_boundaries_visible() -> bool:
	initialize()
	return _profile.get_value("Map", "Boundaries", false) == true


static func force_panel_tab() -> int:
	initialize()
	var tab: Variant = _profile.get_value("Map", "ForcePanelTab", 0)
	return tab if tab is int and tab in [0, 1, 2] else 0


static func remember_force_panel_tab(tab: int) -> void:
	_profile.set_value("Map", "ForcePanelTab", tab)
	_dirty = true
	var error := save_profile()
	if error != OK:
		push_warning("Cannot remember the force panel tab: %s" % error_string(error))


static func trial_routes() -> int:
	initialize()
	return int(_profile.get_value("Trials", "UnlockedRoutes", 0))


static func completed_trial_stories() -> int:
	initialize()
	return int(_profile.get_value("Trials", "CompletedStories", 0))


static func unlock_trial_route(branch: int) -> Error:
	var unlocked := trial_routes()
	_profile.set_value("Trials", "UnlockedRoutes", unlocked | (1 << branch))
	_dirty = true
	return save_profile()


static func complete_trial_story(story: int) -> Error:
	var completed := completed_trial_stories()
	_profile.set_value("Trials", "CompletedStories", completed | (1 << story))
	if story == 0 and xuzhou_mirror_seen() and yuan_shu_jade_seen() and lu_bu_bronze_bird_seen():
		for relic: String in ["XuzhouMirrorSeen", "YuanShuJadeSeen", "BronzeBirdSeen"]:
			_profile.erase_section_key("Trials", relic)
	if story == 1 and red_cliffs_censer_seen() and hefei_lamp_seen() and xiangyang_jade_seen():
		for relic: String in ["RedCliffsCenserSeen", "HefeiLampSeen", "XiangyangJadeSeen"]:
			_profile.erase_section_key("Trials", relic)
	if story == 2 and shu_abacus_seen() and shu_ox_lamp_seen() and shu_beast_inkstone_seen():
		for relic: String in ["ShuAbacusSeen", "ShuOxLampSeen", "ShuBeastInkstoneSeen"]:
			_profile.erase_section_key("Trials", relic)
	if story == 3 and lu_bu_relics() == 7:
		_profile.erase_section_key("Trials", "LuBuRelics")
	_dirty = true
	return save_profile()


static func xuzhou_mirror_seen() -> bool:
	initialize()
	return _profile.get_value("Trials", "XuzhouMirrorSeen", false) == true


static func remember_xuzhou_mirror() -> Error:
	initialize()
	_profile.set_value("Trials", "XuzhouMirrorSeen", true)
	_dirty = true
	return save_profile()


static func yuan_shu_jade_seen() -> bool:
	initialize()
	return _profile.get_value("Trials", "YuanShuJadeSeen", false) == true


static func remember_yuan_shu_jade() -> Error:
	initialize()
	_profile.set_value("Trials", "YuanShuJadeSeen", true)
	_dirty = true
	return save_profile()


static func lu_bu_bronze_bird_seen() -> bool:
	initialize()
	return _profile.get_value("Trials", "BronzeBirdSeen", false) == true


static func remember_lu_bu_bronze_bird() -> Error:
	initialize()
	_profile.set_value("Trials", "BronzeBirdSeen", true)
	_dirty = true
	return save_profile()


static func red_cliffs_censer_seen() -> bool:
	initialize()
	return _profile.get_value("Trials", "RedCliffsCenserSeen", false) == true


static func remember_red_cliffs_censer() -> Error:
	initialize()
	_profile.set_value("Trials", "RedCliffsCenserSeen", true)
	_dirty = true
	return save_profile()


static func hefei_lamp_seen() -> bool:
	initialize()
	return _profile.get_value("Trials", "HefeiLampSeen", false) == true


static func remember_hefei_lamp() -> Error:
	initialize()
	_profile.set_value("Trials", "HefeiLampSeen", true)
	_dirty = true
	return save_profile()


static func xiangyang_jade_seen() -> bool:
	initialize()
	return _profile.get_value("Trials", "XiangyangJadeSeen", false) == true


static func remember_xiangyang_jade() -> Error:
	initialize()
	_profile.set_value("Trials", "XiangyangJadeSeen", true)
	_dirty = true
	return save_profile()


static func shu_abacus_seen() -> bool:
	initialize()
	return _profile.get_value("Trials", "ShuAbacusSeen", false) == true


static func remember_shu_abacus() -> Error:
	initialize()
	_profile.set_value("Trials", "ShuAbacusSeen", true)
	_dirty = true
	return save_profile()


static func shu_ox_lamp_seen() -> bool:
	initialize()
	return _profile.get_value("Trials", "ShuOxLampSeen", false) == true


static func remember_shu_ox_lamp() -> Error:
	initialize()
	_profile.set_value("Trials", "ShuOxLampSeen", true)
	_dirty = true
	return save_profile()


static func shu_beast_inkstone_seen() -> bool:
	initialize()
	return _profile.get_value("Trials", "ShuBeastInkstoneSeen", false) == true


static func remember_shu_beast_inkstone() -> Error:
	initialize()
	_profile.set_value("Trials", "ShuBeastInkstoneSeen", true)
	_dirty = true
	return save_profile()


static func lu_bu_relics() -> int:
	initialize()
	return int(_profile.get_value("Trials", "LuBuRelics", 0))


static func remember_lu_bu_relic(relic: int) -> Error:
	_profile.set_value("Trials", "LuBuRelics", lu_bu_relics() | relic)
	_dirty = true
	return save_profile()


static func set_map_boundaries_visible(visible_on_map: bool) -> Error:
	initialize()
	_profile.set_value("Map", "Boundaries", visible_on_map)
	_dirty = true
	return save_profile()


static func catalog_map_preferred(kind: StringName) -> bool:
	initialize()
	return _profile.get_value("Map", "RealmCatalog" if kind == &"realm" else "CityCatalog", false) == true


static func set_catalog_map_preferred(kind: StringName, map_preferred: bool) -> Error:
	initialize()
	_profile.set_value("Map", "RealmCatalog" if kind == &"realm" else "CityCatalog", map_preferred)
	return save_profile()


static func companion_shortcuts_enabled() -> bool:
	initialize()
	return _profile.get_value("Companion", "Shortcuts", false) == true


static func set_companion_shortcuts(enabled: bool) -> Error:
	initialize()
	_profile.set_value("Companion", "Shortcuts", enabled)
	_dirty = true
	return save_profile()


static func companion_multi_exploration_enabled() -> bool:
	initialize()
	return _profile.get_value("Companion", "MultiExploration", false) == true


static func toggle_companion_multi_exploration() -> Error:
	initialize()
	_profile.set_value("Companion", "MultiExploration", not companion_multi_exploration_enabled())
	_dirty = true
	return save_profile()


static func companion_batch_enlistment_enabled() -> bool:
	initialize()
	return _profile.get_value("Companion", "BatchEnlistment", false) == true


static func toggle_companion_batch_enlistment() -> Error:
	initialize()
	_profile.set_value("Companion", "BatchEnlistment", not companion_batch_enlistment_enabled())
	_dirty = true
	return save_profile()


static func companion_batch_tactics_enabled() -> bool:
	initialize()
	return _profile.get_value("Companion", "BatchTactics", false) == true


static func toggle_companion_batch_tactics() -> Error:
	initialize()
	_profile.set_value("Companion", "BatchTactics", not companion_batch_tactics_enabled())
	_dirty = true
	return save_profile()


static func companion_full_map_picker_enabled() -> bool:
	initialize()
	return _profile.get_value("Companion", "FullMapPicker", false) == true


static func toggle_companion_full_map_picker() -> Error:
	initialize()
	_profile.set_value("Companion", "FullMapPicker", not companion_full_map_picker_enabled())
	_dirty = true
	return save_profile()


static func companion_formation_tactics_enabled() -> bool:
	initialize()
	return _profile.get_value("Companion", "FormationTactics", false) == true


static func toggle_companion_formation_tactics() -> Error:
	initialize()
	_profile.set_value("Companion", "FormationTactics", not companion_formation_tactics_enabled())
	_dirty = true
	return save_profile()


static func companion_config(kind: String) -> String:
	initialize()
	return str(_profile.get_value("Companion", COMPANION_CONFIG_KEYS[kind] + "Config", ""))


static func companion_config_auto_apply(kind: String) -> bool:
	initialize()
	return _profile.get_value("Companion", COMPANION_CONFIG_KEYS[kind] + "AutoApply", false) == true


static func set_companion_config(kind: String, text: String, auto_apply: bool) -> Error:
	var prior_text := companion_config(kind)
	var prior_auto := companion_config_auto_apply(kind)
	var prefix: String = COMPANION_CONFIG_KEYS[kind]
	var was_dirty := _dirty
	_profile.set_value("Companion", prefix + "Config", text)
	_profile.set_value("Companion", prefix + "AutoApply", auto_apply)
	_dirty = true
	var error := save_profile()
	if error != OK:
		_profile.set_value("Companion", prefix + "Config", prior_text)
		_profile.set_value("Companion", prefix + "AutoApply", prior_auto)
		_dirty = was_dirty
	return error


static func movies_enabled() -> bool:
	if OS.has_feature("web") and JavaScriptBridge.get_interface("san9Movies") == null:
		return false
	initialize()
	return int(_profile.get_value("Configs", "PlayMovie", 1)) != 0


static func movie_seen(movie: int) -> bool:
	return movie in range(2, 18) and (_movie_flags() & (1 << (movie - 2))) != 0


static func mark_movie_seen(movie: int) -> void:
	if movie in range(2, 18) and not movie_seen(movie):
		_profile.set_value("Configs", "ArtData", _movie_flags() | (1 << (movie - 2)))
		_dirty = true


static func hidden_scenarios_unlocked() -> bool:
	initialize()
	return _profile.get_value("Configs", "CampaignCleared", movie_seen(3)) == true


static func mark_campaign_cleared() -> void:
	initialize()
	_profile.set_value("Configs", "CampaignCleared", true)
	_dirty = true


static func tribal_unlocks() -> int:
	initialize()
	return int(_profile.get_value("Configs", "FlagData", 0)) & TRIBAL_UNLOCKS


static func remember_tribal_unlocks(mask: int) -> Error:
	initialize()
	var flags := int(_profile.get_value("Configs", "FlagData", 0))
	var updated := flags | (mask & TRIBAL_UNLOCKS)
	if updated != flags:
		_profile.set_value("Configs", "FlagData", updated)
		_dirty = true
	return save_profile()


static func _movie_flags() -> int:
	initialize()
	return int(_profile.get_value("Configs", "ArtData", 0))


static func weapon_closeups_enabled() -> bool:
	return (_system_flags() & WEAPON_CLOSEUP) != 0


static func set_weapon_closeups(enabled: bool) -> void:
	var flags := _system_flags()
	var changed := (flags | WEAPON_CLOSEUP) if enabled else (flags & ~WEAPON_CLOSEUP)
	if changed != flags:
		_profile.set_value("SystemConfigs", "FlagData", changed)
		_dirty = true


static func _system_flags() -> int:
	initialize()
	return int(_profile.get_value("SystemConfigs", "FlagData", DEFAULT_FLAGS))


static func save_profile() -> Error:
	if not _dirty or _path.is_empty():
		return OK
	var error := _profile.save(_path)
	if error == OK:
		_dirty = false
	return error
