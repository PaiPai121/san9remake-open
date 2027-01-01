extends RefCounted
## One-finger scrolling shared by the map roster and modal lists.

static var _visible_lists := 0
static var _previous_accumulation := true
var _tracking_swipes := false
var _touch_index := -1
var _touch_y := INF
var _touch_offset := 0
var _dragging_rows := false


func track_visibility(visible: bool) -> void:
	# WebKit can deliver a swipe out and back within one frame. Merging
	# those movements turns it into a tap. Cards can overlap their lists.
	var track := OS.has_feature("web") and visible
	if track == _tracking_swipes:
		return
	_tracking_swipes = track
	if track:
		if _visible_lists == 0:
			_previous_accumulation = Input.use_accumulated_input
			Input.use_accumulated_input = false
		_visible_lists += 1
	else:
		_visible_lists -= 1
		if _visible_lists == 0:
			Input.use_accumulated_input = _previous_accumulation


func active() -> bool:
	return is_finite(_touch_y)


func begin(event: InputEventScreenTouch, value: int) -> void:
	_touch_index = event.index
	_touch_y = event.position.y
	_touch_offset = value
	_dragging_rows = false


func cancel() -> void:
	_touch_y = INF


# The first drag must cancel a pressed row even at a scroll limit.
# Return -1 when the caller should leave the row controls alone.
func update(event: InputEvent, row_height: float, value: int, maximum: int, viewport: Rect2) -> int:
	if not active():
		return -1
	var distance: float
	if event is InputEventMouseButton and event.device == InputEvent.DEVICE_ID_EMULATION \
			and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed:
		# This release precedes ScreenTouch and can be the only displacement
		# sample. Resolve it before the pressed row gets its GUI callback.
		distance = _touch_y - event.position.y
		cancel()
		if event.is_canceled() or not viewport.has_point(event.position):
			return -1
	elif event is InputEventScreenDrag and event.index == _touch_index:
		distance = _touch_y - event.position.y
	else:
		if event is InputEventScreenTouch and event.index == _touch_index:
			cancel()
		return -1
	if not _dragging_rows and absf(distance) < row_height * 0.5:
		return -1
	var next := clampi(_touch_offset + roundi(distance / row_height), 0, maximum)
	if _dragging_rows and next == value:
		return -1
	_dragging_rows = true
	return next
