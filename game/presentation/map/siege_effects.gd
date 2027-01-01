extends Node2D
## Timed map combat effects using the original sprites and PCM.

signal map_audio_gain_changed(volume_db: float, covered: bool)
signal attack_pose_advanced(part: Dictionary)

var projectile_material: ShaderMaterial

const WindowPlayback := preload("res://presentation/desktop_window.gd")
const ART := "res://imported/sprites/combat/"
const ArrowFlight = preload("res://presentation/battle/arrow_flight.gd")
const Backdrop = preload("res://presentation/battle/closeup_backdrop.gd")
const BattleMotion = preload("res://presentation/battle/battle_motion.gd")
const GamePreferences = preload("res://presentation/game_preferences.gd")
const OriginalAudio = preload("res://scripts/original/audio_data.gd")
const ArmyMapAudio := preload("res://presentation/map/army_map_audio.gd")
const MapBackdropSprite := preload("res://presentation/map/map_backdrop_sprite.gd")
const PROJECTILE_BLEND := preload("res://presentation/map/projectile_blend.gdshader")
const PALETTE_BLEND := preload("res://presentation/map/map_palette_sprite.gdshader")
const RAM := 12
const CATAPULT := 13
const STONE := 5608
const GARRISON_ROCK := 5609
const ARROW := 5610
const IMPACT := 5636
const GARRISON_IMPACT := 5637
const FLIGHT_FRAME_MS := 64
const GARRISON_ROCK_FADE_STEPS := 8
const GARRISON_ROCK_SPEED := 16
const GARRISON_ROCK_OFFSET := Vector2i(-13, -23)
const ARROW_SPACING := 0.2
const IMPACT_FRAME_MS := 100
const IMPACT_OFFSETS := [Vector2i(-11, -8), Vector2i(-14, -4)]
const GARRISON_IMPACT_OFFSETS := [Vector2i(-39, -4), Vector2i(-24, -1), Vector2i(-9, -4), Vector2i(5, -12)]
const RETIREMENT_AUDIO := [85, 85, 85, 85, 85, 88, 88, 88, 85, 85, 93, 85, 91, 91, 91, 91, 89, 89, 90, 90]
const SEPARATION_DELAY_MS := 500
const SEPARATION_FRAME_MS := 125

class Projectile:
	var sprite: Sprite2D
	var arc: PackedVector3Array
	var route: PackedVector2Array
	var release_at: int
	var last_frame_at: int
	var step := 0
	var landed := false
	var release_sound: AudioStreamWAV
	var release_sound_at: int
	var release_sound_point: Vector2i
	var impact: Texture2D
	var landing_sound: AudioStreamWAV

class Retirement:
	var body: MapBackdropSprite
	var period: int
	var last_frame_at: int
	var fade_step := 0
	var plays_ending_sound: bool
	var separation: Sprite2D
	var separation_started_at: int
	var separation_last_frame_at := -1
	var separation_pending := true

var _textures := {}
var _sounds := {}
var _audio := OriginalAudio.new()
var army_audio := ArmyMapAudio.new()
var march_step := 0
var _landing_audio := Node.new()
var _ambience := AudioStreamPlayer.new()
var _ambience_clips: Dictionary[int, AudioStreamWAV] = {}
var _ambience_active := false
var _visible_armies := false
var _next_ambience_poll := 0
var _next_ambience_scan := 0
var _next_ambience_gain := 0
var _ambience_percent := 0
var _ambience_gain_db := -100.0
var _ambience_stop_fade: Tween
var _map_audio_fading := false
var _map_audio_percent := 100
var _attack_rng := RandomNumberGenerator.new()
var _strips: Dictionary[Sprite2D, Dictionary] = {}
var _projectiles: Array[Projectile] = []
var _impacts: Dictionary[Sprite2D, int] = {}
var _playback_us := 0
var _pose_us := 0
var _playback_sample_us := 0
var _playback_paused := false
var _sound_controls: Callable
var _impact_material := rgb555_material(96)
var _retirements: Array[Retirement] = []
var _retirement_palette := ShaderMaterial.new()
var _retirement_additive := rgb555_material(256, true)


