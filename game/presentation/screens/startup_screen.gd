extends Control
## The original title, main menu and scenario browser on the game's logical canvas.

enum Page { TITLE, MAIN, SCENARIOS, CONFIGURATION, FORCE_MAP, FORCE_LIST, OPTIONS, ADVANCED, BATTLE_SETTINGS, CONFIRMATION, MOVIE, MUSIC_GALLERY, MOVIE_GALLERY, TITLE_MOVIES, OFFICER_EDITOR, OFFICER_REGISTRY, NEW_FORCES, TUTORIALS, TRIAL_STORIES, TRIAL_STAGES }

const CampaignButton := preload("res://presentation/hud/campaign_button.gd")
const WindowPlayback := preload("res://presentation/desktop_window.gd")
const StartupBackdrop := preload("res://presentation/screens/startup_backdrop.gd")
const ASSETS := "res://imported/startup/"
const CampaignScene := preload("res://scenes/campaign.tscn")
const Save := preload("res://core/save/campaign_save.gd")
const FileMenu := preload("res://presentation/menu/campaign_file_menu.gd")
const CampaignSlots := preload("res://presentation/menu/campaign_slots.gd")
const SlotText := preload("res://core/data/original_text_encoding.gd")
const LoadMessage := preload("res://presentation/menu/ordinary_message.gd")
const CompanionSettings := preload("res://presentation/menu/companion_settings.gd")
const GeneralConfig := preload("res://core/data/companion_general_config.gd")
const CityConfig := preload("res://core/data/companion_city_config.gd")
const CombatConfig := preload("res://core/data/companion_combat_config.gd")
const OfficerConfig := preload("res://core/data/companion_officer_config.gd")
const ForceSetupMap := preload("res://presentation/screens/force_setup_map.gd")
const ForceSetupRoster := preload("res://presentation/screens/force_setup_roster.gd")
const OpeningMovie := preload("res://presentation/movie_player.gd")
const Music := preload("res://presentation/campaign_music.gd")
const GamePreferences = preload("res://presentation/game_preferences.gd")
const BattleSettings = preload("res://core/rules/battle_settings.gd")
const NumberDialog = preload("res://presentation/menu/number_dialog.gd")
const MusicGallery = preload("res://presentation/screens/music_gallery.gd")
const MovieGallery = preload("res://presentation/screens/movie_gallery.gd")
const OfficerEditor = preload("res://presentation/menu/officer_editor.gd")
const HistoricalEdits = preload("res://core/save/historical_officer_edits.gd")
const OfficerRegistry = preload("res://presentation/screens/officer_registry_screen.gd")
const Registry = preload("res://core/save/officer_registry.gd")
const OpeningOfficers = preload("res://presentation/screens/opening_officer_deployment.gd")
const RegistrationView = preload("res://presentation/screens/officer_registration_view.gd")
const TrialRoutes = preload("res://core/rules/trial_routes.gd")
const NEW_CAMPAIGN := 1000
const OPEN_CAMPAIGN := 1001
const TUTORIAL := 1002
const TRIALS := 1003
const REGISTER_OFFICERS := 1004
const EDIT_HISTORICAL_OFFICERS := 1005
const MOVIE_GALLERY := 1006
const MUSIC_GALLERY := 1007
const QUIT := 1008
const NATIONWIDE_CAMPAIGNS := {
	0: "china_184", 1: "china_190", 2: "china_194", 3: "china_200", 4: "china_207",
	5: "china_211", 6: "china_219", 7: "china_225", 8: "china_234", 9: "china_263",
	10: "china_191_alliance", 11: "china_191_yuan", 12: "china_197", 13: "china_200_yuan",
	14: "china_200_sun", 15: "china_210", 16: "china_220", 17: "china_264",
	18: "china_208_heroes", 19: "china_281_heroes",
}

var page := Page.TITLE
var start_at_main_menu := false
var start_at_tutorials := false
var start_at_trial_story := -1
var play_title_movies := true
var nationwide := true
var _art: Dictionary
var _scenarios: Dictionary
var _setup: Dictionary
var _setup_directory := ASSETS
var _campaign_id := "luoyang_190"
var _no_force := 0
var _content: Control
var _backdrop: StartupBackdrop
var _window_size := Vector2i.ZERO
var _scenario_id: int
var _textures: Dictionary = {}
var _page_paths: Dictionary[String, String] = {}
var _setup_bases: Dictionary[String, Image] = {}
var _layers: Array[Dictionary] = []
var _glows: Array[TextureRect] = []
var _preview: TextureRect
var _settings_preview: TextureRect
var _battle_button_masks: Array[BitMap] = []
var _help: TextureRect
var _menu_buttons: Dictionary = {}
var _scenario_page := 0
var _scenario_buttons: Dictionary = {}
var _scenario_preview: TextureRect
var _trial_story := 0
var _setup_buttons: Dictionary
var _selected_force := 0
var _pending_force := 0
var _force_map: Control
var _force_roster: Control
var _roster_navigation := {}
var _difficulty := 0
var _story_mode: int = GameState.StoryMode.HISTORICAL
var _show_other_force_tactics := true
var _battle_deaths_enabled := false
var _reflect_officer_edits := false
var _historical_edit_path := HistoricalEdits.PROFILE
var _registry_path := Registry.PATH
var _opening_officers: Node
var _registered_art: Dictionary
var _court_art: Dictionary
var _reflect_picker: Dictionary
var _battle_values: PackedInt32Array
var _advanced_draft: PackedInt32Array
var _battle_draft: PackedInt32Array
var _editing_battle_field: int
var _setup_font: OriginalFont
var _number: CanvasLayer
var _movie: Control
var _movie_gallery_page := 0
var _accept := AudioStreamPlayer.new()
var _menu_music := Music.new()
var _files := FileMenu.new()
var _slots := CampaignSlots.new()
var _load_error: LoadMessage
var _companion := CompanionSettings.new()
var _companion_button: CampaignButton
static var _launch_opened_save := false


func _fit_startup() -> void:
	var window := get_window()
	_window_size = window.size
	WindowPlayback.fit_landscape(window)
	if _content != null:
		_content.position.x = (window.content_scale_size.x - 1024) * 0.5
		_backdrop.position.x = -_content.position.x
		_backdrop.size = window.content_scale_size


