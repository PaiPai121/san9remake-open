extends CanvasLayer
## Plays a resolved weapon tactic on the original 1024×768 stage.

signal finished(error: Error)

const CaptionPasses = preload("res://presentation/battle/caption_passes.gd")
const Art = preload("res://presentation/battle/weapon_closeup_art.gd")
const WindowPlayback := preload("res://presentation/desktop_window.gd")
const Stage = preload("res://presentation/battle/weapon_closeup_stage.gd")
const Troops = preload("res://presentation/battle/weapon_closeup_troops.gd")
const ArrowFlight = preload("res://presentation/battle/arrow_flight.gd")
const Backdrop = preload("res://presentation/battle/closeup_backdrop.gd")
const Surface = preload("res://scripts/original/software_surface.gd")
const OriginalAudio = preload("res://scripts/original/audio_data.gd")
const MapEffects = preload("res://presentation/map/siege_effects.gd")
const Preferences = preload("res://presentation/game_preferences.gd")
const Speech = preload("res://presentation/menu/busho_message.gd")
const Cover = preload("res://presentation/battle/closeup_cover.gd")

const SIZE := Art.STAGE_SIZE
const BACKDROP_TINT := 0x0864
const BACKDROP_WEIGHT := 217
const CHARGE := [0, 1, 2, 3, 4, 5, 14, 15]
const MOUNTED_START := Vector2i(560, 456)
const MOUNTED_END := Vector2i(160, 256)
const MOUNTED_STRIDE := Vector2i(-18, -9)
const MOUNTED_TRAVEL_TICKS := 23
const MOUNTED_ENTRY_X := 488
const MOUNTED_FADE_TICKS := 8
const MOUNTED_DUST_DEPTH := 203
const MOUNTED_DUST_OFFSETS: Array[Vector2i] = [
	Vector2i(4, 62), Vector2i(42, 62), Vector2i(22, 29), Vector2i(61, 29),
]
const MOUNTED_BOW_ANCHORS := [Vector2i(43, 19), Vector2i(65, 47), Vector2i(79, 13), Vector2i(24, 50)]
const CHARGE_DISTANCE := {0: 168, 1: 168, 2: 168, 3: 146, 4: 78, 5: 78, 14: 272, 15: 272}
const CHARGE_SPEED := {0: [8, 12], 1: [10, 12], 2: [12, 12], 3: [11, 15],
	4: [13, 15], 5: [15, 15], 14: [12, 18], 15: [12, 18]}
const CHARGE_STOP_MS := 6000
const IDLE_INTERVAL_MS := 125
const FLAG_INTERVAL_MS := 142
const VOLLEY_POSE_FRAMES := 8
const DEFENCE_POSE_FRAMES := 8
const ARROW_TRAIL_OPACITY := 192
const ARROW_TRAIL_FADE_STEP := 12
const ARROW_TRAIL_MIN_OPACITY := 71
const SHIP_WAKE_BLEND := 0xa604
const SHIP_SINK_BLEND := 0x9904
const SHIP_WATER_OFFSETS := [Vector2i(2, 48), Vector2i(7, 49), Vector2i(-7, 69), Vector2i(-21, 91)]
const SHIP_SINK_OFFSETS := [Vector2i(-35, -33), Vector2i(-46, -30), Vector2i(-102, -94), Vector2i(-130, -135)]
const SHIP_SINK_FRAMES := 8
const CONTACT_SPLASH_MS := 62
const DRIFT_SPLASH_MS := 250
const DRIFT_SPLASH_VECTORS := [Vector2i(-4, 16), Vector2i(-12, -2)]
const FOLLOW_THROUGH_STEP_MS := 32
const DEFEAT_FADE_TICK := 8
const DEFEAT_HIDE_TICK := DEFEAT_FADE_TICK + 7
const SCENE_POLL_MS := 16
const LAND_EFFECT_FOREGROUND := 305
const LAND_PARTICLE_MS := 100
const PARTICLE_PENDING := -1
const PARTICLE_ENDED := -2
const CHARGE_FLASH_OFFSETS := [
	[Vector2i(13, 20), Vector2i(9, -9), Vector2i(-2, 4), Vector2i(27, 13), Vector2i(34, -5)],
	[Vector2i(49, 6), Vector2i(34, -18), Vector2i(17, 21), Vector2i(5, 5), Vector2i(19, -12), Vector2i(38, -14), Vector2i(31, 1)],
]
const RESISTED_POINTS := [
	[Vector2i(413, 60), Vector2i(520, 113), Vector2i(627, 166)],
	[Vector2i(438, -148), Vector2i(548, -97), Vector2i(669, -39)],
	[Vector2i(372, -57), Vector2i(544, 32), Vector2i(724, 121)],
]
const RESULT_POINTS := [Vector2i(694, 113), Vector2i(644, 204), Vector2i(624, 264), Vector2i(733, 144)]
const DIGIT_TICK_MS := 10
const DIGIT_WRAP := 39
const HIT_INTERVAL_MS := 250
const HIT_FLASH_TICK_MS := 100
const HIT_DIGIT_TICK_MS := 48
const FIRST_HIT_AUDIO := 4
const MAX_HITS := 8
const FIRST_CLASH_AUDIO := FIRST_HIT_AUDIO + MAX_HITS
const CLASH_AUDIO_COUNT := 5
const RESULT_AUDIO := FIRST_CLASH_AUDIO + CLASH_AUDIO_COUNT
const RESULT_HOLD_MS := 500
const COVER_INTERVAL_MS := 125
const COVER_STEP := 32
const REVEAL_START := 224
const EXIT_WAIT_MS := 4000
const CRITICAL_DELAY_MS := 3500
const CINEMATIC_FRAME_MS := 300
const CINEMATIC_FADE_MS := 100
const CINEMATIC_FADE_STEP := 32
const ARROW_CINEMATIC := 16
const COMMANDERS := [
	[Vector2i(304, 416), Vector2i(400, 464), Vector2i(208, 368), Vector2i(496, 512), Vector2i(112, 320)],
	[Vector2i(304, 416), Vector2i(368, 448), Vector2i(240, 384), Vector2i(432, 480), Vector2i(176, 352)],
]

enum Phase { FADE_IN, ACTION, ARROW, HITS, RESULT, RESULT_HOLD, REACTION, EXIT }
enum ParticlePlayback { LOOP, ONCE, FINISH_ON_LAST_FRAME }

var active: bool:
	get: return _phase >= 0

var _phase := -1
var _playback_sample_us := 0
var _phase_resume_us := 0
var _time := 0.0
var _field_usec := 0
var _idle_refresh_ms := 0
var _flag_refresh_ms := 0
var _idle_frame := 0
var _wake_frame := 0
var _volley_water: Dictionary[int, PackedByteArray] = {}
var _volley_poses := PackedInt32Array()
var _volley_canvas := PackedByteArray()
var _web_formations: JavaScriptObject
var _ship_warmup_frame := 0
var _flag_frame := 0
var _commander_phases := PackedByteArray()
var _cover_weight := 0
var _cover_elapsed_usec := 0
var _impact_time := 0.0
var _hit_usec := 0
var _last_hit_poll_ms := 0
var _frame_dirty := false
var _last_cue := -1
var _paused_for_speech := false
var _held_buttons := 0
var _held_keys: Dictionary[int, bool] = {}
var _playback_buttons := 0
var _cinematic_id := -1
var _cinematic_frame := -1
var _cinematic_weight := 255
var _cinematic_elapsed_usec := 0
var _arrow_fade_armed := false
var _arrow_time := 0.0
var _mounted_riders: Array[Dictionary] = []
var _last_action_poll_ms := 0
var _mounted_sound_level := 0
var _charge_sound_levels := Vector2i.ZERO
var _arrows: Array[Dictionary] = []
var _first_flying_arrow := 0
var _next_flight_ms := 0
var _arrow_trails: Array[Dictionary] = []
var _next_trail_ms := 0
var _volley_shooters: Array[Dictionary] = []
var _volley_remaining := 0
var _volley_batch_size := 0
var _volley_next_shooter := 0
var _volley_wait_usec := 0
var _last_volley_poll_ms := 0
var _volley_sound_pending := false
var _charge_contact := INF
var _charge_started := false
var _charge_rear_started := false
var _charge_stop_at := INF
var _charge_end := 0.0
var _naval_spray: Dictionary[int, Array] = {}
var _land_particles: Dictionary[int, Array] = {}
var _clash_count := 0
var _scene: Dictionary
var _index: int
var _families: Array[int] = []
var _sides: Array[Array] = []
var _troop_draw_order: Array[Array] = []
var _garrisons: Array[int] = []
var _hits: Array[Dictionary] = []
var _impact_amounts: Array[int] = []
var _result_digits := PackedInt32Array()
var _rolling_column := 0
var _rolling_row := 0
var _last_result_refresh_ms := 0
var _tower_overlays: Array[Dictionary] = []
var _captions: Array[Dictionary] = []
var _plate_cache: Dictionary[int, CaptionPasses] = {}
var _opening_speech: Array[Dictionary] = []
var _arrow_speech: Array[Dictionary] = []
var _reaction_speech: Array[Dictionary] = []
var _pending_stage_layers: Array[Dictionary] = []
var _landscape: PackedByteArray
var _previous_words := PackedByteArray()
var _script_rgb := PackedByteArray()
var _art := Art.new()
var _surface: Surface
var _audio := OriginalAudio.new()
var _waves: Dictionary
var _channels: Array[AudioStreamPlayer] = []
var _rng := RandomNumberGenerator.new()
var _root := Control.new()
var _cover := Cover.new()
var _web_screen: Backdrop.WebScreen
var _frame: ImageTexture
var _speech := Speech.new()
var _field_font := San9FontData.new()
var _field_text := San9TextLayout.new()
var _map_effects: MapEffects
var _flag_art: BuildingArt


func setup(font: OriginalFont, map_effects: MapEffects, flag_art: BuildingArt, alternate_portraits: Dictionary = {}) -> void:
	layer = 47
	_map_effects = map_effects
	_flag_art = flag_art
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_STOP
	_web_screen = Backdrop.configure_screen(_root)
	_root.draw.connect(_draw_screen)
	add_child(_root)
	_root.add_child(_cover)
	_root.hide()
	add_child(_speech)
	_speech.setup(font)
	_speech.captured_mouse_release.connect(release_playback_button)
	_speech.alternate_portraits = alternate_portraits
	_speech.closed.connect(_speech_closed)
	for channel in RESULT_AUDIO + 1:
		var player := AudioStreamPlayer.new()
		player.bus = Preferences.EFFECTS_BUS
		_channels.append(player)
		add_child(player)


func prefetch_tables() -> void:
	if _web_screen != null and _art._data.is_empty():
		JavaScriptBridge.get_interface("san9Backdrop").prefetchWeaponTables()


func check(scene: Dictionary) -> Error:
	# Metadata is populated before the original sound table passes validation.
	if _audio._bundle == null:
		var error := _audio.load_bundle()
		if error != OK:
			return error
	if _art._data.is_empty():
		var error := _art.load_original(_flag_art._map_art_index if _flag_art != null else null)
		if error != OK:
			return error
	if _field_text.metadata.is_empty():
		var error := _field_text.load_rules()
		if error != OK:
			return error
	var font_error := Backdrop.ensure_font(_field_font)
	if font_error != OK:
		return font_error
	var index := _closeup_index(scene["tactic"])
	var attacker := Troops.family(scene["attacker"], index, true)
	var defender := Troops.family(scene["defender"], index, false)
	return OK if index in range(16) and attacker >= 0 and defender >= 0 else ERR_UNAVAILABLE