func _ready() -> void:
	_retirement_palette.shader = PALETTE_BLEND
	add_child(_landing_audio)
	army_audio.audio = _audio
	add_child(army_audio)
	_ambience.bus = GamePreferences.EFFECTS_BUS
	add_child(_ambience)


func prepare_contact_sound(kind: int, building: bool, rng: RandomNumberGenerator) -> Dictionary:
	var sample := 72 if kind == RAM and building else army_audio.sprite_sound(kind, ArmyMapAudio.Activity.CONTACT, rng)
	var sound := _sound(sample) if sample >= 0 else null
	return {"error": ERR_FILE_NOT_FOUND if sample >= 0 and sound == null else OK, "sound": sound}


func prepare_stone(source: Vector2i, launch: Vector2i, target: Vector2i, rng: RandomNumberGenerator) -> Dictionary:
	var stone := _texture(STONE)
	var impact := _texture(IMPACT)
	var release := _sound(70)
	var landing := _sound(71)
	if stone == null or impact == null or release == null or landing == null:
		return {"error": ERR_FILE_NOT_FOUND}
	if release.stereo or release.format != AudioStreamWAV.FORMAT_16_BITS or landing.stereo or landing.format != AudioStreamWAV.FORMAT_16_BITS:
		return {"error": ERR_FILE_CORRUPT}
	var end := target + Vector2i(rng.randi_range(-32, 32), rng.randi_range(-32, 32))
	var path := ArrowFlight.sample_path(launch, end, 32, false, rng)
	var delay_polls := rng.randi_range(0, 4)
	var delay := delay_polls / 10.0
	var flight_start := delay + 0.5
	return {"error": OK, "delay": delay, "delay_polls": delay_polls, "flight_start": flight_start,
		"seconds": flight_start + (path.size() * FLIGHT_FRAME_MS + 4 * IMPACT_FRAME_MS) / 1000.0,
		"sound": release, "source": source, "landing": landing, "path": path, "stone": stone, "impact": impact}


func prepare_arrows(origins: Array, source: Vector2i, target: Vector2i, rng: RandomNumberGenerator) -> Dictionary:
	var texture := _texture(ARROW)
	if texture == null:
		return {"error": ERR_FILE_NOT_FOUND}
	var arrows := []
	var duration := 0.0
	var sounds := 0
	for layer in origins.size():
		if origins[layer] == null:
			continue
		var end := target + Vector2i(rng.randi_range(-32, 32), rng.randi_range(-32, 32))
		var path := ArrowFlight.sample_path(origins[layer], end, 32, false, rng)
		var release := arrows.size() * ARROW_SPACING
		var shot := {"path": path, "release": release}
		if layer == 0 or (layer > 1 and rng.randi_range(0, 2) == 0) or (layer == origins.size() - 1 and sounds == 1):
			var sound := _sound(rng.randi_range(64, 66))
			if sound == null:
				return {"error": ERR_FILE_NOT_FOUND}
			shot["sound"] = sound
			sounds += 1
		arrows.append(shot)
		duration = maxf(duration, release + path.size() * FLIGHT_FRAME_MS / 1000.0)
	return {"error": OK, "delay": 0.0, "seconds": duration, "arrows": arrows, "source": source, "texture": texture}