func _ready() -> void:
	get_window().size_changed.connect(_fit_startup)
	GamePreferences.initialize()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_art = JSON.parse_string(FileAccess.get_file_as_string(ASSETS + "art.json"))
	_scenarios = JSON.parse_string(FileAccess.get_file_as_string(ASSETS + "scenarios.json"))
	var arguments := OS.get_cmdline_user_args()
	_select_campaign(NATIONWIDE_CAMPAIGNS[1] if nationwide else "luoyang_190")
	_accept.bus = GamePreferences.EFFECTS_BUS
	add_child(_accept)
	_accept.stream = AudioStreamWAV.load_from_buffer(FileAccess.get_file_as_bytes(ASSETS + "accept.wav"))
	add_child(_menu_music)
	# The options page fades its current track when the global preference changes.
	_menu_music.bus = &"Master"
	add_child(_files)
	_files.setup(func() -> bool: return page == Page.MAIN and not _companion.active and not _slots.active and _load_error == null, false)
	_files.file_requested.connect(func(_command: int, path: String) -> void: _restore(path))
	_files.slots_requested.connect(_open_slots)
	_files.add_companion_menu(_open_companion_settings)
	add_child(_slots)
	_slots.chosen.connect(func(_saving: bool, path: String, _memo: String) -> void: _restore(path, true))
	add_child(_companion)
	var load_option := arguments.find("--load")
	var open_saved := not _launch_opened_save and load_option >= 0 and load_option + 1 < arguments.size()
	if start_at_tutorials:
		_show_tutorial_selection()
	elif start_at_trial_story >= 0:
		_trial_story = start_at_trial_story
		_show_trial_selection(true)
	elif start_at_main_menu or "--main-menu" in arguments:
		_show_menu()
	elif play_title_movies and not open_saved and GamePreferences.movies_enabled() and DisplayServer.get_name() != "headless":
		_reset_content(Page.TITLE_MOVIES)
		_play_title_movie.call_deferred(0)
	else:
		_show_title()
	if open_saved:
		_launch_opened_save = true
		_restore.call_deferred(arguments[load_option + 1])


func _show_title() -> void:
	_reset_content(Page.TITLE)
	for spec: Dictionary in _art["title"]:
		_animated_layer(spec)


func _play_title_movie(id: int) -> void:
	if id == 3:
		_show_title()
		return
	_play_movie(id, func(error: Error) -> void:
		if error != OK:
			push_error("Cannot play the original title movie %d: %s" % [id, error_string(error)])
		_play_title_movie.call_deferred(id + 1))


func _process(_delta: float) -> void:
	if get_window().size != _window_size:
		_fit_startup()
	var now := WindowPlayback.playback_msec()
	for layer: Dictionary in _layers:
		var interval := int(layer["interval"])
		if interval == 0 or now - int(layer["last_tick"]) < interval:
			continue
		var frames: Array = layer["frames"]
		layer["index"] = (int(layer["index"]) + (now - int(layer["last_tick"])) / interval) % frames.size()
		layer["last_tick"] = now
		layer["node"].texture = _texture(frames[layer["index"]])
		if page == Page.ADVANCED and layer["node"] == _settings_preview:
			_setup_buttons[1002].texture_click_mask = _battle_button_masks[layer["index"]]


func _gui_input(event: InputEvent) -> void:
	if page == Page.TITLE and event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		_accept.play()
		_show_menu()
		accept_event()


func _unhandled_key_input(event: InputEvent) -> void:
	if not event.is_pressed() or event.is_echo() or page in [Page.OFFICER_EDITOR, Page.OFFICER_REGISTRY] or _movie != null or _companion.active or (_number != null and _number.is_open()) or (_opening_officers != null and _opening_officers.active):
		return
	if page == Page.TITLE and event.keycode in [KEY_ENTER, KEY_KP_ENTER, KEY_SPACE]:
		_accept.play()
		_show_menu()
		get_viewport().set_input_as_handled()
	elif event.keycode == KEY_ESCAPE and page not in [Page.TITLE, Page.TITLE_MOVIES, Page.MAIN, Page.MOVIE]:
		if page in [Page.SCENARIOS, Page.MUSIC_GALLERY, Page.TUTORIALS, Page.TRIAL_STORIES]:
			_show_menu()
		elif page == Page.TRIAL_STAGES:
			_show_trial_selection()
		elif page == Page.MOVIE_GALLERY:
			_movie_gallery_closed(_content.get_child(1))
		elif page == Page.BATTLE_SETTINGS:
			_setup_action(1007)
		elif page == Page.NEW_FORCES:
			_opening_officers.court_action(1025)
		else:
			_setup_action(1006 if page == Page.CONFIGURATION else 0x1d4e if page in [Page.FORCE_MAP, Page.FORCE_LIST] else 1001)
		get_viewport().set_input_as_handled()


func _show_menu() -> void:
	_reset_content(Page.MAIN)
	_menu_music.play_track(1 if GamePreferences.value(GamePreferences.Setting.MUSIC) != 0 else Music.SILENCE)
	_glows.clear()
	for spec: Dictionary in _art["glows"]:
		_glows.append(_animated_layer(spec))
	_menu_buttons.clear()
	for spec: Dictionary in _art["buttons"]:
		var id := int(spec["id"])
		var button := _button(spec)
		button.disabled = id not in [NEW_CAMPAIGN, OPEN_CAMPAIGN, TUTORIAL, TRIALS, REGISTER_OFFICERS,
			EDIT_HISTORICAL_OFFICERS, MUSIC_GALLERY, QUIT]
		if id == MOVIE_GALLERY:
			button.disabled = not GamePreferences.movies_enabled() or not range(3, 18).any(GamePreferences.movie_seen)
		button.mouse_entered.connect(func() -> void: _menu_preview(spec))
		button.focus_entered.connect(func() -> void: _menu_preview(spec))
		button.activated.connect(_menu_action.bind(id).unbind(1))
		_menu_buttons[id] = button
	_prepare_companion_settings()
	var last_row: Dictionary = _art["buttons"].back()
	_companion_button = _button({
		"position": [last_row["position"][0], int(last_row["position"][1]) + 42],
		"states": ["button_companion_0.png", "button_companion_1.png", "button_companion_3.png"],
	})
	_companion_button.activated.connect(_open_companion_settings.unbind(1))
	_companion_button.mouse_entered.connect(_companion_menu_preview)
	_companion_button.focus_entered.connect(_companion_menu_preview)
	_preview = _picture(null, Vector2.ZERO)
	_help = _picture(null, Vector2(0, 731))
	_menu_buttons[NEW_CAMPAIGN].grab_focus()
	_menu_preview(_art["buttons"][0])


func _prepare_companion_settings() -> void:
	if _setup_font == null:
		_setup_font = OriginalFont.new()
	if _companion._font == null:
		_companion.setup(_setup_font)