func prefetch_scenery(scene: Dictionary, terrain: CampaignTerrain, season: int) -> void:
	_speech.prefetch_speech(scene["opening_speech"] + scene.get("arrow_speech", []) + scene["reaction_speech"])
	var records: Array[int] = []
	var attacker: Dictionary = scene["attacker"]
	var defender: Dictionary = scene["defender"]
	for layer in Stage.layers(season, terrain, attacker, defender, scene["contact"]):
		records.append(layer["image"])
	for layer in Stage.tower_overlays(attacker, defender):
		records.append(layer["image"])
	# Fetch only the participating formations, before their first animation tick.
	var index := _closeup_index(scene["tactic"])
	var garrison := Stage.garrison(attacker)
	if index < 12 or garrison > 0:
		records.append(_art.pose(int(garrison in [1, 2]), 0))
		var flags := {}
		for emblem: int in attacker["emblems"]:
			for part: BuildingArt.Part in _flag_art.flag_parts(Vector2i.ZERO, 0, attacker["color"], emblem, 0):
				var bank := Art.flag_bank(part.graphic)
				if not flags.has(bank):
					flags[bank] = []
				var record := Art.flag_record(part.graphic)
				if record not in flags[bank]:
					flags[bank].append(record)
		for bank: String in flags:
			Backdrop.prefetch(_art._bitmaps, bank, bank, flags[bank])
	var source := Troops.family(attacker, index, true)
	var target := Troops.family(defender, index, false)
	records.append(_art.pose(source, 0))
	records.append(_art.pose(target, 0))
	var actions := [3, 4] if index in CHARGE else [6] if index in [7, 8] else [5]
	for slot: int in actions:
		var pose := _art.pose(source, slot)
		if pose >= 0:
			records.append(pose)
	var effective: bool = scene["result"]["effective"]
	records.append(_art.pose(target, 1))
	if effective:
		records.append(_art.pose(target, 2))
	if source in range(13, 17):
		records.append(_wake_record(source - 13))
	if target >= 19:
		records.append(_wake_record(target - 19))
		if effective:
			records.append(_splash_record(target - 19))
	if index not in CHARGE:
		records.append(_arrow_record(index))
		if index in [7, 8]:
			records.append(123) # Dust from the moving archers.
	elif index >= 14:
		records.append_array([122, 124 if index == 14 else 125])
	else:
		records.append_array([123, _contact_record(index), _arrival_record(index), 137, 138])
	records.append(139 if effective else 140)
	records.append_array([141, 142, 143, 144])
	Backdrop.prefetch(_art._bitmaps, Art.GRAPHICS, Art.PALETTES, records)


func play(scene: Dictionary, terrain: CampaignTerrain, season: int) -> Error:
	var error := check(scene)
	if error != OK:
		return error
	_scene = scene
	_index = _closeup_index(_scene["tactic"])
	_rng.randomize()
	_families.clear()
	_sides.clear()
	_troop_draw_order.clear()
	_garrisons.clear()
	_captions.clear()
	_art.clear_frames()
	for attacking in [true, false]:
		var unit: Dictionary = scene["attacker"] if attacking else scene["defender"]
		var family := Troops.family(unit, _index, attacking)
		var scenery := Stage.garrison(unit)
		var troops := Troops.deploy(_index, family, attacking, scenery, _rng)
		var ship := family in range(13, 17) or family in range(19, 23)
		for actor: Dictionary in troops:
			actor["phase"] = _rng.randi_range(0, 7)
			if ship:
				actor["wake_phase"] = _rng.randi_range(0, 7)
		_families.append(family)
		_sides.append(troops)
		_troop_draw_order.append(Troops.draw_order(troops))
		_garrisons.append(scenery)
		_add_captions(unit, attacking)
	_commander_phases.resize(scene["attacker"]["emblems"].size())
	for i in _commander_phases.size():
		_commander_phases[i] = _rng.randi_range(0, 7)
	_tower_overlays = Stage.tower_overlays(scene["attacker"], scene["defender"])
	if _web_screen != null:
		_prefetch_sounds()
	_opening_speech.assign(scene["opening_speech"])
	_arrow_speech.assign(scene.get("arrow_speech", []))
	# A fast advance can dismiss the warning before the next browser frame.
	if not _arrow_speech.is_empty():
		_prefetch_cinematic(ARROW_CINEMATIC)
	_reaction_speech.assign(scene["reaction_speech"])
	if _surface == null:
		_surface = Art.FormationSurface.new(SIZE, false) if OS.has_feature("web") else Surface.new(SIZE)
	_pending_stage_layers = Stage.layers(season, terrain, scene["attacker"], scene["defender"], scene["contact"])
	_hits.clear()
	_prepare_hit_amounts()
	_reset_projectiles()
	_naval_spray.clear()
	_land_particles.clear()
	_clash_count = 0
	_arrow_time = 0.0
	_last_action_poll_ms = 0
	_charge_sound_levels = Vector2i.ZERO
	if _index in [7, 8]:
		_prepare_mounted_bow()
	elif _index in CHARGE:
		_prepare_charge()
	elif not scene.get("scripted_arrow", false):
		_prepare_volley()
	_field_usec = 0
	_idle_refresh_ms = 0
	_flag_refresh_ms = 0
	_idle_frame = 0
	_ship_warmup_frame = 0
	_wake_frame = 0
	_flag_frame = 0
	_cover_elapsed_usec = 0
	_set_cover(0)
	_impact_time = 0.0
	_hit_usec = 0
	_last_hit_poll_ms = 0
	_cinematic_id = -1
	_frame_dirty = true
	_frame = null
	_map_effects.begin_map_audio_fade()
	_set_phase(Phase.FADE_IN)
	# The transparent entrance must take pointer input before the map is captured.
	_root.show()
	_root.queue_redraw()
	get_viewport().update_mouse_cursor_state()
	if DisplayServer.get_name() == "headless":
		_prepare_landscape(null)
	else:
		# Wait for the unoccluded map to be drawn, including after a previous close-up.
		RenderingServer.frame_post_draw.connect(_capture_backdrop, CONNECT_ONE_SHOT)
	return OK


func _capture_backdrop() -> void:
	_prepare_landscape(get_viewport().get_texture().get_image())


func _prepare_landscape(backdrop: Image) -> void:
	var layers: Array[Dictionary] = []
	for entry: Dictionary in _pending_stage_layers:
		layers.append({"sprite": _art.frame(entry["image"]), "position": entry["position"]})
	var canvas := Backdrop.draw(_surface, backdrop, BACKDROP_TINT, BACKDROP_WEIGHT, layers)
	# Shore volleys also blend wakes, hull shadows and sinking splashes.
	var dense_layers := _index in CHARGE or _index in [11, 12, 13] or _families[1] >= 19
	if canvas != null and _surface is Art.FormationSurface and dense_layers:
		_web_formations = canvas
		_web_formations.freeze()
	_pending_stage_layers.clear()
	_landscape = _surface.words
	_playback_sample_us = Time.get_ticks_usec()
	_root.queue_redraw()


func stop() -> void:
	if not active:
		return
	_phase = -1
	if RenderingServer.frame_post_draw.is_connected(_capture_backdrop):
		RenderingServer.frame_post_draw.disconnect(_capture_backdrop)
	_pending_stage_layers.clear()
	if _web_screen != null:
		_web_screen.clear_cutin()
	_root.hide()
	_speech._root.hide()
	_paused_for_speech = false
	for player: AudioStreamPlayer in _channels:
		player.stop()
	_map_effects.finish_map_audio_fade()
	_scene = {}
	_frame = null
	_surface = null
	_sides.clear()
	_troop_draw_order.clear()
	_volley_shooters.clear()
	_hits.clear()
	_landscape = PackedByteArray()
	_web_formations = null
	_clear_volley_layers()
	_plate_cache.clear()
	_previous_words = PackedByteArray()
	_script_rgb = PackedByteArray()
	_reset_projectiles()
	_mounted_riders.clear()
	_naval_spray.clear()
	_land_particles.clear()
	_art.clear_frames()


func _ready() -> void:
	get_viewport().size_changed.connect(_cancel_mouse_press)


## A previous overlay can consume the release before this layer receives it.
func release_playback_button(button: MouseButton) -> void:
	_playback_buttons &= ~(1 << (button - 1))


func _cancel_mouse_press() -> void:
	# Keep release capture so a late button-up cannot open the map menu.
	_playback_buttons = 0


func _notification(what: int) -> void:
	if what in [NOTIFICATION_WM_WINDOW_FOCUS_OUT, NOTIFICATION_WM_MOUSE_EXIT, NOTIFICATION_PAUSED]:
		_cancel_mouse_press()
	elif what == NOTIFICATION_UNPAUSED:
		_playback_sample_us = Time.get_ticks_usec()


func _process(_engine_delta: float) -> void:
	if not active or _landscape.is_empty():
		return
	var now := Time.get_ticks_usec()
	# A refresh can arrive after the engine measured its process delta.
	var elapsed := (now - _playback_sample_us) * Engine.time_scale / 1000000.0
	# A click or dialogue close can start a phase between two refreshes.
	var phase_elapsed := (now - maxi(_playback_sample_us, _phase_resume_us)) * Engine.time_scale / 1000000.0
	_playback_sample_us = now
	_advance_playback(elapsed, phase_elapsed)


func _advance_playback(delta: float, phase_elapsed := INF) -> void:
	if not active or not _pending_stage_layers.is_empty():
		return
	var primary := _playback_pressed(MOUSE_BUTTON_LEFT)
	var secondary := _playback_pressed(MOUSE_BUTTON_RIGHT)
	var fast := primary or secondary
	var phase_delta := minf(delta, phase_elapsed)
	var speed := 3.0 if fast else 1.0
	var cover_changed := _advance_cover(delta, fast)
	# Prepare one caption per fade frame without changing the visible canvas.
	# On reveal the cache still checks for troops crossing either corner.
	if _phase == Phase.FADE_IN and _web_screen != null and _plate_cache.size() < 2:
		var background := Image.create_from_data(SIZE.x, SIZE.y, false, Image.FORMAT_RG8, _landscape)
		_draw_plate(background, 141 + _plate_cache.size(), true)
	elif _phase == Phase.FADE_IN and _web_formations != null and _index in [12, 13] and _ship_warmup_frame < 8:
		# Decode one idle pose per fade frame. Fast reveals draw any remaining
		# poses on demand, without waiting or advancing the animation clock.
		for family: int in _families:
			if family in range(13, 17) or family in range(19, 23):
				_art.frame(_art.pose(family, 0), _ship_warmup_frame)
		_ship_warmup_frame += 1
	if _phase > Phase.FADE_IN:
		_advance_idle_animation(delta)
		if cover_changed:
			_channels[0].volume_db = _volume_for_percent((256 - _cover_weight) * 100 / 256)
	if _phase >= Phase.RESULT or (_phase == Phase.HITS and not _paused_for_speech):
		var hit_delta := phase_delta if _phase == Phase.HITS else delta
		_impact_time += hit_delta * speed
		_age_hits(hit_delta, fast)
	# A late final volley can still be drawing its bows when the hit phase
	# begins. Keep the shooters' clocks running even before the first arrow.
	if _phase > Phase.ACTION and _index not in CHARGE and not _scene.get("scripted_arrow", false):
		_advance_ranged_animation(delta, fast)
	if _advance_cinematic(phase_delta if _phase == Phase.ARROW else delta, fast):
		_play_sound(3, _art.cinematic(_cinematic_id)["sound"])
	if _paused_for_speech:
		_update_frame()
		return
	var real_action_clock := _phase == Phase.ACTION and (_index in CHARGE or _index in [7, 8])
	_time += phase_delta if real_action_clock or _phase in [Phase.RESULT_HOLD, Phase.EXIT] else phase_delta * speed
	match _phase:
		Phase.FADE_IN:
			if cover_changed:
				_map_effects.fade_map_audio(_cover_weight)
			elif _cover_weight == 255:
				_set_cover(REVEAL_START)
				_play_sound(0, 162 if _scene["contact"] else 163, true, _volume_for_percent(0))
				_set_phase(Phase.ARROW if _scene.get("scripted_arrow", false) else Phase.ACTION)
		Phase.ACTION:
			if _index not in CHARGE:
				_advance_ranged_animation(phase_delta, fast)
			var moving := _index in CHARGE or _index in [7, 8]
			var done := false
			if moving:
				if _index in CHARGE:
					_advance_charge_approach(fast)
					_advance_charge_contacts()
				done = _advance_action_cues(fast)
				if done:
					_stop_audio(1)
					_stop_audio(2)
			else:
				var previous_cue := _last_cue
				done = _advance_volley(phase_delta, fast)
				if _last_cue != previous_cue:
					_play_sound(RESULT_AUDIO if _last_cue % 2 == 0 else 2, _impact_sound())
			if done:
				_set_phase(Phase.ARROW if _scene["result"].get("officer_hit", {}).has("reported_health") else Phase.HITS)
		Phase.ARROW:
			if _cinematic_id < 0:
				_set_phase(Phase.HITS)
		Phase.HITS:
			if _advance_hits(fast):
				_set_phase(Phase.RESULT)
		Phase.RESULT:
			_advance_result(fast)
		Phase.RESULT_HOLD:
			if fast_timer_due(_elapsed_ms(_time), RESULT_HOLD_MS, fast):
				_set_phase(Phase.REACTION)
		Phase.EXIT:
			if exit_ready(_elapsed_ms(_time), primary, secondary):
				stop()
				finished.emit(OK)
				return
	_update_frame()