func prepare_garrison_rock(source: Vector2i, target: Vector2i, waypoints: Array[Vector2i]) -> Dictionary:
	var rock := _texture(GARRISON_ROCK)
	var dust := _texture(GARRISON_IMPACT)
	var landing := _sound(75)
	if rock == null or dust == null or landing == null:
		return {"error": ERR_FILE_NOT_FOUND}
	if landing.stereo or landing.format != AudioStreamWAV.FORMAT_16_BITS:
		return {"error": ERR_FILE_CORRUPT}
	var position := source + GARRISON_ROCK_OFFSET
	var track := PackedVector2Array([Vector2(position)])
	var landings := waypoints.duplicate()
	if landings.is_empty():
		landings.append(target)
	else:
		var drift: Vector2i = target - landings[-1]
		for i in landings.size():
			landings[i] += drift * (i + 1) / landings.size()
	for waypoint: Vector2i in landings:
		var destination := waypoint + GARRISON_ROCK_OFFSET
		while true:
			position = BattleMotion.step(position, destination, GARRISON_ROCK_SPEED)
			track.append(Vector2(position))
			if position == destination:
				break
	var aftermath := maxi(GARRISON_ROCK_FADE_STEPS * FLIGHT_FRAME_MS, 4 * IMPACT_FRAME_MS)
	return {"error": OK, "delay": 0.0, "seconds": ((track.size() - 1) * FLIGHT_FRAME_MS + aftermath) / 1000.0,
		"garrison_rock": rock, "impact": dust, "landing": landing, "track": track}


func play(parts: Array, cues: Array, sound_controls: Callable) -> void:
	stop()
	_sound_controls = sound_controls
	_playback_sample_us = Time.get_ticks_usec()
	var now := WindowPlayback.playback_msec()
	for part: Dictionary in parts:
		var sprite: Sprite2D = part["sprite"]
		var clock: Dictionary = part["clock"]
		part["idle_texture"] = sprite.texture
		part["last_poll"] = clampi(int(clock["last"]) - now, -int(clock["period"]), 0)
		part["wait_polls"] = _attack_delay(part)
		_strips[sprite] = part
		# Dispatch consumes the first wait poll immediately.
		if _poll_attack_start(part, 0):
			clock["last"] = now
	for cue: Dictionary in cues:
		if cue.has("stone"):
			_play_stone(cue)
		elif cue.has("garrison_rock"):
			_play_garrison_rock(cue)
		elif cue.has("arrows"):
			for shot: Dictionary in cue["arrows"]:
				_play_arrow(cue["texture"], shot, cue["source"])


func owns_attack_pose(sprite: Sprite2D) -> bool:
	return _strips.has(sprite)


func remove_attack_pose(sprite: Sprite2D) -> void:
	_strips.erase(sprite)


func _attack_delay(part: Dictionary) -> int:
	return _attack_rng.randi_range(part["wait_min"], part["wait_max"])


func _poll_attack_start(part: Dictionary, tick: int) -> bool:
	if int(part["wait_polls"]) > 0:
		part["wait_polls"] -= 1
		return false
	var sprite: Sprite2D = part["sprite"]
	part["wait_polls"] = sprite.hframes + _attack_delay(part)
	part["cycles"] -= 1
	part["last_poll"] = tick
	sprite.texture = part["texture"]
	sprite.frame = 0
	var sound: AudioStreamWAV = part["sound"]
	var clock: Dictionary = part["clock"]
	if sound != null and ((clock["layer"] == 0 and clock["ordinal"] == 0) or _attack_rng.randi_range(0, 19) == 0):
		play_positional_sound(sound, clock["flat_point"], _sound_controls)
	return true


func _advance_attack_strips(tick: int) -> void:
	var map_tick := WindowPlayback.playback_msec()
	for sprite: Sprite2D in _strips.keys():
		var part: Dictionary = _strips[sprite]
		var clock: Dictionary = part["clock"]
		if tick - int(part["last_poll"]) < int(clock["period"]):
			continue
		# A late poll admits one pose. The next interval begins at this refresh.
		part["last_poll"] = tick
		# Retirement inherits the last pose in map time, not the attack's relative time.
		clock["last"] = map_tick
		attack_pose_advanced.emit(part)
		if int(part["cycles"]) > 0 and _poll_attack_start(part, tick):
			continue
		if sprite.texture == part["texture"] and sprite.frame + 1 == sprite.hframes:
			_restore_idle_pose(part)
			if int(part["cycles"]) == 0:
				_strips.erase(sprite)
		else:
			sprite.frame = (sprite.frame + 1) % sprite.hframes


func set_playback_paused(paused: bool) -> void:
	_playback_paused = paused
	_playback_sample_us = Time.get_ticks_usec()


