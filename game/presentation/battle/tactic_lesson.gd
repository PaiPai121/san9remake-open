extends CanvasLayer
## Full-screen original tactic effects drawn over the current campaign map.

signal finished
signal captured_mouse_release(button: MouseButton)

const Preferences := preload("res://presentation/game_preferences.gd")
const WindowPlayback := preload("res://presentation/desktop_window.gd")
const Training := preload("res://core/sim/officer_training.gd")
const Backdrop := preload("res://presentation/battle/closeup_backdrop.gd")
const Blend := preload("res://presentation/battle/tactic_lesson.gdshader")
const SPELL_OPACITY := [223, 191, 159, 127, 95, 63, 31, 0]

var _root := Control.new()
var _back_buffer := BackBufferCopy.new()
var _image := TextureRect.new()
var _sound := AudioStreamPlayer.new()
var _bitmap_data := San9BitmapData.new()
var _audio_data := San9AudioData.new()
var _frames: Array[ImageTexture] = []
var _elapsed_usec := 0
var _playback_sample_us := 0
var _lesson_step := 0
var _frame_usec: int
var _fade_usec: int
var _fade_amount: int
var _hold_usec: int
var _cue_timeout_usec: int
var _faded := false
var _spell_blend := ShaderMaterial.new()
var _spell_step := -1
var _held_buttons := 0
var _lesson_left_down := false


func _ready() -> void:
	layer = 43
	get_viewport().size_changed.connect(_cancel_hold)
	add_child(_root)
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_STOP
	_root.gui_input.connect(_handle_input)
	_back_buffer.copy_mode = BackBufferCopy.COPY_MODE_VIEWPORT
	_root.add_child(_back_buffer)
	_back_buffer.hide()
	_root.add_child(_image)
	_image.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_image.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_spell_blend.shader = Blend
	_spell_blend.set_shader_parameter("round_to_rgb8", OS.has_feature("web"))
	add_child(_sound)
	_sound.bus = Preferences.EFFECTS_BUS
	_root.hide()
	set_process(false)


func play(animation: int) -> bool:
	return _play(animation, false)


func play_battle_spell(animation: int) -> bool:
	return _play(animation, true)


func _load_sources() -> bool:
	if _bitmap_data.metadata.is_empty() and _bitmap_data.load_bundle() != OK:
		return false
	return _audio_data._bundle != null or _audio_data.load_bundle() == OK


func prefetch(animation: int) -> void:
	# Only warm the pack cache. Textures and sound still start at the original cue.
	var source: Dictionary = Training.source_data()["tactic_cutins"]
	if animation not in range(source["entries"].size()) or not _load_sources():
		return
	var entry: Dictionary = source["entries"][animation]
	var first := int(entry["first_frame"])
	Backdrop.prefetch(_bitmap_data, source["graphics"], source["palette_member"], range(first, first + int(entry["frames"])))
	Backdrop.prefetch_effect(_audio_data, entry["sound"])


func _play(animation: int, battle_spell: bool) -> bool:
	var source: Dictionary = Training.source_data()["tactic_cutins"]
	if _root.visible or animation not in range(source["entries"].size()) or not _load_sources():
		return false
	var entry: Dictionary = source["entries"][animation]
	var palette := _bitmap_data.palette_quads(source["palette_member"], int(entry["palette"]))
	if palette.is_empty():
		return false
	var cue := _audio_data.open_effect(int(entry["sound"]))
	if cue == null:
		return false
	_frames.clear()
	var count := int(entry["frames"])
	for id in range(int(entry["first_frame"]), int(entry["first_frame"]) + count):
		var frame := _bitmap_data.read_indexed_image(source["graphics"], id)
		if frame.is_empty():
			_frames.clear()
			return false
		# DynEff stores one byte per pixel, without row padding.
		var indices := Image.create_from_data(frame["width"], frame["height"], false, Image.FORMAT_R8, frame["pixels"])
		_frames.append(ImageTexture.create_from_image(indices))
	var colors := Image.create_from_data(256, 1, false, Image.FORMAT_RGBA8, palette)
	_spell_blend.set_shader_parameter("palette", ImageTexture.create_from_image(colors))
	_bitmap_data.clear_cache()
	_frame_usec = (int(source["animation_ms"]) / count) * 1000
	_fade_usec = int(source["fade_step_ms"]) * 1000
	_fade_amount = int(source["fade_amount"])
	_hold_usec = int(source["hold_ms"]) * 1000
	_elapsed_usec = 0
	_lesson_step = 0
	_faded = false
	_image.show()
	_image.texture = _frames.front()
	_spell_step = 0 if battle_spell else -1
	_image.material = _spell_blend
	_back_buffer.show()
	_spell_blend.set_shader_parameter("amount", 255)
	_root.show()
	# The spell overlays the live map, including its scrolling edges.
	get_viewport().update_mouse_cursor_state()
	_sound.stream = cue
	# A suspended Web audio mixer can report playing indefinitely. Give the
	# original cue its full length plus the lesson wait, even on a held click.
	_cue_timeout_usec = ceili(cue.get_length() * 1000000.0) + _hold_usec
	_sound.play()
	_playback_sample_us = Time.get_ticks_usec()
	set_process(true)
	return true