static func _elapsed_ms(seconds: float) -> int:
	# Restore the clock's microsecond precision before truncating to whole milliseconds.
	return roundi(seconds * 1000000.0) / 1000


static func exit_ready(milliseconds: int, primary: bool, secondary: bool) -> bool:
	return primary or milliseconds > (EXIT_WAIT_MS / 3 if secondary else EXIT_WAIT_MS)


func _advance_idle_animation(delta: float) -> void:
	_field_usec += roundi(delta * 1000000.0)
	var now := _field_usec / 1000
	var elapsed := now - _idle_refresh_ms
	var troop_tick := elapsed >= IDLE_INTERVAL_MS
	if troop_tick:
		_idle_refresh_ms = now
		_idle_frame = (_idle_frame + 1) % 8
		# The water animation takes the elapsed frame count from the timer.
		_wake_frame = (_wake_frame + elapsed / IDLE_INTERVAL_MS) % 8
		# A defender keeps the troop clock when switching between idle and defence.
		if _phase >= Phase.ACTION:
			for actor: Dictionary in _sides[1]:
				if not actor.has("defence_frame"):
					continue
				# Cavalry pushes the guard back on the outgoing pose, including its last step.
				var frame: int = actor["defence_frame"]
				if _index == 4 or (_index == 5 and frame % 2 == 0):
					actor["position"] += Vector2i(2, -1)
				frame += 1
				if frame < DEFENCE_POSE_FRAMES or not actor.get("defence_finishing", false):
					actor["defence_frame"] = frame % DEFENCE_POSE_FRAMES
				else:
					actor.erase("defence_frame")
					actor.erase("defence_finishing")
					actor["phase"] = posmod(_rng.randi_range(0, 7) - _idle_frame, 8)
		_frame_dirty = true
	if now - _flag_refresh_ms >= FLAG_INTERVAL_MS:
		_flag_refresh_ms = now
		_flag_frame = (_flag_frame + 1) % 4
		_frame_dirty = true
	if _phase >= Phase.HITS:
		_advance_defeat_animation(now, troop_tick)


func _advance_defeat_animation(now: int, troop_tick: bool) -> void:
	var ship := _families[1] >= 19
	for actor: Dictionary in _sides[1]:
		if not actor.has("defeat_frame") or int(actor["defeat_frame"]) >= DEFEAT_HIDE_TICK:
			continue
		# The troop takes one pose or fade step per poll. A splash starts its own clock.
		if troop_tick:
			actor["defeat_frame"] += 1
		if not ship or int(actor["sinking_frame"]) >= SHIP_SINK_FRAMES:
			continue
		var elapsed := now - int(actor["sinking_refresh_ms"])
		if elapsed >= IDLE_INTERVAL_MS:
			actor["sinking_refresh_ms"] = now
			actor["sinking_frame"] += elapsed / IDLE_INTERVAL_MS
			_frame_dirty = true


func _update_frame() -> void:
	if not active:
		return
	if _phase >= Phase.ACTION:
		var now_ms := _field_usec / 1000
		if _phase >= Phase.HITS and _index in [5, 15]:
			_advance_charge_follow_through(now_ms)
		if not _naval_spray.is_empty():
			_advance_particles(_naval_spray, now_ms, _charge_effect_time())
		if not _land_particles.is_empty():
			_advance_particles(_land_particles, now_ms, _arrow_time if _index in [7, 8] else _charge_effect_time())
	# The cover and speech draw independently of the RGB555 battlefield.
	if _phase > Phase.FADE_IN and _frame_dirty:
		_compose()
		_frame_dirty = false
		_root.queue_redraw()


func _playback_pressed(button: MouseButton) -> bool:
	return (_playback_buttons & (1 << (button - 1))) != 0 and Input.is_mouse_button_pressed(button)


func _input(event: InputEvent) -> void:
	# A touch that closed the exit screen already sent its emulated press.
	if event is InputEventScreenTouch and event.pressed and (_held_buttons & MOUSE_BUTTON_MASK_LEFT):
		get_viewport().set_input_as_handled()
		return
	if event is InputEventMouseMotion:
		# Letterbox margins are inside the OS window, so they send no mouse exit.
		if _playback_buttons and not get_viewport().get_visible_rect().has_point(event.position):
			_cancel_mouse_press()
		return
	if event.is_pressed() and (not WindowPlayback.focused or (event is InputEventMouseButton and not WindowPlayback.pointer_inside)):
		return
	# A fast-forward press can outlive the close-up and its final execution day.
	if event is InputEventMouseButton and event.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]:
		var mask: int = 1 << (event.button_index - 1)
		var captured := (_held_buttons & mask) != 0
		_held_buttons &= ~mask
		_playback_buttons &= ~mask
		if not event.pressed or event.is_canceled():
			if captured:
				get_viewport().set_input_as_handled()
			return
		if not get_viewport().get_visible_rect().has_point(event.position):
			return
		# A press during dialogue can still be held when playback resumes.
		_playback_buttons |= mask
		if not active or _paused_for_speech:
			return
		_held_buttons |= mask
		if _phase == Phase.RESULT:
			_phase_resume_us = Time.get_ticks_usec()
			_set_phase(Phase.RESULT_HOLD)
		elif _phase == Phase.EXIT and event.button_index == MOUSE_BUTTON_LEFT:
			stop()
			finished.emit(OK)
		get_viewport().set_input_as_handled()
	elif event is InputEventKey:
		# Companion shortcuts fire on release, including after the day rolls over.
		if not event.is_pressed() or event.echo:
			if _held_keys.has(event.keycode):
				if not event.is_pressed():
					_held_keys.erase(event.keycode)
				get_viewport().set_input_as_handled()
			return
		_held_keys.erase(event.keycode)
		if not active or _paused_for_speech:
			return
		# Outside dialogue, only the mouse controls playback.
		_held_keys[event.keycode] = true
		get_viewport().set_input_as_handled()


func _set_phase(phase: Phase) -> void:
	var ended_arrow := _phase == Phase.ARROW
	_phase = phase
	_time = 0.0
	_last_cue = -1
	match phase:
		Phase.ACTION:
			if _scene["result"]["critical"]:
				_prefetch_cinematic(_index)
				_start_cinematic(_index, true)
			_next_opening_speech()
		Phase.ARROW:
			_stop_audio(1)
			_open_speech(_arrow_speech[0])
		Phase.HITS:
			_clear_volley_layers()
			if ended_arrow:
				_open_speech(_arrow_speech[1])
			else:
				_begin_hits()
		Phase.RESULT:
			_prepare_result_roll()
		Phase.RESULT_HOLD:
			# A click can settle every digit between two field animation ticks.
			_frame_dirty = true
			_stop_audio(RESULT_AUDIO)
			_play_sound(3, 119 if _scene["result"]["effective"] else 118)
		Phase.REACTION:
			_stop_audio(RESULT_AUDIO)
			_next_reaction_speech()
		Phase.EXIT:
			_stop_audio(RESULT_AUDIO)


func _open_speech(line: Dictionary) -> void:
	var variants: Array = line["variants"]
	var text := String(variants[_rng.randi_range(0, variants.size() - 1)]).hex_decode() + PackedByteArray([0])
	_paused_for_speech = _speech.open_speech(text, line["portrait"], line["name"], line["force"], 170, Preferences.message_seconds())
	if not _paused_for_speech:
		stop()
		finished.emit(ERR_INVALID_DATA)


func _speech_closed() -> void:
	_phase_resume_us = Time.get_ticks_usec()
	_paused_for_speech = false
	if _phase == Phase.ACTION:
		_next_opening_speech()
	elif _phase == Phase.ARROW:
		_start_cinematic(ARROW_CINEMATIC, false)
		_play_sound(3, _art.cinematic(ARROW_CINEMATIC)["sound"])
	elif _phase == Phase.HITS:
		if _scene.get("scripted_arrow", false):
			_set_phase(Phase.REACTION)
		else:
			_begin_hits()
	elif _phase == Phase.REACTION:
		_next_reaction_speech()


func _next_opening_speech() -> void:
	if _opening_speech.is_empty():
		if _index in [7, 8]:
			_play_sound(1, _approach_sound(), true, _volume_for_percent(0))
			_play_sound(2, _impact_sound(), true, _volume_for_percent(0))
		elif _index in CHARGE:
			_play_sound(1, _approach_sound(), true, _volume_for_percent(0))
	else:
		_open_speech(_opening_speech.pop_front())


func _next_reaction_speech() -> void:
	if _reaction_speech.is_empty():
		_set_phase(Phase.EXIT)
	else:
		_open_speech(_reaction_speech.pop_front())


func _begin_hits() -> void:
	if _scene["result"]["effective"]:
		if _index in [5, 15]:
			_prepare_charge_follow_through(_playback_pressed(MOUSE_BUTTON_LEFT) or _playback_pressed(MOUSE_BUTTON_RIGHT))
		_play_sound(1, _defeat_sound())


func _defeat_sound() -> int:
	return 95 if _families[1] in [19, 20] else 96 if _families[1] in [21, 22] else 94


static func defeat_chance(milliseconds: int, defenders: int) -> int:
	return mini(milliseconds / (defenders + 10), 100)


func _mark_defeats(chance: int) -> void:
	var ship := _families[1] >= 19
	var now := _field_usec / 1000
	for actor: Dictionary in _sides[1]:
		if not actor.has("defeat_frame") and (chance == 100 or _rng.randi_range(0, 99) < chance):
			actor.erase("defence_frame")
			actor.erase("defence_finishing")
			actor["defeat_frame"] = 0
			if ship:
				actor["sinking_frame"] = 0
				actor["sinking_refresh_ms"] = now
			_frame_dirty = true


func _clear_volley_layers() -> void:
	if _web_formations != null:
		_web_formations.volley = null
	_volley_water.clear()
	_volley_poses.clear()
	_volley_canvas.clear()


func _draw_formations(web_volley := false) -> void:
	# Stationary volleys keep positions and depth fixed. On WebKit, avoid
	# resubmitting the formation while only flashes or damage digits change.
	var impacts := _web_formations != null and _phase >= Phase.HITS
	var stationary := not _surface.has_native_pixels() and _index in [6, 9, 10, 11, 12, 13] and (_phase == Phase.ACTION or impacts)
	var cache_water := stationary and _index in [12, 13] and _web_formations == null
	if stationary:
		var poses := PackedInt32Array([_wake_frame, _idle_frame])
		for shooter: Dictionary in _sides[0]:
			poses.append(shooter.get("volley_frame", -1))
			poses.append(shooter.get("volley_idle_frame", -1))
		for target: Dictionary in _sides[1]:
			poses.append(target.get("defence_frame", -1))
			if impacts:
				poses.append(target.get("defeat_frame", -1))
				poses.append(target.get("sinking_frame", -1))
		if poses == _volley_poses:
			if web_volley:
				_surface.canvas = _web_formations
				_web_formations.restoreVolley()
			else:
				OriginalImage.restore_rgb555(_surface, _volley_canvas)
			return
		_volley_poses = poses
	var web := _web_formations != null and _surface is Art.FormationSurface
	if cache_water and _volley_water.has(_wake_frame):
		OriginalImage.restore_rgb555(_surface, _volley_water[_wake_frame])
	else:
		if web:
			_surface.canvas = _web_formations
			_web_formations.reset()
		else:
			OriginalImage.restore_rgb555(_surface, _landscape)
		_draw_troops(0, true)
		_draw_troops(1, true)
		if cache_water:
			_volley_water[_wake_frame] = _surface.words.duplicate()
	_draw_troops(1)
	_draw_troops(0)
	if _index in [7, 8] and not _mounted_riders.is_empty():
		_draw_mounted_bow()
	elif not _land_particles.is_empty():
		_draw_particles(_land_particles, LAND_EFFECT_FOREGROUND)
	if web_volley:
		_draw_roofs()
		_web_formations.saveVolley()
		return
	if web:
		_surface.canvas = null
		_surface._words = JavaScriptBridge.js_buffer_to_packed_byte_array(_web_formations.words)
	# During a volley the roofs occlude the troops but sit below the arrows.
	# Once impacts start they must cover each new flash before digits are drawn.
	if _phase == Phase.ACTION:
		_draw_roofs()
	if stationary:
		_volley_canvas = _surface.words.duplicate()


