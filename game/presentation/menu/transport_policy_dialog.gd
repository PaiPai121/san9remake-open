extends "res://presentation/desktop_window.gd".ModalSurface
## The shared retreat-policy window for dispatching and redirecting transports.

signal confirmed(allow_retreat: bool)
signal cancelled
signal help_requested(topic: int)

const CampaignButton := preload("res://presentation/hud/campaign_button.gd")
const ART := "res://imported/development/transport_"
const SORTIE := "res://imported/sortie/"
const SHARED := "res://imported/patrol/"
const HEADER := "res://imported/field_order/header_%d.png"
const DEFAULT_HINT := 0x207d
const RETREAT_HINTS: Array[int] = [0x20fd, 0x20fe]

var _font: OriginalFont
var _captions: Dictionary
var _retreat_buttons: Array[TextureButton] = []
var _toggle_text: Array[TextureRect] = []
var _toggle_textures: Array[Texture2D] = []
var _execute: CampaignButton
var _cancel: CampaignButton
var _help: CampaignButton
var _header: TextureRect
var _heading: TextureRect
var _eta: TextureRect
var _target: TextureRect
var _hint: TextureRect
var _hints: Dictionary = {}
var _allow_retreat := false
var _initial_retreat := false
var _same_destination := false
var _hovered_hint := 0


func setup(font: OriginalFont, data: Dictionary, window: String) -> void:
	_font = font
	_captions = data["captions"]
	var spec: Dictionary = data["windows"][window]
	var origin := _point(spec["content_rect"])
	var controls: Dictionary = spec["controls"]
	var positions: Dictionary = spec["frame_buttons"]
	MapView.WindowPlayback.center_dialog(self)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_picture(self, origin - Vector2i(64, 80), _texture(ART + window + ".png"))
	_picture(self, origin + Vector2i(16, -60), _texture(SORTIE + "settings_title.png"))
	_picture(self, origin + _point(controls["2600"]["position"]), _texture(ART + window + "_separator.png"))
	_header = _picture(self, origin + _point(controls["1100"]["position"]))
	_heading = _picture(_header, Vector2i(16, 8))
	_eta = _value(origin, controls["1103"])
	_target = _value(origin, controls["1104"])
	_picture(self, origin + _point(controls["1101"]["position"]) + Vector2i(0, 8), _text(caption("target")))
	_picture(self, origin + _point(controls["1102"]["position"]) + Vector2i(0, 8), _text(caption("retreat")))
	for variant in 3:
		_toggle_textures.append(_texture(SORTIE + "settings_toggle_%d.png" % variant))
	for index in 2:
		var control: Dictionary = controls[str(1000 + index)]
		var button := CampaignButton.new()
		button.position = Vector2(origin + _point(control["position"]))
		button.texture_pressed = _toggle_textures[0]
		add_child(button)
		_retreat_buttons.append(button)
		_toggle_text.append(_picture(button, Vector2i.ZERO))
		button.activated.connect(_choose_retreat.bind(index == 0).unbind(1))
		_connect_hint(button, RETREAT_HINTS[index])
	_execute = _button(SHARED + "button_3001_", origin + _point(positions["execute"]))
	_execute.activated.connect(func(_at: Vector2) -> void: confirmed.emit(_allow_retreat))
	_cancel = _button(SHARED + "button_3002_", origin + _point(positions["cancel"]))
	_cancel.activated.connect(_cancel_policy.unbind(1))
	_connect_hint(_cancel, 0x1fec)
	var close := _button(SORTIE + "settings_icon_3004_", origin + _point(positions["close"]))
	close.activated.connect(_cancel_policy.unbind(1))
	_help = _button(SORTIE + "settings_icon_3003_", origin + _point(positions["help"]))
	_help.activated.connect(func(_at: Vector2) -> void: help_requested.emit(int(spec["help_context"])))
	_hint = _picture(self, Vector2i(0, 736))
	for id: int in [0x16f6, 0x1fec, DEFAULT_HINT, RETREAT_HINTS[0], RETREAT_HINTS[1]]:
		_hints[id] = _texture(ART + "hint_%x.png" % id)
	hide()