func _open_companion_settings() -> void:
	if _load_error != null:
		return
	if page in [Page.TITLE_MOVIES, Page.MOVIE] or _files.is_choosing_file() or _slots.active or (_number != null and _number.is_open()):
		return
	_prepare_companion_settings()
	if not _companion.active:
		_companion.show_settings()


func _open_slots(_saving: bool) -> void:
	if _setup_font == null:
		_setup_font = OriginalFont.new()
	var error := _slots.open(false, _setup_font, _files.autosave_directory)
	if error != OK:
		push_error("Cannot open save slots: %s" % error_string(error))


func _companion_menu_preview() -> void:
	_preview.hide()
	for glow: TextureRect in _glows:
		glow.hide()
	_help.texture = null


func _menu_preview(spec: Dictionary) -> void:
	_preview.show()
	var data: Dictionary = spec["preview"]
	var animation: Dictionary
	if not _layers.is_empty() and _layers[-1]["node"] == _preview:
		animation = _layers[-1]
	else:
		animation = {"node": _preview, "last_tick": WindowPlayback.playback_msec(), "index": 0}
		_layers.append(animation)
	if animation.get("frames") != data["frames"]:
		animation["frames"] = data["frames"]
		animation["interval"] = int(data["interval_ms"])
		animation["index"] = 0
	_preview.position = _point(data["position"])
	_preview.texture = _texture(animation["frames"][animation["index"]])
	var start := (int(spec["id"]) - NEW_CAMPAIGN) * _glows.size()
	for index in _glows.size():
		var position := _point(_art["glow_positions"][start + index])
		_glows[index].position = position
		_glows[index].visible = position.x >= 0
	_help.texture = _texture("help_%d.png" % int(spec["help"]))


func _menu_action(command: int) -> void:
	match command:
		NEW_CAMPAIGN:
			_accept.play()
			_show_scenarios(_scenario_page)
		OPEN_CAMPAIGN:
			_files.request_open()
		TUTORIAL:
			_show_tutorial_selection()
		TRIALS:
			_show_trial_selection()
		REGISTER_OFFICERS:
			_show_officer_registry()
		EDIT_HISTORICAL_OFFICERS:
			_show_historical_officer_editor()
		MOVIE_GALLERY:
			_show_movie_gallery()
		MUSIC_GALLERY:
			_show_music_gallery()
		QUIT:
			WindowPlayback.quit_game(get_tree())


func _show_historical_officer_editor() -> void:
	var profile := HistoricalEdits.load_profile(_historical_edit_path)
	if profile["error"] != OK:
		OS.alert(error_string(profile["error"]), "編輯武將檔")
		return
	var state := CampaignLoader.load_campaign(HistoricalEdits.BASE_CAMPAIGN)
	if state == null:
		OS.alert("無法開啟武將檔。", "編輯武將檔")
		return
	_accept.play()
	_reset_content(Page.OFFICER_EDITOR)
	var editor := OfficerEditor.new()
	_content.add_child(editor)
	editor.setup(_setup_font)
	var error := editor.open(state, _historical_edit_path, profile["officers"])
	if error == OK:
		editor.closed.connect(_show_menu)
	else:
		_show_menu()
		OS.alert(error_string(error), "編輯武將檔")


func _show_officer_registry() -> void:
	_reset_content(Page.OFFICER_REGISTRY)
	var editor := OfficerRegistry.new()
	_content.add_child(editor)
	var error := editor.setup(_setup_font, _registry_path)
	if error == OK:
		editor.closed.connect(_show_menu)
		_accept.play()
	else:
		_show_menu()
		OS.alert(error_string(error), "登錄新武將")


func _show_music_gallery() -> void:
	_menu_music.stop_track()
	_reset_content(Page.MUSIC_GALLERY)
	if _setup_font == null:
		_setup_font = OriginalFont.new()
	var gallery := MusicGallery.new()
	_content.add_child(gallery)
	var error := gallery.setup(_menu_music, _setup_font)
	if error != OK:
		push_error("Cannot open the original soundtrack gallery: %s" % error_string(error))
		_show_menu()
		return
	gallery.closed.connect(_show_menu)


func _show_movie_gallery() -> void:
	_reset_content(Page.MOVIE_GALLERY)
	if _setup_font == null:
		_setup_font = OriginalFont.new()
	var gallery := MovieGallery.new()
	_content.add_child(gallery)
	var error := gallery.setup(_setup_font, _movie_gallery_page)
	if error != OK:
		push_error("Cannot open the original movie gallery: %s" % error_string(error))
		_show_menu()
		return
	gallery.play_requested.connect(_play_gallery_movie)
	gallery.closed.connect(_movie_gallery_closed.bind(gallery))


func _movie_gallery_closed(gallery: MovieGallery) -> void:
	_movie_gallery_page = gallery._page
	_show_menu()


func _play_gallery_movie(id: int) -> void:
	if _movie != null or not GamePreferences.movies_enabled():
		return
	_menu_music.stop_track()
	_content.hide()
	_play_movie(id, _close_gallery_movie)


func _play_movie(id: int, completed: Callable) -> void:
	_movie = OpeningMovie.new()
	add_child(_movie)
	_movie.finished.connect(func(_skipped: bool) -> void: _complete_movie(OK, completed))
	_movie.failed.connect(_complete_movie.bind(completed))
	var error: Error = _movie.open(id, GamePreferences.value(GamePreferences.Setting.MUSIC) != 0)
	if error != OK:
		_complete_movie(error, completed)


func _complete_movie(error: Error, completed: Callable) -> void:
	_movie.hide()
	_movie.queue_free()
	_movie = null
	completed.call(error)


func _close_gallery_movie(error: Error) -> void:
	_content.show()
	if GamePreferences.value(GamePreferences.Setting.MUSIC) != 0:
		_menu_music.play_track(1)
	if error != OK:
		push_error("Cannot play the original movie: %s" % error_string(error))