func _draw_roofs() -> void:
	for entry: Dictionary in _tower_overlays:
		Art.draw(_surface, _art.frame(entry["image"]), entry["position"], 0x40, true)


func _draw_battlefield() -> void:
	_draw_formations()
	if _phase >= Phase.HITS:
		_draw_hit_flashes()
	if _phase != Phase.ACTION:
		_draw_roofs()
	if _phase >= Phase.HITS and _scene["result"]["effective"]:
		_draw_hit_numbers()


func _compose() -> void:
	# In the action phase the arrow trails sit directly above the roofs.
	# Keep both passes on one browser canvas until the last arrow is drawn.
	var web_volley := _web_formations != null and _phase == Phase.ACTION and _index in [11, 13]
	if web_volley:
		_draw_formations(true)
	else:
		_draw_battlefield()
	if _arrow_time > 0.0:
		_draw_projectiles()
	if web_volley:
		_surface.flush_arrows()
		_surface.canvas = null
		_surface._words = JavaScriptBridge.js_buffer_to_packed_byte_array(_web_formations.words)
	_draw_commanders()
	_draw_nameplates()
	var show_total: bool = _phase >= Phase.RESULT and not _scene.get("scripted_arrow", false)
	_draw_cinematic(show_total)
	if show_total:
		_draw_total()
	if OS.has_feature("web"):
		_frame = Backdrop.upload_rgb555(_frame, _surface)
	else:
		var rgb := _surface.to_rgb8() if _surface.has_native_pixels() else _script_frame_rgb()
		_frame = OriginalImage.present_rgb8(_frame, SIZE, rgb)


func _script_frame_rgb() -> PackedByteArray:
	# Each repaint starts with a fresh word buffer. Reuse the RGB expansion
	# of unchanged spans, comparing the whole span so erased sprites count too.
	var words := _surface.words
	if _previous_words.is_empty():
		_script_rgb = _surface.to_rgb8()
	else:
		for start in range(0, words.size(), 256):
			if words.slice(start, start + 256) == _previous_words.slice(start, start + 256):
				continue
			var dst := start / 2 * 3
			for offset in range(start, start + 256, 2):
				var word := words.decode_u16(offset)
				_script_rgb[dst] = (word >> 7) & 248
				_script_rgb[dst + 1] = (word >> 2) & 248
				_script_rgb[dst + 2] = (word << 3) & 248
				dst += 3
	_previous_words = words
	return _script_rgb


func _draw_nameplates() -> void:
	var bounds := Rect2i(Vector2i.ZERO, SIZE)
	if _surface.has_native_pixels():
		Art.draw(_surface, _art.frame(141), Vector2i(0, 632), 0x40, true)
		Art.draw(_surface, _art.frame(142), Vector2i(680, 0), 0x40, true)
		for caption: Dictionary in _captions:
			_field_text.draw(_surface, caption["layout"], _field_font, _art._bitmaps, caption["position"], bounds, true)
		return

	var canvas := Image.create_from_data(SIZE.x, SIZE.y, false, Image.FORMAT_RG8, _surface.words)
	_draw_plate(canvas, 141)
	_draw_plate(canvas, 142)
	_surface._words = canvas.get_data()


func _draw_plate(canvas: Image, record: int, prepare_only := false) -> void:
	var bounds := Rect2i(Vector2i.ZERO, SIZE)
	var plate := _art.frame(record)
	var origin := Vector2i(0, 632) if record == 141 else Vector2i(680, 0)
	if not _plate_cache.has(record):
		var passes := CaptionPasses.new()
		passes.area = Rect2i(origin, plate["size"])
		for caption: Dictionary in _captions:
			if caption["plate"] == record:
				_field_text.draw(passes, caption["layout"], _field_font, _art._bitmaps, caption["position"], bounds, true)
		passes.area = passes.area.intersection(bounds)
		_plate_cache[record] = passes
	# Include glyph overhang in the comparison. A passing arrow or actor
	# invalidates the translucent plate and lettering in just this corner.
	if prepare_only:
		_plate_cache[record].prepare(canvas, plate, origin)
	else:
		_plate_cache[record].draw(canvas, plate, origin)


func _draw_screen() -> void:
	if _frame != null:
		_root.draw_texture(_frame, Vector2.ZERO)


func _advance_cover(delta: float, fast: bool) -> bool:
	var closing := _phase == Phase.FADE_IN
	if _cover_weight == (255 if closing else 0):
		return false
	_cover_elapsed_usec += roundi(delta * 1000000.0)
	if not fast_timer_due(_cover_elapsed_usec / 1000, COVER_INTERVAL_MS, fast):
		return false
	# The source records each actual refresh time. A late frame advances
	# one step, and a change of input only changes the next threshold.
	_cover_elapsed_usec = 0
	_set_cover(clampi(_cover_weight + (COVER_STEP if closing else -COVER_STEP), 0, 255))
	return true


func _set_cover(weight: int) -> void:
	_cover_weight = weight
	_cover.set_weight(weight)


func _add_captions(unit: Dictionary, attacking: bool) -> void:
	var force: PackedByteArray = unit["force"]
	force = force + _art.force_suffix()
	var plate := 141 if attacking else 142
	_caption(plate, force, Vector2i(72, 676) if attacking else Vector2i(816, 40))
	_caption(plate, unit["name"], Vector2i(72, 708) if attacking else Vector2i(816, 72))
	if attacking:
		_caption(plate, _scene["tactic_name"], Vector2i(232, 692))


func _caption(plate: int, bytes: PackedByteArray, position: Vector2i) -> void:
	_captions.append({
		"plate": plate,
		"layout": _field_text.layout_bytes(bytes + PackedByteArray([0]), 0, Vector2i.ZERO, 0, 7, 0x4000),
		"position": position,
	})


static func _closeup_index(tactic: int) -> int:
	return tactic - 19 if tactic >= 31 else tactic


func _draw_troops(side: int, wakes_only := false) -> void:
	var family := _families[side]
	var ship := family in range(13, 17) or family in range(19, 23)
	if wakes_only and not ship:
		return
	var charge := _index in CHARGE
	var naval_spray := side == 0 and not wakes_only and not _naval_spray.is_empty()
	var land_charge := charge and side == 0 and not wakes_only and not _land_particles.is_empty()
	if naval_spray:
		_draw_particles(_naval_spray, -1)
	if land_charge:
		_draw_particles(_land_particles, -1)
	var pending_splash := -1
	var splash_origin := Vector2i.ZERO
	for actor: Dictionary in (_sides[side] if wakes_only else _troop_draw_order[side]):
		var at: Vector2i = actor["position"]
		var offset: int = actor["phase"]
		var pose := 0
		var frame: int = actor.get("volley_idle_frame", (_idle_frame + offset) % 8)
		if charge and side == 0 and actor.has("approach") and _phase >= Phase.ACTION:
			var track: PackedVector2Array = actor["approach"]
			var movement_tick: int = actor["charge_tick"]
			var tick := mini(movement_tick, track.size() - 1)
			at += Vector2i(track[tick])
			if not is_finite(actor["clash_start"]):
				pose = 3
				frame = (movement_tick + int(actor["charge_phase"])) % 8
			elif int(actor["clash_frame"]) >= 0:
				pose = 4
				frame = actor["clash_frame"]
			at += Vector2i(actor["clash_offset"])
			if _phase >= Phase.HITS and actor.has("follow_through"):
				var follow: PackedVector2Array = actor["follow_through"]
				var step: int = actor["follow_tick"]
				at += Vector2i(follow[step])
				pose = 3 if step < follow.size() - 1 else 0
				frame = actor["follow_frame"]
		elif side == 0 and actor.has("volley_frame"):
			pose = 5
			frame = actor["volley_frame"]
		if side == 1 and actor.has("defence_frame"):
			pose = 1
			frame = actor["defence_frame"]
		var defeat_tick := int(actor.get("defeat_frame", -1))
		if defeat_tick >= 0:
			pose = 2
			frame = mini(DEFEAT_FADE_TICK - 1, defeat_tick)
		if wakes_only:
			# Moving and clashing ships use spray instead of the attached water layer.
			if pose not in [3, 4] and defeat_tick < DEFEAT_HIDE_TICK:
				_draw_ship_wake(family, (_wake_frame + int(actor["wake_phase"])) % 8, at)
			continue
		if defeat_tick < 0:
			_draw_actor(family, pose, frame, at)
		elif defeat_tick < DEFEAT_HIDE_TICK:
			_draw_actor(family, pose, frame, at, defeat_blend(defeat_tick))
		# A burst is drawn one depth later. The adjacent hull was inserted first.
		if pending_splash >= 0:
			_draw_sinking_splash(family, pending_splash, splash_origin)
		pending_splash = -1
		if ship and defeat_tick >= 0 and int(actor["sinking_frame"]) < SHIP_SINK_FRAMES:
			pending_splash = actor["sinking_frame"]
		splash_origin = at
		if naval_spray:
			_draw_particles(_naval_spray, int(actor["depth"]))
		if land_charge:
			_draw_particles(_land_particles, int(actor["depth"]))
	if pending_splash >= 0:
		_draw_sinking_splash(family, pending_splash, splash_origin)
	if naval_spray:
		_draw_particles(_naval_spray, _sides[0].size())
		_draw_particles(_naval_spray, _sides[0].size() + 1)


static func _wake_record(hull: int) -> int:
	return 129 + maxi(0, hull - 1)


static func _splash_record(hull: int) -> int:
	return 132 + maxi(0, hull - 1)


func _draw_ship_wake(family: int, frame: int, at: Vector2i) -> void:
	var hull := family - (13 if family < 17 else 19)
	Art.draw(_surface, _art.frame(_wake_record(hull), frame), at + SHIP_WATER_OFFSETS[hull], SHIP_WAKE_BLEND, true)


func _draw_sinking_splash(family: int, frame: int, at: Vector2i) -> void:
	var hull := family - 19
	Art.draw(_surface, _art.frame(_splash_record(hull), frame), at + SHIP_SINK_OFFSETS[hull], SHIP_SINK_BLEND, true)


static func defeat_blend(tick: int) -> int:
	if tick < DEFEAT_FADE_TICK:
		return 0
	if tick >= DEFEAT_HIDE_TICK:
		return 1
	return ((DEFEAT_HIDE_TICK - tick) * 32 << 8) | 2


func _draw_actor(family: int, pose: int, frame: int, at: Vector2i, mode := 0x40) -> void:
	var record := _art.pose(family, pose)
	if record < 0:
		record = _art.pose(family, 0)
	Art.draw_actor(_surface, _art.frame(record, frame), at, mode, pose == 2)


func _draw_commanders() -> void:
	if _index >= 12 and _garrisons[0] <= 0:
		return
	var garrison := int(_garrisons[0] in [1, 2])
	var translation := Vector2i(-120, -90) if _garrisons[0] == 1 else Vector2i(-64, 32) if _garrisons[0] == 2 else Vector2i.ZERO
	var attack: Dictionary = _scene["attacker"]
	for i in attack["emblems"].size():
		var at: Vector2i = COMMANDERS[garrison][i] + translation
		_draw_actor(garrison, 0, (_idle_frame + int(_commander_phases[i])) % 8, at)
		var offset := Vector2i(9, -5) if garrison == 0 else Vector2i(-1, -3)
		_draw_commander_flag(at + offset, attack["color"], attack["emblems"][i])


func _draw_commander_flag(anchor: Vector2i, color: int, emblem: int) -> void:
	for part: BuildingArt.Part in _flag_art.flag_parts(anchor, 0, color, emblem, _flag_frame):
		var mode := 0x40 if part.blend == BuildingArt.Blend.ALPHA else 0
		Art.draw(_surface, _art.flag(part), part.position, mode, true)