func open(heading: PackedByteArray, target: PackedByteArray, days: int, retreat: bool, same_destination := false) -> void:
	_header.texture = _texture(HEADER % (heading.size() * 8 + 32))
	_heading.texture = _text(heading)
	var day_text := ("%3d" % days).to_ascii_buffer().hex_encode()
	var arrival := caption("arrival").hex_encode().replace("253364", day_text).hex_decode()
	_eta.texture = null if days < 0 else _text(arrival)
	_target.texture = _text(target)
	_same_destination = same_destination
	_initial_retreat = retreat
	_hovered_hint = 0
	_choose_retreat(retreat)
	show()


func caption(name: String) -> PackedByteArray:
	return String(_captions[name]["text"]["raw_hex"]).trim_suffix("00").hex_decode()


func _choose_retreat(allow: bool) -> void:
	_allow_retreat = allow
	_execute.disabled = _same_destination and _allow_retreat == _initial_retreat
	for index in 2:
		var selected := _allow_retreat == (index == 0)
		var hover := _hovered_hint == RETREAT_HINTS[index]
		var button := _retreat_buttons[index]
		button.texture_normal = _toggle_textures[0 if selected else 1]
		button.texture_hover = _toggle_textures[0 if selected else 2]
		var raw := caption("allow" if index == 0 else "forbid")
		var style := (7 if hover else 13) if selected else (13 if hover else 15)
		var label := _toggle_text[index]
		label.texture = ImageTexture.create_from_image(_font.render(raw, 16, style, 5 if selected or hover else 0))
		label.position = Vector2((Vector2i(80, 32) - Vector2i(_font.measure(raw, 16), 16)) / 2 + (Vector2i(2, 2) if selected else Vector2i.ZERO) - Vector2i.ONE)
	var default_hint := 0x16f6 if _execute.disabled else DEFAULT_HINT
	_hint.texture = _hints[_hovered_hint if _hovered_hint != 0 else default_hint]


func _connect_hint(button: TextureButton, id: int) -> void:
	button.mouse_entered.connect(_set_hint.bind(id))
	button.mouse_exited.connect(_set_hint.bind(0))


func _set_hint(id: int) -> void:
	if not visible:
		return
	_hovered_hint = id
	_choose_retreat(_allow_retreat)


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT:
		accept_event()
		if not event.pressed:
			_cancel_policy()


func _cancel_policy() -> void:
	hide()
	cancelled.emit()


func _value(origin: Vector2i, control: Dictionary) -> TextureRect:
	var position := origin + _point(control["position"])
	var size := _point(control["size"])
	_picture(self, position, _texture(ART + "field_%d_%dx%d.png" % [int(control["type"]), size.x, size.y]))
	var value := _picture(self, position)
	value.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	value.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
	value.size = Vector2(size)
	return value


func _text(raw: PackedByteArray) -> Texture2D:
	return ImageTexture.create_from_image(_font.render(raw, 16, 7))


func _button(prefix: String, at: Vector2i) -> CampaignButton:
	var button := CampaignButton.new()
	button.position = Vector2(at)
	button.texture_normal = _texture(prefix + "0.png")
	button.texture_hover = _texture(prefix + "1.png")
	button.texture_pressed = _texture(prefix + "2.png")
	if FileAccess.file_exists(prefix + "4.png"):
		button.texture_disabled = _texture(prefix + "4.png")
	add_child(button)
	return button


static func _picture(parent: Control, at: Vector2i, texture: Texture2D = null) -> TextureRect:
	var picture := TextureRect.new()
	picture.position = Vector2(at)
	picture.texture = texture
	picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(picture)
	return picture


static func _point(values: Array) -> Vector2i:
	return Vector2i(int(values[0]), int(values[1]))


static func _texture(path: String) -> Texture2D:
	return ImageTexture.create_from_image(OriginalImage.load_png(path))
