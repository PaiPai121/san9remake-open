extends CanvasLayer
## Play the resolved blows and changes of fighter from the daily battle plan.

signal finished(error: Error)
signal captured_mouse_release(button: MouseButton)

const CaptionPasses = preload("res://presentation/battle/caption_passes.gd")
const Art = preload("res://presentation/battle/duel_art.gd")
const WindowPlayback := preload("res://presentation/desktop_window.gd")
const Round = preload("res://core/rules/duel_round.gd")
const Surface = preload("res://scripts/original/software_surface.gd")
const Backdrop = preload("res://presentation/battle/closeup_backdrop.gd")
const Cover = preload("res://presentation/battle/closeup_cover.gd")
const MapEffects = preload("res://presentation/map/siege_effects.gd")
const Preferences = preload("res://presentation/game_preferences.gd")
const OrdinaryMessage = preload("res://presentation/menu/ordinary_message.gd")
const SIZE := Vector2i(1024, 768)
const BACKDROP_TINT := 0x0088
const BACKDROP_WEIGHT := 179
const IMPACT_SECONDS := 0.3
const REACTION_SECONDS := 0.8
const FADE_INTERVAL_USEC := 125000
const FADE_STEP := 32
const AMBIENT_SOUND := 164
const DUEL_SOUNDS := [137, 138, 143, Art.FEINT_PARRY_SOUND, 145, 146, 147, 148, 149, 150, 151, 152,
	153, 154, 155, 156, AMBIENT_SOUND]
const EXIT_HOLD := 1.0
const SPEECH_HOLD := 3.0
enum Phase { COVER_MAP, REVEAL_DUEL, REPLACEMENT_OUT, REPLACEMENT_IN, ENTRY_FLOURISH, ENTRY_GREETING,
	APPROACH, READY, FEINT_WINDUP, FEINT_PARRY, OPENING_SWING, CUTIN, WINDUP, IMPACT, CROWD_REACTION, BOUT_RESULT, EXIT }

var active := false
var bout_index := 0
var _bouts: Array
var _dialogues: Array
var _speech_queue: Array[Dictionary] = []
var _speech: Dictionary
var _speech_layout: Dictionary
var _speech_columns: int
var _speech_elapsed: float
var _speech_inputs: Dictionary[int, bool] = {}
var _speech_done := Callable()
var _blow_index: int
var _blow: Dictionary
var _stamina: Vector2i
var _trail_start: Vector2i
var _trail_started_at: Array[float] = [0.0, 0.0]
var _phase_time: float
var _duration: float
var _frame_index: int
var _feints_remaining: int
var _feint_side: int
var _feint_windup: Vector2i
var _windup: Vector3i
var _swing: Dictionary
var _entrance: Dictionary
var _entry_side: int
var _approaching_sides: int
var _reaction: int
var _phase: Phase
var _scene_time: float
var _scene_tick: int
var _drawn_trails: Vector2i
var _impact_age: float
var _drawn_impact_frame := -1
var _flash_age: float
var _drawn_flash_frame := -1
var _crowd_pose := Vector2i.ZERO
var _crowd_effects := Vector2i.ZERO
var _hit_streak := Vector2i.ZERO
var _cutin: Dictionary
var _cutin_sample: Vector2i
var _cutin_from: Phase
var _cutin_next: Phase
var _cutin_frame: int
var _cutin_step: int
var _web_screen: Backdrop.WebScreen
var _spectators: Array[Dictionary] = []
var _cover_layer := Cover.new()
var _cover := 0:
	set(weight):
		_cover = weight
		_cover_layer.set_weight(weight)
var _overlay_usec := 0
var _fade_step := FADE_STEP
var _playback_left := false
var _held_buttons := 0
var _playback_sample_us := 0
var _fighters: Array[Dictionary] = []
var _labels: Dictionary[String, Dictionary] = {}
var _portraits: Dictionary[int, San9IndexedBitmap] = {}
var _cues: Dictionary[int, AudioStreamWAV] = {}
var _art := Art.new()
var _motion_random := RandomNumberGenerator.new()
var _audio := San9AudioData.new()
var _root := Control.new()
var _player := AudioStreamPlayer.new()
var _ambience := AudioStreamPlayer.new()
var _cutin_player := AudioStreamPlayer.new()
var _fonts := San9FontData.new()
var _text := San9TextLayout.new()
var _map_effects: MapEffects
var _state: GameState
var _surface: Surface
var _backdrop: Vector2i
var _landscape: PackedByteArray
var _texture: ImageTexture


func setup(map_effects: MapEffects) -> void:
	_map_effects = map_effects
	layer = 47
	add_child(_root)
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_STOP
	_root.focus_mode = Control.FOCUS_ALL
	_root.gui_input.connect(_on_input)
	_web_screen = Backdrop.configure_screen(_root)
	_root.draw.connect(_draw)
	_root.add_child(_cover_layer)
	_root.hide()
	_player.bus = Preferences.EFFECTS_BUS
	add_child(_player)
	_ambience.bus = Preferences.EFFECTS_BUS
	add_child(_ambience)
	_cutin_player.bus = Preferences.EFFECTS_BUS
	add_child(_cutin_player)