func _show_scenarios(index: int) -> void:
	_reset_content(Page.SCENARIOS)
	_scenario_page = index
	_scenario_preview = _picture(null, Vector2.ZERO)
	var selected := false
	var data: Dictionary = _scenarios["pages"][index]
	if index == 1 and nationwide and GamePreferences.hidden_scenarios_unlocked():
		data = _scenarios["unlocked_second_page"]
	_scenario_buttons.clear()
	for entry: Dictionary in data["entries"]:
		var id := int(entry["id"])
		var button := _button(entry)
		button.disabled = not _scenario_selectable(id)
		button.mouse_entered.connect(func() -> void: _scenario_preview.texture = _texture(entry["preview"]))
		button.focus_entered.connect(func() -> void: _scenario_preview.texture = _texture(entry["preview"]))
		button.activated.connect(_configure_scenario.bind(id).unbind(1))
		_scenario_buttons[id] = button
		if not selected:
			_scenario_preview.texture = _texture(entry["preview"])
			selected = true
	var cancel := _button(data["cancel"])
	cancel.activated.connect(_show_menu.unbind(1))
	_help = _picture(_texture("help_%d.png" % int(_scenarios["help"])), Vector2(0, 731))
	var page_index := 0
	for spec: Dictionary in data["page_controls"]:
		var tab := CampaignButton.new()
		tab.position = _point(spec["position"])
		tab.size = _point(spec["size"])
		_content.add_child(tab)
		tab.mouse_entered.connect(func() -> void: _help.texture = _texture("help_%d.png" % int(spec["help"])))
		tab.mouse_exited.connect(func() -> void: _help.texture = _texture("help_%d.png" % int(_scenarios["help"])))
		tab.activated.connect(_show_scenarios.bind(page_index).unbind(1))
		page_index += 1


func _show_tutorial_selection() -> void:
	var directory := ASSETS + "tutorial/"
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(directory + "art.json"))
	_reset_content(Page.TUTORIALS)
	_picture(_texture("tutorial/heading.png"), Vector2.ZERO)
	_scenario_buttons.clear()
	for lesson: Dictionary in data["lessons"]:
		var id := int(lesson["id"])
		var spec := lesson.duplicate()
		spec["states"] = lesson["states"].map(func(file: String) -> String: return "tutorial/" + file)
		var button := _button(spec)
		var display := func() -> void: _scenario_preview.texture = _texture("tutorial/" + lesson["preview"])
		button.mouse_entered.connect(display)
		button.focus_entered.connect(display)
		button.activated.connect(_start_tutorial.bind(id).unbind(1))
		_scenario_buttons[id] = button
	_scenario_preview = _picture(null, _point(data["preview_position"]))
	var cancel: Dictionary = data["cancel"]
	cancel["states"] = cancel["states"].map(func(file: String) -> String: return "tutorial/" + file)
	_button(cancel).activated.connect(_show_menu.unbind(1))
	_help = _picture(_texture("help_8061.png"), Vector2(0, 731))
	_scenario_buttons[0].grab_focus()


func _start_tutorial(lesson: int) -> void:
	_accept.play()
	var state := CampaignLoader.load_campaign("tutorial_%02d" % lesson)
	_enter_campaign(state, "", true)


func _show_trial_selection(stages := false) -> void:
	const DIR := "trials/"
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(ASSETS + DIR + "art.json"))
	_reset_content(Page.TRIAL_STAGES if stages else Page.TRIAL_STORIES)
	_picture(_texture(DIR + ("stage_heading.png" if stages else "heading.png")), Vector2.ZERO)
	_scenario_buttons.clear()
	if stages:
		var story: Dictionary = data["groups"][_trial_story]
		var routes := GamePreferences.trial_routes()
		_picture(_texture(DIR + story["stage_background"]), Vector2(0, 48))
		for index in TrialRoutes.visible_connectors(_trial_story, routes):
			var connector: Dictionary = data["edges"][index]
			_picture(_texture(DIR + connector["frames"][0]), _point(connector["position"]))
		_scenario_preview = _picture(null, Vector2(602, 478))
		for index in story["stages"].size():
			if TrialRoutes.stage_available(_trial_story, index, routes):
				var stage: Dictionary = story["stages"][index]
				_trial_selection_button(stage, _start_trial.bind(int(stage["id"])))
	else:
		_scenario_preview = _picture(null, _point(data["preview_position"]))
		for story: Dictionary in data["groups"]:
			var id := int(story["id"])
			if TrialRoutes.story_available(id, GamePreferences.completed_trial_stories()):
				_trial_selection_button(story, _choose_trial_story.bind(id))
	var cancel: Dictionary = data["cancel"]
	cancel["states"] = cancel["states"].map(func(file: String) -> String: return DIR + file)
	var back: Callable = _show_trial_selection.bind(false) if stages else _show_menu
	_button(cancel).activated.connect(back.unbind(1))
	var help_id := int(data["stage_help"] if stages else data["help"])
	_help = _picture(_texture(DIR + "help_%d.png" % help_id), Vector2(0, 731))
	_scenario_buttons.get(_trial_story if not stages else -1, _scenario_buttons.values()[0]).grab_focus()


func _trial_selection_button(item: Dictionary, action: Callable) -> void:
	var spec := item.duplicate()
	spec["states"] = item["states"].map(func(file: String) -> String: return "trials/" + file)
	var button := _button(spec)
	var display := func() -> void: _scenario_preview.texture = _texture("trials/" + item["preview"])
	button.mouse_entered.connect(display)
	button.focus_entered.connect(display)
	button.activated.connect(action.unbind(1))
	_scenario_buttons[int(item["id"])] = button


func _choose_trial_story(story: int) -> void:
	_accept.play()
	_trial_story = story
	_show_trial_selection(true)


func _start_trial(stage: int) -> void:
	_accept.play()
	_enter_campaign(CampaignLoader.load_campaign("trial_%02d" % stage), "")


func _configure_scenario(id: int) -> void:
	if not _scenario_selectable(id):
		return
	if nationwide and id != _scenario_id:
		_select_campaign(NATIONWIDE_CAMPAIGNS[id])
	_accept.play()
	_selected_force = _no_force
	_roster_navigation.clear()
	_difficulty = 0
	_story_mode = GameState.StoryMode.HISTORICAL
	_show_other_force_tactics = true
	_battle_deaths_enabled = false
	_battle_values = PackedInt32Array(_setup["battle_defaults"])
	_load_registered_opening()
	_show_setup(Page.CONFIGURATION)


func _load_registered_opening() -> void:
	if _opening_officers != null:
		remove_child(_opening_officers)
		_opening_officers.queue_free()
		_opening_officers = null
	var profile := Registry.load_records(_registry_path)
	if profile["error"] != OK or profile["records"].is_empty():
		return
	if _registered_art.is_empty():
		_registered_art = JSON.parse_string(FileAccess.get_file_as_string(ASSETS + "registered-opening.json"))
		_court_art = JSON.parse_string(FileAccess.get_file_as_string(RegistrationView.ART + "art.json"))
	_opening_officers = OpeningOfficers.new()
	add_child(_opening_officers)
	_opening_officers.setup(_setup_font, CampaignLoader.load_campaign(_campaign_id), profile["records"])
	_opening_officers.changed.connect(func() -> void:
		if not _setup["pages"].has("configuration_%d" % _selected_force) and not _opening_officers.courts.has(_selected_force):
			_selected_force = _no_force
		_roster_navigation.clear()
		_show_setup(Page.CONFIGURATION))


