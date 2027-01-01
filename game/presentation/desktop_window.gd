extends Node
## Desktop window sizing and playback suspension for hidden windows and tabs.

const WORK_AREA_FRACTION := 0.94

static var _last_visible_ms := 0
static var _paused_for_minimize := false
static var _hidden_ms := 0
static var focused := true
static var pointer_inside := true
static var touch_released := false
static var quitting := false
var _visibility_callback: JavaScriptObject
var _resize_callback: JavaScriptObject


## A quit click can start a sound on the very last frame. Let the audio
## thread release its playbacks before Godot tears down the mixer.
static func quit_game(tree: SceneTree) -> void:
	if quitting:
		return
	quitting = true
	tree.root.gui_disable_input = true
	await retire_scene_audio(tree)
	tree.quit()


static func retire_scene_audio(tree: SceneTree) -> void:
	if tree.current_scene != null:
		tree.current_scene.process_mode = Node.PROCESS_MODE_DISABLED
	var retiring: Array[WeakRef] = []
	for player: AudioStreamPlayer in tree.root.find_children("*", "AudioStreamPlayer", true, false):
		if player.has_stream_playback():
			retiring.append(weakref(player.get_stream_playback()))
		player.stop()
	# A suspended audio device may never mix another buffer.
	var deadline := Time.get_ticks_msec() + 250
	while Time.get_ticks_msec() < deadline and retiring.any(func(ref: WeakRef) -> bool: return ref.get_ref() != null):
		await tree.process_frame


static func fit_landscape(window: Window) -> void:
	if window.size.y <= 0:
		return
	var width := maxi(1024, roundi(768.0 * window.size.x / window.size.y))
	if window.content_scale_size != Vector2i(width, 768):
		window.content_scale_size = Vector2i(width, 768)


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		focused = false
	elif what == NOTIFICATION_WM_WINDOW_FOCUS_IN:
		focused = true
	elif what == NOTIFICATION_WM_MOUSE_EXIT:
		pointer_inside = false
	elif what == NOTIFICATION_WM_MOUSE_ENTER:
		pointer_inside = true


## Preserve elapsed time between visible frames, including ordinary slow frames.
static func playback_msec() -> int:
	if not _paused_for_minimize:
		_last_visible_ms = Time.get_ticks_msec()
	return _last_visible_ms - _hidden_ms


func _ready() -> void:
	focused = DisplayServer.get_name() == "headless" or get_window().has_focus()
	if OS.has_feature("web"):
		# Map hits use sprite pixels and Control input. The unused physics
		# picker leaves worker groups allocated in the single-threaded build.
		get_tree().root.physics_object_picking = false
		get_window().window_input.connect(_on_web_input)
		# Hidden tabs may get no further animation frames until they are visible.
		set_process(false)
		_visibility_callback = JavaScriptBridge.create_callback(_on_visibility_changed)
		JavaScriptBridge.get_interface("san9Playback").addEventListener("change", _visibility_callback)
		_resize_callback = JavaScriptBridge.create_callback(_on_browser_resize)
		JavaScriptBridge.get_interface("san9Playback").addEventListener("resize", _resize_callback)
		_on_visibility_changed([])
		return
	if DisplayServer.get_name() == "headless" or not OS.has_feature("pc"):
		set_process(false)
		return
	process_mode = Node.PROCESS_MODE_ALWAYS
	get_tree().auto_accept_quit = false
	get_window().close_requested.connect(quit_game.bind(get_tree()))
	if "--capture" in OS.get_cmdline_user_args():
		return
	var window := get_window()
	var canvas := window.content_scale_size
	if window.mode != Window.MODE_WINDOWED or window.size != canvas:
		return
	var work_area := DisplayServer.screen_get_usable_rect(window.current_screen)
	if not work_area.has_area():
		return
	var window_id := window.get_window_id()
	var frame_size := (DisplayServer.window_get_size_with_decorations(window_id) - window.size).max(Vector2i.ZERO)
	var inset := window.position - DisplayServer.window_get_position_with_decorations(window_id)
	var client := fitted_size(canvas, work_area.size, frame_size)
	window.size = client
	if DisplayServer.get_name() != "Wayland":
		window.position = work_area.position + (work_area.size - client - frame_size) / 2 + inset