func check(event: Dictionary, state: GameState, prefetch_terrain: CampaignTerrain = null) -> Error:
	if _art._bindings.is_empty():
		var error := _art.load_original()
		if error != OK:
			return error
	var font_error := Backdrop.ensure_font(_fonts)
	if font_error != OK:
		return font_error
	if _text.metadata.is_empty():
		var error := _text.load_rules()
		if error != OK:
			return error
	if _cues.is_empty():
		if _audio._bundle == null:
			var error := _audio.load_bundle()
			if error != OK:
				return error
		if prefetch_terrain != null:
			# The preceding announcement gives WebKit time to fetch the WAV pages.
			# play() still validates every sound before starting the map fade.
			for id: int in DUEL_SOUNDS:
				Backdrop.prefetch_effect(_audio, id)
		else:
			var cues: Dictionary[int, AudioStreamWAV] = {}
			for id: int in DUEL_SOUNDS:
				var cue := _audio.open_effect(id)
				if cue == null:
					return ERR_FILE_CORRUPT
				cues[id] = cue
			_cues = cues
			var ambient := _cues[AMBIENT_SOUND]
			ambient.loop_mode = AudioStreamWAV.LOOP_FORWARD
			ambient.loop_end = roundi(ambient.get_length() * ambient.mix_rate)
			_ambience.stream = ambient
	for bout: Dictionary in event["duel"]["bouts"]:
		var ids: Vector2i = bout["officers"]
		for side in 2:
			var person: GameState.Person = state.persons[ids[side]]
			if _portraits.has(person.portrait):
				continue
			if prefetch_terrain != null:
				# Fetch the original large portrait during the announcement.
				# play() still decodes it with the campaign's palette before fading.
				var face: Dictionary = _art._portraits.get(str(person.portrait), {})
				if face.is_empty():
					return ERR_FILE_CORRUPT
				Backdrop.prefetch(_art._bitmaps, face["member"], face["palette_member"], [int(face["image_index"])])
				continue
			var portrait := _art.read_portrait(state, person.portrait)
			if portrait == null:
				return ERR_FILE_CORRUPT
			_portraits[person.portrait] = portrait
	if prefetch_terrain != null:
		_prefetch_scenery(event, prefetch_terrain, state)
	return OK


func _prefetch_scenery(event: Dictionary, terrain: CampaignTerrain, state: GameState) -> void:
	var square: Vector2i = event["square"]
	var records := [_art.backdrop_record(terrain.terrain_groups[square.y * terrain.width + square.x], state.season())]
	# G_Ikki 9–39 holds the gauges, dialogue, panels, crowd and impacts.
	records.append_array(range(9, 40))
	for bout: Dictionary in event["duel"]["bouts"]:
		var ids: Vector2i = bout["officers"]
		for side in 2:
			var person: GameState.Person = state.persons[ids[side]]
			if _art.rider_record(side, person.female, 0) in records:
				continue
			for pose in 10:
				records.append(_art.rider_record(side, person.female, pose))
	Backdrop.prefetch(_art._bitmaps, Art.GRAPHICS, Art.PALETTES, records)


func play(event: Dictionary, terrain: CampaignTerrain, state: GameState) -> Error:
	var error := check(event, state)
	if error != OK:
		return error
	if _labels.is_empty():
		for field in ["strength_label", "stamina_label"]:
			_labels[field] = _caption(_art.panel_label(field), 1, 0, 0x4700)
	_state = state
	_bouts = event["duel"]["bouts"]
	_dialogues = event["duel"]["dialogue"]
	var square: Vector2i = event["square"]
	var cell := square.y * terrain.width + square.x
	if _surface == null:
		_surface = Surface.new(SIZE)
	_backdrop = Vector2i(terrain.terrain_groups[cell], state.season())
	_spectators.clear()
	for group: Dictionary in _art.spectators():
		for point: Array in group["positions"]:
			_spectators.append({"group": group, "side": int(group["side"]),
				"position": Vector2i(int(point[0]), int(point[1]))})
	_scene_time = 0.0
	_scene_tick = 0
	active = true
	bout_index = 0
	_entry_side = 0
	_approaching_sides = 3
	_phase = Phase.COVER_MAP
	_cover = 0
	_map_effects.begin_map_audio_fade()
	_root.show()
	_root.grab_focus()
	# Claim a stationary edge pointer before the map polls for scrolling.
	get_viewport().update_mouse_cursor_state()
	if DisplayServer.get_name() == "headless":
		_prepare_landscape(null)
	else:
		RenderingServer.frame_post_draw.connect(_capture_backdrop, CONNECT_ONE_SHOT)
	return OK


func _capture_backdrop() -> void:
	_prepare_landscape(get_viewport().get_texture().get_image())


func _prepare_landscape(backdrop: Image) -> void:
	var record := _art.backdrop_record(_backdrop.x, _backdrop.y)
	Backdrop.draw(_surface, backdrop, BACKDROP_TINT, BACKDROP_WEIGHT,
		[{"sprite": _art.graphic(record), "position": _art.backdrop_origin()}])
	_landscape = _surface.words
	_playback_sample_us = Time.get_ticks_usec()
	_start_cover(true)
	_map_effects.fade_map_audio(_cover)
	_root.queue_redraw()


