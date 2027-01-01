extends CanvasLayer
## Seasonal overlay, calendar update, and medallion pulses during execution.

signal date_revealed
signal finished

const RULES := "res://assets/original/art/season-transition-rules.json"
const ART := "res://imported/hud/season-transition/"
const COMPOSITE := preload("res://presentation/hud/phase_transition.gdshader")
const MapLabelText := preload("res://presentation/map/map_label_text.gd")

var active := false
var _rules: Dictionary
var _overlays: Array[Texture2D] = []
var _variants: Array[Texture2D] = []
var _image := Sprite2D.new()
var _medallion := Sprite2D.new()
var _label := MapLabelText.new()
var _material := ShaderMaterial.new()
var _frame := 0
var _pulse := -1
var _date_revealed := false
var _duration_ms := 0
var _elapsed_ms := 0.0


func _ready() -> void:
	layer = 5
	var backdrop := BackBufferCopy.new()
	backdrop.copy_mode = BackBufferCopy.COPY_MODE_VIEWPORT
	add_child(backdrop)
	_image.centered = false
	_material.shader = COMPOSITE
	_material.set_shader_parameter("round_to_rgb8", OS.has_feature("web"))
	_material.set_shader_parameter("additive", true)
	_image.material = _material
	add_child(_image)
	_medallion.centered = false
	var keyed := ShaderMaterial.new()
	keyed.shader = preload("res://presentation/map/keyed_sprite.gdshader")
	_medallion.material = keyed
	add_child(_medallion)
	_label.centered = false
	add_child(_label)
	hide()


func play(season: int, font: OriginalFont) -> Error:
	if _rules.is_empty():
		var rules: Variant = JSON.parse_string(FileAccess.get_file_as_string(RULES))
		if not rules is Dictionary:
			return ERR_FILE_CORRUPT
		var overlays: Array[Texture2D] = []
		for index in rules["overlays"].size():
			var overlay := _load_image("overlay_%d.png" % index)
			if overlay == null:
				return ERR_FILE_CORRUPT
			overlays.append(overlay)
		_rules = rules
		_overlays = overlays
	var emblem: Dictionary = _rules["medallions"][season]
	_variants.clear()
	for variant in emblem["brightness"].size():
		var medallion := OriginalImage.load_keyed_texture(ART + "medallion_%d_%d.png" % [season, variant])
		if medallion == null:
			return ERR_FILE_CORRUPT
		_variants.append(medallion)
	var pos: Array = _rules["medallion_position"]
	_medallion.position = Vector2(pos[0], pos[1])
	_medallion.hide()
	var text_pos: Array = _rules["text_position"]
	var size := int(_rules["text_size"])
	var glyph := String(emblem["text_hex"]).hex_decode()
	_label.material = MapLabelText.make_material(font, int(_rules["text_style"]), int(emblem["outline"]))
	_label.set_text(font, glyph, size)
	_label.position = Vector2(text_pos[0] + (size - font.measure(glyph, size)) / 2, text_pos[1]) - Vector2.ONE
	_label.hide()
	_elapsed_ms = 0.0
	_frame = 0
	_pulse = -1
	_date_revealed = false
	active = true
	_show_overlay()
	show()
	return OK


func advance(delta: float) -> void:
	_elapsed_ms += delta * 1000.0
	if floori(_elapsed_ms) <= _duration_ms:
		return
	_elapsed_ms -= floorf(_elapsed_ms)
	if _frame == int(_rules["date_frame"]) and not _date_revealed:
		_reveal_date()
		_duration_ms = int(_rules["date_hold_ms"])
	elif _frame + 1 < _rules["frames"].size():
		_frame += 1
		_show_overlay()
	else:
		_pulse += 1
		if _pulse == _rules["pulses"].size():
			finish()
			return
		var row: Dictionary = _rules["pulses"][_pulse]
		var variant := int(row["variant"])
		_medallion.visible = variant >= 0
		_label.visible = variant >= 0
		if variant >= 0:
			_medallion.texture = _variants[variant]
		_duration_ms = int(row["duration_ms"])


func finish() -> void:
	if not _date_revealed:
		_reveal_date()
	active = false
	hide()
	finished.emit()


func _reveal_date() -> void:
	_date_revealed = true
	date_revealed.emit()


func show_emblem(texture: Texture2D) -> void:
	# The normal HUD emblem already includes the glyph. Only the brighter
	# variants need a separate font pass.
	_medallion.texture = texture
	_medallion.visible = _image.visible


func _show_overlay() -> void:
	var row: Dictionary = _rules["frames"][_frame]
	var overlay := int(row["overlay"])
	_image.visible = overlay >= 0
	_medallion.visible = _date_revealed and _image.visible
	if overlay >= 0:
		_image.texture = _overlays[overlay]
		_material.set_shader_parameter("additive_amount", int(row["amount"]))
	_duration_ms = int(row["duration_ms"])


func _load_image(filename: String) -> Texture2D:
	var image := OriginalImage.load_png(ART + filename)
	return null if image.is_empty() else ImageTexture.create_from_image(image)