func _prepare_volley() -> void:
	_volley_remaining = 8 if _index == 11 else 4
	_volley_batch_size = maxi(1, _sides[0].size() / 2) if _index in [10, 11] else _sides[0].size()
	_volley_wait_usec = 0
	_last_volley_poll_ms = 0
	_volley_sound_pending = false
	for actor: Dictionary in _sides[0]:
		actor["volley_starts"] = PackedFloat64Array()
	_select_volley_shooters()


func _select_volley_shooters() -> void:
	var parity := _volley_remaining % 2
	var shooters := _sides[0].filter(func(actor: Dictionary) -> bool:
		return _index not in [10, 11] or int(actor["rank"]) % 2 == parity)
	_volley_shooters.assign(shooters)
	_shuffle_actors(_volley_shooters)
	_volley_next_shooter = 0


func _advance_volley(delta: float, fast: bool) -> bool:
	_volley_wait_usec += roundi(delta * 1000000.0)
	# Shooter batches and sound cues share a scene poll. Arrows already in
	# flight keep their own refresh times, even on a faster display.
	var now_ms := _volley_wait_usec / 1000
	if now_ms - _last_volley_poll_ms <= SCENE_POLL_MS:
		return false
	_last_volley_poll_ms = now_ms
	if _volley_sound_pending and fast_timer_due(now_ms, 500, fast):
		_volley_sound_pending = false
		_last_cue += 1
	var interval_ms := 550 if _index == 11 else 1100
	if _volley_remaining == 0:
		return fast_timer_due(now_ms, interval_ms * 2, fast)
	if not fast_timer_due(now_ms, interval_ms, fast):
		return false
	var batch_end := mini(_volley_next_shooter + _volley_batch_size, _volley_shooters.size())
	for index in range(_volley_next_shooter, batch_end):
		_start_volley_shooter(_volley_shooters[index])
	# A full batch ends before checking for the next shooter, which happens on the next tick.
	var exhausted := batch_end - _volley_next_shooter < _volley_batch_size
	_volley_next_shooter = batch_end
	if exhausted:
		_volley_remaining -= 1
		_volley_wait_usec = 0
		_last_volley_poll_ms = 0
		_volley_sound_pending = true
		if _volley_remaining > 0:
			_select_volley_shooters()
	return false


func _start_volley_shooter(actor: Dictionary) -> void:
	var starts: PackedFloat64Array = actor["volley_starts"]
	starts.append(_arrow_time)
	actor["volley_starts"] = starts
	# Changing pose resets the frame, not the actor's running animation clock.
	# Convert elapsed idle time to the action clock, which excludes opening speech.
	if not actor.has("volley_refresh_ms"):
		var idle_elapsed := _field_usec / 1000 - _idle_refresh_ms
		actor["volley_refresh_ms"] = _elapsed_ms(_arrow_time) - idle_elapsed
	actor.erase("volley_idle_frame")
	actor["volley_frame"] = 0
	var targets_for_shooter: Array[Dictionary] = []
	var group: int = -1 if _index == 13 else actor["aim_group"]
	for shot in _volley_shot_count():
		targets_for_shooter.append(_choose_target(group))
	actor["volley_targets"] = targets_for_shooter
	_frame_dirty = true


func _advance_volley_poses(now: float) -> void:
	var now_ms := _elapsed_ms(now)
	var first_shot_frame := 4 if _families[0] == 10 else 0 if _families[0] == 12 else 3
	var interval_ms := 64 if _index == 11 and _phase == Phase.ACTION else IDLE_INTERVAL_MS
	var center := Troops.center(_families[0])
	for actor: Dictionary in _sides[0]:
		if not actor.has("volley_refresh_ms") or now_ms - int(actor["volley_refresh_ms"]) < interval_ms:
			continue
		actor["volley_refresh_ms"] = now_ms
		_frame_dirty = true
		if actor.has("volley_idle_frame"):
			actor["volley_idle_frame"] = (int(actor["volley_idle_frame"]) + 1) % 8
			continue
		var frame: int = actor["volley_frame"]
		var chance := (frame - first_shot_frame + 2) * 25
		if chance in [50, 75, 100]:
			var remaining: Array[Dictionary] = []
			for target: Dictionary in actor["volley_targets"]:
				if chance != 100 and _rng.randi_range(0, 99) >= chance:
					remaining.append(target)
					continue
				var spread := Vector2i(_rng.randi_range(0, center.x / 2 - 1), _rng.randi_range(0, center.y / 2 - 1)) - center / 4
				_add_arrow(now, actor["position"] + center + spread, target, 30 + _rng.randi_range(0, 2) * 20)
			actor["volley_targets"] = remaining
		# The callback consumes the current pose once, even after a late refresh.
		actor["volley_frame"] = frame + 1
		if frame + 1 == VOLLEY_POSE_FRAMES:
			actor.erase("volley_frame")
			actor["volley_idle_frame"] = _rng.randi_range(0, 7)


func _volley_shot_count() -> int:
	if _index in [10, 11]:
		return 3 if _index == 10 else 2
	var shots := 1
	match _families[0]:
		13: shots = 2
		15: shots = 5
		16: shots = 8
	return shots * 3 if _index == 13 else shots


func _prepare_charge() -> void:
	_charge_started = false
	_charge_rear_started = _index not in [0, 2, 3, 5]
	_charge_contact = INF
	_charge_stop_at = INF
	_charge_end = INF
	for actor: Dictionary in _sides[0]:
		actor["charge_arrival"] = INF
		actor["clash_start"] = INF
		actor["clash_frame"] = -1
		actor["clash_offset"] = Vector2i.ZERO
		actor["clash_done"] = false


func _launch_charge_rank(fast: bool, reserve: bool, now_ms: int) -> void:
	_frame_dirty = true
	var limits: Array = CHARGE_SPEED[_index]
	for actor: Dictionary in _sides[0]:
		if actor.has("approach") or (int(actor["rank"]) > 0 and not reserve and not _charge_rear_started):
			continue
		var base_speed := _rng.randi_range(6, 12) if _index == 2 and reserve else _rng.randi_range(limits[0], limits[1])
		var speed := charge_stride(base_speed, fast)
		var track := _charge_track(CHARGE_DISTANCE[_index], speed)
		actor["approach"] = track
		actor["charge_phase"] = _rng.randi_range(0, 7)
		actor["charge_start"] = _time
		actor["charge_tick"] = 0
		actor["charge_refresh_ms"] = now_ms
		actor["clash_anchor"] = Vector2i(actor["position"]) + Vector2i(track[-1])


static func charge_stride(base_speed: int, fast: bool) -> int:
	return base_speed * (3 if fast else 1)


func _advance_charge_approach(fast: bool) -> void:
	var now_ms := _elapsed_ms(_time)
	var interval_ms := _charge_step_ms()
	if not _charge_started:
		_launch_charge_rank(fast, false, now_ms)
		_charge_started = true
	var arrivals := 0
	for actor: Dictionary in _sides[0]:
		if not actor.has("approach"):
			continue
		var track: PackedVector2Array = actor["approach"]
		var last := track.size() - 1
		var tick: int = actor["charge_tick"]
		var windup: int = actor.get("clash_windup", 0)
		if tick < last + maxi(windup, 7) and now_ms - int(actor["charge_refresh_ms"]) >= interval_ms:
			tick += 1
			actor["charge_tick"] = tick
			actor["charge_refresh_ms"] = now_ms
			_frame_dirty = true
			if tick <= last:
				var previous_frame := (tick - 1 + int(actor["charge_phase"])) % 8
				_emit_charge_step(actor["depth"], Vector2i(actor["position"]) + Vector2i(track[tick - 1]), _time, previous_frame)
			if tick == last:
				actor["charge_arrival"] = _time
				if _index < 14:
					windup = land_clash_windup((tick + int(actor["charge_phase"])) % 8)
					_charge_arrival_effect(actor)
				actor["clash_windup"] = windup
			if tick == last + windup:
				actor["clash_start"] = _time
				actor["clash_done"] = is_finite(_charge_stop_at)
				if not actor["clash_done"]:
					actor["clash_frame"] = _rng.randi_range(0, 2)
					actor["clash_refresh_ms"] = now_ms
					actor["clash_interval_ms"] = (93 if fast else 187) if _index == 15 else interval_ms
		if is_finite(actor["charge_arrival"]):
			arrivals += 1
	if arrivals > 0 and not _charge_rear_started:
		_launch_charge_rank(fast, true, now_ms)
		_charge_rear_started = true
	if arrivals >= maxi(1, _sides[0].size() / 3) and is_inf(_charge_contact):
		_charge_contact = _time
		for actor: Dictionary in _sides[1]:
			actor["defence_frame"] = _rng.randi_range(0, DEFENCE_POSE_FRAMES - 1)
		_frame_dirty = true


func _advance_charge_clock(fast: bool) -> void:
	# The input held on this poll selects the threshold for real elapsed time.
	if _last_cue == 0 and is_inf(_charge_stop_at) and fast_timer_due(_elapsed_ms(_time), CHARGE_STOP_MS, fast):
		_charge_stop_at = _time
		for actor: Dictionary in _sides[1]:
			if actor.has("defence_frame"):
				actor["defence_finishing"] = true


static func _charge_track(distance: int, speed: int) -> PackedVector2Array:
	var current := Vector2i.ZERO
	var target := Vector2i(distance, -distance / 2)
	var positions := PackedVector2Array([current])
	while current != target:
		current = Troops.charge_step(current, target, speed)
		positions.append(current)
	return positions


func _charge_step_ms() -> int:
	return 32 if _index in [2, 5] else 64 if _index in [1, 4, 15] else IDLE_INTERVAL_MS


## Each outlet gives its hull offset, relative draw depth, and drift direction.
static func naval_wake_outlets(family: int) -> Array[Vector4i]:
	match family:
		13: return [Vector4i(-9, 3, -1, 1), Vector4i(-9, 3, -1, 0)]
		14: return [Vector4i(-8, 3, -1, 1), Vector4i(-8, 3, -1, 0)]
		15: return [Vector4i(-39, 62, -1, 1), Vector4i(42, 42, 1, 1),
			Vector4i(42, 42, 1, 0), Vector4i(-8, 64, 1, 0)]
		16: return [Vector4i(-47, 89, -1, 1), Vector4i(94, 61, 1, 1),
			Vector4i(50, 90, 1, 0), Vector4i(-8, 111, 1, 0)]
	return []


static func naval_contact_positions(family: int, tactic: int) -> Array[Vector3i]:
	if family == 14:
		if tactic == 14:
			return [Vector3i(17, 44, -1), Vector3i(-13, 50, -1), Vector3i(33, 24, -1), Vector3i(6, 32, -1)]
		return [Vector3i(-70, 2, -1)]
	if family == 16:
		if tactic == 14:
			return [Vector3i(-9, 108, -1), Vector3i(-10, 128, -1), Vector3i(118, 45, -1),
				Vector3i(131, 81, 1), Vector3i(119, 93, 1), Vector3i(83, 110, 1), Vector3i(27, 132, 1),
				Vector3i(58, 126, 1), Vector3i(100, 116, 1), Vector3i(83, 133, 1), Vector3i(124, 113, 1)]
		return [Vector3i(0, 53, -1), Vector3i(-43, 70, -1), Vector3i(-8, 76, 1)]
	return []


static func _contact_record(index: int) -> int:
	return 128 if index in [2, 5] else 127 if index in [1, 4] else 126


static func _arrival_record(index: int) -> int:
	return 136 if index in [2, 5] else 135


func _charge_arrival_effect(actor: Dictionary) -> void:
	var position: Vector2i = actor["clash_anchor"]
	var record := _arrival_record(_index)
	_add_land_particle(LAND_EFFECT_FOREGROUND, record, _time,
		position + Vector2i(5, -66) + Vector2i(_rng.randi_range(-24, 24), _rng.randi_range(-24, 24)), 166)
	_add_clash_smoke(position, _time)