func stop() -> void:
	if not active:
		return
	active = false
	if RenderingServer.frame_post_draw.is_connected(_capture_backdrop):
		RenderingServer.frame_post_draw.disconnect(_capture_backdrop)
	_landscape = PackedByteArray()
	if _web_screen != null:
		_web_screen.clear_cutin()
	_root.hide()
	_cover = 0
	_player.stop()
	_ambience.stop()
	_cutin_player.stop()
	_map_effects.finish_map_audio_fade()
	_bouts = []
	_dialogues = []
	_speech = {}
	_speech_queue.clear()
	_speech_done = Callable()
	_fighters.clear()
	_portraits.clear()
	_texture = null
	_surface = null
	_art.clear_frames()
	_state = null


func _start_replacement_in() -> void:
	var survivor := 1 - _entry_side
	var remaining := _stamina[survivor]
	bout_index += 1
	_prepare_bout()
	_stamina[survivor] = remaining
	_trail_start[survivor] = remaining
	_approaching_sides = 1 << _entry_side
	_phase = Phase.REPLACEMENT_IN
	_set_phase(Art.REPLACEMENT_FADE_MS / 1000.0)


func _prepare_bout() -> void:
	var bout: Dictionary = _bouts[bout_index]
	var ids: Vector2i = bout["officers"]
	_fighters.clear()
	for side in 2:
		var person: GameState.Person = _state.persons[ids[side]]
		var name := person.surname_code + person.given_name_code
		_fighters.append({"portrait": _portraits[person.portrait], "female": person.female,
			"name": _caption(name, 0, 7)})
		_set_strength(side, bout["strength"][side], bout["health"][side])
	_stamina = bout["stamina"]
	_trail_start = _stamina
	_trail_started_at.fill(_scene_time)
	_impact_age = REACTION_SECONDS
	_flash_age = REACTION_SECONDS
	_crowd_pose = Vector2i.ZERO
	_crowd_effects = Vector2i.ZERO
	_hit_streak = Vector2i.ZERO
	_blow_index = 0
	_phase_time = 0.0
	_frame_index = 0


func _start_entry_flourish() -> void:
	_crowd_pose[1 - _entry_side] = 0
	_entrance = _art.entrance_flourish((_motion_random.randi() & 1) == 0)
	_play_rider_sequence(Phase.ENTRY_FLOURISH, _entrance)


func _greet_entrant() -> void:
	if bout_index > 0:
		var survivor := 1 - _entry_side
		_stamina[survivor] = _bouts[bout_index]["stamina"][survivor]
		_trail_started_at[survivor] = _scene_time
		_crowd_effects[_entry_side] = 1
	_crowd_pose[_entry_side] = 1
	_play_sound(153)
	_phase = Phase.ENTRY_GREETING
	_phase_time = 0.0
	_frame_index = 0
	var lines: Array = _dialogues[bout_index]["opening"]
	_show_speech([lines[_entry_side if bout_index == 0 else 0]], _finish_entrance)


func _finish_entrance() -> void:
	if bout_index == 0 and _entry_side == 0:
		_entry_side = 1
		_start_entry_flourish()
		return
	_phase = Phase.APPROACH
	_crowd_pose = Vector2i.ZERO
	_crowd_effects = Vector2i.ZERO
	_play_sound(143)
	var duration := 0.0
	for side in 2:
		if (_approaching_sides & (1 << side)) != 0:
			duration = maxf(duration, _art.approach_duration(side))
	_set_phase(duration)


func _start_blow() -> void:
	_approaching_sides = 0
	_blow = _bouts[bout_index]["blows"][_blow_index]
	if _web_screen != null and int(_blow["outcome"]) == Round.Outcome.WOUND:
		Backdrop.prefetch_cutin(_art._bitmaps, _art.cutin(_wound_cutin_id())["frames"])
	_crowd_pose = Vector2i.ZERO
	_crowd_effects = Vector2i.ZERO
	_phase = Phase.READY
	var cue: Dictionary = _dialogues[bout_index]["strikes"][_blow_index]["before"]
	_show_speech([cue], _start_exchange)


func _start_exchange() -> void:
	_feints_remaining = Art.feint_count(_blow["outcome"], func() -> int: return _motion_random.randi_range(0, 2))
	_continue_exchange()


func _continue_exchange() -> void:
	if _feints_remaining == 0:
		_perform_blow()
		return
	_feints_remaining -= 1
	_feint_side = _motion_random.randi_range(0, 1)
	_feint_windup = Art.feint_windup(_motion_random.randi_range(0, 1) == 1)
	_phase = Phase.FEINT_WINDUP
	_set_phase(_feint_windup.y / 1000.0)


func _start_feint_parry() -> void:
	_phase = Phase.FEINT_PARRY
	_play_sound(Art.FEINT_PARRY_SOUND)
	_set_phase(_art.rider_pose_duration(1 - _feint_side, Art.FEINT_PARRY_POSE))


