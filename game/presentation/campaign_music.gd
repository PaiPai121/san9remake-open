extends AudioStreamPlayer
## Plays the original soundtrack for the command and execution phases.

const AudioData = preload("res://scripts/original/audio_data.gd")
const GamePreferences = preload("res://presentation/game_preferences.gd")
const SILENCE := -1
const FADE_STEPS := 30
const FADE_STEP_TIME := 0.033

var track := SILENCE
var _audio := AudioData.new()
var _requested := SILENCE
var _fade: Tween
var _prefetch: JavaScriptObject
var _interlude_active := false


func _ready() -> void:
	bus = GamePreferences.MUSIC_BUS


func play_track(id: int, fade_steps := FADE_STEPS) -> void:
	if id == _requested or DisplayServer.get_name() == "headless":
		return
	_requested = id
	if _interlude_active:
		return
	_cancel_fade()
	if id == track:
		volume_db = 0.0
		return
	if not playing:
		_start_track(id)
		return
	var initial_gain := volume_db
	_begin_fade(id)
	for step in fade_steps:
		var remaining := (1.0 + initial_gain / 100.0) * float(fade_steps - step) / fade_steps
		var gain := maxf(-100.0, initial_gain + float(int(log(remaining) * 1000.0)) / 100.0) if remaining > 0.0 else -100.0
		_fade.tween_callback(func() -> void: volume_db = gain)
		_fade.tween_interval(FADE_STEP_TIME)
	_fade.tween_callback(func() -> void: volume_db = -100.0)
	_fade.tween_interval(FADE_STEP_TIME)
	_fade.tween_callback(func() -> void: _start_track(id))


func stop_track() -> void:
	_requested = SILENCE
	_interlude_active = false
	_cancel_fade()
	_start_track(SILENCE)


func play_interlude(id: int, loop := false) -> void:
	if DisplayServer.get_name() == "headless":
		return
	_interlude_active = true
	_cancel_fade()
	if not playing:
		_start_track(id, loop)
		return
	_begin_fade(id)
	_fade.tween_callback(func() -> void: volume_db = linear_to_db(0.5))
	_fade.tween_interval(0.25)
	_fade.tween_callback(func() -> void: volume_db = linear_to_db(0.25))
	_fade.tween_interval(0.25)
	_fade.tween_callback(func() -> void: _start_track(id, loop))


func restore_after_interlude() -> void:
	if not _interlude_active:
		return
	_interlude_active = false
	_cancel_fade()
	if track == _requested and playing:
		volume_db = 0.0
	else:
		_start_track(_requested)


func _begin_fade(id: int) -> void:
	_fade = create_tween()
	if OS.has_feature("web") and id != SILENCE:
		var entry: Dictionary = _audio.music_metadata.tracks[str(id)]
		_prefetch = JavaScriptBridge.get_interface("san9Backdrop").prefetchMusic(
			int(entry.bundle_offset), int(entry.pcm_bytes))


func _stop_prefetch() -> void:
	if _prefetch != null:
		_prefetch.abort()
		_prefetch = null


func _exit_tree() -> void:
	_stop_prefetch()


func _cancel_fade() -> void:
	_stop_prefetch()
	if _fade != null:
		_fade.kill()
		_fade = null


func _start_track(id: int, loop := true) -> void:
	_stop_prefetch()
	_fade = null
	stop()
	stream = null
	if id == SILENCE:
		track = id
		return
	if _audio.music_metadata.is_empty() and (_audio.load_bundle() != OK or _audio.load_music_bundle() != OK):
		_requested = SILENCE
		track = SILENCE
		push_error("The original campaign soundtrack could not be loaded")
		return
	var music := _audio.open_music(id)
	if loop:
		music.loop_mode = AudioStreamWAV.LOOP_FORWARD
		music.loop_begin = 0
		music.loop_end = int(_audio.music_metadata.tracks[str(id)].frames)
	stream = music
	track = id
	volume_db = 0.0
	play()


static func command_track(state: GameState) -> int:
	return state.season() + (7 if _royal(state) else 3)


static func execution_track(state: GameState) -> int:
	var royal := int(_royal(state))
	var marching := false
	for group: Dictionary in [state.cities, state.facilities, state.armies]:
		for unit: RefCounted in group.values():
			var owner: GameState.Force = state.forces.get(unit.owner)
			if unit.military_status == 0 or owner == null or owner.parent_force != state.player_force:
				continue
			var flags: int = unit.military_flags
			var combat_mask := 0x400000 if (flags & 1) != 0 else 0x400004
			if (flags & combat_mask) != 0:
				return 11 + royal
			var order: int = 52 if unit.military_status in [4, 7] else unit.order_type
			marching = marching or (order >= 38 and order <= 52)
	return 13 + royal if marching else 15


static func _royal(state: GameState) -> bool:
	var controlled: GameState.Force = state.forces.get(state.player_force)
	return controlled != null and controlled.rank <= 2