func _scenario_selectable(id: int) -> bool:
	return NATIONWIDE_CAMPAIGNS.has(id) if nationwide else id == _scenario_id


func _select_campaign(campaign_id: String) -> void:
	_setup_bases.clear()
	_campaign_id = campaign_id
	_setup_directory = ASSETS + (campaign_id + "/" if nationwide else "")
	_setup = JSON.parse_string(FileAccess.get_file_as_string(_setup_directory + "setup.json"))
	_no_force = int(_setup.get("no_force", 0))
	_scenario_id = int(CampaignLoader.campaign_definition(campaign_id)["scenario"])


func _show_setup(next: Page) -> void:
	_reset_content(next)
	if next == Page.NEW_FORCES:
		_opening_officers.open_courts(_content)
		return
	var pages: Dictionary = _setup["pages"]
	var courts: Dictionary = _opening_officers.force_details() if _opening_officers != null else {}
	var config: Dictionary = pages.get("configuration_%d" % _selected_force, pages["configuration_%d" % _no_force])
	if next in [Page.CONFIGURATION, Page.FORCE_MAP, Page.FORCE_LIST] and _reflect_picker.is_empty():
		_reflect_picker = JSON.parse_string(FileAccess.get_file_as_string(ASSETS + "reflect-officer-edits.json"))
	var data: Dictionary
	match next:
		Page.CONFIGURATION:
			data = config
		Page.FORCE_MAP, Page.FORCE_LIST:
			_picture(_texture(config["image"]), Vector2.ZERO)
			if courts.has(_selected_force):
				_show_founder(courts[_selected_force])
			_add_setup_picker(_reflect_picker, func() -> int: return int(not _reflect_officer_edits), Callable(), false)
			var key := "force_map_" if next == Page.FORCE_MAP else "force_list_"
			data = pages.get(key + str(_pending_force), pages[key + str(_no_force)])
		Page.OPTIONS:
			data = pages["options_%d" % _difficulty]
		Page.ADVANCED:
			data = pages["advanced"]
		Page.BATTLE_SETTINGS:
			_picture(_texture(pages["advanced"]["image"]), Vector2.ZERO)
			_show_settings_preview()
			_add_advanced_pickers(pages["advanced"], false)
			_add_battle_values(false)
			data = pages["battle"]
		Page.CONFIRMATION:
			data = pages["confirmation_%d" % _difficulty]
	var national_roster: bool = next == Page.FORCE_LIST and not _setup.get("force_roster", []).is_empty()
	var tribe_options: Dictionary = _setup.get("tribal_options", {})
	var unlocks := GamePreferences.tribal_unlocks()
	var locked_forces: Array[int] = []
	for id: String in tribe_options:
		if (unlocks & int(tribe_options[id])) == 0:
			locked_forces.append(int(id))
	if national_roster:
		_force_roster = ForceSetupRoster.new()
		_content.add_child(_force_roster)
		_force_roster.setup(_setup["force_roster"], _roster_navigation, _pending_force, _texture, courts, _setup_font, locked_forces)
		_force_roster.force_picked.connect(_pick_force)
	elif next == Page.CONFIRMATION:
		if data.has("wa_image") and int(tribe_options.get(str(_selected_force), 0)) == 4:
			data = data.duplicate()
			data["image"] = data["wa_image"]
		_picture(_confirmation_with_roster(data, config), Vector2.ZERO)
		_show_new_cities(courts)
		if courts.has(_selected_force):
			_show_founder(courts[_selected_force])
	else:
		_picture(_texture(data["image"]), Vector2.ZERO)
	if next == Page.FORCE_MAP:
		_force_map = ForceSetupMap.new()
		_content.add_child(_force_map)
		_force_map.setup(_setup["force_map"], data["markers"], _texture, _setup_directory, courts,
			Callable(self, "_court_texture"), _court_art, _setup_font, _pending_force, unlocks, locked_forces)
		_force_map.force_picked.connect(_pick_force)
	_setup_buttons.clear()
	for spec: Dictionary in data["controls"]:
		if next == Page.FORCE_MAP and spec.has("force"):
			continue
		var command := int(spec["id"])
		var button: CampaignButton
		if next == Page.CONFIGURATION and _opening_officers != null and _opening_officers.can_open(command):
			spec = _registered_art["controls"][str(command)]
		if ((next == Page.CONFIGURATION and courts.has(_selected_force) and command == 1005)
				or (next in [Page.FORCE_MAP, Page.FORCE_LIST] and courts.has(_pending_force) and command in [7501, 7506])):
			spec = _enabled_force_control(next, command, pages)
		if spec.has("states"):
			button = _button(spec, false)
		else:
			button = CampaignButton.new()
			button.position = _point(spec["position"])
			button.size = _point(spec["size"])
			_content.add_child(button)
		button.disabled = spec.get("disabled", false)
		if spec.has("force"):
			button.activated.connect(_pick_force.bind(int(spec["force"])).unbind(1))
		else:
			button.activated.connect(_setup_action.bind(command).unbind(1))
		_setup_buttons[command] = button
	if next == Page.CONFIGURATION:
		if courts.has(_selected_force):
			_show_founder(courts[_selected_force])
		if _opening_officers != null:
			var counter: Dictionary = _registered_art["counter"]
			_picture(_texture(counter["image"]), _point(counter["position"]))
			var text := "b56eb3f5aa5ab14ebcc6".hex_decode() + ("%4d/%d" % [
				_opening_officers.selected_count(), _opening_officers.eligible_count()]).to_ascii_buffer()
			_picture(ImageTexture.create_from_image(_setup_font.render(text, 16, 13)), _point(counter["position"]) + Vector2(4, 0))
			var force_counter: Dictionary = _registered_art["force_counter"]
			_picture(_texture(force_counter["image"]), _point(force_counter["position"]))
			var tally := "b6d5a44fbcc6".hex_decode() + ("%2d/%d" % [courts.size(), _opening_officers.force_slots.size()]).to_ascii_buffer()
			_picture(ImageTexture.create_from_image(_setup_font.render(tally, 16, 13)), _point(force_counter["position"]) + Vector2(4, 0))
		_add_setup_picker(_reflect_picker, func() -> int: return int(not _reflect_officer_edits),
			func(choice: int) -> void: _reflect_officer_edits = choice == 0)
	if next in [Page.OPTIONS, Page.CONFIRMATION]:
		if next == Page.OPTIONS:
			_show_settings_preview()
		_add_preferences(next)
	elif next == Page.ADVANCED:
		_show_settings_preview()
		_clip_battle_button()
		_picture(_texture(data["help"]), Vector2(0, 730))
		_add_advanced_pickers(data, true)
		_add_battle_values(false)
	elif next == Page.BATTLE_SETTINGS:
		_add_battle_values(true)