func _perform_blow() -> void:
	_swing = _art.opening_swing(_blow["outcome"])
	if _swing.is_empty():
		_start_windup()
		return
	_play_rider_sequence(Phase.OPENING_SWING, _swing)


func _play_rider_sequence(phase: Phase, sequence: Dictionary) -> void:
	_phase = phase
	_play_sound(int(sequence["sound"]))
	var duration := 0.0
	for msec: float in sequence["frame_msec"]:
		duration += msec
	_set_phase(duration / 1000.0)


func _start_windup() -> void:
	_windup = Art.strike_windup(_blow["outcome"], (_motion_random.randi() & 1) == 1)
	_phase = Phase.WINDUP
	_set_phase(float(_windup.y) / 1000.0)


func _wound_cutin_id() -> int:
	return Art.wound_cutin(int(_blow["attacking_side"]), _fighters[0]["female"], _fighters[1]["female"])


func _finish_opening_swing() -> void:
	if int(_blow["outcome"]) == Round.Outcome.WOUND:
		_start_cutin(_wound_cutin_id(), Phase.WINDUP)
	else:
		_start_windup()


func _start_cutin(id: int, next: Phase) -> void:
	_cutin = _art.cutin(id)
	_cutin_from = _phase
	_cutin_frame = int(_swing["frames"][-1]) if _phase == Phase.OPENING_SWING else _frame_index
	_cutin_next = next
	_cutin_step = 0
	_overlay_usec = 0
	_cutin_sample = Vector2i(0, 255)
	_cutin_player.stream = _cues[int(_cutin["sound"])]
	_cutin_player.play()
	_phase = Phase.CUTIN
	_set_phase(0.0)


func _advance_cutin(delta: float) -> void:
	if _cutin_sample.y == 0:
		_finish_cutin()
		return
	_overlay_usec += roundi(delta * 1000000.0)
	var frame_count: int = _cutin["frames"].size()
	var advanced := _overlay_usec >= Art.cutin_interval(_cutin_step, frame_count) * 1000
	if advanced:
		# The original callback advances one image or fade step and restarts its timer.
		_cutin_step += 1
		_overlay_usec = 0
		_cutin_sample = Art.cutin_sample(_cutin_step, frame_count)
	_update_frames(_frame_index, advanced)


func _finish_cutin() -> void:
	match _cutin_next:
		Phase.WINDUP: _start_windup()
		Phase.CROWD_REACTION: _react_to_hit()
		Phase.BOUT_RESULT: _show_bout_result()


func _start_impact() -> void:
	var attacker := int(_blow["attacking_side"])
	var target := 1 - attacker
	var result := Art.strike_impact(_blow["outcome"], _blow["stamina_after"], _windup.z)
	var trailing := _trailing_stamina(target)
	_stamina[target] = _blow["stamina_after"]
	_hit_streak[attacker] = Art.hit_streak(_hit_streak[attacker], _blow["outcome"], _blow["stamina_lost"],
		_stamina[attacker], _stamina[target])
	if _web_screen != null and (_stamina[target] == 0 or Art.stagger_cutin(_hit_streak[attacker], _stamina[target])):
		Backdrop.prefetch_cutin(_art._bitmaps, _art.cutin(Art.STAGGER_CUTIN)["frames"])
	if int(_blow["outcome"]) == Round.Outcome.WOUND:
		_set_strength(target, _blow["strength_after"], _blow["injury"])
	_trail_start[target] = trailing
	_trail_started_at[target] = _scene_time
	_reaction = result.x
	_play_sound(result.y)
	_impact_age = 0.0
	if int(_blow["outcome"]) >= Round.Outcome.HEAVY_HIT:
		_flash_age = 0.0
	_phase = Phase.IMPACT
	_set_phase(IMPACT_SECONDS)


func _finish_impact() -> void:
	var attacker := int(_blow["attacking_side"])
	if Art.stagger_cutin(_hit_streak[attacker], _stamina[1 - attacker]):
		_start_cutin(Art.STAGGER_CUTIN, Phase.CROWD_REACTION)
	else:
		_react_to_hit()


func _react_to_hit() -> void:
	var target := 1 - int(_blow["attacking_side"])
	var other := 1 - target
	var outcome := int(_blow["outcome"])
	if _stamina[target] == 0 or outcome >= Round.Outcome.HEAVY_HIT:
		_crowd_pose[target] = 1
		_crowd_pose[other] = 2
		if _stamina[target] != 0:
			_crowd_effects = _crowd_pose
		_play_sound(154 if other == 0 else 153)
	elif absi(_stamina.x - _stamina.y) >= 30:
		var higher := int(_stamina.y > _stamina.x)
		_crowd_pose[higher] = 1
		_crowd_pose[1 - higher] = 2
	elif outcome == Round.Outcome.GUARD and _stamina[target] < _stamina[other]:
		_crowd_pose[target] = 2
	if Art.stagger_cutin(_hit_streak[other], _stamina[target]):
		_crowd_pose[target] = 1
		_crowd_effects[target] = 1
	if _crowd_pose == Vector2i.ZERO:
		_advance_blow()
		return
	_phase = Phase.CROWD_REACTION
	_set_phase(REACTION_SECONDS)


