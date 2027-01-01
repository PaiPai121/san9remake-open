class_name BuildingLabel
extends Node2D
## Original floating military plate for a garrison, facility or field unit.

const FONT_SIZE := 16
const STYLE := 7
const SELECTED_STYLE := 6
const LabelText := preload("res://presentation/map/map_label_text.gd")
## Warning and critical overlays use the same eight weights.
const FLASH_WEIGHTS := [0, 0, 55, 200, 255, 255, 200, 55]

var _font: OriginalFont
var _rules: Dictionary
var _textures: Callable  # graphic id -> Texture2D
var _keyed_material: ShaderMaterial
var _text_materials: Array[ShaderMaterial]
var _text_sprites: Array[LabelText] = []
var _texts: Array = []  # [bytes, position]
var _bars: Array[Dictionary] = []
var _phase := 0
var _last_flash := -1
var _selected := false
var _small := false
var _plate_size: Vector2i
var _emperor_marker: Sprite2D
var _intel_visible := true
var _values: Array[int] = []


func _init(font: OriginalFont, rules: Dictionary, textures: Callable,
		text_materials: Array[ShaderMaterial], keyed_material: ShaderMaterial) -> void:
	_font = font
	_rules = rules
	_textures = textures
	_text_materials = text_materials
	_keyed_material = keyed_material


static func text_materials(font: OriginalFont) -> Array[ShaderMaterial]:
	return [LabelText.make_material(font, STYLE), LabelText.make_material(font, SELECTED_STYLE)]


## Builds the plate. `small` plates (minor facilities) show only durability and name.
func build(identity: int, small: bool, name: PackedByteArray, soldiers: int, morale: int,
		durability: int, max_durability: int, major_city: bool, special_city: bool) -> void:
	_phase = (identity * 11) & 7
	_small = small
	_plate_size = Vector2i(76, 33) if small else Vector2i(95 if major_city or special_city else 76, 55)
	_values = [soldiers, morale, durability, max_durability]
	if small:
		_add_bar(Vector2i(0, 0), 1, durability, max_durability)
		_add_text(name, Vector2i(0, 17))
		return
	_add_text((String(_rules["number_format"]) % soldiers).to_ascii_buffer(), Vector2i(16, 0))
	_add_text(name, Vector2i(0, 39))
	_add_bar(Vector2i(0, 16), 1, durability, max_durability)
	_add_bar(Vector2i(0, 29), 0, morale if soldiers > 0 else 0, 100)
	if major_city or special_city:
		_add_sprite(int(_rules["marker_city"] if major_city else _rules["marker_special"]), Vector2i(75, 17))


func set_emperor(present: bool) -> void:
	if _small or present == (_emperor_marker != null):
		return
	if present:
		_emperor_marker = _add_sprite(int(_rules["marker_emperor"]), Vector2i(96, 17))
		_emperor_marker.visible = _intel_visible
	else:
		remove_child(_emperor_marker)
		_emperor_marker.queue_free()
		_emperor_marker = null


func build_army(identity: int, name: PackedByteArray, soldiers: int, morale: int,
		condition_marker: int, order_marker: bool) -> void:
	_phase = (identity * 11) & 7
	_plate_size = Vector2i(76, 47)
	_values = [soldiers, morale]
	_add_text((String(_rules["number_format"]) % soldiers).to_ascii_buffer(), Vector2i(16, 4))
	_add_bar(Vector2i(0, 20), 0, morale if soldiers > 0 else 0, 100)
	_add_text(name, Vector2i(0, 31))
	if condition_marker >= 0:
		_add_sprite(condition_marker, Vector2i(2, 0))
	if order_marker:
		_add_sprite(1253, Vector2i(name.size() * 8, 31))


func army_values() -> Vector2i:
	return Vector2i(_values[0], _values[1])


func building_values() -> Vector3i:
	return Vector3i(_values[0], _values[1], _values[2])


func update_army_values(soldiers: int, morale: int) -> void:
	if soldiers == _values[0] and morale == _values[1]:
		return
	_update_soldiers(soldiers)
	_update_bar(_bars[0], morale if soldiers > 0 else 0, 100)
	_values = [soldiers, morale]


func _update_soldiers(soldiers: int) -> void:
	if soldiers == _values[0]:
		return
	var text := (String(_rules["number_format"]) % soldiers).to_ascii_buffer()
	_texts[0][0] = text
	_text_sprites[0].set_text(_font, text, FONT_SIZE)


func update_values(soldiers: int, morale: int, durability: int, max_durability: int) -> void:
	var values: Array[int] = [soldiers, morale, durability, max_durability]
	if values == _values:
		return
	_update_bar(_bars[0], durability, max_durability)
	if not _small:
		_update_soldiers(soldiers)
		_update_bar(_bars[1], morale if soldiers > 0 else 0, 100)
	_values = values


func set_selected(selected: bool) -> void:
	if selected == _selected:
		return
	_selected = selected
	# Keep the selected plate above the ordinary plates in the label layer.
	z_index = int(selected)
	for sprite in _text_sprites:
		sprite.material = _text_materials[int(selected)]