func prefetch_battle_sounds() -> void:
	if _audio._bundle == null and _audio.load_bundle() != OK:
		return
	# Request the pages during the transition. Leave sample selection and
	# playback to the original combat and ambience clocks.
	for id in [64, 65, 66, 70, 71, 75, 159, 160, 161]:
		if not _sounds.has(id) and not _ambience_clips.has(id):
			Backdrop.prefetch_effect(_audio, id)


func set_execution_ambience(active: bool, fade := false) -> void:
	if not active:
		march_step = 0
		army_audio.stop(fade)
		if not fade and _ambience_stop_fade != null:
			_finish_ambience_stop()
	if _ambience_active == active:
		return
	_ambience_active = active
	if active:
		if _ambience_stop_fade != null:
			_finish_ambience_stop()
		army_audio.begin()
		_next_ambience_poll = 0
		_next_ambience_scan = 0
		_next_ambience_gain = 0
	else:
		_ambience_percent = 0
		if fade and _ambience.playing and not _map_audio_fading:
			_ambience_stop_fade = create_tween()
			var original_gain := roundi(_ambience_gain_db * 100.0)
			for step in range(1, ArmyMapAudio.STOP_STEPS):
				var volume := original_gain - (original_gain + 10000) * step / (ArmyMapAudio.STOP_STEPS - 1)
				_ambience_stop_fade.tween_interval(ArmyMapAudio.STOP_STEP_SECONDS)
				_ambience_stop_fade.tween_callback(_ambience.set_volume_db.bind(volume / 100.0))
			_ambience_stop_fade.tween_interval(ArmyMapAudio.STOP_STEP_SECONDS)
			_ambience_stop_fade.tween_callback(_finish_ambience_stop)
		else:
			_finish_ambience_stop()


func _finish_ambience_stop() -> void:
	if _ambience_stop_fade != null:
		_ambience_stop_fade.kill()
		_ambience_stop_fade = null
	_ambience.stop()
	_ambience.stream = null


func advance_execution_ambience(now: int, visible_armies: Callable, sound_controls: Callable,
		army_sound_controls: Callable, rng: RandomNumberGenerator) -> void:
	if not _ambience_active or _map_audio_fading or now < _next_ambience_poll:
		return
	_next_ambience_poll = now + 100
	if now >= _next_ambience_scan:
		_next_ambience_scan = now + 1000
		var visible: Dictionary = visible_armies.call()
		_visible_armies = visible["present"]
		for point: Vector2i in visible["elephants"]:
			if rng.randi_range(0, 14) == 0:
				var clip := _ambient_clip(rng.randi_range(62, 63))
				if clip != null:
					play_positional_sound(clip, point, sound_controls)
	if now < _next_ambience_gain:
		army_audio.refresh(army_sound_controls)
		return
	_next_ambience_gain = now + 160
	army_audio.set_levels(march_step > 0 and march_step < 10, not _visible_armies)
	army_audio.refresh(army_sound_controls)
	var percent := mini(_ambience_percent + 8, 100) if _visible_armies else maxi(_ambience_percent - 8, 0)
	if percent == _ambience_percent:
		return
	if percent == 0:
		_ambience.stop()
		_ambience.stream = null
	elif _ambience_percent == 0:
		_ambience.stream = _ambient_clip(rng.randi_range(159, 161))
		if _ambience.stream == null:
			# Keep the gain at zero so the next poll can start the loop.
			return
		# The original Wave buffer starts with its cached silent gain.
		_ambience_gain_db = -100.0
		_ambience.volume_db = _ambience_gain_db
		_ambience.play()
	else:
		_ambience_gain_db = _audio.native_volume(percent) / 100.0
		_ambience.volume_db = _ambience_gain_db
	_ambience_percent = percent