func _advance_blow() -> void:
	if _stamina.x > 0 and _stamina.y > 0:
		_phase = Phase.READY
		var cue: Dictionary = _dialogues[bout_index]["strikes"][_blow_index]["after"]
		_show_speech([cue], _start_next_blow)
		return
	_start_cutin(Art.STAGGER_CUTIN, Phase.BOUT_RESULT)


func _start_next_blow() -> void:
	_blow_index += 1
	_start_blow()


func _show_bout_result() -> void:
	_phase = Phase.BOUT_RESULT
	_crowd_effects = _crowd_pose
	_play_sound(147 if _stamina.x > 0 else 146)
	_set_phase(REACTION_SECONDS)


func _finish_bout() -> void:
	_show_speech(_dialogues[bout_index]["closing"], _continue_bout)


func _continue_bout() -> void:
	if bout_index + 1 < _bouts.size():
		_entry_side = int(_bouts[bout_index]["losing_side"])
		_phase = Phase.REPLACEMENT_OUT
		_crowd_effects = Vector2i.ZERO
		_set_phase(Art.REPLACEMENT_FADE_MS / 1000.0)
	else:
		_phase = Phase.EXIT
		_crowd_effects = Vector2i.ZERO
		_set_phase(EXIT_HOLD)


func _set_phase(duration: float) -> void:
	_phase_time = 0.0
	_duration = duration
	_frame_index = 0
	_compose()


func _ready() -> void:
	get_viewport().size_changed.connect(_cancel_mouse_press)


func _notification(what: int) -> void:
	if what in [NOTIFICATION_WM_WINDOW_FOCUS_OUT, NOTIFICATION_PAUSED]:
		_speech_inputs.clear()
		_playback_left = false
	elif what == NOTIFICATION_WM_MOUSE_EXIT:
		_cancel_mouse_press()
	if what == NOTIFICATION_UNPAUSED:
		_playback_sample_us = Time.get_ticks_usec()


func _elapsed_since_sample(now: int) -> float:
	# The original timers include time spent waiting for the window to refresh.
	return (now - _playback_sample_us) * Engine.time_scale / 1000000.0


func _take_elapsed() -> float:
	var now := Time.get_ticks_usec()
	var elapsed := _elapsed_since_sample(now)
	_playback_sample_us = now
	return elapsed


func _advance_scene_clock(delta: float) -> void:
	_scene_time += delta
	_impact_age += delta
	_flash_age += delta


func _process(_engine_delta: float) -> void:
	if not active or _landscape.is_empty():
		return
	_advance_playback(_take_elapsed())


func _advance_playback(delta: float) -> void:
	if not active or _landscape.is_empty():
		return
	if _phase in [Phase.COVER_MAP, Phase.REVEAL_DUEL]:
		_advance_fade(delta)
		return
	if _phase == Phase.EXIT and (_elapsed_ms(_phase_time + delta) >= _elapsed_ms(EXIT_HOLD) or _left_pressed()):
		stop()
		finished.emit(OK)
		return
	_advance_scene_clock(delta)
	if _phase == Phase.CUTIN:
		_advance_cutin(delta)
		return
	if not _speech.is_empty():
		_speech_elapsed += delta
		if _elapsed_ms(_speech_elapsed) >= _elapsed_ms(SPEECH_HOLD):
			_next_speech()
		elif _phase == Phase.ENTRY_GREETING:
			_phase_time += delta
			_update_frames(_rider_tick(_phase_time) % 8)
		else:
			_update_frames(_frame_index)
		return
	var replacing := _phase in [Phase.REPLACEMENT_IN, Phase.REPLACEMENT_OUT]
	var previous_mode := _replacement_mode() if replacing else 0
	_phase_time += delta
	if _elapsed_ms(_phase_time) >= _elapsed_ms(_duration) or (_phase == Phase.FEINT_PARRY and _left_pressed()):
		match _phase:
			Phase.REPLACEMENT_OUT: _start_replacement_in()
			Phase.REPLACEMENT_IN: _start_entry_flourish()
			Phase.ENTRY_FLOURISH: _greet_entrant()
			Phase.APPROACH: _start_blow()
			Phase.FEINT_WINDUP: _start_feint_parry()
			Phase.FEINT_PARRY: _continue_exchange()
			Phase.OPENING_SWING: _finish_opening_swing()
			Phase.WINDUP: _start_impact()
			Phase.IMPACT: _finish_impact()
			Phase.CROWD_REACTION: _advance_blow()
			Phase.BOUT_RESULT: _finish_bout()
		return
	var frame := _rider_tick(_phase_time) % 8
	if _phase == Phase.OPENING_SWING:
		frame = _sequence_frame(_swing)
	elif _phase == Phase.ENTRY_FLOURISH:
		frame = _sequence_frame(_entrance)
	_update_frames(frame, replacing and previous_mode != _replacement_mode())


static func _elapsed_ms(seconds: float) -> int:
	# Restore whole microseconds before truncating to the original millisecond clock.
	return roundi(seconds * 1000000.0) / 1000


static func _rider_tick(seconds: float) -> int:
	return _elapsed_ms(seconds) / Art.RIDER_FRAME_MS