func set_intelligence_visible(shown: bool) -> void:
	if shown == _intel_visible:
		return
	_intel_visible = shown
	for part: Sprite2D in get_children():
		part.visible = shown or part == _text_sprites.back()
	for bar: Dictionary in _bars:
		_apply_flash(bar)


func contains_point(point: Vector2) -> bool:
	if not is_visible_in_tree():
		return false
	if not _intel_visible:
		# Companion fog leaves only the name on the map.
		var nameplate: Sprite2D = _text_sprites.back()
		return nameplate.get_rect().grow(2).has_point(nameplate.to_local(point))
	# The original picks the whole composite plate, including gaps between glyphs.
	var size := Vector2i(116, 55) if _emperor_marker != null else _plate_size
	var cursor := Rect2i(Vector2i(to_local(point).floor()) - Vector2i(2, 2), Vector2i(4, 4))
	return Rect2i(Vector2i.ZERO, size).intersects(cursor)


func advance_flash(tick: int) -> int:
	var period := int(_rules["bar_flash_ms"])
	if _last_flash < 0:
		_last_flash = tick
	elif tick - _last_flash >= period:
		_last_flash = tick
		_phase = (_phase + 1) & 7
		for bar: Dictionary in _bars:
			if bar["stage"] != 0:
				_apply_flash(bar)
	return _last_flash + period


func _add_text(text: PackedByteArray, at: Vector2i) -> void:
	var sprite := LabelText.new()
	sprite.centered = false
	sprite.position = at - Vector2i.ONE  # rendered image includes the 1px outline
	sprite.set_text(_font, text, FONT_SIZE)
	sprite.material = _text_materials[int(_selected)]
	add_child(sprite)
	_texts.append([text, at])
	_text_sprites.append(sprite)


func _add_sprite(graphic: int, at: Vector2i) -> Sprite2D:
	var sprite := Sprite2D.new()
	sprite.centered = false
	sprite.position = at
	sprite.texture = _textures.call(graphic)
	sprite.material = _keyed_material
	add_child(sprite)
	return sprite


## All fills sit over the same opaque inset. Compose each distinct RGB555
## phase once, then clip a single shared texture to the current value.
static func bar_textures(rules: Dictionary, textures: Callable) -> Array:
	var styles := []
	for style in 2:
		var ids: Array = rules["bar_fill"][style]
		var normal: Texture2D = textures.call(int(ids[0]))
		var base: Image = textures.call(int(rules["bar_background"][style])).get_image()
		var inset := base.get_region(Rect2i(Vector2i(3, 3), Vector2i(normal.get_size())))
		var primary := normal.get_image()
		var warning: Image = textures.call(int(ids[1])).get_image()
		var critical: Image = textures.call(int(ids[2])).get_image()
		var mid := {}
		var low := {}
		for weight in [0, 55, 200, 255]:
			# The warning overlay also runs at weight zero. The lowest tier
			# skips zero weights and blends the remaining layers in order.
			mid[weight] = ImageTexture.create_from_image(_blend_bar(primary, warning, weight))
			var frame := inset
			if weight < 255:
				frame = _blend_bar(frame, primary, 255 - weight)
			if weight > 0:
				frame = _blend_bar(frame, critical, weight)
			low[weight] = ImageTexture.create_from_image(frame)
		styles.append([normal, mid, low])
	return styles


static func _blend_bar(base: Image, overlay: Image, weight: int) -> Image:
	if weight == 255:
		return overlay
	var result := base.duplicate() as Image
	for y in base.get_height():
		for x in base.get_width():
			var ink := overlay.get_pixel(x, y)
			if ink.a8 == 0:
				continue
			var under := base.get_pixel(x, y)
			var color := (Vector3i(ink.r8, ink.g8, ink.b8) * weight
				+ Vector3i(under.r8, under.g8, under.b8) * (255 - weight)) / 256
			result.set_pixel(x, y, Color8(color.x & 248, color.y & 248, color.z & 248))
	return result


func _add_bar(at: Vector2i, style: int, value: int, maximum: int) -> void:
	_add_sprite(int(_rules["bar_background"][style]), at)
	var fill := _add_sprite(int(_rules["bar_fill"][style][0]), at + Vector2i(3, 3))
	fill.region_enabled = true
	var bar := {"fill": fill, "textures": _rules["bar_textures"][style], "stage": 0}
	_bars.append(bar)
	_update_bar(bar, value, maximum)


func _update_bar(bar: Dictionary, value: int, maximum: int) -> void:
	var width := int(_rules["bar_width"])
	var fill := clampi((value * width + maximum - width) / maximum, 0, width) if maximum > 0 else 0
	bar["stage"] = 2 if value < maximum * 20 / 100 else (1 if value < maximum * 40 / 100 else 0)
	var sprite: Sprite2D = bar["fill"]
	sprite.region_rect = Rect2(0, 0, fill, sprite.texture.get_height())
	_apply_flash(bar)


func _apply_flash(bar: Dictionary) -> void:
	var sprite: Sprite2D = bar["fill"]
	sprite.visible = _intel_visible and sprite.region_rect.size.x > 0
	var stage: int = bar["stage"]
	sprite.texture = bar["textures"][0] if stage == 0 else bar["textures"][stage][FLASH_WEIGHTS[_phase]]