func _enabled_force_control(next: Page, command: int, pages: Dictionary) -> Dictionary:
	var prefix := "configuration_" if next == Page.CONFIGURATION else ("force_map_" if next == Page.FORCE_MAP else "force_list_")
	for key: String in pages:
		if not key.begins_with(prefix):
			continue
		for spec: Dictionary in pages[key]["controls"]:
			if int(spec["id"]) == command and not spec.get("disabled", false):
				return spec
	return {}


func _show_founder(court: Dictionary) -> void:
	var slot := Vector2(536, 152)
	var face := ImageTexture.create_from_image(OriginalImage.load_png("res://imported/patrol/selector_portrait_%d.png" % court["portrait"]))
	_picture(face, slot)
	var text: PackedByteArray = court["name"]
	var name := ImageTexture.create_from_image(_setup_font.render(text, 16, 7))
	_picture(name, slot + Vector2((64 - name.get_width()) / 2.0, 96))


func _show_new_cities(courts: Dictionary) -> void:
	if courts.is_empty():
		return
	var rules: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/original/art/scenario-ui-rules.json"))
	var cities: Array = rules["tables"]["minimap_city_positions"]["values"]
	for entry: Dictionary in courts.values():
		var asset: Dictionary = _court_art["court_map_colors"][entry["color"]]
		_picture(_court_texture(asset["frames"][0]), Vector2(0, 136) + _point(cities[entry["city"]]))


func _court_texture(file: String) -> Texture2D:
	var path: String = RegistrationView.ART + file
	if not _textures.has(path):
		_textures[path] = ImageTexture.create_from_image(OriginalImage.load_png(path))
	return _textures[path]


func _confirmation_with_roster(summary: Dictionary, configuration: Dictionary) -> Texture2D:
	var image := _texture(summary["image"]).get_image().duplicate() as Image
	var chosen := _texture(configuration["image"]).get_image()
	var rules: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(
		"res://assets/original/art/new-game-confirm-rules.json"))
	# Both original screens use the same eight portrait wells and nameplates.
	for slot: Array in rules["portrait_positions"]:
		var region := Rect2i(int(slot[0]) - 22, int(slot[1]), 120, 122)
		image.blit_rect(chosen, region, region.position)
	return ImageTexture.create_from_image(image)


func _show_settings_preview() -> void:
	_settings_preview = _animated_layer(_setup["settings_preview"])


func _clip_battle_button() -> void:
	var button: TextureButton = _setup_buttons[1002]
	if _battle_button_masks.is_empty():
		var button_rect := Rect2i(Vector2i(button.position), Vector2i(button.texture_normal.get_size()))
		for frame: String in _setup["settings_preview"]["frames"]:
			var preview := _texture(frame).get_image()
			var preview_rect := Rect2i(Vector2i(_settings_preview.position), preview.get_size())
			var covered := button_rect.intersection(preview_rect)
			var mask := BitMap.new()
			mask.create(button_rect.size)
			mask.set_bit_rect(Rect2i(Vector2i.ZERO, button_rect.size), true)
			for y in range(covered.position.y, covered.end.y):
				for x in range(covered.position.x, covered.end.x):
					var point := Vector2i(x, y)
					if preview.get_pixelv(point - preview_rect.position).a > 0.0:
						mask.set_bitv(point - button_rect.position, false)
			_battle_button_masks.append(mask)
	button.texture_click_mask = _battle_button_masks[0]


func _add_battle_values(in_picker: bool) -> void:
	if _setup_font == null:
		_setup_font = OriginalFont.new()
	var positions: Array = _setup["battle_summary_positions"]
	var values := _advanced_draft
	var font_height := 24
	var width := 108
	var outline := 20
	if in_picker:
		positions = _setup["pages"]["battle"]["fields"].map(func(field: Dictionary) -> Array: return field["position"])
		values = _battle_draft
		font_height = 16
		width = 128
		outline = 10
	for field in values.size():
		var caption := "+%d" % values[field]
		if field == BattleSettings.Field.INTENSITY:
			caption += "%"
		if in_picker:
			caption += " " if field == BattleSettings.Field.INTENSITY else "  "
		elif field in [BattleSettings.Field.SOLDIERS, BattleSettings.Field.MORALE]:
			caption += " "
		var raw := caption.to_ascii_buffer()
		var point := _point(positions[field]) + Vector2(maxi(0, width - _setup_font.measure(raw, font_height) - 4), 12 if in_picker else 0)
		_picture(ImageTexture.create_from_image(_setup_font.render(raw, font_height, 7, outline)), point - Vector2.ONE)


func _edit_battle_value(field: int) -> void:
	if _number == null:
		_number = NumberDialog.new()
		add_child(_number)
		_number.setup(_setup_font, true)
		_number.closed.connect(_finish_battle_value)
	_editing_battle_field = field
	var focus := get_viewport().gui_get_focus_owner()
	if focus != null:
		focus.release_focus()
	var title := String(_setup["pages"]["battle"]["fields"][field]["title"]).hex_decode()
	_number.open(0, BattleSettings.LIMITS[field], _battle_draft[field], title.slice(0, title.size() - 1))


func _finish_battle_value(accepted: bool, value: int) -> void:
	if accepted:
		_battle_draft[_editing_battle_field] = value
		_show_setup(Page.BATTLE_SETTINGS)


func _add_preferences(current: Page) -> void:
	var story_mode: Dictionary = _setup["story_mode_picker"]
	if current == Page.CONFIRMATION:
		_picture(_texture(story_mode["summary"][_story_mode]), _point(story_mode["summary_position"]))
	else:
		_add_setup_picker(story_mode, func() -> int: return _story_mode,
			func(choice: int) -> void: _story_mode = choice)
	for row: Dictionary in _setup["preference_rows"]:
		var setting: int = row["setting"]
		var selected: int = row["values"].find(GamePreferences.value(setting))
		if current == Page.CONFIRMATION:
			_picture(_texture(row["summary"][selected]), _point(row["summary_position"]))
			continue
		_add_setup_picker(row, func() -> int: return row["values"].find(GamePreferences.value(setting)),
			func(choice: int) -> void: _change_preference(setting, row["values"][choice]))