func _advance_charge_contacts() -> void:
	var now_ms := _elapsed_ms(_time)
	var stopping := is_finite(_charge_stop_at)
	var finished := 0
	for actor: Dictionary in _sides[0]:
		var frame: int = actor["clash_frame"]
		if frame >= 0 and now_ms - int(actor["clash_refresh_ms"]) >= int(actor["clash_interval_ms"]):
			if _index >= 14:
				if frame == 2:
					_add_naval_contact(actor, _time)
			else:
				actor["clash_offset"] += land_clash_step(_index, frame)
				if frame == 2:
					_add_land_contact(actor["clash_anchor"] + actor["clash_offset"], _time)
			actor["clash_refresh_ms"] = now_ms
			actor["clash_done"] = stopping and frame == 7
			actor["clash_frame"] = -1 if actor["clash_done"] else (frame + 1) % 8
			_frame_dirty = true
		if actor["clash_done"]:
			finished += 1
	if stopping and finished == _sides[0].size():
		_charge_end = _time


func _prepare_charge_follow_through(fast: bool) -> void:
	_frame_dirty = true
	var now_ms := _field_usec / 1000
	var distance := 98 if _index == 5 else 128
	var speed := charge_stride(15 if _index == 5 else 18, fast)
	for actor: Dictionary in _sides[0]:
		actor["follow_through"] = _charge_track(distance, speed)
		actor["follow_frame"] = _rng.randi_range(0, 7)
		actor["follow_tick"] = 0
		actor["follow_refresh_ms"] = now_ms


func _advance_charge_follow_through(now_ms: int) -> void:
	for actor: Dictionary in _sides[0]:
		if not actor.has("follow_through"):
			continue
		var track: PackedVector2Array = actor["follow_through"]
		var tick: int = actor["follow_tick"]
		if now_ms - int(actor["follow_refresh_ms"]) < FOLLOW_THROUGH_STEP_MS:
			continue
		actor["follow_refresh_ms"] = now_ms
		_frame_dirty = true
		if tick < track.size() - 1:
			var origin: Vector2i = actor["clash_anchor"] + actor["clash_offset"]
			_emit_charge_step(actor["depth"], origin + Vector2i(track[tick]), _charge_effect_time(), actor["follow_frame"])
			actor["follow_tick"] = tick + 1
			if tick + 1 == track.size() - 1:
				# Arrival changes the pose but keeps the forward movement's clock.
				actor["follow_frame"] = _rng.randi_range(0, 7)
				continue
		actor["follow_frame"] = (int(actor["follow_frame"]) + 1) % 8


func _emit_charge_step(depth: int, at: Vector2i, time: float, frame: int) -> void:
	if _index >= 14:
		_add_moving_spray(at, time, depth, naval_wake_outlets(_families[0]))
		return
	if _rng.randi_range(0, 1) != 0:
		_add_land_particle(depth - 1, 123, time, at + land_dust_offset(_families[0]), 255)
	if _index in [2, 5]:
		_add_troop_afterimage(depth - 1, at, time, 3, frame, _charge_step_ms())


func _add_troop_afterimage(depth: int, position: Vector2i, start: float, pose: int, frame: int, interval: int) -> void:
	var family := _families[0]
	var mounted := family in [7, 8, 9]
	# Keep the captured pose below its troop while it fades on its own clock.
	_queue_particle(_land_particles, depth, {"record": _art.pose(family, pose), "start": start,
		"position": position, "frame": PARTICLE_PENDING, "sprite_frame": frame, "frames": 1, "interval": interval,
		"playback": ParticlePlayback.LOOP, "mode": 2, "opacity": 96 if mounted else 128,
		"fade": 24 if family == 9 else 12 if mounted else 8, "min_opacity": 1 if mounted else 64,
		"drift": Vector2i.ZERO})


func _add_naval_contact(actor: Dictionary, at: float) -> void:
	var family := _families[0]
	var record := 124 if _index == 14 else 125
	var anchor: Vector2i = actor["clash_anchor"]
	for point in naval_contact_positions(family, _index):
		_add_naval_spray(int(actor["depth"]) + point.z, record, anchor + Vector2i(point.x, point.y), at)
	if family == 16 and _index == 15:
		for drop in 12:
			if _rng.randi_range(0, 99) < 75:
				var drift: Vector2i = DRIFT_SPLASH_VECTORS[_rng.randi_range(0, 1)]
				var offset := Vector2i(_rng.randi_range(16, 144), _rng.randi_range(-64, 16))
				_add_naval_spray(_sides[0].size() + 1, 122, anchor + offset, at, drift)


func _add_moving_spray(at: Vector2i, time: float, depth: int, outlets: Array[Vector4i]) -> void:
	# The roll happens before moving, so spray stays at the previous hull position.
	if _rng.randi_range(0, 1) == 0:
		return
	for outlet in outlets:
		_add_naval_spray(depth + outlet.z, 122, at + Vector2i(outlet.x, outlet.y), time, DRIFT_SPLASH_VECTORS[outlet.w])


func _add_naval_spray(depth: int, record: int, position: Vector2i, start: float, drift := Vector2i.ZERO) -> void:
	var drifts := record == 122
	_queue_particle(_naval_spray, depth, {"record": record, "position": position, "start": start, "drift": drift,
		"frame": PARTICLE_PENDING, "frames": 4, "interval": DRIFT_SPLASH_MS if drifts else CONTACT_SPLASH_MS,
		"playback": ParticlePlayback.ONCE, "mode": 4, "opacity": 166, "fade": 36 if drifts else 10})


static func _queue_particle(layers: Dictionary[int, Array], depth: int, effect: Dictionary) -> void:
	var effects: Array = layers.get_or_add(depth, [])
	if effects.is_empty() or effects.back()["start"] <= effect["start"]:
		effects.append(effect)
		return
	var index := effects.bsearch_custom(effect, func(a: Dictionary, b: Dictionary) -> bool:
		return a["start"] < b["start"], false)
	effects.insert(index, effect)


func _advance_particles(layers: Dictionary[int, Array], now_ms: int, action_time: float) -> void:
	for effects: Array in layers.values():
		# Compact in draw order so finished trails don't accumulate through the battle.
		var expired := 0
		for i in effects.size():
			var effect: Dictionary = effects[i]
			if expired:
				effects[i - expired] = effect
			var frame := int(effect["frame"])
			if frame == PARTICLE_PENDING:
				if float(effect["start"]) > action_time:
					if not expired:
						break
					continue
				effect["frame"] = 0
				effect["refresh_ms"] = now_ms
				_frame_dirty = true
				continue
			var interval := int(effect["interval"])
			var elapsed := now_ms - int(effect["refresh_ms"])
			if elapsed < interval:
				continue
			effect["refresh_ms"] = now_ms
			# Elapsed ticks choose the image. Drift and fade run once per poll.
			var next_frame := frame + elapsed / interval
			var frames := int(effect["frames"])
			var playback: ParticlePlayback = effect["playback"]
			var fade := int(effect["fade"])
			var opacity := int(effect["opacity"]) - fade
			if (playback == ParticlePlayback.ONCE and next_frame >= frames) \
					or (playback == ParticlePlayback.FINISH_ON_LAST_FRAME and frame == frames - 1) \
					or (fade > 0 and opacity < int(effect.get("min_opacity", 1))):
				effect["frame"] = PARTICLE_ENDED
				expired += 1
			else:
				effect["frame"] = next_frame % frames
				effect["position"] += effect["drift"]
				effect["opacity"] = opacity
			_frame_dirty = true
		if expired:
			effects.resize(effects.size() - expired)


func _draw_particles(layers: Dictionary[int, Array], depth: int) -> void:
	for effect: Dictionary in layers.get(depth, []):
		var frame := int(effect["frame"])
		if frame == PARTICLE_PENDING:
			break
		if frame >= 0:
			var blend := (int(effect["opacity"]) << 8) | int(effect["mode"])
			Art.draw(_surface, _art.frame(effect["record"], frame + int(effect.get("sprite_frame", 0))),
				effect["position"], blend, true)


func _charge_effect_time() -> float:
	return _time if _phase == Phase.ACTION else _charge_end + _impact_time


static func land_dust_offset(family: int) -> Vector2i:
	return Vector2i(27, 28) if family in [7, 8] else Vector2i(10, 24)


static func land_clash_mask(bits: int, shift: int, width: int) -> int:
	var rotated := bits << shift
	return (bits | rotated | (rotated >> width)) & ((1 << width) - 1)


static func land_clash_windup(arrival_frame: int) -> int:
	return 7 - arrival_frame if arrival_frame < 7 else 8


static func land_clash_step(tactic: int, frame: int) -> Vector2i:
	match tactic:
		1: return Vector2i(18, -9) if frame in [4, 5] else Vector2i(-6, 3)
		2: return Vector2i(2, -1) if frame % 2 == 0 else Vector2i.ZERO
		4: return Vector2i(2, -1)
		5: return Vector2i(2, -1) if frame % 4 == 0 else Vector2i.ZERO
	return Vector2i.ZERO


func _add_land_contact(anchor: Vector2i, at: float) -> void:
	if _families[0] in range(2, 9):
		var record := _contact_record(_index)
		var offsets: Array = CHARGE_FLASH_OFFSETS[int(_index >= 3)]
		var width := offsets.size()
		var mask := land_clash_mask(_rng.randi_range(1, (1 << width) - 1),
			_rng.randi_range(1, width - 1), width)
		for bit in width:
			if mask & (1 << bit):
				_add_land_particle(LAND_EFFECT_FOREGROUND, record, at, anchor + offsets[bit],
					255 if _rng.randi_range(0, 1) == 0 else 128)
	if _rng.randi_range(0, 3) == 0:
		_add_land_particle(LAND_EFFECT_FOREGROUND, 137, at,
			anchor + Vector2i(40, -11) + Vector2i(_rng.randi_range(-32, 32), _rng.randi_range(-32, 32)), 153)
		# The spark and its sound share the contact callback, even between gain polls.
		_play_sound(FIRST_CLASH_AUDIO + _clash_count % CLASH_AUDIO_COUNT, _rng.randi_range(115, 117))
		_clash_count += 1
	if _rng.randi_range(0, 3) == 0:
		_add_clash_smoke(anchor, at)


func _add_clash_smoke(anchor: Vector2i, at: float) -> void:
	_add_land_particle(LAND_EFFECT_FOREGROUND, 138, at,
		anchor + Vector2i(5, -29) + Vector2i(_rng.randi_range(-8, 8), _rng.randi_range(-8, 8)), 0)


func _add_land_particle(depth: int, record: int, at: float, position: Vector2i, weight: int) -> void:
	var frames := 4 if record < 135 else 8
	var smoke := record in [137, 138]
	var interval := 25 if record == 137 else 125 if record == 138 else LAND_PARTICLE_MS
	var mode := 4 if record == 137 else 0 if record == 138 else 2
	var fade := 0 if smoke else 8 if frames == 8 else 12 if weight == 255 else 6
	_queue_particle(_land_particles, depth, {"record": record, "start": at, "position": position, "frame": PARTICLE_PENDING,
		"frames": frames, "interval": interval, "mode": mode, "fade": fade,
		"playback": ParticlePlayback.FINISH_ON_LAST_FRAME if smoke else ParticlePlayback.LOOP,
		"opacity": 153 if record == 137 else weight, "drift": Vector2i.ZERO if smoke else Vector2i(0, -2)})


func _prepare_mounted_bow() -> void:
	_mounted_riders.clear()
	_mounted_sound_level = 0


func _advance_mounted_bow(now: float) -> void:
	var now_ms := _elapsed_ms(now)
	for rider: Dictionary in _mounted_riders:
		var age: int = rider["age"]
		var interval_ms: int = rider["interval_ms"]
		if mounted_rider_mode(age) == 1 or now_ms - int(rider["refresh_ms"]) < interval_ms:
			continue
		rider["refresh_ms"] = now_ms
		rider["age"] = age + 1
		if age < MOUNTED_TRAVEL_TICKS:
			var origin := _mounted_position(age)
			if _rng.randi_range(0, 1) != 0:
				for offset in MOUNTED_DUST_OFFSETS:
					_add_land_particle(MOUNTED_DUST_DEPTH, 123, now, origin + offset, 255)
			if _index == 8:
				_add_troop_afterimage(MOUNTED_DUST_DEPTH, origin, now, 6, mounted_rider_frame(rider["phase"], age), interval_ms)
			var frame := mounted_rider_frame(rider["phase"], age + 1)
			if age + 1 < MOUNTED_TRAVEL_TICKS and frame % 2 == 0:
				_shoot_mounted_arrows(rider, frame, _mounted_position(age + 1), now)
		_frame_dirty = true


