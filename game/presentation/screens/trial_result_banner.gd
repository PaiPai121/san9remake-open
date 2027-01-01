extends CanvasLayer
## Original four-frame victory or deadline banner over the battle map.

signal dismissed

const DIRECTORY := "res://imported/startup/trials/"
const Preferences := preload("res://presentation/game_preferences.gd")

var _sequence: Tween


func show_result(result: String) -> void:
	layer = 46
	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.focus_mode = Control.FOCUS_ALL
	root.gui_input.connect(_on_input)
	add_child(root)
	root.grab_focus()
	var picture := TextureRect.new()
	picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(picture)
	var additive := CanvasItemMaterial.new()
	additive.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	var audio := San9AudioData.new()
	if audio.load_bundle() == OK:
		var cue := AudioStreamPlayer.new()
		cue.bus = Preferences.EFFECTS_BUS
		cue.stream = audio.open_effect(10)
		add_child(cue)
		cue.play()
	var art: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(DIRECTORY + "art.json"))
	_sequence = create_tween()
	var first := true
	for part: Dictionary in art["results"][result]:
		var position := Vector2(part["position"][0], part["position"][1])
		var material: CanvasItemMaterial = additive if part["blend_add"] else null
		for filename: String in part["frames"]:
			var texture := ImageTexture.create_from_image(OriginalImage.load_png(DIRECTORY + result + "/" + filename))
			var draw := func() -> void:
				picture.material = material
				picture.position = position
				picture.texture = texture
			if first:
				draw.call()
				first = false
			else:
				_sequence.tween_callback(draw)
			_sequence.tween_interval(float(part["interval_ms"]) / 1000.0)
	_sequence.finished.connect(_close)


func _on_input(event: InputEvent) -> void:
	if (event is InputEventMouseButton and event.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT] and not event.pressed) or (event is InputEventKey and event.pressed and not event.echo):
		get_viewport().set_input_as_handled()
		_close()


func _close() -> void:
	_sequence.kill()
	queue_free()
	dismissed.emit()