func _replacement_mode() -> int:
	# Opacity follows elapsed time independently of the rider pose.
	return Art.replacement_mode(_phase == Phase.REPLACEMENT_IN, _elapsed_ms(_phase_time))


func _flash_frame() -> int:
	if _flash_age >= REACTION_SECONDS:
		return -1
	return _elapsed_ms(_flash_age) / int(_art.effect(0)["frame_msec"])


func _impact_frame() -> int:
	# These poses continue timing from contact even after the phase changes.
	var pose_phase := _cutin_from if _phase == Phase.CUTIN else _phase
	if (pose_phase == Phase.CROWD_REACTION and (_stamina.x == 0 or _stamina.y == 0)) \
			or (_phase == Phase.CUTIN and pose_phase == Phase.IMPACT):
		return mini(_rider_tick(_impact_age), 7)
	return -1


func _update_frames(frame: int, overlay_changed := false) -> void:
	# Each stamina trail starts on its own hit or recovery, between crowd ticks.
	if frame != _frame_index or _rider_tick(_scene_time) != _scene_tick \
			or _flash_frame() != _drawn_flash_frame or _impact_frame() != _drawn_impact_frame \
			or _trailing_stamina(0) != _drawn_trails.x or _trailing_stamina(1) != _drawn_trails.y:
		_frame_index = frame
		_compose()
	elif overlay_changed:
		# The cut-in fades every 25 ms, independently of the riders beneath it.
		if _phase == Phase.CUTIN and _web_screen != null:
			_update_web_cutin()
		else:
			_compose()


func _advance_fade(delta: float) -> void:
	var closing := _phase == Phase.COVER_MAP
	if closing and _cover == 255:
		_phase = Phase.REVEAL_DUEL
		_start_cover(false)
		_ambience.volume_db = _fade_gain()
		_ambience.play()
		_prepare_bout()
		_compose()
		return
	if not closing and _cover == 0:
		_start_entry_flourish()
		return
	var previous := _cover
	_poll_cover(delta, _left_pressed())
	if _cover == previous:
		return
	if closing:
		_map_effects.fade_map_audio(_cover)
	else:
		_ambience.volume_db = _fade_gain()


func _start_cover(closing: bool) -> void:
	_overlay_usec = 0
	_fade_step = FADE_STEP if closing else -FADE_STEP
	_cover = FADE_STEP if closing else 255 - FADE_STEP


func _poll_cover(delta: float, left_pressed: bool) -> void:
	_overlay_usec += roundi(delta * 1000000.0)
	if _overlay_usec >= FADE_INTERVAL_USEC:
		var steps := _overlay_usec / FADE_INTERVAL_USEC
		_cover = clampi(_cover + _fade_step * steps, 0, 255)
		_overlay_usec = 0
	# A left press speeds up the rest of this direction, even after release.
	if left_pressed:
		_fade_step = signi(_fade_step) * 2 * FADE_STEP


func _show_speech(cues: Array, done: Callable) -> void:
	for cue: Dictionary in cues:
		if not cue.is_empty():
			_speech_queue.append(cue)
	_speech_done = done
	_next_speech()


func _next_speech() -> void:
	_speech_inputs.clear()
	if _speech_queue.is_empty():
		_speech = {}
		var done := _speech_done
		_speech_done = Callable()
		done.call()
		return
	_speech = _speech_queue.pop_front()
	_speech_elapsed = 0.0
	var pages := OrdinaryMessage._split_pages(_speech["text"])
	var raw: PackedByteArray = pages[0]
	_speech_columns = OrdinaryMessage._measure(raw)[0]
	_speech_layout = _text.layout_bytes(raw, 0, Vector2i.ZERO, 4, 0, 0)
	_compose()


func _cancel_mouse_press() -> void:
	_speech_inputs.erase(MOUSE_BUTTON_LEFT)
	_speech_inputs.erase(MOUSE_BUTTON_RIGHT)
	_playback_left = false


func _input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		if (_playback_left or not _speech_inputs.is_empty()) and not get_viewport().get_visible_rect().has_point(event.position):
			_cancel_mouse_press()
		return
	if not event is InputEventMouseButton or event.button_index not in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]:
		return
	if event.pressed and (not WindowPlayback.focused or not WindowPlayback.pointer_inside):
		return
	var mask: int = 1 << (event.button_index - 1)
	var started_here := (_held_buttons & mask) != 0
	_held_buttons &= ~mask
	if event.button_index == MOUSE_BUTTON_LEFT:
		_playback_left = event.pressed and not event.is_canceled() and get_viewport().get_visible_rect().has_point(event.position)
	if event.pressed and active:
		_held_buttons |= mask
	elif not event.pressed and started_here and not active:
		# A press can outlast the duel and reach the next map or message.
		captured_mouse_release.emit(event.button_index)
		get_viewport().set_input_as_handled()


func _left_pressed() -> bool:
	return _playback_left and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)