func _launch_mounted_group(fast: bool) -> void:
	if not _mounted_riders.is_empty() and _mounted_position(int(_mounted_riders.back()["age"])).x > MOUNTED_ENTRY_X:
		return
	var targets: Array[Dictionary] = []
	# A new group gets 24 independent target slots, with replacement.
	for slot in 24:
		targets.append(_choose_target(-1))
	_mounted_riders.append({"phase": _rng.randi_range(0, 7), "age": 0, "targets": targets,
		"interval_ms": _mounted_interval_ms(fast), "refresh_ms": _elapsed_ms(_arrow_time)})
	_frame_dirty = true


func _shoot_mounted_arrows(rider: Dictionary, frame: int, origin: Vector2i, now: float) -> void:
	var arrows_per_side := 3 if _index == 8 else 2
	var targets: Array[Dictionary] = rider["targets"]
	for side in 2:
		var bow := origin + mounted_bow_offset(frame, side)
		for shot in arrows_per_side:
			var target := targets[_rng.randi_range(0, targets.size() - 1)]
			var speed := 30 + _rng.randi_range(0, 2) * 20
			if _index == 8:
				speed = speed * 3 / 2
			_add_arrow(now, bow, target, speed)


static func mounted_bow_offset(frame: int, side: int) -> Vector2i:
	return MOUNTED_BOW_ANCHORS[frame / 2 % 2 * 2 + side]


static func mounted_rider_mode(age: int) -> int:
	if age < 0 or age >= MOUNTED_TRAVEL_TICKS + MOUNTED_FADE_TICKS:
		return 1
	if age > MOUNTED_TRAVEL_TICKS:
		return ((MOUNTED_TRAVEL_TICKS + MOUNTED_FADE_TICKS - age) * 32 << 8) | 2
	if age >= 7:
		return 0
	return ((age + 1) * 32 << 8) | 2


static func mounted_rider_frame(phase: int, age: int) -> int:
	return (phase + mini(age, MOUNTED_TRAVEL_TICKS - 1)) % 8


func _draw_mounted_bow() -> void:
	_draw_particles(_land_particles, MOUNTED_DUST_DEPTH)
	for rider: Dictionary in _mounted_riders:
		var age: int = rider["age"]
		var mode := mounted_rider_mode(age)
		if mode != 1:
			_draw_actor(_families[0], 6, mounted_rider_frame(rider["phase"], age), _mounted_position(age), mode)


func _reset_projectiles() -> void:
	_arrows.clear()
	_first_flying_arrow = 0
	_next_flight_ms = 0
	_arrow_trails.clear()
	_next_trail_ms = 0


static func _arrow_record(index: int) -> int:
	return 120 if index in [6, 7, 9, 12] else 121


func _draw_projectiles() -> void:
	var record := _arrow_record(_index)
	for trail: Dictionary in _arrow_trails:
		_draw_arrow_sample(record, trail["sample"], (int(trail["opacity"]) << 8) | 2)
	for i in range(_first_flying_arrow, _arrows.size()):
		var arrow := _arrows[i]
		if not arrow.has("launch_at"):
			continue
		var step: int = arrow["flight_step"]
		var path: PackedVector3Array = arrow["path"]
		if step < path.size():
			_draw_arrow_sample(record, path[step], 0xcd02)


static func _mounted_position(tick: int) -> Vector2i:
	return MOUNTED_END if tick >= MOUNTED_TRAVEL_TICKS else MOUNTED_START + MOUNTED_STRIDE * tick


func _mounted_pass_count() -> int:
	return 12 if _index == 8 else 6


func _mounted_interval_ms(fast: bool) -> int:
	var interval := 64 if _index == 8 else IDLE_INTERVAL_MS
	return interval / 3 if fast else interval


func _arrow_interval_ms() -> int:
	return 32 if _index == 11 else 64


func _add_arrow(release: float, from: Vector2i, target: Dictionary, speed: int) -> void:
	_next_flight_ms = 0
	var to: Vector2i = target["position"] + Troops.center(_families[1])
	_arrows.append({"release": release, "from": from, "to": to, "speed": speed, "target": target})


func _advance_ranged_animation(delta: float, fast: bool) -> void:
	if _index in [7, 8]:
		if _phase == Phase.ACTION:
			_advance_mounted_bow(_arrow_time + delta)
	elif _index not in CHARGE:
		_advance_volley_poses(_arrow_time + delta)
	_advance_arrows(delta, fast)


func _advance_arrows(delta: float, fast: bool) -> void:
	_arrow_time += delta
	var now_ms := _elapsed_ms(_arrow_time)
	var interval_ms := _arrow_interval_ms()
	var leaves_trail := _index in [11, 13]
	_advance_arrow_trails(now_ms, interval_ms)
	if _first_flying_arrow == _arrows.size() or now_ms < _next_flight_ms:
		return
	_next_flight_ms = now_ms + interval_ms
	# Faster arrows can overtake earlier ones. Skip only a contiguous
	# prefix of landed arrows, preserving release order for overlapping shots.
	for i in range(_first_flying_arrow, _arrows.size()):
		var arrow := _arrows[i]
		if float(arrow["release"]) > _arrow_time:
			# Release uses fractional seconds, independent of the flight clock.
			_next_flight_ms = 0
			continue
		if not arrow.has("launch_at"):
			var speed := int(arrow["speed"]) * (3 if fast else 1)
			arrow["launch_at"] = _arrow_time
			arrow["path"] = ArrowFlight.sample_path(arrow["from"], arrow["to"], speed, _index == 11, _rng)
			arrow["flight_step"] = 0
			arrow["flight_refresh_ms"] = now_ms
			_frame_dirty = true
			continue
		var path: PackedVector3Array = arrow["path"]
		var step: int = arrow["flight_step"]
		if step >= path.size():
			if i == _first_flying_arrow:
				_first_flying_arrow += 1
			continue
		var due := int(arrow["flight_refresh_ms"]) + interval_ms
		if now_ms < due:
			_next_flight_ms = mini(_next_flight_ms, due)
			continue
		arrow["flight_refresh_ms"] = now_ms
		arrow["flight_step"] = step + 1
		_frame_dirty = true
		if leaves_trail:
			_arrow_trails.append({"sample": path[step], "refresh_ms": now_ms, "opacity": ARROW_TRAIL_OPACITY})
		if step + 1 == path.size():
			_react_to_arrow(arrow["target"])
			if i == _first_flying_arrow:
				_first_flying_arrow += 1


func _advance_arrow_trails(now_ms: int, interval_ms: int) -> void:
	if _arrow_trails.is_empty() or now_ms < _next_trail_ms:
		return
	# Trails created on different polls need not be due in drawing order.
	_next_trail_ms = now_ms + interval_ms
	# Compact surviving samples in draw order without repeatedly shifting
	# the whole tail when a volley fades on the same tick.
	var kept := 0
	for index in _arrow_trails.size():
		var trail := _arrow_trails[index]
		var due := int(trail["refresh_ms"]) + interval_ms
		if now_ms < due:
			_next_trail_ms = mini(_next_trail_ms, due)
		else:
			trail["refresh_ms"] = now_ms
			trail["opacity"] -= ARROW_TRAIL_FADE_STEP
			_frame_dirty = true
			if int(trail["opacity"]) <= ARROW_TRAIL_MIN_OPACITY:
				continue
		if kept != index:
			_arrow_trails[kept] = trail
		kept += 1
	_arrow_trails.resize(kept)


func _react_to_arrow(target: Dictionary) -> void:
	if target.has("defeat_frame"):
		return
	if _families[1] >= 19 and target.has("defence_frame"):
		return
	target["defence_frame"] = 0
	target["defence_finishing"] = true
	_frame_dirty = true


func _draw_arrow_sample(record: int, sample: Vector3, blend: int) -> void:
	var sprite := _art.frame(record, int(sample.z))
	var position := Vector2i(int(sample.x), int(sample.y)) - (sprite["size"] as Vector2i) / 2
	Art.draw_arrow(_surface, sprite, position, blend)


func _prepare_hit_amounts() -> void:
	_impact_amounts.clear()
	var result: Dictionary = _scene["result"]
	if not result["effective"]:
		return
	var count := 2
	for threshold in [2501, 4500, 6500, 9000, 12500, 20000]:
		count += int(int(result["raw_damage"]) >= threshold)
	var total: int = result["reported_casualties"]
	var portion := total / count
	var remainder := total
	for i in count:
		var amount := remainder if i == count - 1 else portion - portion / 10 + _rng.randi_range(0, maxi(0, portion / 5 - 1))
		_impact_amounts.append(amount)
		remainder -= amount
	for i in count * 2:
		var first := _rng.randi_range(0, count - 1)
		var second := _rng.randi_range(0, count - 1)
		var amount := _impact_amounts[first]
		_impact_amounts[first] = _impact_amounts[second]
		_impact_amounts[second] = amount


func _advance_hits(fast: bool) -> bool:
	# The scene polls defeat poses, impact sounds and new flashes together.
	# Already visible effects keep their independent animation clocks.
	var elapsed_ms := _hit_usec / 1000
	if elapsed_ms - _last_hit_poll_ms <= SCENE_POLL_MS:
		return false
	_last_hit_poll_ms = elapsed_ms
	var effective: bool = _scene["result"]["effective"]
	if effective:
		if elapsed_ms > 1000 and not _channels[2].playing:
			_play_sound(2, 92)
		_mark_defeats(100 if fast else defeat_chance(elapsed_ms, _sides[1].size()))
	var last_hit_ms: int = 0 if _hits.is_empty() else _hits[-1]["start_ms"]
	if not fast_timer_due(elapsed_ms - last_hit_ms, HIT_INTERVAL_MS, fast):
		return false
	var ordinal := _hits.size()
	var count := _impact_amounts.size() if effective else 3
	# Count down through the shuffled amounts and rotate the target group.
	var remaining := count - ordinal
	var position: Vector2i
	var amount := -1
	if effective:
		position = _choose_target(remaining % 3)["position"] + Troops.center(_families[1])
		position += Vector2i(_rng.randi_range(-24, 24), _rng.randi_range(-24, 24))
		amount = _impact_amounts[remaining - 1]
	else:
		position = RESISTED_POINTS[maxi(0, _garrisons[1])][ordinal]
	_record_hit(position, amount)
	_play_sound(FIRST_HIT_AUDIO + remaining - 1, 113 if effective else 114)
	if remaining == 1 and effective:
		_mark_defeats(100)
	return remaining == 1


# The original performs two random swaps per actor before searching the line.
func _shuffle_actors(targets: Array) -> void:
	for i in targets.size() * 2:
		var first := _rng.randi_range(0, targets.size() - 1)
		var second := _rng.randi_range(0, targets.size() - 1)
		var actor: Dictionary = targets[first]
		targets[first] = targets[second]
		targets[second] = actor


func _choose_target(group: int) -> Dictionary:
	var targets: Array = _sides[1].duplicate()
	_shuffle_actors(targets)
	for actor: Dictionary in targets:
		if group == -1 or absi(group - int(actor["aim_group"])) <= 1:
			return actor
	return targets[0]


func _record_hit(position: Vector2i, amount: int) -> void:
	var milliseconds := _hit_usec / 1000
	_hits.append({"position": position, "start_ms": milliseconds, "number": amount,
		"flash_frame": 0, "flash_tick": 0, "flash_refresh_ms": milliseconds,
		"digit_tick": 0, "digit_refresh_ms": milliseconds})
	_frame_dirty = true


func _age_hits(delta: float, fast: bool) -> void:
	_hit_usec += roundi(delta * 1000000.0)
	var milliseconds := _hit_usec / 1000
	var effective: bool = _scene["result"]["effective"]
	for hit: Dictionary in _hits:
		var frames := (milliseconds - int(hit["flash_refresh_ms"])) / HIT_FLASH_TICK_MS
		if hit["flash_frame"] >= 0 and frames > 0:
			var frame: int = hit["flash_frame"] + frames
			hit["flash_refresh_ms"] = milliseconds
			# A delayed refresh can skip an image, while the rise and fade advance once.
			hit["flash_tick"] += 1
			hit["flash_frame"] = -1 if hit["flash_tick"] >= 16 or (not effective and frame >= 8) else frame % 8
			_frame_dirty = true
		if hit["number"] >= 0 and milliseconds - int(hit["digit_refresh_ms"]) >= HIT_DIGIT_TICK_MS:
			hit["digit_refresh_ms"] = milliseconds
			hit["digit_tick"] += 1
			if fast or hit["digit_tick"] >= 17:
				hit["number"] = -1
			_frame_dirty = true