func _ambient_clip(id: int) -> AudioStreamWAV:
	if not _ambience_clips.has(id):
		if _audio._bundle == null and _audio.load_bundle() != OK:
			push_error("Cannot load the original battlefield ambience")
			return null
		var clip := _audio.open_effect(id)
		if clip == null:
			return null
		if id >= 159:
			clip.loop_mode = AudioStreamWAV.LOOP_FORWARD
			clip.loop_end = clip.data.size() / 2  # The three source loops are 16-bit mono.
		_ambience_clips[id] = clip
	return _ambience_clips[id]


## These bodies finish independently of the active attack tween and the next day.
func play_retirement(sprite: MapBackdropSprite, actor: Dictionary, art: BuildingArt, tick: int) -> void:
	# The detached body now belongs to the retirement sequence alone.
	remove_attack_pose(sprite)
	var retirement := Retirement.new()
	retirement.body = sprite
	retirement.period = actor["period"]
	retirement.last_frame_at = actor["last"]
	retirement.plays_ending_sound = actor["layer"] == 0 and actor["ordinal"] == 0
	sprite.frame = 0
	if int(actor["body"]) >= 12:
		retirement.separation = _retirement_effect(sprite, int(actor["body"]), art)
		retirement.separation_started_at = tick
	_retirements.append(retirement)


func play_retirement_sound(body: int, point: Vector2i, sound_controls: Callable, rng: RandomNumberGenerator) -> void:
	var sound: int = RETIREMENT_AUDIO[body]
	if sound == 85:
		sound += rng.randi_range(0, 1)
	_retirement_sound(sound, point, sound_controls)


func advance_retirements(tick: int, sound_controls: Callable) -> void:
	for index in range(_retirements.size() - 1, -1, -1):
		var retirement := _retirements[index]
		_advance_separation(retirement, tick)
		_advance_retirement_body(retirement, tick, sound_controls)
		if retirement.body == null and retirement.separation == null:
			_retirements.remove_at(index)


func _advance_retirement_body(retirement: Retirement, tick: int, sound_controls: Callable) -> void:
	if retirement.body == null or tick - retirement.last_frame_at < retirement.period:
		return
	retirement.last_frame_at = tick
	var sprite := retirement.body
	if retirement.fade_step > 0:
		retirement.fade_step += 1
		if retirement.fade_step > 10:
			sprite.hide()
			sprite.queue_free()
			retirement.body = null
			return
		var weight := 255 - retirement.fade_step * 255 / 10
		if retirement.fade_step == 2:
			sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			sprite.capture_enabled = true
			sprite.material = rgb555_material(weight)
			sprite.material.set_shader_parameter("fade_coverage", true)
		else:
			sprite.material.set_shader_parameter("amount", weight)
	elif sprite.frame == sprite.hframes - 1:
		retirement.period = 100
		retirement.fade_step = 1
		if retirement.plays_ending_sound:
			var anchor := Vector2i(sprite.position) + Vector2i(sprite.get_meta("sprite_anchor"))
			_retirement_sound(92, anchor, sound_controls)
	else:
		sprite.frame += 1


func _retirement_sound(id: int, point: Vector2i, sound_controls: Callable) -> void:
	var sound := _sound(id)
	if sound == null:
		push_error("Original retirement sound %d is unavailable" % id)
		return
	play_positional_sound(sound, point, sound_controls)


func _retirement_effect(source: Sprite2D, body: int, art: BuildingArt) -> Sprite2D:
	var naval := body >= 16
	var graphic := 5640 + maxi(0, body - 17) if naval else 5639
	var texture := _texture(graphic) if naval else art.palette_texture(graphic)
	if texture == null:
		push_error("Original retirement effect %d is unavailable" % graphic)
		return null
	var effect := MapBackdropSprite.new()
	effect.texture = texture
	effect.hframes = 8 if naval else 4
	effect.centered = false
	effect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	var point := Vector2i(source.position + source.get_rect().get_center())
	effect.position = Vector2(point - Vector2i(effect.get_rect().size) / 2)
	effect.set_meta("retirement_effect", graphic)
	effect.set_meta("draw_order", int(source.get_meta("draw_order")) + 1)
	effect.material = _retirement_additive if naval else _retirement_palette
	effect.hide()
	source.get_parent().add_child(effect)
	return effect