func _process(_engine_delta: float) -> void:
	# Poll the same clock as weapon closeups, including delays after the engine sampled delta.
	var now := Time.get_ticks_usec()
	var elapsed := (now - _playback_sample_us) * Engine.time_scale / 1000000.0
	_playback_sample_us = now
	_advance_playback(elapsed)


func _advance_playback(delta: float) -> void:
	if _spell_step >= 0:
		_advance_spell(delta)
		return
	var elapsed := roundi(delta * 1000000.0)
	_elapsed_usec += elapsed
	_cue_timeout_usec -= elapsed
	if _faded:
		# The wait runs concurrently with the cue. Holding left cancels only the wait.
		if _lesson_left_down:
			_hold_usec = 0
		if _elapsed_usec >= _hold_usec and (not _sound.playing or (OS.has_feature("web") and _cue_timeout_usec <= 0)):
			_close()
		return
	# A delayed refresh advances one image or one fade level and restarts its timer.
	var count := _frames.size()
	if _elapsed_usec < (_frame_usec if _lesson_step < count else _fade_usec):
		return
	_elapsed_usec = 0
	_lesson_step += 1
	if _lesson_step < count:
		_image.texture = _frames[_lesson_step]
		return
	var weight := maxi(0, 255 - (_lesson_step - count) * _fade_amount)
	if weight == 0:
		_faded = true
		_image.hide()
		_back_buffer.hide()
	else:
		_spell_blend.set_shader_parameter("amount", weight)


func _advance_spell(delta: float) -> void:
	# Battle playback polls whole milliseconds, advancing one row strictly after its deadline.
	_elapsed_usec += roundi(delta * 1000000.0)
	var duration_ms := 500 if _spell_step < 3 else 125
	if _elapsed_usec / 1000 <= duration_ms:
		return
	_elapsed_usec = 0
	_spell_step += 1
	if _spell_step < 3:
		_image.texture = _frames[_spell_step]
	elif _spell_step < 3 + SPELL_OPACITY.size():
		_image.texture = _frames[3]
		_spell_blend.set_shader_parameter("amount", SPELL_OPACITY[_spell_step - 3])
	else:
		_close()


func _cancel_hold() -> void:
	# A change of viewport invalidates the press, but its release still belongs to us.
	_lesson_left_down = false


func _notification(what: int) -> void:
	if what in [NOTIFICATION_WM_WINDOW_FOCUS_OUT, NOTIFICATION_WM_MOUSE_EXIT, NOTIFICATION_PAUSED]:
		_cancel_hold()
	elif what == NOTIFICATION_UNPAUSED:
		_playback_sample_us = Time.get_ticks_usec()


func _input(event: InputEvent) -> void:
	# Godot delivers the emulated mouse press before the raw touch. The
	# press can already have dismissed the overlay above a HUD button.
	if event is InputEventScreenTouch and event.pressed and (_held_buttons & MOUSE_BUTTON_MASK_LEFT):
		get_viewport().set_input_as_handled()
		return
	if event is InputEventMouseMotion:
		# Letterbox margins are inside the window. Cancel the hold, but own its release.
		if _lesson_left_down and not get_viewport().get_visible_rect().has_point(event.position):
			_cancel_hold()
		return
	if event.is_pressed() and (not WindowPlayback.focused or not WindowPlayback.pointer_inside):
		return
	if not event is InputEventMouseButton or event.button_index not in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]:
		return
	# Keep the matching release even if the spell or lesson ended while held.
	var mask: int = 1 << (event.button_index - 1)
	if (not event.pressed or event.is_canceled()) and not _root.visible and (_held_buttons & mask) != 0:
		captured_mouse_release.emit(event.button_index)
		get_viewport().set_input_as_handled()
	_held_buttons &= ~mask
	var pressed_here: bool = event.pressed and _root.visible and not event.is_canceled() \
		and get_viewport().get_visible_rect().has_point(event.position)
	if event.button_index == MOUSE_BUTTON_LEFT:
		_lesson_left_down = pressed_here
	if pressed_here:
		_held_buttons |= mask


func _handle_input(event: InputEvent) -> void:
	if _lesson_left_down and event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed and not event.is_canceled() \
			and (_spell_step >= 0 or _faded):
		_root.accept_event()
		_hold_usec = 0
		if _spell_step >= 0 or not _sound.playing:
			_close()


func _close() -> void:
	stop()
	finished.emit()


func stop() -> void:
	set_process(false)
	_lesson_left_down = false
	_root.hide()
	_image.texture = null
	_image.material = null
	_spell_blend.set_shader_parameter("palette", null)
	_back_buffer.hide()
	_frames.clear()
	_spell_step = -1
	_sound.stop()
	_sound.stream = null