func _draw_hit_flashes() -> void:
	var effective: bool = _scene["result"]["effective"]
	for hit: Dictionary in _hits:
		if hit["flash_frame"] < 0:
			continue
		var flash := impact_flash(hit["flash_tick"], effective)
		var frame := _art.frame(139 if effective else 140, hit["flash_frame"])
		var origin: Vector2i = hit["position"]
		if effective:
			origin -= (frame["size"] as Vector2i) / 2
		Art.draw(_surface, frame, origin + Vector2i(0, flash.y), flash.z, true)


func _draw_hit_numbers() -> void:
	for hit: Dictionary in _hits:
		var amount: int = hit["number"]
		if amount < 0:
			continue
		var digit := impact_digit(hit["digit_tick"])
		var origin: Vector2i = hit["position"] + Vector2i(str(amount).length() * 15 / 2 - 20, -14 + digit.x)
		_number(amount, origin, false, digit.y)


func _draw_total() -> void:
	var garrison := _garrisons[1]
	var last: Vector2i = RESULT_POINTS[garrison if garrison >= 0 else 3]
	if _phase == Phase.RESULT:
		_draw_rolling_result(last)
	else:
		_number(int(_scene["result"]["reported_casualties"]), last, true)


## Frame, vertical displacement, and native blend. A negative frame ends the flash.
static func impact_flash(tick: int, effective: bool) -> Vector3i:
	if tick >= (16 if effective else 8):
		return Vector3i(-1, 0, 0)
	return Vector3i(tick % 8, -tick * 2, ((128 - tick * 8) << 8) | 4)


## Vertical displacement and native blend. A negative blend removes the numeral.
static func impact_digit(tick: int) -> Vector2i:
	if tick >= 17:
		return Vector2i(0, -1)
	if tick < 9:
		return Vector2i(8 - tick / 2 if tick % 2 == 1 else tick / 2, 0)
	return Vector2i(4, ((128 - (tick - 9) * 16) << 8) | 2)


static func roll_row(initial_row: int, ticks: int) -> int:
	return initial_row if ticks == 0 else (mini(initial_row, DIGIT_WRAP - 1) + ticks) % DIGIT_WRAP


func _prepare_result_roll() -> void:
	_result_digits.clear()
	var digits := str(absi(int(_scene["result"]["reported_casualties"])))
	for i in range(digits.length() - 1, -1, -1):
		_result_digits.append(digits.unicode_at(i) - 48)
	_rolling_column = 0
	_last_result_refresh_ms = 0
	_start_result_digit()


func _start_result_digit() -> void:
	var digit: int = _result_digits[_rolling_column]
	_rolling_row = ((digit + 5) % 10) * 4 + _rng.randi_range(0, 3)
	_play_sound(RESULT_AUDIO, 120, true)


func _advance_result(fast: bool) -> void:
	if fast:
		_set_phase(Phase.RESULT_HOLD)
		return
	var elapsed_ms := _elapsed_ms(_time)
	if elapsed_ms - _last_result_refresh_ms < DIGIT_TICK_MS:
		return
	# Each polling pass advances one crop. A delayed frame does not queue extra rows.
	_last_result_refresh_ms = elapsed_ms
	_rolling_row = roll_row(_rolling_row, 1)
	_frame_dirty = true
	if _rolling_row != _result_digits[_rolling_column] * 4:
		return
	_rolling_column += 1
	if _rolling_column == _result_digits.size():
		_set_phase(Phase.RESULT_HOLD)
	else:
		_start_result_digit()
		_play_sound(3, 118)


func _draw_rolling_result(last: Vector2i) -> void:
	for i in _rolling_column:
		Art.draw(_surface, _art.digit(_result_digits[i], true), last - Vector2i(i * 48, 0), 0xff02)
	Art.draw(_surface, _art.rolling_digit(_rolling_row), last - Vector2i(_rolling_column * 48, 0), 0xff02)


func _number(value: int, last: Vector2i, large: bool, mode := 0xff02) -> void:
	var advance := 48 if large else 15
	var digits := str(value)
	for i in digits.length():
		var digit := digits.unicode_at(digits.length() - 1 - i) - 48
		Art.draw(_surface, _art.digit(digit, large), last - Vector2i(i * advance, 0), mode, true)


func _prefetch_cinematic(id: int) -> void:
	if _web_screen == null:
		return
	var cinematic := _art.cinematic(id)
	Backdrop.prefetch_effect(_audio, cinematic["sound"])
	var frames: Array[Dictionary] = []
	for record in cinematic["frames"]:
		frames.append(_art._data["images"][str(int(record))])
	Backdrop.prefetch_cutin(_art._bitmaps, frames)


func _start_cinematic(id: int, delay: bool) -> void:
	_cinematic_id = id
	_cinematic_frame = -1 if delay else 0
	_cinematic_weight = 255
	_cinematic_elapsed_usec = 0
	_arrow_fade_armed = false
	_frame_dirty = true


static func fast_timer_due(elapsed_ms: int, interval_ms: int, fast: bool) -> bool:
	return elapsed_ms > (interval_ms / 3 if fast else interval_ms)


## Returns true when the delayed first frame appears.
func _advance_cinematic(delta: float, fast: bool) -> bool:
	if _cinematic_id < 0:
		return false
	_cinematic_elapsed_usec += roundi(delta * 1000000.0)
	var interval := CINEMATIC_FRAME_MS if _cinematic_weight == 255 else CINEMATIC_FADE_MS
	if _cinematic_frame < 0:
		interval = CRITICAL_DELAY_MS
	if not fast_timer_due(_cinematic_elapsed_usec / 1000, interval, fast):
		return false
	var effect := _art.cinematic(_cinematic_id)
	var has_next_frame: bool = _cinematic_frame + 1 < effect["frames"].size()
	if not has_next_frame and _cinematic_id == ARROW_CINEMATIC and not _arrow_fade_armed:
		# The arrow's last frame arms the fade without resetting the active deadline.
		_arrow_fade_armed = true
		return false
	_cinematic_elapsed_usec = 0
	if has_next_frame:
		_cinematic_frame += 1
	else:
		_cinematic_weight = maxi(0, _cinematic_weight - CINEMATIC_FADE_STEP)
		if _cinematic_weight == 0:
			_cinematic_id = -1
	# Before totals appear the Web shader can change just the illustration.
	# A field refresh or a total drawn over it still needs the full composition.
	if _web_screen != null and not _frame_dirty and _phase < Phase.RESULT:
		_draw_cinematic()
	else:
		_frame_dirty = true
	return has_next_frame and _cinematic_frame == 0


func _draw_cinematic(show_total := false) -> void:
	var visible_frame := _cinematic_id >= 0 and _cinematic_frame >= 0
	# Damage digits must stay above any remaining illustration.
	if _web_screen != null and (not visible_frame or show_total):
		_web_screen.clear_cutin()
	if not visible_frame:
		return
	var record: int = _art.cinematic(_cinematic_id)["frames"][_cinematic_frame]
	if _web_screen != null and not show_total:
		var image: Dictionary = _art._data["images"][str(record)]
		_web_screen.show_cutin(_art._bitmaps, int(image["record"]), int(image["palette"]), _cinematic_weight)
	else:
		Art.draw_cutin(_surface, _art.frame(record), _cinematic_weight)


func _mounted_finished() -> bool:
	return _mounted_riders.size() == _mounted_pass_count() and _mounted_riders.all(func(rider: Dictionary) -> bool:
		return mounted_rider_mode(rider["age"]) == 1)


func _advance_action_cues(fast: bool) -> bool:
	var now_ms := _elapsed_ms(_time)
	if now_ms - _last_action_poll_ms <= SCENE_POLL_MS:
		return false
	# The stop cue and both gains change in the same scene poll.
	_last_action_poll_ms = now_ms
	if _index in [7, 8]:
		var spawning := _mounted_riders.size() < _mounted_pass_count()
		var arrived: bool = not _mounted_riders.is_empty() and int(_mounted_riders.back()["age"]) >= MOUNTED_TRAVEL_TICKS
		var change := 2 if spawning else -2 if arrived else 0
		var level := clampi(_mounted_sound_level + change, 0, 100)
		if level != _mounted_sound_level:
			_mounted_sound_level = level
			for channel in [1, 2]:
				_channels[channel].volume_db = _volume_for_percent(level)
		# The last group still receives the gain step before it enters.
		if spawning:
			_launch_mounted_group(fast)
		return _mounted_finished()
	_advance_charge_clock(fast)
	_mix_charge()
	return _time >= _charge_end


func _mix_charge() -> void:
	var levels := _charge_sound_levels
	if _time < _charge_contact:
		levels.x = mini(100, levels.x + 2)
	elif _last_cue < 0:
		levels.x = 100
		_last_cue = 0
		_play_sound(2, _impact_sound(), true, _volume_for_percent(0))
	elif not is_finite(_charge_stop_at):
		levels.x = maxi(0, levels.x - 2)
		levels.y = mini(100, levels.y + 2)
	elif _last_cue == 0:
		levels = Vector2i(0, 100)
		_last_cue = 1
	else:
		var fall := 4 if _index >= 14 else 2
		levels.y = maxi(0, levels.y - fall)
	for track in 2:
		if levels[track] != _charge_sound_levels[track]:
			if levels[track] > 0:
				_channels[track + 1].volume_db = _volume_for_percent(levels[track])
			else:
				_stop_audio(track + 1)
	_charge_sound_levels = levels


func _approach_sound() -> int:
	if _index in [1, 2]:
		return 52
	if _index in [4, 5]:
		return 53
	if _index == 15:
		return 54 if _families[0] in [13, 14] else 55
	if _families[0] in [7, 8, 9]:
		return 49
	if _families[0] in [13, 14]:
		return 50
	return 51 if _families[0] in [15, 16] else 48


func _impact_sound() -> int:
	if _index in [7, 8]:
		return 84
	if _index in [1, 2, 4, 5]:
		return 80
	if _index == 15:
		return 82 if _families[0] in [13, 14] else 83
	if _index == 12 or _families[0] in [9, 10, 11, 12]:
		return 77
	if _index == 13:
		return 81
	if _families[0] in [13, 14]:
		return 78
	return 79 if _families[0] in [15, 16] else 76


func _prefetch_sounds() -> void:
	# Fetch compressed pack pages during the entrance. Playback and decoding
	# still start on the same animation cues as on desktop.
	var effective: bool = _scene["result"]["effective"]
	var cues := [162 if _scene["contact"] else 163, 113 if effective else 114,
		119 if effective else 118, 120]
	# Even a successful attack plays the short stop between rolling digits.
	if effective and absi(int(_scene["result"]["reported_casualties"])) >= 10:
		cues.append(118)
	if not _scene.get("scripted_arrow", false):
		cues.append(_impact_sound())
		if _index in CHARGE or _index in [7, 8]:
			cues.append(_approach_sound())
		if _index in CHARGE and _index < 14:
			cues.append_array([115, 116, 117])
	if effective:
		cues.append(92)
		cues.append(_defeat_sound())
	for id: int in cues:
		if _waves.has(Vector2i(id, 0)) or _waves.has(Vector2i(id, 1)):
			continue
		Backdrop.prefetch_effect(_audio, id)


func _play_sound(channel: int, id: int, loop := false, gain := 0.0) -> void:
	var key := Vector2i(id, int(loop))
	if not _waves.has(key):
		var wave := _audio.open_effect(id)
		if wave == null:
			return
		if loop:
			wave.loop_mode = AudioStreamWAV.LOOP_FORWARD
			wave.loop_end = roundi(wave.get_length() * wave.mix_rate)
		_waves[key] = wave
	var player := _channels[channel]
	player.stream = _waves[key]
	player.volume_db = gain
	player.play()


func _volume_for_percent(percent: int) -> float:
	return _audio.native_volume(percent) / 100.0


func _stop_audio(channel: int) -> void:
	_channels[channel].stop()