func _advance_separation(retirement: Retirement, tick: int) -> void:
	var effect := retirement.separation
	if effect == null:
		return
	if retirement.separation_last_frame_at < 0:
		retirement.separation_last_frame_at = tick
		return
	var elapsed := tick - retirement.separation_last_frame_at
	if elapsed < SEPARATION_FRAME_MS:
		return
	retirement.separation_last_frame_at = tick
	if retirement.separation_pending:
		if tick - retirement.separation_started_at >= SEPARATION_DELAY_MS:
			retirement.separation_pending = false
			effect.show()
		return
	var next := effect.frame + elapsed / SEPARATION_FRAME_MS
	if next < effect.hframes:
		effect.frame = next
	else:
		effect.hide()
		effect.queue_free()
		retirement.separation = null


func _play_stone(cue: Dictionary) -> void:
	var path: PackedVector3Array = cue["path"]
	var stone := _arc_projectile(cue["stone"], 1, path, cue["flight_start"])
	stone.impact = cue["impact"]
	stone.landing_sound = cue["landing"]


func _play_garrison_rock(cue: Dictionary) -> void:
	var track: PackedVector2Array = cue["track"]
	var rock := MapBackdropSprite.new()
	rock.texture = cue["garrison_rock"]
	rock.hframes = 4
	rock.centered = false
	rock.position = track[0]
	rock.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	rock.capture_enabled = false
	rock.material = rgb555_material(255)
	add_child(rock)
	var shot := Projectile.new()
	shot.sprite = rock
	shot.route = track
	shot.impact = cue["impact"]
	shot.landing_sound = cue["landing"]
	_projectiles.append(shot)


func _play_impact(texture: Texture2D, center: Vector2i, offsets: Array, tick: int) -> void:
	for offset: Vector2i in offsets:
		var puff := MapBackdropSprite.new()
		puff.texture = texture
		puff.hframes = 4
		puff.centered = false
		puff.position = center + offset
		puff.material = _impact_material
		add_child(puff)
		_impacts[puff] = tick


static func rgb555_material(amount: int, additive := false) -> ShaderMaterial:
	var blend := ShaderMaterial.new()
	blend.shader = PROJECTILE_BLEND
	blend.set_shader_parameter("amount", amount)
	blend.set_shader_parameter("additive", additive)
	return blend


func _play_arrow(texture: Texture2D, shot: Dictionary, source: Vector2i) -> void:
	var arrow := _arc_projectile(texture, 16, shot["path"], shot["release"])
	arrow.release_sound = shot.get("sound")
	arrow.release_sound_at = arrow.release_at
	arrow.release_sound_point = source


func _arc_projectile(texture: Texture2D, frames: int, path: PackedVector3Array, release: float) -> Projectile:
	var sprite := Sprite2D.new()
	sprite.material = projectile_material
	sprite.texture = texture
	sprite.hframes = frames
	sprite.position = Vector2(path[0].x, path[0].y)
	sprite.visible = release == 0.0
	add_child(sprite)
	var shot := Projectile.new()
	shot.sprite = sprite
	shot.arc = path
	shot.release_at = roundi(release * 1000.0)
	_projectiles.append(shot)
	return shot


func has_projectiles() -> bool:
	return not _projectiles.is_empty() or not _impacts.is_empty()


func attack_playing() -> bool:
	return not _strips.is_empty() or has_projectiles()


func _notification(what: int) -> void:
	if what == NOTIFICATION_UNPAUSED:
		_playback_sample_us = Time.get_ticks_usec()


func _process(_delta: float) -> void:
	if not attack_playing():
		return
	# A late frame still contributes its real time, including time beyond Godot's process-delta cap.
	_advance_playback(Time.get_ticks_usec())


func _advance_playback(now_us: int) -> void:
	# Keep sub-millisecond intervals intact until the original millisecond poll.
	var elapsed_us := roundi((now_us - _playback_sample_us) * Engine.time_scale)
	_playback_sample_us = now_us
	# 靜止 holds the flight path while the actors keep cycling in place.
	_pose_us += elapsed_us
	_advance_attack_strips(_pose_us / 1000)
	if not _playback_paused:
		_playback_us += elapsed_us
		_advance_projectiles(_playback_us / 1000)


