extends San9MoviePlayer
## Keep the decoder's elapsed time aligned with audio when the scene tree resumes.

var background_music: AudioStreamPlayer
var _web_video: JavaScriptObject
var _skip_buttons := 0


func _ready() -> void:
	get_viewport().size_changed.connect(_cancel_skip)


func _cancel_skip() -> void:
	_skip_buttons = 0


func open(id: int, bgm_enabled: bool) -> Error:
	if not OS.has_feature("web"):
		return super.open(id, bgm_enabled)
	var movies := JavaScriptBridge.get_interface("san9Movies")
	if movies == null:
		return ERR_UNAVAILABLE
	var error := data.load_original()
	if error != OK:
		return error
	if id < 0 or id >= data.metadata["entries"].size():
		return ERR_INVALID_PARAMETER
	# The browser stream includes AAC packet padding after the source audio tail.
	_duration_usec = roundi(float(data.metadata["entries"][id]["probe"]["format"]["duration"]) * 1000000.0)
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	movie_id = id
	_web_video = movies.open(id, bgm_enabled)
	playing = true
	queue_redraw()
	return OK


func _process(delta: float) -> void:
	if _web_video == null:
		super._process(delta)
		return
	# The media element may report a range error before the local retry starts.
	if _web_video.playbackFailed:
		close_original()
		failed.emit(ERR_CANT_OPEN)
		return
	position_usec = roundi(_web_video.currentTime * 1000000.0)
	if _web_video.ended or position_usec >= _duration_usec:
		_complete(false)


func close_original() -> void:
	_cancel_skip()
	if _web_video != null:
		_web_video.closeMovie()
		_web_video = null
	super.close_original()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and not Rect2(Vector2.ZERO, size).has_point(event.position):
		_cancel_skip()
	if event is InputEventMouseButton and event.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT, MOUSE_BUTTON_MIDDLE]:
		# A release after suspension or a movie change belongs to the old press.
		var mask: int = 1 << (event.button_index - 1)
		var held := (_skip_buttons & mask) != 0
		_skip_buttons &= ~mask
		if event.is_canceled() or not Rect2(Vector2.ZERO, size).has_point(event.position) or (not event.pressed and not held):
			accept_event()
			return
		if event.pressed:
			_skip_buttons |= mask
	super._gui_input(event)


func _notification(what: int) -> void:
	if what in [NOTIFICATION_PAUSED, NOTIFICATION_WM_WINDOW_FOCUS_OUT, NOTIFICATION_WM_MOUSE_EXIT]:
		_cancel_skip()
	if what == NOTIFICATION_PAUSED and _web_video != null:
		_web_video.pause()
	if what == NOTIFICATION_UNPAUSED and playing:
		if _web_video != null:
			_web_video.resumeMovie()
		else:
			_started_usec = Time.get_ticks_usec() - position_usec
		if background_music != null:
			background_music.stream_paused = true
