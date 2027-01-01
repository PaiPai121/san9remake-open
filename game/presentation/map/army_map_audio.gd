extends Node
## The original mono loops attached to moving and working armies.

const GamePreferences := preload("res://presentation/game_preferences.gd")
const ACTOR_RULES := "res://assets/original/map/actors.json"
const CHANNEL_COUNT := 13
const STOP_STEPS := 6
const STOP_STEP_SECONDS := 0.033

enum Activity { MARCH, CONTACT }

class Voice:
	var army := -1
	var sample := -1
	var native_pan := 0
	var pan_correction_db := 0.0
	var native_volume := 0
	var player := AudioStreamPlayer.new()
	var panner := AudioEffectPanner.new()
	var fade: Tween

var audio: San9AudioData
var _channels: Array[Voice] = []
var _playing: Array[Voice] = []
var _clips: Dictionary[int, AudioStreamWAV] = {}
var _actor_audio: Dictionary
var _march_volume := 100
var _work_volume := 0
var _covered := false


func begin() -> void:
	stop(false)
	_work_volume = 0


func set_levels(marching: bool, working: bool) -> void:
	_march_volume = clampi(_march_volume + (8 if marching else -8), 0, 100)
	_work_volume = clampi(_work_volume + (8 if working else -8), 0, 100)


func has_voice(army: int, sample: int) -> bool:
	return _playing.any(func(voice: Voice) -> bool: return voice.army == army and voice.sample == sample)


func play_march(army: int, sprite_type: int, controls: Dictionary, rng: RandomNumberGenerator) -> void:
	if not controls["audible"]:
		return
	play(army, sprite_sound(sprite_type, Activity.MARCH, rng), controls)


func sprite_sound(sprite_type: int, activity: Activity, rng: RandomNumberGenerator) -> int:
	if _actor_audio.is_empty():
		_actor_audio = JSON.parse_string(FileAccess.get_file_as_string(ACTOR_RULES))
	var first := int(_actor_audio["unit_sound_rows"][activity][sprite_type][0])
	var end := int(_actor_audio["unit_sound_random_upper_by_base"].get(str(first), first + 1))
	return rng.randi_range(first, end - 1) if end - first > 1 else first


func play(army: int, sample: int, controls: Dictionary) -> void:
	if _covered or not controls.get("audible", false):
		return
	if audio.metadata.is_empty() and audio.load_bundle() != OK:
		push_error("Cannot load original army sound effects")
		return
	var native_pan := audio.native_pan(int(controls["pan_percent"]))
	var duplicates := 0
	for voice: Voice in _playing:
		if voice.sample == sample:
			duplicates += 1
			if duplicates >= 3 or (sample >= 30 and absi(voice.native_pan - native_pan) < 100):
				return
	for voice: Voice in _playing:
		if voice.army == army and _same_family(voice.sample, sample) and voice.fade == null:
			_refresh_voice(voice, controls, native_pan)
			return
	if not _clips.has(sample):
		var clip := audio.open_effect(sample)
		clip.loop_mode = AudioStreamWAV.LOOP_FORWARD
		clip.loop_end = clip.data.size() / 2  # The original clips are all 16-bit mono.
		_clips[sample] = clip
	var voice := _available_channel()
	voice.army = army
	voice.sample = sample
	voice.player.stream = _clips[sample]
	_refresh_voice(voice, controls, native_pan)
	voice.player.play()


func refresh(controls_at_army: Callable) -> void:
	if _covered:
		return
	for voice: Voice in _playing.duplicate():
		if voice.fade != null:
			continue
		var controls: Dictionary = controls_at_army.call(voice.army, voice.sample)
		if controls.get("audible", false) and int(controls["volume_percent"]) > 0:
			_refresh_voice(voice, controls, audio.native_pan(int(controls["pan_percent"])))
		elif controls.get("retiring", false):
			_fade_out(voice)
		else:
			_release(voice)


func remove_army(army: int) -> void:
	for voice: Voice in _playing.duplicate():
		if voice.army == army:
			_fade_out(voice)


func begin_cover() -> void:
	for voice: Voice in _playing.duplicate():
		if voice.fade != null:
			_release(voice)
	_covered = true


func apply_cover(volume_db: float, covered: bool) -> void:
	for voice: Voice in _playing:
		if covered:
			voice.player.stop()
		else:
			_set_volume(voice, volume_db)


func finish_cover() -> void:
	_covered = false
	for voice: Voice in _playing:
		_set_volume(voice, voice.native_volume / 100.0)
		voice.player.play()


func stop(fade: bool) -> void:
	for voice: Voice in _playing.duplicate():
		if fade and not _covered:
			_fade_out(voice)
		else:
			_release(voice)


func _exit_tree() -> void:
	stop(false)
	for voice: Voice in _channels:
		AudioServer.remove_bus(AudioServer.get_bus_index(voice.player.bus))


func _available_channel() -> Voice:
	for voice: Voice in _channels:
		if voice.army < 0:
			return voice
	if _channels.size() == CHANNEL_COUNT:
		var oldest := _playing.front() as Voice
		_release(oldest)
		return oldest
	var voice := Voice.new()
	var bus := StringName("ArmyMap%d_%d" % [get_instance_id(), _channels.size()])
	AudioServer.add_bus()
	var index := AudioServer.bus_count - 1
	AudioServer.set_bus_name(index, bus)
	AudioServer.set_bus_send(index, GamePreferences.EFFECTS_BUS)
	AudioServer.add_bus_effect(index, voice.panner)
	voice.player.bus = bus
	add_child(voice.player)
	_channels.append(voice)
	return voice


func _refresh_voice(voice: Voice, controls: Dictionary, native_pan: int) -> void:
	if voice.native_pan != native_pan:
		voice.native_pan = native_pan
		var quiet_side := db_to_linear(-absi(native_pan) / 100.0)
		voice.panner.pan = signf(native_pan) * (1.0 - quiet_side) / (1.0 + quiet_side)
		# Cancel the panner's boost on the louder side, including during fades.
		voice.pan_correction_db = linear_to_db(1.0 + absf(voice.panner.pan))
	var scale := _march_volume if voice.sample >= 30 else _work_volume
	voice.native_volume = audio.native_volume(scale * int(controls["volume_percent"]) / 100)
	_set_volume(voice, voice.native_volume / 100.0)
	_playing.erase(voice)
	_playing.append(voice)


static func _set_volume(voice: Voice, volume_db: float) -> void:
	voice.player.volume_db = volume_db - voice.pan_correction_db


static func _same_family(first: int, second: int) -> bool:
	return first == second or (first >= 30 and second >= 30 and (first - 30) / 3 == (second - 30) / 3)


func _release(voice: Voice) -> void:
	if voice.fade != null:
		voice.fade.kill()
		voice.fade = null
	_playing.erase(voice)
	voice.player.stop()
	voice.player.stream = null
	voice.army = -1


func _fade_out(voice: Voice) -> void:
	if voice.fade != null:
		return
	voice.fade = create_tween()
	for step in range(1, STOP_STEPS):
		var volume := voice.native_volume - (voice.native_volume + 10000) * step / (STOP_STEPS - 1)
		voice.fade.tween_interval(STOP_STEP_SECONDS)
		voice.fade.tween_callback(_set_volume.bind(voice, volume / 100.0))
	voice.fade.tween_interval(STOP_STEP_SECONDS)
	voice.fade.tween_callback(_release.bind(voice))