func _advance_projectiles(tick: int) -> void:
	for puff: Sprite2D in _impacts.keys():
		var frames := (tick - _impacts[puff]) / IMPACT_FRAME_MS
		if frames <= 0:
			continue
		if puff.frame + frames < puff.hframes:
			puff.frame += frames
			_impacts[puff] = tick
		else:
			_impacts.erase(puff)
			remove_child(puff)
			puff.queue_free()
	for shot: Projectile in _projectiles.duplicate():
		if shot.release_sound != null and tick >= shot.release_sound_at:
			play_positional_sound(shot.release_sound, shot.release_sound_point, _sound_controls)
			shot.release_sound = null
		var elapsed := tick - shot.last_frame_at
		if elapsed < FLIGHT_FRAME_MS:
			continue
		shot.last_frame_at = tick
		if not shot.sprite.visible:
			if tick >= shot.release_at:
				shot.sprite.show()
			continue
		var alive := _advance_arc(shot, tick) if shot.route.is_empty() else _advance_rock(shot, tick, elapsed)
		if not alive:
			_projectiles.erase(shot)
			remove_child(shot.sprite)
			shot.sprite.queue_free()


func _advance_arc(shot: Projectile, tick: int) -> bool:
	shot.step += 1
	if shot.step >= shot.arc.size():
		if shot.impact != null:
			var point := Vector2i(shot.sprite.position)
			play_positional_sound(shot.landing_sound, point, _sound_controls)
			_play_impact(shot.impact, point, IMPACT_OFFSETS, tick)
		return false
	var sample := shot.arc[shot.step]
	shot.sprite.position = Vector2(sample.x, sample.y)
	if shot.sprite.hframes > 1:
		shot.sprite.frame = int(sample.z)
	return true


func _advance_rock(shot: Projectile, tick: int, elapsed: int) -> bool:
	var sprite := shot.sprite as MapBackdropSprite
	if shot.landed:
		sprite.capture_enabled = true
		var weight := int(sprite.material.get_shader_parameter("amount")) - 32
		if weight <= 0:
			return false
		sprite.material.set_shader_parameter("amount", weight)
		return true
	shot.step += 1
	sprite.position = shot.route[shot.step]
	sprite.frame = (sprite.frame + elapsed / FLIGHT_FRAME_MS) % sprite.hframes
	if shot.step == shot.route.size() - 1:
		shot.landed = true
		var point := Vector2i(sprite.position)
		play_positional_sound(shot.landing_sound, point, _sound_controls)
		var center := point + Vector2i(sprite.texture.get_width() / 8, sprite.texture.get_height() / 2)
		_play_impact(shot.impact, center, GARRISON_IMPACT_OFFSETS, tick)
	return true


func play_positional_sound(stream: AudioStreamWAV, point: Vector2i, sound_controls: Callable) -> void:
	if _map_audio_percent == 0:
		return
	var controls: Dictionary = sound_controls.call(point)
	if not controls["audible"]:
		return
	if _audio.rules.is_empty():
		_audio.rules = JSON.parse_string(FileAccess.get_file_as_string(OriginalAudio.NATIVE_RULES))
	var pan := _audio.native_pan(controls["pan_percent"])
	var gain: int = controls["volume_percent"] if _map_audio_percent == 100 else _map_audio_percent
	var player := AudioStreamPlayer.new()
	player.bus = GamePreferences.EFFECTS_BUS
	player.stream = _pan_landing_pcm(stream, pan)
	player.volume_db = _audio.native_volume(gain) / 100.0
	_landing_audio.add_child(player)
	player.finished.connect(player.queue_free)
	player.play()