func _on_input(event: InputEvent) -> void:
	if _speech.is_empty() or OrdinaryMessage.page_release(event, _root, _speech_inputs, false) == 0:
		return
	# A release can arrive before the next refresh. Leave an early click's
	# time for the pending frame, including the entrant's animation.
	var now := Time.get_ticks_usec()
	var elapsed := _elapsed_since_sample(now)
	if _elapsed_ms(_speech_elapsed + elapsed) < 50:
		return
	_playback_sample_us = now
	_advance_scene_clock(elapsed)
	_next_speech()


func _fade_gain() -> float:
	return _audio.native_volume((256 - _cover) * 100 / 256) / 100.0


func _sequence_frame(sequence: Dictionary) -> int:
	var msec := _elapsed_ms(_phase_time)
	for index in sequence["frames"].size():
		msec -= int(sequence["frame_msec"][index])
		if msec < 0:
			return int(sequence["frames"][index])
	return int(sequence["frames"][-1])


func _play_sound(id: int) -> void:
	_player.stream = _cues[id]
	_player.play()


func _trailing_stamina(side: int) -> int:
	var ticks := _rider_tick(_scene_time - _trail_started_at[side])
	return Art.stamina_after_ticks(_trail_start[side], _stamina[side], ticks)


func _set_strength(side: int, strength: int, injury: int) -> void:
	var number := ("%3d" % strength).to_ascii_buffer()
	_fighters[side].erase("captions")
	_fighters[side]["strength"] = _caption(number, 0, 2 if injury > 0 else 7)


func _caption(bytes: PackedByteArray, font: int, style: int, flags := 0) -> Dictionary:
	return _text.layout_bytes(bytes + PackedByteArray([0]), font, Vector2i.ZERO, 0, style, flags)


func _draw_portrait(side: int, canvas: Image) -> void:
	var fighter: Dictionary = _fighters[side]
	var portrait: San9IndexedBitmap = fighter["portrait"]
	var at := _art.panel_origin(side, "portrait")
	if _surface.has_native_pixels():
		portrait.draw(_surface, at, Rect2i(Vector2i.ZERO, SIZE), 0, false)
		return
	# Face colours stay fixed until the fighter is replaced. Only DIB index
	# zero is transparent, including when another index contains the same RGB.
	var size := portrait.size
	var area := Rect2i(Vector2i.ZERO, size)
	if not fighter.has("face"):
		var face := Surface.new(size, false)
		portrait.draw(face, Vector2i.ZERO, area, 0, false)
		var mask := PackedByteArray()
		mask.resize(size.x * size.y * 2)
		for y in size.y:
			for x in size.x:
				mask[(y * size.x + x) * 2 + 1] = portrait.pixels[y * portrait.stride + x]
		fighter["face"] = Image.create_from_data(size.x, size.y, false, Image.FORMAT_RG8, face.words)
		fighter["mask"] = Image.create_from_data(size.x, size.y, false, Image.FORMAT_LA8, mask)
	canvas.blit_rect_mask(fighter["face"], fighter["mask"], area, at)


func _draw_captions(side: int, canvas: Image) -> void:
	if _surface.has_native_pixels():
		_write_captions(_surface, side)
		return
	var fighter := _fighters[side]
	if not fighter.has("captions"):
		var passes := CaptionPasses.new()
		_write_captions(passes, side)
		fighter["captions"] = passes
	fighter["captions"].draw(canvas)


func _write_captions(target, side: int) -> void:
	var panel := _art.panel_origin(side, "origin")
	for field in _labels:
		_text.draw(target, _labels[field], _fonts, _art._bitmaps,
			panel + _art.panel_origin(side, field), Rect2i(Vector2i.ZERO, SIZE), true)
	for field in ["name", "strength"]:
		_text.draw(target, _fighters[side][field], _fonts, _art._bitmaps,
			panel + _art.panel_origin(side, field), Rect2i(Vector2i.ZERO, SIZE), true)


func _compose() -> void:
	_scene_tick = _rider_tick(_scene_time)
	_drawn_impact_frame = _impact_frame()
	OriginalImage.restore_rgb555(_surface, _landscape)
	_draw_actors()
	_drawn_flash_frame = _flash_frame()
	if _drawn_flash_frame >= 0:
		_art.draw_effect(_surface, _art.effect(0), 0, _elapsed_ms(_flash_age))
	for side in 2:
		if _crowd_effects[side] != 0:
			_art.draw_effect(_surface, _art.effect(_crowd_effects[side]), side, _elapsed_ms(_phase_time))
	# The two panels occupy opposite corners. Share their masked image passes,
	# then blend edges against this frame's portrait and battlefield pixels.
	var canvas: Image
	if not _surface.has_native_pixels():
		canvas = Image.create_from_data(SIZE.x, SIZE.y, false, Image.FORMAT_RG8, _surface.words)
	for side in 2:
		_draw_portrait(side, canvas)
		_art.draw_panel(_surface, side, canvas)
	if canvas != null:
		_surface._words = canvas.get_data()
	for side in 2:
		if canvas != null:
			_art.blend_panel_edges(_surface.words, SIZE.x, side)
		_drawn_trails[side] = _trailing_stamina(side)
		if canvas == null:
			_art.draw_stamina(_surface, side, _stamina[side], _drawn_trails[side])
	if canvas != null:
		canvas.set_data(SIZE.x, SIZE.y, false, Image.FORMAT_RG8, _surface.words)
	for side in 2:
		if canvas != null:
			_art.draw_stamina_on_canvas(canvas, side, _stamina[side], _drawn_trails[side])
		_draw_captions(side, canvas)
	if canvas != null:
		_surface._words = canvas.get_data()
	if _web_screen != null:
		_update_web_cutin()
	elif _phase == Phase.CUTIN:
		_art.draw_cutin(_surface, _cutin, _cutin_sample)
	if not _speech.is_empty():
		var origin := _art.draw_dialogue(_surface, _speech["side"], _speech_columns)
		_text.draw(_surface, _speech_layout, _fonts, _art._bitmaps, origin, Rect2i(Vector2i.ZERO, SIZE), true)
	if OS.has_feature("web"):
		_texture = Backdrop.upload_rgb555(_texture, _surface)
	else:
		_texture = OriginalImage.present_rgb8(_texture, SIZE, _surface.to_rgb8())
	_root.queue_redraw()