func _add_advanced_pickers(data: Dictionary, interactive: bool) -> void:
	_add_setup_picker(data["tactics_picker"], func() -> int: return int(not _show_other_force_tactics),
		func(choice: int) -> void: _show_other_force_tactics = choice == 0, interactive)
	_add_setup_picker(data["deaths_picker"], func() -> int: return int(not _battle_deaths_enabled),
		func(choice: int) -> void: _battle_deaths_enabled = choice == 0, interactive)


func _add_setup_picker(row: Dictionary, selection: Callable, choose: Callable, interactive := true) -> void:
	var picture := _picture(_texture(row["frames"][selection.call()][0]), _point(row["position"]))
	if not interactive:
		return
	var update := func(hover: int) -> void: picture.texture = _texture(row["frames"][selection.call()][hover])
	for choice in row["controls"].size():
		var spec: Dictionary = row["controls"][choice]
		var button := CampaignButton.new()
		button.position = _point(spec["position"])
		button.size = _point(spec["size"])
		button.focus_mode = Control.FOCUS_NONE
		_content.add_child(button)
		_setup_buttons[int(spec["id"])] = button
		button.mouse_entered.connect(update.bind(choice + 1))
		button.mouse_exited.connect(update.bind(0))
		button.activated.connect(func(_at: Vector2) -> void:
			choose.call(choice)
			update.call(choice + 1))


func _change_preference(setting: int, value: int) -> void:
	if value == GamePreferences.value(setting):
		return
	GamePreferences.change(setting, value)
	if setting == GamePreferences.Setting.MUSIC:
		_menu_music.play_track(1 if value != 0 else Music.SILENCE)


func _pick_force(force_id: int) -> void:
	_accept.play()
	_pending_force = _no_force if force_id == _pending_force else force_id
	_show_setup(page)


func _setup_action(command: int) -> void:
	_accept.play()
	match page:
		Page.CONFIGURATION:
			match command:
				1000:
					_pending_force = _selected_force
					_show_setup(Page.FORCE_MAP)
				1001:
					if _opening_officers != null and _opening_officers.can_open(command):
						_show_setup(Page.NEW_FORCES)
				1002, 1003, 1004:
					if _opening_officers != null:
						_opening_officers.open(command)
				1005: _show_setup(Page.OPTIONS)
				1006: _show_scenarios(_scenario_page)
		Page.FORCE_MAP, Page.FORCE_LIST:
			match command:
				0x1d4d:
					_selected_force = _pending_force
					_show_setup(Page.CONFIGURATION)
				0x1d4e, 0x1d54: _show_setup(Page.CONFIGURATION)
				0x1d4f: _show_setup(Page.FORCE_MAP)
				0x1d50: _show_setup(Page.FORCE_LIST)
				0x1d52:
					_pending_force = _no_force
					_show_setup(page)
		Page.OPTIONS:
			match command:
				1000:
					_advanced_draft = _battle_values.duplicate()
					_show_setup(Page.ADVANCED)
				1001: _show_setup(Page.CONFIGURATION)
				2000, 2001:
					_difficulty = command - 2000
					_show_setup(Page.OPTIONS)
		Page.ADVANCED:
			match command:
				1000:
					_battle_values = _advanced_draft.duplicate()
					_show_setup(Page.CONFIRMATION)
				1001: _show_setup(Page.OPTIONS)
				1002:
					_battle_draft = _advanced_draft.duplicate()
					_show_setup(Page.BATTLE_SETTINGS)
		Page.BATTLE_SETTINGS:
			if command >= 1000 and command <= 1005:
				_edit_battle_value(command - 1000)
			elif command == 1006:
				_advanced_draft = _battle_draft.duplicate()
				_show_setup(Page.ADVANCED)
			elif command in [1007, 1009]:
				_show_setup(Page.ADVANCED)
		Page.CONFIRMATION:
			if command == 1000:
				_reset_content(Page.MOVIE)
				_open_movie.call_deferred()
			else:
				_advanced_draft = _battle_values.duplicate()
				_show_setup(Page.ADVANCED)


func _open_movie() -> void:
	_menu_music.stop_track()
	var profile_error := GamePreferences.save_profile()
	if profile_error != OK:
		push_warning("Cannot save game settings: %s" % error_string(profile_error))
	if GamePreferences.movies_enabled():
		_play_movie(int(_setup["movie"]), _enter_opening_campaign)
	else:
		_enter_opening_campaign(OK)


func _enter_opening_campaign(error: Error) -> void:
	if error != OK:
		_show_setup(Page.CONFIRMATION)
		OS.alert(error_string(error), "開場影片")
		return
	var edits := {}
	if _reflect_officer_edits:
		var profile := HistoricalEdits.load_profile(_historical_edit_path)
		if profile["error"] != OK:
			_show_setup(Page.CONFIRMATION)
			OS.alert(error_string(profile["error"]), "武將編輯的反映")
			return
		edits = profile["officers"]
	var deployment: Dictionary = _opening_officers.snapshot() if _opening_officers != null else {}
	var state := CampaignLoader.new_campaign(_campaign_id, _selected_force, _difficulty,
		_battle_values, _show_other_force_tactics, _battle_deaths_enabled, _story_mode, edits, deployment)
	if state == null:
		_show_setup(Page.CONFIRMATION)
		OS.alert("無法開啟劇本。", "開始新局")
		return
	var city_configuration: Array[Dictionary] = []
	if GamePreferences.companion_config_auto_apply("general"):
		var general := GeneralConfig.decode(GamePreferences.companion_config("general"))
		if general.is_empty():
			_show_setup(Page.CONFIRMATION)
			OS.alert("通用配置不完整或包含無效數值。", "開始新局")
			return
		GeneralConfig.apply(state, general)
	if GamePreferences.companion_config_auto_apply("cities"):
		city_configuration = CityConfig.decode(GamePreferences.companion_config("cities"))
		if city_configuration.is_empty():
			_show_setup(Page.CONFIRMATION)
			OS.alert("都市配置不完整或包含無效數值。", "開始新局")
			return
	for kind: String in ["tactics", "formations"]:
		if not GamePreferences.companion_config_auto_apply(kind):
			continue
		var formations := kind == "formations"
		var records := CombatConfig.decode(GamePreferences.companion_config(kind), formations)
		if records.is_empty():
			_show_setup(Page.CONFIRMATION)
			OS.alert("陣形配置不完整或包含無效數值。" if formations else "兵法配置不完整或包含無效數值。", "開始新局")
			return
		CombatConfig.apply(state, records, formations)
	if GamePreferences.companion_config_auto_apply("officers"):
		var officers := OfficerConfig.decode(GamePreferences.companion_config("officers"))
		if officers.is_empty():
			_show_setup(Page.CONFIRMATION)
			OS.alert("武將配置不完整或包含無效數值。", "開始新局")
			return
		OfficerConfig.apply(state, officers)
	_enter_campaign(state, "", true, city_configuration)