static func _pan_landing_pcm(stream: AudioStreamWAV, pan: int) -> AudioStreamWAV:
	if pan == 0:
		return stream
	# DirectSound reduces only the side opposite the source. Keep the original
	# samples on the louder side and apply the common volume in the mixer.
	var quiet_gain := db_to_linear(-absi(pan) / 100.0)
	var quiet_offset := 0 if pan > 0 else 2
	var loud_offset := 2 - quiet_offset
	var mono := stream.data
	var stereo := PackedByteArray()
	stereo.resize(mono.size() * 2)
	for i in range(0, mono.size(), 2):
		var sample := mono.decode_s16(i)
		stereo.encode_s16(i * 2 + loud_offset, sample)
		stereo.encode_s16(i * 2 + quiet_offset, roundi(sample * quiet_gain))
	var balanced := stream.duplicate() as AudioStreamWAV
	balanced.stereo = true
	balanced.data = stereo
	return balanced


func begin_map_audio_fade() -> void:
	_map_audio_fading = true
	army_audio.begin_cover()


func fade_map_audio(cover: int) -> void:
	var percent := (256 - cover) * 100 / 256
	if percent == _map_audio_percent:
		return
	_map_audio_percent = percent
	if _audio.rules.is_empty():
		_audio.rules = JSON.parse_string(FileAccess.get_file_as_string(OriginalAudio.NATIVE_RULES))
	var volume_db := _audio.native_volume(percent) / 100.0
	army_audio.apply_cover(volume_db, percent == 0)
	for parent: Node in [self, _landing_audio]:
		for effect: Node in parent.get_children():
			if effect is AudioStreamPlayer:
				if percent == 0:
					effect.stop()
					if effect != _ambience:
						effect.queue_free()
				else:
					effect.volume_db = volume_db
	map_audio_gain_changed.emit(volume_db, percent == 0)


func finish_map_audio_fade() -> void:
	if not _map_audio_fading:
		return
	_map_audio_fading = false
	fade_map_audio(255)
	_map_audio_percent = 100
	if _ambience.stream != null:
		_ambience.volume_db = _ambience_gain_db
		_ambience.play()
	army_audio.finish_cover()
	map_audio_gain_changed.emit(0.0, false)


func stop(cancel_followup := false) -> void:
	for part: Dictionary in _strips.values():
		if is_instance_valid(part["sprite"]) and part["sprite"].texture != part["idle_texture"]:
			_restore_idle_pose(part)
	_strips.clear()
	_projectiles.clear()
	_impacts.clear()
	_playback_us = 0
	_pose_us = 0
	_sound_controls = Callable()
	for actor: Node in get_children():
		if actor == _landing_audio or actor == _ambience or actor == army_audio:
			continue
		remove_child(actor)
		actor.queue_free()
	if cancel_followup:
		for retirement: Retirement in _retirements:
			if retirement.body != null:
				retirement.body.hide()
				retirement.body.queue_free()
			if retirement.separation != null:
				retirement.separation.hide()
				retirement.separation.queue_free()
		_retirements.clear()
		for player: AudioStreamPlayer in _landing_audio.get_children():
			player.stop()
			player.queue_free()


func _restore_idle_pose(part: Dictionary) -> void:
	var sprite: Sprite2D = part["sprite"]
	var clock: Dictionary = part["clock"]
	sprite.texture = part["idle_texture"]
	sprite.frame = _attack_rng.randi_range(0, sprite.hframes - 1)
	clock["last"] = WindowPlayback.playback_msec()
	clock["period"] = 100 + _attack_rng.randi_range(0, maxi(0, int(clock["idle_period_variation"]) - 1))


func _texture(graphic: int) -> Texture2D:
	if not _textures.has(graphic):
		var path := ART + "%d.png" % graphic
		if not FileAccess.file_exists(path):
			return null
		_textures[graphic] = OriginalImage.load_keyed_texture(path)
	return _textures[graphic]


func _sound(id: int) -> AudioStreamWAV:
	if not _sounds.has(id):
		if _audio._bundle == null and _audio.load_bundle() != OK:
			return null
		var clip := _audio.open_effect(id)
		if clip == null:
			return null
		_sounds[id] = clip
	return _sounds[id]