func _update_web_cutin() -> void:
	if _phase == Phase.CUTIN and _cutin_sample.y > 0:
		var record := int(_cutin["frames"][_cutin_sample.x]["record"])
		_web_screen.show_cutin(_art._bitmaps, record, int(_cutin["palette"]), _cutin_sample.y)
	else:
		_web_screen.clear_cutin()


func _draw_actors() -> void:
	var actors := _spectators.duplicate()
	var pose_frame := _cutin_frame if _phase == Phase.CUTIN else _frame_index
	for side in [1, 0]:
		actors.append(_rider_state(side))
	actors.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["position"].y < b["position"].y)
	# Batch adjacent spectators without crossing a rider in the depth order.
	var crowd: Image
	var scripted := not _surface.has_native_pixels()
	for actor: Dictionary in actors:
		var side := int(actor["side"])
		if actor.has("group"):
			var pose := _crowd_pose[side]
			var tick := _scene_tick if pose == 0 else pose_frame
			if scripted and crowd == null:
				crowd = Image.create_from_data(SIZE.x, SIZE.y, false, Image.FORMAT_RG8, _surface.words)
			_art.draw_spectator(_surface, actor["group"], pose, tick, actor["position"], crowd)
		else:
			if crowd != null:
				_surface._words = crowd.get_data()
				crowd = null
			_art.draw_rider(_surface, side, _fighters[side]["female"], actor["pose"], actor["frame"], actor["position"], actor["mode"])
	if crowd != null:
		_surface._words = crowd.get_data()


func _rider_state(side: int) -> Dictionary:
	var pose_phase := _cutin_from if _phase == Phase.CUTIN else _phase
	var frame := _cutin_frame if _phase == Phase.CUTIN else _frame_index
	var position := _art.rider_contact(side)
	var pose := 0
	var mode := 0
	if pose_phase == Phase.ENTRY_FLOURISH and side != _entry_side:
		frame = _scene_tick % 8
	if (_approaching_sides & (1 << side)) != 0:
		position = _art.rider_origin(side)
		if pose_phase == Phase.APPROACH:
			position = _art.approach_position(side, _rider_tick(_phase_time))
			pose = 2 if position != _art.rider_contact(side) else 0
		elif pose_phase == Phase.ENTRY_FLOURISH and side == _entry_side:
			pose = int(_entrance["pose"])
	if pose_phase in [Phase.BOUT_RESULT, Phase.EXIT, Phase.REPLACEMENT_OUT] and _stamina[side] == 0:
		pose = 3
	elif pose_phase == Phase.CROWD_REACTION and _stamina[side] == 0:
		pose = 9
		frame = _impact_frame()
	elif pose_phase in [Phase.FEINT_WINDUP, Phase.FEINT_PARRY]:
		if side == _feint_side:
			pose = _feint_windup.x
			if pose_phase == Phase.FEINT_PARRY:
				frame = mini(_rider_tick(_phase_time) + _feint_windup.y / Art.RIDER_FRAME_MS, 7)
		elif pose_phase == Phase.FEINT_PARRY:
			pose = Art.FEINT_PARRY_POSE
	elif pose_phase in [Phase.WINDUP, Phase.OPENING_SWING, Phase.IMPACT] and side == int(_blow["attacking_side"]):
		pose = 6 if pose_phase == Phase.OPENING_SWING else _windup.x
	elif pose_phase == Phase.IMPACT:
		pose = _reaction
	if side == _entry_side and pose_phase in [Phase.REPLACEMENT_OUT, Phase.REPLACEMENT_IN]:
		mode = _replacement_mode()
	if pose == 0 and (_phase == Phase.CUTIN or not _speech.is_empty()):
		frame = _scene_tick % 8
	elif _phase == Phase.CUTIN and pose_phase == Phase.IMPACT:
		frame = _impact_frame()
	return {"side": side, "position": position, "pose": pose, "frame": frame, "mode": mode}


func _draw() -> void:
	if not active or _landscape.is_empty():
		return
	if _phase != Phase.COVER_MAP:
		_root.draw_texture(_texture, Vector2.ZERO)