func _exit_tree() -> void:
	if _resize_callback != null:
		JavaScriptBridge.get_interface("san9Playback").removeEventListener("resize", _resize_callback)
	if _visibility_callback != null:
		JavaScriptBridge.get_interface("san9Playback").removeEventListener("change", _visibility_callback)


func _on_web_input(event: InputEvent) -> void:
	if event is InputEventMouse:
		# Godot restores GUI hover on the next pointer event itself.
		touch_released = false
	# tools/web/serve.py marks touchcancel in physical canvas coordinates.
	# BaseButton can otherwise accept the release using its last hover state.
	if event is InputEventScreenTouch or (event is InputEventMouseButton and event.device == InputEvent.DEVICE_ID_EMULATION):
		if not event.pressed and event.position == Vector2(-1, -1):
			event.canceled = true
		if event is InputEventMouseButton and not event.pressed:
			# Let the control receive its release before removing finger hover.
			touch_released = true
			_clear_touch_hover.call_deferred()


func _clear_touch_hover() -> void:
	# A second tap or a physical mouse may already have arrived this frame.
	if touch_released and get_window().gui_get_hovered_control() != null:
		get_window().notify_mouse_exited()


func _on_browser_resize(_args: Array) -> void:
	# The physical window changes input coordinates even when the fixed
	# 1024x768 render target does not emit its own resize notification.
	get_window().size_changed.emit()


func _on_visibility_changed(_args: Array) -> void:
	var hidden: bool = JavaScriptBridge.get_interface("san9Playback").hidden
	if hidden:
		playback_msec()
	_set_hidden(hidden)


func _process(_delta: float) -> void:
	_set_hidden(get_window().mode == Window.MODE_MINIMIZED)


func _set_hidden(hidden: bool) -> void:
	# Losing focus alone still allows playback on a visible second display.
	var tree := get_tree()
	if hidden:
		# A visibility event can arrive between removing the old scene and
		# attaching its replacement. The new scene must inherit the pause.
		if not tree.paused:
			# macOS can block during minimization before reporting the new
			# mode. Freeze at the last visible update, not after that gap.
			_paused_for_minimize = true
			tree.paused = true
		return
	var now := Time.get_ticks_msec()
	if _paused_for_minimize:
		_hidden_ms += now - _last_visible_ms
		_paused_for_minimize = false
		tree.paused = false
	_last_visible_ms = now


# The artwork uses local 1024-wide coordinates, but clicks in either
# extended margin belong to the same modal, including right-click cancel.
class ModalSurface extends Control:
	func _has_point(point: Vector2) -> bool:
		return get_viewport_rect().has_point(get_global_transform_with_canvas() * point)


static func modal_surface() -> Control:
	var surface := ModalSurface.new()
	center_dialog(surface)
	surface.mouse_filter = Control.MOUSE_FILTER_STOP
	return surface


## Keep the full viewport input shield while centering the original 1024px artwork.
static func centered_content(shield: Node) -> Control:
	var body := Control.new()
	body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	shield.add_child(body)
	center_dialog(body)
	return body


static func center_dialog(control: Control) -> void:
	control.anchor_left = 0.5
	control.anchor_right = 0.5
	control.anchor_bottom = 1.0
	control.offset_left = -512
	control.offset_right = 512


static func fitted_size(canvas: Vector2i, work_area: Vector2i, frame: Vector2i) -> Vector2i:
	var bounds := Vector2(work_area) * WORK_AREA_FRACTION - Vector2(frame)
	var scale := minf(bounds.x / canvas.x, bounds.y / canvas.y)
	return Vector2i((Vector2(canvas) * scale).floor())