func _restore(path: String, slotted := false) -> void:
	var result := Save.load_from(path)
	if result["error"] != OK:
		push_warning("Cannot restore campaign: %s" % error_string(result["error"]))
		if _setup_font == null:
			_setup_font = OriginalFont.new()
		_load_error = LoadMessage.new()
		add_child(_load_error)
		_load_error.setup(_setup_font)
		var message := SlotText.encode("資料載入失敗。")
		message.append(0)
		_load_error.open(message, -1.0, "")
		await _load_error.closed
		_load_error.queue_free()
		_load_error = null
		if slotted:
			_open_slots(false)
		return
	_enter_campaign(result["state"], "" if slotted else path)


func _enter_campaign(state: GameState, path: String, show_advice := false, city_configuration: Array[Dictionary] = []) -> void:
	var scene := CampaignScene.instantiate() as CampaignScreen
	scene.state = state
	scene.show_opening_advice = show_advice
	scene.opening_city_configuration = city_configuration
	scene.officer_registry_path = _registry_path
	scene.file_menu.autosave_directory = _files.autosave_directory
	scene.file_menu.set_opened_path(path)
	var changed := get_tree().change_scene_to_node(scene)
	if changed != OK:
		scene.free()
		OS.alert(error_string(changed), "開啟舊檔")


func _reset_content(next: Page) -> void:
	page = next
	if _content != null:
		remove_child(_content)
		_content.queue_free()
	_content = Control.new()
	_settings_preview = null
	_force_map = null
	_force_roster = null
	_content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_content)
	_backdrop = StartupBackdrop.new()
	_content.add_child(_backdrop)
	_fit_startup()
	_layers.clear()
	if page not in [Page.TITLE, Page.MOVIE, Page.TITLE_MOVIES]:
		_show_background()


func _show_background() -> void:
	var heading_in_page := page in [Page.CONFIGURATION, Page.FORCE_LIST, Page.FORCE_MAP,
		Page.OPTIONS, Page.ADVANCED, Page.BATTLE_SETTINGS, Page.CONFIRMATION]
	for spec: Dictionary in _art["background"]:
		match int(spec["graphic"]):
			3652, 3620:
				_backdrop.add_border(_texture(spec["frames"][0]), _point(spec["position"]).y, heading_in_page)
			3638:
				if page == Page.NEW_FORCES:
					var court := _animated_layer(spec, _backdrop)
					court.anchor_left = 0.5
					court.anchor_right = 0.5
					court.position.x = _point(spec["position"]).x + _content.position.x
			_:
				_animated_layer(spec, _backdrop.sky)


func _animated_layer(spec: Dictionary, parent: Control = _content) -> TextureRect:
	var frames: Array = spec["frames"]
	var picture := _picture(_texture(frames[0]), _point(spec["position"]), parent)
	if int(spec.get("graphic", -1)) == 3000:
		_backdrop.set_title(picture.texture)
	if spec["blend_add"]:
		var material := CanvasItemMaterial.new()
		material.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
		picture.material = material
	_layers.append({"node": picture, "frames": frames, "interval": int(spec["interval_ms"]),
		"index": 0, "last_tick": WindowPlayback.playback_msec()})
	return picture


func _picture(texture: Texture2D, point: Vector2, parent: Control = _content) -> TextureRect:
	var picture := TextureRect.new()
	picture.texture = texture
	picture.position = point
	picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(picture)
	return picture


func _button(spec: Dictionary, alpha_hit := true) -> CampaignButton:
	var button := CampaignButton.new()
	var states: Array = spec["states"]
	button.position = _point(spec["position"])
	button.texture_normal = _texture(states[0])
	button.texture_hover = _texture(states[1])
	button.texture_focused = button.texture_hover
	button.texture_pressed = _texture(states[2])
	if states.size() > 3:
		button.texture_disabled = _texture(states[3])
	if alpha_hit:
		var mask := BitMap.new()
		mask.create_from_image_alpha(button.texture_normal.get_image())
		button.texture_click_mask = mask
	_content.add_child(button)
	return button


func _texture(filename: String) -> Texture2D:
	var path := (_setup_directory if _setup["sha256"].has(filename) else ASSETS) + filename
	if not _textures.has(path):
		# Keep one full-size background per page, not one per ruler.
		# Existing controls retain their own reference through the transition.
		var page_type := filename.left(filename.rfind("_"))
		var setup_page := page_type == "configuration" or page_type == "force_map"
		if setup_page or page_type == "scenario" or page_type == "confirmation":
			if _page_paths.has(page_type):
				_textures.erase(_page_paths[page_type])
			_page_paths[page_type] = path
		var image: Image
		if setup_page and FileAccess.file_exists(path + ".tiles"):
			image = _setup_image(path, FileAccess.get_file_as_bytes(path + ".tiles"), _setup_bases)
		else:
			image = OriginalImage.load_png(path)
		_textures[path] = ImageTexture.create_from_image(image)
	return _textures[path]


# The compact pack stores changed 32x32 RGBA tiles against the unselected page.
static func _setup_image(path: String, data: PackedByteArray, bases: Dictionary[String, Image]) -> Image:
	# Cache just the map and configuration backgrounds for the current scenario.
	# Never overlay a ruler on top of the previous ruler's selection.
	var base := path.left(path.rfind("_")) + "_-1.png"
	if not bases.has(base):
		bases[base] = OriginalImage.load_png(base)
	var image: Image = bases[base].duplicate()
	var count := data.decode_u16(0)
	if count == 0:
		return image
	var pixels := data.slice(2 + count * 2).decompress(count * 32 * 32 * 4, FileAccess.COMPRESSION_DEFLATE)
	var strip := Image.create_from_data(32, count * 32, false, Image.FORMAT_RGBA8, pixels)
	for index in count:
		var dest := Vector2i(data[2 + index * 2], data[3 + index * 2]) * 32
		image.blit_rect(strip, Rect2i(0, index * 32, 32, 32), dest)
	return image


static func _point(coordinates: Array) -> Vector2:
	return Vector2(float(coordinates[0]), float(coordinates[1]))
